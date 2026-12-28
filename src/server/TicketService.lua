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

local function clonePresetWithFriend(base: Types.FaultPreset, friendInfo: FriendNpcService.FriendEntry?): Types.FaultPreset
	local copy = table.clone(base)
	if friendInfo then
		copy.ClientName = friendInfo.Name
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
		pendingFriend
	)
	TownService.updateHouseVisuals(
		JobValidatorService.getState(),
		leds,
		activePreset ~= nil,
		CompanyStateService.isNapOpen(),
		CompanyStateService.isLadderPlaced()
	)
end

function TicketService.refreshPendingWithFriend()
	if pendingPreset and not pendingFriend then
		local f = FriendNpcService.pickNextFriend()
		if f then
			pendingFriend = f
			pendingPreset = clonePresetWithFriend(pendingPreset, f)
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
	pendingFriend = FriendNpcService.pickNextFriend()
	pendingPreset = clonePresetWithFriend(base, pendingFriend)
	TicketService.syncVisuals()
	CompanyStateService.broadcast()
	local who = if pendingPreset then pendingPreset.ClientName else "A client"
	local label = if pendingPreset.Source == "PHONE" then who .. " is calling at Reception Phone!" else who .. " walked into the Branch Desk!"
	CompanyStateService.notify(nil, "info", label)
end

function TicketService.acceptPending(player: Player): (boolean, string)
	if activePreset then
		return false, "Already have an active ticket. Finish or abandon it first."
	end
	if not pendingPreset then
		return false, "No incoming ticket right now."
	end
	activePreset = pendingPreset
	activeFriend = pendingFriend
	pendingPreset = nil
	pendingFriend = nil
	activeStartedAt = os.clock()
	JobValidatorService.applyState(activePreset.InitialState)
	TownService.setHomeownerNpc(activeFriend, activePreset.ClientName)
	TicketService.syncVisuals()
	CompanyStateService.broadcast()
	return true, "Accepted: " .. activePreset.Title .. " for " .. activePreset.ClientName .. "."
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

function TicketService.submitActiveJob(player: Player)
	if not activePreset then
		CompanyStateService.notify(player, "warn", "No active job to submit.")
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
	TownService.setHomeownerNpc(nil, nil)
	JobValidatorService.resetIdle()
	TicketService.syncVisuals()

	Net.getEvent("JobReport"):FireAllClients(report)
	CompanyStateService.broadcast()

	task.delay(4, function()
		TicketService.queueNextTicket()
	end)
end

function TicketService.abandonActiveJob(player: Player)
	if not activePreset then
		CompanyStateService.notify(player, "warn", "No active job to abandon.")
		return
	end
	local preset = activePreset
	activePreset = nil
	activeFriend = nil
	activeStartedAt = 0
	TownService.setHomeownerNpc(nil, nil)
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
