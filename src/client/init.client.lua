--!strict
-- WiFi Service Simulator — Tactical Translucent Glass HUD & Operations Overlay (v0.2.1)

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
player.CameraMode = Enum.CameraMode.LockFirstPerson

-- Keep standard Roblox Backpack / Hotbar enabled
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, true)
end)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))
local Items = require(Shared:WaitForChild("Registries"):WaitForChild("Items"))
local WorkZoomController = require(script.WorkZoomController)
local DialogueController = require(script.DialogueController)

local snapshot: Types.CompanySnapshot? = nil
local currentSeat: VehicleSeat? = nil
local cursorUnlocked = false
local activeTabId = "Dispatch"

local settings = {
	Music = true,
	SFX = true,
	FirstPerson = true,
	Crosshair = true,
}

-- ===== TACTICAL SMOKED-GLASS DESIGN TOKENS =====
local FONT_HDR = Enum.Font.Jura
local FONT_BODY = Enum.Font.GothamMedium
local FONT_BOLD = Enum.Font.GothamSemibold
local FONT_MONO = Enum.Font.Code

local COL_SMOKE = Color3.fromRGB(14, 18, 24)
local COL_GLASS = Color3.fromRGB(18, 24, 32)
local COL_GLASS_TOP = Color3.fromRGB(34, 46, 56)
local COL_ROW = Color3.fromRGB(24, 30, 38)
local COL_BORDER = Color3.fromRGB(224, 232, 240)
local COL_AMBER = Color3.fromRGB(228, 152, 38)
local COL_AMBER_BG = Color3.fromRGB(98, 66, 20)
local COL_TEXT = Color3.fromRGB(238, 242, 246)
local COL_MUTED = Color3.fromRGB(148, 160, 174)
local COL_OK = Color3.fromRGB(112, 220, 158)
local COL_ERR = Color3.fromRGB(228, 96, 104)

-- Camera backdrop BlurEffect for frosted glass overlays
local uiBlur = Lighting:FindFirstChild("WifiSimUIBlur") :: BlurEffect?
if not uiBlur then
	local b = Instance.new("BlurEffect")
	b.Name = "WifiSimUIBlur"
	b.Size = 0
	b.Enabled = true
	b.Parent = Lighting
	uiBlur = b
end

local function setBlurEnabled(on: boolean, strength: number?)
	if not uiBlur then
		return
	end
	TweenService:Create(uiBlur, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = if on then (strength or 18) else 0,
	}):Play()
end

-- ===== UI PRIMITIVES =====
local function formatNumber(n: number): string
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return out
end

local function addHairline(inst: GuiObject, color: Color3?, transparency: number?, thickness: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color or COL_BORDER
	s.Thickness = thickness or 1
	s.Transparency = transparency or 0.68
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

local function addGlassGradient(inst: GuiObject)
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, COL_GLASS_TOP),
		ColorSequenceKeypoint.new(0.45, COL_GLASS),
		ColorSequenceKeypoint.new(1, COL_SMOKE),
	})
	g.Parent = inst
end

local function makeLabel(
	parent: Instance,
	size: UDim2,
	pos: UDim2,
	text: string,
	textSize: number,
	color: Color3?,
	font: Enum.Font?,
	xAlign: Enum.TextXAlignment?
): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Size = size
	lbl.Position = pos
	lbl.BackgroundTransparency = 1
	lbl.Text = text
	lbl.TextSize = textSize
	lbl.TextColor3 = color or COL_TEXT
	lbl.Font = font or FONT_HDR
	lbl.TextXAlignment = xAlign or Enum.TextXAlignment.Left
	lbl.TextYAlignment = Enum.TextYAlignment.Center
	lbl.Parent = parent
	return lbl
end

local function makeDivider(parent: Instance, pos: UDim2, size: UDim2, transparency: number?)
	local line = Instance.new("Frame")
	line.Size = size
	line.Position = pos
	line.BackgroundColor3 = COL_BORDER
	line.BackgroundTransparency = transparency or 0.80
	line.BorderSizePixel = 0
	line.ZIndex = (parent:IsA("GuiObject") and parent.ZIndex or 1) + 1
	line.Parent = parent
	return line
end

-- Sharp rectangular tactical button (Amber primary or Crisp Outline secondary)
local function makeTacticalBtn(
	parent: Instance,
	size: UDim2,
	pos: UDim2,
	text: string,
	style: "AMBER" | "OUTLINE" | "DANGER",
	onClick: (() -> ())?
): TextButton
	local isAmber = style == "AMBER"
	local isDanger = style == "DANGER"
	local baseBg = if isAmber then COL_AMBER_BG elseif isDanger then Color3.fromRGB(92, 30, 36) else COL_SMOKE
	local baseBgT = if isAmber then 0.52 elseif isDanger then 0.56 else 0.72
	local hoverBgT = if isAmber then 0.28 elseif isDanger then 0.34 else 0.46
	local strokeCol = if isAmber then COL_AMBER elseif isDanger then COL_ERR else COL_BORDER
	local strokeT = if isAmber then 0.22 elseif isDanger then 0.28 else 0.58

	local btn = Instance.new("TextButton")
	btn.Size = size
	btn.Position = pos
	btn.BackgroundColor3 = baseBg
	btn.BackgroundTransparency = baseBgT
	btn.BorderSizePixel = 0
	btn.Text = text:upper()
	btn.TextSize = 13
	btn.Font = FONT_HDR
	btn.TextColor3 = if isAmber then Color3.fromRGB(255, 236, 198) elseif isDanger then Color3.fromRGB(255, 206, 210) else COL_TEXT
	btn.Modal = true
	btn.AutoButtonColor = false
	btn.ZIndex = 16
	btn.Parent = parent
	local st = addHairline(btn, strokeCol, strokeT, 1)

	btn.MouseEnter:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundTransparency = hoverBgT }):Play()
		TweenService:Create(st, TweenInfo.new(0.12), { Transparency = 0.05 }):Play()
	end)
	btn.MouseLeave:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundTransparency = baseBgT }):Play()
		TweenService:Create(st, TweenInfo.new(0.12), { Transparency = strokeT }):Play()
	end)
	if onClick then
		btn.MouseButton1Click:Connect(onClick)
	end
	return btn
end

