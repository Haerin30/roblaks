--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local NpcAnimator = require(script.Parent.NpcAnimator)

export type FriendEntry = {
	Id: number,
	Name: string,
}

local FriendNpcService = {}

local FALLBACK_NAMES = {
	"Kuya Jun",
	"Ate Marites",
	"Carlo",
	"Bea",
	"Mang Boy",
	"Jomar",
	"Ate Grace",
	"Miguel",
	"Tito Rey",
	"Clarisse",
}

local cachedFriends: { FriendEntry } = {}
local nextIndex = 1
local fallbackNameIdx = 1
local loadedForAny = false
local loadedCallbacks: { () -> () } = {}

local function shuffle(list: { FriendEntry })
	for i = #list, 2, -1 do
		local j = math.random(1, i)
		list[i], list[j] = list[j], list[i]
	end
end

-- Articulated Motor6D fallback rig so offline / Local Server NPCs have full walking, breathing & waving limb animations!
local function makeArticulatedFallbackNpc(
	parent: Instance,
	name: string,
	floorPos: Vector3,
	lookAt: Vector3,
	shirtColor: Color3?
): (Model, BasePart, BasePart)
	local npc = Instance.new("Model")
	npc.Name = name

	local skin = Color3.fromRGB(232, 192, 158)
	local pants = Color3.fromRGB(46, 62, 92)
	local shirt = shirtColor or Color3.fromRGB(58, 148, 214)

	local function makeLimb(pName: string, size: Vector3, col: Color3, anchored: boolean, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Name = pName
		p.Size = size
		p.Color = col
		p.Material = Enum.Material.SmoothPlastic
		if shape then
			p.Shape = shape
		end
		p.Anchored = anchored
		p.CanCollide = false
		p.Massless = not anchored
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = npc
		return p
	end

	local function attachMotor(mName: string, part0: BasePart, part1: BasePart, c0: CFrame, c1: CFrame)
		local m = Instance.new("Motor6D")
		m.Name = mName
		m.Part0 = part0
		m.Part1 = part1
		m.C0 = c0
		m.C1 = c1
		m.Parent = part1
	end

	-- FootOffset = 3.0 (Root center at Y = floor + 3.0; legs extend down 2.0 from hip at -1.0 -> feet touch floor + 0.0!)
	local root = makeLimb("HumanoidRootPart", Vector3.new(1.6, 2.0, 0.9), shirt, true)
	root.Transparency = 1
	local torso = makeLimb("UpperTorso", Vector3.new(1.75, 2.0, 0.92), shirt, false)
	local head = makeLimb("Head", Vector3.new(1.22, 1.22, 1.22), skin, false, Enum.PartType.Ball)
	local lArm = makeLimb("LeftUpperArm", Vector3.new(0.62, 1.85, 0.62), skin, false)
	local rArm = makeLimb("RightUpperArm", Vector3.new(0.62, 1.85, 0.62), skin, false)
	local lLeg = makeLimb("LeftUpperLeg", Vector3.new(0.76, 2.0, 0.78), pants, false)
	local rLeg = makeLimb("RightUpperLeg", Vector3.new(0.76, 2.0, 0.78), pants, false)

	-- Cute hair cap so direction is super readable
	local hair = makeLimb("Hair", Vector3.new(1.26, 0.48, 1.28), Color3.fromRGB(36, 32, 30), false)
	hair.CFrame = head.CFrame * CFrame.new(0, 0.42, 0.06)
	local hw = Instance.new("WeldConstraint")
	hw.Part0 = head
	hw.Part1 = hair
	hw.Parent = head

	attachMotor("Waist", root, torso, CFrame.new(0, 0, 0), CFrame.new(0, 0, 0))
	attachMotor("Neck", torso, head, CFrame.new(0, 1.05, 0), CFrame.new(0, -0.55, 0))
	attachMotor("LeftShoulder", torso, lArm, CFrame.new(-1.22, 0.82, 0), CFrame.new(0, 0.76, 0))
	attachMotor("RightShoulder", torso, rArm, CFrame.new(1.22, 0.82, 0), CFrame.new(0, 0.76, 0))
	attachMotor("LeftHip", torso, lLeg, CFrame.new(-0.44, -1.0, 0), CFrame.new(0, 1.0, 0))
	attachMotor("RightHip", torso, rLeg, CFrame.new(0.44, -1.0, 0), CFrame.new(0, 1.0, 0))

	npc.PrimaryPart = root
	npc:SetAttribute("FootOffset", 3.0)
	local startPos = Vector3.new(floorPos.X, floorPos.Y + 3.0, floorPos.Z)
	local facePos = Vector3.new(lookAt.X, floorPos.Y + 3.0, lookAt.Z)
	npc:PivotTo(CFrame.lookAt(startPos, facePos))
	npc.Parent = parent

	NpcAnimator.register(npc, floorPos, lookAt, "IDLE")
	return npc, torso, head
end

function FriendNpcService.onLoaded(cb: () -> ())
	table.insert(loadedCallbacks, cb)
	if loadedForAny and #cachedFriends > 0 then
		task.spawn(cb)
	end
end

function FriendNpcService.loadFriendsFor(player: Player)
	if loadedForAny and #cachedFriends > 0 then
		return
	end

	task.spawn(function()
		local results: { FriendEntry } = {}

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
			print("[FriendNpcService] No Roblox friends fetched (offline/local test?) — using articulated fallback NPCs.")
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

function FriendNpcService.pickFriendOrFallbackName(): (FriendEntry?, string)
	local f = FriendNpcService.pickNextFriend()
	if f then
		return f, f.Name
	end
	local name = FALLBACK_NAMES[fallbackNameIdx]
	fallbackNameIdx = (fallbackNameIdx % #FALLBACK_NAMES) + 1
	return nil, name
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

				local bbCF, bbSize = rig:GetBoundingBox()
				local bottomOffset = math.max(2.0, root.Position.Y - (bbCF.Position.Y - bbSize.Y * 0.5))
				rig:SetAttribute("FootOffset", bottomOffset)

				local targetY = floorPos.Y + bottomOffset
				local myPos = Vector3.new(floorPos.X, targetY, floorPos.Z)
				local facePos = Vector3.new(lookAt.X, targetY, lookAt.Z)
				rig:PivotTo(CFrame.lookAt(myPos, facePos))

				NpcAnimator.register(rig, floorPos, lookAt, "IDLE")

				local head = (rig:FindFirstChild("Head") :: BasePart?) or root
				local torso = (rig:FindFirstChild("UpperTorso") or rig:FindFirstChild("Torso") or root) :: BasePart
				return rig, torso, head
			else
				rig:Destroy()
			end
		end
	end

	return makeArticulatedFallbackNpc(parent, modelName, floorPos, lookAt, fallbackShirtColor)
end

return FriendNpcService
