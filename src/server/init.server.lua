--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Net = require(Shared:WaitForChild("Net"))
local Houses = require(Shared:WaitForChild("Registries"):WaitForChild("Houses"))

local CompanyStateService = require(script.CompanyStateService)
local JobValidatorService = require(script.JobValidatorService)
local TownService = require(script.TownService)
local VehicleService = require(script.VehicleService)
local TicketService = require(script.TicketService)
local FriendNpcService = require(script.FriendNpcService)
local AmbientWorldService = require(script.AmbientWorldService)
local DialogueService = require(script.DialogueService)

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

-- Build close-up zoom workstation payload & validate prerequisites across all 3 playable houses!
local function tryStartWorkZoom(player: Player, action: string, houseIdArg: string?)
	local activePreset = TicketService.getActivePreset()
	if not activePreset then
		CompanyStateService.notify(player, "warn", "Accept a dispatch ticket at the ByteLink office first!")
		return
	end

	local targetHouseId = activePreset.HouseId
	if houseIdArg and houseIdArg ~= targetHouseId then
		CompanyStateService.notify(player, "warn", "Wrong house! Your active ticket is at " .. activePreset.Address .. ".")
		return
	end

	if not CompanyStateService.isGateUnlocked() then
		CompanyStateService.notify(player, "warn", 'Gate is closed! Shout "Ayo!" [E] at ' .. activePreset.Address .. " gate first.")
		return
	end

	local hDef = Houses.Defs[targetHouseId]
	local dx = hDef.Cx - 32
	local function sx(x: number, y: number, z: number): Vector3
		return Vector3.new(x + dx, y, z)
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
			DeviceLabel = "ONT Wall Mount • " .. hDef.Address,
			TaskTitle = "Align and mount the Fiber Optical Network Terminal on the utility backboard.",
			Condition = "MOUNT",
			PlugKind = "ONT",
			PlugColor = Color3.fromRGB(238, 242, 246),
			CamPos = sx(21.1, 5.35, 29.4),
			LookAt = sx(18.43, 5.15, 29.4),
			PortPos = sx(18.43, 5.2, 29.4),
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
			DeviceLabel = "Router Shelf • " .. hDef.Address,
			TaskTitle = "Position the dual-band AC1200 WiFi Router onto the metal wall shelf.",
			Condition = "MOUNT",
			PlugKind = "ROUTER",
			PlugColor = Color3.fromRGB(48, 54, 66),
			CamPos = sx(22.2, 5.65, 34.2),
			LookAt = sx(19.14, 5.05, 34.2),
			PortPos = sx(19.14, 4.86, 34.2),
			CorrectPortId = "MOUNT_ROUTER",
			Ports = {
				{ Id = "MOUNT_ROUTER", Label = "PLACE WI-FI ROUTER", Color = Color3.fromRGB(68, 162, 245) },
			},
		})
	elseif action == "INTERACT_FIBER" then
		if state.Fiber == "OK" then
			return
		end
		if
			not CompanyStateService.isLadderPlaced()
			or CompanyStateService.getPlacedHouseId() ~= targetHouseId
			or not CompanyStateService.isNapOpen()
		then
			CompanyStateService.notify(player, "warn", "Climb the ladder and open Poste " .. hDef.NapLabel .. " first!")
			return
		end
		if (state.Fiber == "MISSING" or state.Fiber == "CUT") and not CompanyStateService.hasCarry(player, "cable_fiber_drop") then
			CompanyStateService.notify(player, "warn", "Need 1x Fiber Drop Cable to patch at Poste " .. hDef.NapLabel .. "!")
			return
		end
		Net.getEvent("StartWorkZoom"):FireClient(player, {
			ActionId = action,
			DeviceLabel = "Poste " .. hDef.NapLabel .. " Splitter",
			TaskTitle = "Patch the yellow drop fiber into the green SC/APC optical splitter port.",
			Condition = state.Fiber,
			PlugKind = "FIBER",
			PlugColor = Constants.CABLE_COLORS.FIBER,
			CamPos = Vector3.new(hDef.PostX, 11.85, 14.55),
			LookAt = Vector3.new(hDef.PostX, 11.65, 12.15),
			PortPos = Vector3.new(hDef.PostX, 11.35, 12.22),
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
			CamPos = sx(20.6, 2.55, 34.6),
			LookAt = sx(18.35, 2.35, 34.4),
			PortPos = sx(18.42, 2.35, 34.4),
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
			CamPos = sx(22.1, 4.75, 32.0),
			LookAt = sx(18.70, 4.55, 32.0),
			PortPos = sx(18.70, 4.75, 33.4),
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
			CamPos = sx(42.6, 5.0, 37.2),
			LookAt = sx(43.2, 4.65, 40.6),
			PortPos = sx(44.2, 4.2, 40.5),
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
			CamPos = sx(41.8, 5.2, 26.8),
			LookAt = sx(45.7, 5.0, 26.8),
			PortPos = sx(45.5, 4.6, 26.8),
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
	local activePreset = TicketService.getActivePreset()
	if not activePreset then
		return false, "No active ticket."
	end
	if not CompanyStateService.isGateUnlocked() then
		return false, 'Shout "Ayo!" at the client gate first!'
	end
	local hDef = Houses.Defs[activePreset.HouseId]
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
		if
			not CompanyStateService.isLadderPlaced()
			or CompanyStateService.getPlacedHouseId() ~= activePreset.HouseId
			or not CompanyStateService.isNapOpen()
		then
			return false, hDef.NapLabel .. " must be open!"
		end
		if state.Fiber == "MISSING" or state.Fiber == "CUT" then
			if not CompanyStateService.consumeCarry(player, "cable_fiber_drop") then
				return false, "Missing Fiber Drop Cable!"
			end
		end
		state.Fiber = "OK"
		TicketService.syncVisuals()
		CompanyStateService.broadcast()
		return true, "Fiber optical signal active from Poste " .. hDef.NapLabel .. "!"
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
	local lockKey = if action == "TALK_NPC"
		then ("TALK_NPC:" .. tostring(player.UserId))
		else (action .. ":" .. tostring(arg or ""))

	withLock(lockKey, function()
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
				local placedId = CompanyStateService.getPlacedHouseId()
				local napLabel = if placedId and Houses.Defs[placedId :: any] then Houses.Defs[placedId :: any].NapLabel else "the utility post"
				CompanyStateService.notify(player, "warn", "The ladder is currently placed at Poste " .. napLabel .. ". Pick it up there first!")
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
				local active = TicketService.getActivePreset()
				local napHint = if active then Houses.Defs[active.HouseId].NapLabel else "the client's NAP post"
				CompanyStateService.notify(player, "success", "Took Extension Ladder! Place it on the yellow pad under Poste " .. napHint .. ".")
			end
		elseif action == "TOGGLE_LADDER_PLACE" then
			local houseId = tostring(arg or "house_1")
			local hDef = Houses.Defs[houseId :: any] or Houses.Defs.house_1

			-- Always allow picking up an already-placed ladder (even after finishing a job!)
			if CompanyStateService.isLadderPlaced() then
				if CompanyStateService.getPlacedHouseId() ~= houseId then
					local otherId = CompanyStateService.getPlacedHouseId()
					local otherNap = if otherId and Houses.Defs[otherId :: any] then Houses.Defs[otherId :: any].NapLabel else "another pole"
					CompanyStateService.notify(player, "warn", "Your ladder is currently placed at Poste " .. otherNap .. "!")
					return
				end
				if CompanyStateService.hasLadder(player) then
					return
				end
				CompanyStateService.setLadderPlaced(false, nil)
				CompanyStateService.setPlayerLadder(player, true)
				CompanyStateService.setNapOpen(false)
				TownService.setPlacedLadder(nil, false)
				TicketService.syncVisuals()
				CompanyStateService.notify(player, "info", "Picked up ladder! Stow it back on the van roof rack [G].")
				return
			end

			if not CompanyStateService.hasLadder(player) then
				CompanyStateService.notify(player, "warn", "Need the yellow Extension Ladder! Press [G] at the Service Van roof rack.")
				return
			end
			local active = TicketService.getActivePreset()
			if not active or active.HouseId ~= houseId then
				local targetMsg = if active then ("Your active job is at " .. active.Address .. "!") else "Accept a dispatch ticket at the office first!"
				CompanyStateService.notify(player, "warn", targetMsg)
				return
			end
			if not CompanyStateService.isGateUnlocked() then
				CompanyStateService.notify(player, "warn", 'Shout "Ayo!" [E] at ' .. active.Address .. " gate first to make sure the client is home!")
				return
			end

			CompanyStateService.setPlayerLadder(player, false)
			CompanyStateService.setLadderPlaced(true, houseId)
			TownService.setPlacedLadder(houseId, true)
			TicketService.syncVisuals()
			CompanyStateService.notify(player, "success", "Ladder placed! Climb straight up to open Poste " .. hDef.NapLabel .. " [E].")
		elseif action == "TOGGLE_NAP" then
			local houseId = tostring(arg or "house_1")
			local hDef = Houses.Defs[houseId :: any] or Houses.Defs.house_1
			local active = TicketService.getActivePreset()
			if not active or active.HouseId ~= houseId or not CompanyStateService.isGateUnlocked() then
				CompanyStateService.notify(player, "warn", 'Shout "Ayo!" at the active client gate first!')
				return
			end
			if not CompanyStateService.isLadderPlaced() or CompanyStateService.getPlacedHouseId() ~= houseId then
				CompanyStateService.notify(player, "warn", "Place the extension ladder from the van roof to reach " .. hDef.NapLabel .. "!")
				return
			end
			local newOpen = not CompanyStateService.isNapOpen()
			CompanyStateService.setNapOpen(newOpen)
			TicketService.syncVisuals()
			CompanyStateService.notify(
				player,
				"info",
				if newOpen
					then ("Opened " .. hDef.NapLabel .. " splitter box. Press [R] to patch fiber!")
					else ("Closed " .. hDef.NapLabel .. " weatherproof cover.")
			)
		elseif action == "SHOUT_AYO" then
			TicketService.handleShoutAyo(player, tostring(arg or ""))
		elseif action == "SHOUT_AYO_NEIGHBOR" then
			local replies = {
				'Neighbor: "Ayo! Okay naman WiFi namin boss, sa kabilang lote po ata yung nag-ticket!"',
				'Neighbor: "Tao po? Wala po kaming tinawag na repair ngayon, check niyo address sa Dispatch!"',
				'Neighbor: "Sandali may niluluto ako! Hindi po dito yung sira ang internet!"',
			}
			CompanyStateService.notify(player, "info", 'You shouted "AYO! Tao po!" — ' .. replies[math.random(1, #replies)])
		elseif action == "TALK_NPC" then
			if type(arg) == "table" then
				DialogueService.openFor(player, arg)
			end
		elseif action == "OPEN_TICKET" then
			Net.getEvent("ShowTicketModal"):FireClient(player)
		elseif
			action == "INTERACT_ONT"
			or action == "INTERACT_ROUTER"
			or action == "INTERACT_FIBER"
			or action == "INTERACT_POWER"
			or action == "INTERACT_WAN"
			or action == "INTERACT_LAN_PC"
			or action == "INTERACT_LAN_TV"
		then
			tryStartWorkZoom(player, action, if type(arg) == "string" then arg else nil)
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
DialogueService.init()

TownService.build(handleWorldAction)
local world = TownService.getWorldFolder()
if world then
	VehicleService.spawnBasicVan(world, handleWorldAction)
	AmbientWorldService.start(world, handleWorldAction)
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
	AmbientWorldService.refreshPedestrians()
	TicketService.refreshPendingWithFriend()
end)

for _, player in ipairs(Players:GetPlayers()) do
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	FriendNpcService.loadFriendsFor(player)
end

TownService.spawnAmbientFriendNpcs()
TicketService.queueNextTicket()
print("[WiFi Service Simulator] Server v" .. Constants.VERSION .. " (Expanded Barangay, Ayo Gates & Live NPCs) initialized.")
