--!strict
-- AmbientWorldService: Passing Philippine street vehicles (Jeepneys, Tricycles, Sedans)
-- with smooth obstacle braking + walking street pedestrians using the player's Roblox friends!

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local FriendNpcService = require(script.Parent.FriendNpcService)
local NpcAnimator = require(script.Parent.NpcAnimator)

local AmbientWorldService = {}

type WheelEntry = {
	Part: BasePart,
	Hub: BasePart?,
	Offset: CFrame,
	HubOffset: CFrame?,
}

type TrafficVehicle = {
	Model: Model,
	X: number,
	LaneZ: number,
	Dir: number, -- +1 Eastbound (+X), -1 Westbound (-X)
	Yaw: number,
	CruiseSpeed: number,
	CurrentSpeed: number,
	HalfLen: number,
	WheelRadius: number,
	WheelSpin: number,
	Wheels: { WheelEntry },
}

type PedestrianRoute = {
	Id: string,
	StartX: number,
	MinX: number,
	MaxX: number,
	SidewalkZ: number,
	Speed: number,
	ShirtColor: Color3,
}

local PEDESTRIAN_ROUTES: { PedestrianRoute } = {
	{
		Id = "pedestrian_1",
		StartX = -88,
		MinX = -148,
		MaxX = -42,
		SidewalkZ = -12.6,
		Speed = 7.4,
		ShirtColor = Color3.fromRGB(68, 152, 224),
	},
	{
		Id = "pedestrian_2",
		StartX = 18,
		MinX = -18,
		MaxX = 86,
		SidewalkZ = -12.6,
		Speed = 7.9,
		ShirtColor = Color3.fromRGB(228, 106, 92),
	},
	{
		Id = "pedestrian_3",
		StartX = 112,
		MinX = 68,
		MaxX = 176,
		SidewalkZ = -13.9,
		Speed = 7.1,
		ShirtColor = Color3.fromRGB(82, 184, 124),
	},
	{
		Id = "pedestrian_4",
		StartX = -62,
		MinX = -152,
		MaxX = 8,
		SidewalkZ = 15.1,
		Speed = 7.7,
		ShirtColor = Color3.fromRGB(232, 168, 62),
	},
	{
		Id = "pedestrian_5",
		StartX = 76,
		MinX = 24,
		MaxX = 164,
		SidewalkZ = 15.1,
		Speed = 7.3,
		ShirtColor = Color3.fromRGB(154, 108, 224),
	},
}

local worldRef: Folder? = nil
local onActionRef: ((Player, string, any?) -> ())? = nil
local trafficFolder: Folder? = nil
local pedFolder: Folder? = nil
local vehicles: { TrafficVehicle } = {}
local pedestrianRigs: { Model } = {}
local pedGeneration = 0
local heartbeatConn: RBXScriptConnection? = nil

local ROAD_WRAP_X = 236
local BODY_Y = 2.14 -- Road top is Y = 0.14, so local y = -2.0 touches the asphalt cleanly

