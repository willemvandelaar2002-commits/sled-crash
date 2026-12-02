--!strict
-- Gentle snowfall that follows the camera (client only, costs nothing on the
-- server). At sled speed the flakes stream past, which sells the speed.

local Workspace = game:GetService("Workspace")
local Engine = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Style = require(ReplicatedStorage.Shared.Kit.Style)

local Ambience = {}

function Ambience.start()
	local box = Instance.new("Part")
	box.Name = "Snowfall"
	box.Anchored = true
	box.CanCollide = false
	box.CanQuery = false
	box.CanTouch = false
	box.Transparency = 1
	box.Size = Vector3.new(140, 1, 140)
	box.Parent = Workspace.CurrentCamera

	local snow = Instance.new("ParticleEmitter")
	snow.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	snow.EmissionDirection = Enum.NormalId.Bottom
	snow.Rate = if Style.lite() then 60 else 160
	snow.Lifetime = NumberRange.new(6, 9)
	snow.Speed = NumberRange.new(6, 10)
	snow.SpreadAngle = Vector2.new(25, 25)
	snow.Acceleration = Vector3.new(-3, 0, 1.5) -- a light wind
	snow.Size = NumberSequence.new(0.25)
	snow.Color = ColorSequence.new(Color3.new(1, 1, 1))
	snow.LightEmission = 0.4
	snow.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.1, 0.15),
		NumberSequenceKeypoint.new(0.85, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	snow.RotSpeed = NumberRange.new(-60, 60)
	snow.Parent = box

	Engine.RenderStepped:Connect(function()
		local cam = Workspace.CurrentCamera
		if cam then
			if box.Parent ~= cam then
				box.Parent = cam
			end
			box.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, 45, 0))
		end
	end)
end

return Ambience