-- Image 1 style Section Header: Breadcrumb + ALL-CAPS Title + dotted track + thin X + hairline rule
local function makeSectionHeader(parent: Instance, breadcrumbPrefix: string, breadcrumbLeaf: string, titleText: string, onClose: () -> ()): TextLabel
	local breadRow = Instance.new("Frame")
	breadRow.Size = UDim2.new(1, 0, 0, 16)
	breadRow.Position = UDim2.fromOffset(0, 0)
	breadRow.BackgroundTransparency = 1
	breadRow.ZIndex = 15
	breadRow.Parent = parent

	local preLbl = makeLabel(breadRow, UDim2.new(0, 210, 1, 0), UDim2.new(), breadcrumbPrefix:upper(), 11, COL_MUTED, FONT_HDR, Enum.TextXAlignment.Left)
	preLbl.ZIndex = 15
	local leafLbl = makeLabel(breadRow, UDim2.new(0, 220, 1, 0), UDim2.fromOffset(math.min(200, #breadcrumbPrefix * 7 + 6), 0), breadcrumbLeaf:upper(), 11, COL_AMBER, FONT_HDR, Enum.TextXAlignment.Left)
	leafLbl.ZIndex = 15

	local titleLbl = makeLabel(parent, UDim2.new(1, -44, 0, 34), UDim2.fromOffset(0, 16), titleText:upper(), 28, COL_TEXT, FONT_HDR, Enum.TextXAlignment.Left)
	titleLbl.ZIndex = 15

	-- Subtle dotted rule across right side of header
	local dots = makeLabel(parent, UDim2.new(0, 220, 0, 20), UDim2.new(1, -258, 0, 24), "·  ·  ·  ·  ·  ·  ·  ·  ·  ·  ·  ·  ·  ·", 12, COL_MUTED, FONT_BODY, Enum.TextXAlignment.Right)
	dots.TextTransparency = 0.55
	dots.ZIndex = 15

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(30, 30)
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.new(1, 0, 0, 18)
	closeBtn.BackgroundTransparency = 1
	closeBtn.Text = "×"
	closeBtn.TextSize = 26
	closeBtn.Font = FONT_BODY
	closeBtn.TextColor3 = COL_MUTED
	closeBtn.Modal = true
	closeBtn.AutoButtonColor = false
	closeBtn.ZIndex = 16
	closeBtn.Parent = parent
	closeBtn.MouseEnter:Connect(function()
		closeBtn.TextColor3 = COL_TEXT
	end)
	closeBtn.MouseLeave:Connect(function()
		closeBtn.TextColor3 = COL_MUTED
	end)
	closeBtn.MouseButton1Click:Connect(onClose)

	makeDivider(parent, UDim2.fromOffset(0, 56), UDim2.new(1, 0, 0, 1), 0.74)
	return titleLbl
end

-- Image 1 style Square [X] Amber Checkbox row
local function addTacticalCheckbox(parent: Instance, pos: UDim2, labelText: string, initialVal: boolean, onToggle: (boolean) -> ())
	local row = Instance.new("TextButton")
	row.Size = UDim2.fromOffset(260, 28)
	row.Position = pos
	row.BackgroundTransparency = 1
	row.Text = ""
	row.Modal = true
	row.AutoButtonColor = false
	row.ZIndex = 16
	row.Parent = parent

	local box = Instance.new("Frame")
	box.Size = UDim2.fromOffset(18, 18)
	box.Position = UDim2.fromOffset(0, 5)
	box.BackgroundColor3 = COL_SMOKE
	box.BackgroundTransparency = 0.45
	box.BorderSizePixel = 0
	box.ZIndex = 17
	box.Parent = row
	local boxStroke = addHairline(box, if initialVal then COL_AMBER else COL_BORDER, if initialVal then 0.25 else 0.62, 1)

	local checkLbl = makeLabel(box, UDim2.fromScale(1, 1), UDim2.new(), if initialVal then "X" else "", 12, COL_AMBER, FONT_HDR, Enum.TextXAlignment.Center)
	checkLbl.ZIndex = 18

	local txt = makeLabel(row, UDim2.new(1, -28, 1, 0), UDim2.fromOffset(28, 0), labelText:upper(), 13, COL_TEXT, FONT_HDR, Enum.TextXAlignment.Left)
	txt.ZIndex = 17

	local val = initialVal
	row.MouseEnter:Connect(function()
		txt.TextColor3 = Color3.new(1, 1, 1)
	end)
	row.MouseLeave:Connect(function()
		txt.TextColor3 = COL_TEXT
	end)
	row.MouseButton1Click:Connect(function()
		val = not val
		checkLbl.Text = if val then "X" else ""
		boxStroke.Color = if val then COL_AMBER else COL_BORDER
		boxStroke.Transparency = if val then 0.25 else 0.62
		onToggle(val)
	end)
end

-- Image 1 style Bottom-Left Keybind Badge (`(ESC) Back`)
local function addKeyHint(parent: Instance, xPos: number, keyText: string, actionLabel: string): number
	local badgeW = math.max(24, #keyText * 7 + 12)
	local badge = Instance.new("Frame")
	badge.Size = UDim2.fromOffset(badgeW, 20)
	badge.Position = UDim2.fromOffset(xPos, 0)
	badge.BackgroundColor3 = COL_SMOKE
	badge.BackgroundTransparency = 0.48
	badge.BorderSizePixel = 0
	badge.ZIndex = 16
	badge.Parent = parent
	addHairline(badge, COL_AMBER, 0.32, 1)
	local kLbl = makeLabel(badge, UDim2.fromScale(1, 1), UDim2.new(), keyText, 10, COL_AMBER, FONT_HDR, Enum.TextXAlignment.Center)
	kLbl.ZIndex = 17

	local lblW = #actionLabel * 7 + 16
	local aLbl = makeLabel(parent, UDim2.fromOffset(lblW, 20), UDim2.fromOffset(xPos + badgeW + 7, 0), actionLabel, 12, COL_MUTED, FONT_BODY, Enum.TextXAlignment.Left)
	aLbl.ZIndex = 16
	return xPos + badgeW + lblW + 14
end

-- ===== ROOT SCREENGUI =====
local gui = Instance.new("ScreenGui")
gui.Name = "WifiSimHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

-- Crisp minimal crosshair dot
local crosshair = Instance.new("Frame")
crosshair.Name = "Crosshair"
crosshair.Size = UDim2.fromOffset(4, 4)
crosshair.AnchorPoint = Vector2.new(0.5, 0.5)
crosshair.Position = UDim2.fromScale(0.5, 0.5)
crosshair.BackgroundColor3 = COL_TEXT
crosshair.BackgroundTransparency = 0.20
crosshair.BorderSizePixel = 0
crosshair.Parent = gui
addHairline(crosshair, Color3.new(0, 0, 0), 0.45, 1)

-- In-viewport invisible modal button so Roblox's first-person CameraModule reliably frees the cursor!
local cursorUnlockBtn = Instance.new("TextButton")
cursorUnlockBtn.Name = "ModalCursorUnlock"
cursorUnlockBtn.Size = UDim2.fromOffset(2, 2)
cursorUnlockBtn.Position = UDim2.fromOffset(0, 0)
cursorUnlockBtn.BackgroundTransparency = 1
cursorUnlockBtn.Text = ""
cursorUnlockBtn.Active = false
cursorUnlockBtn.Selectable = false
cursorUnlockBtn.Modal = true
cursorUnlockBtn.ZIndex = 0
cursorUnlockBtn.Visible = false
cursorUnlockBtn.Parent = gui

-- Forward declarations
local openOverlayTab: (string) -> ()
local closeOverlay: () -> ()
local closeReportCard: () -> ()

-- ===== IN-GAME MINIMALIST TACTICAL HUD (Unobstructed Gameplay Layer) =====
local hudLayer = Instance.new("Frame")
hudLayer.Name = "GameplayHUD"
hudLayer.Size = UDim2.fromScale(1, 1)
hudLayer.BackgroundTransparency = 1
hudLayer.ZIndex = 2
hudLayer.Parent = gui

-- TOP-LEFT TELEMETRY STRIP (Inspired by Image 1 top-left clock/playtime readout)
local topLeftStrip = Instance.new("Frame")
topLeftStrip.Name = "TopLeftTelemetry"
topLeftStrip.Size = UDim2.fromOffset(378, 46)
topLeftStrip.Position = UDim2.fromOffset(22, 16)
topLeftStrip.BackgroundColor3 = COL_SMOKE
topLeftStrip.BackgroundTransparency = 0.58
topLeftStrip.BorderSizePixel = 0
topLeftStrip.ZIndex = 3
topLeftStrip.Parent = hudLayer
addHairline(topLeftStrip, COL_BORDER, 0.80, 1)

local topLeftAccent = Instance.new("Frame")
topLeftAccent.Size = UDim2.new(0, 2, 1, 0)
topLeftAccent.BackgroundColor3 = COL_AMBER
topLeftAccent.BorderSizePixel = 0
topLeftAccent.ZIndex = 4
topLeftAccent.Parent = topLeftStrip

local function makeMetricSlot(x: number, w: number, glyph: string, valInit: string, subInit: string, onClick: () -> ()): TextLabel
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(w, 46)
	btn.Position = UDim2.fromOffset(x, 0)
	btn.BackgroundTransparency = 1
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.ZIndex = 4
	btn.Parent = topLeftStrip

	makeLabel(btn, UDim2.fromOffset(24, 46), UDim2.fromOffset(10, 0), glyph, 16, COL_AMBER, FONT_HDR, Enum.TextXAlignment.Center).ZIndex = 5
	local vLbl = makeLabel(btn, UDim2.new(1, -38, 0, 22), UDim2.fromOffset(36, 5), valInit, 16, COL_TEXT, FONT_HDR, Enum.TextXAlignment.Left)
	vLbl.ZIndex = 5
	makeLabel(btn, UDim2.new(1, -38, 0, 14), UDim2.fromOffset(36, 26), subInit, 9, COL_MUTED, FONT_HDR, Enum.TextXAlignment.Left).ZIndex = 5

	btn.MouseEnter:Connect(function()
		btn.BackgroundColor3 = Color3.new(1, 1, 1)
		btn.BackgroundTransparency = 0.92
	end)
	btn.MouseLeave:Connect(function()
		btn.BackgroundTransparency = 1
	end)
	btn.MouseButton1Click:Connect(onClick)
	return vLbl
end

local cashValLbl = makeMetricSlot(4, 126, "$", "300", "COMPANY CASH", function()
	openOverlayTab("Shop")
end)
makeDivider(topLeftStrip, UDim2.fromOffset(132, 9), UDim2.fromOffset(1, 28), 0.82)
local repValLbl = makeMetricSlot(135, 118, "★", "0", "REPUTATION", function()
	openOverlayTab("Stats")
end)
makeDivider(topLeftStrip, UDim2.fromOffset(255, 9), UDim2.fromOffset(1, 28), 0.82)
local jobsValLbl = makeMetricSlot(258, 116, "✓", "0", "JOBS DONE", function()
	openOverlayTab("Dispatch")
end)

-- TOP-RIGHT OBJECTIVE + QUICK NAV STRIP (Minimal sharp smoked glass)
local objBox = Instance.new("Frame")
objBox.Name = "ObjectiveReadout"
objBox.Size = UDim2.fromOffset(356, 46)
objBox.AnchorPoint = Vector2.new(1, 0)
objBox.Position = UDim2.new(1, -22, 0, 16)
objBox.BackgroundColor3 = COL_SMOKE
objBox.BackgroundTransparency = 0.56
objBox.BorderSizePixel = 0
objBox.ZIndex = 3
objBox.Parent = hudLayer
addHairline(objBox, COL_BORDER, 0.80, 1)

local objAccent = Instance.new("Frame")
objAccent.Size = UDim2.new(0, 2, 1, 0)
objAccent.AnchorPoint = Vector2.new(1, 0)
objAccent.Position = UDim2.fromScale(1, 0)
objAccent.BackgroundColor3 = COL_AMBER
objAccent.BorderSizePixel = 0
objAccent.ZIndex = 4
objAccent.Parent = objBox

local objBreadcrumbLbl = makeLabel(objBox, UDim2.new(1, -20, 0, 14), UDim2.fromOffset(10, 5), "DISPATCH // STANDBY", 10, COL_AMBER, FONT_HDR, Enum.TextXAlignment.Right)
objBreadcrumbLbl.ZIndex = 5
local objMainLbl = makeLabel(objBox, UDim2.new(1, -20, 0, 22), UDim2.fromOffset(10, 20), "WAITING FOR CLIENT CALL", 13, COL_TEXT, FONT_HDR, Enum.TextXAlignment.Right)
objMainLbl.TextTruncate = Enum.TextTruncate.AtEnd
objMainLbl.ZIndex = 5

-- Compact tactical quick-tab strip tucked cleanly underneath the objective box
local quickNav = Instance.new("Frame")
quickNav.Name = "QuickNavStrip"
quickNav.Size = UDim2.fromOffset(356, 24)
quickNav.AnchorPoint = Vector2.new(1, 0)
quickNav.Position = UDim2.new(1, -22, 0, 66)
quickNav.BackgroundTransparency = 1
quickNav.ZIndex = 3
quickNav.Parent = hudLayer

local quickTabs = {
	{ Label = "JOBS", Tab = "Dispatch" },
	{ Label = "SHOP", Tab = "Shop" },
	{ Label = "VAN", Tab = "Van" },
	{ Label = "STATS", Tab = "Stats" },
	{ Label = "MENU", Tab = "Settings" },
}
local ticketDot: Frame
local qW = 68
for i, qt in ipairs(quickTabs) do
	local qb = Instance.new("TextButton")
	qb.Size = UDim2.fromOffset(qW, 22)
	qb.Position = UDim2.fromOffset((i - 1) * (qW + 4), 0)
	qb.BackgroundColor3 = COL_SMOKE
	qb.BackgroundTransparency = 0.62
	qb.BorderSizePixel = 0
	qb.Text = qt.Label
	qb.TextSize = 10
	qb.Font = FONT_HDR
	qb.TextColor3 = COL_MUTED
	qb.AutoButtonColor = false
	qb.ZIndex = 4
	qb.Parent = quickNav
	local st = addHairline(qb, COL_BORDER, 0.82, 1)

	if qt.Tab == "Dispatch" then
		local dot = Instance.new("Frame")
		dot.Size = UDim2.fromOffset(5, 5)
		dot.Position = UDim2.fromOffset(5, 8)
		dot.BackgroundColor3 = COL_AMBER
		dot.BorderSizePixel = 0
		dot.Visible = false
		dot.ZIndex = 5
		dot.Parent = qb
		ticketDot = dot
	end

	qb.MouseEnter:Connect(function()
		qb.BackgroundTransparency = 0.34
		qb.TextColor3 = COL_TEXT
		st.Color = COL_AMBER
		st.Transparency = 0.35
	end)
	qb.MouseLeave:Connect(function()
		qb.BackgroundTransparency = 0.62
		qb.TextColor3 = COL_MUTED
		st.Color = COL_BORDER
		st.Transparency = 0.82
	end)
	qb.MouseButton1Click:Connect(function()
		openOverlayTab(qt.Tab)
	end)
end

-- BOTTOM-LEFT SUBTLE KEYBIND HINTS (Exact Image 1 bottom-left style!)
local hudHints = Instance.new("Frame")
hudHints.Name = "GameplayKeyHints"
hudHints.Size = UDim2.fromOffset(380, 22)
hudHints.AnchorPoint = Vector2.new(0, 1)
hudHints.Position = UDim2.new(0, 22, 1, -20)
hudHints.BackgroundTransparency = 1
hudHints.ZIndex = 3
hudHints.Parent = hudLayer

do
	local x = 0
	x = addKeyHint(hudHints, x, "LCTRL", "Cursor")
	x = addKeyHint(hudHints, x, "J", "Dispatch")
	addKeyHint(hudHints, x, "M", "Menu")
end

-- DRIVING TELEMETRY BAR (Sharp smoked glass above Roblox hotbar)
local driveBar = Instance.new("Frame")
driveBar.Name = "DrivingHUD"
driveBar.Size = UDim2.fromOffset(396, 42)
driveBar.AnchorPoint = Vector2.new(0.5, 1)
driveBar.Position = UDim2.new(0.5, 0, 1, -94)
driveBar.BackgroundColor3 = COL_SMOKE
driveBar.BackgroundTransparency = 0.44
driveBar.BorderSizePixel = 0
driveBar.Visible = false
driveBar.ZIndex = 4
driveBar.Parent = hudLayer
addHairline(driveBar, COL_BORDER, 0.70, 1)

local driveAccent = Instance.new("Frame")
driveAccent.Size = UDim2.new(0, 3, 1, 0)
driveAccent.BackgroundColor3 = COL_AMBER
driveAccent.BorderSizePixel = 0
driveAccent.ZIndex = 5
driveAccent.Parent = driveBar

local speedLbl = makeLabel(driveBar, UDim2.fromOffset(112, 42), UDim2.fromOffset(16, 0), "0 MPH", 18, COL_TEXT, FONT_HDR, Enum.TextXAlignment.Left)
speedLbl.ZIndex = 5
makeLabel(driveBar, UDim2.fromOffset(124, 42), UDim2.fromOffset(132, 0), "WASD // DRIVE", 11, COL_MUTED, FONT_HDR, Enum.TextXAlignment.Center).ZIndex = 5
local exitVanBtn = makeTacticalBtn(driveBar, UDim2.fromOffset(122, 28), UDim2.fromOffset(264, 7), "EXIT [F]", "DANGER", function()
	Net.getEvent("RequestAction"):FireServer("EXIT_VAN")
end)
exitVanBtn.Modal = false
exitVanBtn.ZIndex = 5

-- MINIMAL SHARP NOTIFICATION TOAST
local toastFrame = Instance.new("Frame")
toastFrame.Name = "NotificationToast"
toastFrame.Size = UDim2.fromOffset(480, 34)
toastFrame.AnchorPoint = Vector2.new(0.5, 1)
toastFrame.Position = UDim2.new(0.5, 0, 1, -94)
toastFrame.BackgroundColor3 = COL_SMOKE
toastFrame.BackgroundTransparency = 0.28
toastFrame.BorderSizePixel = 0
toastFrame.Visible = false
toastFrame.ZIndex = 24
toastFrame.Parent = gui
addHairline(toastFrame, COL_BORDER, 0.72, 1)

local toastBar = Instance.new("Frame")
toastBar.Size = UDim2.new(0, 3, 1, 0)
toastBar.BackgroundColor3 = COL_AMBER
toastBar.BorderSizePixel = 0
toastBar.ZIndex = 25
toastBar.Parent = toastFrame

local toastLbl = makeLabel(toastFrame, UDim2.new(1, -24, 1, 0), UDim2.fromOffset(14, 0), "", 13, COL_TEXT, FONT_BODY, Enum.TextXAlignment.Left)
toastLbl.TextTruncate = Enum.TextTruncate.AtEnd
toastLbl.ZIndex = 25

local toastToken = 0
local function showToast(kind: string, text: string)
	toastToken += 1
	local myToken = toastToken
	toastLbl.Text = text
	if kind == "success" then
		toastBar.BackgroundColor3 = COL_OK
		toastLbl.TextColor3 = Color3.fromRGB(220, 250, 232)
	elseif kind == "warn" then
		toastBar.BackgroundColor3 = COL_AMBER
		toastLbl.TextColor3 = Color3.fromRGB(255, 236, 198)
	else
		toastBar.BackgroundColor3 = COL_BORDER
		toastLbl.TextColor3 = COL_TEXT
	end
	toastFrame.Position = if DialogueController.isActive()
		then UDim2.new(0.5, 0, 0, 102)
		elseif currentSeat then UDim2.new(0.5, 0, 1, -148)
		else UDim2.new(0.5, 0, 1, -94)
	toastFrame.Visible = true
	task.delay(3.8, function()
		if toastToken == myToken then
			toastFrame.Visible = false
		end
	end)
end

-- ===== FULL-SCREEN TACTICAL OPERATIONS OVERLAY (Image 1 Style!) =====
local overlayRoot = Instance.new("Frame")
overlayRoot.Name = "TacticalOperationsOverlay"
overlayRoot.Size = UDim2.fromScale(1, 1)
overlayRoot.BackgroundColor3 = COL_SMOKE
overlayRoot.BackgroundTransparency = 0.42
overlayRoot.BorderSizePixel = 0
overlayRoot.Visible = false
overlayRoot.ZIndex = 12
overlayRoot.Parent = gui

-- Subtle warm-left / cool-right atmospheric tint gradient (matches Image 1!)
local overlayGrad = Instance.new("UIGradient")
overlayGrad.Rotation = 15
overlayGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(48, 38, 22)),
	ColorSequenceKeypoint.new(0.45, Color3.fromRGB(16, 20, 26)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(18, 32, 46)),
})
overlayGrad.Parent = overlayRoot

-- Subtle left & right curved-feel telemetry edge tick marks (Signature Image 1 detail!)
for i = 0, 13 do
	local yScale = 0.08 + i * 0.064
	local curveShift = math.floor(math.abs(i - 6.5) * 1.4)
	local tickL = Instance.new("Frame")
	tickL.Size = UDim2.fromOffset(14, 1)
	tickL.Position = UDim2.new(0, 14 + curveShift, yScale, 0)
	tickL.BackgroundColor3 = COL_BORDER
	tickL.BackgroundTransparency = 0.76
	tickL.BorderSizePixel = 0
	tickL.ZIndex = 13
	tickL.Parent = overlayRoot

	local tickR = Instance.new("Frame")
	tickR.Size = UDim2.fromOffset(14, 1)
	tickR.AnchorPoint = Vector2.new(1, 0)
	tickR.Position = UDim2.new(1, -(14 + curveShift), yScale, 0)
	tickR.BackgroundColor3 = COL_BORDER
	tickR.BackgroundTransparency = 0.76
	tickR.BorderSizePixel = 0
	tickR.ZIndex = 13
	tickR.Parent = overlayRoot
end

-- Top-left Overlay Telemetry (Exact Image 1 top-left status block!)
local ovTopStats = Instance.new("Frame")
ovTopStats.Size = UDim2.fromOffset(420, 44)
ovTopStats.Position = UDim2.new(0.07, 0, 0.055, 0)
ovTopStats.BackgroundTransparency = 1
ovTopStats.ZIndex = 14
ovTopStats.Parent = overlayRoot

local ovCashLbl = makeLabel(ovTopStats, UDim2.fromOffset(120, 22), UDim2.fromOffset(26, 0), "$300", 16, COL_TEXT, FONT_HDR, Enum.TextXAlignment.Left)
ovCashLbl.ZIndex = 15
makeLabel(ovTopStats, UDim2.fromOffset(22, 36), UDim2.fromOffset(0, 2), "$", 18, COL_AMBER, FONT_HDR, Enum.TextXAlignment.Center).ZIndex = 15
makeLabel(ovTopStats, UDim2.fromOffset(120, 14), UDim2.fromOffset(26, 21), "BYTELINK FUNDS", 10, COL_MUTED, FONT_HDR, Enum.TextXAlignment.Left).ZIndex = 15

local ovRepLbl = makeLabel(ovTopStats, UDim2.fromOffset(130, 22), UDim2.fromOffset(180, 0), "0 REP • 0 JOBS", 16, COL_TEXT, FONT_HDR, Enum.TextXAlignment.Left)
ovRepLbl.ZIndex = 15
makeLabel(ovTopStats, UDim2.fromOffset(22, 36), UDim2.fromOffset(152, 2), "★", 18, COL_AMBER, FONT_HDR, Enum.TextXAlignment.Center).ZIndex = 15
makeLabel(ovTopStats, UDim2.fromOffset(150, 14), UDim2.fromOffset(180, 21), "SAN ISIDRO BRANCH", 10, COL_MUTED, FONT_HDR, Enum.TextXAlignment.Left).ZIndex = 15

-- Left Vertical Navigation Rail (Exact Image 1 left column with amber active bar!)
local navRail = Instance.new("Frame")
navRail.Name = "LeftNavRail"
navRail.Size = UDim2.fromOffset(216, 360)
navRail.AnchorPoint = Vector2.new(0, 0.5)
navRail.Position = UDim2.new(0.07, 0, 0.53, 0)
navRail.BackgroundTransparency = 1
navRail.ZIndex = 14
navRail.Parent = overlayRoot

local navDefs = {
	{ Id = "Resume", Label = "RESUME" },
	{ Id = "Dispatch", Label = "DISPATCH" },
	{ Id = "Shop", Label = "SUPPLY SHOP" },
	{ Id = "Van", Label = "SERVICE VAN" },
	{ Id = "Stats", Label = "COMPANY STATS" },
	{ Id = "Settings", Label = "SETTINGS" },
	{ Id = "Help", Label = "FIELD GUIDE" },
}

local navRowState: { [string]: { Btn: TextButton, Bar: Frame, Label: TextLabel } } = {}
local contentPages: { [string]: Frame } = {}

-- Right Main Content Container (Image 1 right workspace)
local contentHost = Instance.new("Frame")
contentHost.Name = "RightContentHost"
contentHost.Size = UDim2.new(0.56, 0, 0.72, 0)
contentHost.AnchorPoint = Vector2.new(0, 0.5)
contentHost.Position = UDim2.new(0.35, 0, 0.52, 0)
contentHost.BackgroundTransparency = 1
contentHost.ZIndex = 14
contentHost.Parent = overlayRoot

-- Bottom-left Overlay Keybind Legend (`(ESC) Back   (J) Dispatch`)
local ovHints = Instance.new("Frame")
ovHints.Size = UDim2.fromOffset(420, 22)
ovHints.Position = UDim2.new(0.07, 0, 0.91, 0)
ovHints.BackgroundTransparency = 1
ovHints.ZIndex = 15
ovHints.Parent = overlayRoot
do
	local x = 0
	x = addKeyHint(ovHints, x, "ESC", "Back / Resume")
	addKeyHint(ovHints, x, "J", "Dispatch")
end

local function makeContentPage(id: string): Frame
	local f = Instance.new("Frame")
	f.Name = "Page_" .. id
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundTransparency = 1
	f.Visible = false
	f.ZIndex = 14
	f.Parent = contentHost
	contentPages[id] = f
	return f
end

-- Build Left Nav Items
for idx, def in ipairs(navDefs) do
	local y = (idx - 1) * 48
	local btn = Instance.new("TextButton")
	btn.Name = "Nav_" .. def.Id
	btn.Size = UDim2.new(1, 0, 0, 40)
	btn.Position = UDim2.fromOffset(0, y)
	btn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	btn.BackgroundTransparency = 1
	btn.BorderSizePixel = 0
	btn.Text = ""
	btn.Modal = true
	btn.AutoButtonColor = false
	btn.ZIndex = 15
	btn.Parent = navRail

	local rowGrad = Instance.new("UIGradient")
	rowGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.0),
		NumberSequenceKeypoint.new(1, 0.95),
	})
	rowGrad.Parent = btn

	local bar = Instance.new("Frame")
	bar.Size = UDim2.new(0, 3, 1, 0)
	bar.BackgroundColor3 = COL_AMBER
	bar.BorderSizePixel = 0
	bar.Visible = false
	bar.ZIndex = 16
	bar.Parent = btn

	local lbl = makeLabel(btn, UDim2.new(1, -20, 1, 0), UDim2.fromOffset(18, 0), def.Label, 14, COL_MUTED, FONT_HDR, Enum.TextXAlignment.Left)
	lbl.ZIndex = 16

	makeDivider(navRail, UDim2.fromOffset(0, y + 43), UDim2.new(1, 0, 0, 1), 0.86)

	btn.MouseEnter:Connect(function()
		if activeTabId ~= def.Id then
			btn.BackgroundTransparency = 0.92
			lbl.TextColor3 = COL_TEXT
		end
	end)
	btn.MouseLeave:Connect(function()
		if activeTabId ~= def.Id then
			btn.BackgroundTransparency = 1
			lbl.TextColor3 = COL_MUTED
		end
	end)
	btn.MouseButton1Click:Connect(function()
		if def.Id == "Resume" then
			closeOverlay()
		else
			openOverlayTab(def.Id)
		end
	end)

	navRowState[def.Id] = { Btn = btn, Bar = bar, Label = lbl }
