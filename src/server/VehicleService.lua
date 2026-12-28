--!strict
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ItemModels = require(Shared:WaitForChild("ItemModels"))
local Items = require(Shared:WaitForChild("Registries"):WaitForChild("Items"))

local VehicleService = {}

local MAX_SPEED = 46
local REVERSE_SPEED = 20
local TURN_SPEED = 2.1

local cargoRackFolder: Folder? = nil
local vanChassisRef: BasePart? = nil
local roofLadderParts: { BasePart } = {}
local roofLadderPrompt: ProximityPrompt? = nil
local doorOpen = false
local doorAngle = 0

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = a
end

local function addVanPart(
	van: Model,
	root: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	canCollide: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = root.CFrame * offset
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = false
	p.CanCollide = if canCollide == nil then true else canCollide
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Massless = true
	p.Parent = van
	weld(root, p)
	return p
end

local function makePrompt(
	parent: BasePart,
	name: string,
	actionText: string,
	objectText: string,
	keyCode: Enum.KeyCode,
	maxDist: number,
	uiOffset: Vector2?
): ProximityPrompt
	local pp = Instance.new("ProximityPrompt")
	pp.Name = name
	pp.ActionText = actionText
	pp.ObjectText = objectText
	pp.KeyboardKeyCode = keyCode
	pp.MaxActivationDistance = maxDist
	pp.RequiresLineOfSight = false
	if uiOffset then
		pp.UIOffset = uiOffset
	end
	pp.Parent = parent
	return pp
end

local function createDoorAssembly(
	van: Model,
	chassis: BasePart,
	side: string,
	hingeLocal: Vector3,
	panelColor: Color3,
	windowColor: Color3
): (Motor6D, BasePart)
	local isLeft = side == "Left"
	local sign = if isLeft then -1 else 1
	-- Fits cleanly inside the 6.0-wide opening between CargoWallL/R (X = ±3.0) with a crisp 0.04 seam
	local doorWidth = 2.94
	local doorHeight = 4.52

	local doorPanel = Instance.new("Part")
	doorPanel.Name = "RearDoor_" .. side
	doorPanel.Size = Vector3.new(doorWidth, doorHeight, 0.24)
	doorPanel.Color = panelColor
	doorPanel.Material = Enum.Material.SmoothPlastic
	doorPanel.Anchored = false
	doorPanel.CanCollide = true
	doorPanel.Massless = true
	doorPanel.TopSurface = Enum.SurfaceType.Smooth
	doorPanel.BottomSurface = Enum.SurfaceType.Smooth
	doorPanel.CFrame = chassis.CFrame * CFrame.new(hingeLocal + Vector3.new(-sign * doorWidth * 0.5, 0, 0))
	doorPanel.Parent = van

	-- Rear door window cleanly proud of door surface (no Z-fighting)
	local win = Instance.new("Part")
	win.Name = "RearWin_" .. side
	win.Size = Vector3.new(2.05, 1.35, 0.06)
	win.Color = windowColor
	win.Material = Enum.Material.Glass
	win.Transparency = 0.42
	win.Anchored = false
	win.CanCollide = false
	win.Massless = true
	win.CFrame = doorPanel.CFrame * CFrame.new(0, 0.95, 0.15)
	win.Parent = van
	weld(doorPanel, win)

	-- Rear door handle flush outside rear surface
	local handle = Instance.new("Part")
	handle.Name = "Handle_" .. side
	handle.Size = Vector3.new(0.16, 0.52, 0.14)
	handle.Color = Color3.fromRGB(32, 36, 42)
	handle.Material = Enum.Material.Metal
	handle.Anchored = false
	handle.CanCollide = false
	handle.Massless = true
	handle.CFrame = doorPanel.CFrame * CFrame.new(-sign * 1.12, -0.35, 0.19)
	handle.Parent = van
	weld(doorPanel, handle)

	-- Blue stripe flush outside rear surface
	local stripe = Instance.new("Part")
	stripe.Name = "Stripe_" .. side
	stripe.Size = Vector3.new(doorWidth, 0.72, 0.04)
	stripe.Color = Color3.fromRGB(28, 118, 214)
	stripe.Anchored = false
	stripe.CanCollide = false
	stripe.Massless = true
	stripe.CFrame = doorPanel.CFrame * CFrame.new(0, -1.02, 0.14)
	stripe.Parent = van
	weld(doorPanel, stripe)

	-- Motor6D hinge mounted on outer edge of rear opening
	local motor = Instance.new("Motor6D")
	motor.Name = "DoorHinge_" .. side
	motor.Part0 = chassis
	motor.Part1 = doorPanel
	motor.C0 = CFrame.new(hingeLocal)
	motor.C1 = CFrame.new(sign * doorWidth * 0.5, 0, 0)
	motor.Parent = chassis

	return motor, doorPanel
end

function VehicleService.updateCargoVisuals(vanCargo: { [string]: number })
	local folder = cargoRackFolder
	local chassis = vanChassisRef
	if not folder or not chassis then
		return
	end
	folder:ClearAllChildren()

	local slotIdx = 0
	for _, id in ipairs(Items.Order) do
		local qty = vanCargo[id] or 0
		for n = 1, math.min(qty, 3) do
			slotIdx += 1
			if slotIdx > 10 then
				return
			end
			local col = (slotIdx - 1) % 2
			local row = math.floor((slotIdx - 1) / 2)
			local lx = -2.25 + col * 0.85
			local ly = if row < 3 then 3.05 else 1.65
			local lz = -0.3 + (row % 3) * 2.15
			local itemModel = ItemModels.create(id, 0.82)
			itemModel.Name = "Cargo_" .. id .. "_" .. n
			local targetCF = chassis.CFrame * CFrame.new(lx, ly, lz) * CFrame.Angles(0, math.rad(-90), 0)
			itemModel:PivotTo(targetCF)
			for _, desc in ipairs(itemModel:GetDescendants()) do
				if desc:IsA("BasePart") then
					desc.Anchored = false
					desc.CanCollide = false
					desc.Massless = true
					weld(chassis, desc)
				end
			end
			itemModel.Parent = folder
		end
	end
end

function VehicleService.setRoofLadderAvailable(onRoof: boolean)
	for _, p in ipairs(roofLadderParts) do
		p.Transparency = if onRoof then 0 else 1
	end
	if roofLadderPrompt then
		roofLadderPrompt.ActionText = if onRoof then "Take Extension Ladder" else "Stow Ladder On Roof"
	end
end

function VehicleService.spawnBasicVan(parent: Instance, onAction: (Player, string, any?) -> ()): Model
	local van = Instance.new("Model")
	van.Name = "BasicServiceVan"

	-- Parked cleanly in the ByteLink Branch Parking Bay (X = -56, Z = -24.5) facing South (+Z) onto Maple St!
	local startCF = CFrame.new(-56, 2.35, -24.5) * CFrame.Angles(0, math.pi, 0)

	-- Narrower chassis (X = ±2.65) so vertical wheels at X = ±3.18 sit cleanly outside with ZERO clipping!
	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Size = Vector3.new(5.3, 0.85, 13.8)
	chassis.CFrame = startCF
	chassis.Color = Color3.fromRGB(38, 44, 52)
	chassis.Material = Enum.Material.Metal
	chassis.Anchored = false
	chassis.CanCollide = true
	chassis.CustomPhysicalProperties = PhysicalProperties.new(2.2, 0.2, 0, 1, 1)
	chassis.Parent = van
	van.PrimaryPart = chassis
	vanChassisRef = chassis

	local white = Color3.fromRGB(240, 244, 248)
	local blue = Color3.fromRGB(28, 118, 214)
	local darkTrim = Color3.fromRGB(34, 38, 46)
	local winCol = Color3.fromRGB(150, 210, 245)

	-- ===== HOLLOW CARGO BAY (exact flush non-overlapping panels!) =====
	-- Floor: Y = 0.425..0.675, X = -3.0..3.0, Z = -2.5..6.9
	addVanPart(van, chassis, "CargoFloor", Vector3.new(6.0, 0.25, 9.4), CFrame.new(0, 0.55, 2.2), Color3.fromRGB(110, 92, 72), Enum.Material.WoodPlanks)
	-- Side walls: X = ±3.175 (±3.0..±3.35), Y = 0.675..5.275, Z = -2.5..6.9
	addVanPart(van, chassis, "CargoWallL", Vector3.new(0.35, 4.6, 9.4), CFrame.new(-3.175, 2.975, 2.2), white)
	addVanPart(van, chassis, "CargoWallR", Vector3.new(0.35, 4.6, 9.4), CFrame.new(3.175, 2.975, 2.2), white)
	-- Continuous roof over Cargo + Cab (single clean roof slab, ZERO seam Z-fighting!): Z = -5.5..7.0
	addVanPart(van, chassis, "VanRoof", Vector3.new(6.7, 0.40, 12.5), CFrame.new(0, 5.475, 0.75), white)
	-- Bulkhead between cab & cargo: X = -3.0..3.0, Y = 0.675..5.275, Z = -2.85..-2.50
	addVanPart(van, chassis, "Bulkhead", Vector3.new(6.0, 4.6, 0.35), CFrame.new(0, 2.975, -2.675), Color3.fromRGB(190, 198, 208), Enum.Material.Metal)
	-- Dome light cleanly below roof ceiling (Y = 5.18..5.27)
	addVanPart(van, chassis, "CargoLight", Vector3.new(1.8, 0.09, 0.6), CFrame.new(0, 5.225, 2.4), Color3.fromRGB(255, 248, 220), Enum.Material.Neon, false)

	-- Interior metal cargo shelf rack (cleanly inside Left cargo wall X = -3.0, above floor Y = 0.675)
	addVanPart(van, chassis, "RackPost1", Vector3.new(0.16, 3.6, 0.16), CFrame.new(-2.88, 2.475, -1.1), Color3.fromRGB(95, 104, 116), Enum.Material.Metal, false)
	addVanPart(van, chassis, "RackPost2", Vector3.new(0.16, 3.6, 0.16), CFrame.new(-2.88, 2.475, 5.3), Color3.fromRGB(95, 104, 116), Enum.Material.Metal, false)
	addVanPart(van, chassis, "RackShelfTop", Vector3.new(1.45, 0.14, 6.24), CFrame.new(-2.075, 2.62, 2.1), Color3.fromRGB(115, 124, 136), Enum.Material.Metal, false)
	addVanPart(van, chassis, "RackShelfBot", Vector3.new(1.45, 0.14, 6.24), CFrame.new(-2.075, 1.22, 2.1), Color3.fromRGB(115, 124, 136), Enum.Material.Metal, false)

	-- ===== FRONT CAB (flush nose, sloped hood, clean windshield, zero clipping!) =====
	addVanPart(van, chassis, "CabFloor", Vector3.new(6.0, 0.25, 2.85), CFrame.new(0, 0.55, -4.275), darkTrim)
	-- Front engine bay / nose: Z = -7.15..-5.55, Y = 0.675..2.675
	addVanPart(van, chassis, "FrontNose", Vector3.new(6.7, 2.0, 1.6), CFrame.new(0, 1.675, -6.35), white)
	-- Flush grille & headlights on front face (Z = -7.15..-7.27)
	addVanPart(van, chassis, "Grille", Vector3.new(3.6, 0.90, 0.12), CFrame.new(0, 1.48, -7.21), darkTrim, nil, false)
	addVanPart(van, chassis, "HeadL", Vector3.new(1.15, 0.56, 0.12), CFrame.new(-2.45, 1.62, -7.21), Color3.fromRGB(255, 250, 215), Enum.Material.Neon, false)
	addVanPart(van, chassis, "HeadR", Vector3.new(1.15, 0.56, 0.12), CFrame.new(2.45, 1.62, -7.21), Color3.fromRGB(255, 250, 215), Enum.Material.Neon, false)
	-- Bumpers cleanly below nose & rear opening
	addVanPart(van, chassis, "FrontBumper", Vector3.new(6.85, 0.58, 0.52), CFrame.new(0, 0.42, -7.28), darkTrim)
	addVanPart(van, chassis, "RearBumper", Vector3.new(6.85, 0.58, 0.52), CFrame.new(0, 0.42, 7.22), darkTrim)

	-- A-Pillars & Windshield cleanly connecting FrontNose top (Y=2.675, Z=-5.55) to VanRoof front (Y=5.275, Z=-5.50)
	addVanPart(van, chassis, "PillarL", Vector3.new(0.35, 2.6, 0.35), CFrame.new(-3.175, 3.975, -5.52), white)
	addVanPart(van, chassis, "PillarR", Vector3.new(0.35, 2.6, 0.35), CFrame.new(3.175, 3.975, -5.52), white)
	local wind = addVanPart(van, chassis, "Windshield", Vector3.new(6.0, 2.58, 0.14), CFrame.new(0, 3.975, -5.52), winCol, Enum.Material.Glass, false)
	wind.Transparency = 0.68

	-- Side cab doors (Z = -5.35..-2.50, cleanly between Pillar and CargoWall)
	local doorDriver = addVanPart(van, chassis, "CabDoorL", Vector3.new(0.35, 2.0, 2.85), CFrame.new(-3.175, 1.675, -3.925), white)
	local doorPass = addVanPart(van, chassis, "CabDoorR", Vector3.new(0.35, 2.0, 2.85), CFrame.new(3.175, 1.675, -3.925), white)
	local winL = addVanPart(van, chassis, "SideWinL", Vector3.new(0.16, 2.58, 2.85), CFrame.new(-3.175, 3.975, -3.925), winCol, Enum.Material.Glass, false)
	winL.Transparency = 0.62
	local winR = addVanPart(van, chassis, "SideWinR", Vector3.new(0.16, 2.58, 2.85), CFrame.new(3.175, 3.975, -3.925), winCol, Enum.Material.Glass, false)
	winR.Transparency = 0.62

	-- Dashboard & Steering Wheel cleanly inside cab (behind FrontNose Z = -5.55)
	addVanPart(van, chassis, "Dashboard", Vector3.new(5.96, 0.85, 0.85), CFrame.new(0, 2.20, -5.05), Color3.fromRGB(30, 34, 42))
	local wheel = addVanPart(van, chassis, "SteeringWheel", Vector3.new(0.14, 1.0, 1.0), CFrame.new(-1.45, 2.75, -4.45) * CFrame.Angles(0, math.rad(90), math.rad(-20)), Color3.fromRGB(22, 24, 28), nil, false)
	wheel.Shape = Enum.PartType.Cylinder

	-- Side Mirrors cleanly outside pillars
	addVanPart(van, chassis, "MirrorArmL", Vector3.new(0.32, 0.12, 0.12), CFrame.new(-3.51, 3.05, -5.25), darkTrim, nil, false)
	addVanPart(van, chassis, "MirrorL", Vector3.new(0.18, 0.78, 0.36), CFrame.new(-3.76, 3.22, -5.25), darkTrim, nil, false)
	addVanPart(van, chassis, "MirrorArmR", Vector3.new(0.32, 0.12, 0.12), CFrame.new(3.51, 3.05, -5.25), darkTrim, nil, false)
	addVanPart(van, chassis, "MirrorR", Vector3.new(0.18, 0.78, 0.36), CFrame.new(3.76, 3.22, -5.25), darkTrim, nil, false)

	-- Exterior Blue Stripes & Brand Side Signs flush outside CargoWall (X = ±3.35 -> ±3.38)
	addVanPart(van, chassis, "StripeL", Vector3.new(0.04, 0.72, 12.2), CFrame.new(-3.37, 1.98, 0.75), blue, nil, false)
	addVanPart(van, chassis, "StripeR", Vector3.new(0.04, 0.72, 12.2), CFrame.new(3.37, 1.98, 0.75), blue, nil, false)
	for _, sideInfo in ipairs({ { -3.38, Enum.NormalId.Left }, { 3.38, Enum.NormalId.Right } }) do
		local sgPart = addVanPart(van, chassis, "SideSign", Vector3.new(0.04, 1.5, 6.2), CFrame.new(sideInfo[1], 3.7, 2.1), blue, nil, false)
		local sg = Instance.new("SurfaceGui")
		sg.Face = sideInfo[2]
		sg.Parent = sgPart
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Text = "BYTELINK\nWiFi Service"
		lbl.TextColor3 = Color3.new(1, 1, 1)
		lbl.Font = Enum.Font.GothamBold
		lbl.TextScaled = true
		lbl.Parent = sg
	end

	-- Roof Rack & Interactive Removable Yellow Extension Ladder (stacked cleanly on top of roof Y=5.675)
	roofLadderParts = {}
	addVanPart(van, chassis, "RackL", Vector3.new(0.22, 0.24, 8.2), CFrame.new(-2.7, 5.795, 2.0), Color3.fromRGB(130, 140, 152), Enum.Material.Metal, false)
	addVanPart(van, chassis, "RackR", Vector3.new(0.22, 0.24, 8.2), CFrame.new(2.7, 5.795, 2.0), Color3.fromRGB(130, 140, 152), Enum.Material.Metal, false)
	for z = -1.6, 5.6, 2.4 do
		addVanPart(van, chassis, "CrossBar", Vector3.new(5.6, 0.12, 0.22), CFrame.new(0, 5.975, z), Color3.fromRGB(130, 140, 152), Enum.Material.Metal, false)
	end
	table.insert(roofLadderParts, addVanPart(van, chassis, "LadderL", Vector3.new(0.18, 0.22, 7.6), CFrame.new(-1.8, 6.145, 2.0), Color3.fromRGB(246, 198, 42), Enum.Material.Metal, false))
	table.insert(roofLadderParts, addVanPart(van, chassis, "LadderR", Vector3.new(0.18, 0.22, 7.6), CFrame.new(-0.3, 6.145, 2.0), Color3.fromRGB(246, 198, 42), Enum.Material.Metal, false))
	for z = -1.2, 5.2, 1.05 do
		table.insert(roofLadderParts, addVanPart(van, chassis, "Rung", Vector3.new(1.32, 0.12, 0.14), CFrame.new(-1.05, 6.145, z), Color3.fromRGB(210, 168, 32), Enum.Material.Metal, false))
	end
	local ladderHit = addVanPart(van, chassis, "LadderHit", Vector3.new(3.2, 2.2, 7.8), CFrame.new(-2.4, 5.2, 2.0), Color3.new(1, 1, 1), nil, false)
	ladderHit.Transparency = 1
	local lpp = makePrompt(ladderHit, "LadderRoofPrompt", "Take Extension Ladder", "Van Roof Rack", Enum.KeyCode.G, 11)
	lpp.Triggered:Connect(function(player)
		onAction(player, "TOGGLE_VAN_LADDER")
	end)
	roofLadderPrompt = lpp

	-- Taillights cleanly on outer rear wall pillar ends (X = ±3.175, Z = 6.96) — zero conflict with doors!
	addVanPart(van, chassis, "TailL", Vector3.new(0.32, 1.15, 0.12), CFrame.new(-3.175, 1.65, 6.96), Color3.fromRGB(235, 52, 52), Enum.Material.Neon, false)
	addVanPart(van, chassis, "TailR", Vector3.new(0.32, 1.15, 0.12), CFrame.new(3.175, 1.65, 6.96), Color3.fromRGB(235, 52, 52), Enum.Material.Neon, false)

	-- Vertical rolling wheels with silver rims (cleanly outside chassis X = ±2.65!)
	local wheelOffsets = {
		CFrame.new(-3.18, -0.78, -4.5),
		CFrame.new(3.18, -0.78, -4.5),
		CFrame.new(-3.18, -0.78, 4.3),
		CFrame.new(3.18, -0.78, 4.3),
	}
	for i, wcf in ipairs(wheelOffsets) do
		local w = addVanPart(van, chassis, "Wheel" .. i, Vector3.new(0.88, 2.55, 2.55), wcf, Color3.fromRGB(28, 30, 34), nil, true)
		w.Shape = Enum.PartType.Cylinder
		local rim = addVanPart(van, chassis, "Rim" .. i, Vector3.new(0.92, 1.35, 1.35), wcf, Color3.fromRGB(190, 198, 208), Enum.Material.Metal, false)
		rim.Shape = Enum.PartType.Cylinder
	end

	-- ===== ANIMATED SWINGING REAR CARGO DOORS (flush inside opening X = ±2.98, Y = 2.975) =====
	local leftMotor, leftDoor = createDoorAssembly(van, chassis, "Left", Vector3.new(-2.98, 2.975, 6.82), white, winCol)
	local rightMotor, rightDoor = createDoorAssembly(van, chassis, "Right", Vector3.new(2.98, 2.975, 6.82), white, winCol)

	local cargoPad = addVanPart(van, chassis, "CargoInteract", Vector3.new(4.2, 2.8, 1.5), CFrame.new(0, 2.2, 5.2), Color3.new(1, 1, 1), nil, false)
	cargoPad.Transparency = 1
	local loadPrompt = makePrompt(cargoPad, "VanLoad", "Load Held Gear Into Van", "Cargo Rack", Enum.KeyCode.E, 10)
	loadPrompt.Enabled = false
	loadPrompt.Triggered:Connect(function(player)
		onAction(player, "VAN_LOAD")
	end)
	local takePrompt = makePrompt(cargoPad, "VanTake", "Take Gear From Van", "Cargo Rack", Enum.KeyCode.R, 10, Vector2.new(0, 56))
	takePrompt.Enabled = false
	takePrompt.Triggered:Connect(function(player)
		onAction(player, "VAN_TAKE")
	end)

	local openPrompts: { ProximityPrompt } = {}
	for _, dp in ipairs({ leftDoor, rightDoor }) do
		local pp = makePrompt(dp, "ToggleRearDoors", "Open Rear Doors", "Service Van", Enum.KeyCode.E, 10)
		table.insert(openPrompts, pp)
		pp.Triggered:Connect(function(player)
			doorOpen = not doorOpen
			leftDoor.CanCollide = not doorOpen
			rightDoor.CanCollide = not doorOpen
			for _, op in ipairs(openPrompts) do
				op.ActionText = if doorOpen then "Close Rear Doors" else "Open Rear Doors"
			end
			loadPrompt.Enabled = doorOpen
			takePrompt.Enabled = doorOpen
			onAction(player, "VAN_DOOR_TOGGLED", doorOpen)
		end)
	end
	openPrompts[2].MaxActivationDistance = 7

	local cFolder = Instance.new("Folder")
	cFolder.Name = "CargoModels"
	cFolder.Parent = van
	cargoRackFolder = cFolder

	-- ===== DRIVER SEAT + EXPLICIT "DRIVE VAN" PROMPTS =====
	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriverSeat"
	seat.Size = Vector3.new(2.0, 0.7, 2.0)
	seat.CFrame = chassis.CFrame * CFrame.new(-1.45, 1.55, -3.75)
	seat.MaxSpeed = MAX_SPEED
	seat.TurnSpeed = TURN_SPEED
	seat.Torque = 10000
	seat.HeadsUpDisplay = false
	seat.Anchored = false
	seat.CanCollide = false
	seat.Massless = true
	seat.Parent = van
	weld(chassis, seat)

	local enterPrompts: { ProximityPrompt } = {}
	for _, dpart in ipairs({ doorDriver, doorPass }) do
		local ep = makePrompt(dpart, "EnterVan", "Drive Van", "Service Van", Enum.KeyCode.E, 9)
		table.insert(enterPrompts, ep)
		ep.Triggered:Connect(function(player)
			local char = player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hum and not seat.Occupant then
				seat:Sit(hum)
			end
		end)
	end

	-- Cleanly exit right beside driver door with wall clearance check
	local lastDriverHum: Humanoid? = nil
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local occ = seat.Occupant
		local occupied = occ ~= nil
		for _, ep in ipairs(enterPrompts) do
			ep.Enabled = not occupied
		end
		if occ and occ:IsA("Humanoid") then
			lastDriverHum = occ
		elseif lastDriverHum then
			local hum = lastDriverHum
			lastDriverHum = nil
			task.delay(0.05, function()
				local char = hum.Parent
				local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root and chassis.Parent then
					local params = RaycastParams.new()
					params.FilterType = Enum.RaycastFilterType.Exclude
					params.FilterDescendantsInstances = { van, char }
					local candidateOffsets = {
						Vector3.new(-4.8, 0.8, -3.8),
						Vector3.new(4.8, 0.8, -3.8),
						Vector3.new(0, 0.8, 9.8),
					}
					local chosen = chassis.CFrame * CFrame.new(candidateOffsets[1])
					for _, off in ipairs(candidateOffsets) do
						local worldPt = (chassis.CFrame * CFrame.new(off)).Position
						local hit = workspace:Raycast(chassis.Position, worldPt - chassis.Position, params)
						if not hit then
							chosen = CFrame.new(worldPt.X, math.max(3.2, worldPt.Y), worldPt.Z)
							break
						end
					end
					root.CFrame = chosen
				end
			end)
		end
	end)

	van.Parent = parent

	local bodyGyro = Instance.new("AlignOrientation")
	bodyGyro.Mode = Enum.OrientationAlignmentMode.OneAttachment
	bodyGyro.MaxTorque = 1e6
	bodyGyro.Responsiveness = 16
	bodyGyro.RigidityEnabled = false
	local att = Instance.new("Attachment")
	att.Parent = chassis
	bodyGyro.Attachment0 = att
	bodyGyro.CFrame = startCF
	bodyGyro.Parent = chassis

	local heading = math.pi
	local currentSpeed = 0

	RunService.Heartbeat:Connect(function(dt)
		if not chassis.Parent then
			return
		end
		local targetAngle = if doorOpen then 1 else 0
		if math.abs(doorAngle - targetAngle) > 0.005 then
			doorAngle = doorAngle + (targetAngle - doorAngle) * math.min(1, dt * 8)
			local swing = math.rad(112) * doorAngle
			leftMotor.C0 = CFrame.new(-2.98, 2.975, 6.82) * CFrame.Angles(0, -swing, 0)
			rightMotor.C0 = CFrame.new(2.98, 2.975, 6.82) * CFrame.Angles(0, swing, 0)
		end

		local throttle = seat.ThrottleFloat
		local steer = seat.SteerFloat
		if seat.Occupant then
			local targetSpeed = if throttle >= 0 then throttle * MAX_SPEED else throttle * REVERSE_SPEED
			currentSpeed = currentSpeed + (targetSpeed - currentSpeed) * math.min(1, dt * 6)
			if math.abs(currentSpeed) > 1.2 then
				local dirSign = if currentSpeed >= 0 then 1 else -1
				heading = heading - steer * TURN_SPEED * dt * dirSign
			end
		else
			currentSpeed = currentSpeed * math.max(0, 1 - dt * 8)
		end

		local lookCF = CFrame.Angles(0, heading, 0)
		bodyGyro.CFrame = lookCF
		local forward = lookCF.LookVector
		local currentVel = chassis.AssemblyLinearVelocity
		chassis.AssemblyLinearVelocity = Vector3.new(forward.X * currentSpeed, currentVel.Y, forward.Z * currentSpeed)
	end)

	return van
end

return VehicleService
