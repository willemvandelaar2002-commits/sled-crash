--!strict
-- Owning-client side of a run. The client simulates its own character (and
-- the sled welded to it), so the sled's movers live here (Roblox: movers the
-- server adds to a player's character arrive late), and so does the
-- Humanoid state change (ChangeState only works on the owner).
--
-- Sledding: LinearVelocity in Plane mode sets the horizontal speed (ramping to
-- the Sled level's top speed) and the sideways steer; gravity does the rest.
-- Steering reads the default control module, so A/D, arrows, the mobile
-- thumbstick and a gamepad stick all work.
-- At the lip: go limp and fly right away, without waiting for the server. The
-- server makes the same changes a moment later for everyone else, and it is
-- the server that decides distance and coins.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Engine = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Track = require(ReplicatedStorage.Shared.Track)
local Groups = require(ReplicatedStorage.Shared.Groups)
local Ragdoll = require(ReplicatedStorage.Shared.Ragdoll)
local Course = require(ReplicatedStorage.Shared.Course)

local player = Players.LocalPlayer

local SledClient = {}

local boostedEvent = Instance.new("BindableEvent")
SledClient.Boosted = boostedEvent.Event -- fired when a boost pad kicks in (Juice listens)
local launchedEvent = Instance.new("BindableEvent")
SledClient.Launched = launchedEvent.Event -- (character) the body just went limp at the lip (AirControl listens)

local UserInputService = game:GetService("UserInputService")
local StarterPlayer = game:GetService("StarterPlayer")

local launched = false
local driveConn: RBXScriptConnection? = nil
local movers: { Instance } = {}

-- Steering input, never yields (it runs every physics frame).
-- Since the 2026 Input Action System player scripts, the default PlayerModule lives in
-- StarterPlayer and the move stick is an InputAction "MoveAction" (Direction2D); that is
-- the only way to read the mobile thumbstick. Keyboard/gamepad are read directly as a
-- fallback (and in case the Seated state makes the default controls ignore input).
local moveAction: InputAction? = nil
local function findMoveAction()
	if moveAction and moveAction.Parent then
		return
	end
	local scripts = player:FindFirstChild("PlayerScripts")
	for _, root in { StarterPlayer:FindFirstChild("PlayerModule"), scripts and scripts:FindFirstChild("PlayerModule") } do
		local a = root and root:FindFirstChild("MoveAction", true)
		if a and a:IsA("InputAction") then
			moveAction = a
			return
		end
	end
end

local function steerInput(): number
	findMoveAction()
	local x = 0
	if moveAction then
		local ok, v = pcall(function()
			return (moveAction :: any):GetState()
		end)
		if ok and typeof(v) == "Vector2" then
			x = v.X
		end
	end
	if math.abs(x) < 0.05 then
		if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
			x -= 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
			x += 1
		end
		for _, input in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
			if input.KeyCode == Enum.KeyCode.Thumbstick1 and math.abs(input.Position.X) > 0.2 then
				x = input.Position.X
			end
		end
	end
	return math.clamp(x, -1, 1)
end

local function stopDriving()
	if driveConn then
		driveConn:Disconnect()
		driveConn = nil
	end
	for _, m in movers do
		m:Destroy()
	end
	table.clear(movers)
end

local function goLimp(character: Model, velocity: Vector3)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Sit = false
		humanoid:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false) -- no auto get-up
		humanoid:ChangeState(Enum.HumanoidStateType.Physics)
		local animator = humanoid:FindFirstChildOfClass("Animator")
		if animator then
			for _, t in animator:GetPlayingAnimationTracks() do
				t:Stop(0.1)
			end
		end
	end
	Ragdoll.set(character, true)
	local spin = Config.Launch.Spin
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") then
			d.CollisionGroup = Groups.Ragdolls
			-- each limb gets its own small push and spin, so the body flails instead
			-- of flying as one stiff plank
			local jitter = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)
			d.AssemblyLinearVelocity = velocity * (1 + (math.random() - 0.5) * 0.08) + jitter * 10
			if d.Name ~= "HumanoidRootPart" then
				d.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * spin * 3
			end
		end
	end
	-- Glider: an upward force on every body part cancels part of gravity while flying.
	local glide = (character:GetAttribute("Glide") :: number?) or 0
	if glide > 0 then
		for _, d in character:GetDescendants() do
			if d:IsA("BasePart") and not d.Massless then
				local att = Instance.new("Attachment")
				att.Name = "GlideAttachment"
				att.Parent = d
				local f = Instance.new("VectorForce")
				f.Name = "Glide"
				f.Attachment0 = att
				f.RelativeTo = Enum.ActuatorRelativeTo.World
				f.ApplyAtCenterOfMass = true
				f.Force = Vector3.new(0, d.Mass * Workspace.Gravity * glide, 0)
				f.Parent = d
			end
		end
	end
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * spin
	end
