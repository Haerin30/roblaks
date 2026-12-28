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
local DialogueController = require(script.DialogueController)

local snapshot: Types.CompanySnapshot? = nil
local currentSeat: VehicleSeat? = nil
local cursorUnlocked = false

local settings = {
	Music = true,
	SFX = true,
	FirstPerson = true,
	Crosshair = true,
}

-- ===== SIMPLE TRANSPARENT GLASS THEME =====
local FONT_TITLE = Enum.Font.GothamBold
local FONT_MED = Enum.Font.GothamSemibold
local FONT_BODY = Enum.Font.GothamMedium

local COL_GLASS = Color3.fromRGB(16, 19, 26)
local COL_GLASS_ROW = Color3.fromRGB(26, 30, 42)
local COL_BORDER = Color3.fromRGB(255, 255, 255)
local COL_TEXT = Color3.fromRGB(242, 245, 250)
local COL_MUTED = Color3.fromRGB(178, 188, 204)
local COL_TOGGLE_OFF = Color3.fromRGB(235, 104, 118)
local COL_TOGGLE_ON = Color3.fromRGB(82, 224, 158)

-- ===== HELPERS =====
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

local function addStroke(inst: GuiObject, color: Color3, thickness: number, transparency: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

local function makeText(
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
	lbl.Font = font or FONT_MED
	lbl.TextXAlignment = xAlign or Enum.TextXAlignment.Left
	lbl.TextYAlignment = Enum.TextYAlignment.Center
	lbl.Parent = parent
	return lbl
end

-- Simple translucent top stat pill (same layout & position!)
local function makeTopPill(
	parent: Instance,
	xPos: number,
	accentColor: Color3,
	iconGlyph: string,
	initialText: string,
	onPlusClick: () -> ()
): TextLabel
	local pill = Instance.new("Frame")
	pill.Size = UDim2.fromOffset(176, 42)
	pill.Position = UDim2.fromOffset(xPos, 0)
	pill.BackgroundColor3 = COL_GLASS
	pill.BackgroundTransparency = 0.42
	pill.Parent = parent
	addCorner(pill, 21)
	addStroke(pill, COL_BORDER, 1.2, 0.76)

	-- Clean tinted circular icon badge on left
	local badge = Instance.new("Frame")
	badge.Size = UDim2.fromOffset(28, 28)
	badge.Position = UDim2.fromOffset(7, 7)
	badge.BackgroundColor3 = accentColor
	badge.BackgroundTransparency = 0.22
	badge.Parent = pill
	addCorner(badge, 14)
	makeText(badge, UDim2.fromScale(1, 1), UDim2.new(), iconGlyph, 14, Color3.new(1, 1, 1), FONT_TITLE, Enum.TextXAlignment.Center)

	-- Center clean value readout
	local valLbl = makeText(pill, UDim2.new(1, -72, 1, 0), UDim2.fromOffset(40, 0), initialText, 15, COL_TEXT, FONT_TITLE, Enum.TextXAlignment.Center)

	-- Subtle translucent "+" button on right
	local plusBtn = Instance.new("TextButton")
	plusBtn.Size = UDim2.fromOffset(26, 26)
	plusBtn.AnchorPoint = Vector2.new(1, 0.5)
	plusBtn.Position = UDim2.new(1, -8, 0.5, 0)
	plusBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	plusBtn.BackgroundTransparency = 0.86
	plusBtn.Text = "+"
	plusBtn.TextSize = 18
	plusBtn.Font = FONT_TITLE
	plusBtn.TextColor3 = COL_TEXT
	plusBtn.AutoButtonColor = false
	plusBtn.Parent = pill
	addCorner(plusBtn, 13)
	addStroke(plusBtn, COL_BORDER, 1.0, 0.72)

	plusBtn.MouseEnter:Connect(function()
		TweenService:Create(plusBtn, TweenInfo.new(0.12), { BackgroundTransparency = 0.68 }):Play()
	end)
	plusBtn.MouseLeave:Connect(function()
		TweenService:Create(plusBtn, TweenInfo.new(0.12), { BackgroundTransparency = 0.86 }):Play()
	end)
	plusBtn.MouseButton1Click:Connect(onPlusClick)

	return valLbl
end

-- Simple translucent circular icon button (same left & right positions!)
local function makeCircleIconButton(
	parent: Instance,
	pos: UDim2,
	accentColor: Color3,
	glyph: string,
	subLabel: string,
	onClick: () -> ()
): (TextButton, Frame)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(56, 56)
	btn.Position = pos
	btn.BackgroundColor3 = COL_GLASS
	btn.BackgroundTransparency = 0.42
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.Parent = parent
	addCorner(btn, 28)
	local ringStroke = addStroke(btn, accentColor, 1.5, 0.42)

	makeText(btn, UDim2.fromScale(1, 0.66), UDim2.fromOffset(0, 3), glyph, 19, COL_TEXT, FONT_TITLE, Enum.TextXAlignment.Center)
	makeText(btn, UDim2.new(1, 0, 0, 14), UDim2.new(0, 0, 1, -16), subLabel, 9, COL_MUTED, FONT_MED, Enum.TextXAlignment.Center)

	-- Subtle status indicator dot
	local dot = Instance.new("Frame")
	dot.Size = UDim2.fromOffset(11, 11)
	dot.Position = UDim2.new(1, -12, 0, 2)
	dot.BackgroundColor3 = Color3.fromRGB(82, 228, 154)
	dot.Visible = false
	dot.ZIndex = 4
	dot.Parent = btn
	addCorner(dot, 6)
	addStroke(dot, COL_GLASS, 1.6, 0)

	btn.MouseEnter:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundTransparency = 0.24 }):Play()
		TweenService:Create(ringStroke, TweenInfo.new(0.12), { Transparency = 0.08 }):Play()
	end)
	btn.MouseLeave:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundTransparency = 0.42 }):Play()
		TweenService:Create(ringStroke, TweenInfo.new(0.12), { Transparency = 0.42 }):Play()
	end)
	btn.MouseButton1Click:Connect(onClick)

	return btn, dot
