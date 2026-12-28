--!strict
-- DialogueController: Sharp tactical smoked-glass NPC conversation UI (v0.2.1).
-- Matches the minimalist hairline glass aesthetic with amber hover accents & [1]–[4] hotkeys.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Net = require(Shared:WaitForChild("Net"))

local DialogueController = {}

local FONT_HDR = Enum.Font.Jura
local FONT_BODY = Enum.Font.GothamMedium

local COL_SMOKE = Color3.fromRGB(14, 18, 24)
local COL_GLASS = Color3.fromRGB(18, 24, 32)
local COL_GLASS_TOP = Color3.fromRGB(34, 46, 56)
local COL_BORDER = Color3.fromRGB(224, 232, 240)
local COL_AMBER = Color3.fromRGB(228, 152, 38)
local COL_AMBER_BG = Color3.fromRGB(98, 66, 20)
local COL_TEXT = Color3.fromRGB(238, 242, 246)
local COL_MUTED = Color3.fromRGB(148, 160, 174)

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

local function addHairline(inst: GuiObject, color: Color3, transparency: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = 1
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
	local choicesHeight = math.max(1, numChoices) * 35
	local totalHeight = 144 + choicesHeight
	card.Size = UDim2.fromOffset(564, totalHeight)
	choicesFolder.Size = UDim2.new(1, -36, 0, choicesHeight)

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
			task.wait(0.015)
		end
		if typeToken == myToken then
			speechBtn.MaxVisibleGraphemes = -1
		end
	end)

	for idx, ch in ipairs(node.Choices) do
		local isAction = ch.ServerAction ~= nil
		local baseBg = if isAction then COL_AMBER_BG else COL_SMOKE
		local baseBgT = if isAction then 0.54 else 0.62
		local baseStroke = if isAction then COL_AMBER else COL_BORDER
		local baseStrokeT = if isAction then 0.30 else 0.78

		local btn = Instance.new("TextButton")
		btn.Name = "Choice_" .. tostring(idx)
		btn.Size = UDim2.new(1, 0, 0, 30)
		btn.Position = UDim2.fromOffset(0, (idx - 1) * 35)
		btn.BackgroundColor3 = baseBg
		btn.BackgroundTransparency = baseBgT
		btn.BorderSizePixel = 0
		btn.Text = ""
		btn.Modal = true
		btn.AutoButtonColor = false
		btn.ZIndex = 19
		btn.Parent = choicesFolder
		local rowStroke = addHairline(btn, baseStroke, baseStrokeT)

		local accentBar = Instance.new("Frame")
		accentBar.Size = UDim2.new(0, 2, 1, 0)
		accentBar.BackgroundColor3 = COL_AMBER
		accentBar.BorderSizePixel = 0
		accentBar.Visible = isAction
		accentBar.ZIndex = 20
		accentBar.Parent = btn

		local keyBadge = Instance.new("TextLabel")
		keyBadge.Size = UDim2.fromOffset(20, 18)
		keyBadge.Position = UDim2.fromOffset(9, 6)
		keyBadge.BackgroundColor3 = COL_SMOKE
		keyBadge.BackgroundTransparency = 0.38
		keyBadge.BorderSizePixel = 0
		keyBadge.Text = tostring(idx)
		keyBadge.TextSize = 11
		keyBadge.Font = FONT_HDR
		keyBadge.TextColor3 = COL_AMBER
		keyBadge.ZIndex = 20
		keyBadge.Parent = btn
		addHairline(keyBadge, COL_AMBER, 0.38)

		local txt = Instance.new("TextLabel")
		txt.Size = UDim2.new(1, -46, 1, 0)
		txt.Position = UDim2.fromOffset(38, 0)
		txt.BackgroundTransparency = 1
		txt.Text = ch.Text
		txt.TextSize = 13
		txt.Font = FONT_BODY
		txt.TextColor3 = if isAction then Color3.fromRGB(255, 236, 198) else COL_TEXT
		txt.TextXAlignment = Enum.TextXAlignment.Left
		txt.TextTruncate = Enum.TextTruncate.AtEnd
		txt.ZIndex = 20
		txt.Parent = btn

		btn.MouseEnter:Connect(function()
			accentBar.Visible = true
			TweenService:Create(btn, TweenInfo.new(0.10), {
				BackgroundColor3 = COL_AMBER_BG,
				BackgroundTransparency = 0.36,
			}):Play()
			TweenService:Create(rowStroke, TweenInfo.new(0.10), { Color = COL_AMBER, Transparency = 0.14 }):Play()
		end)
		btn.MouseLeave:Connect(function()
			accentBar.Visible = isAction
			TweenService:Create(btn, TweenInfo.new(0.10), {
				BackgroundColor3 = baseBg,
				BackgroundTransparency = baseBgT,
			}):Play()
			TweenService:Create(rowStroke, TweenInfo.new(0.10), { Color = baseStroke, Transparency = baseStrokeT }):Play()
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
	card.Size = UDim2.fromOffset(564, 250)
	card.AnchorPoint = Vector2.new(0.5, 1)
	card.Position = UDim2.new(0.5, 0, 1, -92)
	card.BackgroundColor3 = COL_GLASS
	card.BackgroundTransparency = 0.30
	card.BorderSizePixel = 0
	card.Visible = false
	card.ZIndex = 18
	card.Parent = parentGui
	addHairline(card, COL_BORDER, 0.56)

	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, COL_GLASS_TOP),
		ColorSequenceKeypoint.new(0.5, COL_GLASS),
		ColorSequenceKeypoint.new(1, COL_SMOKE),
	})
	grad.Parent = card

	local leftAccent = Instance.new("Frame")
	leftAccent.Size = UDim2.new(0, 3, 1, 0)
	leftAccent.BackgroundColor3 = COL_AMBER
	leftAccent.BorderSizePixel = 0
	leftAccent.ZIndex = 19
	leftAccent.Parent = card

	roleLbl = Instance.new("TextLabel")
	roleLbl.Size = UDim2.new(1, -66, 0, 14)
	roleLbl.Position = UDim2.fromOffset(18, 9)
	roleLbl.BackgroundTransparency = 1
	roleLbl.Text = "COMMS // BARANGAY NEIGHBOR"
	roleLbl.TextSize = 10
	roleLbl.Font = FONT_HDR
	roleLbl.TextColor3 = COL_AMBER
	roleLbl.TextXAlignment = Enum.TextXAlignment.Left
	roleLbl.ZIndex = 19
	roleLbl.Parent = card

	speakerLbl = Instance.new("TextLabel")
	speakerLbl.Size = UDim2.new(1, -66, 0, 24)
	speakerLbl.Position = UDim2.fromOffset(18, 22)
	speakerLbl.BackgroundTransparency = 1
	speakerLbl.Text = "SPEAKER"
	speakerLbl.TextSize = 19
	speakerLbl.Font = FONT_HDR
	speakerLbl.TextColor3 = COL_TEXT
	speakerLbl.TextXAlignment = Enum.TextXAlignment.Left
	speakerLbl.ZIndex = 19
	speakerLbl.Parent = card

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(28, 28)
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.new(1, -12, 0, 11)
	closeBtn.BackgroundTransparency = 1
	closeBtn.Text = "×"
	closeBtn.TextSize = 24
	closeBtn.Font = FONT_BODY
	closeBtn.TextColor3 = COL_MUTED
	closeBtn.Modal = true
	closeBtn.AutoButtonColor = false
	closeBtn.ZIndex = 20
	closeBtn.Parent = card
	closeBtn.MouseEnter:Connect(function()
		closeBtn.TextColor3 = COL_TEXT
	end)
	closeBtn.MouseLeave:Connect(function()
		closeBtn.TextColor3 = COL_MUTED
	end)
	closeBtn.MouseButton1Click:Connect(function()
		DialogueController.close(true)
	end)

	local div = Instance.new("Frame")
	div.Size = UDim2.new(1, -36, 0, 1)
	div.Position = UDim2.fromOffset(18, 52)
	div.BackgroundColor3 = COL_BORDER
	div.BackgroundTransparency = 0.78
	div.BorderSizePixel = 0
	div.ZIndex = 19
	div.Parent = card

	speechBtn = Instance.new("TextButton")
	speechBtn.Size = UDim2.new(1, -36, 0, 72)
	speechBtn.Position = UDim2.fromOffset(18, 60)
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
	choicesFolder.Position = UDim2.fromOffset(18, 134)
	choicesFolder.Size = UDim2.new(1, -36, 0, 108)
	choicesFolder.BackgroundTransparency = 1
	choicesFolder.ZIndex = 19
	choicesFolder.Parent = card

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
		speakerLbl.Text = payload.SpeakerName:upper()
		roleLbl.Text = "COMMS // " .. payload.RoleTag:upper()
		active = true
		card.Visible = true
		if onStateChangedCb then
			onStateChangedCb(true)
		end
		renderNode(payload.StartNode)
	end)
end

return DialogueController
