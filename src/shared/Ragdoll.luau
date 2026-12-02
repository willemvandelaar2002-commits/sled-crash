--!strict
-- R15 ragdoll (adapted from the vault's "Snippets - Ragdoll").
--
-- Handles both joint kinds: Motor6D and AnimationConstraint (avatar joint upgrade).
-- Server: Ragdoll.build(character) once per spawn. It adds disabled
-- BallSocketConstraints on our own attachments (never the rig's), and
-- NoCollisionConstraints between neighbouring limbs.
-- Both sides: Ragdoll.set(character, true) disables the Motor6Ds (except
-- Root, so HumanoidRootPart stays on LowerTorso and the camera follows the
-- body) and enables the sockets. The server calls it so everyone sees the
-- ragdoll; the owning client calls it at the same moment so its own launch
-- is instant (it simulates its own character).
--
-- The Humanoid state (Physics) is only set on the owning client, see
-- client/SledClient: ChangeState on the server does not stick for players.

local Ragdoll = {}

export type Limit = { axis: Vector3, cone: number, twistMin: number, twistMax: number }

-- Loose on purpose (Willem, 2 Dec: "the character is a little stiff"):
-- wide cones so limbs flop and fold, still short of breaking the body apart.
local LIMITS: { [string]: Limit } = {
	Neck = { axis = Vector3.yAxis, cone = 60, twistMin = -70, twistMax = 70 },
	Waist = { axis = Vector3.yAxis, cone = 50, twistMin = -45, twistMax = 45 },
	LeftShoulder = { axis = -Vector3.yAxis, cone = 140, twistMin = -90, twistMax = 90 },
	RightShoulder = { axis = -Vector3.yAxis, cone = 140, twistMin = -90, twistMax = 90 },
	LeftElbow = { axis = -Vector3.yAxis, cone = 135, twistMin = -15, twistMax = 15 },
	RightElbow = { axis = -Vector3.yAxis, cone = 135, twistMin = -15, twistMax = 15 },
	LeftWrist = { axis = -Vector3.yAxis, cone = 70, twistMin = -40, twistMax = 40 },
	RightWrist = { axis = -Vector3.yAxis, cone = 70, twistMin = -40, twistMax = 40 },
	LeftHip = { axis = -Vector3.yAxis, cone = 110, twistMin = -50, twistMax = 50 },
	RightHip = { axis = -Vector3.yAxis, cone = 110, twistMin = -50, twistMax = 50 },
	LeftKnee = { axis = -Vector3.yAxis, cone = 130, twistMin = -10, twistMax = 10 },
	RightKnee = { axis = -Vector3.yAxis, cone = 130, twistMin = -10, twistMax = 10 },
	LeftAnkle = { axis = -Vector3.yAxis, cone = 50, twistMin = -25, twistMax = 25 },
	RightAnkle = { axis = -Vector3.yAxis, cone = 50, twistMin = -25, twistMax = 25 },
}
local DEFAULT: Limit = { axis = -Vector3.yAxis, cone = 45, twistMin = -20, twistMax = 20 } -- R6 / unknown joints

local SOCKET_PREFIX = "Ragdoll_"

local function perpendicular(v: Vector3): Vector3
	local p = v:Cross(Vector3.zAxis)
	if p.Magnitude < 1e-3 then
		p = v:Cross(Vector3.xAxis)
	end
	return p.Unit
end

local function isRootJoint(m: Instance): boolean
	return m.Name == "Root" or m.Name == "RootJoint"
end

-- A body joint: classic Motor6D, or AnimationConstraint (Roblox's avatar joint
-- upgrade swaps Motor6Ds for these at runtime; same names, they hold the limbs
-- just as rigidly). Returns part0, part1 and the joint's offset in each part.
local function jointInfo(j: Instance): (BasePart?, BasePart?, CFrame?, CFrame?)
	if j:IsA("Motor6D") then
		return j.Part0, j.Part1, j.C0, j.C1
	elseif j:IsA("AnimationConstraint") then
		local a0, a1 = j.Attachment0, j.Attachment1
		if a0 and a1 and a0.Parent and a1.Parent and a0.Parent:IsA("BasePart") and a1.Parent:IsA("BasePart") then
			return a0.Parent :: BasePart, a1.Parent :: BasePart, a0.CFrame, a1.CFrame
		end
	end
	return nil, nil, nil, nil
end

local function isJoint(d: Instance): boolean
	return (d:IsA("Motor6D") or d:IsA("AnimationConstraint")) and not isRootJoint(d)
end

function Ragdoll.build(character: Model)
	if character:GetAttribute("RagdollBuilt") then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.BreakJointsOnDeath = false
		humanoid.RequiresNeck = false -- a disabled neck must not kill a living ragdoll
	end
	for _, j in character:GetDescendants() do
		if not isJoint(j) then
			continue
		end
		local p0, p1, c0, c1 = jointInfo(j)
		if not (p0 and p1 and c0 and c1) or p1:FindFirstChild(SOCKET_PREFIX .. j.Name) then
			continue
		end
		local lim = LIMITS[j.Name] or DEFAULT
		local a0 = Instance.new("Attachment")
		a0.Name = "RagdollA0_" .. j.Name
		a0.Position = (c0 :: CFrame).Position
		a0.Axis = lim.axis
		a0.SecondaryAxis = perpendicular(lim.axis)
		a0.Parent = p0
		local a1 = Instance.new("Attachment")
		a1.Name = "RagdollA1_" .. j.Name
		a1.Position = (c1 :: CFrame).Position
		a1.Axis = lim.axis
		a1.SecondaryAxis = perpendicular(lim.axis)
		a1.Parent = p1
		local s = Instance.new("BallSocketConstraint")
		s.Name = SOCKET_PREFIX .. j.Name
		s.Attachment0, s.Attachment1 = a0, a1
		s.LimitsEnabled = true
		s.UpperAngle = lim.cone
		s.TwistLimitsEnabled = true
		s.TwistLowerAngle = lim.twistMin
		s.TwistUpperAngle = lim.twistMax
		s.Enabled = false
		s.Parent = p1
		local nc = Instance.new("NoCollisionConstraint")
		nc.Part0, nc.Part1 = p0, p1
		nc.Parent = p1
	end
	character:SetAttribute("RagdollBuilt", true)
end

-- Toggle the ragdoll. Safe to call on server and owning client; idempotent.
function Ragdoll.set(character: Model, on: boolean)
	local motors: { [string]: { Instance } } = {}
	local sockets: { BallSocketConstraint } = {}
	for _, d in character:GetDescendants() do
		if isJoint(d) then
			motors[d.Name] = motors[d.Name] or {}
			table.insert(motors[d.Name], d)
		elseif d:IsA("BallSocketConstraint") and string.sub(d.Name, 1, #SOCKET_PREFIX) == SOCKET_PREFIX then
			table.insert(sockets, d)
		end
	end
	for _, s in sockets do
		s.Enabled = on
		for _, m in motors[string.sub(s.Name, #SOCKET_PREFIX + 1)] or {} do
			(m :: any).Enabled = not on -- Motor6D and AnimationConstraint both have Enabled
		end
	end
	-- Limbs collide with the world while ragdolled (R15 limbs default to CanCollide = false).
	for _, d in character:GetChildren() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			d.CanCollide = on
		end
	end
end

return Ragdoll