end

-- ===== PAGE 1: DISPATCH =====
local dispatchPage = makeContentPage("Dispatch")
makeSectionHeader(dispatchPage, "BYTELINK // OPERATIONS // ", "DISPATCH", "DISPATCH TICKET", function()
	closeOverlay()
end)

local tmBadge = makeLabel(dispatchPage, UDim2.new(1, 0, 0, 18), UDim2.fromOffset(0, 74), "STANDBY", 12, COL_AMBER, FONT_HDR, Enum.TextXAlignment.Left)
tmBadge.ZIndex = 15
local tmTitle = makeLabel(dispatchPage, UDim2.new(1, 0, 0, 28), UDim2.fromOffset(0, 94), "NO TICKETS WAITING", 22, COL_TEXT, FONT_HDR, Enum.TextXAlignment.Left)
tmTitle.ZIndex = 15
local tmMeta = makeLabel(dispatchPage, UDim2.new(1, 0, 0, 18), UDim2.fromOffset(0, 126), "BYTELINK FIBER • BRGY. SAN ISIDRO", 12, COL_MUTED, FONT_HDR, Enum.TextXAlignment.Left)
tmMeta.ZIndex = 15

local tmBox = Instance.new("Frame")
tmBox.Size = UDim2.new(1, 0, 0, 142)
tmBox.Position = UDim2.fromOffset(0, 156)
tmBox.BackgroundColor3 = COL_SMOKE
tmBox.BackgroundTransparency = 0.56
tmBox.BorderSizePixel = 0
tmBox.ZIndex = 15
tmBox.Parent = dispatchPage
addHairline(tmBox, COL_BORDER, 0.76, 1)

