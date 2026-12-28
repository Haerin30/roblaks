--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))

export type FriendEntry = {
	Id: number,
	Name: string,
}

local FriendNpcService = {}

local cachedFriends: { FriendEntry } = {}
local nextIndex = 1
local loadedForAny = false
local loadedCallbacks: { () -> () } = {}

local function shuffle(list: { FriendEntry })
	for i = #list, 2, -1 do
		local j = math.random(1, i)
		list[i], list[j] = list[j], list[i]
	end
end

local function makeFallbackNpc(parent: Instance, name: string, floorPos: Vector3, lookAt: Vector3, shirtColor: Color3?): (Model, BasePart)
	local npc = Instance.new("Model")
	npc.Name = name

	local function part(pName: string, size: Vector3, yOffset: number, col: Color3, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Name = pName
		p.Size = size
		p.Color = col
		p.Material = Enum.Material.SmoothPlastic
		if shape then
			p.Shape = shape
		end
		p.Anchored = true
		p.CanCollide = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		local dirPos = Vector3.new(lookAt.X, floorPos.Y + yOffset, lookAt.Z)
		local myPos = Vector3.new(floorPos.X, floorPos.Y + yOffset, floorPos.Z)
		p.CFrame = CFrame.lookAt(myPos, dirPos)
		p.Parent = npc
		return p
	end

	local legs = part("Legs", Vector3.new(1.4, 2.2, 0.85), 1.1, Color3.fromRGB(48, 66, 98))
	local torso = part("Torso", Vector3.new(1.7, 2.1, 0.95), 3.25, shirtColor or Color3.fromRGB(224, 128, 64))
	part("Head", Vector3.new(1.2, 1.2, 1.2), 4.95, Color3.fromRGB(235, 198, 166), Enum.PartType.Ball)
	npc.PrimaryPart = legs
	npc.Parent = parent
	return npc, torso
end

function FriendNpcService.onLoaded(cb: () -> ())
	table.insert(loadedCallbacks, cb)
	if loadedForAny and #cachedFriends > 0 then
		task.spawn(cb)
	end
end

function FriendNpcService.loadFriendsFor(player: Player)
	-- Only fetch once per server session (or if cache is empty)
	if loadedForAny and #cachedFriends > 0 then
		return
	end

	task.spawn(function()
		local results: { FriendEntry } = {}

		-- 1. Try fetching the signed-in player's real Roblox friends list
		if player.UserId > 0 then
			local ok, pages = pcall(function()
				return Players:GetFriendsAsync(player.UserId)
			end)
			if ok and pages then
				local guard = 0
				while guard < 4 do
					guard += 1
					for _, item in ipairs(pages:GetCurrentPage()) do
						if item.Id and item.Id > 0 then
							table.insert(results, {
								Id = item.Id,
								Name = if item.DisplayName and item.DisplayName ~= "" then item.DisplayName else item.Username,
							})
						end
					end
					if pages.IsFinished or #results >= 40 then
						break
					end
					local nextOk = pcall(function()
						pages:AdvanceToNextPageAsync()
					end)
					if not nextOk then
						break
					end
				end
			end
		end

		-- 2. Include any manually pinned UserIds from Constants.PINNED_FRIEND_IDS
		for _, uid in ipairs(Constants.PINNED_FRIEND_IDS) do
			if uid > 0 then
				local ok, uname = pcall(function()
					return Players:GetNameFromUserIdAsync(uid)
				end)
				table.insert(results, {
					Id = uid,
					Name = if ok and uname then uname else ("Friend_" .. tostring(uid)),
				})
			end
		end

		if #results > 0 then
			shuffle(results)
			cachedFriends = results
			nextIndex = 1
			loadedForAny = true
			print(string.format("[FriendNpcService] Loaded %d Roblox friend(s) for NPCs!", #cachedFriends))
			for _, cb in ipairs(loadedCallbacks) do
				task.spawn(cb)
			end
		else
			print("[FriendNpcService] No Roblox friends fetched (offline/local test?) — using fallback NPCs.")
		end
	end)
end

function FriendNpcService.pickNextFriend(): FriendEntry?
	if #cachedFriends == 0 then
		return nil
	end
	local entry = cachedFriends[nextIndex]
	nextIndex = (nextIndex % #cachedFriends) + 1
	return entry
end

function FriendNpcService.spawnFriendRig(
	parent: Instance,
	modelName: string,
	floorPos: Vector3,
	lookAt: Vector3,
	friendInfo: FriendEntry?,
	fallbackShirtColor: Color3?
): (Model, BasePart, BasePart)
	if friendInfo and friendInfo.Id > 0 then
		local ok, rig = pcall(function()
			return Players:CreateHumanoidModelFromUserId(friendInfo.Id)
		end)
		if ok and rig then
			rig.Name = modelName
			local hum = rig:FindFirstChildOfClass("Humanoid")
			local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				-- Anchor root and disable collisions on accessories so NPCs stand crisply without jitter
				for _, desc in ipairs(rig:GetDescendants()) do
					if desc:IsA("BasePart") then
						desc.CanCollide = false
						desc.Anchored = (desc == root)
					elseif desc:IsA("Script") or desc:IsA("LocalScript") then
						desc:Destroy()
					end
				end
				if hum then
					hum.DisplayName = friendInfo.Name
					hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
					hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
					hum.WalkSpeed = 0
					hum.JumpPower = 0
				end

				rig.Parent = parent

				-- Place feet cleanly flush on floorPos.Y facing lookAt
				local bbCF, bbSize = rig:GetBoundingBox()
				local bottomOffset = root.Position.Y - (bbCF.Position.Y - bbSize.Y * 0.5)
				local targetY = floorPos.Y + math.max(2.0, bottomOffset)
				local myPos = Vector3.new(floorPos.X, targetY, floorPos.Z)
				local facePos = Vector3.new(lookAt.X, targetY, lookAt.Z)
				rig:PivotTo(CFrame.lookAt(myPos, facePos))

				local head = (rig:FindFirstChild("Head") :: BasePart?) or root
				local torso = (rig:FindFirstChild("UpperTorso") or rig:FindFirstChild("Torso") or root) :: BasePart
				return rig, torso, head
			else
				rig:Destroy()
			end
		end
	end

	-- Fallback stylized NPC when offline or testing in Local Server without UserIds
	local fbModel, fbTorso = makeFallbackNpc(parent, modelName, floorPos, lookAt, fallbackShirtColor)
	local fbHead = (fbModel:FindFirstChild("Head") :: BasePart?) or fbTorso
	return fbModel, fbTorso, fbHead
end

return FriendNpcService
