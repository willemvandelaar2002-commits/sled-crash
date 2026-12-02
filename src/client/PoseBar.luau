--!strict
-- The three pose buttons at the bottom during a flight (tap / click, or keys
-- 1-3). The active pose is raised and gold; locked poses are grey with the
-- zone that unlocks them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Style = require(ReplicatedStorage.Shared.Kit.Style)
local AirControl = require(script.Parent.AirControl)
local RunUI = require(script.Parent.RunUI)

local player = Players.LocalPlayer
local P = Config.Poses
local C = Color3.fromRGB

local PoseBar = {}

local COLORS = { Eagle = C(65, 151, 255), Cannonball = C(250, 80, 60), Torpedo = C(153, 83, 238) }

function PoseBar.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "PoseBar"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")
	local scale = Instance.new("UIScale")
	scale.Scale = if Style.compact() then 0.75 else 1
	scale.Parent = gui

	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -14)
	bar.Size = UDim2.fromOffset(3 * 96, 104)
	bar.BackgroundTransparency = 1
	bar.Visible = false
	bar.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.Padding = UDim.new(0, 14)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = bar

	type Btn = { button: TextButton, tile: Frame, label: TextLabel, name: string }
	local buttons: { Btn } = {}
	for i, name in P.Order do
		local def = P[name]
		local btn = Style.iconButton(bar, { name = name, icon = def.Icon, label = i .. " " .. def.Name, a = COLORS[name], size = 70 })
		btn.LayoutOrder = i
		local tile = btn:FindFirstChild("Tile") :: Frame
		local label = btn:FindFirstChild("Label") :: TextLabel
		btn.Activated:Connect(function()
			if AirControl.unlocked(name) then
				AirControl.choose(name)
			else
				RunUI.popText("UNLOCKS AT " .. string.upper(Config.Zones[def.UnlockZone].Name), C(255, 200, 120), 0.5, 0.72, 40)
			end
		end)
		table.insert(buttons, { button = btn, tile = tile, label = label, name = name })
	end

	local function refresh(active: string?)
		for i, b in buttons do
			local open = AirControl.unlocked(b.name)
			local scaleObj = b.button:FindFirstChild("ActiveScale") :: UIScale? or Instance.new("UIScale")
			scaleObj.Name = "ActiveScale"
			scaleObj.Parent = b.button
			TweenService:Create(scaleObj, TweenInfo.new(0.15), { Scale = if active == b.name then 1.18 else 1 }):Play()
			b.tile.BackgroundTransparency = if open then 0 else 0.55
			b.label.Text = if open then (i .. " " .. P[b.name].Name) else "LOCKED"
			b.label.TextColor3 = if active == b.name then C(255, 222, 70) else Color3.new(1, 1, 1)
		end
	end

	AirControl.Changed:Connect(refresh)
	-- visible on the slope (to pick a pose for the lip) and in the air
	local function onState()
		local rs = player:GetAttribute("RunState")
		bar.Visible = rs == "Sledding" or AirControl.active()
		refresh(AirControl.current())
	end
	AirControl.Flight:Connect(onState)
	player:GetAttributeChangedSignal("RunState"):Connect(onState)
	player:GetAttributeChangedSignal("ZoneReached"):Connect(function()
		refresh(AirControl.current())
	end)
	refresh(nil)
end

return PoseBar