local tmSummary = makeLabel(tmBox, UDim2.new(1, -28, 0, 58), UDim2.fromOffset(14, 12), "", 14, COL_TEXT, FONT_BODY, Enum.TextXAlignment.Left)
tmSummary.TextWrapped = true
tmSummary.TextYAlignment = Enum.TextYAlignment.Top
tmSummary.ZIndex = 16
makeDivider(tmBox, UDim2.fromOffset(14, 76), UDim2.new(1, -28, 0, 1), 0.84)
local tmReq = makeLabel(tmBox, UDim2.new(1, -28, 0, 52), UDim2.fromOffset(14, 84), "", 12, Color3.fromRGB(246, 212, 134), FONT_BODY, Enum.TextXAlignment.Left)
tmReq.TextWrapped = true
tmReq.TextYAlignment = Enum.TextYAlignment.Top
tmReq.ZIndex = 16

local tmPay = makeLabel(dispatchPage, UDim2.new(1, 0, 0, 22), UDim2.fromOffset(0, 314), "", 14, COL_OK, FONT_HDR, Enum.TextXAlignment.Left)
tmPay.ZIndex = 15

local tmPrimaryBtn = makeTacticalBtn(dispatchPage, UDim2.fromOffset(210, 40), UDim2.fromOffset(0, 352), "ACCEPT TICKET", "AMBER")
local tmSecondaryBtn = makeTacticalBtn(dispatchPage, UDim2.fromOffset(180, 40), UDim2.fromOffset(224, 352), "ABANDON (-8)", "DANGER")
local tmCloseBtn = makeTacticalBtn(dispatchPage, UDim2.fromOffset(140, 40), UDim2.fromOffset(418, 352), "CLOSE", "OUTLINE", function()
	closeOverlay()
end)

