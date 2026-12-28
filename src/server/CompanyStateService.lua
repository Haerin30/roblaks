--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Items = require(Shared:WaitForChild("Registries"):WaitForChild("Items"))
local ItemModels = require(Shared:WaitForChild("ItemModels"))

local CompanyStateService = {}

local cash: number = Constants.STARTING_CASH
local reputation: number = Constants.STARTING_REPUTATION
local jobsCompleted: number = 0
local vanLevel: number = Constants.STARTING_VAN_LEVEL
local branchStock: { [string]: number } = {}
local vanCargo: { [string]: number } = {}
local playerCarry: { [number]: { [string]: number } } = {}
local playerHasLadder: { [number]: boolean } = {}
local ladderPlaced = false
local placedHouseId: string? = nil
local napOpen = false
local gateUnlocked = false
local speedBoostUntil: { [number]: number } = {}

local extraSnapshotProvider: (() -> (any, any, any))? = nil

local function countMap(map: { [string]: number }): number
	local total = 0
	for _, v in pairs(map) do
		total += v
	end
	return total
end

local function cloneMap(map: { [string]: number }): { [string]: number }
	local copy: { [string]: number } = {}
	for k, v in pairs(map) do
		if v > 0 then
			copy[k] = v
		end
	end
	return copy
end

local function buildToolForItem(itemId: string, displayName: string, tooltip: string): Tool
	local tool = Instance.new("Tool")
	tool.Name = displayName
	tool.ToolTip = tooltip
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool:SetAttribute("ItemId", itemId)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.4, 0.4, 0.4)
	handle.CFrame = CFrame.new()
	handle.Transparency = 1
	handle.CanCollide = false
	handle.Massless = true
	handle.Anchored = false
	handle.Parent = tool

	local scale = if itemId == "tool_ladder" then 0.85 else 0.72
	local model = ItemModels.create(itemId, scale)
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") and desc.Name ~= "Root" then
			desc.Anchored = false
			desc.CanCollide = false
			desc.Massless = true
			desc.CastShadow = false
			desc.Parent = tool
			local w = Instance.new("WeldConstraint")
			w.Part0 = handle
			w.Part1 = desc
			w.Parent = handle
		end
	end
	model:Destroy()

	if itemId == "tool_ladder" then
		tool.Grip = CFrame.new(0, -0.35, 0.35) * CFrame.Angles(math.rad(-15), math.rad(90), 0)
	elseif itemId == "router_budget" then
		tool.Grip = CFrame.new(0, -0.15, 0.45) * CFrame.Angles(math.rad(10), math.rad(165), 0)
	else
		tool.Grip = CFrame.new(0, -0.15, 0.35) * CFrame.Angles(0, math.rad(165), 0)
	end

	return tool
end

local function findPlayerTool(player: Player, itemId: string): Tool?
	local bp = player:FindFirstChildOfClass("Backpack")
	if bp then
		for _, child in ipairs(bp:GetChildren()) do
			if child:IsA("Tool") and child:GetAttribute("ItemId") == itemId then
				return child
			end
		end
	end
	local char = player.Character
	if char then
		for _, child in ipairs(char:GetChildren()) do
			if child:IsA("Tool") and child:GetAttribute("ItemId") == itemId then
				return child
			end
		end
	end
	return nil
end

function CompanyStateService.syncToolsFor(player: Player)
	local bp = player:FindFirstChildOfClass("Backpack")
	if not bp then
		return
	end
	local carry = playerCarry[player.UserId] or {}

	-- Sync every hardware & cable item into the native Roblox hotbar
	for _, id in ipairs(Items.Order) do
		local qty = carry[id] or 0
		local existing = findPlayerTool(player, id)
		if qty > 0 then
			local def = Items.Defs[id]
			local label = if qty > 1 then string.format("%s x%d", def.ShortName, qty) else def.ShortName
			if existing then
				existing.Name = label
			else
				local tool = buildToolForItem(id, label, def.Name)
				tool.Parent = bp
			end
		elseif existing then
			existing:Destroy()
		end
	end

	-- Sync reusable Extension Ladder into native Roblox hotbar
	local hasLad = playerHasLadder[player.UserId] == true
	local existingLad = findPlayerTool(player, "tool_ladder")
	if hasLad then
		if not existingLad then
			local tool = buildToolForItem("tool_ladder", "Ext. Ladder", "Yellow Extension Ladder (Place at Poste NAP-01)")
			tool.Parent = bp
		end
	elseif existingLad then
		existingLad:Destroy()
	end
end

function CompanyStateService.init()
	for _, id in ipairs(Items.Order) do
		local def = Items.Defs[id]
		branchStock[id] = def.StarterStock
	end
	local function hookPlayer(player: Player)
		if not playerCarry[player.UserId] then
			playerCarry[player.UserId] = {}
		end
		player.CharacterAdded:Connect(function()
			task.defer(function()
				CompanyStateService.syncToolsFor(player)
			end)
		end)
		if player.Character then
			task.defer(function()
				CompanyStateService.syncToolsFor(player)
			end)
		end
	end
	Players.PlayerAdded:Connect(hookPlayer)
	for _, p in ipairs(Players:GetPlayers()) do
		hookPlayer(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		local carry = playerCarry[player.UserId]
		if carry then
			-- Anti-loss guarantee: return carried hardware to branch stock when a player leaves
			for itemId, qty in pairs(carry) do
				if qty > 0 then
					branchStock[itemId] = (branchStock[itemId] or 0) + qty
				end
			end
			playerCarry[player.UserId] = nil
			playerHasLadder[player.UserId] = nil
			CompanyStateService.broadcast()
		end
	end)
