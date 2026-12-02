--!strict
-- Where the coin trails and boost pads are on the slope (from Config.Course).
-- Shared: the client draws them, the server pays for them.

local Config = require(script.Parent.Config)
local Track = require(script.Parent.Track)

local Co = Config.Course

local Course = {}

local dir = (Track.SlopeBottom - Track.SlopeTop).Unit
local normal = Vector3.new(-dir.Y, dir.X, 0) -- up out of the slope surface
if normal.Y < 0 then
	normal = -normal
end
Course.Normal = normal
Course.Dir = dir

local function onSlope(t: number, z: number, height: number): Vector3
	return Track.SlopeTop:Lerp(Track.SlopeBottom, t) + Vector3.new(0, 0, z) + normal * height
end

-- Coin centres, in a fixed order (index = coin id).
Course.Coins = {} :: { Vector3 }
for _, trail in Co.Trails do
	local length = (trail.to - trail.from) * Config.World.SlopeLength
	local n = math.max(1, math.floor(length / Co.CoinSpacing))
	for i = 0, n do
		local t = trail.from + (trail.to - trail.from) * i / n
		local z = trail.z + trail.wave * math.sin(i * 0.45)
		table.insert(Course.Coins, onSlope(t, z, 2.8))
	end
end

-- Snowfield coin trails, appended to the same list (so ids and pickup code are shared).
-- Course.Value[i] = what coin i pays; Course.FieldFirst = index of the first field coin.
local F = Config.Field
Course.Value = {} :: { number }
for i = 1, #Course.Coins do
	Course.Value[i] = Co.CoinValue
end
Course.FieldFirst = #Course.Coins + 1
do
	local rng = Random.new(77)
	local x = Track.Lip.X + 80
	while x < Track.FieldEndX - 150 do
		local z = rng:NextNumber(-110, 110)
		local drift = rng:NextNumber(-1.2, 1.2) -- sideways studs per coin
		local high = rng:NextNumber() < 0.5 -- an arc to fly through, or a low line to slide through
		for i = 0, F.CoinsPerTrail - 1 do
			local t = i / (F.CoinsPerTrail - 1)
			local y = if high then 4 + 12 * math.sin(math.pi * t) else 2.8
			local pos = Vector3.new(x + i * F.CoinSpacing, y, z + drift * i)
			table.insert(Course.Coins, pos)
			table.insert(Course.Value, math.floor(F.CoinValue * Config.zoneMultiplier(Track.distance(pos)) + 0.5))
		end
		x += F.CoinEvery * rng:NextNumber(0.8, 1.2)
	end
end
-- Snowfield bounce pads (centres on the ground), sorted by X.
Course.FieldPads = {} :: { Vector3 }
do
	local rng = Random.new(91)
	local x = Track.Lip.X + 220
	while x < Track.FieldEndX - 200 do
		table.insert(Course.FieldPads, Vector3.new(x, 0, rng:NextNumber(-65, 65)))
		x += F.PadEvery * rng:NextNumber(0.85, 1.15)
	end
end

-- Is a point on a field pad (anywhere up to a few studs above it)? `slack` widens
-- the check (the server sees positions in bursts, so it looks a little wider).
function Course.fieldPadAt(position: Vector3, slack: number?): number?
	local extra = slack or 0
	if position.Y > 9 + extra then
		return nil
	end
	local r = F.PadRadius + extra
	for i, c in Course.FieldPads do
		local dx, dz = position.X - c.X, position.Z - c.Z
		if dx * dx + dz * dz <= r * r then
			return i
		end
	end
	return nil
end

-- Boost pads: CFrame lying on the slope (X = downhill, Y = out of the surface).
Course.Pads = {} :: { CFrame }
for _, p in Co.Pads do
	local pos = onSlope(p.t, p.z, Co.PadSize.Y / 2)
	table.insert(Course.Pads, CFrame.fromMatrix(pos, dir, normal))
end

-- Is a point over a pad (a little above it counts)?
function Course.padAt(position: Vector3): number?
	for i, cf in Course.Pads do
		local rel = cf:PointToObjectSpace(position)
		if math.abs(rel.X) <= Co.PadSize.X / 2 and math.abs(rel.Z) <= Co.PadSize.Z / 2 and rel.Y > -2 and rel.Y < 7 then
			return i
		end
	end
	return nil
end

return Course