-- ===== PAGE 2: SUPPLY SHOP =====
local shopPage = makeContentPage("Shop")
makeSectionHeader(shopPage, "BYTELINK // LOGISTICS // ", "SUPPLY", "SUPPLY SHOP", function()
	closeOverlay()
end)

local shopStockLabels: { [string]: TextLabel } = {}
for idx, itemId in ipairs(Items.Order) do
	local def = Items.Defs[itemId]
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 54)
	row.Position = UDim2.fromOffset(0, 74 + (idx - 1) * 62)
	row.BackgroundColor3 = COL_SMOKE
	row.BackgroundTransparency = 0.56
	row.BorderSizePixel = 0
	row.ZIndex = 15
	row.Parent = shopPage
	addHairline(row, COL_BORDER, 0.78, 1)

	local bar = Instance.new("Frame")
	bar.Size = UDim2.new(0, 3, 1, 0)
	bar.BackgroundColor3 = def.Color
	bar.BorderSizePixel = 0
	bar.ZIndex = 16
	bar.Parent = row

	makeLabel(row, UDim2.fromOffset(240, 22), UDim2.fromOffset(16, 6), def.ShortName:upper(), 15, COL_TEXT, FONT_HDR, Enum.TextXAlignment.Left).ZIndex = 16
	local stkLbl = makeLabel(row, UDim2.fromOffset(240, 16), UDim2.fromOffset(16, 30), "BRANCH STOCK: 0", 11, COL_MUTED, FONT_HDR, Enum.TextXAlignment.Left)
	stkLbl.ZIndex = 16
	shopStockLabels[itemId] = stkLbl

	local buyBtn = makeTacticalBtn(row, UDim2.fromOffset(124, 34), UDim2.new(1, -134, 0.5, -17), "BUY $" .. def.Cost, "AMBER", function()
		Net.getEvent("RequestAction"):FireServer("BUY_ITEM", itemId)
	end)
	buyBtn.ZIndex = 16
end

-- ===== PAGE 3: SETTINGS (Exact Image 1 Settings Layout!) =====
local settingsPage = makeContentPage("Settings")
makeSectionHeader(settingsPage, "BYTELINK // SYSTEM // ", "SETTINGS", "INTERFACE & AUDIO", function()
	closeOverlay()
end)

makeLabel(settingsPage, UDim2.fromOffset(260, 18), UDim2.fromOffset(0, 78), "AUDIO CHANNELS", 13, COL_TEXT, FONT_HDR, Enum.TextXAlignment.Left).ZIndex = 15
makeDivider(settingsPage, UDim2.fromOffset(0, 100), UDim2.fromOffset(1, 64), 0.78)
addTacticalCheckbox(settingsPage, UDim2.fromOffset(10, 102), "Enable Music", settings.Music, function(v)
	settings.Music = v
	showToast("info", "Music " .. (if v then "Enabled" else "Muted"))
end)
addTacticalCheckbox(settingsPage, UDim2.fromOffset(10, 134), "Enable Sound Effects", settings.SFX, function(v)
	settings.SFX = v
	showToast("info", "Sound Effects " .. (if v then "Enabled" else "Muted"))
end)

makeLabel(settingsPage, UDim2.fromOffset(260, 18), UDim2.fromOffset(290, 78), "CAMERA & HUD", 13, COL_TEXT, FONT_HDR, Enum.TextXAlignment.Left).ZIndex = 15
makeDivider(settingsPage, UDim2.fromOffset(290, 100), UDim2.fromOffset(1, 64), 0.78)
addTacticalCheckbox(settingsPage, UDim2.fromOffset(300, 102), "First-Person Lock", settings.FirstPerson, function(v)
	settings.FirstPerson = v
	player.CameraMode = if v then Enum.CameraMode.LockFirstPerson else Enum.CameraMode.Classic
	showToast("info", if v then "Camera: First-Person Lock" else "Camera: Free / 3rd Person")
end)
addTacticalCheckbox(settingsPage, UDim2.fromOffset(300, 134), "Center Crosshair", settings.Crosshair, function(v)
	settings.Crosshair = v
end)

