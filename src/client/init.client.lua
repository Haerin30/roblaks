--!strict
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

local snapshot: Types.CompanySnapshot? = nil
local currentSeat: VehicleSeat? = nil
local cursorUnlocked = false

-- Client settings state (driven by the glossy Settings modal!)
local settings = {
	Music = true,
	SFX = true,
	FirstPerson = true,
	Crosshair = true,
}

-- ===== STYLE PALETTE (Glossy Indigo / Neon Purple Roblox Simulator HUD) =====
local FONT_TITLE = Enum.Font.FredokaOne
local FONT_BODY = Enum.Font.GothamBold
local COL_OUTLINE = Color3.fromRGB(14, 10, 32)
local COL_INNER_TOP = Color3.fromRGB(30, 22, 68)
local COL_INNER_BOT = Color3.fromRGB(17, 13, 42)
local COL_RIM_TOP = Color3.fromRGB(154, 72, 255)
local COL_RIM_BOT = Color3.fromRGB(88, 28, 206)
local COL_ROW_BG = Color3.fromRGB(36, 26, 78)
local COL_ROW_STROKE = Color3.fromRGB(98, 56, 186)
local COL_TOGGLE_OFF = Color3.fromRGB(255, 108, 126)
local COL_TOGGLE_ON = Color3.fromRGB(94, 245, 206)
local COL_CLOSE_RED = Color3.fromRGB(246, 94, 114)

-- ===== FORMAT & UI PRIMITIVES =====
local function formatNumber(n: number): string
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return out
end

