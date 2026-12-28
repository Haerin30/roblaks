--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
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

-- Build close-up zoom workstation payload & validate prerequisites BEFORE zooming the player's camera!
local function tryStartWorkZoom(player: Player, action: string)
	if not TicketService.getActivePreset() then
		return
	end
	local state = JobValidatorService.getState()

	if action == "INTERACT_ONT" then
		if state.OntInstalled then
			return
		end
		if not CompanyStateService.hasCarry(player, "ont_box") then
			CompanyStateService.notify(player, "warn", "Need 1x ONT Box in hand! Grab one from the Branch Shelf or Van.")
			return
		end
		Net.getEvent("StartWorkZoom"):FireClient(player, {
			ActionId = action,
			DeviceLabel = "ONT Wall Mount",
			TaskTitle = "Align and mount the Fiber Optical Network Terminal on the utility backboard.",
			Condition = "MOUNT",
			PlugKind = "ONT",
			PlugColor = Color3.fromRGB(238, 242, 246),
			CamPos = Vector3.new(21.1, 5.35, 29.4),
			LookAt = Vector3.new(18.43, 5.15, 29.4),
			PortPos = Vector3.new(18.43, 5.2, 29.4),
			CorrectPortId = "MOUNT_ONT",
			Ports = {
				{ Id = "MOUNT_ONT", Label = "MOUNT & SCREW ONT", Color = Color3.fromRGB(64, 198, 128) },
			},
		})
	elseif action == "INTERACT_ROUTER" then
		if state.RouterInstalled then
			return
		end
		if not CompanyStateService.hasCarry(player, "router_budget") then
			CompanyStateService.notify(player, "warn", "Need 1x WiFi Router in hand! Grab one from the Branch Shelf or Van.")
			return
		end
		Net.getEvent("StartWorkZoom"):FireClient(player, {
			ActionId = action,
			DeviceLabel = "Router Shelf",
			TaskTitle = "Position the dual-band AC1200 WiFi Router onto the metal wall shelf.",
			Condition = "MOUNT",
			PlugKind = "ROUTER",
			PlugColor = Color3.fromRGB(48, 54, 66),
			CamPos = Vector3.new(22.2, 5.65, 34.2),
			LookAt = Vector3.new(19.14, 5.05, 34.2),
			PortPos = Vector3.new(19.14, 4.86, 34.2),
			CorrectPortId = "MOUNT_ROUTER",
			Ports = {
				{ Id = "MOUNT_ROUTER", Label = "PLACE WI-FI ROUTER", Color = Color3.fromRGB(68, 162, 245) },
			},
		})
	elseif action == "INTERACT_FIBER" then
		if state.Fiber == "OK" then
			return
		end
		if not CompanyStateService.isLadderPlaced() or not CompanyStateService.isNapOpen() then
			CompanyStateService.notify(player, "warn", "Climb the ladder and open Poste NAP-01 first!")
			return
		end
		if (state.Fiber == "MISSING" or state.Fiber == "CUT") and not CompanyStateService.hasCarry(player, "cable_fiber_drop") then
			CompanyStateService.notify(player, "warn", "Need 1x Fiber Drop Cable to patch at Poste NAP-01!")
			return
		end
		Net.getEvent("StartWorkZoom"):FireClient(player, {
			ActionId = action,
			DeviceLabel = "Poste NAP-01 Splitter",
			TaskTitle = "Patch the yellow drop fiber into the green SC/APC optical splitter port.",
			Condition = state.Fiber,
			PlugKind = "FIBER",
			PlugColor = Constants.CABLE_COLORS.FIBER,
			CamPos = Vector3.new(17.2, 11.85, 14.55),
			LookAt = Vector3.new(17.2, 11.65, 12.15),
			PortPos = Vector3.new(17.2, 11.35, 12.22),
			CorrectPortId = "SC_APC",
			Ports = {
				{ Id = "SC_APC", Label = "SC/APC FIBER", Color = Color3.fromRGB(52, 206, 108) },
				{ Id = "GROUND", Label = "GROUND LUG", Color = Color3.fromRGB(110, 118, 132) },
				{ Id = "SPARE_PWR", Label = "DC TEST PIN", Color = Color3.fromRGB(224, 92, 92) },
			},
		})
	elseif action == "INTERACT_POWER" then
		if not state.RouterInstalled or state.Power == "OK" then
			return
		end
		if (state.Power == "MISSING" or state.Power == "CUT") and not CompanyStateService.hasCarry(player, "cable_power_cord") then
			CompanyStateService.notify(player, "warn", "Need 1x Router Power Cord in hand!")
			return
		end
		Net.getEvent("StartWorkZoom"):FireClient(player, {
			ActionId = action,
			DeviceLabel = "Wall AC Outlet",
			TaskTitle = "Insert the router power adapter plug firmly into the 220V wall socket.",
			Condition = state.Power,
			PlugKind = "POWER",
			PlugColor = Constants.CABLE_COLORS.POWER,
			CamPos = Vector3.new(20.6, 2.55, 34.6),
			LookAt = Vector3.new(18.35, 2.35, 34.4),
			PortPos = Vector3.new(18.42, 2.35, 34.4),
			CorrectPortId = "AC_220V",
			Ports = {
				{ Id = "AC_220V", Label = "AC 220V OUTLET", Color = Color3.fromRGB(238, 174, 48) },
				{ Id = "COAX_TV", Label = "COAX ANTENNA", Color = Color3.fromRGB(108, 116, 132) },
			},
		})
	elseif action == "INTERACT_WAN" then
		if not state.OntInstalled or not state.RouterInstalled or state.Wan == "OK" then
			return
		end
		if (state.Wan == "MISSING" or state.Wan == "CUT") and not CompanyStateService.hasCarry(player, "cable_eth_patch") then
			CompanyStateService.notify(player, "warn", "Need 1x Ethernet Patch Cable for WAN (ONT → Router)!")
			return
		end
		Net.getEvent("StartWorkZoom"):FireClient(player, {
			ActionId = action,
			DeviceLabel = "Router WAN Port",
			TaskTitle = "Connect the blue Ethernet cable from ONT LAN to the Router's blue WAN port.",
			Condition = state.Wan,
			PlugKind = "RJ45",
			PlugColor = Constants.CABLE_COLORS.WAN,
			CamPos = Vector3.new(22.1, 4.75, 32.0),
			LookAt = Vector3.new(18.70, 4.55, 32.0),
			PortPos = Vector3.new(18.70, 4.75, 33.4),
			CorrectPortId = "WAN_BLUE",
			Ports = {
				{ Id = "WAN_BLUE", Label = "WAN (BLUE)", Color = Color3.fromRGB(48, 136, 245) },
				{ Id = "LAN_1", Label = "LAN 1 (PC)", Color = Color3.fromRGB(238, 138, 48) },
				{ Id = "LAN_2", Label = "LAN 2 (TV)", Color = Color3.fromRGB(62, 196, 120) },
			},
		})
	elseif action == "INTERACT_LAN_PC" then
		if not state.RouterInstalled or state.LanPC == "OK" then
			return
		end
		if (state.LanPC == "MISSING" or state.LanPC == "CUT") and not CompanyStateService.hasCarry(player, "cable_eth_patch") then
			CompanyStateService.notify(player, "warn", "Need 1x Ethernet Patch Cable for Client PC (LAN1)!")
			return
		end
		Net.getEvent("StartWorkZoom"):FireClient(player, {
			ActionId = action,
			DeviceLabel = "Client PC • Ethernet",
			TaskTitle = "Plug the orange LAN1 Ethernet cable into the PC's gigabit RJ45 port.",
			Condition = state.LanPC,
			PlugKind = "RJ45",
			PlugColor = Constants.CABLE_COLORS.LAN_PC,
			CamPos = Vector3.new(42.6, 5.0, 37.2),
			LookAt = Vector3.new(43.2, 4.65, 40.6),
			PortPos = Vector3.new(44.2, 4.2, 40.5),
			CorrectPortId = "PC_RJ45",
			Ports = {
				{ Id = "PC_RJ45", Label = "RJ45 LAN1", Color = Color3.fromRGB(245, 136, 48) },
				{ Id = "HDMI_OUT", Label = "HDMI DISPLAY", Color = Color3.fromRGB(108, 116, 134) },
				{ Id = "USB_3", Label = "USB 3.0", Color = Color3.fromRGB(78, 126, 212) },
			},
		})
	elseif action == "INTERACT_LAN_TV" then
		if not state.RouterInstalled or state.LanTV == "OK" then
			return
		end
		if (state.LanTV == "MISSING" or state.LanTV == "CUT") and not CompanyStateService.hasCarry(player, "cable_eth_patch") then
			CompanyStateService.notify(player, "warn", "Need 1x Ethernet Patch Cable for Smart TV (LAN2)!")
			return
		end
		Net.getEvent("StartWorkZoom"):FireClient(player, {
			ActionId = action,
			DeviceLabel = "Smart TV • LAN Port",
			TaskTitle = "Connect the green LAN2 Ethernet cable to the Smart TV for stable 4K streaming.",
			Condition = state.LanTV,
			PlugKind = "RJ45",
			PlugColor = Constants.CABLE_COLORS.LAN_TV,
			CamPos = Vector3.new(41.8, 5.2, 26.8),
			LookAt = Vector3.new(45.7, 5.0, 26.8),
			PortPos = Vector3.new(45.5, 4.6, 26.8),
			CorrectPortId = "TV_RJ45",
			Ports = {
				{ Id = "TV_RJ45", Label = "LAN2 (RJ45)", Color = Color3.fromRGB(58, 202, 124) },
				{ Id = "HDMI_ARC", Label = "HDMI ARC", Color = Color3.fromRGB(108, 116, 134) },
				{ Id = "OPTICAL", Label = "OPTICAL AUDIO", Color = Color3.fromRGB(168, 92, 224) },
			},
		})
	end
