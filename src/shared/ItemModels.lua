--!strict
-- Shared procedural stylized low-poly 3D models for all ISP hardware & cables.
-- Clean non-overlapping tolerances for shelves, van cargo, house mounts, and 1st-person viewmodel.

local ItemModels = {}

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = offset
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function makeCableCoil(model: Model, color: Color3, accentColor: Color3, hasBrick: boolean)
	-- Three cleanly spaced coiled cable rings (axis along Z)
	for i = 0, 2 do
		local z = -0.14 + i * 0.14
		part(model, "Coil" .. i, Vector3.new(0.11, 0.92, 0.92), CFrame.new(0, 0, z) * CFrame.Angles(0, math.rad(90), 0), color, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	end
	-- Inner dark core disc cleanly proud of rings (no coplanar Z-fighting)
	part(model, "Core", Vector3.new(0.42, 0.58, 0.58), CFrame.new(0, 0, 0) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(36, 42, 50), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	-- Velcro tie straps wrapping cleanly around the Z thickness at top & bottom
	part(model, "StrapTop", Vector3.new(0.16, 0.18, 0.44), CFrame.new(0, 0.42, 0), Color3.fromRGB(28, 32, 38))
	part(model, "StrapBot", Vector3.new(0.16, 0.18, 0.44), CFrame.new(0, -0.42, 0), Color3.fromRGB(28, 32, 38))
	-- Connector tips extending cleanly forward
	part(model, "LeadA", Vector3.new(0.08, 0.08, 0.34), CFrame.new(0.32, 0.28, -0.34) * CFrame.Angles(math.rad(12), math.rad(-20), 0), color)
	part(model, "PlugA", Vector3.new(0.15, 0.15, 0.22), CFrame.new(0.41, 0.32, -0.58) * CFrame.Angles(math.rad(12), math.rad(-20), 0), accentColor)
	part(model, "LeadB", Vector3.new(0.08, 0.08, 0.32), CFrame.new(-0.30, -0.22, -0.32) * CFrame.Angles(math.rad(-10), math.rad(18), 0), color)
	part(model, "PlugB", Vector3.new(0.15, 0.15, 0.22), CFrame.new(-0.38, -0.26, -0.54) * CFrame.Angles(math.rad(-10), math.rad(18), 0), accentColor)

	if hasBrick then
		-- AC power adapter brick hanging cleanly below coil (clear of StrapBot at Y=-0.51)
		part(model, "AdapterBrick", Vector3.new(0.46, 0.28, 0.68), CFrame.new(0, -0.66, 0), Color3.fromRGB(30, 34, 40))
		part(model, "BrickLed", Vector3.new(0.06, 0.06, 0.06), CFrame.new(0, -0.50, 0.22), Color3.fromRGB(70, 235, 130), Enum.Material.Neon, Enum.PartType.Ball)
		part(model, "ProngL", Vector3.new(0.04, 0.16, 0.07), CFrame.new(-0.07, -0.88, 0.20), Color3.fromRGB(195, 200, 210), Enum.Material.Metal)
		part(model, "ProngR", Vector3.new(0.04, 0.16, 0.07), CFrame.new(0.07, -0.88, 0.20), Color3.fromRGB(195, 200, 210), Enum.Material.Metal)
	end
end

function ItemModels.create(itemId: string, scale: number?): Model
	local model = Instance.new("Model")
	model.Name = "Item_" .. itemId

	local root = part(model, "Root", Vector3.new(0.1, 0.1, 0.1), CFrame.new(), Color3.new(1, 1, 1))
	root.Transparency = 1
	model.PrimaryPart = root

	if itemId == "ont_box" then
		-- White sleek wall-mount fiber optical terminal (layered flush, zero Z-fighting)
		part(model, "Body", Vector3.new(1.14, 1.04, 0.34), CFrame.new(0, 0, 0), Color3.fromRGB(238, 242, 246))
		part(model, "FacePlate", Vector3.new(1.02, 0.88, 0.04), CFrame.new(0, 0, -0.19), Color3.fromRGB(252, 253, 255))
		part(model, "AccentBar", Vector3.new(1.02, 0.16, 0.02), CFrame.new(0, 0.28, -0.22), Color3.fromRGB(36, 118, 210))
		-- Vent ribs cleanly on top surface (Y = 0.52..0.55)
		for i = -2, 2 do
			part(model, "Vent" .. i, Vector3.new(0.11, 0.03, 0.20), CFrame.new(i * 0.19, 0.535, 0.02), Color3.fromRGB(185, 194, 204))
		end
		-- Side mounting tabs flush outside body (X = ±0.57..±0.73)
		part(model, "TabL", Vector3.new(0.16, 0.22, 0.08), CFrame.new(-0.65, 0, 0.12), Color3.fromRGB(215, 222, 230))
		part(model, "TabR", Vector3.new(0.16, 0.22, 0.08), CFrame.new(0.65, 0, 0.12), Color3.fromRGB(215, 222, 230))
		-- Bottom sockets cleanly below body (Y = -0.52..-0.64)
		part(model, "FiberPort", Vector3.new(0.18, 0.12, 0.18), CFrame.new(-0.28, -0.58, 0), Color3.fromRGB(48, 196, 98))
		part(model, "WanPort", Vector3.new(0.22, 0.12, 0.18), CFrame.new(0.24, -0.58, 0), Color3.fromRGB(48, 128, 238))
		-- LEDs cleanly in front of AccentBar (Z = -0.25)
		part(model, "LedPwr", Vector3.new(0.08, 0.08, 0.08), CFrame.new(-0.30, 0.28, -0.25), Color3.fromRGB(65, 228, 120), Enum.Material.Neon, Enum.PartType.Ball)
		part(model, "LedPon", Vector3.new(0.08, 0.08, 0.08), CFrame.new(0.0, 0.28, -0.25), Color3.fromRGB(65, 228, 120), Enum.Material.Neon, Enum.PartType.Ball)
		part(model, "LedLos", Vector3.new(0.08, 0.08, 0.08), CFrame.new(0.30, 0.28, -0.25), Color3.fromRGB(42, 48, 56), Enum.Material.Neon, Enum.PartType.Ball)
	elseif itemId == "router_budget" then
		-- Dual-band AC1200 matte-charcoal WiFi router (non-overlapping stacked shells)
		part(model, "Base", Vector3.new(1.56, 0.20, 1.00), CFrame.new(0, -0.06, 0), Color3.fromRGB(32, 36, 44))
		part(model, "TopShell", Vector3.new(1.48, 0.16, 0.92), CFrame.new(0, 0.12, 0), Color3.fromRGB(48, 54, 66))
		-- Blue accent strip & vent ribs cleanly on top of TopShell (Y = 0.20..0.23)
		part(model, "Stripe", Vector3.new(1.36, 0.03, 0.08), CFrame.new(0, 0.215, -0.28), Color3.fromRGB(48, 152, 245), Enum.Material.Neon)
		for i = -4, 4 do
			part(model, "Rib" .. i, Vector3.new(0.05, 0.03, 0.40), CFrame.new(i * 0.14, 0.215, 0.12), Color3.fromRGB(24, 28, 34))
		end
		-- 4 Articulated rear antennas cleanly clear of chassis back (Z = 0.50+)
		local antXs = { -0.62, -0.26, 0.26, 0.62 }
		for idx, ax in ipairs(antXs) do
			local tilt = if idx == 1 then math.rad(14) elseif idx == 4 then math.rad(-14) else 0
			part(model, "AntBase" .. idx, Vector3.new(0.11, 0.14, 0.12), CFrame.new(ax, 0.02, 0.56), Color3.fromRGB(24, 26, 32))
			part(model, "Ant" .. idx, Vector3.new(0.075, 0.90, 0.10), CFrame.new(ax, 0.54, 0.60) * CFrame.Angles(math.rad(10), 0, tilt), Color3.fromRGB(28, 32, 38))
		end
		-- Rear port jacks flush on rear face (Z = 0.50..0.56)
		part(model, "PortWan", Vector3.new(0.16, 0.12, 0.06), CFrame.new(-0.34, -0.06, 0.53), Color3.fromRGB(46, 132, 245))
		part(model, "PortLan1", Vector3.new(0.16, 0.12, 0.06), CFrame.new(-0.10, -0.06, 0.53), Color3.fromRGB(245, 148, 46))
		part(model, "PortLan2", Vector3.new(0.16, 0.12, 0.06), CFrame.new(0.14, -0.06, 0.53), Color3.fromRGB(60, 200, 120))
		part(model, "PortPwr", Vector3.new(0.06, 0.10, 0.10), CFrame.new(0.44, -0.06, 0.53) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(20, 22, 26), nil, Enum.PartType.Cylinder)
		-- Front LED array cleanly proud of front face (Z = -0.52)
		for i = 0, 4 do
			local lx = -0.44 + i * 0.22
			local col = if i == 0 then Color3.fromRGB(65, 228, 120) elseif i == 4 then Color3.fromRGB(64, 178, 255) else Color3.fromRGB(42, 48, 56)
			part(model, "Led" .. i, Vector3.new(0.065, 0.065, 0.065), CFrame.new(lx, -0.02, -0.52), col, Enum.Material.Neon, Enum.PartType.Ball)
		end
	elseif itemId == "cable_fiber_drop" then
		makeCableCoil(model, Color3.fromRGB(248, 208, 46), Color3.fromRGB(42, 198, 92), false)
	elseif itemId == "cable_eth_patch" then
		makeCableCoil(model, Color3.fromRGB(46, 132, 245), Color3.fromRGB(168, 212, 255), false)
	elseif itemId == "cable_power_cord" then
		makeCableCoil(model, Color3.fromRGB(44, 48, 56), Color3.fromRGB(185, 190, 198), true)
	elseif itemId == "tool_ladder" then
		-- Yellow fiberglass extension ladder (rungs cleanly between rails, zero overlap!)
		local railCol = Color3.fromRGB(246, 198, 42)
		local rungCol = Color3.fromRGB(190, 198, 208)
		part(model, "RailL", Vector3.new(0.10, 2.2, 0.14), CFrame.new(-0.32, 0, 0), railCol)
		part(model, "RailR", Vector3.new(0.10, 2.2, 0.14), CFrame.new(0.32, 0, 0), railCol)
		for i = -3, 3 do
			part(model, "Rung" .. i, Vector3.new(0.54, 0.08, 0.09), CFrame.new(0, i * 0.28, 0), rungCol, Enum.Material.Metal)
		end
	else
		part(model, "Fallback", Vector3.new(0.8, 0.8, 0.8), CFrame.new(), Color3.fromRGB(160, 170, 185))
	end

	if scale and scale ~= 1 then
		model:ScaleTo(scale)
	end
	return model
end

return ItemModels
