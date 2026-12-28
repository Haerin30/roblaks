--!strict
-- Detailed close-up camera zoom + animated 3D connector plug / port matching workstation!

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local ItemModels = require(Shared:WaitForChild("ItemModels"))

local player = Players.LocalPlayer

export type PortChoice = {
	Id: string,
	Label: string,
	Color: Color3,
}

export type WorkZoomPayload = {
	ActionId: string,
	DeviceLabel: string,
	TaskTitle: string,
	Condition: string, -- "MOUNT" | "MISSING" | "LOOSE" | "CUT"
	PlugKind: string,  -- "FIBER" | "RJ45" | "POWER" | "ONT" | "ROUTER"
	PlugColor: Color3,
	CamPos: Vector3,
	LookAt: Vector3,
	PortPos: Vector3,
	CorrectPortId: string,
	Ports: { PortChoice },
}

local WorkZoomController = {}

local COL_OUTLINE = Color3.fromRGB(14, 10, 32)
local COL_INNER_TOP = Color3.fromRGB(30, 22, 68)
local COL_INNER_BOT = Color3.fromRGB(17, 13, 42)
local COL_RIM_TOP = Color3.fromRGB(154, 72, 255)
local COL_RIM_BOT = Color3.fromRGB(88, 28, 206)
local COL_CLOSE_RED = Color3.fromRGB(246, 94, 114)
local FONT_TITLE = Enum.Font.FredokaOne
local FONT_BODY = Enum.Font.GothamBold

local isZoomed = false
local busySubmitting = false
local activePayload: WorkZoomPayload? = nil
local savedCamType: Enum.CameraType = Enum.CameraType.Custom
local savedCamMode: Enum.CameraMode = Enum.CameraMode.LockFirstPerson
local savedWalkSpeed = 16
local savedJumpPower = 50
local needsCrimp = false
local previewModel: Model? = nil
local onZoomStateChanged: ((boolean) -> ())? = nil

local rootGui: ScreenGui? = nil
local panelOuter: Frame? = nil
local titleLbl: TextLabel? = nil
local subtitleLbl: TextLabel? = nil
local stepBadgeLbl: TextLabel? = nil
local btnRow: Frame? = nil
local unlockBtn: TextButton? = nil

