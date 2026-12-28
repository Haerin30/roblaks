--!strict
-- DialogueController: Simple minimalist transparent frosted-glass NPC conversation UI.
-- Supports both mouse clicks (cursor unlocks automatically) and number hotkeys [1]–[4] + [Esc].

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))

local DialogueController = {}

local FONT_TITLE = Enum.Font.GothamBold
local FONT_MED = Enum.Font.GothamSemibold
local FONT_BODY = Enum.Font.GothamMedium

local COL_GLASS = Color3.fromRGB(16, 19, 26)
local COL_ROW = Color3.fromRGB(28, 34, 48)
local COL_BORDER = Color3.fromRGB(255, 255, 255)
local COL_TEXT = Color3.fromRGB(242, 245, 250)
local COL_ACCENT = Color3.fromRGB(118, 212, 255)
local COL_CLOSE_HOVER = Color3.fromRGB(235, 104, 118)

local active = false
local currentPayload: Types.DialoguePayload? = nil
local currentNode: Types.DialogueNode? = nil
local onStateChangedCb: ((boolean) -> ())? = nil
local typeToken = 0

local card: Frame
local speakerLbl: TextLabel
local roleLbl: TextLabel
local speechBtn: TextButton
local choicesFolder: Frame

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

function DialogueController.isActive(): boolean
	return active
end

function DialogueController.close(notifyServer: boolean?)
	if not active then
		return
	end
	active = false
	typeToken += 1
	currentPayload = nil
	currentNode = nil
	if card then
		card.Visible = false
	end
	if notifyServer then
		Net.getEvent("DialogueAction"):FireServer("CLOSE_DIALOGUE")
	end
	if onStateChangedCb then
		onStateChangedCb(false)
	end
end

local renderNode: (string) -> ()

local function selectChoice(choice: Types.DialogueChoice)
	if not active then
		return
	end

	-- If typewriter is still revealing, finish it only if player clicked text; choice clicks execute immediately!
	if choice.ServerAction then
		local actionId = choice.ServerAction
		active = false
		typeToken += 1
		currentPayload = nil
		currentNode = nil
		card.Visible = false
		if onStateChangedCb then
			onStateChangedCb(false)
		end
		Net.getEvent("DialogueAction"):FireServer(actionId)
		return
	end

	if choice.NextNode and currentPayload and currentPayload.Nodes[choice.NextNode] then
		renderNode(choice.NextNode)
		return
	end

	DialogueController.close(true)
end

