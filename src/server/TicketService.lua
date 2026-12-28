--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Faults = require(Shared:WaitForChild("Registries"):WaitForChild("Faults"))

local CompanyStateService = require(script.Parent.CompanyStateService)
local JobValidatorService = require(script.Parent.JobValidatorService)
local TownService = require(script.Parent.TownService)
local FriendNpcService = require(script.Parent.FriendNpcService)

local TicketService = {}

local nextPresetIndex = 1
local pendingPreset: Types.FaultPreset? = nil
local pendingFriend: FriendNpcService.FriendEntry? = nil
local activePreset: Types.FaultPreset? = nil
local activeFriend: FriendNpcService.FriendEntry? = nil
local activeStartedAt: number = 0
local ayoInProgress = false

local function clonePresetWithFriend(base: Types.FaultPreset, friendInfo: FriendNpcService.FriendEntry?, fallbackName: string?): Types.FaultPreset
	local copy = table.clone(base)
	if friendInfo then
		copy.ClientName = friendInfo.Name
	elseif fallbackName then
		copy.ClientName = fallbackName
	end
	return copy
end

local function toSnapshot(preset: Types.FaultPreset?, startedAt: number): Types.ActiveTicketSnapshot?
	if not preset then
		return nil
	end
	local reqCopy: { [string]: number } = {}
	for k, v in pairs(preset.RequiredItems) do
		reqCopy[k] = v
	end
	return {
		Id = preset.Id,
		HouseId = preset.HouseId,
		Source = preset.Source,
		ClientName = preset.ClientName,
		Address = preset.Address,
		Title = preset.Title,
		Summary = preset.Summary,
		BasePayout = preset.BasePayout,
		MaxTip = preset.MaxTip,
		SLASeconds = preset.SLASeconds,
		StartedAt = startedAt,
		RequiredItems = reqCopy,
	}
end

function TicketService.getSnapshotTuple(): (Types.ActiveTicketSnapshot?, Types.ActiveTicketSnapshot?, Types.LedSnapshot)
	return toSnapshot(pendingPreset, 0), toSnapshot(activePreset, activeStartedAt), JobValidatorService.computeLeds()
end

function TicketService.getActivePreset(): Types.FaultPreset?
	return activePreset
end

function TicketService.getPendingPreset(): Types.FaultPreset?
	return pendingPreset
end

function TicketService.syncVisuals()
	local leds = JobValidatorService.computeLeds()
	TownService.setDispatchIndicators(
		if pendingPreset then pendingPreset.Source else nil,
		activePreset ~= nil,
		if pendingPreset then pendingPreset.Title else nil,
		pendingFriend,
		if pendingPreset then pendingPreset.ClientName else nil
	)
	TownService.updateHouseVisuals(
		if activePreset then activePreset.HouseId else nil,
		JobValidatorService.getState(),
		leds,
		activePreset ~= nil,
		CompanyStateService.isNapOpen(),
		CompanyStateService.getPlacedHouseId(),
		CompanyStateService.isGateUnlocked()
	)
end

function TicketService.refreshPendingWithFriend()
	if pendingPreset and not pendingFriend then
		local f = FriendNpcService.pickNextFriend()
		if f then
			pendingFriend = f
			pendingPreset = clonePresetWithFriend(pendingPreset, f, nil)
			TicketService.syncVisuals()
			CompanyStateService.broadcast()
		end
	end
end

