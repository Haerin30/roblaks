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

local COL_SMOKE = Color3.fromRGB(14, 18, 24)
local COL_GLASS = Color3.fromRGB(18, 24, 32)
local COL_GLASS_TOP = Color3.fromRGB(34, 46, 56)
local COL_BORDER = Color3.fromRGB(224, 232, 240)
local COL_AMBER = Color3.fromRGB(228, 152, 38)
local COL_AMBER_BG = Color3.fromRGB(98, 66, 20)
local COL_TEXT = Color3.fromRGB(238, 242, 246)
local COL_MUTED = Color3.fromRGB(148, 160, 174)
local FONT_TITLE = Enum.Font.Jura
local FONT_BODY = Enum.Font.GothamMedium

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

local function addStroke(inst: GuiObject, col: Color3, thick: number, transparency: number?)
	local s = Instance.new("UIStroke")
	s.Color = col
	s.Thickness = thick
	s.Transparency = transparency or 0.76
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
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
		stepBadgeLbl.Text = "STEP 1 OF 2  //  DAMAGED WIRE DETECTED"
		stepBadgeLbl.TextColor3 = COL_AMBER

		local crimpBtn = Instance.new("TextButton")
		crimpBtn.Size = UDim2.fromOffset(264, 38)
		crimpBtn.AnchorPoint = Vector2.new(0.5, 0.5)
		crimpBtn.Position = UDim2.fromScale(0.5, 0.5)
		crimpBtn.BackgroundColor3 = COL_AMBER_BG
		crimpBtn.BackgroundTransparency = 0.44
		crimpBtn.BorderSizePixel = 0
		crimpBtn.Text = "STRIP & CRIMP CONNECTOR"
		crimpBtn.TextSize = 13
		crimpBtn.Font = FONT_TITLE
		crimpBtn.TextColor3 = Color3.fromRGB(255, 236, 198)
		crimpBtn.Modal = true
		crimpBtn.AutoButtonColor = false
		crimpBtn.ZIndex = 25
		crimpBtn.Parent = btnRow
		addStroke(crimpBtn, COL_AMBER, 1.0, 0.22)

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
		then "HARDWARE MOUNT  //  SELECT TO INSTALL"
		elseif payload.Condition == "LOOSE" then "LOOSE CONNECTOR  //  SELECT MATCHING PORT TO SEAT"
		else "PORT SELECTION  //  CHOOSE MATCHING INTERFACE"
	stepBadgeLbl.TextColor3 = COL_AMBER

	local count = #payload.Ports
	local gap = 10
	local btnW = math.clamp(math.floor((516 - (count - 1) * gap) / math.max(1, count)), 120, 220)
	local totalW = count * btnW + (count - 1) * gap
	local startX = math.floor((544 - totalW) * 0.5)

	for i, port in ipairs(payload.Ports) do
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(btnW, 38)
		b.Position = UDim2.fromOffset(startX + (i - 1) * (btnW + gap), 5)
		b.BackgroundColor3 = COL_SMOKE
		b.BackgroundTransparency = 0.44
		b.BorderSizePixel = 0
		b.Text = port.Label:upper()
		b.TextSize = 13
		b.Font = FONT_TITLE
		b.TextColor3 = COL_TEXT
		b.Modal = true
		b.AutoButtonColor = false
		b.ZIndex = 25
		b.Parent = btnRow
		addStroke(b, port.Color, 1.0, 0.28)

		local pBar = Instance.new("Frame")
		pBar.Size = UDim2.new(0, 3, 1, 0)
		pBar.BackgroundColor3 = port.Color
		pBar.BorderSizePixel = 0
		pBar.ZIndex = 26
		pBar.Parent = b

		b.MouseEnter:Connect(function()
			TweenService:Create(b, TweenInfo.new(0.10), { BackgroundColor3 = port.Color, BackgroundTransparency = 0.58 }):Play()
		end)
		b.MouseLeave:Connect(function()
			TweenService:Create(b, TweenInfo.new(0.10), { BackgroundColor3 = COL_SMOKE, BackgroundTransparency = 0.44 }):Play()
		end)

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
		titleLbl.Text = payload.DeviceLabel:upper()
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

	-- In-viewport modal button guarantees Roblox CameraModule unlocks cursor during zoomed wiring!
	local ub = Instance.new("TextButton")
	ub.Size = UDim2.fromOffset(2, 2)
	ub.Position = UDim2.fromOffset(0, 0)
	ub.BackgroundTransparency = 1
	ub.Text = ""
	ub.Active = false
	ub.Selectable = false
	ub.Modal = true
	ub.ZIndex = 0
	ub.Visible = false
	ub.Parent = parentGui
	unlockBtn = ub

	-- Sharp Tactical Smoked-Glass Workstation Bar docked cleanly at bottom-center
	local outer = Instance.new("Frame")
	outer.Name = "WorkZoomPanel"
	outer.Size = UDim2.fromOffset(564, 152)
	outer.AnchorPoint = Vector2.new(0.5, 1)
	outer.Position = UDim2.new(0.5, 0, 1, -24)
	outer.BackgroundColor3 = COL_GLASS
	outer.BackgroundTransparency = 0.30
	outer.BorderSizePixel = 0
	outer.Visible = false
	outer.ZIndex = 20
	outer.Parent = parentGui
	addStroke(outer, COL_BORDER, 1.0, 0.56)
	panelOuter = outer

	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, COL_GLASS_TOP),
		ColorSequenceKeypoint.new(0.5, COL_GLASS),
		ColorSequenceKeypoint.new(1, COL_SMOKE),
	})
	grad.Parent = outer

	local leftBar = Instance.new("Frame")
	leftBar.Size = UDim2.new(0, 3, 1, 0)
	leftBar.BackgroundColor3 = COL_AMBER
	leftBar.BorderSizePixel = 0
	leftBar.ZIndex = 21
	leftBar.Parent = outer

	local tLbl = Instance.new("TextLabel")
	tLbl.Size = UDim2.new(1, -64, 0, 26)
	tLbl.Position = UDim2.fromOffset(18, 12)
	tLbl.BackgroundTransparency = 1
	tLbl.Text = "DEVICE WORKSTATION"
	tLbl.TextSize = 18
	tLbl.Font = FONT_TITLE
	tLbl.TextColor3 = COL_TEXT
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.ZIndex = 24
	tLbl.Parent = outer
	titleLbl = tLbl

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(28, 28)
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.new(1, -12, 0, 10)
	closeBtn.BackgroundTransparency = 1
	closeBtn.Text = "×"
	closeBtn.TextSize = 24
	closeBtn.Font = FONT_BODY
	closeBtn.TextColor3 = COL_MUTED
	closeBtn.Modal = true
	closeBtn.AutoButtonColor = false
	closeBtn.ZIndex = 26
	closeBtn.Parent = outer
	closeBtn.MouseEnter:Connect(function()
		closeBtn.TextColor3 = COL_TEXT
	end)
	closeBtn.MouseLeave:Connect(function()
		closeBtn.TextColor3 = COL_MUTED
	end)
	closeBtn.MouseButton1Click:Connect(function()
		if not busySubmitting then
			closeZoom()
		end
	end)

	local div = Instance.new("Frame")
	div.Size = UDim2.new(1, -36, 0, 1)
	div.Position = UDim2.fromOffset(18, 42)
	div.BackgroundColor3 = COL_BORDER
	div.BackgroundTransparency = 0.78
	div.BorderSizePixel = 0
	div.ZIndex = 22
	div.Parent = outer

	local sLbl = Instance.new("TextLabel")
	sLbl.Size = UDim2.new(1, -36, 0, 18)
	sLbl.Position = UDim2.fromOffset(18, 48)
	sLbl.BackgroundTransparency = 1
	sLbl.Text = ""
	sLbl.TextSize = 12
	sLbl.Font = FONT_BODY
	sLbl.TextColor3 = COL_MUTED
	sLbl.TextXAlignment = Enum.TextXAlignment.Left
	sLbl.ZIndex = 23
	sLbl.Parent = outer
	subtitleLbl = sLbl

	local bLbl = Instance.new("TextLabel")
	bLbl.Size = UDim2.new(1, -36, 0, 18)
	bLbl.Position = UDim2.fromOffset(18, 70)
	bLbl.BackgroundTransparency = 1
	bLbl.Text = ""
	bLbl.TextSize = 11
	bLbl.Font = FONT_TITLE
	bLbl.TextColor3 = COL_AMBER
	bLbl.TextXAlignment = Enum.TextXAlignment.Center
	bLbl.ZIndex = 23
	bLbl.Parent = outer
	stepBadgeLbl = bLbl

	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -20, 0, 48)
	row.Position = UDim2.fromOffset(10, 94)
	row.BackgroundTransparency = 1
	row.ZIndex = 23
	row.Parent = outer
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
