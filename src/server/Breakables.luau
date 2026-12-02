--!strict
-- ~30 snowmen / presents / trees on the snowfield. Intact ones are anchored
-- and CanCollide = false, so they never stop a runner dead; the server checks
-- each runner's and sled's path every frame (a swept point vs. radius test,
-- so fast flyers cannot skip through between frames). On a hit: unanchor,
-- push the pieces outward, pay coins to the runner, respawn after 20 s.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Track = require(ReplicatedStorage.Shared.Track)
local Groups = require(ReplicatedStorage.Shared.Groups)

local B = Config.Breakables

type Entry = {
	model: Model,
	kind: string,
	center: Vector3,
	radius: number,
	broken: boolean,
	parts: { [BasePart]: CFrame },
}

local Breakables = {}
local entries: { Entry } = {}
local folder: Folder

local function piece(model: Model, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

local BUILDERS: { [string]: (Model, Vector3) -> () } = {
	Snowman = function(m, base)
		local white = Color3.fromRGB(250, 250, 255)
		piece(m, Enum.PartType.Ball, Vector3.one * 5, CFrame.new(base + Vector3.new(0, 2.5, 0)), white, Enum.Material.Snow)
		piece(m, Enum.PartType.Ball, Vector3.one * 3.6, CFrame.new(base + Vector3.new(0, 6.3, 0)), white, Enum.Material.Snow)
		piece(m, Enum.PartType.Ball, Vector3.one * 2.4, CFrame.new(base + Vector3.new(0, 9.2, 0)), white, Enum.Material.Snow)
		piece(m, Enum.PartType.Block, Vector3.new(1.2, 0.3, 0.3), CFrame.new(base + Vector3.new(-1.6, 9.2, 0)), Color3.fromRGB(255, 140, 30))
	end,
	Present = function(m, base)
		local colors = { Color3.fromRGB(220, 50, 60), Color3.fromRGB(60, 120, 230), Color3.fromRGB(60, 180, 90), Color3.fromRGB(170, 80, 220) }
		local box = colors[math.random(1, #colors)]
		local gold = Color3.fromRGB(255, 205, 60)
		local c = CFrame.new(base + Vector3.new(0, 2, 0)) * CFrame.Angles(0, math.rad(math.random(0, 90)), 0)
		piece(m, Enum.PartType.Block, Vector3.one * 4, c, box)
		piece(m, Enum.PartType.Block, Vector3.new(4.2, 4.2, 0.6), c, gold)
		piece(m, Enum.PartType.Block, Vector3.new(0.6, 4.2, 4.2), c, gold)
		piece(m, Enum.PartType.Block, Vector3.new(1.4, 0.8, 1.4), c * CFrame.new(0, 2.4, 0), gold)
	end,
	Tree = function(m, base)
		local green = Color3.fromRGB(40, 120, 60)
		piece(m, Enum.PartType.Block, Vector3.new(1.4, 3, 1.4), CFrame.new(base + Vector3.new(0, 1.5, 0)), Color3.fromRGB(100, 65, 35), Enum.Material.Wood)
		local sizes = { 6.5, 5, 3.5 }
		for i, s in sizes do
			local y = 3 + (i - 1) * 2.6 + 1.2
			piece(m, Enum.PartType.Block, Vector3.new(s, 2.4, s), CFrame.new(base + Vector3.new(0, y, 0)) * CFrame.Angles(0, math.rad(45 * i), 0), green, Enum.Material.Grass)
		end
	end,
}

local function pickKind(rng: Random): string
	local total = 0
	for _, k in B.Kinds do
		total += k.Weight
	end
	local roll = rng:NextNumber() * total
	for name, k in B.Kinds do
		roll -= k.Weight
		if roll <= 0 then
			return name
		end
	end
	return "Snowman"
end

function Breakables.build()
	folder = Instance.new("Folder")
	folder.Name = "Breakables"
	folder.Parent = Workspace
	local rng = Random.new(B.Seed)
	local placed: { Vector3 } = {}
	local tries = 0
	while #entries < B.Count and tries < 2000 do
		tries += 1
		local base = Vector3.new(Track.Lip.X + rng:NextNumber(B.FirstX, B.LastX), 0, rng:NextNumber(-B.SpreadZ, B.SpreadZ))
		local ok = true
		for _, p in placed do
			if (p - base).Magnitude < B.MinSpacing then
				ok = false
				break
			end
		end
		if not ok then
			continue
		end
		table.insert(placed, base)
		local kind = pickKind(rng)
		local m = Instance.new("Model")
		m.Name = kind
		BUILDERS[kind](m, base)
		m.Parent = folder
		local parts: { [BasePart]: CFrame } = {}
		for _, d in m:GetChildren() do
			if d:IsA("BasePart") then
				parts[d] = d.CFrame
			end
		end
		table.insert(entries, {
			model = m,
			kind = kind,
			center = base + Vector3.new(0, 4, 0),
			radius = B.Kinds[kind].Radius,
			broken = false,
			parts = parts,
		})
	end
end

local function restore(e: Entry)
	for p, cf in e.parts do
		p.Anchored = true
		p.CanCollide = false
		p.CollisionGroup = "Default"
		p.AssemblyLinearVelocity = Vector3.zero
		p.AssemblyAngularVelocity = Vector3.zero
		p.CFrame = cf
	end
	e.broken = false
end

local function smash(e: Entry, hitVelocity: Vector3)
	e.broken = true -- debounce: one payout per object until it respawns
	for p in e.parts do
		p.Anchored = false
		p.CanCollide = true
		p.CollisionGroup = Groups.Debris
		p:SetNetworkOwner(nil) -- server-owned, so the impulse is not lost to an ownership hand-off
		local out = (p.Position - e.center) * Vector3.new(1, 0, 1)
		out = if out.Magnitude > 0.01 then out.Unit else Vector3.new(math.random() - 0.5, 0, math.random() - 0.5).Unit
		local v = out * B.Impulse + Vector3.new(0, B.Impulse * 0.8, 0) + hitVelocity * 0.3
		p:ApplyImpulse(v * p.AssemblyMass)
	end
	task.delay(B.RespawnTime, restore, e)
end

-- Closest distance from point c to segment a-b.
local function segmentDistance(a: Vector3, b: Vector3, c: Vector3): number
	local ab = b - a
	local len2 = ab:Dot(ab)
	if len2 < 1e-6 then
		return (c - a).Magnitude
	end
	local t = math.clamp((c - a):Dot(ab) / len2, 0, 1)
	return (a + ab * t - c).Magnitude
end

-- Check a moving point (last frame -> this frame). Returns coins and count smashed.
function Breakables.sweep(from: Vector3, to: Vector3, dt: number): (number, number)
	local coins, count = 0, 0
	local vel = if dt > 0 then (to - from) / dt else Vector3.zero
	for _, e in entries do
		if e.broken then
			continue
		end
		if segmentDistance(from, to, e.center) <= e.radius + B.HitMargin then
			smash(e, vel)
			coins += B.Kinds[e.kind].Coins
			count += 1
		end
	end
	return coins, count
end

return Breakables