-- Lower secondary subsection just like Image 1's "EFFECTS" section
makeLabel(settingsPage, UDim2.fromOffset(320, 14), UDim2.fromOffset(0, 212), "BYTELINK // CONTROLS // ", 11, COL_MUTED, FONT_HDR, Enum.TextXAlignment.Left).ZIndex = 15
makeLabel(settingsPage, UDim2.fromOffset(160, 14), UDim2.fromOffset(166, 212), "KEYBINDS", 11, COL_AMBER, FONT_HDR, Enum.TextXAlignment.Left).ZIndex = 15
makeLabel(settingsPage, UDim2.new(1, 0, 0, 30), UDim2.fromOffset(0, 228), "FIELD CONTROLS", 24, COL_TEXT, FONT_HDR, Enum.TextXAlignment.Left).ZIndex = 15
makeDivider(settingsPage, UDim2.fromOffset(0, 264), UDim2.new(1, 0, 0, 1), 0.74)

local ctrlBox = Instance.new("Frame")
ctrlBox.Size = UDim2.new(1, 0, 0, 62)
ctrlBox.Position = UDim2.fromOffset(0, 278)
ctrlBox.BackgroundColor3 = COL_SMOKE
ctrlBox.BackgroundTransparency = 0.56
ctrlBox.BorderSizePixel = 0
ctrlBox.ZIndex = 15
ctrlBox.Parent = settingsPage
addHairline(ctrlBox, COL_BORDER, 0.78, 1)
local ctrlLbl = makeLabel(
	ctrlBox,
	UDim2.new(1, -24, 1, -12),
	UDim2.fromOffset(12, 6),
	"[LCTRL / TAB] Free or Lock Cursor    •    [J] Dispatch    •    [M] Operations Menu\n[E] Interact / Talk / Shout Ayo!    •    [G] Van Ladder    •    [F] Exit Van / Submit Job",
	12,
	COL_MUTED,
	FONT_BODY,
	Enum.TextXAlignment.Left
)
ctrlLbl.TextWrapped = true
ctrlLbl.ZIndex = 16

makeTacticalBtn(settingsPage, UDim2.fromOffset(210, 40), UDim2.fromOffset(0, 360), "SAVE & CLOSE", "AMBER", function()
	closeOverlay()
end)
makeTacticalBtn(settingsPage, UDim2.fromOffset(180, 40), UDim2.fromOffset(224, 360), "CLOSE", "OUTLINE", function()
	closeOverlay()
end)

-- ===== PAGE 4: SERVICE VAN / STATS / FIELD GUIDE (Clean architectural info panels) =====
local function makeInfoPage(id: string, breadLeaf: string, headerTitle: string): TextLabel
	local pg = makeContentPage(id)
	makeSectionHeader(pg, "BYTELINK // OPERATIONS // ", breadLeaf, headerTitle, function()
		closeOverlay()
	end)
	local box = Instance.new("Frame")
	box.Size = UDim2.new(1, 0, 0, 270)
	box.Position = UDim2.fromOffset(0, 76)
	box.BackgroundColor3 = COL_SMOKE
	box.BackgroundTransparency = 0.54
	box.BorderSizePixel = 0
	box.ZIndex = 15
	box.Parent = pg
	addHairline(box, COL_BORDER, 0.76, 1)

	local lbl = makeLabel(box, UDim2.new(1, -32, 1, -28), UDim2.fromOffset(16, 14), "", 14, COL_TEXT, FONT_BODY, Enum.TextXAlignment.Left)
	lbl.TextWrapped = true
	lbl.TextYAlignment = Enum.TextYAlignment.Top
	lbl.ZIndex = 16

	makeTacticalBtn(pg, UDim2.fromOffset(180, 40), UDim2.fromOffset(0, 362), "CLOSE", "OUTLINE", function()
		closeOverlay()
	end)
	return lbl
end

local vanContentLbl = makeInfoPage("Van", "FLEET", "SERVICE VAN")
local statsContentLbl = makeInfoPage("Stats", "TELEMETRY", "COMPANY STATS")
local helpContentLbl = makeInfoPage("Help", "SOP", "FIELD GUIDE")

-- ===== CENTERED FROSTED-GLASS DIAGNOSTICS CARD (Image 2 Style!) =====
local reportBackdrop = Instance.new("Frame")
reportBackdrop.Name = "DiagnosticsGlassOverlay"
reportBackdrop.Size = UDim2.fromScale(1, 1)
reportBackdrop.BackgroundColor3 = Color3.fromRGB(10, 16, 20)
reportBackdrop.BackgroundTransparency = 0.62
reportBackdrop.BorderSizePixel = 0
reportBackdrop.Visible = false
reportBackdrop.ZIndex = 20
reportBackdrop.Parent = gui

local reportCard = Instance.new("Frame")
reportCard.Name = "FrostedDiagnosticsCard"
reportCard.Size = UDim2.fromOffset(510, 478)
reportCard.AnchorPoint = Vector2.new(0.5, 0.5)
reportCard.Position = UDim2.fromScale(0.5, 0.5)
reportCard.BackgroundColor3 = COL_GLASS
reportCard.BackgroundTransparency = 0.36
reportCard.BorderSizePixel = 0
reportCard.ZIndex = 21
reportCard.Parent = reportBackdrop
addHairline(reportCard, COL_BORDER, 0.50, 1)
addGlassGradient(reportCard)

local reportTitleLbl = makeLabel(reportCard, UDim2.new(1, -60, 0, 34), UDim2.fromOffset(30, 14), "DIAGNOSTICS", 18, COL_TEXT, FONT_HDR, Enum.TextXAlignment.Center)
reportTitleLbl.ZIndex = 22

local repCloseBtn = Instance.new("TextButton")
repCloseBtn.Size = UDim2.fromOffset(30, 30)
repCloseBtn.AnchorPoint = Vector2.new(1, 0)
repCloseBtn.Position = UDim2.new(1, -12, 0, 12)
repCloseBtn.BackgroundTransparency = 1
repCloseBtn.Text = "×"
repCloseBtn.TextSize = 24
repCloseBtn.Font = FONT_BODY
repCloseBtn.TextColor3 = COL_MUTED
repCloseBtn.Modal = true
repCloseBtn.AutoButtonColor = false
repCloseBtn.ZIndex = 23
repCloseBtn.Parent = reportCard
repCloseBtn.MouseEnter:Connect(function()
	repCloseBtn.TextColor3 = COL_TEXT
end)
repCloseBtn.MouseLeave:Connect(function()
	repCloseBtn.TextColor3 = COL_MUTED
end)
repCloseBtn.MouseButton1Click:Connect(function()
	closeReportCard()
end)

makeDivider(reportCard, UDim2.fromOffset(24, 54), UDim2.new(1, -48, 0, 1), 0.78)
local rmScore = makeLabel(reportCard, UDim2.new(1, -48, 0, 28), UDim2.fromOffset(24, 66), "100% — GOOD SERVICE", 20, COL_OK, FONT_HDR, Enum.TextXAlignment.Center)
rmScore.ZIndex = 22

local rmList = makeLabel(reportCard, UDim2.new(1, -56, 0, 256), UDim2.fromOffset(28, 102), "", 12, COL_TEXT, FONT_MONO, Enum.TextXAlignment.Left)
rmList.TextWrapped = true
rmList.TextYAlignment = Enum.TextYAlignment.Top
rmList.ZIndex = 22

makeDivider(reportCard, UDim2.fromOffset(24, 368), UDim2.new(1, -48, 0, 1), 0.76)

-- Image 2 style horizontal stat strip (`BASE $140   TIP +$35   REP +10`)
local rmSummary = makeLabel(reportCard, UDim2.new(1, -48, 0, 26), UDim2.fromOffset(24, 378), "", 13, Color3.fromRGB(246, 224, 152), FONT_HDR, Enum.TextXAlignment.Center)
rmSummary.ZIndex = 22