renderNode = function(nodeId: string)
	if not currentPayload then
		return
	end
	local node = currentPayload.Nodes[nodeId]
	if not node then
		DialogueController.close(true)
		return
	end
	currentNode = node

	for _, child in ipairs(choicesFolder:GetChildren()) do
		child:Destroy()
	end

	local numChoices = #node.Choices
	local choicesHeight = math.max(1, numChoices) * 36
	local totalHeight = 136 + choicesHeight
	card.Size = UDim2.fromOffset(548, totalHeight)
	choicesFolder.Size = UDim2.new(1, -32, 0, choicesHeight)

	-- Smooth typewriter text reveal
	typeToken += 1
	local myToken = typeToken
	speechBtn.Text = node.Text
	speechBtn.MaxVisibleGraphemes = 0
	local totalLen = utf8.len(node.Text) or #node.Text
	task.spawn(function()
		local shown = 0
		while shown < totalLen and typeToken == myToken and active do
			shown = math.min(totalLen, shown + 3)
			speechBtn.MaxVisibleGraphemes = shown
			task.wait(0.016)
		end
		if typeToken == myToken then
			speechBtn.MaxVisibleGraphemes = -1
		end
	end)

	for idx, ch in ipairs(node.Choices) do
		local btn = Instance.new("TextButton")
		btn.Name = "Choice_" .. tostring(idx)
		btn.Size = UDim2.new(1, 0, 0, 31)
		btn.Position = UDim2.fromOffset(0, (idx - 1) * 36)
		btn.BackgroundColor3 = COL_ROW
		btn.BackgroundTransparency = 0.42
		btn.Text = ""
		btn.Modal = true
		btn.AutoButtonColor = false
		btn.ZIndex = 19
		btn.Parent = choicesFolder
		addCorner(btn, 9)
		local rowStroke = addStroke(btn, COL_BORDER, 1.0, 0.80)

		local keyBadge = Instance.new("TextLabel")
		keyBadge.Size = UDim2.fromOffset(22, 20)
		keyBadge.Position = UDim2.fromOffset(8, 5)
		keyBadge.BackgroundColor3 = COL_ACCENT
		keyBadge.BackgroundTransparency = 0.72
		keyBadge.Text = tostring(idx)
		keyBadge.TextSize = 11
		keyBadge.Font = FONT_TITLE
		keyBadge.TextColor3 = COL_ACCENT
		keyBadge.ZIndex = 20
		keyBadge.Parent = btn
		addCorner(keyBadge, 6)

		local txt = Instance.new("TextLabel")
		txt.Size = UDim2.new(1, -44, 1, 0)
		txt.Position = UDim2.fromOffset(38, 0)
		txt.BackgroundTransparency = 1
		txt.Text = ch.Text
		txt.TextSize = 13
		txt.Font = FONT_MED
		txt.TextColor3 = COL_TEXT
		txt.TextXAlignment = Enum.TextXAlignment.Left
		txt.TextTruncate = Enum.TextTruncate.AtEnd
		txt.ZIndex = 20
		txt.Parent = btn

		btn.MouseEnter:Connect(function()
			TweenService:Create(btn, TweenInfo.new(0.10), { BackgroundTransparency = 0.18 }):Play()
			TweenService:Create(rowStroke, TweenInfo.new(0.10), { Color = COL_ACCENT, Transparency = 0.35 }):Play()
		end)
		btn.MouseLeave:Connect(function()
			TweenService:Create(btn, TweenInfo.new(0.10), { BackgroundTransparency = 0.42 }):Play()
			TweenService:Create(rowStroke, TweenInfo.new(0.10), { Color = COL_BORDER, Transparency = 0.80 }):Play()
		end)
		btn.MouseButton1Click:Connect(function()
			selectChoice(ch)
		end)
	end
end

