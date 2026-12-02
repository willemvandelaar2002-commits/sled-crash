--!strict
-- Upgrade panel (left side). Reads levels from player attributes and coins
-- from leaderstats; prices come from shared Config. The server re-checks everything.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)

local player = Players.LocalPlayer

local UpgradeUI = {}

local ORDER = { "Sled", "Ramp" }

function UpgradeUI.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "UpgradeUI"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0, 0.5)
	panel.Position = UDim2.new(0, 16, 0.5, 0)
	panel.Size = UDim2.fromOffset(230, 20 + #ORDER * 90)
	panel.BackgroundColor3 = Color3.fromRGB(25, 35, 55)
	panel.BackgroundTransparency = 0.15
	panel.Parent = gui
	Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 10), UDim.new(0, 10)
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	pad.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel

	local refreshers: { () -> () } = {}

	local function coins(): number
		local ls = player:FindFirstChild("leaderstats")
		local c = ls and ls:FindFirstChild("Coins") :: IntValue?
		return c and c.Value or 0
	end

	for i, name in ORDER do
		local def = Config.Upgrades[name]
		local row = Instance.new("Frame")
		row.LayoutOrder = i
		row.Size = UDim2.new(1, 0, 0, 82)
		row.BackgroundTransparency = 1
		row.Parent = panel

		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, 0, 0, 26)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBlack
		title.TextScaled = true
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextColor3 = Color3.new(1, 1, 1)
		title.Parent = row

		local blurb = Instance.new("TextLabel")
		blurb.Position = UDim2.fromOffset(0, 26)
		blurb.Size = UDim2.new(1, 0, 0, 16)
		blurb.BackgroundTransparency = 1
		blurb.Font = Enum.Font.Gotham
		blurb.TextScaled = true
		blurb.TextXAlignment = Enum.TextXAlignment.Left
		blurb.TextColor3 = Color3.fromRGB(180, 200, 230)
		blurb.Text = def.Blurb
		blurb.Parent = row

		local buy = Instance.new("TextButton")
		buy.Position = UDim2.fromOffset(0, 46)
		buy.Size = UDim2.new(1, 0, 0, 34)
		buy.Font = Enum.Font.GothamBold
		buy.TextScaled = true
		buy.TextColor3 = Color3.new(1, 1, 1)
		buy.Parent = row
		Instance.new("UICorner", buy).CornerRadius = UDim.new(0, 8)
		local bp = Instance.new("UIPadding")
		bp.PaddingTop, bp.PaddingBottom = UDim.new(0, 6), UDim.new(0, 6)
		bp.Parent = buy

		buy.Activated:Connect(function()
			Net.event("Buy"):FireServer(name)
		end)

		table.insert(refreshers, function()
			local level = (player:GetAttribute(name .. "Level") :: number?) or 0
			title.Text = string.format("%s  Lv %d", def.Label, level)
			if level >= def.MaxLevel then
				buy.Text = "MAX"
				buy.BackgroundColor3 = Color3.fromRGB(90, 90, 100)
				return
			end
			local price = Config.price(name, level)
			buy.Text = string.format("Buy  %d", price)
			buy.BackgroundColor3 = if coins() >= price then Color3.fromRGB(60, 170, 255) else Color3.fromRGB(90, 90, 100)
		end)
		player:GetAttributeChangedSignal(name .. "Level"):Connect(function()
			for _, f in refreshers do
				f()
			end
		end)
	end

	local function refreshAll()
		for _, f in refreshers do
			f()
		end
	end
	task.spawn(function()
		local ls = player:WaitForChild("leaderstats")
		local c = ls:WaitForChild("Coins") :: IntValue
		c.Changed:Connect(refreshAll)
		refreshAll()
	end)
	refreshAll()
end

return UpgradeUI