end

-- Simple translucent frosted-glass modal builder
local function createGlassModal(parent: Instance, titleText: string, w: number, h: number, onClose: () -> ()): (Frame, Frame, TextLabel)
	local card = Instance.new("Frame")
	card.Name = titleText .. "Modal"
	card.Size = UDim2.fromOffset(w, h)
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.BackgroundColor3 = COL_GLASS
	card.BackgroundTransparency = 0.20
	card.Visible = false
	card.ZIndex = 12
	card.Parent = parent
	addCorner(card, 16)
	addStroke(card, COL_BORDER, 1.2, 0.74)

	-- Clean top header bar + subtle hairline divider
	local titleLbl = makeText(card, UDim2.new(1, -76, 0, 44), UDim2.fromOffset(20, 6), titleText, 20, COL_TEXT, FONT_TITLE, Enum.TextXAlignment.Left)
	titleLbl.ZIndex = 14

	local div = Instance.new("Frame")
	div.Size = UDim2.new(1, -32, 0, 1)
	div.Position = UDim2.fromOffset(16, 52)
	div.BackgroundColor3 = COL_BORDER
	div.BackgroundTransparency = 0.86
	div.BorderSizePixel = 0
	div.ZIndex = 14
	div.Parent = card

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(32, 32)
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.new(1, -14, 0, 12)
	closeBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	closeBtn.BackgroundTransparency = 0.88
	closeBtn.Text = "×"
	closeBtn.TextSize = 22
	closeBtn.Font = FONT_TITLE
	closeBtn.TextColor3 = COL_TEXT
	closeBtn.Modal = true
	closeBtn.AutoButtonColor = false
	closeBtn.ZIndex = 15
	closeBtn.Parent = card
	addCorner(closeBtn, 16)
	addStroke(closeBtn, COL_BORDER, 1.0, 0.78)
	closeBtn.MouseEnter:Connect(function()
		TweenService:Create(closeBtn, TweenInfo.new(0.1), { BackgroundColor3 = COL_TOGGLE_OFF, BackgroundTransparency = 0.25 }):Play()
	end)
	closeBtn.MouseLeave:Connect(function()
		TweenService:Create(closeBtn, TweenInfo.new(0.1), { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.88 }):Play()
	end)
	closeBtn.MouseButton1Click:Connect(onClose)

	-- Body container below divider
	local body = Instance.new("Frame")
	body.Size = UDim2.new(1, 0, 1, -56)
	body.Position = UDim2.fromOffset(0, 56)
	body.BackgroundTransparency = 1
	body.ZIndex = 13
	body.Parent = card

	return card, body, titleLbl
