--!strict
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local Items = require(Shared:WaitForChild("Registries"):WaitForChild("Items"))
local ItemModels = require(Shared:WaitForChild("ItemModels"))
local FriendNpcService = require(script.Parent.FriendNpcService)

local TownService = {}

local worldFolder: Folder? = nil
local cableFolder: Folder? = nil
local ladderFolder: Folder? = nil
local walkInNpc: Model? = nil
local homeownerNpc: Model? = nil
local dispatcherNpc: Model? = nil
local sariKeeperNpc: Model? = nil

local refs: { [string]: any } = {}
local ledParts: { [string]: BasePart } = {}
local portPrompts: { [string]: ProximityPrompt } = {}

local function setupAtmosphere()
	for _, old in ipairs(Lighting:GetChildren()) do
		if old:IsA("Atmosphere") or old:IsA("BloomEffect") or old:IsA("ColorCorrectionEffect") then
			old:Destroy()
		end
	end
	Lighting.ClockTime = 15.6
	Lighting.Brightness = 2.75
	Lighting.Ambient = Color3.fromRGB(118, 122, 132)
	Lighting.OutdoorAmbient = Color3.fromRGB(148, 154, 166)
	Lighting.GlobalShadows = true
	Lighting.EnvironmentDiffuseScale = 0.65
	Lighting.EnvironmentSpecularScale = 0.45

	local atmo = Instance.new("Atmosphere")
	atmo.Density = 0.25
	atmo.Offset = 0.22
	atmo.Color = Color3.fromRGB(218, 232, 248)
	atmo.Decay = Color3.fromRGB(172, 192, 218)
	atmo.Glare = 0.28
	atmo.Haze = 0.9
	atmo.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.3
	bloom.Size = 16
	bloom.Threshold = 1.05
	bloom.Parent = Lighting

	local cc = Instance.new("ColorCorrectionEffect")
	cc.Saturation = 0.18
	cc.Contrast = 0.08
	cc.TintColor = Color3.fromRGB(255, 249, 238)
	cc.Parent = Lighting
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	canCollide: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = if canCollide == nil then true else canCollide
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function makeWedge(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Size = size
	w.CFrame = cf
	w.Anchored = true
	w.CanCollide = true
	w.Color = color
	w.Material = material or Enum.Material.SmoothPlastic
	w.Parent = parent
	return w
end

local function makeSign(parent: BasePart, text: string, face: Enum.NormalId, textColor: Color3?, bgColor: Color3?, fontSize: number?)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 42
	sg.Parent = parent

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = if bgColor then 0 else 1
	label.BackgroundColor3 = bgColor or Color3.new(0, 0, 0)
	label.Text = text
	label.TextColor3 = textColor or Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = if fontSize then false else true
	if fontSize then
		label.TextSize = fontSize
	end
	label.Parent = sg
	return label
end

local function makeBillboard(parent: BasePart, text: string, color: Color3, offsetY: number?, maxDist: number?)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(0, 155, 0, 28)
	bb.StudsOffset = Vector3.new(0, offsetY or 2.0, 0)
	bb.MaxDistance = maxDist or 24
	bb.AlwaysOnTop = false
	bb.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(16, 22, 32)
	lbl.BackgroundTransparency = 0.2
	lbl.Text = text
	lbl.TextColor3 = color
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 12
	lbl.Parent = bb

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = lbl
	return lbl
end

local function makePrompt(
	parent: BasePart,
	name: string,
	actionText: string,
	objectText: string,
	keyCode: Enum.KeyCode?,
	holdDuration: number?,
	maxDist: number?
): ProximityPrompt
	local pp = Instance.new("ProximityPrompt")
	pp.Name = name
	pp.ActionText = actionText
	pp.ObjectText = objectText
	pp.KeyboardKeyCode = keyCode or Enum.KeyCode.E
	pp.HoldDuration = holdDuration or 0
	pp.MaxActivationDistance = maxDist or Constants.INTERACT_DISTANCE
	pp.RequiresLineOfSight = false
	pp.Parent = parent
	return pp
end

-- Real cut-out see-through wall section with flush window frame, sill, mullions & outward security grilles (ZERO overlap!)
-- Local -Z of wallCF must point OUTWARD from the building!
local function addWallWithWindow(
	parent: Instance,
	name: string,
	wallCF: CFrame,
	totalWidth: number,
	wallHeight: number,
	wallThick: number,
	winW: number,
	winH: number,
	winYOffset: number,
	wallColor: Color3,
	frameColor: Color3,
	withGrille: boolean?
)
	local botEdge = -wallHeight * 0.5
	local topEdge = wallHeight * 0.5
	local winBot = winYOffset - winH * 0.5
	local winTop = winYOffset + winH * 0.5

	local botH = winBot - botEdge
	local topH = topEdge - winTop
	local sideW = (totalWidth - winW) * 0.5

	-- Lower wall below window
	if botH > 0.05 then
		makePart(parent, name .. "_Bot", Vector3.new(totalWidth, botH, wallThick), wallCF * CFrame.new(0, botEdge + botH * 0.5, 0), wallColor)
	end
	-- Upper wall above window
	if topH > 0.05 then
		makePart(parent, name .. "_Top", Vector3.new(totalWidth, topH, wallThick), wallCF * CFrame.new(0, topEdge - topH * 0.5, 0), wallColor)
	end
	-- Left & right piers strictly matching window height
	if sideW > 0.05 then
		makePart(parent, name .. "_PierL", Vector3.new(sideW, winH, wallThick), wallCF * CFrame.new(-(winW * 0.5 + sideW * 0.5), winYOffset, 0), wallColor)
		makePart(parent, name .. "_PierR", Vector3.new(sideW, winH, wallThick), wallCF * CFrame.new(winW * 0.5 + sideW * 0.5, winYOffset, 0), wallColor)
	end

	-- Flush frame sitting strictly INSIDE the opening (frameThick = 0.22)
	local fT = 0.22
	local fD = wallThick + 0.10
	local innerW = winW - fT * 2
	local innerH = winH - fT * 2
	makePart(parent, name .. "_FrameTop", Vector3.new(winW, fT, fD), wallCF * CFrame.new(0, winTop - fT * 0.5, 0), frameColor)
	makePart(parent, name .. "_FrameBot", Vector3.new(winW, fT, fD + 0.24), wallCF * CFrame.new(0, winBot + fT * 0.5, -0.10), frameColor)
	makePart(parent, name .. "_FrameL", Vector3.new(fT, innerH, fD), wallCF * CFrame.new(-winW * 0.5 + fT * 0.5, winYOffset, 0), frameColor)
	makePart(parent, name .. "_FrameR", Vector3.new(fT, innerH, fD), wallCF * CFrame.new(winW * 0.5 - fT * 0.5, winYOffset, 0), frameColor)

	-- Center glass & subtle cross mullions inside the inner opening
	local glass = makePart(parent, name .. "_Glass", Vector3.new(innerW, innerH, 0.10), wallCF * CFrame.new(0, winYOffset, 0), Color3.fromRGB(152, 206, 240), Enum.Material.Glass, false)
	glass.Transparency = 0.52
	makePart(parent, name .. "_MullV", Vector3.new(0.10, innerH, 0.16), wallCF * CFrame.new(0, winYOffset, 0), frameColor, nil, false)
	makePart(parent, name .. "_MullH", Vector3.new(innerW, 0.10, 0.13), wallCF * CFrame.new(0, winYOffset, 0), frameColor, nil, false)

	-- Outward-facing Philippine steel security grille bars (local -Z = exterior!)
	if withGrille then
		local gCol = Color3.fromRGB(36, 42, 48)
		local gz = -wallThick * 0.5 - 0.12
		for bx = -innerW * 0.36, innerW * 0.36 + 0.01, innerW * 0.24 do
			makePart(parent, name .. "_Grille", Vector3.new(0.07, innerH, 0.07), wallCF * CFrame.new(bx, winYOffset, gz), gCol, Enum.Material.Metal, false)
		end
	end
end

local function addWireSpan(parent: Instance, name: string, a: Vector3, b: Vector3, sag: number, color: Color3, thickness: number?)
	local mid = (a + b) * 0.5 - Vector3.new(0, sag, 0)
	local q1 = a:Lerp(mid, 0.5) - Vector3.new(0, sag * 0.22, 0)
	local q2 = mid:Lerp(b, 0.5) - Vector3.new(0, sag * 0.22, 0)
	local pts = { a, q1, mid, q2, b }
	local th = thickness or 0.08
	for i = 1, #pts - 1 do
		local p1, p2 = pts[i], pts[i + 1]
		makePart(parent, name .. "_" .. i, Vector3.new(th, th, (p2 - p1).Magnitude), CFrame.lookAt((p1 + p2) * 0.5, p2), color, nil, false)
	end
end

local function addCoconutPalm(parent: Instance, pos: Vector3, scale: number, leanYawDeg: number)
	local leanCF = CFrame.new(pos) * CFrame.Angles(0, math.rad(leanYawDeg), 0)
	local segs = 6
	local curPos = pos
	local segLen = 2.6 * scale
	local curPitch = 0.06
	for i = 1, segs do
		local dir = (leanCF * CFrame.Angles(curPitch, 0, 0)).UpVector
		local nextPos = curPos + dir * segLen
		local width = (1.15 - i * 0.09) * scale
		makePart(parent, "PalmSeg" .. i, Vector3.new(width, segLen + 0.08, width), CFrame.lookAt((curPos + nextPos) * 0.5, nextPos) * CFrame.Angles(math.rad(90), 0, 0), Color3.fromRGB(132, 96, 66), Enum.Material.Wood)
		curPos = nextPos
		curPitch += 0.065
	end
	for i = 0, 2 do
		local a = i * (math.pi * 2 / 3)
		local nut = makePart(parent, "Coconut" .. i, Vector3.new(0.75 * scale, 0.75 * scale, 0.75 * scale), CFrame.new(curPos + Vector3.new(math.cos(a) * 0.72 * scale, -0.5 * scale, math.sin(a) * 0.72 * scale)), Color3.fromRGB(98, 72, 42), nil, false)
		nut.Shape = Enum.PartType.Ball
	end
	for i = 0, 6 do
		local yaw = i * (math.pi * 2 / 7)
		local frondBase = CFrame.new(curPos) * CFrame.Angles(0, yaw, 0)
		makePart(parent, "FrondA" .. i, Vector3.new(0.95 * scale, 0.16 * scale, 4.1 * scale), frondBase * CFrame.Angles(math.rad(16), 0, 0) * CFrame.new(0, 0, -2.15 * scale), Color3.fromRGB(62, 148, 66), nil, false)
		makePart(parent, "FrondB" .. i, Vector3.new(0.70 * scale, 0.14 * scale, 3.3 * scale), frondBase * CFrame.Angles(math.rad(16), 0, 0) * CFrame.new(0, 0, -4.2 * scale) * CFrame.Angles(math.rad(-32), 0, 0) * CFrame.new(0, 0, -1.6 * scale), Color3.fromRGB(78, 168, 76), nil, false)
	end
end

local function addTropicalTree(parent: Instance, pos: Vector3, scale: number)
	local trunk = makePart(parent, "Trunk", Vector3.new(4.6 * scale, 1.15 * scale, 1.15 * scale), CFrame.new(pos + Vector3.new(0, 2.3 * scale, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(112, 76, 52), Enum.Material.Wood)
	trunk.Shape = Enum.PartType.Cylinder
	local puffs = {
		{ Vector3.new(0, 5.6, 0), 4.8, Color3.fromRGB(68, 148, 66) },
		{ Vector3.new(1.8, 5.0, 0.8), 3.4, Color3.fromRGB(58, 134, 62) },
		{ Vector3.new(-1.6, 5.2, -0.8), 3.5, Color3.fromRGB(84, 164, 74) },
		{ Vector3.new(0.2, 7.3, 0.2), 3.2, Color3.fromRGB(98, 178, 82) },
	}
	for i, pf in ipairs(puffs) do
		local b = makePart(parent, "Leaf" .. i, Vector3.new(pf[2] * scale, pf[2] * scale * 0.82, pf[2] * scale), CFrame.new(pos + pf[1] * scale), pf[3], nil, false)
		b.Shape = Enum.PartType.Ball
	end
end

local function addPottedPlant(parent: Instance, pos: Vector3)
	local pot = makePart(parent, "PlantPot", Vector3.new(1.3, 1.35, 1.35), CFrame.new(pos + Vector3.new(0, 0.65, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(186, 108, 74))
	pot.Shape = Enum.PartType.Cylinder
	local soil = makePart(parent, "Soil", Vector3.new(0.10, 1.05, 1.05), CFrame.new(pos + Vector3.new(0, 1.35, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(72, 54, 42))
	soil.Shape = Enum.PartType.Cylinder
	for i = 0, 4 do
		local a = i * (math.pi * 2 / 5)
		makePart(parent, "Leaf", Vector3.new(0.42, 1.55, 0.18), CFrame.new(pos + Vector3.new(math.cos(a) * 0.36, 2.02, math.sin(a) * 0.36)) * CFrame.Angles(math.sin(a) * 0.45, a, -math.cos(a) * 0.45), Color3.fromRGB(68, 152, 82), nil, false)
	end
end

local function makeLed(parent: Instance, name: string, cf: CFrame): BasePart
	local led = makePart(parent, name, Vector3.new(0.16, 0.16, 0.16), cf, Constants.LED_COLORS.OFF, Enum.Material.Neon, false)
	led.Shape = Enum.PartType.Ball
	return led
end

local function drawRoutedCable(
	parent: Instance,
	name: string,
	points: { Vector3 },
	color: Color3,
	condition: Types.CableCondition,
	faultIdx: number,
	actionId: string,
	objectLabel: string,
	onAction: (Player, string, any?) -> (),
	hasActiveTicket: boolean,
	skipNodePrompt: boolean?
)
	local thickness = 0.11
	local mat = Enum.Material.SmoothPlastic
	local transparency = 0
	local drawColor = color

	if condition == "MISSING" then
		drawColor = color
		mat = Enum.Material.Neon
		transparency = 0.72
		thickness = 0.08
	elseif condition == "LOOSE" then
		drawColor = color:Lerp(Constants.LED_COLORS.AMBER, 0.45)
	end

	for i = 1, #points - 1 do
		local a = points[i]
		local b = points[i + 1]
		local isFaultSeg = (condition == "CUT") and (i == faultIdx)
		local segLen = (b - a).Magnitude
		if segLen > 0.05 then
			if isFaultSeg then
				local gapA = a:Lerp(b, 0.36)
				local gapB = a:Lerp(b, 0.64)
				makePart(parent, name .. "_CutA", Vector3.new(thickness, thickness, (gapA - a).Magnitude), CFrame.lookAt((a + gapA) * 0.5, gapA), color, mat, false)
				makePart(parent, name .. "_CutB", Vector3.new(thickness, thickness, (b - gapB).Magnitude), CFrame.lookAt((gapB + b) * 0.5, b), color, mat, false)
				local spark = makePart(parent, name .. "_FaultSpark", Vector3.new(0.42, 0.42, 0.42), CFrame.new((gapA + gapB) * 0.5), Constants.LED_COLORS.RED, Enum.Material.Neon, false)
				spark.Shape = Enum.PartType.Ball
			else
				local p = makePart(parent, name .. "_Seg" .. i, Vector3.new(thickness, thickness, segLen), CFrame.lookAt((a + b) * 0.5, b), drawColor, mat, false)
				p.Transparency = transparency
				if i < #points - 1 then
					local j = makePart(parent, name .. "_J" .. i, Vector3.new(thickness * 1.15, thickness * 1.15, thickness * 1.15), CFrame.new(b), drawColor, mat, false)
					j.Shape = Enum.PartType.Ball
					j.Transparency = transparency
				end
			end
		end
	end

	if hasActiveTicket and not skipNodePrompt then
		local fi = math.clamp(faultIdx, 1, #points - 1)
		local anchorPos = (points[fi] + points[fi + 1]) * 0.5
		if condition == "LOOSE" then
			anchorPos = points[#points]
		end
		local markerColor =
			if condition == "CUT" then Constants.LED_COLORS.RED
			elseif condition == "LOOSE" then Constants.LED_COLORS.AMBER
			elseif condition == "MISSING" then color
			else Constants.LED_COLORS.GREEN

		local node = makePart(parent, name .. "_Node", Vector3.new(0.36, 0.36, 0.36), CFrame.new(anchorPos), markerColor, Enum.Material.Neon, false)
		node.Shape = Enum.PartType.Ball
		node.Transparency = if condition == "OK" then 0.65 else 0.1

		if condition ~= "OK" then
			local actText =
				if condition == "LOOSE" then "Reseat " .. objectLabel .. " (Free)"
				elseif condition == "CUT" then "Replace Cut " .. objectLabel .. " (1x)"
				else "Run " .. objectLabel .. " (1x)"
			local pp = makePrompt(node, name .. "_Prompt", actText, objectLabel, Enum.KeyCode.E, 0.25, 10)
			pp.Triggered:Connect(function(player)
				onAction(player, actionId)
			end)
		end
	end
end

-- ===== PHILIPPINE CONCRETE UTILITY POSTS ("POSTE") + RECESSED NAP-01 BOX =====
local function buildPhilippinePoles(parent: Instance, onAction: (Player, string, any?) -> ())
	local polesFolder = Instance.new("Folder")
	polesFolder.Name = "UtilityPosts"
	polesFolder.Parent = parent

	local postXs = { -32, -6, 17.2, 48 }
	local postZ = 11.4
	local concrete = Color3.fromRGB(168, 170, 172)
	local darkSteel = Color3.fromRGB(54, 60, 68)

	for idx, px in ipairs(postXs) do
		makePart(polesFolder, "PostBase" .. idx, Vector3.new(1.25, 10, 1.25), CFrame.new(px, 5.0, postZ), concrete, Enum.Material.Concrete)
		makePart(polesFolder, "PostTop" .. idx, Vector3.new(0.95, 11.5, 0.95), CFrame.new(px, 15.75, postZ), concrete, Enum.Material.Concrete)
		-- Hazard stripes proud of PostBase (1.31 vs 1.25) and stacked cleanly without touching each other
		makePart(polesFolder, "HazardY" .. idx, Vector3.new(1.31, 1.4, 1.31), CFrame.new(px, 2.2, postZ), Color3.fromRGB(242, 198, 42))
		makePart(polesFolder, "HazardB" .. idx, Vector3.new(1.31, 0.55, 1.31), CFrame.new(px, 3.175, postZ), Color3.fromRGB(32, 34, 38))
		-- Upper power crossarm flush on front of PostTop
		makePart(polesFolder, "CrossArm" .. idx, Vector3.new(0.32, 0.40, 6.2), CFrame.new(px + 0.64, 19.6, postZ), darkSteel, Enum.Material.Metal)
		for _, iz in ipairs({ -2.4, 0, 2.4 }) do
			makePart(polesFolder, "Ins" .. idx, Vector3.new(0.30, 0.50, 0.30), CFrame.new(px + 0.64, 20.05, postZ + iz), Color3.fromRGB(235, 240, 245))
		end
		makePart(polesFolder, "TelcoClamp" .. idx, Vector3.new(1.12, 0.30, 1.12), CFrame.new(px, 13.8, postZ), darkSteel, Enum.Material.Metal)
		-- Spare black figure-8 fiber slack coil cleanly beside pole
		local coil = makePart(polesFolder, "FiberLoop" .. idx, Vector3.new(0.18, 2.1, 2.1), CFrame.new(px + 0.85, 13.4, postZ + 0.55), Color3.fromRGB(26, 28, 32), nil, false)
		coil.Shape = Enum.PartType.Cylinder
	end

	for i = 1, #postXs - 1 do
		local x1, x2 = postXs[i], postXs[i + 1]
		for _, iz in ipairs({ -2.4, 0, 2.4 }) do
			addWireSpan(polesFolder, "PwrWire" .. i, Vector3.new(x1 + 0.64, 20.3, postZ + iz), Vector3.new(x2 + 0.64, 20.3, postZ + iz), 1.4, Color3.fromRGB(36, 38, 42), 0.08)
		end
		addWireSpan(polesFolder, "TelcoMain" .. i, Vector3.new(x1, 13.8, postZ + 0.65), Vector3.new(x2, 13.8, postZ + 0.65), 1.65, Color3.fromRGB(22, 24, 28), 0.14)
		addWireSpan(polesFolder, "TelcoSub" .. i, Vector3.new(x1, 13.2, postZ + 0.58), Vector3.new(x2, 13.4, postZ + 0.58), 2.15, Color3.fromRGB(30, 34, 40), 0.09)
		addWireSpan(polesFolder, "TelcoDrop" .. i, Vector3.new(x1, 12.6, postZ + 0.55), Vector3.new(x2, 12.8, postZ + 0.55), 2.45, Color3.fromRGB(24, 26, 30), 0.07)
	end

	-- Corner Philippine street sign cleanly on North face of Post 2 (Z = 11.4 - 0.625 - 0.12 = 10.65)
	local signPole = makePart(polesFolder, "StreetSignBoard", Vector3.new(4.8, 0.95, 0.16), CFrame.new(-6, 9.2, postZ - 0.72), Color3.fromRGB(28, 118, 62))
	makeSign(signPole, "MAPLE ST  •  BRGY. SAN ISIDRO", Enum.NormalId.Front, Color3.new(1, 1, 1))

	-- ===== HIGH-UP HOLLOW RECESSED NAP-01 BOX (Zero Z-fighting, ports safely recessed behind closed door!) =====
	local napX, napY = 17.2, 11.8
	-- Pole South face is at Z = 11.875. Backplate: Z = 11.88..12.02. Cavity walls: Z = 12.02..12.58. Door: Z = 12.59..12.73.
	local napBack = makePart(polesFolder, "NapBoxBack", Vector3.new(1.86, 2.36, 0.14), CFrame.new(napX, napY, 11.95), Color3.fromRGB(48, 54, 62), Enum.Material.Metal)
	makePart(polesFolder, "NapWallTop", Vector3.new(1.86, 0.12, 0.56), CFrame.new(napX, napY + 1.12, 12.30), Color3.fromRGB(48, 54, 62), Enum.Material.Metal)
	makePart(polesFolder, "NapWallBot", Vector3.new(1.86, 0.12, 0.56), CFrame.new(napX, napY - 1.12, 12.30), Color3.fromRGB(48, 54, 62), Enum.Material.Metal)
	makePart(polesFolder, "NapWallL", Vector3.new(0.12, 2.12, 0.56), CFrame.new(napX - 0.87, napY, 12.30), Color3.fromRGB(48, 54, 62), Enum.Material.Metal)
	makePart(polesFolder, "NapWallR", Vector3.new(0.12, 2.12, 0.56), CFrame.new(napX + 0.87, napY, 12.30), Color3.fromRGB(48, 54, 62), Enum.Material.Metal)

	-- Recessed interior splitter panel + green SC/APC ports + status LED (Z = 12.04..12.30, 0.29 studs behind closed door!)
	makePart(polesFolder, "NapSplitterPlate", Vector3.new(1.44, 1.80, 0.08), CFrame.new(napX, napY, 12.08), Color3.fromRGB(220, 226, 232))
	for p = 0, 3 do
		makePart(polesFolder, "NapPort" .. p, Vector3.new(0.22, 0.22, 0.16), CFrame.new(napX - 0.45 + p * 0.30, napY - 0.45, 12.22), Color3.fromRGB(42, 198, 92))
	end
	ledParts.NapLed = makeLed(polesFolder, "NapLed", CFrame.new(napX + 0.45, napY + 0.55, 12.20))

	-- Hinged cover door cleanly in front of cavity
	local napDoor = makePart(polesFolder, "NapBoxDoor", Vector3.new(1.86, 2.36, 0.14), CFrame.new(napX, napY, 12.66), Color3.fromRGB(78, 86, 98), Enum.Material.Metal)
	makeSign(napDoor, "NAP-01\nBYTELINK\nFIBER", Enum.NormalId.Back, Color3.fromRGB(255, 226, 108))
	refs.NapDoor = napDoor
	refs.NapClosedCF = CFrame.new(napX, napY, 12.66)
	refs.NapOpenCF = CFrame.new(napX - 1.25, napY, 13.38) * CFrame.Angles(0, math.rad(-115), 0)

	local napOpenPrompt = makePrompt(napBack, "ToggleNapBox", "Open NAP-01 Box", "Poste NAP-01", Enum.KeyCode.E, 0.25, 6.5)
	napOpenPrompt.Triggered:Connect(function(player)
		onAction(player, "TOGGLE_NAP")
	end)
	portPrompts.NapToggle = napOpenPrompt

	local napFiberPrompt = makePrompt(napBack, "NapFiberPrompt", "Patch Fiber Drop (1x)", "NAP-01 Port", Enum.KeyCode.R, 0.3, 6.5)
	napFiberPrompt.UIOffset = Vector2.new(0, 56)
	napFiberPrompt.Triggered:Connect(function(player)
		onAction(player, "INTERACT_FIBER")
	end)
	portPrompts.NapFiber = napFiberPrompt

	-- Ladder placement pad flush on top of sidewalk (Y = 0.24..0.28)
	local pad = makePart(polesFolder, "LadderPad", Vector3.new(3.4, 0.04, 2.8), CFrame.new(napX, 0.26, postZ + 3.1), Color3.fromRGB(246, 198, 42), Enum.Material.Neon, false)
	pad.Transparency = 0.55
	refs.LadderPad = pad
	local padPrompt = makePrompt(pad, "LadderZonePrompt", "Place Ladder Here", "Poste NAP-01 Access", Enum.KeyCode.E, 0.25, 9)
	padPrompt.Triggered:Connect(function(player)
		onAction(player, "TOGGLE_LADDER_PLACE")
	end)
	portPrompts.LadderZone = padPrompt
end

-- ===== PHILIPPINE SARI-SARI STORE LANDMARK (Flush geometry, zero clipping!) =====
local function buildSariSariStore(parent: Instance)
	local store = Instance.new("Model")
	store.Name = "SariSariStore"
	store.Parent = parent

	local cx, cz = 4, -27
	-- Floor: Y = 0..0.6; Body: Y = 0.6..8.8, Z = cz - 4.6 .. cz + 4.6
	makePart(store, "Floor", Vector3.new(12, 0.6, 10), CFrame.new(cx, 0.3, cz), Color3.fromRGB(185, 185, 180), Enum.Material.Concrete)
	makePart(store, "Body", Vector3.new(11.4, 8.2, 9.2), CFrame.new(cx, 4.7, cz), Color3.fromRGB(238, 224, 152))
	-- Sloped roof cleanly above Body top (Y=8.8)
	makePart(store, "Roof", Vector3.new(13.2, 0.40, 11.4), CFrame.new(cx, 9.65, cz) * CFrame.Angles(math.rad(7), 0, 0), Color3.fromRGB(42, 128, 86), Enum.Material.Metal)
	-- Signboard flush on front face (Z = cz + 4.60 .. cz + 4.82), cleanly ABOVE awning
	local sign = makePart(store, "SariSign", Vector3.new(9.5, 1.35, 0.22), CFrame.new(cx, 8.05, cz + 4.71), Color3.fromRGB(24, 82, 168))
	makeSign(sign, "ATE LIZA'S SARI-SARI STORE\nLOAD  •  ICE  •  SNACKS", Enum.NormalId.Back, Color3.fromRGB(255, 240, 120))
	-- Red awning attached cleanly in front of Body (Z = cz + 4.62 .. cz + 7.6), below sign!
	makePart(store, "Awning", Vector3.new(11.8, 0.24, 3.1), CFrame.new(cx, 6.72, cz + 6.18) * CFrame.Angles(math.rad(14), 0, 0), Color3.fromRGB(214, 58, 52), Enum.Material.Metal)
	-- Counter opening flush on front face (Z = cz + 4.60..4.70) + bars cleanly outside (Z = cz + 4.78)
	makePart(store, "ShopOpening", Vector3.new(6.8, 2.5, 0.10), CFrame.new(cx, 5.15, cz + 4.65), Color3.fromRGB(36, 32, 28))
	for _, bx in ipairs({ -2.2, -0.7, 0.7, 2.2 }) do
		makePart(store, "Bar", Vector3.new(0.09, 2.5, 0.09), CFrame.new(cx + bx, 5.15, cz + 4.78), Color3.fromRGB(40, 44, 50), Enum.Material.Metal, false)
	end
	-- Wooden counter shelf cleanly projecting outward (Z = cz + 4.60..5.70, Y = 3.60..3.90)
	makePart(store, "CounterShelf", Vector3.new(7.4, 0.30, 1.1), CFrame.new(cx, 3.75, cz + 5.15), Color3.fromRGB(132, 94, 62), Enum.Material.Wood)
	local jarColors = { Color3.fromRGB(245, 92, 68), Color3.fromRGB(252, 206, 62), Color3.fromRGB(72, 198, 128), Color3.fromRGB(78, 162, 242) }
	for i, col in ipairs(jarColors) do
		makePart(store, "Jar" .. i, Vector3.new(0.52, 0.72, 0.52), CFrame.new(cx - 2.1 + (i - 1) * 1.4, 4.26, cz + 5.30), col, nil, false)
	end
	-- Wooden bench outside (legs cleanly meet underside of BenchTop!)
	makePart(store, "BenchTop", Vector3.new(6.0, 0.26, 1.4), CFrame.new(cx, 1.73, cz + 7.1), Color3.fromRGB(122, 86, 56), Enum.Material.Wood)
	makePart(store, "BenchL", Vector3.new(0.35, 1.60, 1.1), CFrame.new(cx - 2.5, 0.80, cz + 7.1), Color3.fromRGB(92, 64, 42), Enum.Material.Wood)
	makePart(store, "BenchR", Vector3.new(0.35, 1.60, 1.1), CFrame.new(cx + 2.5, 0.80, cz + 7.1), Color3.fromRGB(92, 64, 42), Enum.Material.Wood)
end

-- ===== BYTELINK FIBER BRANCH (Flush corners, real see-through storefront windows!) =====
local function buildBranch(parent: Instance, onAction: (Player, string, any?) -> ())
	local branch = Instance.new("Model")
	branch.Name = "CompanyBranch"
	branch.Parent = parent

	local cx, cz = -32, -32
	local extWhite = Color3.fromRGB(238, 242, 246)
	local brandBlue = Color3.fromRGB(24, 102, 196)
	local slateDark = Color3.fromRGB(48, 58, 72)

	-- Floor: Y = 0..1.0; Accent stripe & doormat strictly ABOVE Y=1.0
	makePart(branch, "Floor", Vector3.new(32, 1, 24), CFrame.new(cx, 0.5, cz), Color3.fromRGB(214, 222, 232), Enum.Material.Concrete)
	makePart(branch, "AccentStripe", Vector3.new(30, 0.02, 4), CFrame.new(cx, 1.01, cz + 2.5), Color3.fromRGB(190, 206, 224), nil, false)

	-- Non-overlapping flush outer walls (West/East span Z = 22 strictly between Back & Front!)
	makePart(branch, "BackWall", Vector3.new(32, 12, 1), CFrame.new(cx, 7, cz - 11.5), extWhite)
	makePart(branch, "BackWainscot", Vector3.new(30.0, 3.2, 0.14), CFrame.new(cx, 2.6, cz - 10.93), Color3.fromRGB(214, 224, 236))
	makePart(branch, "WestWall", Vector3.new(1, 12, 22), CFrame.new(cx - 15.5, 7, cz), extWhite)
	makePart(branch, "EastWall", Vector3.new(1, 12, 22), CFrame.new(cx + 15.5, 7, cz), extWhite)

	-- Real cut-out see-through storefront front wall (facing South +Z -> rotate 180° so local -Z faces outward +Z!)
	local frontRot = CFrame.Angles(0, math.rad(180), 0)
	addWallWithWindow(branch, "StoreFrontL", CFrame.new(cx - 10, 7, cz + 11.5) * frontRot, 12, 12, 1, 7.6, 5.2, -0.4, extWhite, slateDark, false)
	addWallWithWindow(branch, "StoreFrontR", CFrame.new(cx + 10, 7, cz + 11.5) * frontRot, 12, 12, 1, 7.6, 5.2, -0.4, extWhite, slateDark, false)
	makePart(branch, "FrontHeader", Vector3.new(8, 3, 1), CFrame.new(cx, 11.5, cz + 11.5), brandBlue)

	-- Door frame cleanly inside 8-stud doorway opening (X = cx ± 3.825, Y = 1..9.7, top bar Y = 9.7..10.0)
	makePart(branch, "DoorFrameL", Vector3.new(0.35, 8.7, 1.15), CFrame.new(cx - 3.825, 5.35, cz + 11.5), slateDark)
	makePart(branch, "DoorFrameR", Vector3.new(0.35, 8.7, 1.15), CFrame.new(cx + 3.825, 5.35, cz + 11.5), slateDark)
	makePart(branch, "DoorTopBar", Vector3.new(8.0, 0.30, 1.15), CFrame.new(cx, 9.85, cz + 11.5), slateDark)
	local dDoor = makePart(branch, "GlassDoorOpen", Vector3.new(3.3, 8.5, 0.16), CFrame.new(cx - 3.35, 5.25, cz + 13.45) * CFrame.Angles(0, math.rad(-75), 0), Color3.fromRGB(165, 218, 248), Enum.Material.Glass, false)
	dDoor.Transparency = 0.55

	-- Roof + flush parapet + flush BrandSign + awning cleanly clear of front wall
	makePart(branch, "Roof", Vector3.new(33.6, 1.0, 25.6), CFrame.new(cx, 13.5, cz), slateDark)
	makePart(branch, "Parapet", Vector3.new(34.0, 1.6, 0.8), CFrame.new(cx, 14.8, cz + 12.4), brandBlue)
	local signBoard = makePart(branch, "BrandSign", Vector3.new(21, 2.2, 0.32), CFrame.new(cx, 14.8, cz + 12.97), slateDark)
	makeSign(signBoard, "BYTELINK FIBER • SAN ISIDRO", Enum.NormalId.Back, Color3.fromRGB(140, 226, 255))
	makePart(branch, "Awning", Vector3.new(28, 0.36, 3.6), CFrame.new(cx, 10.65, cz + 13.95) * CFrame.Angles(math.rad(10), 0, 0), brandBlue)

	-- Promo tarpaulin mounted cleanly on solid lower wall BELOW right storefront window sill (Y = 1.2..3.6)!
	local tarp = makePart(branch, "PromoTarp", Vector3.new(6.8, 2.4, 0.10), CFrame.new(cx + 10, 2.4, cz + 12.06), Color3.fromRGB(252, 220, 48), nil, false)
	makeSign(tarp, "UNLI FIBER!\n100 Mbps • P1,299/mo\nFREE INSTALL", Enum.NormalId.Back, Color3.fromRGB(18, 48, 128))

	for _, lx in ipairs({ cx - 7, cx + 7 }) do
		makePart(branch, "LightHousing", Vector3.new(5.8, 0.22, 1.6), CFrame.new(lx, 12.89, cz), Color3.fromRGB(160, 170, 182), Enum.Material.Metal, false)
		makePart(branch, "LightTube", Vector3.new(5.2, 0.10, 1.1), CFrame.new(lx, 12.73, cz), Color3.fromRGB(255, 252, 240), Enum.Material.Neon, false)
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "BranchSpawn"
	spawn.Size = Vector3.new(5, 0.2, 5)
	spawn.CFrame = CFrame.new(cx, 1.1, cz + 5.5)
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.Transparency = 1
	spawn.Neutral = true
	spawn.Parent = branch

	makePart(branch, "DoorMat", Vector3.new(7, 0.04, 3.2), CFrame.new(cx, 1.02, cz + 9.2), slateDark, Enum.Material.Fabric, false)
	addPottedPlant(branch, Vector3.new(cx + 12.8, 1.0, cz + 9.2))
	addPottedPlant(branch, Vector3.new(cx - 8.2, 1.0, cz - 9.5))

	-- Reception Desk (flush non-overlapping front & side panels, items seated cleanly on DeskTop Y=4.48!)
	makePart(branch, "DeskFront", Vector3.new(12, 3.16, 0.45), CFrame.new(cx, 2.58, cz - 5.225), Color3.fromRGB(64, 82, 106), Enum.Material.Wood)
	makePart(branch, "DeskSideL", Vector3.new(0.45, 3.16, 2.55), CFrame.new(cx - 5.775, 2.58, cz - 6.725), Color3.fromRGB(64, 82, 106), Enum.Material.Wood)
	makePart(branch, "DeskSideR", Vector3.new(0.45, 3.16, 2.55), CFrame.new(cx + 5.775, 2.58, cz - 6.725), Color3.fromRGB(64, 82, 106), Enum.Material.Wood)
	makePart(branch, "DeskTop", Vector3.new(12.6, 0.32, 3.55), CFrame.new(cx, 4.32, cz - 6.50), Color3.fromRGB(240, 244, 248))
	makePart(branch, "DeskAccent", Vector3.new(11.6, 0.55, 0.08), CFrame.new(cx, 3.7, cz - 4.96), brandBlue, nil, false)
	-- Receptionist chair (base + pole + seat + backrest cleanly connected!)
	makePart(branch, "ChairBase", Vector3.new(1.7, 0.16, 1.7), CFrame.new(cx - 2.2, 1.08, cz - 8.6), Color3.fromRGB(120, 130, 140), Enum.Material.Metal)
	makePart(branch, "ChairPole", Vector3.new(0.28, 1.30, 0.28), CFrame.new(cx - 2.2, 1.81, cz - 8.6), Color3.fromRGB(160, 170, 180), Enum.Material.Metal)
	makePart(branch, "ChairSeat", Vector3.new(1.8, 0.28, 1.8), CFrame.new(cx - 2.2, 2.60, cz - 8.6), slateDark)
	makePart(branch, "ChairBack", Vector3.new(1.8, 2.0, 0.24), CFrame.new(cx - 2.2, 3.74, cz - 9.38), slateDark)

	local deskSign = makePart(branch, "DeskSign", Vector3.new(9, 1.3, 0.16), CFrame.new(cx, 8.2, cz - 10.91), brandBlue)
	makeSign(deskSign, "DISPATCH & SUPPORT DESK", Enum.NormalId.Back, Color3.new(1, 1, 1))
	local board = makePart(branch, "TicketBoard", Vector3.new(5.5, 3.2, 0.16), CFrame.new(cx + 9.5, 6.2, cz - 10.91), Color3.fromRGB(36, 46, 58))
	makeSign(board, "REMINDER\nUse Van Ladder for\nPoste NAP-01 Box!", Enum.NormalId.Back, Color3.fromRGB(255, 224, 120))

	-- Desk monitor, keyboard, mug & phone cleanly resting on DeskTop (top = 4.48)
	makePart(branch, "MonBase", Vector3.new(0.95, 0.10, 0.65), CFrame.new(cx - 2.2, 4.53, cz - 6.9), slateDark)
	makePart(branch, "MonStand", Vector3.new(0.26, 0.56, 0.22), CFrame.new(cx - 2.2, 4.86, cz - 6.9), slateDark)
	local monitor = makePart(branch, "DeskMonitor", Vector3.new(2.8, 1.7, 0.16), CFrame.new(cx - 2.2, 5.99, cz - 6.85), Color3.fromRGB(20, 26, 36))
	makeSign(monitor, "BYTELINK NOC\nDISPATCH ONLINE", Enum.NormalId.Back, Color3.fromRGB(98, 232, 255))
	makePart(branch, "Keyboard", Vector3.new(1.4, 0.08, 0.55), CFrame.new(cx - 2.2, 4.52, cz - 6.0), Color3.fromRGB(48, 54, 62))
	local mug = makePart(branch, "CoffeeMug", Vector3.new(0.42, 0.36, 0.36), CFrame.new(cx - 0.6, 4.69, cz - 6.1) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(235, 92, 68))
	mug.Shape = Enum.PartType.Cylinder

	local phone = makePart(branch, "DispatchPhone", Vector3.new(1.3, 0.44, 1.0), CFrame.new(cx + 3.4, 4.70, cz - 6.2), Color3.fromRGB(32, 38, 48))
	makePart(branch, "PhoneHandset", Vector3.new(0.32, 0.24, 1.06), CFrame.new(cx + 3.05, 5.04, cz - 6.2), Color3.fromRGB(46, 54, 66))
	local phoneBeacon = makePart(branch, "PhoneBeacon", Vector3.new(0.28, 0.28, 0.28), CFrame.new(cx + 3.75, 5.06, cz - 6.5), Constants.LED_COLORS.OFF, Enum.Material.Neon, false)
	phoneBeacon.Shape = Enum.PartType.Ball
	refs.PhoneBeacon = phoneBeacon
	refs.PhoneLabel = makeBillboard(phone, "Desk Phone (Idle)", Color3.fromRGB(205, 220, 240), 1.45, 20)
	local phonePrompt = makePrompt(phone, "AnswerPhone", "Answer Call", "Dispatch Phone", Enum.KeyCode.E, 0, 12)
	phonePrompt.Enabled = false
	phonePrompt.Triggered:Connect(function(player)
		onAction(player, "OPEN_TICKET")
	end)
	refs.PhonePrompt = phonePrompt

	-- Metal Shelving Rack (posts outside decks so zero deck/post overlap, tags flush on beam face!)
	local shelfX = cx - 13.5
	local shelfStartZ = cz - 7.2
	local rackDepth = 2.4
	local rackLen = 15.6
	local rackCenterZ = shelfStartZ + 6.0
	local metalCol = Color3.fromRGB(92, 102, 116)
	for _, px in ipairs({ shelfX - 1.31, shelfX + 1.31 }) do
		for _, pz in ipairs({ rackCenterZ - rackLen * 0.5, rackCenterZ, rackCenterZ + rackLen * 0.5 }) do
			makePart(branch, "ShelfPost", Vector3.new(0.22, 8.2, 0.22), CFrame.new(px, 5.1, pz), metalCol, Enum.Material.Metal)
		end
	end
	for _, dy in ipairs({ 1.6, 3.8, 6.2, 8.6 }) do
		makePart(branch, "ShelfDeck", Vector3.new(rackDepth, 0.18, rackLen), CFrame.new(shelfX, dy, rackCenterZ), Color3.fromRGB(118, 128, 142), Enum.Material.Metal)
	end

	for idx, itemId in ipairs(Items.Order) do
		local def = Items.Defs[itemId]
		local sz = shelfStartZ + (idx - 1) * 3.0
		-- Sit item models cleanly on top of deck Y=3.89 & Y=6.29
		local yOff = if itemId == "router_budget" then 0.22 else 0.72
		local display = ItemModels.create(itemId, 1.0)
		display:PivotTo(CFrame.new(shelfX + 0.15, 3.90 + yOff, sz) * CFrame.Angles(0, math.rad(-90), 0))
		display.Parent = branch
		local spare = ItemModels.create(itemId, 0.92)
		spare:PivotTo(CFrame.new(shelfX + 0.15, 6.30 + yOff * 0.92, sz) * CFrame.Angles(0, math.rad(-90), 0))
		spare.Parent = branch

		-- Flush shelf price tags on East face of shelf deck (shelfX + 1.20 -> tag at +1.28)
		local tag = makePart(branch, "Tag_" .. itemId, Vector3.new(0.10, 0.50, 2.3), CFrame.new(shelfX + 1.27, 3.80, sz), slateDark, nil, false)
		makeSign(tag, def.ShortName .. "  $" .. def.Cost, Enum.NormalId.Right, Color3.fromRGB(220, 240, 255))

		local hit = makePart(branch, "ShelfHit_" .. itemId, Vector3.new(2.2, 2.0, 2.4), CFrame.new(shelfX + 0.2, 4.8, sz), Color3.new(1, 1, 1), nil, false)
		hit.Transparency = 1
		local pTake = makePrompt(hit, "Take_" .. itemId, "Pick Up", def.ShortName, Enum.KeyCode.E, 0, 9)
		pTake.Triggered:Connect(function(player)
			onAction(player, "TAKE_BRANCH", itemId)
		end)
		local pBuy = makePrompt(hit, "Buy_" .. itemId, "Buy +1 ($" .. def.Cost .. ")", def.ShortName, Enum.KeyCode.R, 0, 9)
		pBuy.UIOffset = Vector2.new(0, 56)
		pBuy.Triggered:Connect(function(player)
			onAction(player, "BUY_BRANCH", itemId)
		end)
	end

	local bin = makePart(branch, "ReturnBin", Vector3.new(2.6, 1.9, 2.6), CFrame.new(cx + 12.2, 1.95, cz + 4.8), Color3.fromRGB(48, 138, 88))
	local binSign = makePart(branch, "BinSign", Vector3.new(2.2, 0.7, 0.08), CFrame.new(cx + 12.2, 2.2, cz + 6.15), slateDark, nil, false)
	makeSign(binSign, "RETURN\nGEAR", Enum.NormalId.Back, Color3.fromRGB(165, 255, 198))
	local retPrompt = makePrompt(bin, "ReturnItems", "Return All Held Gear", "Stock Return Crate", Enum.KeyCode.E, 0, 10)
	retPrompt.Triggered:Connect(function(player)
		onAction(player, "RETURN_ALL")
	end)

	refs.WalkInPos = Vector3.new(cx - 3.6, 1.0, cz - 2.6)
end

-- ===== CLIENT HOUSE #1 ("LOT 4, MAPLE ST" — Flush walls, real windows, zero furniture overlap!) =====
local function buildHouse(parent: Instance, onAction: (Player, string, any?) -> ())
	local house = Instance.new("Model")
	house.Name = "ClientHouse1"
	house.Parent = parent

	local cx, cz = 32, 32
	local wallCream = Color3.fromRGB(244, 232, 206)
	local trimWhite = Color3.fromRGB(252, 250, 246)
	local roofGreen = Color3.fromRGB(58, 128, 92)
	local woodDark = Color3.fromRGB(108, 78, 56)
	local chbCol = Color3.fromRGB(178, 182, 184)

	-- Driveway cleanly on West side yard (X = 5.5..16.5, right beside Poste NAP-01 & clear of house!) + Walkway
	makePart(house, "Driveway", Vector3.new(11.0, 0.16, 13.0), CFrame.new(11.0, 0.08, 22.65), Color3.fromRGB(148, 154, 164), Enum.Material.Concrete)
	makePart(house, "Walkway", Vector3.new(5.5, 0.16, 1.85), CFrame.new(cx, 0.08, 17.075), Color3.fromRGB(196, 200, 206), Enum.Material.Concrete)

	-- Hollow-Block (CHB) front gate wall — cleanly clear of Driveway (X <= 16.5) AND GatePosts (29.2, 35.8)!
	makePart(house, "FenceL", Vector3.new(9.95, 3.6, 0.60), CFrame.new(23.775, 1.8, 16.8), chbCol, Enum.Material.Concrete)
	makePart(house, "FenceCapL", Vector3.new(9.95, 0.22, 0.78), CFrame.new(23.775, 3.71, 16.8), trimWhite)
	makePart(house, "FenceR", Vector3.new(11.35, 3.6, 0.60), CFrame.new(41.9, 1.8, 16.8), chbCol, Enum.Material.Concrete)
	makePart(house, "FenceCapR", Vector3.new(11.35, 0.22, 0.78), CFrame.new(41.9, 3.71, 16.8), trimWhite)
	makePart(house, "GatePostL", Vector3.new(0.85, 4.4, 0.85), CFrame.new(29.2, 2.2, 16.8), trimWhite)
	makePart(house, "GatePostR", Vector3.new(0.85, 4.4, 0.85), CFrame.new(35.8, 2.2, 16.8), trimWhite)
	-- Open steel sliding gate behind right fence (clear of FenceR by 0.25 studs)
	makePart(house, "SteelGate", Vector3.new(5.6, 3.3, 0.16), CFrame.new(39.0, 1.85, 17.35), Color3.fromRGB(38, 44, 52), Enum.Material.Metal)

	-- Floor slab (Y = 0..1.0) + tiled terrace cleanly flush against FrontWall (Z = 20.0)
	makePart(house, "Floor", Vector3.new(30, 1, 24), CFrame.new(cx, 0.5, cz), Color3.fromRGB(184, 146, 104), Enum.Material.WoodPlanks)
	makePart(house, "Porch", Vector3.new(10.6, 0.64, 4.0), CFrame.new(cx, 0.32, cz - 14.0), Color3.fromRGB(204, 196, 184), Enum.Material.Concrete)
	makePart(house, "PorchColL", Vector3.new(0.50, 8.6, 0.50), CFrame.new(cx - 4.7, 4.94, cz - 15.5), trimWhite)
	makePart(house, "PorchColR", Vector3.new(0.50, 8.6, 0.50), CFrame.new(cx + 4.7, 4.94, cz - 15.5), trimWhite)
	-- Porch roof cleanly outside FrontWall (Z = 15.6..19.95) & below AddressSign (Y=11.0)!
	makePart(house, "PorchRoof", Vector3.new(11.2, 0.36, 4.4), CFrame.new(cx, 9.55, cz - 14.25) * CFrame.Angles(math.rad(-8), 0, 0), roofGreen, Enum.Material.Metal)
	makePart(house, "PorchLamp", Vector3.new(0.45, 0.60, 0.45), CFrame.new(cx + 3.2, 7.6, cz - 12.26), Color3.fromRGB(255, 240, 185), Enum.Material.Neon, false)

	-- Plastic monoblock chair with proper 4 legs resting on porch top (Y = 0.64)!
	local mx, mz = cx - 3.0, cz - 14.0
	makePart(house, "MonoblockSeat", Vector3.new(1.5, 0.14, 1.4), CFrame.new(mx, 1.56, mz), trimWhite)
	makePart(house, "MonoblockBack", Vector3.new(1.5, 1.35, 0.14), CFrame.new(mx, 2.305, mz + 0.63), trimWhite)
	for _, lx in ipairs({ -0.62, 0.62 }) do
		for _, lz in ipairs({ -0.58, 0.58 }) do
			makePart(house, "MonoLeg", Vector3.new(0.14, 0.85, 0.14), CFrame.new(mx + lx, 1.065, mz + lz), trimWhite)
		end
	end
	local drum = makePart(house, "WaterDrum", Vector3.new(2.8, 1.9, 1.9), CFrame.new(cx + 12.4, 1.4, cz - 13.5) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(42, 132, 224))
	drum.Shape = Enum.PartType.Cylinder

	-- Outer walls with flush corners & REAL see-through framed windows (ZERO overlap!)
	makePart(house, "WestWall", Vector3.new(1, 11, 22), CFrame.new(cx - 14.5, 6.5, cz), wallCream)
	makePart(house, "EastWall", Vector3.new(1, 11, 22), CFrame.new(cx + 14.5, 6.5, cz), wallCream)
	-- Front wall faces North (-Z -> default CFrame has local -Z pointing North!)
	addWallWithWindow(house, "HFrontL", CFrame.new(cx - 9.5, 6.5, cz - 11.5), 11, 11, 1, 5.0, 4.2, -0.2, wallCream, trimWhite, true)
	addWallWithWindow(house, "HFrontR", CFrame.new(cx + 9.5, 6.5, cz - 11.5), 11, 11, 1, 5.0, 4.2, -0.2, wallCream, trimWhite, true)
	makePart(house, "FrontHeader", Vector3.new(8, 2.5, 1), CFrame.new(cx, 10.75, cz - 11.5), wallCream)
	-- Back wall faces South (+Z -> rotate 180° around Y so local -Z faces outward!)
	addWallWithWindow(house, "HBack", CFrame.new(cx, 6.5, cz + 11.5) * CFrame.Angles(0, math.rad(180), 0), 30, 11, 1, 6.2, 4.2, -0.2, wallCream, trimWhite, true)

	-- Exterior side window AC unit flush outside EastWall (X = cx + 15.0)
	makePart(house, "ACUnit", Vector3.new(1.5, 1.45, 2.3), CFrame.new(cx + 15.75, 5.2, cz - 1.5), Color3.fromRGB(224, 228, 232), Enum.Material.Metal)
	-- Fiber drop eave bracket flush outside WestWall
	makePart(house, "DropBracket", Vector3.new(0.45, 0.45, 0.65), CFrame.new(17.0, 9.8, 21.0), Color3.fromRGB(68, 76, 86), Enum.Material.Metal)

	-- Interior baseboards flush against walls (X = ±14.0 inner faces, Z = +11.0 inner face)
	makePart(house, "BaseW", Vector3.new(0.14, 0.50, 21.8), CFrame.new(cx - 13.93, 1.25, cz), trimWhite, nil, false)
	makePart(house, "BaseE", Vector3.new(0.14, 0.50, 21.8), CFrame.new(cx + 13.93, 1.25, cz), trimWhite, nil, false)
	makePart(house, "BaseS", Vector3.new(27.7, 0.50, 0.14), CFrame.new(cx, 1.25, cz + 10.93), trimWhite, nil, false)

	-- Framed front door strictly inside 8-stud opening (X = cx ± 3.825, Y = 1..9.2, top bar Y = 9.2..9.5)
	makePart(house, "DoorFrameL", Vector3.new(0.35, 8.2, 1.15), CFrame.new(cx - 3.825, 5.1, cz - 11.5), trimWhite)
	makePart(house, "DoorFrameR", Vector3.new(0.35, 8.2, 1.15), CFrame.new(cx + 3.825, 5.1, cz - 11.5), trimWhite)
	makePart(house, "DoorTopBar", Vector3.new(8.0, 0.30, 1.15), CFrame.new(cx, 9.35, cz - 11.5), trimWhite)
	makePart(house, "FrontDoorOpen", Vector3.new(3.3, 8.1, 0.22), CFrame.new(cx + 3.25, 5.05, cz - 9.45) * CFrame.Angles(0, math.rad(78), 0), Color3.fromRGB(118, 72, 48), Enum.Material.Wood, false)

	-- Pitched Gable Corrugated GI Roof cleanly seated on top of walls (Y = 12.0)
	makePart(house, "Ceiling", Vector3.new(28.0, 0.30, 22.0), CFrame.new(cx, 11.85, cz), trimWhite)
	makeWedge(house, "RoofSlopeN", Vector3.new(33.2, 5.6, 14.0), CFrame.new(cx, 14.8, cz - 7.0), roofGreen, Enum.Material.Metal)
	makeWedge(house, "RoofSlopeS", Vector3.new(33.2, 5.6, 14.0), CFrame.new(cx, 14.8, cz + 7.0) * CFrame.Angles(0, math.rad(180), 0), roofGreen, Enum.Material.Metal)
	makePart(house, "RoofRidge", Vector3.new(33.4, 0.50, 0.90), CFrame.new(cx, 17.75, cz), Color3.fromRGB(38, 92, 66), Enum.Material.Metal)

	-- Address Plaque cleanly above PorchRoof on FrontHeader
	local addr = makePart(house, "AddressSign", Vector3.new(7.4, 1.15, 0.16), CFrame.new(cx, 10.95, cz - 12.09), Color3.fromRGB(36, 44, 56))
	makeSign(addr, "LOT 4, MAPLE ST", Enum.NormalId.Front, Color3.fromRGB(255, 244, 215))

	for _, lx in ipairs({ cx - 6, cx + 6 }) do
		makePart(house, "HLight", Vector3.new(2.4, 0.18, 2.4), CFrame.new(lx, 11.61, cz), Color3.fromRGB(255, 246, 222), Enum.Material.Neon, false)
	end

	-- ===== NETWORK UTILITY PANEL (West inner wall is X = 18.0; backboard flush at 18.0..18.22) =====
	local boardFace = cx - 13.78 -- 18.22
	makePart(house, "UtilityBoard", Vector3.new(0.22, 6.2, 9.6), CFrame.new(boardFace - 0.11, 4.6, cz + 0.5), Color3.fromRGB(58, 66, 78), Enum.Material.WoodPlanks)
	local utilSign = makePart(house, "UtilSign", Vector3.new(0.10, 0.85, 6.5), CFrame.new(boardFace + 0.05, 7.20, cz + 0.5), Color3.fromRGB(28, 92, 168), nil, false)
	makeSign(utilSign, "NETWORK PANEL  •  ONT & ROUTER", Enum.NormalId.Right, Color3.new(1, 1, 1))
	makePart(house, "WallRaceway", Vector3.new(0.18, 0.34, 6.2), CFrame.new(boardFace + 0.09, 3.80, cz - 0.6), Color3.fromRGB(168, 174, 182), nil, false)

	-- ONT Box flush on UtilityBoard
	local ontMountPos = Vector3.new(boardFace + 0.21, 5.2, cz - 2.6)
	local ontModel = ItemModels.create("ont_box", 1.15)
	ontModel.Name = "MountedONT"
	ontModel:PivotTo(CFrame.new(ontMountPos) * CFrame.Angles(0, math.rad(-90), 0))
	ontModel.Parent = house
	refs.OntModel = ontModel
	ledParts.OntPwr = ontModel:FindFirstChild("LedPwr") :: BasePart
	ledParts.OntPon = ontModel:FindFirstChild("LedPon") :: BasePart
	ledParts.OntLos = ontModel:FindFirstChild("LedLos") :: BasePart

	local ontHit = makePart(house, "OntHit", Vector3.new(0.8, 1.4, 1.4), CFrame.new(ontMountPos), Color3.new(1, 1, 1), nil, false)
	ontHit.Transparency = 1
	local ontPrompt = makePrompt(ontHit, "OntPrompt", "Mount ONT Box (1x)", "ONT Wall Mount", Enum.KeyCode.E, 0.3, 9)
	ontPrompt.Triggered:Connect(function(player)
		onAction(player, "INTERACT_ONT")
	end)
	portPrompts.Ont = ontPrompt

	-- Wall Power Outlet flush on UtilityBoard
	local outlet = makePart(house, "PowerOutlet", Vector3.new(0.16, 0.9, 0.62), CFrame.new(boardFace + 0.08, 2.3, cz + 2.4), trimWhite)
	makePart(house, "Socket1", Vector3.new(0.04, 0.20, 0.26), CFrame.new(boardFace + 0.18, 2.46, cz + 2.4), Color3.fromRGB(36, 40, 46), nil, false)
	makePart(house, "Socket2", Vector3.new(0.04, 0.20, 0.26), CFrame.new(boardFace + 0.18, 2.14, cz + 2.4), Color3.fromRGB(36, 40, 46), nil, false)
	local pwrPrompt = makePrompt(outlet, "PowerPrompt", "Plug Power Cord", "Wall Outlet", Enum.KeyCode.E, 0.25, 9)
	pwrPrompt.Triggered:Connect(function(player)
		onAction(player, "INTERACT_POWER")
	end)
	portPrompts.Power = pwrPrompt

	-- Router Shelf flush on UtilityBoard (X = 18.22..19.92, top = 4.67) + Router resting cleanly on top!
	makePart(house, "RouterShelf", Vector3.new(1.70, 0.22, 2.9), CFrame.new(boardFace + 0.85, 4.56, cz + 2.2), Color3.fromRGB(88, 96, 108), Enum.Material.Metal)
	local routerMountPos = Vector3.new(boardFace + 0.92, 4.86, cz + 2.2)
	local routerModel = ItemModels.create("router_budget", 1.15)
	routerModel.Name = "MountedRouter"
	routerModel:PivotTo(CFrame.new(routerMountPos) * CFrame.Angles(0, math.rad(-90), 0))
	routerModel.Parent = house
	refs.RouterModel = routerModel
	ledParts.RouterPwr = routerModel:FindFirstChild("Led0") :: BasePart
	ledParts.RouterWan = routerModel:FindFirstChild("Led1") :: BasePart
	ledParts.RouterLan1 = routerModel:FindFirstChild("Led2") :: BasePart
	ledParts.RouterLan2 = routerModel:FindFirstChild("Led3") :: BasePart
	ledParts.RouterWifi = routerModel:FindFirstChild("Led4") :: BasePart

	local rHit = makePart(house, "RouterHit", Vector3.new(1.5, 1.3, 2.4), CFrame.new(routerMountPos + Vector3.new(0, 0.35, 0)), Color3.new(1, 1, 1), nil, false)
	rHit.Transparency = 1
	local routerPrompt = makePrompt(rHit, "RouterPrompt", "Mount WiFi Router (1x)", "Router Shelf", Enum.KeyCode.E, 0.3, 9)
	routerPrompt.Triggered:Connect(function(player)
		onAction(player, "INTERACT_ROUTER")
	end)
	portPrompts.Router = routerPrompt

	-- ===== HOME OFFICE (Flush desk legs, grounded chair with base & pole, clean monitor & art!) =====
	-- DeskTop: Y = 3.26..3.54; Legs: Y = 1.00..3.26
	makePart(house, "PcDeskTop", Vector3.new(5.6, 0.28, 3.0), CFrame.new(cx + 10.5, 3.40, cz + 8.5), Color3.fromRGB(142, 104, 72), Enum.Material.Wood)
	for _, lx in ipairs({ -2.4, 2.4 }) do
		for _, lz in ipairs({ -1.2, 1.2 }) do
			makePart(house, "DeskLeg", Vector3.new(0.28, 2.26, 0.28), CFrame.new(cx + 10.5 + lx, 2.13, cz + 8.5 + lz), Color3.fromRGB(48, 54, 62), Enum.Material.Metal)
		end
	end
	-- Grounded office chair
	makePart(house, "PcChairBase", Vector3.new(1.7, 0.14, 1.7), CFrame.new(cx + 9.4, 1.07, cz + 5.9), Color3.fromRGB(92, 100, 112), Enum.Material.Metal)
	makePart(house, "PcChairPole", Vector3.new(0.26, 1.08, 0.26), CFrame.new(cx + 9.4, 1.68, cz + 5.9), Color3.fromRGB(150, 158, 168), Enum.Material.Metal)
	makePart(house, "PcChairSeat", Vector3.new(1.8, 0.26, 1.8), CFrame.new(cx + 9.4, 2.35, cz + 5.9), Color3.fromRGB(48, 56, 68))
	makePart(house, "PcChairBack", Vector3.new(1.7, 1.9, 0.22), CFrame.new(cx + 9.4, 3.43, cz + 5.11), Color3.fromRGB(48, 56, 68))

	-- PC Tower & Monitor cleanly resting on DeskTop (Y = 3.54)
	local pcTower = makePart(house, "PcTower", Vector3.new(1.1, 2.1, 2.1), CFrame.new(cx + 12.2, 4.59, cz + 8.5), Color3.fromRGB(34, 38, 46))
	makePart(house, "PcVent", Vector3.new(0.8, 1.4, 0.06), CFrame.new(cx + 12.2, 4.59, cz + 7.42), Color3.fromRGB(58, 66, 78), nil, false)
	makePart(house, "MonFoot", Vector3.new(0.95, 0.08, 0.65), CFrame.new(cx + 9.4, 3.58, cz + 9.0), Color3.fromRGB(32, 36, 42))
	makePart(house, "MonStand", Vector3.new(0.26, 0.44, 0.22), CFrame.new(cx + 9.4, 3.84, cz + 9.0), Color3.fromRGB(32, 36, 42))
	local pcScreen = makePart(house, "PcMonitor", Vector3.new(3.0, 1.85, 0.16), CFrame.new(cx + 9.4, 4.985, cz + 9.0), Color3.fromRGB(20, 24, 30))
	refs.PcScreenLabel = makeSign(pcScreen, "NO INTERNET", Enum.NormalId.Front, Color3.fromRGB(255, 95, 95), Color3.fromRGB(28, 16, 18))
	makePart(house, "PcKeyb", Vector3.new(1.6, 0.08, 0.55), CFrame.new(cx + 9.4, 3.58, cz + 7.9), Color3.fromRGB(42, 48, 56))
	-- Wall art cleanly layered on BackWall inner face (Z = cz + 11.0 -> frame at 10.91, canvas at 10.81)
	makePart(house, "ArtFrame", Vector3.new(3.8, 2.5, 0.14), CFrame.new(cx + 9.8, 7.6, cz + 10.92), woodDark, nil, false)
	makePart(house, "ArtCanvas", Vector3.new(3.4, 2.1, 0.04), CFrame.new(cx + 9.8, 7.6, cz + 10.82), Color3.fromRGB(115, 168, 198), nil, false)
	local pcPrompt = makePrompt(pcTower, "PcLanPrompt", "Connect PC LAN (LAN1)", "Client PC", Enum.KeyCode.E, 0.3, 10)
	pcPrompt.Triggered:Connect(function(player)
		onAction(player, "INTERACT_LAN_PC")
	end)
	portPrompts.LanPC = pcPrompt

	-- ===== LIVING ROOM (Zero-overlap sofa, flush coffee table legs, clean Smart TV!) =====
	makePart(house, "Rug", Vector3.new(8.2, 0.04, 8.8), CFrame.new(cx + 8.0, 1.02, cz - 5.2), Color3.fromRGB(196, 182, 164), Enum.Material.Fabric, false)
	-- Sofa: Backrest at X=cx+3.55 (depth 0.7 -> 3.2..3.9), Seat between arms at X=cx+5.0 (width 2.2 -> 3.9..6.1, Z=5.5), Arms flush outside seat!
	makePart(house, "SofaBack", Vector3.new(0.70, 2.40, 6.80), CFrame.new(cx + 3.55, 2.20, cz - 5.2), Color3.fromRGB(62, 84, 112), Enum.Material.Fabric)
	makePart(house, "SofaBase", Vector3.new(2.20, 1.15, 5.50), CFrame.new(cx + 5.00, 1.575, cz - 5.2), Color3.fromRGB(72, 98, 128), Enum.Material.Fabric)
	makePart(house, "SofaArmL", Vector3.new(2.20, 1.75, 0.65), CFrame.new(cx + 5.00, 1.875, cz - 8.275), Color3.fromRGB(62, 84, 112), Enum.Material.Fabric)
	makePart(house, "SofaArmR", Vector3.new(2.20, 1.75, 0.65), CFrame.new(cx + 5.00, 1.875, cz - 2.125), Color3.fromRGB(62, 84, 112), Enum.Material.Fabric)
	-- Coffee table with 4 legs flush underneath top
	makePart(house, "CoffeeTable", Vector3.new(2.0, 0.20, 3.8), CFrame.new(cx + 8.4, 2.10, cz - 5.2), woodDark, Enum.Material.Wood)
	for _, lx in ipairs({ -0.78, 0.78 }) do
		for _, lz in ipairs({ -1.6, 1.6 }) do
			makePart(house, "CoffeeLeg", Vector3.new(0.20, 0.96, 0.20), CFrame.new(cx + 8.4 + lx, 1.52, cz - 5.2 + lz), woodDark)
		end
	end
	addPottedPlant(house, Vector3.new(cx + 12.2, 1.0, cz - 9.2))
	makePart(house, "TvStand", Vector3.new(1.8, 1.65, 6.2), CFrame.new(cx + 12.8, 1.825, cz - 5.2), Color3.fromRGB(78, 60, 48), Enum.Material.Wood)
	local tvScreen = makePart(house, "SmartTV", Vector3.new(0.20, 3.6, 6.2), CFrame.new(cx + 13.82, 5.2, cz - 5.2), Color3.fromRGB(18, 22, 28))
	refs.TvScreenLabel = makeSign(tvScreen, "OFFLINE", Enum.NormalId.Left, Color3.fromRGB(255, 95, 95), Color3.fromRGB(24, 16, 18))
	local tvPrompt = makePrompt(tvScreen, "TvLanPrompt", "Connect TV LAN (LAN2)", "Smart TV", Enum.KeyCode.E, 0.3, 10)
	tvPrompt.Triggered:Connect(function(player)
		onAction(player, "INTERACT_LAN_TV")
	end)
	portPrompts.LanTV = tvPrompt

	-- ===== JOB DIAGNOSTIC TABLET STAND (Base Y=1.0..1.18, Pole Y=1.18..4.0, Tablet cleanly atop!) =====
	makePart(house, "TestBase", Vector3.new(1.6, 0.18, 1.6), CFrame.new(cx - 6.2, 1.09, cz - 7.8), Color3.fromRGB(48, 56, 68), Enum.Material.Metal)
	local testStand = makePart(house, "TestStand", Vector3.new(0.32, 2.80, 0.32), CFrame.new(cx - 6.2, 2.58, cz - 7.8), Color3.fromRGB(58, 66, 78), Enum.Material.Metal)
	local tablet = makePart(house, "TestTablet", Vector3.new(2.2, 1.35, 0.16), CFrame.new(cx - 6.2, 4.42, cz - 7.8) * CFrame.Angles(math.rad(-25), 0, 0), Color3.fromRGB(22, 28, 38))
	makeSign(tablet, "SPEED TEST &\nSUBMIT JOB", Enum.NormalId.Front, Color3.fromRGB(115, 232, 255))
	local testPrompt = makePrompt(testStand, "RunTest", "Run Connection Test", "Job Tablet", Enum.KeyCode.E, 0, 10)
	testPrompt.Triggered:Connect(function(player)
		onAction(player, "TEST_JOB")
	end)
	portPrompts.TestJob = testPrompt
	local submitPrompt = makePrompt(testStand, "SubmitJob", "Submit Completed Job", "Job Tablet", Enum.KeyCode.F, 0.5, 10)
	submitPrompt.UIOffset = Vector2.new(0, 56)
	submitPrompt.Triggered:Connect(function(player)
		onAction(player, "SUBMIT_JOB")
	end)
	portPrompts.SubmitJob = submitPrompt

	-- ===== CABLE ROUTES (Aligned precisely to flush UtilityBoard & NAP-01 cavity!) =====
	refs.Routes = {
		Fiber = {
			Vector3.new(17.2, 11.35, 12.26), -- Recessed NAP-01 splitter outlet
			Vector3.new(17.2, 10.2, 16.8),
			Vector3.new(17.0, 9.8, 21.0),    -- Eave drip bracket
			Vector3.new(17.0, 9.8, 29.4),
			Vector3.new(17.0, 4.6, 29.4),
			Vector3.new(18.43, 4.6, 29.4),   -- Flush ONT bottom fiber port
		},
		Power = {
			Vector3.new(18.42, 2.3, 34.4),
			Vector3.new(18.70, 2.3, 34.4),
			Vector3.new(18.70, 4.78, 34.4),
		},
		Wan = {
			Vector3.new(18.43, 4.6, 29.8),
			Vector3.new(18.43, 3.85, 29.8),
			Vector3.new(18.43, 3.85, 33.4),
			Vector3.new(18.70, 4.78, 33.4),
		},
		LanPC = {
			Vector3.new(18.85, 4.78, 34.0),
			Vector3.new(18.85, 1.32, 34.0),
			Vector3.new(18.85, 1.32, 42.65),
			Vector3.new(44.2, 1.32, 42.65),
			Vector3.new(44.2, 1.32, 40.5),
			Vector3.new(44.2, 4.2, 40.5),
		},
		LanTV = {
			Vector3.new(18.85, 4.78, 33.7),
			Vector3.new(18.55, 11.4, 33.7),
			Vector3.new(18.55, 11.4, 21.35),
			Vector3.new(45.5, 11.4, 21.35),
			Vector3.new(45.5, 11.4, 26.8),
			Vector3.new(45.5, 4.6, 26.8),
		},
	}
end

function TownService.setPlacedLadder(placed: boolean, onAction: (Player, string, any?) -> ())
	local folder = ladderFolder
	if not folder then
		return
	end
	folder:ClearAllChildren()

	local pad = refs.LadderPad :: BasePart?
	if pad then
		pad.Transparency = if placed then 0.88 else 0.45
	end
	if portPrompts.LadderZone then
		portPrompts.LadderZone.ActionText = if placed then "Pick Up Ladder" else "Place Ladder Here"
	end

	if not placed then
		return
	end

	local postX = 17.2
	local bottomPos = Vector3.new(postX, 0.28, 14.35)
	local topPos = Vector3.new(postX, 10.6, 12.65)
	local span = topPos - bottomPos
	local len = span.Magnitude
	local mid = (bottomPos + topPos) * 0.5
	local ladderCF = CFrame.lookAt(mid, topPos) * CFrame.Angles(math.rad(-90), 0, 0)

	local truss = Instance.new("TrussPart")
	truss.Name = "ClimbableLadderTruss"
	truss.Size = Vector3.new(2, 11.0, 2)
	truss.CFrame = CFrame.new(postX, 5.75, 13.35)
	truss.Anchored = true
	truss.CanCollide = true
	truss.Transparency = 1
	truss.Parent = folder

	-- Yellow rails & rungs cleanly separated (rung width 1.62 fits strictly between rails at ±0.92, inner ±0.81!)
	local railCol = Color3.fromRGB(246, 198, 42)
	local rungCol = Color3.fromRGB(205, 212, 222)
	makePart(folder, "RailL", Vector3.new(0.22, len, 0.28), ladderCF * CFrame.new(-0.92, 0, 0), railCol)
	makePart(folder, "RailR", Vector3.new(0.22, len, 0.28), ladderCF * CFrame.new(0.92, 0, 0), railCol)
	local rungs = 11
	for i = 1, rungs do
		local t = (i / (rungs + 1)) - 0.5
		makePart(folder, "Rung" .. i, Vector3.new(1.62, 0.14, 0.16), ladderCF * CFrame.new(0, t * len, 0), rungCol, Enum.Material.Metal, false)
	end
	makePart(folder, "FootL", Vector3.new(0.30, 0.16, 0.50), CFrame.new(postX - 0.92, 0.32, 14.35), Color3.fromRGB(28, 30, 34))
	makePart(folder, "FootR", Vector3.new(0.30, 0.16, 0.50), CFrame.new(postX + 0.92, 0.32, 14.35), Color3.fromRGB(28, 30, 34))
	local _ = onAction
end

function TownService.build(onAction: (Player, string, any?) -> ())
	setupAtmosphere()

	local existing = workspace:FindFirstChild("WifiSimWorld")
	if existing then
		existing:Destroy()
	end
	local bp = workspace:FindFirstChild("Baseplate")
	if bp and bp:IsA("BasePart") then
		bp:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = "WifiSimWorld"
	folder.Parent = workspace
	worldFolder = folder

	local cFolder = Instance.new("Folder")
	cFolder.Name = "Cables"
	cFolder.Parent = folder
	cableFolder = cFolder

	local lFolder = Instance.new("Folder")
	lFolder.Name = "PlacedLadder"
	lFolder.Parent = folder
	ladderFolder = lFolder

	-- Flush road, curbs & sidewalks (ZERO overlap!)
	-- MainRoad: Z = -10.0..+10.0, Y = 0..0.14
	-- CurbN: Z = -10.55..-10.00; SidewalkNorth: Z = -16.15..-10.55
	-- CurbS: Z = +10.00..+10.55; SidewalkSouth: Z = +10.55..+16.15
	makePart(folder, "GrassGround", Vector3.new(320, 4, 320), CFrame.new(0, -2, 0), Color3.fromRGB(92, 162, 78), Enum.Material.Grass)
	makePart(folder, "MainRoad", Vector3.new(220, 0.14, 20), CFrame.new(0, 0.07, 0), Color3.fromRGB(118, 120, 122), Enum.Material.Concrete)
	makePart(folder, "SidewalkNorth", Vector3.new(220, 0.24, 5.6), CFrame.new(0, 0.12, -13.35), Color3.fromRGB(192, 194, 196), Enum.Material.Concrete)
	makePart(folder, "SidewalkSouth", Vector3.new(220, 0.24, 5.6), CFrame.new(0, 0.12, 13.35), Color3.fromRGB(192, 194, 196), Enum.Material.Concrete)

	for x = -84, 84, 6 do
		local cCol = if (math.floor(x / 6) % 2 == 0) then Color3.fromRGB(242, 196, 48) else Color3.fromRGB(36, 38, 42)
		makePart(folder, "CurbN", Vector3.new(6, 0.32, 0.55), CFrame.new(x, 0.16, -10.275), cCol, Enum.Material.Concrete)
		makePart(folder, "CurbS", Vector3.new(6, 0.32, 0.55), CFrame.new(x, 0.16, 10.275), cCol, Enum.Material.Concrete)
	end

	-- Center dashed lines (cleanly skips crosswalk X = 0..8 so stripes never overlap!)
	for x = -96, 96, 14 do
		if x < -1 or x > 9 then
			makePart(folder, "Stripe", Vector3.new(6.2, 0.02, 0.62), CFrame.new(x, 0.15, 0), Color3.fromRGB(246, 206, 62), nil, false)
		end
	end
	for z = -7.5, 7.5, 3.0 do
		makePart(folder, "Crosswalk", Vector3.new(5.5, 0.02, 1.4), CFrame.new(4, 0.15, z), Color3.fromRGB(238, 240, 244), nil, false)
	end

	addCoconutPalm(folder, Vector3.new(-58, 0, -24), 1.15, 25)
	addCoconutPalm(folder, Vector3.new(15, 0, -28), 1.05, -40)
	addCoconutPalm(folder, Vector3.new(58, 0, 26), 1.2, 145)
	addCoconutPalm(folder, Vector3.new(-10, 0, 28), 1.1, -110)
	addTropicalTree(folder, Vector3.new(-60, 0, 26), 1.1)
	addTropicalTree(folder, Vector3.new(58, 0, -24), 1.05)

	buildPhilippinePoles(folder, onAction)
	buildSariSariStore(folder)
	buildBranch(folder, onAction)
	buildHouse(folder, onAction)

	refs.OnAction = onAction
end

function TownService.getWorldFolder(): Folder?
	return worldFolder
end

function TownService.spawnAmbientFriendNpcs()
	if not worldFolder then
		return
	end
	if dispatcherNpc then
		dispatcherNpc:Destroy()
		dispatcherNpc = nil
	end
	if sariKeeperNpc then
		sariKeeperNpc:Destroy()
		sariKeeperNpc = nil
	end

	-- 1. Branch Dispatcher friend standing cleanly behind the reception desk (X = -31, Z = -41, Floor Y = 1.0)
	local dispFriend = FriendNpcService.pickNextFriend()
	local dModel, _, dHead = FriendNpcService.spawnFriendRig(
		worldFolder,
		"DispatcherFriend",
		Vector3.new(-31.0, 1.0, -40.8),
		Vector3.new(-32.0, 1.0, -28.0),
		dispFriend,
		Color3.fromRGB(36, 118, 210)
	)
	makeBillboard(dHead, (if dispFriend then dispFriend.Name else "Dispatcher") .. " • Branch Staff", Color3.fromRGB(130, 224, 255), 1.55, 28)
	dispatcherNpc = dModel

	-- 2. Sari-Sari Storekeeper friend standing cleanly outside Ate Liza's counter facing the road!
	local sariFriend = FriendNpcService.pickNextFriend()
	local sModel, _, sHead = FriendNpcService.spawnFriendRig(
		worldFolder,
		"SariKeeperFriend",
		Vector3.new(8.2, 0.0, -21.2),
		Vector3.new(8.2, 0.0, 0.0),
		sariFriend,
		Color3.fromRGB(224, 92, 68)
	)
	makeBillboard(sHead, (if sariFriend then sariFriend.Name else "Ate Liza") .. " • Sari-Sari Store", Color3.fromRGB(255, 232, 130), 1.55, 34)
	sariKeeperNpc = sModel
end

function TownService.setHomeownerNpc(friendInfo: FriendNpcService.FriendEntry?, fallbackName: string?)
	if homeownerNpc then
		homeownerNpc:Destroy()
		homeownerNpc = nil
	end
	if not worldFolder or (not friendInfo and not fallbackName) then
		return
	end
	-- Stand cleanly in open living room floor (X = 33, Z = 37, Floor Y = 1.0) facing Network Utility Wall
	local hModel, _, hHead = FriendNpcService.spawnFriendRig(
		worldFolder,
		"HomeownerClient",
		Vector3.new(33.0, 1.0, 37.0),
		Vector3.new(18.5, 1.0, 32.0),
		friendInfo,
		Color3.fromRGB(78, 168, 118)
	)
	local labelName = if friendInfo then friendInfo.Name else (fallbackName or "Client")
	makeBillboard(hHead, labelName .. " (Homeowner)", Color3.fromRGB(165, 255, 200), 1.55, 32)
	homeownerNpc = hModel
end

function TownService.setDispatchIndicators(
	pendingSource: Types.TicketSource?,
	active: boolean,
	pendingTitle: string?,
	pendingFriend: FriendNpcService.FriendEntry?
)
	local phoneBeacon = refs.PhoneBeacon :: BasePart?
	local phonePrompt = refs.PhonePrompt :: ProximityPrompt?
	local phoneLabel = refs.PhoneLabel :: TextLabel?

	if walkInNpc then
		walkInNpc:Destroy()
		walkInNpc = nil
	end

	if phoneBeacon and phonePrompt and phoneLabel then
		if pendingSource == "PHONE" then
			phoneBeacon.Color = Constants.LED_COLORS.GREEN
			phonePrompt.Enabled = true
			local caller = if pendingFriend then pendingFriend.Name else "Client"
			phoneLabel.Text = "CALL: " .. caller .. "!"
			phoneLabel.TextColor3 = Constants.LED_COLORS.GREEN
		elseif active then
			phoneBeacon.Color = Constants.LED_COLORS.BLUE
			phonePrompt.Enabled = false
			phoneLabel.Text = "Job In Progress"
			phoneLabel.TextColor3 = Color3.fromRGB(130, 205, 255)
		else
			phoneBeacon.Color = Constants.LED_COLORS.OFF
			phonePrompt.Enabled = false
			phoneLabel.Text = "Desk Phone (Idle)"
			phoneLabel.TextColor3 = Color3.fromRGB(205, 220, 240)
		end
	end

	if pendingSource == "WALK_IN" and worldFolder and refs.WalkInPos then
		local p = refs.WalkInPos :: Vector3
		local npcModel, promptPart, headPart = FriendNpcService.spawnFriendRig(
			worldFolder,
			"WalkInClient",
			p,
			Vector3.new(-32.0, p.Y, -38.5), -- Face Reception Desk
			pendingFriend,
			Color3.fromRGB(224, 128, 64)
		)
		local clientName = if pendingFriend then pendingFriend.Name else "Walk-In Client"
		makeBillboard(headPart, clientName .. ": " .. (pendingTitle or "Needs WiFi"), Color3.fromRGB(255, 224, 120), 1.55, 28)
		local npcPrompt = makePrompt(promptPart, "TalkClient", "Talk to " .. clientName, "Walk-In Client", Enum.KeyCode.E, 0, 11)
		npcPrompt.Triggered:Connect(function(player)
			if refs.OnAction then
				refs.OnAction(player, "OPEN_TICKET")
			end
		end)
		walkInNpc = npcModel
	end
end

function TownService.updateHouseVisuals(
	state: Types.HouseNetworkState,
	leds: Types.LedSnapshot,
	hasActiveTicket: boolean,
	napOpen: boolean,
	ladderPlaced: boolean
)
	local function setModelVis(model: Model?, installed: boolean)
		if not model then
			return
		end
		for _, desc in ipairs(model:GetDescendants()) do
			if desc:IsA("BasePart") and desc.Name ~= "Root" then
				desc.Transparency = if installed then 0 else 0.82
			end
		end
	end
	setModelVis(refs.OntModel, state.OntInstalled)
	setModelVis(refs.RouterModel, state.RouterInstalled)

	if refs.NapDoor then
		local door = refs.NapDoor :: BasePart
		door.CFrame = if napOpen then refs.NapOpenCF else refs.NapClosedCF
	end

	local function setLed(key: string, colorKey: string)
		local p = ledParts[key]
		if p then
			p.Color = Constants.LED_COLORS[colorKey] or Constants.LED_COLORS.OFF
		end
	end
	setLed("OntPwr", leds.OntPwr)
	setLed("OntPon", leds.OntPon)
	setLed("OntLos", leds.OntLos)
	setLed("RouterPwr", leds.RouterPwr)
	setLed("RouterWan", leds.RouterWan)
	setLed("RouterLan1", leds.RouterLan1)
	setLed("RouterLan2", leds.RouterLan2)
	setLed("RouterWifi", leds.RouterWifi)
	setLed("NapLed", if state.StreetBoxOk and state.Fiber == "OK" then "GREEN" else "RED")

	if refs.PcScreenLabel then
		local lbl = refs.PcScreenLabel :: TextLabel
		if leds.PcOnline then
			lbl.Text = "ONLINE\n1000 Mbps"
			lbl.TextColor3 = Color3.fromRGB(145, 255, 195)
			lbl.BackgroundColor3 = Color3.fromRGB(18, 68, 92)
		elseif state.LanPC == "OK" then
			lbl.Text = "LAN OK\nNO INTERNET"
			lbl.TextColor3 = Color3.fromRGB(255, 210, 95)
			lbl.BackgroundColor3 = Color3.fromRGB(52, 42, 16)
		else
			lbl.Text = "NO CABLE\nOFFLINE"
			lbl.TextColor3 = Color3.fromRGB(255, 100, 100)
			lbl.BackgroundColor3 = Color3.fromRGB(36, 18, 22)
		end
	end
	if refs.TvScreenLabel then
		local lbl = refs.TvScreenLabel :: TextLabel
		if leds.TvOnline then
			lbl.Text = "STREAMING 4K\nCONNECTED"
			lbl.TextColor3 = Color3.fromRGB(140, 245, 255)
			lbl.BackgroundColor3 = Color3.fromRGB(16, 74, 88)
		elseif state.LanTV == "OK" then
			lbl.Text = "WAITING...\nNO INTERNET"
			lbl.TextColor3 = Color3.fromRGB(255, 210, 95)
			lbl.BackgroundColor3 = Color3.fromRGB(48, 40, 18)
		else
			lbl.Text = "OFFLINE\nPLUG LAN2"
			lbl.TextColor3 = Color3.fromRGB(255, 100, 100)
			lbl.BackgroundColor3 = Color3.fromRGB(28, 18, 22)
		end
	end

	if cableFolder and refs.Routes and refs.OnAction then
		cableFolder:ClearAllChildren()
		local r = refs.Routes
		local onAction = refs.OnAction
		drawRoutedCable(cableFolder, "FiberDrop", r.Fiber, Constants.CABLE_COLORS.FIBER, state.Fiber, 1, "INTERACT_FIBER", "Fiber Drop Cable", onAction, hasActiveTicket, true)
		drawRoutedCable(cableFolder, "PowerCord", r.Power, Constants.CABLE_COLORS.POWER, state.Power, 2, "INTERACT_POWER", "Router Power Cord", onAction, hasActiveTicket and state.RouterInstalled, false)
		drawRoutedCable(cableFolder, "WanCable", r.Wan, Constants.CABLE_COLORS.WAN, state.Wan, 2, "INTERACT_WAN", "WAN Ethernet", onAction, hasActiveTicket and state.OntInstalled and state.RouterInstalled, false)
		drawRoutedCable(cableFolder, "LanPC", r.LanPC, Constants.CABLE_COLORS.LAN_PC, state.LanPC, 3, "INTERACT_LAN_PC", "PC LAN Cable", onAction, hasActiveTicket and state.RouterInstalled, false)
		drawRoutedCable(cableFolder, "LanTV", r.LanTV, Constants.CABLE_COLORS.LAN_TV, state.LanTV, 3, "INTERACT_LAN_TV", "TV LAN Cable", onAction, hasActiveTicket and state.RouterInstalled, false)
	end

	if portPrompts.NapToggle then
		portPrompts.NapToggle.Enabled = ladderPlaced
		portPrompts.NapToggle.ActionText = if napOpen then "Close NAP-01 Box" else "Open NAP-01 Box"
	end
	if portPrompts.NapFiber then
		portPrompts.NapFiber.Enabled = hasActiveTicket and ladderPlaced and napOpen and state.Fiber ~= "OK"
		portPrompts.NapFiber.ActionText = if state.Fiber == "LOOSE" then "Reseat Fiber (Free)" elseif state.Fiber == "CUT" then "Replace Fiber Drop (1x)" else "Patch Fiber Drop (1x)"
	end
	if portPrompts.Ont then
		portPrompts.Ont.Enabled = hasActiveTicket and not state.OntInstalled
	end
	if portPrompts.Router then
		portPrompts.Router.Enabled = hasActiveTicket and not state.RouterInstalled
	end
	if portPrompts.Power then
		portPrompts.Power.Enabled = hasActiveTicket and state.RouterInstalled and state.Power ~= "OK"
		portPrompts.Power.ActionText = if state.Power == "LOOSE" then "Plug Power In (Free)" else "Install Power Cord (1x)"
	end
	if portPrompts.LanPC then
		portPrompts.LanPC.Enabled = hasActiveTicket and state.RouterInstalled and state.LanPC ~= "OK"
		portPrompts.LanPC.ActionText = if state.LanPC == "LOOSE" then "Reseat PC LAN (Free)" else "Run PC LAN Cable (1x)"
	end
	if portPrompts.LanTV then
		portPrompts.LanTV.Enabled = hasActiveTicket and state.RouterInstalled and state.LanTV ~= "OK"
		portPrompts.LanTV.ActionText = if state.LanTV == "LOOSE" then "Reseat TV LAN (Free)" else "Run TV LAN Cable (1x)"
	end
	if portPrompts.TestJob then
		portPrompts.TestJob.Enabled = hasActiveTicket
	end
	if portPrompts.SubmitJob then
		portPrompts.SubmitJob.Enabled = hasActiveTicket
	end
end

return TownService