end

function CompanyStateService.setExtraSnapshotProvider(provider: () -> (any, any, any))
	extraSnapshotProvider = provider
end

function CompanyStateService.getCash(): number
	return cash
end

function CompanyStateService.getReputation(): number
	return reputation
end

function CompanyStateService.getBranchStock(itemId: string): number
	return branchStock[itemId] or 0
end

function CompanyStateService.addCash(delta: number)
	cash = math.max(0, cash + delta)
end

function CompanyStateService.addReputation(delta: number)
	reputation = math.max(0, reputation + delta)
end

function CompanyStateService.incrementJobsCompleted()
	jobsCompleted += 1
end

function CompanyStateService.getCarry(player: Player): { [string]: number }
	local carry = playerCarry[player.UserId]
	if not carry then
		carry = {}
		playerCarry[player.UserId] = carry
	end
	return carry
end

function CompanyStateService.hasCarry(player: Player, itemId: string): boolean
	return (CompanyStateService.getCarry(player)[itemId] or 0) > 0
end

function CompanyStateService.consumeCarry(player: Player, itemId: string): boolean
	local carry = CompanyStateService.getCarry(player)
	local qty = carry[itemId] or 0
	if qty <= 0 then
		return false
	end
	if qty == 1 then
		carry[itemId] = nil
	else
		carry[itemId] = qty - 1
	end
	CompanyStateService.syncToolsFor(player)
	CompanyStateService.broadcast()
	return true
end

function CompanyStateService.takeFromBranch(player: Player, itemId: string): (boolean, string)
	local def = Items.Defs[itemId]
	if not def then
		return false, "Unknown item."
	end
	local stock = branchStock[itemId] or 0
	if stock <= 0 then
		return false, "Out of stock! Press R to buy 1 (" .. def.ShortName .. ", $" .. def.Cost .. ")."
	end
	local carry = CompanyStateService.getCarry(player)
	if countMap(carry) >= Constants.MAX_CARRY_ITEMS then
		return false, "Hands full (" .. Constants.MAX_CARRY_ITEMS .. " max). Load into Van or return items."
	end
	branchStock[itemId] = stock - 1
	carry[itemId] = (carry[itemId] or 0) + 1
	CompanyStateService.syncToolsFor(player)
	CompanyStateService.broadcast()
	return true, "Picked up " .. def.ShortName .. " (" .. carry[itemId] .. " carried)."
end

function CompanyStateService.buyToBranch(itemId: string): (boolean, string)
	local def = Items.Defs[itemId]
	if not def then
		return false, "Unknown item."
	end
	if cash < def.Cost then
		return false, "Need $" .. def.Cost .. " to buy " .. def.ShortName .. "."
	end
	cash -= def.Cost
	branchStock[itemId] = (branchStock[itemId] or 0) + 1
	CompanyStateService.broadcast()
	return true, "Bought 1 " .. def.ShortName .. " for $" .. def.Cost .. " (Stock: " .. branchStock[itemId] .. ")."
end

function CompanyStateService.returnAllCarry(player: Player): (boolean, string)
	local carry = CompanyStateService.getCarry(player)
	local returned = 0
	for itemId, qty in pairs(carry) do
		if qty > 0 then
			branchStock[itemId] = (branchStock[itemId] or 0) + qty
			returned += qty
		end
	end
	playerCarry[player.UserId] = {}
	if returned == 0 then
		return false, "You aren't carrying any items."
	end
	CompanyStateService.syncToolsFor(player)
	CompanyStateService.broadcast()
	return true, "Returned " .. returned .. " item(s) to branch stock."
end

function CompanyStateService.loadCarryIntoVan(player: Player): (boolean, string)
	local carry = CompanyStateService.getCarry(player)
	local carryCount = countMap(carry)
	if carryCount == 0 then
		return false, "Nothing in hand to load into the van."
	end
	local space = Constants.VAN_CARGO_CAPACITY - countMap(vanCargo)
	if space <= 0 then
		return false, "Van cargo rack is full (" .. Constants.VAN_CARGO_CAPACITY .. "/" .. Constants.VAN_CARGO_CAPACITY .. ")."
	end
	local moved = 0
	for _, id in ipairs(Items.Order) do
		local qty = carry[id] or 0
		if qty > 0 and space > 0 then
			local take = math.min(qty, space)
			vanCargo[id] = (vanCargo[id] or 0) + take
			carry[id] = if qty - take > 0 then qty - take else nil
			moved += take
			space -= take
		end
	end
	CompanyStateService.syncToolsFor(player)
	CompanyStateService.broadcast()
	return true, "Loaded " .. moved .. " item(s) into the Service Van."