local function addCorner(inst: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = inst
end

local function addStroke(inst: Instance, color: Color3, thickness: number, transparency: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

local function addTextStroke(lbl: Instance, color: Color3?, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Color = color or COL_OUTLINE
	s.Thickness = thickness or 2.4
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Parent = lbl
end

local function addGradient(inst: Instance, topCol: Color3, botCol: Color3, rot: number?)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(topCol, botCol)
	g.Rotation = rot or 90
	g.Parent = inst
end

local function makeStylizedText(
	parent: Instance,
	size: UDim2,
	pos: UDim2,
	text: string,
	textSize: number,
	color: Color3?,
	font: Enum.Font?,
	xAlign: Enum.TextXAlignment?,
	strokeThick: number?
): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Size = size
	lbl.Position = pos
	lbl.BackgroundTransparency = 1
	lbl.Text = text
	lbl.TextSize = textSize
	lbl.TextColor3 = color or Color3.new(1, 1, 1)
	lbl.Font = font or FONT_TITLE
	lbl.TextXAlignment = xAlign or Enum.TextXAlignment.Left
	lbl.TextYAlignment = Enum.TextYAlignment.Center
	lbl.Parent = parent
	addTextStroke(lbl, COL_OUTLINE, strokeThick or 2.0)
	return lbl
end

-- Glossy double-rimmed top currency/stat pill matching screenshot!
local function makeTopPill(
	parent: Instance,
	xPos: number,
	iconBgTop: Color3,
	iconBgBot: Color3,
	iconGlyph: string,
	initialText: string,
	onPlusClick: () -> ()
): TextLabel
	-- Outer glowing purple rim
	local outer = Instance.new("Frame")
	outer.Size = UDim2.fromOffset(176, 48)
	outer.Position = UDim2.fromOffset(xPos, 0)
	outer.BackgroundColor3 = Color3.new(1, 1, 1)
	outer.Parent = parent
	addCorner(outer, 24)
	addGradient(outer, COL_RIM_TOP, COL_RIM_BOT, 90)
	addStroke(outer, COL_OUTLINE, 3.0)

	-- Inner dark indigo body
	local inner = Instance.new("Frame")
	inner.Size = UDim2.new(1, -10, 1, -10)
	inner.Position = UDim2.fromOffset(5, 5)
	inner.BackgroundColor3 = Color3.new(1, 1, 1)
	inner.Parent = outer
	addCorner(inner, 20)
	addGradient(inner, COL_INNER_TOP, COL_INNER_BOT, 90)
	addStroke(inner, Color3.fromRGB(54, 34, 118), 1.5)

	-- Left circular icon badge
	local badge = Instance.new("Frame")
	badge.Size = UDim2.fromOffset(32, 32)
	badge.Position = UDim2.fromOffset(5, 3)
	badge.BackgroundColor3 = Color3.new(1, 1, 1)
	badge.Parent = inner
	addCorner(badge, 16)
	addGradient(badge, iconBgTop, iconBgBot, 90)
	addStroke(badge, COL_OUTLINE, 2.2)
	makeStylizedText(badge, UDim2.fromScale(1, 1), UDim2.new(), iconGlyph, 17, Color3.new(1, 1, 1), FONT_TITLE, Enum.TextXAlignment.Center, 1.8)

	-- Center bold number readout
	local valLbl = makeStylizedText(inner, UDim2.new(1, -68, 1, 0), UDim2.fromOffset(42, 0), initialText, 18, Color3.new(1, 1, 1), FONT_TITLE, Enum.TextXAlignment.Center, 2.2)

	-- Right glowing cyan "+" circle button overlapping right rim!
	local plusBtn = Instance.new("TextButton")
	plusBtn.Size = UDim2.fromOffset(30, 30)
	plusBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	plusBtn.Position = UDim2.new(1, -4, 0.5, 0)
	plusBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	plusBtn.Text = "+"
	plusBtn.TextSize = 22
	plusBtn.Font = FONT_TITLE
	plusBtn.TextColor3 = Color3.new(1, 1, 1)
	plusBtn.AutoButtonColor = true
	plusBtn.ZIndex = 3
	plusBtn.Parent = outer
	addCorner(plusBtn, 15)
	addGradient(plusBtn, Color3.fromRGB(132, 236, 255), Color3.fromRGB(48, 178, 224), 90)
	addStroke(plusBtn, COL_OUTLINE, 2.5)
	addTextStroke(plusBtn, Color3.fromRGB(16, 72, 108), 1.8)
	plusBtn.MouseButton1Click:Connect(onPlusClick)

	return valLbl
end

-- Glossy circular side icon button with colored glowing ring (EXACT match to left & right buttons in screenshot!)
local function makeCircleIconButton(
	parent: Instance,
	pos: UDim2,
	ringTop: Color3,
	ringBot: Color3,
	glyph: string,
	subLabel: string,
	onClick: () -> ()
): (TextButton, Frame)
	local ring = Instance.new("TextButton")
	ring.Size = UDim2.fromOffset(60, 60)
	ring.Position = pos
	ring.BackgroundColor3 = Color3.new(1, 1, 1)
	ring.Text = ""
	ring.AutoButtonColor = false
	ring.Parent = parent
	addCorner(ring, 30)
	addGradient(ring, ringTop, ringBot, 90)
	addStroke(ring, COL_OUTLINE, 3.0)

	local inner = Instance.new("Frame")
	inner.Size = UDim2.new(1, -12, 1, -12)
	inner.Position = UDim2.fromOffset(6, 6)
	inner.BackgroundColor3 = Color3.new(1, 1, 1)
	inner.Parent = ring
	addCorner(inner, 24)
	addGradient(inner, COL_INNER_TOP, COL_INNER_BOT, 90)
	addStroke(inner, COL_OUTLINE, 2.0)

	makeStylizedText(inner, UDim2.fromScale(1, 0.72), UDim2.fromOffset(0, 1), glyph, 22, Color3.new(1, 1, 1), FONT_TITLE, Enum.TextXAlignment.Center, 2.0)
	makeStylizedText(inner, UDim2.new(1, 0, 0, 14), UDim2.new(0, 0, 1, -14), subLabel, 9, Color3.fromRGB(228, 236, 255), FONT_BODY, Enum.TextXAlignment.Center, 1.4)

	-- Notification dot (hidden by default)
	local dot = Instance.new("Frame")
	dot.Size = UDim2.fromOffset(16, 16)
	dot.Position = UDim2.new(1, -14, 0, -2)
	dot.BackgroundColor3 = Color3.fromRGB(98, 248, 146)
	dot.Visible = false
	dot.ZIndex = 4
	dot.Parent = ring
	addCorner(dot, 8)
	addStroke(dot, COL_OUTLINE, 2.0)

	-- Hover pop animation
	ring.MouseEnter:Connect(function()
		TweenService:Create(ring, TweenInfo.new(0.12, Enum.EasingStyle.Back), { Size = UDim2.fromOffset(66, 66) }):Play()
	end)
	ring.MouseLeave:Connect(function()
		TweenService:Create(ring, TweenInfo.new(0.12, Enum.EasingStyle.Quad), { Size = UDim2.fromOffset(60, 60) }):Play()
	end)
	ring.MouseButton1Click:Connect(onClick)

	return ring, dot
end

-- Glossy Purple-Rimmed Modal Builder (Matches the screenshot's Settings window!)
local function createGlossyModal(parent: Instance, titleText: string, w: number, h: number, onClose: () -> ()): (Frame, Frame, TextLabel)
	local outer = Instance.new("Frame")
	outer.Name = titleText .. "Modal"
	outer.Size = UDim2.fromOffset(w, h)
	outer.AnchorPoint = Vector2.new(0.5, 0.5)
	outer.Position = UDim2.fromScale(0.5, 0.5)
	outer.BackgroundColor3 = Color3.new(1, 1, 1)
	outer.Visible = false
	outer.ZIndex = 12
	outer.Parent = parent
	addCorner(outer, 24)
	addGradient(outer, COL_RIM_TOP, COL_RIM_BOT, 90)
	addStroke(outer, COL_OUTLINE, 3.5)

	-- Inner dark navy card
	local body = Instance.new("Frame")
	body.Size = UDim2.new(1, -16, 1, -16)
	body.Position = UDim2.fromOffset(8, 8)
	body.BackgroundColor3 = Color3.new(1, 1, 1)
	body.ZIndex = 13
	body.Parent = outer
	addCorner(body, 18)
	addGradient(body, Color3.fromRGB(28, 20, 64), Color3.fromRGB(16, 12, 38), 90)
	addStroke(body, Color3.fromRGB(78, 42, 156), 2.0)

	-- Floating tilted chunky white header overlapping top-left corner (exact screenshot signature!)
	local titleLbl = makeStylizedText(outer, UDim2.fromOffset(300, 44), UDim2.fromOffset(10, -24), titleText, 34, Color3.new(1, 1, 1), FONT_TITLE, Enum.TextXAlignment.Left, 3.6)
	titleLbl.Rotation = -2.5
	titleLbl.ZIndex = 16

	-- Circular coral-red "X" close button overlapping top-right corner!
	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(42, 42)
	closeBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	closeBtn.Position = UDim2.new(1, -6, 0, 6)
	closeBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	closeBtn.Text = "X"
	closeBtn.TextSize = 22
	closeBtn.Font = FONT_TITLE
	closeBtn.TextColor3 = Color3.new(1, 1, 1)
	closeBtn.Modal = true
	closeBtn.ZIndex = 16
	closeBtn.Parent = outer
	addCorner(closeBtn, 21)
	addGradient(closeBtn, Color3.fromRGB(255, 118, 134), COL_CLOSE_RED, 90)
	addStroke(closeBtn, COL_OUTLINE, 3.0)
	addTextStroke(closeBtn, COL_OUTLINE, 2.0)
	closeBtn.MouseButton1Click:Connect(onClose)

	return outer, body, titleLbl
end

local function makeGlossyActionBtn(parent: Instance, size: UDim2, pos: UDim2, text: string, topCol: Color3, botCol: Color3): TextButton
	local btn = Instance.new("TextButton")
	btn.Size = size
	btn.Position = pos
	btn.BackgroundColor3 = Color3.new(1, 1, 1)
	btn.Text = text
	btn.TextSize = 18
	btn.Font = FONT_TITLE
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Modal = true
	btn.ZIndex = 15
	btn.Parent = parent
	addCorner(btn, 14)
	addGradient(btn, topCol, botCol, 90)
	addStroke(btn, COL_OUTLINE, 2.8)
	addTextStroke(btn, COL_OUTLINE, 2.0)
	return btn
end

-- ===== ROOT SCREENGUI =====
local gui = Instance.new("ScreenGui")
gui.Name = "WifiSimHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

-- Subtle first-person crosshair dot
local crosshair = Instance.new("Frame")
crosshair.Name = "Crosshair"
crosshair.Size = UDim2.fromOffset(6, 6)
crosshair.AnchorPoint = Vector2.new(0.5, 0.5)
crosshair.Position = UDim2.fromScale(0.5, 0.5)
crosshair.BackgroundColor3 = Color3.fromRGB(240, 248, 255)
crosshair.BackgroundTransparency = 0.2
crosshair.BorderSizePixel = 0
crosshair.Parent = gui
addCorner(crosshair, 6)
addStroke(crosshair, COL_OUTLINE, 1.6, 0.25)

-- Invisible cursor-unlock button toggled by [Tab] so players can click glossy HUD buttons even in 1st person!
local cursorUnlockBtn = Instance.new("TextButton")
cursorUnlockBtn.Size = UDim2.fromOffset(1, 1)
cursorUnlockBtn.Position = UDim2.fromOffset(-10, -10)
cursorUnlockBtn.BackgroundTransparency = 1
cursorUnlockBtn.Text = ""
cursorUnlockBtn.Modal = true
cursorUnlockBtn.Visible = false
cursorUnlockBtn.Parent = gui

-- ===== TOP-CENTER 3 GLOSSY STAT PILLS (Exact screenshot layout!) =====
local topBar = Instance.new("Frame")
topBar.Name = "TopStatPills"
topBar.Size = UDim2.fromOffset(556, 52)
topBar.AnchorPoint = Vector2.new(0.5, 0)
topBar.Position = UDim2.new(0.5, 0, 0, 14)
topBar.BackgroundTransparency = 1
topBar.Parent = gui

local openModalByName: (string) -> () -- forward declaration

local cashValLbl = makeTopPill(
	topBar,
	0,
	Color3.fromRGB(255, 224, 72),
	Color3.fromRGB(240, 152, 26),
	"$",
	"300",
	function()
		openModalByName("Shop")
	end
)
local repValLbl = makeTopPill(
	topBar,
	190,
	Color3.fromRGB(92, 214, 255),
	Color3.fromRGB(42, 118, 236),
	"★",
	"0",
	function()
		openModalByName("Stats")
	end
)
local jobsValLbl = makeTopPill(
	topBar,
	380,
	Color3.fromRGB(116, 245, 148),
	Color3.fromRGB(36, 178, 92),
	"✓",
	"0 Jobs",
	function()
		openModalByName("Ticket")
	end
)

-- Sleek Active Ticket / SLA sub-pill centered right under the 3 top pills
local activeBanner = Instance.new("Frame")
activeBanner.Size = UDim2.fromOffset(390, 30)
activeBanner.AnchorPoint = Vector2.new(0.5, 0)
activeBanner.Position = UDim2.new(0.5, 0, 0, 70)
activeBanner.BackgroundColor3 = Color3.new(1, 1, 1)
activeBanner.Parent = gui
addCorner(activeBanner, 15)
addGradient(activeBanner, COL_INNER_TOP, COL_INNER_BOT, 90)
addStroke(activeBanner, COL_RIM_TOP, 2.0, 0.15)
local activeBannerLbl = makeStylizedText(activeBanner, UDim2.new(1, -24, 1, 0), UDim2.fromOffset(12, 0), "Waiting for client call...  [Tab] Cursor  [J] Ticket", 13, Color3.fromRGB(255, 232, 140), FONT_BODY, Enum.TextXAlignment.Center, 1.5)

-- ===== LEFT-EDGE FLOATING CIRCULAR BUTTON (Green-ringed Ticket/Dispatch button like screenshot!) =====
local leftBtn, ticketDot = makeCircleIconButton(
	gui,
	UDim2.new(0, 18, 0.5, -30),
	Color3.fromRGB(168, 255, 92),
	Color3.fromRGB(52, 188, 72),
	"☎",
	"JOBS",
	function()
		openModalByName("Ticket")
	end
)
local _ = leftBtn

-- ===== RIGHT-EDGE VERTICAL STACK OF 5 GLOSSY CIRCULAR BUTTONS (Exact screenshot order & colors!) =====
local rightStack = Instance.new("Frame")
rightStack.Name = "RightButtons"
rightStack.Size = UDim2.fromOffset(66, 354)
rightStack.AnchorPoint = Vector2.new(1, 0.5)
rightStack.Position = UDim2.new(1, -16, 0.5, 0)
rightStack.BackgroundTransparency = 1
rightStack.Parent = gui

makeCircleIconButton(rightStack, UDim2.fromOffset(0, 0), Color3.fromRGB(255, 96, 120), Color3.fromRGB(198, 28, 62), "🛒", "SHOP", function()
	openModalByName("Shop")
end)
makeCircleIconButton(rightStack, UDim2.fromOffset(0, 72), Color3.fromRGB(186, 102, 255), Color3.fromRGB(112, 36, 224), "⚙", "SET", function()
	openModalByName("Settings")
end)
makeCircleIconButton(rightStack, UDim2.fromOffset(0, 144), Color3.fromRGB(98, 206, 255), Color3.fromRGB(32, 114, 224), "🚐", "VAN", function()
	openModalByName("Van")
end)
makeCircleIconButton(rightStack, UDim2.fromOffset(0, 216), Color3.fromRGB(255, 190, 74), Color3.fromRGB(224, 112, 24), "📊", "STAT", function()
	openModalByName("Stats")
end)
makeCircleIconButton(rightStack, UDim2.fromOffset(0, 288), Color3.fromRGB(255, 104, 198), Color3.fromRGB(198, 34, 134), "?", "HELP", function()
	openModalByName("Help")
end)

-- ===== DRIVING HUD BAR (Matching glossy purple/cyan capsule cleanly above native Roblox hotbar!) =====
local driveBar = Instance.new("Frame")
driveBar.Name = "DrivingHUD"
driveBar.Size = UDim2.fromOffset(420, 52)
driveBar.AnchorPoint = Vector2.new(0.5, 1)
driveBar.Position = UDim2.new(0.5, 0, 1, -96)
driveBar.BackgroundColor3 = Color3.new(1, 1, 1)
driveBar.Visible = false
driveBar.Parent = gui
addCorner(driveBar, 24)
addGradient(driveBar, COL_RIM_TOP, COL_RIM_BOT, 90)
addStroke(driveBar, COL_OUTLINE, 3.0)

local driveInner = Instance.new("Frame")
driveInner.Size = UDim2.new(1, -10, 1, -10)
driveInner.Position = UDim2.fromOffset(5, 5)
driveInner.BackgroundColor3 = Color3.new(1, 1, 1)
driveInner.Parent = driveBar
addCorner(driveInner, 20)
addGradient(driveInner, COL_INNER_TOP, COL_INNER_BOT, 90)

local speedLbl = makeStylizedText(driveInner, UDim2.fromOffset(118, 42), UDim2.fromOffset(14, 0), "0 MPH", 20, Color3.fromRGB(120, 236, 255), FONT_TITLE, Enum.TextXAlignment.Left, 2.0)
makeStylizedText(driveInner, UDim2.fromOffset(130, 42), UDim2.fromOffset(132, 0), "WASD Drive", 14, Color3.fromRGB(224, 232, 252), FONT_BODY, Enum.TextXAlignment.Center, 1.5)
local exitVanBtn = makeGlossyActionBtn(driveInner, UDim2.fromOffset(134, 34), UDim2.fromOffset(270, 4), "EXIT [F/Space]", Color3.fromRGB(255, 114, 132), COL_CLOSE_RED)
exitVanBtn.TextSize = 14
exitVanBtn.Modal = false
exitVanBtn.MouseButton1Click:Connect(function()
	Net.getEvent("RequestAction"):FireServer("EXIT_VAN")
end)

-- ===== NOTIFICATION TOAST (Glossy capsule cleanly above native Roblox hotbar) =====
local toastFrame = Instance.new("Frame")
toastFrame.Size = UDim2.fromOffset(470, 40)
toastFrame.AnchorPoint = Vector2.new(0.5, 1)
toastFrame.Position = UDim2.new(0.5, 0, 1, -96)
toastFrame.BackgroundColor3 = Color3.new(1, 1, 1)
toastFrame.Visible = false
toastFrame.Parent = gui
addCorner(toastFrame, 20)
addGradient(toastFrame, COL_INNER_TOP, COL_INNER_BOT, 90)
local toastStroke = addStroke(toastFrame, COL_RIM_TOP, 2.8)
local toastLbl = makeStylizedText(toastFrame, UDim2.new(1, -28, 1, 0), UDim2.fromOffset(14, 0), "", 14, Color3.new(1, 1, 1), FONT_BODY, Enum.TextXAlignment.Center, 1.6)

local toastToken = 0
local function showToast(kind: string, text: string)
	toastToken += 1
	local myToken = toastToken
	toastLbl.Text = text
	if kind == "success" then
		toastStroke.Color = Color3.fromRGB(94, 245, 168)
		toastLbl.TextColor3 = Color3.fromRGB(196, 255, 220)
	elseif kind == "warn" then
		toastStroke.Color = Color3.fromRGB(255, 198, 72)
		toastLbl.TextColor3 = Color3.fromRGB(255, 236, 174)
	else
		toastStroke.Color = Color3.fromRGB(118, 212, 255)
		toastLbl.TextColor3 = Color3.fromRGB(220, 242, 255)
	end
	toastFrame.Position = if currentSeat then UDim2.new(0.5, 0, 1, -158) else UDim2.new(0.5, 0, 1, -96)
	toastFrame.Visible = true
	task.delay(3.8, function()
		if toastToken == myToken then
			toastFrame.Visible = false
		end
	end)
end

-- ===== MODAL BACKDROP & SHARED CLOSE HANDLER =====
local modalDim = Instance.new("Frame")
modalDim.Name = "ModalBackdrop"
modalDim.Size = UDim2.fromScale(1, 1)
modalDim.BackgroundColor3 = Color3.fromRGB(8, 6, 20)
modalDim.BackgroundTransparency = 0.45
modalDim.Visible = false
modalDim.ZIndex = 10
modalDim.Parent = gui

local allModals: { [string]: Frame } = {}

local function closeAllModals()
	for _, m in pairs(allModals) do
		m.Visible = false
	end
	modalDim.Visible = false
	cursorUnlockBtn.Visible = cursorUnlocked
	crosshair.Visible = settings.Crosshair and not cursorUnlocked
end

-- ===== 1. SETTINGS MODAL (Exact 4-row sliding toggle look from screenshot!) =====
local settingsOuter, settingsBody = createGlossyModal(modalDim, "Settings", 440, 324, closeAllModals)
allModals.Settings = settingsOuter

local function addSettingsToggleRow(rowIndex: number, labelText: string, initialVal: boolean, onToggle: (boolean) -> ())
	local y = 24 + (rowIndex - 1) * 68
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -36, 0, 56)
	row.Position = UDim2.fromOffset(18, y)
	row.BackgroundColor3 = COL_ROW_BG
	row.ZIndex = 14
	row.Parent = settingsBody
	addCorner(row, 14)
	addStroke(row, COL_ROW_STROKE, 1.8)

	makeStylizedText(row, UDim2.new(1, -110, 1, 0), UDim2.fromOffset(18, 0), labelText, 19, Color3.new(1, 1, 1), FONT_TITLE, Enum.TextXAlignment.Left, 2.0)

	-- Sliding pill track
	local track = Instance.new("TextButton")
	track.Size = UDim2.fromOffset(64, 30)
	track.AnchorPoint = Vector2.new(1, 0.5)
	track.Position = UDim2.new(1, -16, 0.5, 0)
	track.BackgroundColor3 = Color3.fromRGB(20, 15, 48)
	track.Text = ""
	track.Modal = true
	track.ZIndex = 15
	track.Parent = row
	addCorner(track, 15)
	addStroke(track, COL_ROW_STROKE, 1.6)

	-- Glowing circular knob (red/pink left = OFF, mint-cyan right = ON)
	local knob = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(22, 22)
	knob.AnchorPoint = Vector2.new(0, 0.5)
	knob.Position = if initialVal then UDim2.new(1, -26, 0.5, 0) else UDim2.new(0, 4, 0.5, 0)
	knob.BackgroundColor3 = if initialVal then COL_TOGGLE_ON else COL_TOGGLE_OFF
	knob.ZIndex = 16
	knob.Parent = track
	addCorner(knob, 11)
	addStroke(knob, COL_OUTLINE, 1.8)

	local stateVal = initialVal
	track.MouseButton1Click:Connect(function()
		stateVal = not stateVal
		TweenService:Create(knob, TweenInfo.new(0.16, Enum.EasingStyle.Quad), {
			Position = if stateVal then UDim2.new(1, -26, 0.5, 0) else UDim2.new(0, 4, 0.5, 0),
			BackgroundColor3 = if stateVal then COL_TOGGLE_ON else COL_TOGGLE_OFF,
		}):Play()
		onToggle(stateVal)
	end)
end

addSettingsToggleRow(1, "Music", settings.Music, function(v)
	settings.Music = v
	showToast("info", "Music " .. (if v then "Enabled" else "Muted"))
end)
addSettingsToggleRow(2, "SFX", settings.SFX, function(v)
	settings.SFX = v
	showToast("info", "Sound Effects " .. (if v then "Enabled" else "Muted"))
end)
addSettingsToggleRow(3, "First-Person Lock", settings.FirstPerson, function(v)
	settings.FirstPerson = v
	player.CameraMode = if v then Enum.CameraMode.LockFirstPerson else Enum.CameraMode.Classic
	showToast("info", if v then "Camera: First-Person Lock" else "Camera: Free / 3rd Person")
end)
addSettingsToggleRow(4, "Crosshair", settings.Crosshair, function(v)
	settings.Crosshair = v
	crosshair.Visible = v and not modalDim.Visible and not cursorUnlocked
end)

-- ===== 2. TICKET DISPATCH MODAL (Matching glossy purple style!) =====
local ticketOuter, ticketBody = createGlossyModal(modalDim, "Dispatch", 480, 350, closeAllModals)
allModals.Ticket = ticketOuter

local tmBadge = makeStylizedText(ticketBody, UDim2.new(1, -36, 0, 22), UDim2.fromOffset(18, 22), "INCOMING TICKET", 13, Color3.fromRGB(122, 230, 255), FONT_BODY, Enum.TextXAlignment.Left, 1.5)
local tmTitle = makeStylizedText(ticketBody, UDim2.new(1, -36, 0, 30), UDim2.fromOffset(18, 44), "Ticket Title", 22, Color3.new(1, 1, 1), FONT_TITLE, Enum.TextXAlignment.Left, 2.2)
local tmMeta = makeStylizedText(ticketBody, UDim2.new(1, -36, 0, 20), UDim2.fromOffset(18, 76), "Client • Address", 13, Color3.fromRGB(200, 198, 238), FONT_BODY, Enum.TextXAlignment.Left, 1.4)

local tmSummaryBox = Instance.new("Frame")
tmSummaryBox.Size = UDim2.new(1, -36, 0, 128)
tmSummaryBox.Position = UDim2.fromOffset(18, 102)
tmSummaryBox.BackgroundColor3 = COL_ROW_BG
tmSummaryBox.ZIndex = 14
tmSummaryBox.Parent = ticketBody
addCorner(tmSummaryBox, 14)
addStroke(tmSummaryBox, COL_ROW_STROKE, 1.6)

local tmSummary = makeStylizedText(tmSummaryBox, UDim2.new(1, -24, 0, 56), UDim2.fromOffset(12, 8), "", 13, Color3.fromRGB(238, 240, 255), FONT_BODY, Enum.TextXAlignment.Left, 1.4)
tmSummary.TextWrapped = true
tmSummary.TextYAlignment = Enum.TextYAlignment.Top
local tmReq = makeStylizedText(tmSummaryBox, UDim2.new(1, -24, 0, 56), UDim2.fromOffset(12, 66), "", 12, Color3.fromRGB(255, 224, 134), FONT_BODY, Enum.TextXAlignment.Left, 1.4)
tmReq.TextWrapped = true
tmReq.TextYAlignment = Enum.TextYAlignment.Top

local tmPay = makeStylizedText(ticketBody, UDim2.new(1, -36, 0, 24), UDim2.fromOffset(18, 238), "", 15, Color3.fromRGB(116, 248, 166), FONT_TITLE, Enum.TextXAlignment.Left, 1.8)
local tmPrimaryBtn = makeGlossyActionBtn(ticketBody, UDim2.fromOffset(210, 44), UDim2.fromOffset(18, 272), "ACCEPT TICKET", Color3.fromRGB(98, 242, 146), Color3.fromRGB(36, 178, 92))
local tmSecondaryBtn = makeGlossyActionBtn(ticketBody, UDim2.fromOffset(180, 44), UDim2.fromOffset(244, 272), "ABANDON (-8)", Color3.fromRGB(255, 114, 132), COL_CLOSE_RED)

-- ===== 3. DIAGNOSTIC REPORT MODAL =====
local reportOuter, reportBody, reportTitleLbl = createGlossyModal(modalDim, "Diagnostics", 520, 466, closeAllModals)
allModals.Report = reportOuter

local rmScore = makeStylizedText(reportBody, UDim2.new(1, -36, 0, 34), UDim2.fromOffset(18, 22), "100% — GOOD SERVICE", 24, Color3.fromRGB(110, 248, 160), FONT_TITLE, Enum.TextXAlignment.Left, 2.2)
local rmBox = Instance.new("Frame")
rmBox.Size = UDim2.new(1, -36, 0, 276)
rmBox.Position = UDim2.fromOffset(18, 64)
rmBox.BackgroundColor3 = COL_ROW_BG
rmBox.ZIndex = 14
rmBox.Parent = reportBody
addCorner(rmBox, 14)
addStroke(rmBox, COL_ROW_STROKE, 1.6)
local rmList = makeStylizedText(rmBox, UDim2.new(1, -20, 1, -16), UDim2.fromOffset(10, 8), "", 12, Color3.fromRGB(235, 240, 255), Enum.Font.Code, Enum.TextXAlignment.Left, 1.2)
rmList.TextWrapped = true
rmList.TextYAlignment = Enum.TextYAlignment.Top

local rmSummary = makeStylizedText(reportBody, UDim2.new(1, -36, 0, 32), UDim2.fromOffset(18, 348), "", 15, Color3.fromRGB(255, 228, 128), FONT_TITLE, Enum.TextXAlignment.Left, 1.8)
local rmActionBtn = makeGlossyActionBtn(reportBody, UDim2.fromOffset(220, 44), UDim2.fromOffset(18, 388), "SUBMIT JOB", Color3.fromRGB(98, 242, 146), Color3.fromRGB(36, 178, 92))

-- ===== 4. QUICK SUPPLY SHOP MODAL (Wired to red Shop button & Cash '+'!) =====
local shopOuter, shopBody = createGlossyModal(modalDim, "Supply Shop", 470, 390, closeAllModals)
allModals.Shop = shopOuter

local shopStockLabels: { [string]: TextLabel } = {}
for idx, itemId in ipairs(Items.Order) do
	local def = Items.Defs[itemId]
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -36, 0, 58)
	row.Position = UDim2.fromOffset(18, 24 + (idx - 1) * 66)
	row.BackgroundColor3 = COL_ROW_BG
	row.ZIndex = 14
	row.Parent = shopBody
	addCorner(row, 14)
	addStroke(row, COL_ROW_STROKE, 1.6)

	local swatch = Instance.new("Frame")
	swatch.Size = UDim2.fromOffset(30, 30)
	swatch.Position = UDim2.fromOffset(12, 14)
	swatch.BackgroundColor3 = def.Color
	swatch.ZIndex = 15
	swatch.Parent = row
	addCorner(swatch, 8)
	addStroke(swatch, COL_OUTLINE, 2.0)

	makeStylizedText(row, UDim2.fromOffset(180, 24), UDim2.fromOffset(52, 8), def.ShortName, 17, Color3.new(1, 1, 1), FONT_TITLE, Enum.TextXAlignment.Left, 1.8)
	local stkLbl = makeStylizedText(row, UDim2.fromOffset(180, 18), UDim2.fromOffset(52, 32), "Branch Stock: 0", 12, Color3.fromRGB(186, 206, 246), FONT_BODY, Enum.TextXAlignment.Left, 1.3)
	shopStockLabels[itemId] = stkLbl

	local buyBtn = makeGlossyActionBtn(row, UDim2.fromOffset(118, 38), UDim2.new(1, -130, 0.5, -19), "BUY $" .. def.Cost, Color3.fromRGB(98, 242, 146), Color3.fromRGB(36, 178, 92))
	buyBtn.TextSize = 15
	buyBtn.MouseButton1Click:Connect(function()
		Net.getEvent("RequestAction"):FireServer("BUY_ITEM", itemId)
	end)
end

-- ===== 5. VAN, STATS & HELP INFO MODALS =====
local infoOuter, infoBody, infoTitleLbl = createGlossyModal(modalDim, "Status", 440, 290, closeAllModals)
allModals.Info = infoOuter
local infoBox = Instance.new("Frame")
infoBox.Size = UDim2.new(1, -36, 1, -44)
infoBox.Position = UDim2.fromOffset(18, 24)
infoBox.BackgroundColor3 = COL_ROW_BG
infoBox.ZIndex = 14
infoBox.Parent = infoBody
addCorner(infoBox, 14)
addStroke(infoBox, COL_ROW_STROKE, 1.6)
local infoContentLbl = makeStylizedText(infoBox, UDim2.new(1, -28, 1, -20), UDim2.fromOffset(14, 10), "", 15, Color3.fromRGB(238, 242, 255), FONT_BODY, Enum.TextXAlignment.Left, 1.5)
infoContentLbl.TextWrapped = true
infoContentLbl.TextYAlignment = Enum.TextYAlignment.Top

-- ===== MODAL OPENERS =====
local function showModalFrame(frame: Frame)
	for _, m in pairs(allModals) do
		m.Visible = false
	end
	modalDim.Visible = true
	frame.Visible = true
	cursorUnlockBtn.Visible = true
	crosshair.Visible = false
end

local function refreshShopStock()
	if not snapshot then
		return
	end
	for _, id in ipairs(Items.Order) do
		local lbl = shopStockLabels[id]
		if lbl then
			lbl.Text = "Branch Stock: " .. tostring(snapshot.BranchStock[id] or 0)
		end
	end
end

local function populateTicketModal()
	if not snapshot then
		return
	end
	local pending = snapshot.PendingTicket
	local active = snapshot.ActiveTicket
	local ticket = active or pending
	if not ticket then
		tmBadge.Text = "DISPATCH IDLE"
		tmTitle.Text = "No Tickets Waiting"
		tmMeta.Text = "ByteLink Fiber • Brgy. San Isidro"
		tmSummary.Text = "New phone calls and walk-in clients will arrive automatically in a few seconds."
		tmReq.Text = ""
		tmPay.Text = ""
		tmPrimaryBtn.Visible = false
		tmSecondaryBtn.Visible = false
		return
	end
	local sourceTag = if ticket.Source == "PHONE" then "PHONE CALL" else "WALK-IN CLIENT"
	tmBadge.Text = if active then "ACTIVE JOB  •  " .. sourceTag else "INCOMING TICKET  •  " .. sourceTag
	tmTitle.Text = ticket.Title
	tmMeta.Text = ticket.ClientName .. "  •  " .. ticket.Address .. "  •  SLA: " .. ticket.SLASeconds .. "s"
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
	local reqText = "Gear Needed: " .. (if #reqLines > 0 then table.concat(reqLines, "   ") else "None (reseat loose cables)")
	if totalReq > snapshot.CarryLimit then
		reqText ..= "\nTip: Open rear van doors [E] & load extra gear!"
	end
	tmReq.Text = reqText
	tmPay.Text = string.format("Payout: $%s   |   Good Service Tip: +$%s", formatNumber(ticket.BasePayout), formatNumber(ticket.MaxTip))

	if active then
		tmPrimaryBtn.Visible = true
		tmPrimaryBtn.Text = "RUN TEST"
		tmSecondaryBtn.Visible = true
		tmSecondaryBtn.Text = "ABANDON (-8)"
	else
		tmPrimaryBtn.Visible = true
		tmPrimaryBtn.Text = "ACCEPT TICKET"
		tmSecondaryBtn.Visible = false
	end
end

openModalByName = function(name: string)
	if name == "Settings" then
		showModalFrame(settingsOuter)
	elseif name == "Shop" then
		refreshShopStock()
		showModalFrame(shopOuter)
	elseif name == "Ticket" then
		populateTicketModal()
		showModalFrame(ticketOuter)
	elseif name == "Van" then
		infoTitleLbl.Text = "Service Van"
		local cargo = if snapshot then snapshot.VanCargoCount else 0
		local limit = if snapshot then snapshot.VanCargoLimit else 10
		local lad = if snapshot and snapshot.HasLadder then "Carried in Hotbar" elseif snapshot and snapshot.LadderPlaced then "Placed at Poste NAP-01" else "Stowed on Van Roof [G]"
		infoContentLbl.Text = string.format(
			"Basic Service Van (Lv.%d)\n\nCargo Rack: %d / %d items\nExtension Ladder: %s\n\nControls:\n• [E] Front Door — Drive Van\n• [F] or [Space] — Exit Van\n• [E] Rear Doors — Open / Close Cargo\n• [G] Roof Rack — Take / Stow Ladder",
			if snapshot then snapshot.VanLevel else 1,
			cargo,
			limit,
			lad
		)
		showModalFrame(infoOuter)
	elseif name == "Stats" then
		infoTitleLbl.Text = "Company Stats"
		local cash = if snapshot then snapshot.Cash else 0
		local rep = if snapshot then snapshot.Reputation else 0
		local jobs = if snapshot then snapshot.JobsCompleted else 0
		infoContentLbl.Text = string.format(
			"ByteLink Fiber • Brgy. San Isidro\n\nCompany Cash: $%s\nReputation: %s ★\nJobs Completed: %d\nBuild Version: v%s\n\nTip: Aim for 80%%+ service quality (all cables + PC & TV LAN + on-time SLA) to earn client tips!",
			formatNumber(cash),
			formatNumber(rep),
			jobs,
			Constants.VERSION
		)
		showModalFrame(infoOuter)
	elseif name == "Help" then
		infoTitleLbl.Text = "Field Guide"
		infoContentLbl.Text =
			"Quick Tech Workflow:\n1. Answer Phone / Walk-In Friend at Desk [E]\n2. Grab ONT, Router & Cables off Shelves [E]\n3. Take Yellow Ladder from Van Roof [G]\n4. Drive to Lot 4, Maple St [E / WASD / F]\n5. Place Ladder under Poste NAP-01 [E], Climb & Patch Fiber [E / R]\n6. Wire ONT, Power, WAN, PC LAN & TV LAN\n7. Test [E] & Submit [F] at Job Tablet!\n\nPress [Tab] anytime to unlock mouse cursor."
		showModalFrame(infoOuter)
	end
end

local function openReportModal(report: Types.JobReport)
	reportTitleLbl.Text = if report.IsPreview then "Diagnostics" else "Job Complete"
	local col = Color3.fromRGB(108, 248, 162)
	if report.Rating == "PASS" then
		col = Color3.fromRGB(255, 224, 96)
	elseif report.Rating == "BAD" or report.Rating == "ABANDONED" then
		col = Color3.fromRGB(255, 110, 128)
	end
	rmScore.TextColor3 = col
	rmScore.Text = string.format("%d%%  —  %s SERVICE (%s)", report.Quality, report.Rating, report.ClientName)

	local lines: { string } = {}
	for _, d in ipairs(report.Diagnostics) do
		local mark = if d.Ok then "[OK]  " else "[FIX] "
		table.insert(lines, mark .. d.Label .. "\n      " .. d.Detail)
	end
	rmList.Text = table.concat(lines, "\n")

	if report.IsPreview then
		rmSummary.Text = string.format("Projected: $%s (Tip +$%s)  |  Rep: %+d", formatNumber(report.TotalCashDelta), formatNumber(report.TipBonus), report.RepDelta)
		rmActionBtn.Visible = true
	else
		rmSummary.Text = string.format("Earned: $%s (Base $%s + Tip $%s)  |  Rep: %+d", formatNumber(report.TotalCashDelta), formatNumber(report.BasePayout), formatNumber(report.TipBonus), report.RepDelta)
		rmActionBtn.Visible = false
	end
	showModalFrame(reportOuter)
end

tmPrimaryBtn.MouseButton1Click:Connect(function()
	if not snapshot then
		return
	end
	if snapshot.ActiveTicket then
		Net.getEvent("RequestAction"):FireServer("TEST_JOB")
	elseif snapshot.PendingTicket then
		Net.getEvent("RequestAction"):FireServer("ACCEPT_TICKET")
		closeAllModals()
	end
end)

tmSecondaryBtn.MouseButton1Click:Connect(function()
	if snapshot and snapshot.ActiveTicket then
		Net.getEvent("RequestAction"):FireServer("ABANDON_TICKET")
		closeAllModals()
	end
end)

rmActionBtn.MouseButton1Click:Connect(function()
	Net.getEvent("RequestAction"):FireServer("SUBMIT_JOB")
end)

-- ===== HUD REFRESH =====
local function refreshHUD()
	if not snapshot then
		return
	end
	cashValLbl.Text = formatNumber(snapshot.Cash)
	repValLbl.Text = formatNumber(snapshot.Reputation)
	jobsValLbl.Text = tostring(snapshot.JobsCompleted) .. " Jobs"
	ticketDot.Visible = (snapshot.PendingTicket ~= nil) or (snapshot.ActiveTicket ~= nil)
	refreshShopStock()

	if snapshot.ActiveTicket then
		activeBannerLbl.Text = "JOB: " .. snapshot.ActiveTicket.Title .. "  •  " .. snapshot.ActiveTicket.Address
		activeBannerLbl.TextColor3 = Color3.fromRGB(130, 232, 255)
	elseif snapshot.PendingTicket then
		local who = snapshot.PendingTicket.ClientName
		local where = if snapshot.PendingTicket.Source == "PHONE" then "Phone Call" else "Walk-In"
		activeBannerLbl.Text = string.format("NEW %s from %s!  [E] Desk or [J]", where, who)
		activeBannerLbl.TextColor3 = Color3.fromRGB(255, 230, 128)
	else
		activeBannerLbl.Text = "Dispatch Idle  •  [Tab] Unlock Cursor  •  [J] Ticket"
		activeBannerLbl.TextColor3 = Color3.fromRGB(205, 212, 240)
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
		activeBannerLbl.Text = string.format("JOB: %s  •  SLA: %ds  •  [Tab] Cursor", t.Title, remaining)
	else
		lastActiveId = nil
	end

	if currentSeat and currentSeat.Parent then
		local vel = currentSeat.AssemblyLinearVelocity
		local mph = math.floor(Vector3.new(vel.X, 0, vel.Z).Magnitude * 0.68)
		speedLbl.Text = tostring(mph) .. " MPH"
	end
end)

-- ===== KEYBINDS ([Tab] Cursor Unlock, [J] Ticket, [F] Exit Van, [Esc] Close) =====
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed or WorkZoomController.isActive() then
		return
	end
	local kc = input.KeyCode
	if kc == Enum.KeyCode.J then
		if modalDim.Visible then
			closeAllModals()
		else
			openModalByName("Ticket")
		end
	elseif kc == Enum.KeyCode.Tab then
		cursorUnlocked = not cursorUnlocked
		cursorUnlockBtn.Visible = cursorUnlocked or modalDim.Visible
		crosshair.Visible = settings.Crosshair and not cursorUnlocked and not modalDim.Visible
		showToast("info", if cursorUnlocked then "Cursor unlocked — click HUD buttons! ([Tab] to lock)" else "Cursor locked to First-Person.")
	elseif kc == Enum.KeyCode.Escape and modalDim.Visible then
		closeAllModals()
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
	openModalByName("Ticket")
end)

Net.getEvent("JobReport").OnClientEvent:Connect(function(report: Types.JobReport)
	openReportModal(report)
end)

-- Initialize detailed close-up zoom workstation controller!
WorkZoomController.init(gui, function(zoomActive: boolean)
	if zoomActive then
		closeAllModals()
	end
	topBar.Visible = not zoomActive
	activeBanner.Visible = not zoomActive
	leftBtn.Visible = not zoomActive
	rightStack.Visible = not zoomActive
	crosshair.Visible = (not zoomActive) and settings.Crosshair and not cursorUnlocked
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, not zoomActive)
	end)
end)

Net.getEvent("ClientReady"):FireServer()
print("[WiFi Service Simulator] Client v" .. Constants.VERSION .. " (Zoom-In Wiring + Stylized HUD) ready.")