function DialogueController.init(parentGui: ScreenGui, onStateChanged: (boolean) -> ())
	onStateChangedCb = onStateChanged

	card = Instance.new("Frame")
	card.Name = "DialogueGlassCard"
	card.Size = UDim2.fromOffset(548, 244)
	card.AnchorPoint = Vector2.new(0.5, 1)
	card.Position = UDim2.new(0.5, 0, 1, -92)
	card.BackgroundColor3 = COL_GLASS
	card.BackgroundTransparency = 0.20
	card.Visible = false
	card.ZIndex = 18
	card.Parent = parentGui
	addCorner(card, 16)
	addStroke(card, COL_BORDER, 1.2, 0.72)

	speakerLbl = Instance.new("TextLabel")
	speakerLbl.Size = UDim2.fromOffset(250, 26)
	speakerLbl.Position = UDim2.fromOffset(18, 10)
	speakerLbl.BackgroundTransparency = 1
	speakerLbl.Text = "Speaker"
	speakerLbl.TextSize = 17
	speakerLbl.Font = FONT_TITLE
	speakerLbl.TextColor3 = COL_TEXT
	speakerLbl.TextXAlignment = Enum.TextXAlignment.Left
	speakerLbl.ZIndex = 19
	speakerLbl.Parent = card

	roleLbl = Instance.new("TextLabel")
	roleLbl.Size = UDim2.fromOffset(210, 22)
	roleLbl.AnchorPoint = Vector2.new(1, 0)
	roleLbl.Position = UDim2.new(1, -54, 0, 12)
	roleLbl.BackgroundTransparency = 1
	roleLbl.Text = "Barangay Neighbor"
	roleLbl.TextSize = 12
	roleLbl.Font = FONT_MED
	roleLbl.TextColor3 = COL_ACCENT
	roleLbl.TextXAlignment = Enum.TextXAlignment.Right
	roleLbl.ZIndex = 19
	roleLbl.Parent = card

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(28, 28)
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.new(1, -14, 0, 9)
	closeBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	closeBtn.BackgroundTransparency = 0.88
	closeBtn.Text = "×"
	closeBtn.TextSize = 20
	closeBtn.Font = FONT_TITLE
	closeBtn.TextColor3 = COL_TEXT
	closeBtn.Modal = true
	closeBtn.AutoButtonColor = false
	closeBtn.ZIndex = 20
	closeBtn.Parent = card
	addCorner(closeBtn, 14)
	addStroke(closeBtn, COL_BORDER, 1.0, 0.78)
	closeBtn.MouseEnter:Connect(function()
		TweenService:Create(closeBtn, TweenInfo.new(0.1), { BackgroundColor3 = COL_CLOSE_HOVER, BackgroundTransparency = 0.25 }):Play()
	end)
	closeBtn.MouseLeave:Connect(function()
		TweenService:Create(closeBtn, TweenInfo.new(0.1), { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.88 }):Play()
	end)
	closeBtn.MouseButton1Click:Connect(function()
		DialogueController.close(true)
	end)

	local div = Instance.new("Frame")
	div.Size = UDim2.new(1, -32, 0, 1)
	div.Position = UDim2.fromOffset(16, 44)
	div.BackgroundColor3 = COL_BORDER
	div.BackgroundTransparency = 0.86
	div.BorderSizePixel = 0
	div.ZIndex = 19
	div.Parent = card

	speechBtn = Instance.new("TextButton")
	speechBtn.Size = UDim2.new(1, -36, 0, 70)
	speechBtn.Position = UDim2.fromOffset(18, 52)
	speechBtn.BackgroundTransparency = 1
	speechBtn.Text = ""
	speechBtn.TextSize = 14
	speechBtn.Font = FONT_BODY
	speechBtn.TextColor3 = COL_TEXT
	speechBtn.TextWrapped = true
	speechBtn.TextXAlignment = Enum.TextXAlignment.Left
	speechBtn.TextYAlignment = Enum.TextYAlignment.Top
	speechBtn.AutoButtonColor = false
	speechBtn.Modal = true
	speechBtn.ZIndex = 19
	speechBtn.Parent = card
	speechBtn.MouseButton1Click:Connect(function()
		typeToken += 1
		speechBtn.MaxVisibleGraphemes = -1
	end)

	choicesFolder = Instance.new("Frame")
	choicesFolder.Position = UDim2.fromOffset(16, 126)
	choicesFolder.Size = UDim2.new(1, -32, 0, 108)
	choicesFolder.BackgroundTransparency = 1
	choicesFolder.ZIndex = 19
	choicesFolder.Parent = card

	-- Keyboard hotkeys [1]–[4] for quick dialogue choices & [Esc] to close
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not active then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			DialogueController.close(true)
			return
		end
		if gameProcessed or not currentNode then
			return
		end
		local choiceIdx: number? = nil
		if input.KeyCode == Enum.KeyCode.One then
			choiceIdx = 1
		elseif input.KeyCode == Enum.KeyCode.Two then
			choiceIdx = 2
		elseif input.KeyCode == Enum.KeyCode.Three then
			choiceIdx = 3
		elseif input.KeyCode == Enum.KeyCode.Four then
			choiceIdx = 4
		end
		if choiceIdx and currentNode.Choices[choiceIdx] then
			selectChoice(currentNode.Choices[choiceIdx])
		end
	end)

	Net.getEvent("OpenDialogue").OnClientEvent:Connect(function(payload: Types.DialoguePayload)
		currentPayload = payload
		speakerLbl.Text = payload.SpeakerName
		roleLbl.Text = payload.RoleTag
		active = true
		card.Visible = true
		if onStateChangedCb then
			onStateChangedCb(true)
		end
		renderNode(payload.StartNode)
	end)
end

return DialogueController
