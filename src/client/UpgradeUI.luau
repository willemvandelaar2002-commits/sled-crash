--!strict
-- Upgrade panel (left), Style kit look: one coloured card per upgrade with
-- its level, what the next level does, and a glossy buy button (green when
-- you can afford it, grey otherwise). Hidden during a run. Levels come from
-- player attributes, coins from leaderstats, prices from shared Config; the
-- server re-checks every purchase.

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

local UpgradeUI = {}

local ORDER = Config.UpgradeOrder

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

local function statText(name: string, level: number): string
	if name == "Sled" then
		return string.format("%s  %d > %d", Config.Upgrades.Sled.Stat, math.floor(Config.topSpeed(level)), math.floor(Config.topSpeed(level + 1)))
	end
	local def = Config.Upgrades[name]
	if name == "Glide" then
		return string.format("%s  x%.2f > x%.2f", def.Stat, 1 - Config.glide(level), 1 - Config.glide(level + 1))
	end
	return string.format("%s  x%.1f > x%.1f", def.Stat, Config.multiplier(name, level), Config.multiplier(name, level + 1))
end

function UpgradeUI.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "UpgradeUI"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")
	local uiScale = Instance.new("UIScale")
	uiScale.Parent = gui
	local function rescale()
		uiScale.Scale = if Style.compact() then 0.65 else 1
	end
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

	local CARD_H, GAP = 128, 12
	local holder = Instance.new("Frame")
	holder.Name = "Upgrades"
	holder.AnchorPoint = Vector2.new(0, 0.5)
	holder.Position = UDim2.new(0, 16, 0.5, 0)
	holder.Size = UDim2.fromOffset(270, 46 + #ORDER * (CARD_H + GAP))
	holder.BackgroundTransparency = 1
	holder.Parent = gui

	bold(holder, { Size = UDim2.new(1, 0, 0, 40), Text = "UPGRADES", TextXAlignment = Enum.TextXAlignment.Left }, 3)

	local refreshers: { () -> () } = {}
	local function coins(): number
		local ls = player:FindFirstChild("leaderstats")
		local c = ls and ls:FindFirstChild("Coins") :: IntValue?
		return c and c.Value or 0
	end
	local function refreshAll()
		for _, f in refreshers do
			f()
		end
	end

	for i, name in ORDER do
		local def = Config.Upgrades[name]
		local card = Instance.new("Frame")
		card.Name = name
		card.Position = UDim2.fromOffset(0, 46 + (i - 1) * (CARD_H + GAP))
		card.Size = UDim2.new(1, 0, 0, CARD_H)
		card.Parent = holder
		Style.panel(card, def.Color)

		bold(card, {
			Position = UDim2.fromOffset(12, 8),
			Size = UDim2.new(1, -90, 0, 30),
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = string.upper(def.Label),
			ZIndex = 4,
		}, 2)
		local levelTag = bold(card, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -12, 0, 8),
			Size = UDim2.fromOffset(74, 30),
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = "Lv 0",
			TextColor3 = C(255, 230, 120),
			ZIndex = 4,
		}, 2)
		local stat = bold(card, {
			Position = UDim2.fromOffset(12, 40),
			Size = UDim2.new(1, -24, 0, 22),
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = "",
			TextColor3 = C(230, 240, 255),
			ZIndex = 4,
		}, 2)

		local buy = Instance.new("TextButton")
		buy.Name = "Buy"
		buy.AnchorPoint = Vector2.new(0.5, 1)
		buy.Position = UDim2.new(0.5, 0, 1, -10)
		buy.Size = UDim2.new(1, -24, 0, 48)
		buy.Text = ""
		buy.ZIndex = 4
		buy.Parent = card
		Style.button(buy, Style.Colors.Green)
		local iconBox = Instance.new("Frame")
		iconBox.BackgroundTransparency = 1
		iconBox.Position = UDim2.fromOffset(6, 0)
		iconBox.Size = UDim2.fromOffset(48, 48)
		iconBox.ZIndex = 5
		iconBox.Parent = buy
		Style.icon(iconBox, "Cash")
		local price = bold(buy, {
			Position = UDim2.fromOffset(56, 8),
			Size = UDim2.new(1, -68, 1, -16),
			Text = "",
			ZIndex = 6,
		}, 2)

		buy.Activated:Connect(function()
			Net.event("Buy"):FireServer(name)
		end)

		local lastLevel = -1
		table.insert(refreshers, function()
			local level = (player:GetAttribute(name .. "Level") :: number?) or 0
			if lastLevel >= 0 and level > lastLevel then
				RunUI.play("Buy", 0.5)
				local s = card:FindFirstChild("BuyPop") :: UIScale? or Instance.new("UIScale")
				s.Name = "BuyPop"
				s.Parent = card
				s.Scale = 1.08
				TweenService:Create(s, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
			end
			lastLevel = level
			levelTag.Text = "Lv " .. level
			if level >= def.MaxLevel then
				stat.Text = "Maxed out!"
				price.Text = "MAX"
				iconBox.Visible = false
				Style.setButtonColor(buy, GREY)
				return
			end
			stat.Text = statText(name, level)
			local cost = Config.price(name, level)
			local afford = coins() >= cost
			price.Text = if afford then ("BUY  " .. cost) else ("NEED " .. cost)
			Style.setButtonColor(buy, if afford then Style.Colors.Green else GREY)
		end)
		player:GetAttributeChangedSignal(name .. "Level"):Connect(refreshAll)
	end

	-- Hidden while sledding / flying, so the run has the whole screen.
	local function onState()
		local state = player:GetAttribute("RunState")
		holder.Visible = state ~= "Sledding" and state ~= "Flying"
	end
	player:GetAttributeChangedSignal("RunState"):Connect(onState)
	onState()

	task.spawn(function()
		local ls = player:WaitForChild("leaderstats")
		local c = ls:WaitForChild("Coins") :: IntValue
		c.Changed:Connect(refreshAll)
		refreshAll()
	end)
	refreshAll()
end

return UpgradeUI