end

function CompanyStateService.takeFromVanToCarry(player: Player): (boolean, string)
	local carry = CompanyStateService.getCarry(player)
	local space = Constants.MAX_CARRY_ITEMS - countMap(carry)
	if space <= 0 then
		return false, "Hands full (" .. Constants.MAX_CARRY_ITEMS .. " max)."
	end
	if countMap(vanCargo) == 0 then
		return false, "Service Van cargo rack is empty."
	end
	local moved = 0
	for _, id in ipairs(Items.Order) do
		local qty = vanCargo[id] or 0
		if qty > 0 and space > 0 then
			local take = math.min(qty, space)
			carry[id] = (carry[id] or 0) + take
			vanCargo[id] = if qty - take > 0 then qty - take else nil
			moved += take
			space -= take
		end
	end
	CompanyStateService.syncToolsFor(player)
	CompanyStateService.broadcast()
	return true, "Took " .. moved .. " item(s) from the Service Van."
end

function CompanyStateService.hasLadder(player: Player): boolean
	return playerHasLadder[player.UserId] == true
end

function CompanyStateService.anyoneHasLadder(): boolean
	for _, v in pairs(playerHasLadder) do
		if v then
			return true
		end
	end
	return false
end

function CompanyStateService.setPlayerLadder(player: Player, val: boolean)
	playerHasLadder[player.UserId] = if val then true else nil
	CompanyStateService.syncToolsFor(player)
	CompanyStateService.broadcast()
end

function CompanyStateService.isLadderPlaced(): boolean
	return ladderPlaced
end

function CompanyStateService.getPlacedHouseId(): string?
	return placedHouseId
end

function CompanyStateService.setLadderPlaced(val: boolean, houseId: string?)
	ladderPlaced = val
	placedHouseId = if val then houseId else nil
	CompanyStateService.broadcast()
end

function CompanyStateService.isNapOpen(): boolean
	return napOpen
end

function CompanyStateService.setNapOpen(val: boolean)
	napOpen = val
	CompanyStateService.broadcast()
end

function CompanyStateService.isGateUnlocked(): boolean
	return gateUnlocked
end

function CompanyStateService.setGateUnlocked(val: boolean)
	gateUnlocked = val
	CompanyStateService.broadcast()
end

function CompanyStateService.buyMeriendaBoost(player: Player, itemName: string, cost: number): (boolean, string)
	if cash < cost then
		return false, "Need $" .. tostring(cost) .. " for " .. itemName .. "!"
	end
	cash -= cost
	local expires = os.clock() + Constants.BOOST_DURATION
	speedBoostUntil[player.UserId] = expires
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = Constants.BOOST_WALK_SPEED
	end
	task.delay(Constants.BOOST_DURATION, function()
		if speedBoostUntil[player.UserId] == expires then
			local c = player.Character
			local h = c and c:FindFirstChildOfClass("Humanoid")
			if h and h.WalkSpeed > 0 then
				h.WalkSpeed = Constants.BASE_WALK_SPEED
			end
		end
	end)
	CompanyStateService.broadcast()
	return true, "Refreshing " .. itemName .. "! (+WalkSpeed boost for " .. Constants.BOOST_DURATION .. "s)"
end

function CompanyStateService.buildSnapshotFor(player: Player): Types.CompanySnapshot
	local carry = CompanyStateService.getCarry(player)
	local pending, active, led = nil, nil, nil
	if extraSnapshotProvider then
		pending, active, led = extraSnapshotProvider()
	end
	return {
		Version = Constants.VERSION,
		Cash = cash,
		Reputation = reputation,
		JobsCompleted = jobsCompleted,
		VanLevel = vanLevel,
		BranchStock = cloneMap(branchStock),
		VanCargo = cloneMap(vanCargo),
		Carry = cloneMap(carry),
		CarryCount = countMap(carry),
		CarryLimit = Constants.MAX_CARRY_ITEMS,
		VanCargoCount = countMap(vanCargo),
		VanCargoLimit = Constants.VAN_CARGO_CAPACITY,
		PendingTicket = pending,
		ActiveTicket = active,
		LedState = led,
		HasLadder = playerHasLadder[player.UserId] == true,
		LadderPlaced = ladderPlaced,
		PlacedHouseId = placedHouseId,
		NapOpen = napOpen,
		GateUnlocked = gateUnlocked,
	}
end

function CompanyStateService.sendSnapshot(player: Player)
	local ev = Net.getEvent("StateUpdated")
	ev:FireClient(player, CompanyStateService.buildSnapshotFor(player))
end

function CompanyStateService.broadcast()
	local ev = Net.getEvent("StateUpdated")
	for _, player in ipairs(Players:GetPlayers()) do
		ev:FireClient(player, CompanyStateService.buildSnapshotFor(player))
	end
end

function CompanyStateService.notify(player: Player?, kind: string, text: string)
	local ev = Net.getEvent("Notification")
	local payload = { Kind = kind, Text = text }
	if player then
		ev:FireClient(player, payload)
	else
		ev:FireAllClients(payload)
	end
end

return CompanyStateService
