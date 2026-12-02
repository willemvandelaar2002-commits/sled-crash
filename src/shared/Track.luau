--!strict
-- Track geometry, computed from Config.World. Shared so the server (build,
-- launch, distance) and the client (live distance counter, lip check) agree.
--
--   platform -> slope (down) -> runout (flat) -> kicker (up) -> LIP -> gap -> snowfield (Y = 0)

local Config = require(script.Parent.Config)

local W = Config.World
local slope = math.rad(W.SlopeAngle)
local kick = math.rad(W.KickerAngle)

local Track = {}

Track.SlopeTop = Vector3.new(0, W.RunoutY + W.SlopeLength * math.sin(slope), 0)
Track.SlopeBottom = Vector3.new(W.SlopeLength * math.cos(slope), W.RunoutY, 0)
Track.RunoutEnd = Track.SlopeBottom + Vector3.new(W.RunoutLength, 0, 0)
Track.Lip = Track.RunoutEnd + Vector3.new(W.KickerLength * math.cos(kick), W.KickerLength * math.sin(kick), 0)
Track.FieldEndX = Track.Lip.X + W.FieldLength

-- Where the sled starts (on the platform, just before the slope edge).
Track.SledStart = Track.SlopeTop + Vector3.new(-6, Config.Sled.Size.Y / 2 + 0.1, 0)
Track.SpawnPoint = Track.SlopeTop + Vector3.new(-W.PlatformLength + 6, 0, 0)

-- Horizontal distance flown past the lip (0 before the lip).
function Track.distance(position: Vector3): number
	local dx = math.max(0, position.X - Track.Lip.X)
	local dz = position.Z - Track.Lip.Z
	if dx <= 0 then
		return 0
	end
	return math.sqrt(dx * dx + dz * dz)
end

return Track
