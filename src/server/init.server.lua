--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local CompanyStateService = require(script.CompanyStateService)
local JobValidatorService = require(script.JobValidatorService)
local TownService = require(script.TownService)
local VehicleService = require(script.VehicleService)
local TicketService = require(script.TicketService)
local FriendNpcService = require(script.FriendNpcService)

-- Simple per-node lock to prevent duplicate item consumption in co-op
local activeLocks: { [string]: number } = {}
local function withLock(key: string, fn: () -> ())
	local now = os.clock()
	if activeLocks[key] and now < activeLocks[key] then
		return
	end
	activeLocks[key] = now + 0.35
	fn()
end

local function handleWorldAction(player: Player, action: string, arg: any?)
	withLock(action .. ":" .. tostring(arg or ""), function()
		local state = JobValidatorService.getState()

		if action == "TAKE_BRANCH" then
			local ok, msg = CompanyStateService.takeFromBranch(player, arg :: string)
			CompanyStateService.notify(player, if ok then "success" else "warn", msg)
		elseif action == "BUY_BRANCH" then
			local ok, msg = CompanyStateService.buyToBranch(arg :: string)
			CompanyStateService.notify(player, if ok then "success" else "warn", msg)
		elseif action == "RETURN_ALL" then
			local ok, msg = CompanyStateService.returnAllCarry(player)
			CompanyStateService.notify(player, if ok then "info" else "warn", msg)
		elseif action == "VAN_LOAD" then
			local ok, msg = CompanyStateService.loadCarryIntoVan(player)
			if ok then
				VehicleService.updateCargoVisuals(CompanyStateService.buildSnapshotFor(player).VanCargo)
			end
			CompanyStateService.notify(player, if ok then "success" else "warn", msg)
		elseif action == "VAN_TAKE" then
			local ok, msg = CompanyStateService.takeFromVanToCarry(player)
			if ok then
				VehicleService.updateCargoVisuals(CompanyStateService.buildSnapshotFor(player).VanCargo)
			end
			CompanyStateService.notify(player, if ok then "info" else "warn", msg)
		elseif action == "VAN_DOOR_TOGGLED" then
			if player then
				CompanyStateService.notify(player, "info", if arg then "Rear cargo doors opened." else "Rear cargo doors closed.")
			end
		elseif action == "TOGGLE_VAN_LADDER" then
			if CompanyStateService.isLadderPlaced() then
				CompanyStateService.notify(player, "warn", "The ladder is currently placed at Poste NAP-01. Pick it up there first!")
				return
			end
			if CompanyStateService.hasLadder(player) then
				CompanyStateService.setPlayerLadder(player, false)
				VehicleService.setRoofLadderAvailable(true)
				CompanyStateService.notify(player, "info", "Stowed yellow extension ladder on the Service Van roof.")
			elseif CompanyStateService.anyoneHasLadder() then
				CompanyStateService.notify(player, "warn", "A teammate is already carrying the ladder!")
			else
				CompanyStateService.setPlayerLadder(player, true)
				VehicleService.setRoofLadderAvailable(false)
				CompanyStateService.notify(player, "success", "Took Extension Ladder! Place it on the yellow pad under Poste NAP-01.")
			end
		elseif action == "TOGGLE_LADDER_PLACE" then
			if CompanyStateService.isLadderPlaced() then
				if CompanyStateService.hasLadder(player) then
					return
				end
				CompanyStateService.setLadderPlaced(false)
				CompanyStateService.setPlayerLadder(player, true)
				CompanyStateService.setNapOpen(false)
				TownService.setPlacedLadder(false, handleWorldAction)
				TicketService.syncVisuals()
				CompanyStateService.notify(player, "info", "Picked up ladder! Stow it back on the van roof rack [G].")
			else
				if not CompanyStateService.hasLadder(player) then
					CompanyStateService.notify(player, "warn", "Need the yellow Extension Ladder! Press [G] at the Service Van roof rack.")
					return
				end
				CompanyStateService.setPlayerLadder(player, false)
				CompanyStateService.setLadderPlaced(true)
				TownService.setPlacedLadder(true, handleWorldAction)
				TicketService.syncVisuals()
				CompanyStateService.notify(player, "success", "Ladder placed! Climb straight up to open Poste NAP-01 [E].")
			end
		elseif action == "TOGGLE_NAP" then
			if not CompanyStateService.isLadderPlaced() then
				CompanyStateService.notify(player, "warn", "Place the extension ladder from the van roof to reach NAP-01!")
				return
			end
			local newOpen = not CompanyStateService.isNapOpen()
			CompanyStateService.setNapOpen(newOpen)
			TicketService.syncVisuals()
			CompanyStateService.notify(player, "info", if newOpen then "Opened NAP-01 splitter box. Press [R] to patch fiber!" else "Closed NAP-01 weatherproof cover.")
		elseif action == "OPEN_TICKET" then
			Net.getEvent("ShowTicketModal"):FireClient(player)
		elseif action == "INSPECT_STREET" then
			local status = if state.StreetBoxOk then "Street Fiber Junction OK (Optical Signal Active)." else "Street Junction FAULT detected!"
			CompanyStateService.notify(player, "info", status)
		elseif action == "INTERACT_ONT" then
			if not TicketService.getActivePreset() then
				return
			end
			if state.OntInstalled then
				return
			end
			if not CompanyStateService.consumeCarry(player, "ont_box") then
				CompanyStateService.notify(player, "warn", "Need 1x ONT Box in hand! Grab one from the Branch Shelf or Van.")
				return
			end
			state.OntInstalled = true
			TicketService.syncVisuals()
			CompanyStateService.broadcast()
			CompanyStateService.notify(player, "success", "Mounted ONT Box! Next press R to connect the Fiber cable.")
		elseif action == "INTERACT_FIBER" then
			if not TicketService.getActivePreset() or state.Fiber == "OK" then
				return
			end
			if not CompanyStateService.isLadderPlaced() or not CompanyStateService.isNapOpen() then
				CompanyStateService.notify(player, "warn", "Climb the ladder and open Poste NAP-01 first!")
				return
			end
			if state.Fiber == "MISSING" or state.Fiber == "CUT" then
				if not CompanyStateService.consumeCarry(player, "cable_fiber_drop") then
					CompanyStateService.notify(player, "warn", "Need 1x Fiber Drop Cable to replace/run this line!")
					return
				end
			end
			state.Fiber = "OK"
			TicketService.syncVisuals()
			CompanyStateService.broadcast()
			CompanyStateService.notify(player, "success", "Fiber patched at NAP-01! Check ONT PON light inside (turns GREEN once ONT is mounted).")
		elseif action == "INTERACT_ROUTER" then
			if not TicketService.getActivePreset() or state.RouterInstalled then
				return
			end
			if not CompanyStateService.consumeCarry(player, "router_budget") then
				CompanyStateService.notify(player, "warn", "Need 1x WiFi Router in hand! Grab one from the Branch Shelf or Van.")
				return
			end
			state.RouterInstalled = true
			TicketService.syncVisuals()
			CompanyStateService.broadcast()
			CompanyStateService.notify(player, "success", "Mounted WiFi Router! Plug Power Cord + WAN Ethernet next.")
		elseif action == "INTERACT_POWER" then
			if not TicketService.getActivePreset() or not state.RouterInstalled or state.Power == "OK" then
				return
			end
			if state.Power == "MISSING" or state.Power == "CUT" then
				if not CompanyStateService.consumeCarry(player, "cable_power_cord") then
					CompanyStateService.notify(player, "warn", "Need 1x Router Power Cord in hand!")
					return
				end
			end
			state.Power = "OK"
			TicketService.syncVisuals()
			CompanyStateService.broadcast()
			CompanyStateService.notify(player, "success", "Router powered on! Check PWR LED.")
		elseif action == "INTERACT_WAN" then
			if not TicketService.getActivePreset() or not state.OntInstalled or not state.RouterInstalled or state.Wan == "OK" then
				return
			end
			if state.Wan == "MISSING" or state.Wan == "CUT" then
				if not CompanyStateService.consumeCarry(player, "cable_eth_patch") then
					CompanyStateService.notify(player, "warn", "Need 1x Ethernet Patch Cable for WAN (ONT → Router)!")
					return
				end
			end
			state.Wan = "OK"
			TicketService.syncVisuals()
			CompanyStateService.broadcast()
			CompanyStateService.notify(player, "success", "WAN Ethernet connected! Check Router WAN & WiFi LEDs.")
		elseif action == "INTERACT_LAN_PC" then
			if not TicketService.getActivePreset() or not state.RouterInstalled or state.LanPC == "OK" then
				return
			end
			if state.LanPC == "MISSING" or state.LanPC == "CUT" then
				if not CompanyStateService.consumeCarry(player, "cable_eth_patch") then
					CompanyStateService.notify(player, "warn", "Need 1x Ethernet Patch Cable for Client PC (LAN1)!")
					return
				end
			end
			state.LanPC = "OK"
			TicketService.syncVisuals()
			CompanyStateService.broadcast()
			CompanyStateService.notify(player, "success", "Client PC wired to LAN1!")
		elseif action == "INTERACT_LAN_TV" then
			if not TicketService.getActivePreset() or not state.RouterInstalled or state.LanTV == "OK" then
				return
			end
			if state.LanTV == "MISSING" or state.LanTV == "CUT" then
				if not CompanyStateService.consumeCarry(player, "cable_eth_patch") then
					CompanyStateService.notify(player, "warn", "Need 1x Ethernet Patch Cable for Smart TV (LAN2)!")
					return
				end
			end
			state.LanTV = "OK"
			TicketService.syncVisuals()
			CompanyStateService.broadcast()
			CompanyStateService.notify(player, "success", "Smart TV wired to LAN2!")
		elseif action == "TEST_JOB" then
			TicketService.runTestPreview(player)
		elseif action == "SUBMIT_JOB" then
			TicketService.submitActiveJob(player)
		end
	end)