local function addCorner(inst: GuiObject, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = inst
end

local function addStroke(inst: GuiObject, col: Color3, thick: number)
	local s = Instance.new("UIStroke")
	s.Color = col
	s.Thickness = thick
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
end

local function addTextStroke(lbl: Instance, thick: number)
	local s = Instance.new("UIStroke")
	s.Color = COL_OUTLINE
	s.Thickness = thick
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Parent = lbl
end

local function addGrad(inst: GuiObject, topC: Color3, botC: Color3)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(topC, botC)
	g.Rotation = 90
	g.Parent = inst
end

local function makePlugPart(parent: Instance, name: string, size: Vector3, offset: CFrame, col: Color3, mat: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = offset
	p.Color = col
	p.Material = mat or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

-- Builds a crisp 3D close-up connector plug (or hardware piece) positioned facing the port!
local function buildPlugPreview(payload: WorkZoomPayload, frayed: boolean): Model
	if previewModel then
		previewModel:Destroy()
		previewModel = nil
	end

	local model = Instance.new("Model")
	model.Name = "WorkZoomPlugPreview"

	if payload.PlugKind == "ONT" then
		model = ItemModels.create("ont_box", 1.15)
		model.Name = "WorkZoomPlugPreview"
	elseif payload.PlugKind == "ROUTER" then
		model = ItemModels.create("router_budget", 1.15)
		model.Name = "WorkZoomPlugPreview"
	else
		local root = makePlugPart(model, "Root", Vector3.new(0.1, 0.1, 0.1), CFrame.new(), Color3.new(1, 1, 1))
		root.Transparency = 1
		model.PrimaryPart = root

		if frayed then
			-- Frayed cut cable end waiting to be stripped & crimped!
			makePlugPart(model, "Jacket", Vector3.new(0.12, 0.12, 0.95), CFrame.new(0, 0, 0.55), payload.PlugColor)
			makePlugPart(model, "CutSpark", Vector3.new(0.16, 0.16, 0.16), CFrame.new(0, 0, 0.04), Color3.fromRGB(255, 78, 78), Enum.Material.Neon, Enum.PartType.Ball)
			makePlugPart(model, "Strand1", Vector3.new(0.03, 0.03, 0.20), CFrame.new(0.04, 0.03, -0.04) * CFrame.Angles(0.2, 0.3, 0), Color3.fromRGB(235, 196, 86), Enum.Material.Metal)
			makePlugPart(model, "Strand2", Vector3.new(0.03, 0.03, 0.18), CFrame.new(-0.04, -0.02, -0.04) * CFrame.Angles(-0.2, -0.25, 0), Color3.fromRGB(235, 196, 86), Enum.Material.Metal)
		elseif payload.PlugKind == "FIBER" then
			-- Realistic green SC/APC fiber optic connector + white ceramic ferrule + yellow drop boot!
			makePlugPart(model, "Ferrule", Vector3.new(0.05, 0.05, 0.16), CFrame.new(0, 0, -0.22), Color3.fromRGB(245, 248, 252))
			makePlugPart(model, "GreenHousing", Vector3.new(0.18, 0.16, 0.34), CFrame.new(0, 0, 0.0), Color3.fromRGB(42, 206, 98))
			makePlugPart(model, "Boot", Vector3.new(0.12, 0.12, 0.24), CFrame.new(0, 0, 0.28), Color3.fromRGB(32, 36, 42))
			makePlugPart(model, "CableLead", Vector3.new(0.09, 0.09, 0.85), CFrame.new(0, 0, 0.80), payload.PlugColor)
		elseif payload.PlugKind == "POWER" then
			-- Molded AC 2-prong wall plug + silver prongs + black cable
			makePlugPart(model, "ProngL", Vector3.new(0.04, 0.12, 0.22), CFrame.new(-0.09, 0, -0.24), Color3.fromRGB(208, 214, 224), Enum.Material.Metal)
			makePlugPart(model, "ProngR", Vector3.new(0.04, 0.12, 0.22), CFrame.new(0.09, 0, -0.24), Color3.fromRGB(208, 214, 224), Enum.Material.Metal)
			makePlugPart(model, "PlugBody", Vector3.new(0.34, 0.26, 0.32), CFrame.new(0, 0, 0.02), Color3.fromRGB(34, 38, 44))
			makePlugPart(model, "CableLead", Vector3.new(0.11, 0.11, 0.85), CFrame.new(0, 0, 0.60), Color3.fromRGB(28, 30, 34))
		else
			-- Translucent RJ45 Ethernet plug with gold contact pins & strain boot
			makePlugPart(model, "GoldPins", Vector3.new(0.16, 0.04, 0.12), CFrame.new(0, 0.07, -0.18), Color3.fromRGB(246, 202, 58), Enum.Material.Metal)
			makePlugPart(model, "CrystalHead", Vector3.new(0.22, 0.18, 0.30), CFrame.new(0, 0, -0.06), Color3.fromRGB(215, 232, 248), Enum.Material.Glass).Transparency = 0.25
			makePlugPart(model, "Clip", Vector3.new(0.10, 0.08, 0.22), CFrame.new(0, 0.11, -0.02) * CFrame.Angles(math.rad(-14), 0, 0), Color3.fromRGB(220, 235, 250))
			makePlugPart(model, "Boot", Vector3.new(0.16, 0.15, 0.24), CFrame.new(0, 0, 0.20), payload.PlugColor)
			makePlugPart(model, "CableLead", Vector3.new(0.10, 0.10, 0.85), CFrame.new(0, 0, 0.72), payload.PlugColor)
		end
	end

	-- Position hovering just outside the target port, aimed straight at PortPos!
	local awayDir = (payload.CamPos - payload.PortPos).Unit
	local hoverDist = if payload.Condition == "LOOSE" then 0.55 elseif payload.PlugKind == "ONT" or payload.PlugKind == "ROUTER" then 0.85 else 0.95
	local hoverPos = payload.PortPos + awayDir * hoverDist
	local cf = if payload.PlugKind == "ONT" or payload.PlugKind == "ROUTER"
		then CFrame.new(hoverPos) * CFrame.Angles(0, math.rad(-90), 0)
		else CFrame.lookAt(hoverPos, payload.PortPos)
	if payload.Condition == "LOOSE" then
		cf = cf * CFrame.Angles(math.rad(12), math.rad(-10), 0)
	end
	model:PivotTo(cf)
	model.Parent = workspace
	previewModel = model
	return model
end

local function animatePlugIntoPort(payload: WorkZoomPayload, onDone: () -> ())
	local model = previewModel
	if not model then
		onDone()
		return
	end
	local startCF = model:GetPivot()
	local targetCF = if payload.PlugKind == "ONT" or payload.PlugKind == "ROUTER"
		then CFrame.new(payload.PortPos) * CFrame.Angles(0, math.rad(-90), 0)
		else CFrame.lookAt(payload.PortPos, payload.PortPos + (payload.PortPos - payload.CamPos).Unit)

	-- Smooth animated slide + tactile click into socket using a CFrameValue tween!
	local proxy = Instance.new("CFrameValue")
	proxy.Value = startCF
	local conn = proxy.Changed:Connect(function(newCF)
		if model.Parent then
			model:PivotTo(newCF)
		end
	end)
	local tw = TweenService:Create(proxy, TweenInfo.new(0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Value = targetCF })
	tw.Completed:Connect(function()
		conn:Disconnect()
		proxy:Destroy()
		onDone()
	end)
	tw:Play()
end

local function setPlayerMovementFrozen(frozen: boolean)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	if frozen then
		savedWalkSpeed = if hum.WalkSpeed > 0 then hum.WalkSpeed else 16
		savedJumpPower = if hum.JumpPower > 0 then hum.JumpPower else 50
		hum.WalkSpeed = 0
		hum.JumpPower = 0
	else
		hum.WalkSpeed = savedWalkSpeed
		hum.JumpPower = savedJumpPower
	end
end

local function closeZoom()
	if not isZoomed then
		return
	end
	isZoomed = false
	busySubmitting = false
	activePayload = nil

	if previewModel then
		previewModel:Destroy()
		previewModel = nil
	end
	if panelOuter then
		panelOuter.Visible = false
	end
	if unlockBtn then
		unlockBtn.Visible = false
	end

	setPlayerMovementFrozen(false)

	local cam = workspace.CurrentCamera
	if cam then
		cam.CameraType = savedCamType
	end
	player.CameraMode = savedCamMode

	if onZoomStateChanged then
		onZoomStateChanged(false)
	end
end

local function rebuildActionButtons(payload: WorkZoomPayload)
	if not btnRow or not stepBadgeLbl then
		return
	end
	for _, ch in ipairs(btnRow:GetChildren()) do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end

	if needsCrimp then
		stepBadgeLbl.Text = "STEP 1 OF 2  •  DAMAGED WIRE DETECTED"
		stepBadgeLbl.TextColor3 = Color3.fromRGB(255, 198, 86)

		local crimpBtn = Instance.new("TextButton")
		crimpBtn.Size = UDim2.fromOffset(270, 46)
		crimpBtn.AnchorPoint = Vector2.new(0.5, 0.5)
		crimpBtn.Position = UDim2.fromScale(0.5, 0.5)
		crimpBtn.BackgroundColor3 = Color3.new(1, 1, 1)
		crimpBtn.Text = "STRIP & CRIMP CONNECTOR"
		crimpBtn.TextSize = 18
		crimpBtn.Font = FONT_TITLE
		crimpBtn.TextColor3 = Color3.new(1, 1, 1)
		crimpBtn.Modal = true
		crimpBtn.ZIndex = 25
		crimpBtn.Parent = btnRow
		addCorner(crimpBtn, 14)
		addGrad(crimpBtn, Color3.fromRGB(255, 196, 68), Color3.fromRGB(224, 118, 28))
		addStroke(crimpBtn, COL_OUTLINE, 2.8)
		addTextStroke(crimpBtn, 2.0)

		crimpBtn.MouseButton1Click:Connect(function()
			if busySubmitting then
				return
			end
			needsCrimp = false
			-- Swap frayed tip for freshly crimped glossy connector right in front of the camera!
			buildPlugPreview(payload, false)
			rebuildActionButtons(payload)
		end)
		return
	end

	stepBadgeLbl.Text = if payload.Condition == "MOUNT"
		then "ALIGN HARDWARE  •  CLICK TO MOUNT"
		elseif payload.Condition == "LOOSE" then "LOOSE CONNECTOR  •  CLICK MATCHING PORT TO SEAT"
		else "SELECT THE CORRECT PORT TO PLUG IN"
	stepBadgeLbl.TextColor3 = Color3.fromRGB(124, 232, 255)

	local count = #payload.Ports
	local gap = 12
	local btnW = math.clamp(math.floor((510 - (count - 1) * gap) / math.max(1, count)), 120, 220)
	local totalW = count * btnW + (count - 1) * gap
	local startX = math.floor((540 - totalW) * 0.5)

	for i, port in ipairs(payload.Ports) do
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(btnW, 46)
		b.Position = UDim2.fromOffset(startX + (i - 1) * (btnW + gap), 4)
		b.BackgroundColor3 = Color3.new(1, 1, 1)
		b.Text = port.Label
		b.TextSize = 16
		b.Font = FONT_TITLE
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Modal = true
		b.ZIndex = 25
		b.Parent = btnRow
		addCorner(b, 14)
		local darker = port.Color:Lerp(Color3.new(0, 0, 0), 0.28)
		addGrad(b, port.Color, darker)
		addStroke(b, COL_OUTLINE, 2.8)
		addTextStroke(b, 2.0)

		b.MouseButton1Click:Connect(function()
			if busySubmitting or not activePayload then
				return
			end
			if port.Id ~= payload.CorrectPortId then
				-- Educational feedback: wrong port!
				if stepBadgeLbl then
					stepBadgeLbl.Text = "WRONG PORT! Check the color/label and try again."
					stepBadgeLbl.TextColor3 = Color3.fromRGB(255, 112, 128)
				end
				local orig = b.Position
				TweenService:Create(b, TweenInfo.new(0.06), { Position = orig + UDim2.fromOffset(6, 0) }):Play()
				task.delay(0.06, function()
					TweenService:Create(b, TweenInfo.new(0.06), { Position = orig - UDim2.fromOffset(6, 0) }):Play()
					task.delay(0.06, function()
						TweenService:Create(b, TweenInfo.new(0.06), { Position = orig }):Play()
					end)
				end)
				return
			end

			busySubmitting = true
			if stepBadgeLbl then
				stepBadgeLbl.Text = "SEATING & LOCKING CONNECTOR..."
				stepBadgeLbl.TextColor3 = Color3.fromRGB(116, 248, 166)
			end
			animatePlugIntoPort(payload, function()
				Net.getEvent("CompleteWorkZoom"):FireServer(payload.ActionId)
			end)
		end)
	end
end

local function startZoom(payload: WorkZoomPayload)
	if isZoomed then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end

	isZoomed = true
	busySubmitting = false
	activePayload = payload
	needsCrimp = (payload.Condition == "CUT")

	savedCamType = cam.CameraType
	savedCamMode = player.CameraMode

	if onZoomStateChanged then
		onZoomStateChanged(true)
	end

	setPlayerMovementFrozen(true)
	player.CameraMode = Enum.CameraMode.Classic
	cam.CameraType = Enum.CameraType.Scriptable

	-- Smooth zoom right up to the device port!
	local targetCF = CFrame.lookAt(payload.CamPos, payload.LookAt)
	TweenService:Create(cam, TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = targetCF,
	}):Play()

	buildPlugPreview(payload, needsCrimp)

	if titleLbl then
		titleLbl.Text = payload.DeviceLabel
	end
	if subtitleLbl then
		subtitleLbl.Text = payload.TaskTitle
	end
	rebuildActionButtons(payload)

	if panelOuter then
		panelOuter.Visible = true
	end
	if unlockBtn then
		unlockBtn.Visible = true
	end
end

function WorkZoomController.isActive(): boolean
	return isZoomed
end

function WorkZoomController.init(parentGui: ScreenGui, stateCb: (boolean) -> ())
	rootGui = parentGui
	onZoomStateChanged = stateCb

	-- Hidden modal button guarantees mouse cursor unlocks immediately during zoomed wiring!
	local ub = Instance.new("TextButton")
	ub.Size = UDim2.fromOffset(1, 1)
	ub.Position = UDim2.fromOffset(-10, -10)
	ub.BackgroundTransparency = 1
	ub.Text = ""
	ub.Modal = true
	ub.Visible = false
	ub.Parent = parentGui
	unlockBtn = ub

	-- Glossy Purple-Rimmed Workstation Bar docked cleanly at bottom-center!
	local outer = Instance.new("Frame")
	outer.Name = "WorkZoomPanel"
	outer.Size = UDim2.fromOffset(572, 152)
	outer.AnchorPoint = Vector2.new(0.5, 1)
	outer.Position = UDim2.new(0.5, 0, 1, -24)
	outer.BackgroundColor3 = Color3.new(1, 1, 1)
	outer.Visible = false
	outer.ZIndex = 20
	outer.Parent = parentGui
	addCorner(outer, 22)
	addGrad(outer, COL_RIM_TOP, COL_RIM_BOT)
	addStroke(outer, COL_OUTLINE, 3.2)
	panelOuter = outer

	local body = Instance.new("Frame")
	body.Size = UDim2.new(1, -14, 1, -14)
	body.Position = UDim2.fromOffset(7, 7)
	body.BackgroundColor3 = Color3.new(1, 1, 1)
	body.ZIndex = 21
	body.Parent = outer
	addCorner(body, 17)
	addGrad(body, COL_INNER_TOP, COL_INNER_BOT)
	addStroke(body, Color3.fromRGB(78, 42, 156), 1.8)

	-- Floating tilted title overlapping top-left rim (matches HUD style!)
	local tLbl = Instance.new("TextLabel")
	tLbl.Size = UDim2.fromOffset(360, 38)
	tLbl.Position = UDim2.fromOffset(12, -22)
	tLbl.BackgroundTransparency = 1
	tLbl.Text = "Device Workstation"
	tLbl.TextSize = 28
	tLbl.Font = FONT_TITLE
	tLbl.TextColor3 = Color3.new(1, 1, 1)
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.Rotation = -2
	tLbl.ZIndex = 26
	tLbl.Parent = outer
	addTextStroke(tLbl, 3.2)
	titleLbl = tLbl

	-- Coral-red X cancel button overlapping top-right corner
	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(38, 38)
	closeBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	closeBtn.Position = UDim2.new(1, -6, 0, 6)
	closeBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	closeBtn.Text = "X"
	closeBtn.TextSize = 20
	closeBtn.Font = FONT_TITLE
	closeBtn.TextColor3 = Color3.new(1, 1, 1)
	closeBtn.Modal = true
	closeBtn.ZIndex = 26
	closeBtn.Parent = outer
	addCorner(closeBtn, 19)
	addGrad(closeBtn, Color3.fromRGB(255, 118, 134), COL_CLOSE_RED)
	addStroke(closeBtn, COL_OUTLINE, 2.8)
	addTextStroke(closeBtn, 2.0)
	closeBtn.MouseButton1Click:Connect(function()
		if not busySubmitting then
			closeZoom()
		end
	end)

	local sLbl = Instance.new("TextLabel")
	sLbl.Size = UDim2.new(1, -32, 0, 22)
	sLbl.Position = UDim2.fromOffset(16, 16)
	sLbl.BackgroundTransparency = 1
	sLbl.Text = ""
	sLbl.TextSize = 14
	sLbl.Font = FONT_BODY
	sLbl.TextColor3 = Color3.fromRGB(224, 228, 250)
	sLbl.TextXAlignment = Enum.TextXAlignment.Center
	sLbl.ZIndex = 23
	sLbl.Parent = body
	addTextStroke(sLbl, 1.5)
	subtitleLbl = sLbl

	local bLbl = Instance.new("TextLabel")
	bLbl.Size = UDim2.new(1, -32, 0, 20)
	bLbl.Position = UDim2.fromOffset(16, 40)
	bLbl.BackgroundTransparency = 1
	bLbl.Text = ""
	bLbl.TextSize = 13
	bLbl.Font = FONT_TITLE
	bLbl.TextColor3 = Color3.fromRGB(124, 232, 255)
	bLbl.TextXAlignment = Enum.TextXAlignment.Center
	bLbl.ZIndex = 23
	bLbl.Parent = body
	addTextStroke(bLbl, 1.6)
	stepBadgeLbl = bLbl

	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -18, 0, 56)
	row.Position = UDim2.fromOffset(9, 68)
	row.BackgroundTransparency = 1
	row.ZIndex = 23
	row.Parent = body
	btnRow = row

	UserInputService.InputBegan:Connect(function(input, gp)
		if gp then
			return
		end
		if isZoomed and not busySubmitting and input.KeyCode == Enum.KeyCode.Escape then
			closeZoom()
		end
	end)

	Net.getEvent("StartWorkZoom").OnClientEvent:Connect(function(payload: WorkZoomPayload)
		startZoom(payload)
	end)

	Net.getEvent("WorkZoomResult").OnClientEvent:Connect(function(res: { Ok: boolean, Message: string })
		if not isZoomed then
			return
		end
		if res.Ok then
			if previewModel then
				previewModel:Destroy()
				previewModel = nil
			end
			if stepBadgeLbl then
				stepBadgeLbl.Text = "LOCKED IN!  " .. res.Message
				stepBadgeLbl.TextColor3 = Color3.fromRGB(108, 248, 162)
			end
			-- Brief 0.65s pause so the player enjoys watching the real LED turn GREEN & cable appear!
			task.delay(0.65, function()
				closeZoom()
			end)
		else
			busySubmitting = false
			if stepBadgeLbl then
				stepBadgeLbl.Text = res.Message
				stepBadgeLbl.TextColor3 = Color3.fromRGB(255, 112, 128)
			end
		end
	end)
end

return WorkZoomController
