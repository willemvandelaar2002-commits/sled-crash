--!strict
-- Snowfield bounce pads: when your flying body reaches one, it is thrown up and
-- forward again. The body's physics belongs to this client (see SledClient), so
-- the throw happens here; the server only allows the extra distance
-- (RunService, Course.fieldPadAt). Each pad works once per run.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Engine = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Course = require(ReplicatedStorage.Shared.Course)
local RunUI = require(script.Parent.RunUI)
local Juice = require(script.Parent.Juice)

local player = Players.LocalPlayer
local F = Config.Field

local FieldPads = {}

local function bounce(character: Model, root: BasePart)
	local v = root.AssemblyLinearVelocity
	local nv = Vector3.new(math.max(v.X, F.PadMinForward), F.PadUp, v.Z * F.PadSideKeep)
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") and not d.Anchored then
			d.AssemblyLinearVelocity = nv
		end
	end
	RunUI.popText("BOUNCE!", Color3.fromRGB(255, 215, 60), 0.5, 0.42, 56, -4)
	RunUI.play("Launch", 0.35)
	Juice.snowPuff(root.Position, 1)
	Juice.shake(0.05)
end

function FieldPads.start()
	local used: { [number]: boolean } = {}
	player:GetAttributeChangedSignal("RunState"):Connect(function()
		if player:GetAttribute("RunState") == "Sledding" then
			table.clear(used)
		end
	end)
	Engine.Heartbeat:Connect(function()
		if player:GetAttribute("RunState") ~= "Flying" then
			return
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not (character and root) then
			return
		end
		local pad = Course.fieldPadAt(root.Position)
		if pad and not used[pad] then
			used[pad] = true
			bounce(character, root)
		end
	end)
end

return FieldPads