end

-- Bootstrap sequence
CompanyStateService.init()
CompanyStateService.setExtraSnapshotProvider(TicketService.getSnapshotTuple)

TownService.build(handleWorldAction)
local world = TownService.getWorldFolder()
if world then
	VehicleService.spawnBasicVan(world, handleWorldAction)
end

-- Client remote requests
Net.getEvent("ClientReady").OnServerEvent:Connect(function(player)
	CompanyStateService.sendSnapshot(player)
end)

Net.getEvent("RequestAction").OnServerEvent:Connect(function(player, action, _payload)
	if type(action) ~= "string" then
		return
	end
	if action == "ACCEPT_TICKET" then
		local ok, msg = TicketService.acceptPending(player)
		CompanyStateService.notify(player, if ok then "success" else "warn", msg)
	elseif action == "ABANDON_TICKET" then
		TicketService.abandonActiveJob(player)
	elseif action == "TEST_JOB" then
		TicketService.runTestPreview(player)
	elseif action == "SUBMIT_JOB" then
		TicketService.submitActiveJob(player)
	elseif action == "BUY_ITEM" and type(_payload) == "string" then
		local ok, msg = CompanyStateService.buyToBranch(_payload)
		CompanyStateService.notify(player, if ok then "success" else "warn", msg)
	elseif action == "EXIT_VAN" then
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum and hum.SeatPart then
			-- VehicleService handles wall-safe placement beside the driver door on Occupant change
			hum.Sit = false
		end
	end
end)

Players.PlayerAdded:Connect(function(player)
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	FriendNpcService.loadFriendsFor(player)
end)

-- Spawn ambient friend NPCs (Branch Dispatcher + Sari-Sari Storekeeper) & refresh pending ticket once Roblox friends load!
FriendNpcService.onLoaded(function()
	TownService.spawnAmbientFriendNpcs()
	TicketService.refreshPendingWithFriend()
end)

-- Also handle players who already joined before PlayerAdded connected (common in Studio Solo Play!)
for _, player in ipairs(Players:GetPlayers()) do
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	FriendNpcService.loadFriendsFor(player)
end

-- Spawn fallback ambient NPCs immediately; they upgrade seamlessly into your real Roblox friends as soon as loaded
TownService.spawnAmbientFriendNpcs()
TicketService.queueNextTicket()
print("[WiFi Service Simulator] Server v0.1.6 (Stylized Simulator HUD) initialized.")