end

local function makeSimpleActionBtn(parent: Instance, size: UDim2, pos: UDim2, text: string, accentCol: Color3): TextButton
	local btn = Instance.new("TextButton")
	btn.Size = size
	btn.Position = pos
	btn.BackgroundColor3 = accentCol
	btn.BackgroundTransparency = 0.22
	btn.Text = text
	btn.TextSize = 14
	btn.Font = FONT_TITLE
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Modal = true
	btn.AutoButtonColor = false
	btn.ZIndex = 15
	btn.Parent = parent
	addCorner(btn, 10)
	addStroke(btn, accentCol, 1.2, 0.35)
	btn.MouseEnter:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.1), { BackgroundTransparency = 0.08 }):Play()
	end)
	btn.MouseLeave:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.1), { BackgroundTransparency = 0.22 }):Play()
	end)
	return btn
end

-- ===== ROOT SCREENGUI =====
local gui = Instance.new("ScreenGui")
gui.Name = "WifiSimHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

-- Minimal first-person crosshair dot
local crosshair = Instance.new("Frame")
crosshair.Name = "Crosshair"
crosshair.Size = UDim2.fromOffset(5, 5)
crosshair.AnchorPoint = Vector2.new(0.5, 0.5)
crosshair.Position = UDim2.fromScale(0.5, 0.5)
crosshair.BackgroundColor3 = Color3.new(1, 1, 1)
crosshair.BackgroundTransparency = 0.25
crosshair.BorderSizePixel = 0
crosshair.Parent = gui
addCorner(crosshair, 5)
addStroke(crosshair, Color3.new(0, 0, 0), 1.0, 0.55)

-- Invisible cursor-unlock button toggled by [Tab]
local cursorUnlockBtn = Instance.new("TextButton")
cursorUnlockBtn.Size = UDim2.fromOffset(1, 1)
cursorUnlockBtn.Position = UDim2.fromOffset(-10, -10)
cursorUnlockBtn.BackgroundTransparency = 1
cursorUnlockBtn.Text = ""
cursorUnlockBtn.Modal = true
cursorUnlockBtn.Visible = false
cursorUnlockBtn.Parent = gui

-- ===== TOP-CENTER 3 TRANSPARENT STAT PILLS (Same exact positioning!) =====
local topBar = Instance.new("Frame")
topBar.Name = "TopStatPills"
topBar.Size = UDim2.fromOffset(556, 46)
topBar.AnchorPoint = Vector2.new(0.5, 0)
topBar.Position = UDim2.new(0.5, 0, 0, 14)
topBar.BackgroundTransparency = 1
topBar.Parent = gui

local openModalByName: (string) -> ()

local cashValLbl = makeTopPill(topBar, 0, Color3.fromRGB(242, 184, 54), "$", "300", function()
	openModalByName("Shop")
end)
local repValLbl = makeTopPill(topBar, 190, Color3.fromRGB(78, 178, 245), "★", "0", function()
	openModalByName("Stats")
end)
local jobsValLbl = makeTopPill(topBar, 380, Color3.fromRGB(72, 206, 134), "✓", "0 Jobs", function()
	openModalByName("Ticket")
end)

-- Minimal translucent Active Ticket / SLA sub-pill below the 3 top pills
local activeBanner = Instance.new("Frame")
activeBanner.Size = UDim2.fromOffset(390, 28)
activeBanner.AnchorPoint = Vector2.new(0.5, 0)
activeBanner.Position = UDim2.new(0.5, 0, 0, 64)
activeBanner.BackgroundColor3 = COL_GLASS
activeBanner.BackgroundTransparency = 0.48
activeBanner.Parent = gui
addCorner(activeBanner, 14)
addStroke(activeBanner, COL_BORDER, 1.0, 0.82)
local activeBannerLbl = makeText(activeBanner, UDim2.new(1, -24, 1, 0), UDim2.fromOffset(12, 0), "Waiting for client call...  •  [LCtrl] Cursor  •  [J] Jobs", 12, Color3.fromRGB(228, 234, 244), FONT_BODY, Enum.TextXAlignment.Center)

