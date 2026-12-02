--!strict
-- ~30 snowmen / presents / Christmas trees (built by Models) on the snowfield. Intact ones are anchored
-- and CanCollide = false, so they never stop a runner dead; the server checks
-- each runner's and sled's path every frame (a swept point vs. radius test,
-- so fast flyers cannot skip through between frames). On a hit: unanchor,
-- push the pieces outward, pay coins to the runner, respawn after 20 s.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Track = require(ReplicatedStorage.Shared.Track)
local Groups = require(ReplicatedStorage.Shared.Groups)
local Models = require(ReplicatedStorage.Shared.Models)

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

local function pickKind(rng: Random): string
	local total = 0
	for _, k in B.Kinds do
		total += k.Weight
	end
	local roll = rng:NextNumber() * total
	for name, k in B.Kinds do
		if k.Weight <= 0 then
			continue -- special kinds (gold presents) are placed separately
		end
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
	local function free(base: Vector3): boolean
		for _, p in placed do
			if (p - base).Magnitude < B.MinSpacing then
				return false
			end
		end
		return true
	end
	local function place(base: Vector3, kind: string)
		table.insert(placed, base)
		local m = Instance.new("Model")
		m.Name = kind
		if kind == "Snowman" then
			Models.snowman(m, base)
		elseif kind == "Present" then
			Models.present(m, base, rng)
		elseif kind == "GoldPresent" then
			Models.goldPresent(m, base, rng)
		else
			Models.christmasTree(m, base, rng)
		end
		m.Parent = folder
		local parts: { [BasePart]: CFrame } = {}
		for _, d in m:GetDescendants() do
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
	-- Gold presents first, far out (the furthest zones pay best).
	local gold = 0
	while gold < B.GoldCount and tries < 2000 do
		tries += 1
		local base = Vector3.new(Track.Lip.X + rng:NextNumber(B.GoldFrom, B.LastX + 150), 0, rng:NextNumber(-B.SpreadZ, B.SpreadZ))
		if free(base) then
			place(base, "GoldPresent")
			gold += 1
		end
	end
	local normal = 0
	while normal < B.Count and tries < 4000 do
		tries += 1
		local base = Vector3.new(Track.Lip.X + rng:NextNumber(B.FirstX, B.LastX), 0, rng:NextNumber(-B.SpreadZ, B.SpreadZ))
		if free(base) then
			place(base, pickKind(rng))
			normal += 1
		end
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

export type Hit = { kind: string, coins: number, zone: number, position: Vector3 }

-- Check a moving point (last frame -> this frame). Returns what it smashed.
function Breakables.sweep(from: Vector3, to: Vector3, dt: number): { Hit }
	local hits: { Hit } = {}
	local vel = if dt > 0 then (to - from) / dt else Vector3.zero
	for _, e in entries do
		if e.broken then
			continue
		end
		if segmentDistance(from, to, e.center) <= e.radius + B.HitMargin then
			smash(e, vel)
			local zone = Config.zoneMultiplier(e.center.X - Track.Lip.X)
			table.insert(hits, { kind = e.kind, coins = math.floor(B.Kinds[e.kind].Coins * zone), zone = zone, position = e.center })
		end
	end
	return hits
end

return Breakables
