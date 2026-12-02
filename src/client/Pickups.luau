--!strict
-- Slope and snowfield coins, drawn on this client only (each player collects their own set).
-- A coin vanishes the moment you reach it (instant feedback); the server
-- checks the same thing with your path and pays at the end of the run. All
-- coins come back when the next run starts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Engine = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Course = require(ReplicatedStorage.Shared.Course)
local Net = require(ReplicatedStorage.Shared.Net)

local player = Players.LocalPlayer

local Pickups = {}

local collectedEvent = Instance.new("BindableEvent")
Pickups.Collected = collectedEvent.Event -- (index, position) for the HUD / sounds

function Pickups.start()
	local folder = Instance.new("Folder")
	folder.Name = "Coins"
	folder.Parent = Workspace
	local coins: { BasePart } = {}
	for i, pos in Course.Coins do
		local c = Instance.new("Part")
		c.Name = "Coin" .. i
		c.Shape = Enum.PartType.Cylinder
		c.Size = Vector3.new(0.4, 2.6, 2.6)
		c.Color = Color3.fromRGB(255, 205, 40)
		c.Material = Enum.Material.Neon
		c.Anchored = true
		c.CanCollide = false
		c.CanQuery = false
		c.CanTouch = false
		c.CastShadow = false
		c.CFrame = CFrame.new(pos)
		c.Parent = folder
		coins[i] = c
	end
	local taken: { [number]: boolean } = {}

	local function take(i: number)
		if taken[i] then
			return
		end
		taken[i] = true
		coins[i].Transparency = 1
		collectedEvent:Fire(i, Course.Coins[i])
	end
	Net.event("Pickup").OnClientEvent:Connect(take)

	player:GetAttributeChangedSignal("RunState"):Connect(function()
		if player:GetAttribute("RunState") == "Sledding" then
			table.clear(taken)
			for _, c in coins do
				c.Transparency = 0
			end
		end
	end)

	local reach = Config.Course.CoinRadius
	Engine.RenderStepped:Connect(function()
		-- spin the coins near the camera (far ones can't be seen turning anyway)
		local spin = CFrame.Angles(0, os.clock() * 3, 0)
		local cam = Workspace.CurrentCamera
		local camPos = if cam then cam.CFrame.Position else Vector3.zero
		for i, c in coins do
			local pos = Course.Coins[i]
			if not taken[i] and math.abs(pos.X - camPos.X) < 350 then
				c.CFrame = CFrame.new(pos) * spin -- axis along X = an upright disc, spinning around Y
			end
		end
		-- local pickup during a run (the slope while sledding, the field while flying)
		local state = player:GetAttribute("RunState")
		if state ~= "Sledding" and state ~= "Flying" then
			return
		end
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			return
		end
		local p = root.Position
		for i, pos in Course.Coins do
			if not taken[i] and (pos - p).Magnitude <= reach then
				take(i)
			end
		end
	end)
end

return Pickups