function TicketService.queueNextTicket()
	if activePreset or pendingPreset then
		return
	end
	local list = Faults.Presets
	local base = list[nextPresetIndex]
	nextPresetIndex = (nextPresetIndex % #list) + 1
	local friend, dispName = FriendNpcService.pickFriendOrFallbackName()
	pendingFriend = friend
	pendingPreset = clonePresetWithFriend(base, friend, dispName)
	TicketService.syncVisuals()
	CompanyStateService.broadcast()
	local who = if pendingPreset then pendingPreset.ClientName else "A client"
	local label = if pendingPreset.Source == "PHONE"
		then who .. " is calling on the Reception Phone!"
		else who .. " is walking into the ByteLink Office!"
	CompanyStateService.notify(nil, "info", label)
end

function TicketService.acceptPending(_player: Player): (boolean, string)
	if activePreset then
		return false, "Already have an active ticket. Finish or abandon it first."
	end
	if not pendingPreset then
		return false, "No incoming ticket right now."
	end
	local wasWalkIn = pendingPreset.Source == "WALK_IN"
	activePreset = pendingPreset
	activeFriend = pendingFriend
	pendingPreset = nil
	pendingFriend = nil
	activeStartedAt = os.clock()
	ayoInProgress = false

	CompanyStateService.setGateUnlocked(false)
	CompanyStateService.setNapOpen(false)
	JobValidatorService.applyState(activePreset.InitialState)

	if wasWalkIn then
		TownService.sendWalkInCustomerHome()
	end
	TownService.setHomeownerNpc(activePreset.HouseId, activeFriend, activePreset.ClientName)
	TicketService.syncVisuals()
	CompanyStateService.broadcast()
	return true, 'Accepted: ' .. activePreset.Title .. '! Drive to ' .. activePreset.Address .. ' and shout "Ayo!" at the gate.'
end

function TicketService.handleShoutAyo(player: Player, houseId: string, onGreetingReady: ((Player, Types.FaultPreset) -> ())?)
	if not activePreset or activePreset.HouseId ~= houseId then
		local replies = {
			'Neighbor: "Ayo! Wala pong sira WiFi namin dito boss, sa kabilang lote po ata!"',
			'Neighbor: "Tao po? Ay okay pa net namin, check niyo po yung address sa ticket!"',
			'Neighbor: "Sandali nagluluto pa ako! Wala kaming tinawag na WiFi repair ngayon!"',
		}
		CompanyStateService.notify(player, "info", 'You shouted "AYO! Tao po!" — ' .. replies[math.random(1, #replies)])
		return
	end

	if CompanyStateService.isGateUnlocked() or ayoInProgress then
		return
	end

	ayoInProgress = true
	local preset = activePreset
	CompanyStateService.notify(nil, "info", player.DisplayName .. ': "AYO! AYO! Tao po! ByteLink WiFi Service po!"')

	TownService.playAyoGateGreeting(preset.HouseId, preset.ClientName, function()
		ayoInProgress = false
		if activePreset == preset then
			CompanyStateService.setGateUnlocked(true)
			TicketService.syncVisuals()
			CompanyStateService.notify(nil, "success", preset.ClientName .. " opened the gate! You can now inspect & wire " .. preset.Address .. ".")
			if onGreetingReady then
				onGreetingReady(player, preset)
			end
		end
	end)
end

function TicketService.runTestPreview(player: Player)
	if not activePreset then
		CompanyStateService.notify(player, "warn", "No active job to test.")
		return
	end
	local elapsed = os.clock() - activeStartedAt
	local report = JobValidatorService.evaluate(activePreset, elapsed, true)
	Net.getEvent("JobReport"):FireClient(player, report)
end

function TicketService.submitActiveJob(_player: Player)
	if not activePreset then
		return
	end
	local preset = activePreset
	local elapsed = os.clock() - activeStartedAt
	local report = JobValidatorService.evaluate(preset, elapsed, false)

	CompanyStateService.addCash(report.TotalCashDelta)
	CompanyStateService.addReputation(report.RepDelta)
	if report.Rating ~= "BAD" then
		CompanyStateService.incrementJobsCompleted()
	end

	activePreset = nil
	activeFriend = nil
	activeStartedAt = 0
	ayoInProgress = false
	CompanyStateService.setGateUnlocked(false)
	CompanyStateService.setNapOpen(false)
	TownService.setHomeownerNpc(nil, nil, nil)
	JobValidatorService.resetIdle()
	TicketService.syncVisuals()

	Net.getEvent("JobReport"):FireAllClients(report)
	CompanyStateService.broadcast()

	task.delay(4, function()
		TicketService.queueNextTicket()
	end)
end

function TicketService.abandonActiveJob(_player: Player)
	if not activePreset then
		return
	end
	local preset = activePreset
	activePreset = nil
	activeFriend = nil
	activeStartedAt = 0
	ayoInProgress = false
	CompanyStateService.setGateUnlocked(false)
	CompanyStateService.setNapOpen(false)
	TownService.setHomeownerNpc(nil, nil, nil)
	CompanyStateService.addReputation(Constants.ABANDON_REP_PENALTY)
	JobValidatorService.resetIdle()
	TicketService.syncVisuals()

	local report: Types.JobReport = {
		TicketTitle = preset.Title,
		ClientName = preset.ClientName,
		Quality = 0,
		Rating = "ABANDONED",
		BasePayout = 0,
		TipBonus = 0,
		TotalCashDelta = 0,
		RepDelta = Constants.ABANDON_REP_PENALTY,
		ElapsedSeconds = 0,
		SLASeconds = preset.SLASeconds,
		Diagnostics = {
			{ Label = "Ticket Abandoned", Ok = false, Detail = "Left client without service (" .. Constants.ABANDON_REP_PENALTY .. " Rep)." },
		},
		IsPreview = false,
	}
	Net.getEvent("JobReport"):FireAllClients(report)
	CompanyStateService.broadcast()

	task.delay(3, function()
		TicketService.queueNextTicket()
	end)
end

return TicketService
