--!strict
-- Air control in flight (owning client; it simulates its own body).
--
-- Poses (keys 1-3 or the on-screen buttons, press again to go limp):
--   EAGLE       arms + legs spread, belly down: part of gravity cancelled
--               (floats far) and strong A/D steering.
--   CANNONBALL  tucked and spinning; very bouncy, so it hits the ground again
--               and again (more bones, more air time).
--   TORPEDO     straight, arms overhead, head along the flight path: a burst
--               of speed and a slippery body that skims far on landing.
-- A pose re-enables the body's joints and drives them to the pose shape
-- (Motor6D or AnimationConstraint .Transform); going limp hands the body back
-- to the ragdoll sockets. Eagle releases on touchdown, Cannonball and Torpedo
-- once they've slowed down. A/D steers a little in every pose.
-- Poses unlock with zones (Config.Poses[*].UnlockZone); the server clamps the
-- result anyway, its distance cap allows for the Eagle and the Torpedo.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local Engine = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Ragdoll = require(ReplicatedStorage.Shared.Ragdoll)
local SledClient = require(script.Parent.SledClient)

local player = Players.LocalPlayer
local P = Config.Poses
local rad = math.rad

local AirControl = {}

local changedEvent = Instance.new("BindableEvent")
AirControl.Changed = changedEvent.Event -- (poseName | nil) for the pose buttons
local flightEvent = Instance.new("BindableEvent")
AirControl.Flight = flightEvent.Event -- (true at launch / false when the flight controls end)

