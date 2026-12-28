--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))

local JobValidatorService = {}

local function defaultCleanState(): Types.HouseNetworkState
	return {
		StreetBoxOk = true,
		OntInstalled = true,
		Fiber = "OK",
		RouterInstalled = true,
		Power = "OK",
		Wan = "OK",
		LanPC = "OK",
		LanTV = "OK",
	}
end

local state: Types.HouseNetworkState = defaultCleanState()

function JobValidatorService.getState(): Types.HouseNetworkState
	return state
end

function JobValidatorService.applyState(newState: Types.HouseNetworkState)
	state = {
		StreetBoxOk = newState.StreetBoxOk,
		OntInstalled = newState.OntInstalled,
		Fiber = newState.Fiber,
		RouterInstalled = newState.RouterInstalled,
		Power = newState.Power,
		Wan = newState.Wan,
		LanPC = newState.LanPC,
		LanTV = newState.LanTV,
	}
end

function JobValidatorService.resetIdle()
	state = defaultCleanState()
end

function JobValidatorService.computeLeds(): Types.LedSnapshot
	local ontPwr = if state.OntInstalled then "GREEN" else "OFF"
	local fiberOk = state.StreetBoxOk and state.OntInstalled and state.Fiber == "OK"
	local ontPon = if fiberOk then "GREEN" else "OFF"
	local ontLos = if state.OntInstalled and not fiberOk then "RED" else "OFF"

	local routerPowered = state.RouterInstalled and state.Power == "OK"
	local routerPwr = if routerPowered then "GREEN" else "OFF"

	local wanLink = routerPowered and fiberOk and state.Wan == "OK"
	local routerWan = if wanLink then "GREEN" elseif routerPowered then "AMBER" else "OFF"

	local pcLink = routerPowered and state.LanPC == "OK"
	local routerLan1 = if pcLink then "GREEN" else "OFF"

	local tvLink = routerPowered and state.LanTV == "OK"
	local routerLan2 = if tvLink then "GREEN" else "OFF"

	local routerWifi = if wanLink then "BLUE" elseif routerPowered then "AMBER" else "OFF"

	return {
		OntPwr = ontPwr,
		OntPon = ontPon,
		OntLos = ontLos,
		RouterPwr = routerPwr,
		RouterWan = routerWan,
		RouterLan1 = routerLan1,
		RouterLan2 = routerLan2,
		RouterWifi = routerWifi,
		PcOnline = wanLink and pcLink,
		TvOnline = wanLink and tvLink,
		InternetOnline = wanLink,
	}
end

function JobValidatorService.evaluate(
	preset: Types.FaultPreset,
	elapsedSeconds: number,
	isPreview: boolean
): Types.JobReport
	local leds = JobValidatorService.computeLeds()
	local diag: { Types.DiagnosticLine } = {}
	local score = 0

	local function addCheck(label: string, ok: boolean, detail: string, points: number)
		table.insert(diag, {
			Label = label,
			Ok = ok,
			Detail = detail,
		})
		if ok then
			score += points
		end
	end

	-- Core ISP chain (65 pts)
	addCheck(
		"ONT Wall Box",
		state.OntInstalled,
		if state.OntInstalled then "Mounted" else "Missing ONT box on utility wall",
		10
	)
	addCheck(
		"Street Fiber Drop",
		state.StreetBoxOk and state.Fiber == "OK",
		if state.Fiber == "OK" then "Signal Locked (PON Green)" elseif state.Fiber == "LOOSE" then "Loose connector at ONT" elseif state.Fiber == "CUT" then "Damaged fiber — replace cable" else "Not connected",
		15
	)
	addCheck(
		"WiFi Router",
		state.RouterInstalled,
		if state.RouterInstalled then "Mounted" else "Missing router on utility wall",
		10
	)
	addCheck(
		"Router Power Cord",
		state.Power == "OK",
		if state.Power == "OK" then "Powered On" elseif state.Power == "LOOSE" then "Unplugged from outlet" else "Missing power cord",
		10
	)
	addCheck(
		"WAN Ethernet (ONT→Router)",
		state.Wan == "OK",
		if state.Wan == "OK" then "Link Up" elseif state.Wan == "LOOSE" then "Loose clip — reseat cable" else "Missing patch cable",
		20
	)

	-- Client LAN devices (25 pts)
	addCheck(
		"Client PC LAN (LAN1)",
		leds.PcOnline,
		if state.LanPC == "OK" and leds.InternetOnline then "Online (1000 Mbps)" elseif state.LanPC == "OK" then "Cable OK, no internet upstream" elseif state.LanPC == "LOOSE" then "Loose cable at PC" else "Missing LAN cable",
		13
	)
	addCheck(
		"Smart TV LAN (LAN2)",
		leds.TvOnline,
		if state.LanTV == "OK" and leds.InternetOnline then "Streaming Ready" elseif state.LanTV == "OK" then "Cable OK, no internet upstream" elseif state.LanTV == "LOOSE" then "Loose cable at TV" else "Missing LAN cable",
		12
	)

	-- SLA Speed bonus (10 pts)
	local onTime = elapsedSeconds <= preset.SLASeconds
	addCheck(
		"Response Time (SLA)",
		onTime,
		string.format("%ds / %ds target", math.floor(elapsedSeconds), preset.SLASeconds),
		10
	)

	-- If core internet isn't even online, cap quality sharply as bad service
	if not leds.InternetOnline then
		score = math.min(score, 40)
	end
	score = math.clamp(math.round(score), 0, 100)

	local rating: "GOOD" | "PASS" | "BAD" = "BAD"
	local basePay = 0
	local tipBonus = 0
	local repDelta = 0

	if score >= Constants.GOOD_QUALITY_THRESHOLD then
		rating = "GOOD"
		basePay = preset.BasePayout
		local tipFactor = (score - Constants.GOOD_QUALITY_THRESHOLD) / (100 - Constants.GOOD_QUALITY_THRESHOLD)
		tipBonus = math.round(preset.MaxTip * (0.5 + 0.5 * tipFactor))
		repDelta = Constants.GOOD_REP_GAIN
	elseif score >= Constants.PASS_QUALITY_THRESHOLD then
		rating = "PASS"
		basePay = preset.BasePayout
		tipBonus = 0
		repDelta = Constants.PASS_REP_GAIN
	else
		rating = "BAD"
		basePay = math.round(preset.BasePayout * 0.25)
		tipBonus = 0
		repDelta = Constants.BAD_SERVICE_REP_PENALTY
	end

	return {
		TicketTitle = preset.Title,
		ClientName = preset.ClientName,
		Quality = score,
		Rating = rating,
		BasePayout = basePay,
		TipBonus = tipBonus,
		TotalCashDelta = basePay + tipBonus,
		RepDelta = repDelta,
		ElapsedSeconds = math.floor(elapsedSeconds),
		SLASeconds = preset.SLASeconds,
		Diagnostics = diag,
		IsPreview = isPreview,
	}
end

return JobValidatorService