end

local function launch(character: Model, sled: BasePart?, velocity: Vector3)
	if launched then
		return
	end
	launched = true
	stopDriving()
	if sled then
		local weld = sled:FindFirstChild("SledWeld") :: Weld?
		if weld then
			weld.Enabled = false -- local only; the server destroys it for everyone
		end
		sled.AssemblyLinearVelocity = velocity * Config.Launch.SledShare
	end
	goLimp(character, velocity)
	launchedEvent:Fire(character)
end

local function startSledding(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local sleds = Workspace:WaitForChild("Sleds", 5)
	local sled = sleds and sleds:WaitForChild(player.Name .. "_Sled", 5) :: BasePart?
	local att = sled and sled:WaitForChild("Drive", 5) :: Attachment?
	if not (humanoid and root and sled and att) then
		return
	end
	stopDriving()
	launched = false

	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	humanoid.Sit = true

	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lv.PrimaryTangentAxis = Vector3.xAxis
	lv.SecondaryTangentAxis = Vector3.zAxis
	lv.MaxForce = Config.Sled.MaxForce
	lv.Parent = sled
	table.insert(movers, lv)

	-- Keep the sled's sideways axis level: free to pitch with the slope, no yaw or roll.
	local ao = Instance.new("AlignOrientation")
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = att
	ao.AlignType = Enum.AlignType.PrimaryAxisParallel
	ao.PrimaryAxis = Vector3.zAxis
	ao.MaxTorque = Config.Sled.MaxForce
	ao.Responsiveness = 50
	ao.Parent = sled
	table.insert(movers, ao)

	local speed = Config.Sled.StartSpeed
	local boost = 0 -- extra speed from boost pads, fades back to top speed
	local lastPad: number? = nil
	local half = Config.World.SlopeWidth / 2 - Config.Sled.EdgeMargin
	driveConn = Engine.Heartbeat:Connect(function(dt)
		if not sled.Parent then
			stopDriving()
			return
		end
		local top = (character:GetAttribute("TopSpeed") :: number?) or Config.Sled.BaseTopSpeed
		speed = math.min(top, speed + Config.Sled.Accel * dt)
		local pad = Course.padAt(root.Position)
		if pad and pad ~= lastPad then
			boost = math.min(top * Config.Course.BoostAmount * 2, boost + top * Config.Course.BoostAmount)
			boostedEvent:Fire()
		end
		lastPad = pad
		boost = math.max(0, boost - top * Config.Course.BoostDecay * dt)
		local sideways = steerInput() * Config.Sled.SteerSpeed
		local z = root.Position.Z
		if (z > half and sideways > 0) or (z < -half and sideways < 0) then
			sideways = 0
		end
		lv.PlaneVelocity = Vector2.new(speed + boost, sideways)
		if root.Position.X >= Track.Lip.X - 0.5 then
			local rampLevel = (character:GetAttribute("RampLevel") :: number?) or 0
			local sledId = character:GetAttribute("SledId") :: string?
			launch(character, sled, Config.launchVelocity(speed + boost, sideways, rampLevel, sledId))
		end
	end)
end

local function onCharacter(character: Model)
	stopDriving()
	launched = false
	-- The server's ragdoll signal: catches the case where it saw the lip first.
	character:GetAttributeChangedSignal("Ragdoll"):Connect(function()
		if character:GetAttribute("Ragdoll") == true and not launched then
			local v = (character:GetAttribute("LaunchVelocity") :: Vector3?) or Vector3.zero
			local sleds = Workspace:FindFirstChild("Sleds")
			local sled = sleds and sleds:FindFirstChild(player.Name .. "_Sled") :: BasePart?
			launch(character, sled, v)
		end
	end)
end

function SledClient.start()
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
	player:GetAttributeChangedSignal("RunState"):Connect(function()
		if player:GetAttribute("RunState") == "Sledding" and player.Character then
			task.spawn(startSledding, player.Character)
		end
	end)
end

SledClient.steerInput = steerInput -- A/D / stick, also used for air steering

return SledClient