-- Joint targets per pose (joint name -> rotation in the joint's frame).
local SHAPES: { [string]: { [string]: CFrame } } = {
	Eagle = {
		LeftShoulder = CFrame.Angles(0, 0, rad(-85)),
		RightShoulder = CFrame.Angles(0, 0, rad(85)),
		LeftElbow = CFrame.Angles(0, 0, rad(-10)),
		RightElbow = CFrame.Angles(0, 0, rad(10)),
		LeftHip = CFrame.Angles(0, 0, rad(-28)),
		RightHip = CFrame.Angles(0, 0, rad(28)),
		Neck = CFrame.Angles(rad(-25), 0, 0),
	},
	Cannonball = {
		LeftHip = CFrame.Angles(rad(110), 0, 0),
		RightHip = CFrame.Angles(rad(110), 0, 0),
		LeftKnee = CFrame.Angles(rad(-140), 0, 0),
		RightKnee = CFrame.Angles(rad(-140), 0, 0),
		LeftShoulder = CFrame.Angles(rad(75), 0, rad(-15)),
		RightShoulder = CFrame.Angles(rad(75), 0, rad(15)),
		LeftElbow = CFrame.Angles(rad(100), 0, 0),
		RightElbow = CFrame.Angles(rad(100), 0, 0),
		Waist = CFrame.Angles(rad(35), 0, 0),
		Neck = CFrame.Angles(rad(30), 0, 0),
	},
	Torpedo = {
		LeftShoulder = CFrame.Angles(rad(180), 0, rad(-8)),
		RightShoulder = CFrame.Angles(rad(180), 0, rad(8)),
		LeftAnkle = CFrame.Angles(rad(-40), 0, 0),
		RightAnkle = CFrame.Angles(rad(-40), 0, 0),
	},
}

local function unlocked(name: string): boolean
	return ((player:GetAttribute("ZoneReached") :: number?) or 1) >= P[name].UnlockZone
end
AirControl.unlocked = unlocked

type State = {
	character: Model,
	root: BasePart,
	joints: { Instance },
	pose: string?,
	movers: { Instance },
	boosted: boolean,
	touched: boolean,
	mass: number,
	original: { [BasePart]: PhysicalProperties? },
	conn: RBXScriptConnection?,
}
local state: State? = nil
local queued: string? = nil -- picked on the slope, applied at the lip

local function isJoint(d: Instance): boolean
	return (d:IsA("Motor6D") or d:IsA("AnimationConstraint")) and d.Name ~= "Root" and d.Name ~= "RootJoint"
end

local function clearMovers(s: State)
	for _, m in s.movers do
		m:Destroy()
	end
	table.clear(s.movers)
	for part, props in s.original do
		part.CustomPhysicalProperties = props
	end
	table.clear(s.original)
end

local function setBodyPhysics(s: State, friction: number, elasticity: number)
	for _, d in s.character:GetChildren() do
		if d:IsA("BasePart") then
			if s.original[d] == nil then
				s.original[d] = d.CustomPhysicalProperties or PhysicalProperties.new(d.Material)
			end
			-- heavy weights so the body's values win over the ground's
			d.CustomPhysicalProperties = PhysicalProperties.new(0.7, friction, elasticity, 1000, 1000)
		end
	end
end

local function goLimp(s: State)
	s.pose = nil
	clearMovers(s)
	for _, j in s.joints do
		(j :: any).Transform = CFrame.identity
	end
	Ragdoll.set(s.character, true) -- joints off, sockets on
	changedEvent:Fire(nil)
end

local function setPose(name: string?)
	local s = state
	if not s then
		return
	end
	if name == nil or name == s.pose or not unlocked(name) then
		goLimp(s)
		return
	end
	clearMovers(s)
	s.pose = name
	s.touched = false
	Ragdoll.set(s.character, false) -- sockets off, joints on: the body takes the pose shape
	-- keep limbs colliding while posed (Ragdoll.set(false) turns that off)
	for _, d in s.character:GetChildren() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			d.CanCollide = true
		end
	end
	local att = s.root:FindFirstChild("PoseAttachment") :: Attachment? or Instance.new("Attachment")
	att.Name = "PoseAttachment"
	att.Parent = s.root
	if name == "Cannonball" then
		local spin = Instance.new("AngularVelocity")
		spin.Attachment0 = att
		spin.RelativeTo = Enum.ActuatorRelativeTo.World
		spin.MaxTorque = 1e6
		local v = s.root.AssemblyLinearVelocity
		local right = Vector3.new(v.X, 0, v.Z).Unit:Cross(Vector3.yAxis)
		spin.AngularVelocity = (if right.Magnitude > 0.5 then right else Vector3.zAxis) * -P.Cannonball.Spin
		spin.Parent = s.root
		table.insert(s.movers, spin)
		setBodyPhysics(s, 0.4, P.Cannonball.Bounce)
	else
		local align = Instance.new("AlignOrientation")
		align.Mode = Enum.OrientationAlignmentMode.OneAttachment
		align.Attachment0 = att
		align.MaxTorque = 1e6
		align.Responsiveness = 14
		align.Name = "PoseAlign"
		align.Parent = s.root
		table.insert(s.movers, align)
		if name == "Torpedo" then
			setBodyPhysics(s, P.Torpedo.SkimFriction, 0.05)
			if not s.boosted then
				s.boosted = true
				local v = s.root.AssemblyLinearVelocity
				s.root.AssemblyLinearVelocity = v + Vector3.new(v.X, 0, v.Z) * P.Torpedo.Boost
			end
		end
	end
	-- one force for lift (Eagle) and air steering (all poses)
	local force = Instance.new("VectorForce")
	force.Name = "PoseForce"
	force.Attachment0 = att
	force.RelativeTo = Enum.ActuatorRelativeTo.World
	force.ApplyAtCenterOfMass = true
	force.Force = Vector3.zero
	force.Parent = s.root
	table.insert(s.movers, force)
	changedEvent:Fire(name)
end
AirControl.setPose = setPose

local function stop()
	local s = state
	if not s then
		return
	end
	if s.conn then
		s.conn:Disconnect()
	end
	clearMovers(s)
	state = nil
	flightEvent:Fire(false)
	changedEvent:Fire(nil)
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include

local function start(character: Model)
	stop()
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local joints = {}
	local mass = 0
	for _, d in character:GetDescendants() do
		if isJoint(d) then
			table.insert(joints, d)
		elseif d:IsA("BasePart") and not d.Massless then
			mass += d.Mass
		end
	end
	local s: State = { character = character, root = root, joints = joints, pose = nil, movers = {}, boosted = false, touched = false, mass = mass, original = {}, conn = nil }
	state = s
	flightEvent:Fire(true)
	local map = Workspace:FindFirstChild("Map")
	groundParams.FilterDescendantsInstances = if map then { map } else {}
	local airSteerForce: VectorForce? = nil

	if queued and unlocked(queued) then
		local q = queued
		queued = nil
		task.defer(setPose, q) -- right after the launch velocities are set
	end
	queued = nil

	s.conn = Engine.Stepped:Connect(function()
		if not character.Parent or player:GetAttribute("RunState") == "Result" then
			stop()
			return
		end
		local v = root.AssemblyLinearVelocity
		local horiz = Vector3.new(v.X, 0, v.Z)
		local onGround = Workspace:Raycast(root.Position, Vector3.new(0, -4.5, 0), groundParams) ~= nil
		local pose = s.pose
		-- hold the pose shape (the animator is stopped, so nothing else writes these)
		if pose then
			local shape = SHAPES[pose]
			for _, j in s.joints do
				(j :: any).Transform = shape[j.Name] or CFrame.identity
			end
			-- release: Eagle on touchdown, the others once slow
			if onGround and (pose == "Eagle" or horiz.Magnitude < 40) then
				s.touched = true
				goLimp(s)
				return
			end
			local align = root:FindFirstChild("PoseAlign") :: AlignOrientation?
			if align and horiz.Magnitude > 1 then
				local fwd = horiz.Unit
				if pose == "Eagle" then
					-- belly down, head forward (skydiver)
					align.CFrame = CFrame.lookAt(Vector3.zero, -Vector3.yAxis, fwd)
				else
					-- head along the flight path
					local up = v.Unit
					local right = up:Cross(Vector3.yAxis)
					right = if right.Magnitude > 0.1 then right.Unit else Vector3.xAxis
					align.CFrame = CFrame.fromMatrix(Vector3.zero, right, up)
				end
			end
		end
		-- lift + air steering (only in the air)
		local steer = SledClient.steerInput()
		local force = root:FindFirstChild("PoseForce") :: VectorForce?
		if not force and steer ~= 0 and not onGround then
			-- limp: still a little steering, through its own force
			if not airSteerForce or not airSteerForce.Parent then
				local att = root:FindFirstChild("PoseAttachment") :: Attachment? or Instance.new("Attachment")
				att.Name = "PoseAttachment"
				att.Parent = root
				local f = Instance.new("VectorForce")
				f.Name = "PoseForce"
				f.Attachment0 = att
				f.RelativeTo = Enum.ActuatorRelativeTo.World
				f.ApplyAtCenterOfMass = true
				f.Parent = root
				table.insert(s.movers, f)
				airSteerForce = f
			end
			force = airSteerForce
		end
		if force then
			local g = Workspace.Gravity
			local lift = if pose == "Eagle" and not onGround then s.mass * g * P.Eagle.Lift else 0
			local right = if horiz.Magnitude > 1 then horiz.Unit:Cross(Vector3.yAxis) else Vector3.zAxis
			local steerMult = if pose == "Eagle" then P.Eagle.SteerMult else 1
			local side = if onGround then 0 else steer * P.Steer * steerMult * s.mass
			force.Force = Vector3.new(0, lift, 0) + right * side
		end
	end)
end

function AirControl.current(): string?
	return if state then state.pose else queued
end

-- A key / button press: in the air it sets the pose, on the slope it queues it
-- for the lip (press again to cancel).
function AirControl.choose(name: string)
	if state then
		setPose(name)
	elseif player:GetAttribute("RunState") == "Sledding" and unlocked(name) then
		queued = if queued == name then nil else name
		changedEvent:Fire(queued)
	end
end

function AirControl.active(): boolean
	return state ~= nil
end

function AirControl.start()
	SledClient.Launched:Connect(start)
	-- keys 1-3
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		for _, name in P.Order do
			if input.KeyCode == P[name].Key then
				AirControl.choose(name)
			end
		end
	end)
	player:GetAttributeChangedSignal("RunState"):Connect(function()
		local rs = player:GetAttribute("RunState")
		if rs == "Idle" or rs == "Sledding" then
			stop()
			queued = nil
		end
	end)
end

return AirControl