local rmActionBtn = makeTacticalBtn(reportCard, UDim2.fromOffset(170, 36), UDim2.new(1, -194, 1, -52), "SUBMIT JOB", "AMBER", function()
	Net.getEvent("RequestAction"):FireServer("SUBMIT_JOB")
end)
rmActionBtn.ZIndex = 23

local rmDismissBtn = makeTacticalBtn(reportCard, UDim2.fromOffset(130, 36), UDim2.new(0, 24, 1, -52), "CLOSE", "OUTLINE", function()
	closeReportCard()
end)
rmDismissBtn.ZIndex = 23

-- ===== CURSOR & BLUR SYNCHRONIZATION =====
local function isCursorFree(): boolean
	return cursorUnlocked
		or overlayRoot.Visible
		or reportBackdrop.Visible
		or WorkZoomController.isActive()
		or DialogueController.isActive()
end

local function applyCursorHardwareState()
	local free = isCursorFree()
	cursorUnlockBtn.Visible = free
	if free then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	elseif settings.FirstPerson then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = false
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
end

local function syncCursorState()
	local zoomActive = WorkZoomController.isActive()
	local anyOverlay = overlayRoot.Visible or reportBackdrop.Visible
	local free = isCursorFree()
	applyCursorHardwareState()
	crosshair.Visible = settings.Crosshair and not free
	hudLayer.Visible = not anyOverlay and not zoomActive
	setBlurEnabled(anyOverlay, if overlayRoot.Visible then 18 else 14)
end

-- Run right after Roblox's built-in CameraModule every frame so lock/free + cursor hide NEVER gets overwritten!
RunService:BindToRenderStep("WifiSimCursorControl", Enum.RenderPriority.Camera.Value + 5, function()
	applyCursorHardwareState()
end)

closeReportCard = function()
	reportBackdrop.Visible = false
	cursorUnlocked = false
	syncCursorState()
end

closeOverlay = function()
	overlayRoot.Visible = false
	cursorUnlocked = false
	syncCursorState()
end

-- ===== DATA POPULATORS =====
local function refreshShopStock()
	if not snapshot then
		return
	end
	for _, id in ipairs(Items.Order) do
		local lbl = shopStockLabels[id]
		if lbl then
			lbl.Text = "BRANCH STOCK: " .. tostring(snapshot.BranchStock[id] or 0)
		end
	end
end