-- ===== LEFT-EDGE CIRCULAR BUTTON (Same position!) =====
local leftBtn, ticketDot = makeCircleIconButton(
	gui,
	UDim2.new(0, 18, 0.5, -28),
	Color3.fromRGB(92, 224, 132),
	"☎",
	"JOBS",
	function()
		openModalByName("Ticket")
	end
)

-- ===== RIGHT-EDGE VERTICAL STACK OF 5 CIRCULAR BUTTONS (Same positions!) =====
local rightStack = Instance.new("Frame")
rightStack.Name = "RightButtons"
rightStack.Size = UDim2.fromOffset(60, 344)
rightStack.AnchorPoint = Vector2.new(1, 0.5)
rightStack.Position = UDim2.new(1, -18, 0.5, 0)
rightStack.BackgroundTransparency = 1
rightStack.Parent = gui

makeCircleIconButton(rightStack, UDim2.fromOffset(0, 0), Color3.fromRGB(238, 102, 118), "🛒", "SHOP", function()
	openModalByName("Shop")
end)
makeCircleIconButton(rightStack, UDim2.fromOffset(0, 70), Color3.fromRGB(168, 132, 248), "⚙", "SET", function()
	openModalByName("Settings")
end)
makeCircleIconButton(rightStack, UDim2.fromOffset(0, 140), Color3.fromRGB(88, 186, 248), "🚐", "VAN", function()
	openModalByName("Van")
end)
makeCircleIconButton(rightStack, UDim2.fromOffset(0, 210), Color3.fromRGB(242, 174, 72), "📊", "STAT", function()
	openModalByName("Stats")
end)
makeCircleIconButton(rightStack, UDim2.fromOffset(0, 280), Color3.fromRGB(236, 118, 186), "?", "HELP", function()
	openModalByName("Help")
end)

-- ===== DRIVING HUD BAR (Minimal translucent capsule above native Roblox hotbar) =====
local driveBar = Instance.new("Frame")
driveBar.Name = "DrivingHUD"
driveBar.Size = UDim2.fromOffset(404, 46)
driveBar.AnchorPoint = Vector2.new(0.5, 1)
driveBar.Position = UDim2.new(0.5, 0, 1, -96)
driveBar.BackgroundColor3 = COL_GLASS
driveBar.BackgroundTransparency = 0.36
driveBar.Visible = false
driveBar.Parent = gui
addCorner(driveBar, 23)
addStroke(driveBar, COL_BORDER, 1.2, 0.74)

local speedLbl = makeText(driveBar, UDim2.fromOffset(110, 46), UDim2.fromOffset(18, 0), "0 MPH", 18, Color3.fromRGB(130, 224, 255), FONT_TITLE, Enum.TextXAlignment.Left)
makeText(driveBar, UDim2.fromOffset(124, 46), UDim2.fromOffset(128, 0), "WASD Drive", 13, COL_MUTED, FONT_BODY, Enum.TextXAlignment.Center)
local exitVanBtn = makeSimpleActionBtn(driveBar, UDim2.fromOffset(132, 32), UDim2.fromOffset(262, 7), "EXIT [F/Space]", Color3.fromRGB(224, 82, 96))
exitVanBtn.TextSize = 12
exitVanBtn.Modal = false
exitVanBtn.MouseButton1Click:Connect(function()
	Net.getEvent("RequestAction"):FireServer("EXIT_VAN")
end)

-- ===== NOTIFICATION TOAST (Minimal frosted capsule) =====
local toastFrame = Instance.new("Frame")
toastFrame.Size = UDim2.fromOffset(460, 36)
toastFrame.AnchorPoint = Vector2.new(0.5, 1)
toastFrame.Position = UDim2.new(0.5, 0, 1, -96)
toastFrame.BackgroundColor3 = COL_GLASS
toastFrame.BackgroundTransparency = 0.30
toastFrame.Visible = false
toastFrame.Parent = gui
addCorner(toastFrame, 18)
local toastStroke = addStroke(toastFrame, COL_BORDER, 1.2, 0.68)
local toastLbl = makeText(toastFrame, UDim2.new(1, -28, 1, 0), UDim2.fromOffset(14, 0), "", 13, COL_TEXT, FONT_MED, Enum.TextXAlignment.Center)

