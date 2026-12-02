--!strict
-- Goals: the zones are the long-term goal.
--   * NEXT GOAL bar (top centre, between runs): the next undiscovered zone,
--     your best vs its distance, and what it gives.
--   * MAP button + window: every zone with its distance and reward; reached
--     zones let you equip the trail they unlocked.
--   * NEW ZONE DISCOVERED card when the server reports a first visit.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Style = require(ReplicatedStorage.Shared.Kit.Style)
local RunUI = require(script.Parent.RunUI)

local player = Players.LocalPlayer
local C = Color3.fromRGB
local GREY = C(120, 128, 140)

local GoalsUI = {}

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

local function reached(): number
	return (player:GetAttribute("ZoneReached") :: number?) or 1
end

local function best(): number
	local ls = player:FindFirstChild("leaderstats")
	local b = ls and ls:FindFirstChild("Best") :: IntValue?
	return b and b.Value or 0
end

local function ownsTrail(id: string): boolean
	return table.find(string.split((player:GetAttribute("OwnedTrails") :: string?) or "", ","), id) ~= nil
end

function GoalsUI.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "GoalsUI"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 4
	gui.Parent = player:WaitForChild("PlayerGui")
	local hudScale = Instance.new("UIScale")
	hudScale.Scale = if Style.compact() then 0.7 else 1
	hudScale.Parent = gui

	------------------------------------------------------------ NEXT GOAL bar
	local bar = Instance.new("Frame")
	bar.Name = "GoalBar"
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 0, 0, 12)
	bar.Size = UDim2.fromOffset(470, 92)
	bar.Parent = gui
	Style.panel(bar, C(255, 170, 40), C(200, 100, 20))
	local goalTitle = bold(bar, { Position = UDim2.fromOffset(14, 6), Size = UDim2.new(1, -28, 0, 30), Text = "", ZIndex = 4 }, 3)
	local track = Instance.new("Frame")
	track.Position = UDim2.fromOffset(14, 40)
	track.Size = UDim2.new(1, -28, 0, 24)
	track.ZIndex = 4
	track.Parent = bar
	Style.panel(track, C(40, 50, 75))
	local fill = Instance.new("Frame")
	fill.Position = UDim2.fromOffset(4, 4)
	fill.Size = UDim2.new(0, 0, 1, -8)
	fill.BackgroundColor3 = C(110, 230, 110)
	fill.BorderSizePixel = 0
	fill.ZIndex = 5
	fill.Parent = track
	local fc = Instance.new("UICorner")
	fc.CornerRadius = UDim.new(0, 5)
	fc.Parent = fill
	local goalCount = bold(track, { Size = UDim2.fromScale(1, 1), Text = "", ZIndex = 6 }, 2)
	local goalReward = bold(bar, { Position = UDim2.fromOffset(14, 66), Size = UDim2.new(1, -28, 0, 22), Text = "", TextColor3 = C(255, 240, 160), ZIndex = 4 }, 2)

	local function refreshBar()
		local r = reached()
		local nextZone = Config.Zones[r + 1]
		if not nextZone then
			goalTitle.Text = "ALL ZONES DISCOVERED!"
			fill.Size = UDim2.new(1, -8, 1, -8)
			goalCount.Text = "Best " .. best() .. " m"
			goalReward.Text = "You reached the North Pole. Legend."
			return
		end
		goalTitle.Text = "NEXT GOAL: REACH " .. string.upper(nextZone.Name)
		local f = math.clamp(best() / nextZone.From, 0, 1)
		fill.Size = UDim2.new(f, -8 * f, 1, -8)
		goalCount.Text = string.format("%d / %d m", best(), nextZone.From)
		local trail = if nextZone.Trail then Config.trail(nextZone.Trail).Name .. " trail" else nil
		goalReward.Text = string.format("Reward: +%d coins", nextZone.Reward or 0) .. (if trail then ("  &  " .. trail) else "")
	end

	------------------------------------------------------------ MAP button + window
	local mapBtn, mapBadge = Style.iconButton(gui, { name = "MapButton", icon = "🗺️", label = "MAP", a = C(70, 190, 120), size = 66 })
	mapBtn.AnchorPoint = Vector2.new(0, 1)
	mapBtn.Position = UDim2.new(0, 176, 1, -16)
	mapBadge.Visible = false

	local ROW = 54
	local panel = Instance.new("Frame")
	panel.Name = "MapPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(600, 74 + #Config.Zones * ROW + 14)
	panel.Visible = false
	panel.ZIndex = 5
	panel.Parent = gui
	Style.panel(panel, C(70, 190, 120), C(30, 110, 70))
	Style.modal(panel)
	bold(panel, { Position = UDim2.fromOffset(20, 12), Size = UDim2.new(0.5, 0, 0, 44), Text = "MAP", TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 6 }, 3)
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
	-- the free Classic trail
	local classic = Instance.new("TextButton")
	classic.AnchorPoint = Vector2.new(1, 0)
	classic.Position = UDim2.new(1, -72, 0, 14)
	classic.Size = UDim2.fromOffset(190, 42)
	classic.Text = ""
	classic.ZIndex = 6
	classic.Parent = panel
	Style.button(classic, Style.Colors.Blue)
	local classicLabel = bold(classic, { Position = UDim2.fromOffset(6, 6), Size = UDim2.new(1, -12, 1, -12), Text = "", ZIndex = 7 }, 2)
	classic.Activated:Connect(function()
		Net.event("Trail"):FireServer("Default")
	end)
	mapBtn.Activated:Connect(function()
		mapBadge.Visible = false
		if panel.Visible then
			Style.setOpen(panel, false)
		else
			panel.Visible = true
		end
	end)

	type Row = { frame: Frame, status: TextLabel, reward: TextLabel, btn: TextButton, btnLabel: TextLabel, zone: any, index: number }
	local rows: { Row } = {}
	for i, z in Config.Zones do
		local f = Instance.new("Frame")
		f.Position = UDim2.fromOffset(16, 70 + (i - 1) * ROW)
		f.Size = UDim2.new(1, -32, 0, ROW - 6)
		f.ZIndex = 6
		f.Parent = panel
		Style.panel(f, C(52, 118, 230), C(28, 56, 140))
		bold(f, { Position = UDim2.fromOffset(12, 6), Size = UDim2.new(0.36, 0, 1, -12), Text = string.format("%d. %s", i, z.Name), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 7 }, 2)
		local status = bold(f, { Position = UDim2.new(0.38, 0, 0, 6), Size = UDim2.new(0.16, 0, 1, -12), Text = "", ZIndex = 7 }, 2)
		local reward = bold(f, { Position = UDim2.new(0.55, 0, 0, 6), Size = UDim2.new(0.2, 0, 1, -12), Text = "", TextColor3 = C(255, 222, 70), ZIndex = 7 }, 2)
		local btn = Instance.new("TextButton")
		btn.AnchorPoint = Vector2.new(1, 0.5)
		btn.Position = UDim2.new(1, -8, 0.5, 0)
		btn.Size = UDim2.new(0.23, 0, 1, -10)
		btn.Text = ""
		btn.ZIndex = 7
		btn.Parent = f
		Style.button(btn, Style.Colors.Blue)
		local btnLabel = bold(btn, { Position = UDim2.fromOffset(4, 5), Size = UDim2.new(1, -8, 1, -10), Text = "", ZIndex = 8 }, 2)
		btn.Activated:Connect(function()
			if z.Trail and ownsTrail(z.Trail) then
				Net.event("Trail"):FireServer(z.Trail)
			end
		end)
		table.insert(rows, { frame = f, status = status, reward = reward, btn = btn, btnLabel = btnLabel, zone = z, index = i })
	end

	local function refreshMap()
		local r = reached()
		local equipped = player:GetAttribute("Trail")
		classicLabel.Text = if equipped == "Default" then "CLASSIC: ON" else "USE CLASSIC TRAIL"
		Style.setButtonColor(classic, if equipped == "Default" then GREY else Style.Colors.Blue)
		for _, row in rows do
			local z = row.zone
			local done = row.index <= r
			row.status.Text = if row.index == 1 then "START" elseif done then "REACHED" else (z.From .. " m")
			row.status.TextColor3 = if done then C(130, 255, 130) else Color3.new(1, 1, 1)
			row.reward.Text = if z.Reward then ("+" .. z.Reward) else ""
			if not z.Trail then
				row.btn.Visible = false
			else
				row.btn.Visible = true
				local name = Config.trail(z.Trail).Name
				if not done then
					row.btnLabel.Text = name .. " trail"
					Style.setButtonColor(row.btn, GREY)
				elseif equipped == z.Trail then
					row.btnLabel.Text = "EQUIPPED"
					Style.setButtonColor(row.btn, GREY)
				else
					row.btnLabel.Text = "EQUIP " .. string.upper(name)
					Style.setButtonColor(row.btn, Style.Colors.Green)
				end
			end
		end
	end

	------------------------------------------------------------ discovery card
	local card = Instance.new("Frame")
	card.Name = "Discovery"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.66) -- below the body, clear of the distance counter
	card.Size = UDim2.fromOffset(460, 210)
	card.Visible = false
	card.ZIndex = 20
	card.Parent = gui
	Style.panel(card, C(255, 190, 40), C(220, 110, 20))
	Style.sunburst(card, { center = UDim2.fromScale(0.5, 0.45), count = 16, alpha = 0.6, spin = 20, gate = card, zIndex = 20 })
	local cTop = bold(card, { Position = UDim2.fromOffset(20, 10), Size = UDim2.new(1, -40, 0, 38), Text = "NEW ZONE DISCOVERED!", ZIndex = 22 }, 3)
	local face = cTop:FindFirstChild("Face") :: TextLabel?
	if face then
		Style.rainbow(face, 0.6)
	end
	local cName = bold(card, { Position = UDim2.fromOffset(20, 52), Size = UDim2.new(1, -40, 0, 64), Text = "", ZIndex = 22 }, 5)
	local cCoins = bold(card, { Position = UDim2.fromOffset(20, 122), Size = UDim2.new(1, -40, 0, 34), Text = "", TextColor3 = C(255, 240, 120), ZIndex = 22 }, 3)
	local cTrail = bold(card, { Position = UDim2.fromOffset(20, 162), Size = UDim2.new(1, -40, 0, 30), Text = "", TextColor3 = C(200, 255, 220), ZIndex = 22 }, 2)
	local queue: { any } = {}
	local showing = false
	local function showNext()
		if showing or #queue == 0 then
			return
		end
		showing = true
		local z = table.remove(queue, 1)
		cName.Text = string.upper(z.name)
		cCoins.Text = string.format("+%d coins", z.coins)
		cTrail.Text = if z.trail then ("Unlocked: " .. z.trail .. " trail") else ""
		card.Visible = true
		local s = card:FindFirstChild("PopScale") :: UIScale? or Instance.new("UIScale")
		s.Name = "PopScale"
		s.Parent = card
		s.Scale = 0.3
		TweenService:Create(s, TweenInfo.new(0.4, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		RunUI.play("Record", 0.7)
		task.delay(2.6, function()
			card.Visible = false
			showing = false
			showNext()
		end)
	end
	Net.event("ZoneReached").OnClientEvent:Connect(function(z: any)
		table.insert(queue, z)
		mapBadge.Visible = z.trail ~= nil -- a new trail to equip
		showNext()
	end)

	------------------------------------------------------------ wiring
	local function refreshAll()
		refreshBar()
		refreshMap()
	end
	for _, attr in { "ZoneReached", "OwnedTrails", "Trail" } do
		player:GetAttributeChangedSignal(attr):Connect(refreshAll)
	end
	task.spawn(function()
		local b = player:WaitForChild("leaderstats"):WaitForChild("Best") :: IntValue
		b.Changed:Connect(refreshBar)
		refreshAll()
	end)
	refreshAll()

	local function onState()
		local state = player:GetAttribute("RunState")
		local running = state == "Sledding" or state == "Flying"
		bar.Visible = not running and state ~= "Result"
		mapBtn.Visible = not running
		if running and panel.Visible then
			Style.setOpen(panel, false)
		end
	end
	player:GetAttributeChangedSignal("RunState"):Connect(onState)
	onState()
end

return GoalsUI
