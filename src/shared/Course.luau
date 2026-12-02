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