local toastToken = 0
local function showToast(kind: string, text: string)
	toastToken += 1
	local myToken = toastToken
	toastLbl.Text = text
	if kind == "success" then
		toastStroke.Color = Color3.fromRGB(88, 226, 152)
		toastStroke.Transparency = 0.35
		toastLbl.TextColor3 = Color3.fromRGB(205, 252, 224)
	elseif kind == "warn" then
		toastStroke.Color = Color3.fromRGB(246, 188, 72)
		toastStroke.Transparency = 0.35
		toastLbl.TextColor3 = Color3.fromRGB(255, 236, 182)
	else
		toastStroke.Color = Color3.fromRGB(110, 198, 255)
		toastStroke.Transparency = 0.45
		toastLbl.TextColor3 = COL_TEXT
	end
	toastFrame.Position = if DialogueController.isActive()
		then UDim2.new(0.5, 0, 0, 100)
		elseif currentSeat then UDim2.new(0.5, 0, 1, -152)
		else UDim2.new(0.5, 0, 1, -96)
	toastFrame.Visible = true
	task.delay(3.8, function()
		if toastToken == myToken then
			toastFrame.Visible = false
		end
	end)
end

-- ===== MODAL BACKDROP =====
local modalDim = Instance.new("Frame")
modalDim.Name = "ModalBackdrop"
modalDim.Size = UDim2.fromScale(1, 1)
modalDim.BackgroundColor3 = Color3.fromRGB(8, 10, 16)
modalDim.BackgroundTransparency = 0.58
modalDim.Visible = false
modalDim.ZIndex = 10
modalDim.Parent = gui

local allModals: { [string]: Frame } = {}

-- Central cursor lock/free + auto-hide controller
local function syncCursorState()
	local zoomActive = WorkZoomController.isActive()
	local chatActive = DialogueController.isActive()
	local free = cursorUnlocked or modalDim.Visible or zoomActive or chatActive
	cursorUnlockBtn.Visible = free
	UserInputService.MouseIconEnabled = free or (not settings.FirstPerson)
	crosshair.Visible = settings.Crosshair and not free
end

local function closeAllModals()
	for _, m in pairs(allModals) do
		m.Visible = false
	end
	modalDim.Visible = false
	syncCursorState()
end

-- ===== 1. SETTINGS MODAL =====
local settingsOuter, settingsBody = createGlassModal(modalDim, "Settings", 420, 320, closeAllModals)
allModals.Settings = settingsOuter

