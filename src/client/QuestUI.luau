--!strict
-- Daily quests window: QUESTS button (bottom left, next to SLEDS) with a red
-- "!" when a reward is ready; the window lists today's quests with a progress
-- bar, the reward and CLAIM, plus the time until new quests. State comes from
-- the server (QuestState); claims are re-checked there.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Style = require(ReplicatedStorage.Shared.Kit.Style)
local RunUI = require(script.Parent.RunUI)

local player = Players.LocalPlayer
local C = Color3.fromRGB
local GREY = C(120, 128, 140)
local ROWS = 3

local QuestUI = {}

local function bold(parent: Instance, props: { [string]: any }, thickness: number?): TextLabel
	local l = Instance.new("TextLabel")
	l.TextColor3 = Color3.new(1, 1, 1)
	for k, v in props do
		(l :: any)[k] = v
	end
	l.BackgroundTransparency = 1
	l.Font = Style.Font
	l.TextScaled = true
	l.Parent = parent
	Style.bold(l, thickness)
	return l
end

local function timeLeft(resetAt: number): string
	local s = math.max(0, resetAt - os.time())
	local h = math.floor(s / 3600)
	local m = math.floor((s % 3600) / 60)
	return if h > 0 then string.format("New quests in %dh %dm", h, m) else string.format("New quests in %dm", m)
end

function QuestUI.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "QuestUI"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	local openBtn, badge = Style.iconButton(gui, { name = "QuestsButton", icon = "📜", label = "QUESTS", a = Color3.fromRGB(255, 150, 40), size = 66 })
	openBtn.AnchorPoint = Vector2.new(0, 1)
	openBtn.Position = UDim2.new(0, 96, 1, -16)

	local panel = Instance.new("Frame")
	panel.Name = "QuestPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(560, 116 + ROWS * 96)
	panel.Visible = false
	panel.ZIndex = 5
	panel.Parent = gui
	Style.panel(panel, C(255, 160, 40), C(200, 90, 20))
	Style.modal(panel)

	bold(panel, { Position = UDim2.fromOffset(20, 12), Size = UDim2.new(1, -100, 0, 44), Text = "DAILY QUESTS", TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 6 }, 3)
	local timer = bold(panel, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.new(1, -40, 0, 26),
		Text = "",
		TextColor3 = C(255, 240, 200),
		ZIndex = 6,
	}, 2)
	local close = Instance.new("TextButton")
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -14, 0, 12)
	close.Size = UDim2.fromOffset(46, 46)
	close.Text = ""
	close.ZIndex = 6
	close.Parent = panel
	Style.button(close, Style.Colors.Red)
	bold(close, { Size = UDim2.fromScale(1, 1), Text = "X", ZIndex = 7 }, 2)
	close.Activated:Connect(function()
		Style.setOpen(panel, false)
	end)
	openBtn.Activated:Connect(function()
		if panel.Visible then
			Style.setOpen(panel, false)
		else
			panel.Visible = true
		end
	end)

	type Row = { frame: Frame, text: TextLabel, fill: Frame, count: TextLabel, reward: TextLabel, btn: TextButton, btnLabel: TextLabel }
	local rows: { Row } = {}
	for i = 1, ROWS do
		local f = Instance.new("Frame")
		f.Position = UDim2.fromOffset(16, 66 + (i - 1) * 96)
		f.Size = UDim2.new(1, -32, 0, 86)
		f.ZIndex = 6
		f.Parent = panel
		Style.panel(f, C(52, 118, 230), C(28, 56, 140))
		local text = bold(f, { Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -170, 0, 30), Text = "", TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 7 }, 2)
		local bar = Instance.new("Frame")
		bar.Position = UDim2.fromOffset(12, 46)
		bar.Size = UDim2.new(1, -170, 0, 26)
		bar.ZIndex = 7
		bar.Parent = f
		Style.panel(bar, C(30, 40, 70))
		local fill = Instance.new("Frame")
		fill.Position = UDim2.fromOffset(4, 4)
		fill.Size = UDim2.new(0, 0, 1, -8)
		fill.BackgroundColor3 = C(110, 230, 110)
		fill.BorderSizePixel = 0
		fill.ZIndex = 8
		fill.Parent = bar
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 5)
		corner.Parent = fill
		local count = bold(bar, { Size = UDim2.fromScale(1, 1), Text = "", ZIndex = 9 }, 2)
		local reward = bold(f, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -12, 0, 6),
			Size = UDim2.fromOffset(140, 28),
			Text = "",
			TextColor3 = C(255, 222, 70),
			ZIndex = 7,
		}, 2)
		local btn = Instance.new("TextButton")
		btn.AnchorPoint = Vector2.new(1, 1)
		btn.Position = UDim2.new(1, -12, 1, -8)
		btn.Size = UDim2.fromOffset(140, 42)
		btn.Text = ""
		btn.ZIndex = 7
		btn.Parent = f
		Style.button(btn, Style.Colors.Green)
		local btnLabel = bold(btn, { Position = UDim2.fromOffset(6, 6), Size = UDim2.new(1, -12, 1, -12), Text = "", ZIndex = 8 }, 2)
		btn.Activated:Connect(function()
			Net.event("Quests"):FireServer("Claim", i)
		end)
		table.insert(rows, { frame = f, text = text, fill = fill, count = count, reward = reward, btn = btn, btnLabel = btnLabel })
	end

	local resetAt = 0
	local lastReady = 0
	Net.event("QuestState").OnClientEvent:Connect(function(state: any)
		resetAt = state.resetAt or 0
		local ready = 0
		for i, r in rows do
			local q = state.list[i]
			r.frame.Visible = q ~= nil
			if not q then
				continue
			end
			r.text.Text = q.text
			local f = math.clamp(q.progress / q.goal, 0, 1)
			r.fill.Size = UDim2.new(f, -8 * f, 1, -8)
			r.count.Text = string.format("%d / %d", q.progress, q.goal)
			r.reward.Text = "+" .. q.reward
			if q.claimed then
				r.btnLabel.Text = "DONE"
				Style.setButtonColor(r.btn, GREY)
			elseif q.progress >= q.goal then
				r.btnLabel.Text = "CLAIM"
				Style.setButtonColor(r.btn, Style.Colors.Green)
				ready += 1
			else
				r.btnLabel.Text = "..."
				Style.setButtonColor(r.btn, GREY)
			end
		end
		badge.Visible = ready > 0
		if ready > lastReady then
			RunUI.play("Coin", 0.4) -- a quest just finished
		end
		lastReady = ready
		timer.Text = timeLeft(resetAt)
	end)
	Net.event("QuestState"):FireServer() -- ask for the current state now that the UI exists

	task.spawn(function()
		while true do
			task.wait(30)
			if resetAt > 0 then
				timer.Text = timeLeft(resetAt)
			end
		end
	end)

	local function onState()
		local state = player:GetAttribute("RunState")
		local running = state == "Sledding" or state == "Flying"
		openBtn.Visible = not running
		if running and panel.Visible then
			Style.setOpen(panel, false)
		end
	end
	player:GetAttributeChangedSignal("RunState"):Connect(onState)
	onState()
end

return QuestUI
