--!strict
-- "SLIDING NOW" (top left): everyone in this server who is on a run, with
-- their live distance (player attribute RunDistance, set by the server).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Style = require(ReplicatedStorage.Shared.Kit.Style)

local player = Players.LocalPlayer
local C = Color3.fromRGB
local MAX_ROWS = 5

local SlidingNow = {}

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

function SlidingNow.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "SlidingNow"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")
	local scale = Instance.new("UIScale")
	scale.Scale = if Style.compact() then 0.7 else 1
	scale.Parent = gui

	local panel = Instance.new("Frame")
	panel.Position = UDim2.fromOffset(14, 64) -- below the Roblox top bar
	panel.Size = UDim2.fromOffset(240, 44 + MAX_ROWS * 28)
	panel.Visible = false
	panel.Parent = gui
	Style.panel(panel, C(40, 50, 75))
	bold(panel, { Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 26), Text = "SLIDING NOW", TextColor3 = C(255, 222, 70), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4 }, 2)
	local rows: { { name: TextLabel, dist: TextLabel } } = {}
	for i = 1, MAX_ROWS do
		local y = 36 + (i - 1) * 28
		local name = bold(panel, { Position = UDim2.fromOffset(12, y), Size = UDim2.new(0.62, -12, 0, 24), Text = "", TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4 }, 2)
		local dist = bold(panel, { Position = UDim2.new(0.62, 0, 0, y), Size = UDim2.new(0.38, -12, 0, 24), Text = "", TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 4 }, 2)
		table.insert(rows, { name = name, dist = dist })
	end

	task.spawn(function()
		while true do
			local list = {}
			for _, p in Players:GetPlayers() do
				local state = p:GetAttribute("RunState")
				if state == "Sledding" or state == "Flying" or state == "Result" then
					table.insert(list, { p = p, d = (p:GetAttribute("RunDistance") :: number?) or 0 })
				end
			end
			table.sort(list, function(a, b)
				return a.d > b.d
			end)
			panel.Visible = #list > 1 -- alone it's just noise
			for i, r in rows do
				local e = list[i]
				r.name.Text = if e then (if e.p == player then "YOU" else e.p.DisplayName) else ""
				r.dist.Text = if e then (e.d .. " m") else ""
				r.name.TextColor3 = if e and e.p == player then C(255, 222, 70) else Color3.new(1, 1, 1)
			end
			panel.Size = UDim2.fromOffset(240, 44 + math.max(1, math.min(#list, MAX_ROWS)) * 28)
			task.wait(0.25)
		end
	end)
end

return SlidingNow