local function addSettingsToggleRow(rowIndex: number, labelText: string, initialVal: boolean, onToggle: (boolean) -> ())
	local y = 14 + (rowIndex - 1) * 60
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -32, 0, 50)
	row.Position = UDim2.fromOffset(16, y)
	row.BackgroundColor3 = COL_GLASS_ROW
	row.BackgroundTransparency = 0.48
	row.ZIndex = 14
	row.Parent = settingsBody
	addCorner(row, 12)
	addStroke(row, COL_BORDER, 1.0, 0.84)

	makeText(row, UDim2.new(1, -100, 1, 0), UDim2.fromOffset(16, 0), labelText, 15, COL_TEXT, FONT_MED, Enum.TextXAlignment.Left)

	local track = Instance.new("TextButton")
	track.Size = UDim2.fromOffset(54, 26)
	track.AnchorPoint = Vector2.new(1, 0.5)
	track.Position = UDim2.new(1, -14, 0.5, 0)
	track.BackgroundColor3 = Color3.fromRGB(12, 14, 20)
	track.BackgroundTransparency = 0.30
	track.Text = ""
	track.Modal = true
	track.AutoButtonColor = false
	track.ZIndex = 15
	track.Parent = row
	addCorner(track, 13)
	addStroke(track, COL_BORDER, 1.0, 0.78)

	local knob = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(18, 18)
	knob.AnchorPoint = Vector2.new(0, 0.5)
	knob.Position = if initialVal then UDim2.new(1, -22, 0.5, 0) else UDim2.new(0, 4, 0.5, 0)
	knob.BackgroundColor3 = if initialVal then COL_TOGGLE_ON else COL_TOGGLE_OFF
	knob.ZIndex = 16
	knob.Parent = track
	addCorner(knob, 9)

	local stateVal = initialVal
	track.MouseButton1Click:Connect(function()
		stateVal = not stateVal
		TweenService:Create(knob, TweenInfo.new(0.16, Enum.EasingStyle.Quad), {
			Position = if stateVal then UDim2.new(1, -22, 0.5, 0) else UDim2.new(0, 4, 0.5, 0),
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
	syncCursorState()
	showToast("info", if v then "Camera: First-Person Lock" else "Camera: Free / 3rd Person")
end)
addSettingsToggleRow(4, "Crosshair", settings.Crosshair, function(v)
	settings.Crosshair = v
	syncCursorState()
end)

-- ===== 2. TICKET DISPATCH MODAL =====
local ticketOuter, ticketBody = createGlassModal(modalDim, "Dispatch", 468, 344, closeAllModals)
allModals.Ticket = ticketOuter

local tmBadge = makeText(ticketBody, UDim2.new(1, -32, 0, 18), UDim2.fromOffset(16, 10), "INCOMING TICKET", 11, Color3.fromRGB(115, 206, 255), FONT_TITLE, Enum.TextXAlignment.Left)
local tmTitle = makeText(ticketBody, UDim2.new(1, -32, 0, 26), UDim2.fromOffset(16, 28), "Ticket Title", 18, COL_TEXT, FONT_TITLE, Enum.TextXAlignment.Left)
local tmMeta = makeText(ticketBody, UDim2.new(1, -32, 0, 18), UDim2.fromOffset(16, 56), "Client • Address", 12, COL_MUTED, FONT_BODY, Enum.TextXAlignment.Left)

local tmSummaryBox = Instance.new("Frame")
tmSummaryBox.Size = UDim2.new(1, -32, 0, 118)
tmSummaryBox.Position = UDim2.fromOffset(16, 82)
tmSummaryBox.BackgroundColor3 = COL_GLASS_ROW
tmSummaryBox.BackgroundTransparency = 0.48
tmSummaryBox.ZIndex = 14
tmSummaryBox.Parent = ticketBody
addCorner(tmSummaryBox, 12)
addStroke(tmSummaryBox, COL_BORDER, 1.0, 0.85)

local tmSummary = makeText(tmSummaryBox, UDim2.new(1, -24, 0, 52), UDim2.fromOffset(12, 8), "", 13, COL_TEXT, FONT_BODY, Enum.TextXAlignment.Left)
tmSummary.TextWrapped = true
tmSummary.TextYAlignment = Enum.TextYAlignment.Top
local tmReq = makeText(tmSummaryBox, UDim2.new(1, -24, 0, 52), UDim2.fromOffset(12, 62), "", 12, Color3.fromRGB(248, 218, 128), FONT_BODY, Enum.TextXAlignment.Left)
tmReq.TextWrapped = true
tmReq.TextYAlignment = Enum.TextYAlignment.Top

local tmPay = makeText(ticketBody, UDim2.new(1, -32, 0, 22), UDim2.fromOffset(16, 208), "", 13, Color3.fromRGB(108, 232, 158), FONT_TITLE, Enum.TextXAlignment.Left)
local tmPrimaryBtn = makeSimpleActionBtn(ticketBody, UDim2.fromOffset(204, 38), UDim2.fromOffset(16, 238), "ACCEPT TICKET", Color3.fromRGB(52, 182, 108))
local tmSecondaryBtn = makeSimpleActionBtn(ticketBody, UDim2.fromOffset(160, 38), UDim2.fromOffset(232, 238), "ABANDON (-8)", Color3.fromRGB(214, 78, 92))

-- ===== 3. DIAGNOSTIC REPORT MODAL =====
local reportOuter, reportBody, reportTitleLbl = createGlassModal(modalDim, "Diagnostics", 510, 468, closeAllModals)
allModals.Report = reportOuter

local rmScore = makeText(reportBody, UDim2.new(1, -32, 0, 28), UDim2.fromOffset(16, 10), "100% — GOOD SERVICE", 20, Color3.fromRGB(98, 236, 154), FONT_TITLE, Enum.TextXAlignment.Left)
local rmBox = Instance.new("Frame")
rmBox.Size = UDim2.new(1, -32, 0, 268)
rmBox.Position = UDim2.fromOffset(16, 46)
rmBox.BackgroundColor3 = COL_GLASS_ROW
rmBox.BackgroundTransparency = 0.48
rmBox.ZIndex = 14
rmBox.Parent = reportBody
addCorner(rmBox, 12)
addStroke(rmBox, COL_BORDER, 1.0, 0.85)
local rmList = makeText(rmBox, UDim2.new(1, -20, 1, -16), UDim2.fromOffset(10, 8), "", 12, COL_TEXT, Enum.Font.Code, Enum.TextXAlignment.Left)
rmList.TextWrapped = true
rmList.TextYAlignment = Enum.TextYAlignment.Top

local rmSummary = makeText(reportBody, UDim2.new(1, -32, 0, 26), UDim2.fromOffset(16, 322), "", 14, Color3.fromRGB(248, 218, 128), FONT_TITLE, Enum.TextXAlignment.Left)
local rmActionBtn = makeSimpleActionBtn(reportBody, UDim2.fromOffset(196, 38), UDim2.fromOffset(16, 356), "SUBMIT JOB", Color3.fromRGB(52, 182, 108))

-- ===== 4. SUPPLY SHOP MODAL =====
local shopOuter, shopBody = createGlassModal(modalDim, "Supply Shop", 456, 382, closeAllModals)
allModals.Shop = shopOuter

local shopStockLabels: { [string]: TextLabel } = {}
for idx, itemId in ipairs(Items.Order) do
	local def = Items.Defs[itemId]
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -32, 0, 54)
	row.Position = UDim2.fromOffset(16, 12 + (idx - 1) * 62)
	row.BackgroundColor3 = COL_GLASS_ROW
	row.BackgroundTransparency = 0.48
	row.ZIndex = 14
	row.Parent = shopBody
	addCorner(row, 12)
	addStroke(row, COL_BORDER, 1.0, 0.85)

	local swatch = Instance.new("Frame")
	swatch.Size = UDim2.fromOffset(26, 26)
	swatch.Position = UDim2.fromOffset(12, 14)
	swatch.BackgroundColor3 = def.Color
	swatch.ZIndex = 15
	swatch.Parent = row
	addCorner(swatch, 7)

	makeText(row, UDim2.fromOffset(180, 22), UDim2.fromOffset(48, 7), def.ShortName, 14, COL_TEXT, FONT_TITLE, Enum.TextXAlignment.Left)
	local stkLbl = makeText(row, UDim2.fromOffset(180, 18), UDim2.fromOffset(48, 28), "Branch Stock: 0", 12, COL_MUTED, FONT_BODY, Enum.TextXAlignment.Left)
	shopStockLabels[itemId] = stkLbl

	local buyBtn = makeSimpleActionBtn(row, UDim2.fromOffset(106, 34), UDim2.new(1, -118, 0.5, -17), "BUY $" .. def.Cost, Color3.fromRGB(52, 182, 108))
	buyBtn.TextSize = 13
	buyBtn.MouseButton1Click:Connect(function()
		Net.getEvent("RequestAction"):FireServer("BUY_ITEM", itemId)
	end)
end

-- ===== 5. INFO MODAL (Van, Stats, Help) =====
local infoOuter, infoBody, infoTitleLbl = createGlassModal(modalDim, "Status", 436, 290, closeAllModals)
allModals.Info = infoOuter
local infoBox = Instance.new("Frame")
infoBox.Size = UDim2.new(1, -32, 1, -28)
infoBox.Position = UDim2.fromOffset(16, 12)
infoBox.BackgroundColor3 = COL_GLASS_ROW
infoBox.BackgroundTransparency = 0.48
infoBox.ZIndex = 14
infoBox.Parent = infoBody
addCorner(infoBox, 12)
addStroke(infoBox, COL_BORDER, 1.0, 0.85)
local infoContentLbl = makeText(infoBox, UDim2.new(1, -24, 1, -20), UDim2.fromOffset(12, 10), "", 13, COL_TEXT, FONT_BODY, Enum.TextXAlignment.Left)
infoContentLbl.TextWrapped = true
infoContentLbl.TextYAlignment = Enum.TextYAlignment.Top

-- ===== MODAL OPENERS =====
local function showModalFrame(frame: Frame)
	if DialogueController.isActive() then
		DialogueController.close(true)
	end
	for _, m in pairs(allModals) do
		m.Visible = false
	end
	modalDim.Visible = true
	frame.Visible = true
	syncCursorState()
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
		local lad = if snapshot and snapshot.HasLadder then "Carried in Hotbar" elseif snapshot and snapshot.LadderPlaced then "Placed at Utility Pole" else "Stowed on Van Roof [G]"
		infoContentLbl.Text = string.format(
			"Basic Service Van (Lv.%d)\n\nCargo Rack: %d / %d items\nExtension Ladder: %s\n\nControls:\n• [E] Front Door — Drive Van (Watch for Jeepneys & Trikes!)\n• [F] or [Space] — Exit Van\n• [E] Rear Doors — Open / Close Cargo\n• [G] Roof Rack — Take / Stow Ladder",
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
			'Quick Tech Workflow:\n1. Answer Phone or Talk [E] to Walk-In Friend entering Office\n2. Grab Gear off Shelves [E] & Yellow Ladder off Van Roof [G]\n3. Drive down Maple St to Lot 2, Lot 4, or Lot 8\n4. Shout "Ayo! Tao po!" [E] at Client Gate so they open up!\n5. Place Ladder at Poste NAP-01/02/03 [E], Climb & Patch Fiber [R]\n6. Wire ONT, Power, WAN, PC LAN & TV LAN, then Submit [F]!\n\nTalk [E] to any Neighbor or buy Merienda speed boosts! [LCtrl] Cursor.'
		showModalFrame(infoOuter)
	end
end

local function openReportModal(report: Types.JobReport)
	reportTitleLbl.Text = if report.IsPreview then "Diagnostics" else "Job Complete"
	local col = Color3.fromRGB(98, 236, 154)
	if report.Rating == "PASS" then
		col = Color3.fromRGB(248, 218, 108)
	elseif report.Rating == "BAD" or report.Rating == "ABANDONED" then
		col = Color3.fromRGB(242, 104, 118)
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
		rmSummary.Text = string.format("Earned: $%s (Base $%s + Tip $%s)  |  Reputation: %+d", formatNumber(report.TotalCashDelta), formatNumber(report.BasePayout), formatNumber(report.TipBonus), report.RepDelta)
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
		local gateHint = if snapshot.GateUnlocked then snapshot.ActiveTicket.Address else ('Shout "Ayo!" @ ' .. snapshot.ActiveTicket.Address)
		activeBannerLbl.Text = "JOB: " .. snapshot.ActiveTicket.Title .. "  •  " .. gateHint
		activeBannerLbl.TextColor3 = Color3.fromRGB(130, 224, 255)
	elseif snapshot.PendingTicket then
		local who = snapshot.PendingTicket.ClientName
		local where = if snapshot.PendingTicket.Source == "PHONE" then "Phone Call" else "Walk-In"
		activeBannerLbl.Text = string.format("NEW %s from %s  •  [E] Desk or [J]", where, who)
		activeBannerLbl.TextColor3 = Color3.fromRGB(248, 224, 132)
	else
		activeBannerLbl.Text = "Dispatch Idle  •  [LCtrl] Cursor  •  [J] Jobs"
		activeBannerLbl.TextColor3 = COL_MUTED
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
		local stepHint = if snapshot.GateUnlocked then t.Address else ('Shout "Ayo!" @ ' .. t.Address)
		activeBannerLbl.Text = string.format("JOB: %s  •  %s  •  SLA: %ds", t.Title, stepHint, remaining)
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
	elseif kc == Enum.KeyCode.LeftControl or kc == Enum.KeyCode.Tab then
		cursorUnlocked = not cursorUnlocked
		syncCursorState()
		showToast("info", if cursorUnlocked then "Cursor freed — click HUD buttons ([LCtrl] to lock)" else "Cursor locked & hidden")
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

-- Initialize transparent frosted-glass NPC conversation UI
DialogueController.init(gui, function(chatActive: boolean)
	if chatActive and modalDim.Visible then
		for _, m in pairs(allModals) do
			m.Visible = false
		end
		modalDim.Visible = false
	end
	syncCursorState()
end)

-- Initialize detailed close-up zoom workstation controller
WorkZoomController.init(gui, function(zoomActive: boolean)
	if zoomActive then
		closeAllModals()
		DialogueController.close(true)
	end
	topBar.Visible = not zoomActive
	activeBanner.Visible = not zoomActive
	leftBtn.Visible = not zoomActive
	rightStack.Visible = not zoomActive
	syncCursorState()
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, not zoomActive)
	end)
end)

-- Start with cursor cleanly locked & hidden in first person
syncCursorState()

Net.getEvent("ClientReady"):FireServer()
print("[WiFi Service Simulator] Client v" .. Constants.VERSION .. " (Simple Translucent Glass HUD) ready.")