end

-- Authoritatively commit the wiring/mounting step once the player finishes the zoomed close-up!
local function completeWorkAction(player: Player, action: string): (boolean, string)
	if not TicketService.getActivePreset() then
		return false, "No active ticket."
	end
	local state = JobValidatorService.getState()

	if action == "INTERACT_ONT" then
		if state.OntInstalled then
			return false, "ONT already mounted."
		end
		if not CompanyStateService.consumeCarry(player, "ont_box") then
			return false, "Missing ONT Box in inventory!"
		end
		state.OntInstalled = true
		TicketService.syncVisuals()
		CompanyStateService.broadcast()
		return true, "ONT mounted!"
	elseif action == "INTERACT_ROUTER" then
		if state.RouterInstalled then
			return false, "Router already mounted."
		end
		if not CompanyStateService.consumeCarry(player, "router_budget") then
			return false, "Missing WiFi Router in inventory!"
		end
		state.RouterInstalled = true
		TicketService.syncVisuals()
		CompanyStateService.broadcast()
		return true, "Router mounted!"
	elseif action == "INTERACT_FIBER" then
		if state.Fiber == "OK" then
			return false, "Fiber already connected."
		end
		if not CompanyStateService.isLadderPlaced() or not CompanyStateService.isNapOpen() then
			return false, "NAP-01 must be open!"
		end
		if state.Fiber == "MISSING" or state.Fiber == "CUT" then
			if not CompanyStateService.consumeCarry(player, "cable_fiber_drop") then
				return false, "Missing Fiber Drop Cable!"
			end
		end
		state.Fiber = "OK"
		TicketService.syncVisuals()
		CompanyStateService.broadcast()
		return true, "Fiber optical signal active!"
	elseif action == "INTERACT_POWER" then
		if not state.RouterInstalled or state.Power == "OK" then
			return false, "Already powered."
		end
		if state.Power == "MISSING" or state.Power == "CUT" then
			if not CompanyStateService.consumeCarry(player, "cable_power_cord") then
				return false, "Missing Power Cord!"
			end
		end
		state.Power = "OK"
		TicketService.syncVisuals()
		CompanyStateService.broadcast()
		return true, "Router powered on!"
	elseif action == "INTERACT_WAN" then
		if not state.OntInstalled or not state.RouterInstalled or state.Wan == "OK" then
			return false, "WAN already connected."
		end
		if state.Wan == "MISSING" or state.Wan == "CUT" then
			if not CompanyStateService.consumeCarry(player, "cable_eth_patch") then
				return false, "Missing Ethernet Patch Cable!"
			end
		end
		state.Wan = "OK"
		TicketService.syncVisuals()
		CompanyStateService.broadcast()
		return true, "WAN link up!"
	elseif action == "INTERACT_LAN_PC" then
		if not state.RouterInstalled or state.LanPC == "OK" then
			return false, "PC LAN already connected."
		end
		if state.LanPC == "MISSING" or state.LanPC == "CUT" then
			if not CompanyStateService.consumeCarry(player, "cable_eth_patch") then
				return false, "Missing Ethernet Patch Cable!"
			end
		end
		state.LanPC = "OK"
		TicketService.syncVisuals()
		CompanyStateService.broadcast()
		return true, "Client PC connected to LAN1!"
	elseif action == "INTERACT_LAN_TV" then
		if not state.RouterInstalled or state.LanTV == "OK" then
			return false, "TV LAN already connected."
		end
		if state.LanTV == "MISSING" or state.LanTV == "CUT" then
			if not CompanyStateService.consumeCarry(player, "cable_eth_patch") then
				return false, "Missing Ethernet Patch Cable!"
			end
		end
		state.LanTV = "OK"
		TicketService.syncVisuals()
		CompanyStateService.broadcast()
		return true, "Smart TV connected to LAN2!"
	end
	return false, "Unknown work action."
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
		elseif
			action == "INTERACT_ONT"
			or action == "INTERACT_ROUTER"
			or action == "INTERACT_FIBER"
			or action == "INTERACT_POWER"
			or action == "INTERACT_WAN"
			or action == "INTERACT_LAN_PC"
			or action == "INTERACT_LAN_TV"
		then
			-- Launch the detailed close-up zoom & interactive connector plugging experience!
			tryStartWorkZoom(player, action)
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

Net.getEvent("CompleteWorkZoom").OnServerEvent:Connect(function(player, actionId)
	if type(actionId) ~= "string" then
		return
	end
	withLock("COMPLETE:" .. actionId, function()
		local ok, msg = completeWorkAction(player, actionId)
		Net.getEvent("WorkZoomResult"):FireClient(player, { Ok = ok, Message = msg })
		if ok then
			CompanyStateService.notify(player, "success", msg)
		else
			CompanyStateService.notify(player, "warn", msg)
		end
	end)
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
			hum.Sit = false
		end
	end
end)

Players.PlayerAdded:Connect(function(player)
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	FriendNpcService.loadFriendsFor(player)
end)

FriendNpcService.onLoaded(function()
	TownService.spawnAmbientFriendNpcs()
	TicketService.refreshPendingWithFriend()
end)

for _, player in ipairs(Players:GetPlayers()) do
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	FriendNpcService.loadFriendsFor(player)
end

TownService.spawnAmbientFriendNpcs()
TicketService.queueNextTicket()
print("[WiFi Service Simulator] Server v" .. Constants.VERSION .. " (Zoom-In Detailed Wiring) initialized.")