local function makeVehPart(
	parent: Instance,
	baseCF: CFrame,
	name: string,
	size: Vector3,
	localCF: CFrame,
	color: Color3,
	material: Enum.Material?,
	canCollide: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = baseCF * localCF
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = if canCollide == nil then false else canCollide
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function makeVehSign(parent: BasePart, text: string, face: Enum.NormalId, textColor: Color3, bgColor: Color3?)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 36
	sg.AlwaysOnTop = false
	sg.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = if bgColor then 0 else 1
	if bgColor then
		lbl.BackgroundColor3 = bgColor
	end
	lbl.Text = text
	lbl.TextColor3 = textColor
	lbl.Font = Enum.Font.GothamBold
	lbl.TextScaled = true
	lbl.Parent = sg
end

local function addWheel(
	model: Model,
	baseCF: CFrame,
	wheels: { WheelEntry },
	name: string,
	width: number,
	diameter: number,
	localPos: Vector3
)
	local offset = CFrame.new(localPos)
	local tire = makeVehPart(model, baseCF, name, Vector3.new(width, diameter, diameter), offset, Color3.fromRGB(28, 30, 34), Enum.Material.SmoothPlastic, false)
	tire.Shape = Enum.PartType.Cylinder

	local hubOff = CFrame.new(localPos)
	local hub = makeVehPart(model, baseCF, name .. "_Hub", Vector3.new(width + 0.05, diameter * 0.52, diameter * 0.52), hubOff, Color3.fromRGB(205, 212, 222), Enum.Material.Metal, false)
	hub.Shape = Enum.PartType.Cylinder

	table.insert(wheels, {
		Part = tire,
		Hub = hub,
		Offset = offset,
		HubOffset = hubOff,
	})
end

-- ===== 1. STYLIZED LOW-POLY PHILIPPINE JEEPNEY =====
local function buildJeepney(parent: Instance, baseCF: CFrame, bodyColor: Color3, stripeColor: Color3, routeLabel: string): (Model, { WheelEntry })
	local m = Instance.new("Model")
	m.Name = "BarangayJeepney"
	m.Parent = parent

	local silver = Color3.fromRGB(214, 220, 228)
	local dark = Color3.fromRGB(36, 40, 48)
	local chrome = Color3.fromRGB(236, 240, 246)
	local wheels: { WheelEntry } = {}

	local root = makeVehPart(m, baseCF, "Chassis", Vector3.new(4.5, 0.55, 14.8), CFrame.new(0, -0.58, 0), dark, Enum.Material.Metal, true)
	m.PrimaryPart = root

	-- Engine hood & front grille (-Z is front)
	makeVehPart(m, baseCF, "Hood", Vector3.new(4.4, 1.55, 3.8), CFrame.new(0, 0.48, -5.5), bodyColor, nil, true)
	makeVehPart(m, baseCF, "ChromeNose", Vector3.new(4.44, 0.24, 3.82), CFrame.new(0, 1.32, -5.5), chrome, Enum.Material.Metal, false)
	makeVehPart(m, baseCF, "Grille", Vector3.new(3.2, 1.05, 0.10), CFrame.new(0, 0.42, -7.45), chrome, Enum.Material.Metal, false)
	makeVehPart(m, baseCF, "FrontBumper", Vector3.new(5.1, 0.36, 0.42), CFrame.new(0, -0.42, -7.62), chrome, Enum.Material.Metal, false)
	for _, sx in ipairs({ -1.65, 1.65 }) do
		local hl = makeVehPart(m, baseCF, "Headlight", Vector3.new(0.14, 0.56, 0.56), CFrame.new(sx, 0.56, -7.46) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(255, 244, 184), Enum.Material.Neon, false)
		hl.Shape = Enum.PartType.Cylinder
	end

	-- Cab & split windshield
	makeVehPart(m, baseCF, "CabBase", Vector3.new(5.1, 1.80, 2.2), CFrame.new(0, 0.60, -2.5), bodyColor, nil, true)
	local ws = makeVehPart(m, baseCF, "Windshield", Vector3.new(4.7, 1.25, 0.12), CFrame.new(0, 2.15, -3.52), Color3.fromRGB(148, 206, 238), Enum.Material.Glass, false)
	ws.Transparency = 0.35
	makeVehPart(m, baseCF, "WindDivider", Vector3.new(0.14, 1.28, 0.16), CFrame.new(0, 2.15, -3.52), chrome, Enum.Material.Metal, false)

	-- Rear passenger body with iconic colorful side stripe & open windows
	makeVehPart(m, baseCF, "PassSideL", Vector3.new(0.32, 1.80, 8.8), CFrame.new(-2.39, 0.60, 3.0), bodyColor, nil, true)
	makeVehPart(m, baseCF, "PassSideR", Vector3.new(0.32, 1.80, 8.8), CFrame.new(2.39, 0.60, 3.0), bodyColor, nil, true)
	makeVehPart(m, baseCF, "StripeL", Vector3.new(0.06, 0.44, 10.8), CFrame.new(-2.58, 0.72, 2.0), stripeColor, nil, false)
	makeVehPart(m, baseCF, "StripeR", Vector3.new(0.06, 0.44, 10.8), CFrame.new(2.58, 0.72, 2.0), stripeColor, nil, false)
	makeVehPart(m, baseCF, "BenchL", Vector3.new(1.1, 0.25, 8.2), CFrame.new(-1.65, 0.15, 3.0), Color3.fromRGB(132, 58, 48), nil, false)
	makeVehPart(m, baseCF, "BenchR", Vector3.new(1.1, 0.25, 8.2), CFrame.new(1.65, 0.15, 3.0), Color3.fromRGB(132, 58, 48), nil, false)

	-- Window pillars & galvanized silver Jeepney roof + route signboard
	for _, pz in ipairs({ -3.45, -1.35, 1.6, 4.5, 7.25 }) do
		makeVehPart(m, baseCF, "PillarL", Vector3.new(0.20, 1.45, 0.20), CFrame.new(-2.38, 2.22, pz), silver, Enum.Material.Metal, false)
		makeVehPart(m, baseCF, "PillarR", Vector3.new(0.20, 1.45, 0.20), CFrame.new(2.38, 2.22, pz), silver, Enum.Material.Metal, false)
	end
	makeVehPart(m, baseCF, "JeepRoof", Vector3.new(5.36, 0.26, 11.4), CFrame.new(0, 3.06, 1.9), silver, Enum.Material.Metal, true)
	local routeBoard = makeVehPart(m, baseCF, "RouteSign", Vector3.new(3.8, 0.62, 0.18), CFrame.new(0, 3.48, -3.65), Color3.fromRGB(250, 208, 48), nil, false)
	makeVehSign(routeBoard, routeLabel, Enum.NormalId.Front, Color3.fromRGB(22, 34, 82), Color3.fromRGB(252, 214, 54))

	-- Rear step & taillights
	makeVehPart(m, baseCF, "RearStep", Vector3.new(3.6, 0.22, 0.75), CFrame.new(0, -0.58, 7.65), silver, Enum.Material.Metal, false)
	for _, sx in ipairs({ -2.05, 2.05 }) do
		makeVehPart(m, baseCF, "Taillight", Vector3.new(0.45, 0.28, 0.10), CFrame.new(sx, 0.35, 7.45), Color3.fromRGB(232, 52, 52), Enum.Material.Neon, false)
	end

	-- 4 vertical wheels cleanly outside the 4.5-wide chassis (no overlap!)
	addWheel(m, baseCF, wheels, "WheelFL", 0.66, 2.70, Vector3.new(-2.72, -0.65, -5.2))
	addWheel(m, baseCF, wheels, "WheelFR", 0.66, 2.70, Vector3.new(2.72, -0.65, -5.2))
	addWheel(m, baseCF, wheels, "WheelRL", 0.66, 2.70, Vector3.new(-2.72, -0.65, 4.5))
	addWheel(m, baseCF, wheels, "WheelRR", 0.66, 2.70, Vector3.new(2.72, -0.65, 4.5))

	return m, wheels
end

-- ===== 2. STYLIZED LOW-POLY PHILIPPINE TRICYCLE =====
local function buildTricycle(parent: Instance, baseCF: CFrame, sidecarColor: Color3): (Model, { WheelEntry })
	local m = Instance.new("Model")
	m.Name = "BarangayTricycle"
	m.Parent = parent

	local dark = Color3.fromRGB(36, 40, 48)
	local chrome = Color3.fromRGB(218, 224, 232)
	local roofYellow = Color3.fromRGB(246, 196, 46)
	local wheels: { WheelEntry } = {}

	-- Invisible collision bounding box for clean obstacle interaction
	local root = makeVehPart(m, baseCF, "TrikeRoot", Vector3.new(4.2, 2.8, 5.4), CFrame.new(0.3, 0.1, 0), dark, nil, true)
	root.Transparency = 1
	m.PrimaryPart = root

	-- Left side: Motorcycle (x = -1.15)
	makeVehPart(m, baseCF, "MotoFrame", Vector3.new(0.62, 0.85, 4.2), CFrame.new(-1.15, -0.45, 0.1), dark, Enum.Material.Metal, false)
	makeVehPart(m, baseCF, "FuelTank", Vector3.new(0.76, 0.58, 1.3), CFrame.new(-1.15, 0.25, -0.65), Color3.fromRGB(204, 48, 48), nil, false)
	makeVehPart(m, baseCF, "MotoSeat", Vector3.new(0.72, 0.30, 1.65), CFrame.new(-1.15, 0.18, 0.85), dark, nil, false)
	makeVehPart(m, baseCF, "Handlebar", Vector3.new(1.75, 0.14, 0.14), CFrame.new(-1.15, 0.86, -1.35), chrome, Enum.Material.Metal, false)
	local hl = makeVehPart(m, baseCF, "Headlight", Vector3.new(0.14, 0.46, 0.46), CFrame.new(-1.15, 0.56, -2.05) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(255, 244, 182), Enum.Material.Neon, false)
	hl.Shape = Enum.PartType.Cylinder

	-- Stylized rider silhouette so the tricycle isn't driving itself!
	makeVehPart(m, baseCF, "RiderTorso", Vector3.new(0.95, 1.35, 0.62), CFrame.new(-1.15, 1.02, 0.65) * CFrame.Angles(math.rad(-10), 0, 0), Color3.fromRGB(48, 118, 196), nil, false)
	local rHead = makeVehPart(m, baseCF, "RiderHead", Vector3.new(0.76, 0.76, 0.76), CFrame.new(-1.15, 1.98, 0.52), Color3.fromRGB(232, 192, 158), nil, false)
	rHead.Shape = Enum.PartType.Ball

	-- Right side: Covered Passenger Sidecar (x = +1.15, facing curbside!)
	makeVehPart(m, baseCF, "SidecarFloor", Vector3.new(2.2, 0.22, 4.3), CFrame.new(1.15, -0.88, 0.1), dark, Enum.Material.Metal, false)
	makeVehPart(m, baseCF, "SidecarFront", Vector3.new(2.2, 1.45, 0.22), CFrame.new(1.15, -0.04, -1.94), sidecarColor, nil, false)
	makeVehPart(m, baseCF, "SidecarBack", Vector3.new(2.2, 1.75, 0.22), CFrame.new(1.15, 0.11, 2.14), sidecarColor, nil, false)
	makeVehPart(m, baseCF, "SidecarOuter", Vector3.new(0.20, 1.35, 3.86), CFrame.new(2.15, -0.09, 0.1), sidecarColor, nil, false)
	makeVehPart(m, baseCF, "SidecarSeat", Vector3.new(1.8, 0.34, 1.25), CFrame.new(1.15, -0.45, 1.25), Color3.fromRGB(58, 62, 72), nil, false)
	local scWin = makeVehPart(m, baseCF, "SidecarWin", Vector3.new(1.96, 1.05, 0.10), CFrame.new(1.15, 1.22, -1.94), Color3.fromRGB(152, 210, 242), Enum.Material.Glass, false)
	scWin.Transparency = 0.38

	-- Canopy posts & shared tricycle roof
	makeVehPart(m, baseCF, "PostFL", Vector3.new(0.12, 1.3, 0.12), CFrame.new(0.14, 1.32, -1.92), chrome, Enum.Material.Metal, false)
	makeVehPart(m, baseCF, "PostFR", Vector3.new(0.12, 1.3, 0.12), CFrame.new(2.16, 1.32, -1.92), chrome, Enum.Material.Metal, false)
	makeVehPart(m, baseCF, "PostRL", Vector3.new(0.12, 1.25, 0.12), CFrame.new(0.14, 1.36, 2.12), chrome, Enum.Material.Metal, false)
	makeVehPart(m, baseCF, "PostRR", Vector3.new(0.12, 1.25, 0.12), CFrame.new(2.16, 1.36, 2.12), chrome, Enum.Material.Metal, false)
	makeVehPart(m, baseCF, "TrikeRoof", Vector3.new(3.95, 0.18, 4.7), CFrame.new(0.38, 2.06, 0.1), roofYellow, Enum.Material.Metal, false)

	-- 3 vertical cylinder wheels (diameter 2.10 -> radius 1.05, center at y = -0.95)
	addWheel(m, baseCF, wheels, "MotoWheelF", 0.44, 2.10, Vector3.new(-1.15, -0.95, -2.15))
	addWheel(m, baseCF, wheels, "MotoWheelR", 0.44, 2.10, Vector3.new(-1.15, -0.95, 2.05))
	addWheel(m, baseCF, wheels, "SideWheel", 0.44, 2.10, Vector3.new(2.54, -0.95, 0.55))

	return m, wheels
end

-- ===== 3. STYLIZED LOW-POLY BARANGAY SEDAN =====
local function buildSedan(parent: Instance, baseCF: CFrame, bodyColor: Color3): (Model, { WheelEntry })
	local m = Instance.new("Model")
	m.Name = "BarangaySedan"
	m.Parent = parent

	local dark = Color3.fromRGB(34, 38, 46)
	local wheels: { WheelEntry } = {}

	local root = makeVehPart(m, baseCF, "Chassis", Vector3.new(4.3, 0.45, 11.2), CFrame.new(0, -0.68, 0), dark, Enum.Material.Metal, true)
	m.PrimaryPart = root

	makeVehPart(m, baseCF, "LowerBody", Vector3.new(4.7, 1.32, 11.8), CFrame.new(0, 0.21, 0), bodyColor, nil, true)
	makeVehPart(m, baseCF, "Cabin", Vector3.new(4.2, 1.30, 5.8), CFrame.new(0, 1.52, 0.35), bodyColor, nil, true)

	local fGlass = makeVehPart(m, baseCF, "FrontGlass", Vector3.new(3.86, 1.02, 0.10), CFrame.new(0, 1.52, -2.58), Color3.fromRGB(132, 188, 224), Enum.Material.Glass, false)
	fGlass.Transparency = 0.28
	local rGlass = makeVehPart(m, baseCF, "RearGlass", Vector3.new(3.86, 1.02, 0.10), CFrame.new(0, 1.52, 3.28), Color3.fromRGB(132, 188, 224), Enum.Material.Glass, false)
	rGlass.Transparency = 0.28
	local sGlassL = makeVehPart(m, baseCF, "SideGlassL", Vector3.new(0.08, 0.96, 4.9), CFrame.new(-2.12, 1.52, 0.35), Color3.fromRGB(110, 162, 198), Enum.Material.Glass, false)
	sGlassL.Transparency = 0.32
	local sGlassR = makeVehPart(m, baseCF, "SideGlassR", Vector3.new(0.08, 0.96, 4.9), CFrame.new(2.12, 1.52, 0.35), Color3.fromRGB(110, 162, 198), Enum.Material.Glass, false)
	sGlassR.Transparency = 0.32

	for _, sx in ipairs({ -1.6, 1.6 }) do
		makeVehPart(m, baseCF, "Headlight", Vector3.new(0.75, 0.32, 0.10), CFrame.new(sx, 0.35, -5.94), Color3.fromRGB(255, 246, 196), Enum.Material.Neon, false)
		makeVehPart(m, baseCF, "Taillight", Vector3.new(0.78, 0.32, 0.10), CFrame.new(sx, 0.38, 5.94), Color3.fromRGB(236, 52, 58), Enum.Material.Neon, false)
	end

	-- 4 vertical wheels (diameter 2.40 -> radius 1.20, center at y = -0.80)
	addWheel(m, baseCF, wheels, "WheelFL", 0.60, 2.40, Vector3.new(-2.52, -0.80, -3.65))
	addWheel(m, baseCF, wheels, "WheelFR", 0.60, 2.40, Vector3.new(2.52, -0.80, -3.65))
	addWheel(m, baseCF, wheels, "WheelRL", 0.60, 2.40, Vector3.new(-2.52, -0.80, 3.65))
	addWheel(m, baseCF, wheels, "WheelRR", 0.60, 2.40, Vector3.new(2.52, -0.80, 3.65))

	return m, wheels
end

local function spawnTraffic(parent: Instance)
	if trafficFolder then
		trafficFolder:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "StreetTraffic"
	folder.Parent = parent
	trafficFolder = folder
	vehicles = {}

	-- Eastbound (+X, Z = +5.0, yaw = -pi/2) & Westbound (-X, Z = -5.0, yaw = +pi/2)
	local specs = {
		{ Kind = "JEEP", X = -155, Dir = 1, Speed = 25, Col1 = Color3.fromRGB(218, 52, 46), Col2 = Color3.fromRGB(252, 206, 48), Route = "SAN ISIDRO - BAYAN" },
		{ Kind = "TRIKE", X = -25, Dir = 1, Speed = 22, Col1 = Color3.fromRGB(38, 128, 214), Col2 = Color3.new(), Route = "" },
		{ Kind = "SEDAN", X = 115, Dir = 1, Speed = 28, Col1 = Color3.fromRGB(236, 240, 246), Col2 = Color3.new(), Route = "" },
		{ Kind = "JEEP", X = 135, Dir = -1, Speed = 26, Col1 = Color3.fromRGB(36, 146, 86), Col2 = Color3.fromRGB(252, 196, 48), Route = "PALENGKE - HIGHWAY" },
		{ Kind = "TRIKE", X = -5, Dir = -1, Speed = 21, Col1 = Color3.fromRGB(224, 98, 42), Col2 = Color3.new(), Route = "" },
	}

	for _, sp in ipairs(specs) do
		local laneZ = if sp.Dir == 1 then 5.0 else -5.0
		local yaw = if sp.Dir == 1 then -math.pi * 0.5 else math.pi * 0.5
		local baseCF = CFrame.new(sp.X, BODY_Y, laneZ) * CFrame.Angles(0, yaw, 0)

		local model: Model
		local wheels: { WheelEntry }
		local halfLen = 6.5
		local wheelRadius = 1.20

		if sp.Kind == "JEEP" then
			model, wheels = buildJeepney(folder, baseCF, sp.Col1, sp.Col2, sp.Route)
			halfLen = 8.2
			wheelRadius = 1.35
		elseif sp.Kind == "TRIKE" then
			model, wheels = buildTricycle(folder, baseCF, sp.Col1)
			halfLen = 3.6
			wheelRadius = 1.05
		else
			model, wheels = buildSedan(folder, baseCF, sp.Col1)
			halfLen = 6.4
			wheelRadius = 1.20
		end

		table.insert(vehicles, {
			Model = model,
			X = sp.X,
			LaneZ = laneZ,
			Dir = sp.Dir,
			Yaw = yaw,
			CruiseSpeed = sp.Speed,
			CurrentSpeed = sp.Speed,
			HalfLen = halfLen,
			WheelRadius = wheelRadius,
			WheelSpin = 0,
			Wheels = wheels,
		})
	end
end

local function stepTraffic(dt: number)
	if #vehicles == 0 then
		return
	end

	-- Collect dynamic road obstacles (players crossing & player Service Van!)
	local obstacles: { { Pos: Vector3, PadX: number, PadZ: number } } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp then
			table.insert(obstacles, { Pos = hrp.Position, PadX = 4.5, PadZ = 4.8 })
		end
	end
	if worldRef then
		local van = worldRef:FindFirstChild("BasicServiceVan")
		local chassis = van and van:FindFirstChild("Chassis") :: BasePart?
		if chassis then
			table.insert(obstacles, { Pos = chassis.Position, PadX = 9.0, PadZ = 6.6 })
		end
	end

	for idx, v in ipairs(vehicles) do
		if not v.Model.Parent then
			continue
		end

		local blocked = false

		-- Check players & Service Van ahead in our lane
		for _, obs in ipairs(obstacles) do
			if math.abs(obs.Pos.Z - v.LaneZ) < obs.PadZ then
				local forwardDist = (obs.Pos.X - v.X) * v.Dir
				if forwardDist > -2.0 and forwardDist < (v.HalfLen + obs.PadX + 13.0) then
					blocked = true
					break
				end
			end
		end

		-- Check ahead traffic vehicles in the same lane so faster cars yield smoothly behind tricycles
		if not blocked then
			for j, other in ipairs(vehicles) do
				if j ~= idx and other.Dir == v.Dir then
					local forwardDist = (other.X - v.X) * v.Dir
					if forwardDist > 0 and forwardDist < (v.HalfLen + other.HalfLen + 11.5) then
						blocked = true
						break
					end
				end
			end
		end

		if blocked then
			v.CurrentSpeed = math.max(0, v.CurrentSpeed - 52 * dt)
		else
			v.CurrentSpeed = math.min(v.CruiseSpeed, v.CurrentSpeed + 22 * dt)
		end

		v.X += v.Dir * v.CurrentSpeed * dt

		-- Wrap cleanly at the ends of Maple St once clear
		if v.Dir == 1 and v.X > ROAD_WRAP_X then
			local spawnX = -ROAD_WRAP_X
			local clear = true
			for j, other in ipairs(vehicles) do
				if j ~= idx and other.Dir == 1 and math.abs(other.X - spawnX) < 34 then
					clear = false
					break
				end
			end
			if clear then
				v.X = spawnX
			end
		elseif v.Dir == -1 and v.X < -ROAD_WRAP_X then
			local spawnX = ROAD_WRAP_X
			local clear = true
			for j, other in ipairs(vehicles) do
				if j ~= idx and other.Dir == -1 and math.abs(other.X - spawnX) < 34 then
					clear = false
					break
				end
			end
			if clear then
				v.X = spawnX
			end
		end

		local baseCF = CFrame.new(v.X, BODY_Y, v.LaneZ) * CFrame.Angles(0, v.Yaw, 0)
		v.Model:PivotTo(baseCF)

		v.WheelSpin = (v.WheelSpin + (v.CurrentSpeed / v.WheelRadius) * dt) % (math.pi * 2)
		local spinCF = CFrame.Angles(-v.WheelSpin, 0, 0)
		for _, w in ipairs(v.Wheels) do
			w.Part.CFrame = baseCF * w.Offset * spinCF
			if w.Hub and w.HubOffset then
				w.Hub.CFrame = baseCF * w.HubOffset * spinCF
			end
		end
	end
end

-- ===== WALKING STREET PEDESTRIANS (REAL ROBLOX FRIENDS!) =====
local function attachPedBillboard(head: BasePart, text: string)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(210, 34)
	bb.StudsOffset = Vector3.new(0, 1.55, 0)
	bb.MaxDistance = 30
	bb.AlwaysOnTop = false
	bb.Parent = head

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	lbl.BackgroundTransparency = 0.25
	lbl.Text = text
	lbl.TextColor3 = Color3.fromRGB(224, 244, 255)
	lbl.TextSize = 12
	lbl.Font = Enum.Font.GothamBold
	lbl.Parent = bb

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 8)
	c.Parent = lbl