local function populateDispatchPage()
	if not snapshot then
		return
	end
	local pending = snapshot.PendingTicket
	local active = snapshot.ActiveTicket
	local ticket = active or pending
	if not ticket then
		tmBadge.Text = "DISPATCH // STANDBY"
		tmTitle.Text = "NO TICKETS WAITING"
		tmMeta.Text = "BYTELINK FIBER • BRGY. SAN ISIDRO"
		tmSummary.Text = "New phone calls and walk-in clients will arrive automatically in a few seconds."
		tmReq.Text = ""
		tmPay.Text = ""
		tmPrimaryBtn.Visible = false
		tmSecondaryBtn.Visible = false
		return
	end
	local sourceTag = if ticket.Source == "PHONE" then "PHONE CALL" else "WALK-IN CLIENT"
	tmBadge.Text = if active then ("ACTIVE JOB  //  " .. sourceTag) else ("INCOMING TICKET  //  " .. sourceTag)
	tmTitle.Text = ticket.Title:upper()
	tmMeta.Text = string.format("%s  •  %s  •  SLA: %ds", ticket.ClientName:upper(), ticket.Address:upper(), ticket.SLASeconds)
	tmSummary.Text = ticket.Summary

	local reqLines: { string } = {}
	local totalReq = 0
	for _, id in ipairs(Items.Order) do
		local qty = ticket.RequiredItems[id]
		if qty and qty > 0 then
			totalReq += qty
			table.insert(reqLines, "• " .. qty .. "x " .. Items.Defs[id].ShortName)
		end
	end
	local reqText = "REQUIRED GEAR: " .. (if #reqLines > 0 then table.concat(reqLines, "   ") else "None (reseat loose cables)")
	if totalReq > snapshot.CarryLimit then
		reqText ..= "\nTIP: Open rear van doors [E] & load extra gear into the Service Van."
	end
	tmReq.Text = reqText
	tmPay.Text = string.format("BASE PAYOUT: $%s    |    GOOD SERVICE TIP: +$%s", formatNumber(ticket.BasePayout), formatNumber(ticket.MaxTip))

	if active then
		tmPrimaryBtn.Visible = true
		tmPrimaryBtn.Text = "RUN DIAGNOSTIC TEST"
		tmSecondaryBtn.Visible = true
		tmSecondaryBtn.Text = "ABANDON (-8 REP)"
	else
		tmPrimaryBtn.Visible = true
		tmPrimaryBtn.Text = "ACCEPT TICKET"
		tmSecondaryBtn.Visible = false
	end
end

local function populateInfoPages()
	local cargo = if snapshot then snapshot.VanCargoCount else 0
	local limit = if snapshot then snapshot.VanCargoLimit else 10
	local lad = if snapshot and snapshot.HasLadder
		then "Carried in Hotbar"
		elseif snapshot and snapshot.LadderPlaced then "Placed at Utility Pole"
		else "Stowed on Van Roof [G]"
	vanContentLbl.Text = string.format(
		"BASIC SERVICE VAN (LV.%d)\n\nCargo Rack Capacity:  %d / %d items\nExtension Ladder:  %s\n\nVEHICLE CONTROLS:\n• [E] Front Door — Enter & Drive Service Van (Yield to Jeepneys & Tricycles!)\n• [F] or [Space] — Exit Driver Seat\n• [E] Rear Cargo Doors — Open / Close Cargo Bay\n• [G] Roof Rack — Take / Stow Yellow Extension Ladder",
		if snapshot then snapshot.VanLevel else 1,
		cargo,
		limit,
		lad
	)

	local cash = if snapshot then snapshot.Cash else 0
	local rep = if snapshot then snapshot.Reputation else 0
	local jobs = if snapshot then snapshot.JobsCompleted else 0
	statsContentLbl.Text = string.format(
		"BYTELINK FIBER • BRGY. SAN ISIDRO BRANCH\n\nCompany Cash:  $%s\nBarangay Reputation:  %s ★\nCompleted Jobs:  %d\nSoftware Build:  v%s\n\nSERVICE RATING GUIDE:\nAchieve 80%%+ quality (ONT, Fiber Drop, Power, WAN, Office PC LAN1, Smart TV LAN2, and on-time SLA) to earn generous homeowner tips and raise Barangay Reputation!",
		formatNumber(cash),
		formatNumber(rep),
		jobs,
		Constants.VERSION
	)

	helpContentLbl.Text =
		'FIELD TECHNICIAN SOP (BRGY. SAN ISIDRO):\n\n1. Answer Reception Phone [E] or Talk [E] to Walk-In Client entering the Branch.\n2. Pick up ONT, Router & Cables from Shelves [E] and grab Extension Ladder [G].\n3. Drive down Maple St to Lot 2 (West), Lot 4 (Center), or Lot 8 (East).\n4. Press [E] to Shout "Ayo! Tao po!" at the client gate so they welcome you in.\n5. Place Ladder under Poste NAP-01 / 02 / 03 [E], climb up & patch Fiber [R].\n6. Wire ONT, Power, WAN, PC LAN1 & Smart TV LAN2 up close, then Submit [F].\n\nBonus: Talk [E] to neighbors or buy Merienda at Sari-Sari / Panaderia for a speed boost!'
end

openOverlayTab = function(tabId: string)
	if DialogueController.isActive() then
		DialogueController.close(true)
	end
	reportBackdrop.Visible = false
	activeTabId = tabId

	for id, row in pairs(navRowState) do
		local isSelected = (id == tabId)
		row.Bar.Visible = isSelected
		row.Btn.BackgroundTransparency = if isSelected then 0.84 else 1
		row.Label.TextColor3 = if isSelected then COL_TEXT else COL_MUTED
	end
	for id, page in pairs(contentPages) do
		page.Visible = (id == tabId)
	end

	refreshShopStock()
	populateDispatchPage()
	populateInfoPages()

	overlayRoot.Visible = true
	syncCursorState()
end

local function openReportModal(report: Types.JobReport)
	if DialogueController.isActive() then
		DialogueController.close(true)
	end
	overlayRoot.Visible = false
	reportTitleLbl.Text = if report.IsPreview then "CONNECTION DIAGNOSTICS" else "JOB COMPLETE"

	local col = COL_OK
	if report.Rating == "PASS" then
		col = COL_AMBER
	elseif report.Rating == "BAD" or report.Rating == "ABANDONED" then
		col = COL_ERR
	end
	rmScore.TextColor3 = col
	rmScore.Text = string.format("%d%%  —  %s SERVICE (%s)", report.Quality, report.Rating, report.ClientName:upper())

	local lines: { string } = {}
	for _, d in ipairs(report.Diagnostics) do
		local mark = if d.Ok then "[OK]  " else "[FIX] "
		table.insert(lines, mark .. d.Label .. "\n      " .. d.Detail)
	end
	rmList.Text = table.concat(lines, "\n")

	if report.IsPreview then
		rmSummary.Text = string.format(
			"PROJECTED $%s    •    TIP +$%s    •    REP %+d",
			formatNumber(report.TotalCashDelta),
			formatNumber(report.TipBonus),
			report.RepDelta
		)
		rmActionBtn.Visible = true
	else
		rmSummary.Text = string.format(
			"BASE $%s    •    TIP +$%s    •    REP %+d",
			formatNumber(report.BasePayout),
			formatNumber(report.TipBonus),
			report.RepDelta
		)
		rmActionBtn.Visible = false
	end

	reportBackdrop.Visible = true
	syncCursorState()
end

-- Button Actions
tmPrimaryBtn.MouseButton1Click:Connect(function()
	if not snapshot then
		return
	end
	if snapshot.ActiveTicket then
		Net.getEvent("RequestAction"):FireServer("TEST_JOB")
	elseif snapshot.PendingTicket then
		Net.getEvent("RequestAction"):FireServer("ACCEPT_TICKET")
		closeOverlay()
	end
end)

tmSecondaryBtn.MouseButton1Click:Connect(function()
	if snapshot and snapshot.ActiveTicket then
		Net.getEvent("RequestAction"):FireServer("ABANDON_TICKET")
		closeOverlay()
	end
end)

-- ===== HUD REFRESH =====
local function refreshHUD()
	if not snapshot then
		return
	end
	local cashTxt = formatNumber(snapshot.Cash)
	local repTxt = formatNumber(snapshot.Reputation)
	cashValLbl.Text = cashTxt
	repValLbl.Text = repTxt
	jobsValLbl.Text = tostring(snapshot.JobsCompleted)
	ovCashLbl.Text = "$" .. cashTxt
	ovRepLbl.Text = string.format("%s REP • %d JOBS", repTxt, snapshot.JobsCompleted)
	ticketDot.Visible = (snapshot.PendingTicket ~= nil) or (snapshot.ActiveTicket ~= nil)
	refreshShopStock()
	if overlayRoot.Visible then
		populateDispatchPage()
		populateInfoPages()
	end

	if snapshot.ActiveTicket then
		objBreadcrumbLbl.Text = if snapshot.GateUnlocked
			then ("ACTIVE JOB // " .. snapshot.ActiveTicket.Address:upper())
			else ('SHOUT "AYO!" // ' .. snapshot.ActiveTicket.Address:upper())
		objBreadcrumbLbl.TextColor3 = COL_AMBER
		objMainLbl.Text = snapshot.ActiveTicket.Title:upper()
	elseif snapshot.PendingTicket then
		local src = if snapshot.PendingTicket.Source == "PHONE" then "INCOMING CALL" else "WALK-IN CLIENT"
		objBreadcrumbLbl.Text = "DISPATCH // " .. src
		objBreadcrumbLbl.TextColor3 = COL_AMBER
		objMainLbl.Text = snapshot.PendingTicket.ClientName:upper() .. " — [E] DESK OR [J]"
	else
		objBreadcrumbLbl.Text = "DISPATCH // STANDBY"
		objBreadcrumbLbl.TextColor3 = COL_MUTED
		objMainLbl.Text = "WAITING FOR CLIENT REQUEST"
	end
end

-- ===== CHARACTER SEAT TRACKING =====
local function hookCharacter(char: Model)
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	hum.Seated:Connect(function(active, seatPart)
		if active and seatPart and seatPart:IsA("VehicleSeat") then
			currentSeat = seatPart
			driveBar.Visible = true
		else
			currentSeat = nil
			driveBar.Visible = false
		end
	end)
end

if player.Character then
	hookCharacter(player.Character)
end
player.CharacterAdded:Connect(hookCharacter)

-- ===== RENDER LOOP: Live SLA & Speedometer =====
local lastActiveId: string? = nil
local clientTicketStart = 0

RunService.RenderStepped:Connect(function()
	if snapshot and snapshot.ActiveTicket then
		local t = snapshot.ActiveTicket
		if lastActiveId ~= t.Id then
			lastActiveId = t.Id
			clientTicketStart = os.clock()
		end
		local remaining = math.max(0, math.floor(t.SLASeconds - (os.clock() - clientTicketStart)))
		local prefix = if snapshot.GateUnlocked then t.Address:upper() else ('SHOUT "AYO!" @ ' .. t.Address:upper())
		objBreadcrumbLbl.Text = string.format("%s  //  SLA %ds", prefix, remaining)
	else
		lastActiveId = nil
	end

	if currentSeat and currentSeat.Parent then
		local vel = currentSeat.AssemblyLinearVelocity
		local mph = math.floor(Vector3.new(vel.X, 0, vel.Z).Magnitude * 0.68)
		speedLbl.Text = tostring(mph) .. " MPH"
	end
end)

-- ===== KEYBINDS =====
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if UserInputService:GetFocusedTextBox() ~= nil then
		return
	end
	if WorkZoomController.isActive() then
		return
	end
	local kc = input.KeyCode
	-- Handle LeftControl BEFORE gameProcessed so Roblox Studio / CoreGui never swallows cursor toggle!
	if kc == Enum.KeyCode.LeftControl then
		if overlayRoot.Visible or reportBackdrop.Visible or DialogueController.isActive() then
			return
		end
		cursorUnlocked = not cursorUnlocked
		syncCursorState()
		showToast("info", if cursorUnlocked then "Cursor FREED — click HUD buttons ([LCtrl] to lock)" else "Cursor LOCKED & hidden")
		return
	end
	if gameProcessed then
		return
	end
	if kc == Enum.KeyCode.J then
		if overlayRoot.Visible and activeTabId == "Dispatch" then
			closeOverlay()
		else
			openOverlayTab("Dispatch")
		end
	elseif kc == Enum.KeyCode.M then
		if overlayRoot.Visible then
			closeOverlay()
		else
			openOverlayTab("Settings")
		end
	elseif kc == Enum.KeyCode.Escape then
		if reportBackdrop.Visible then
			closeReportCard()
		elseif overlayRoot.Visible then
			closeOverlay()
		elseif cursorUnlocked then
			cursorUnlocked = false
			syncCursorState()
		end
	elseif kc == Enum.KeyCode.F and currentSeat then
		Net.getEvent("RequestAction"):FireServer("EXIT_VAN")
	end
end)

-- ===== REMOTE LISTENERS =====
Net.getEvent("StateUpdated").OnClientEvent:Connect(function(newSnap: Types.CompanySnapshot)
	snapshot = newSnap
	refreshHUD()
end)

Net.getEvent("Notification").OnClientEvent:Connect(function(payload: { Kind: string, Text: string })
	showToast(payload.Kind, payload.Text)
end)

Net.getEvent("ShowTicketModal").OnClientEvent:Connect(function()
	openOverlayTab("Dispatch")
end)

Net.getEvent("JobReport").OnClientEvent:Connect(function(report: Types.JobReport)
	openReportModal(report)
end)

-- Initialize matching frosted-glass NPC conversation UI
DialogueController.init(gui, function(chatActive: boolean)
	if chatActive then
		overlayRoot.Visible = false
		reportBackdrop.Visible = false
	end
	syncCursorState()
end)

-- Initialize detailed close-up zoom workstation controller
WorkZoomController.init(gui, function(zoomActive: boolean)
	if zoomActive then
		overlayRoot.Visible = false
		reportBackdrop.Visible = false
		DialogueController.close(true)
	end
	syncCursorState()
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, not zoomActive)
	end)
end)

-- Start cleanly locked & hidden in first-person
syncCursorState()

Net.getEvent("ClientReady"):FireServer()
print("[WiFi Service Simulator] Client v" .. Constants.VERSION .. " (Tactical Smoked-Glass HUD) ready.")