end

local function startPatrolLoop(rig: Model, route: PedestrianRoute, myGen: number, goingEastFirst: boolean)
	local headingEast = goingEastFirst

	local function walkNextLeg()
		if myGen ~= pedGeneration or not rig.Parent then
			return
		end
		local targetX = if headingEast then route.MaxX else route.MinX
		local dest = Vector3.new(targetX, 0.24, route.SidewalkZ)
		NpcAnimator.walkPath(rig, { dest }, route.Speed, function()
			if myGen ~= pedGeneration or not rig.Parent then
				return
			end
			NpcAnimator.setMode(rig, "IDLE")
			headingEast = not headingEast
			task.delay(1.6 + math.random() * 1.4, function()
				walkNextLeg()
			end)
		end)
	end

	walkNextLeg()
end

function AmbientWorldService.refreshPedestrians()
	if not worldRef then
		return
	end
	pedGeneration += 1
	local myGen = pedGeneration

	for _, old in ipairs(pedestrianRigs) do
		NpcAnimator.unregister(old)
		old:Destroy()
	end
	pedestrianRigs = {}

	if not pedFolder or not pedFolder.Parent then
		local f = Instance.new("Folder")
		f.Name = "StreetPedestrians"
		f.Parent = worldRef
		pedFolder = f
	end

	for idx, route in ipairs(PEDESTRIAN_ROUTES) do
		local friend, dispName = FriendNpcService.pickFriendOrFallbackName()
		local goingEast = (idx % 2 == 1)
		local startPos = Vector3.new(route.StartX, 0.24, route.SidewalkZ)
		local lookPos = Vector3.new(if goingEast then route.MaxX else route.MinX, 0.24, route.SidewalkZ)

		local rig, promptPart, head = FriendNpcService.spawnFriendRig(
			pedFolder :: Folder,
			"Pedestrian_" .. tostring(idx),
			startPos,
			lookPos,
			friend,
			route.ShirtColor
		)
		attachPedBillboard(head, dispName .. " • Neighbor")

		local pp = Instance.new("ProximityPrompt")
		pp.Name = "TalkPed_" .. route.Id
		pp.ActionText = "Talk to " .. dispName
		pp.ObjectText = "Barangay Neighbor"
		pp.KeyboardKeyCode = Enum.KeyCode.E
		pp.HoldDuration = 0
		pp.MaxActivationDistance = 11
		pp.RequiresLineOfSight = false
		pp.Parent = promptPart
		pp.Triggered:Connect(function(player)
			if onActionRef then
				onActionRef(player, "TALK_NPC", {
					NpcId = route.Id,
					SpeakerName = dispName,
					RoleTag = "Barangay Neighbor",
					Rig = rig,
				})
			end
		end)

		table.insert(pedestrianRigs, rig)
		startPatrolLoop(rig, route, myGen, goingEast)
	end
end

function AmbientWorldService.start(worldFolder: Folder, onAction: (Player, string, any?) -> ())
	worldRef = worldFolder
	onActionRef = onAction

	spawnTraffic(worldFolder)
	AmbientWorldService.refreshPedestrians()

	if heartbeatConn then
		heartbeatConn:Disconnect()
	end
	heartbeatConn = RunService.Heartbeat:Connect(stepTraffic)
end

return AmbientWorldService
