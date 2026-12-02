--!strict
-- Builds the map in code: start platform, slope, runout, kicker, launch zone,
-- snowfield with distance lines + signs, and the collision groups.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Track = require(ReplicatedStorage.Shared.Track)
local Groups = require(ReplicatedStorage.Shared.Groups)
local Models = require(ReplicatedStorage.Shared.Models)
local Course = require(ReplicatedStorage.Shared.Course)
local Lighting = game:GetService("Lighting")

local W = Config.World
local SNOW = Color3.fromRGB(240, 246, 255)
local ROCK = Color3.fromRGB(150, 165, 185)
local BANK = Color3.fromRGB(218, 232, 252)
local RED = Color3.fromRGB(230, 45, 55)
local BLUE = Color3.fromRGB(65, 151, 255)
local GOLD = Color3.fromRGB(255, 205, 50)
local THICK = 4

local World = {}

local map: Folder

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = props.Parent or map
	return p
end

-- Height of the ground (parts or terrain) at x, z; 0 if nothing is there.
local function surfaceAt(x: number, z: number): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { Workspace.Terrain, map:FindFirstChild("Snowfield") or map }
	local hit = Workspace:Raycast(Vector3.new(x, 600, z), Vector3.new(0, -700, 0), params)
	return Vector3.new(x, if hit then hit.Position.Y else 0, z)
end

-- A slab whose TOP surface runs along the line a -> b (both at Z = zOffset).
local function slab(name: string, a: Vector3, b: Vector3, width: number, thickness: number, extendEnd: number, extendStart: number, zOffset: number, color: Color3)
	local dir = (b - a).Unit
	local a2 = a - dir * extendStart
	local b2 = b + dir * extendEnd
	local mid = (a2 + b2) / 2 + Vector3.new(0, 0, zOffset)
	local angle = math.atan2(dir.Y, dir.X)
	local top = CFrame.new(mid) * CFrame.Angles(0, 0, angle)
	return part({
		Name = name,
		Size = Vector3.new((b2 - a2).Magnitude, thickness, width),
		CFrame = top * CFrame.new(0, -thickness / 2, 0),
		Material = Enum.Material.Snow,
		Color = color,
	})
end

local function registerGroups()
	-- Collision groups live on WorldRoot (workspace) since Sept 2026; the PhysicsService calls are deprecated.
	for _, name in Groups do
		Workspace:RegisterCollisionGroup(name)
	end
	local function off(a: string, b: string)
		Workspace:CollisionGroupSetCollidable(a, b, false)
	end
	local playerish = { Groups.Players, Groups.Riders, Groups.Ragdolls, Groups.Sleds }
	for _, a in playerish do
		for _, b in playerish do
			off(a, b) -- no player ever bumps another player's body or sled
		end
		off(a, Groups.Debris)
	end
	off(Groups.Riders, "Default") -- only the sled touches the snow while riding
end

local function buildTrack()
	local top = Track.SlopeTop
	local bottom = Track.SlopeBottom

	-- Start platform + cliff under it.
	local platStart = top - Vector3.new(W.PlatformLength, 0, 0)
	slab("Platform", platStart, top, W.SlopeWidth, THICK, 0, 0, 0, SNOW)
	part({
		Name = "Cliff",
		Size = Vector3.new(W.PlatformLength, top.Y - THICK, W.SlopeWidth),
		Position = Vector3.new(top.X - W.PlatformLength / 2, (top.Y - THICK) / 2, 0),
		Material = Enum.Material.Glacier,
		Color = ROCK,
	})

	-- Slope (extended into the runout so the valley has no seam).
	slab("Slope", top, bottom, W.SlopeWidth, THICK, 3, 0, 0, SNOW)
	-- Mountain under the slope: a wedge parallel to the surface + a block under it.
	local h = top.Y - bottom.Y
	local wedgeBase = bottom.Y - 6
	local wedge = Instance.new("WedgePart")
	wedge.Name = "Mountain"
	wedge.Anchored = true
	wedge.Size = Vector3.new(W.SlopeWidth, h, bottom.X)
	-- WedgePart is high at local +Z; turn it so the high side faces -X (the top of the slope).
	wedge.CFrame = CFrame.new(bottom.X / 2, wedgeBase + h / 2, 0) * CFrame.Angles(0, -math.pi / 2, 0)
	wedge.Material = Enum.Material.Glacier
	wedge.Color = ROCK
	wedge.Parent = map
	part({
		Name = "MountainBase",
		Size = Vector3.new(Track.Lip.X, wedgeBase, W.SlopeWidth),
		Position = Vector3.new(Track.Lip.X / 2, wedgeBase / 2, 0),
		Material = Enum.Material.Glacier,
		Color = ROCK,
	})

	-- Runout + kicker.
	slab("Runout", bottom, Track.RunoutEnd, W.SlopeWidth, THICK, 3, 0, 0, SNOW)
	slab("Kicker", Track.RunoutEnd, Track.Lip, W.SlopeWidth, THICK, 0, 0, 0, Color3.fromRGB(200, 225, 255))

	-- Snowbanks along both edges (slope, runout, kicker).
	local up = Vector3.new(0, W.BankHeight, 0)
	for _, side in { -1, 1 } do
		local z = side * (W.SlopeWidth / 2 + 2)
		slab("Bank", top + up, bottom + up, 4, W.BankHeight + THICK, 3, 0, z, BANK)
		slab("Bank", bottom + up, Track.RunoutEnd + up, 4, W.BankHeight + THICK, 3, 0, z, BANK)
		slab("Bank", Track.RunoutEnd + up, Track.Lip + up, 4, W.BankHeight + THICK, 0, 0, z, BANK)
	end

	-- Invisible launch zone at the lip (server checks the root's position against it every frame).
	part({
		Name = "LaunchZone",
		Size = Vector3.new(3, 24, W.SlopeWidth + 10),
		Position = Track.Lip + Vector3.new(-1.5, 8, 0), -- the last 3 studs before the lip
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})

	-- Spawn on the platform.
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(6, 1, 6)
	local spawnPos = Track.SpawnPoint + Vector3.new(0, 0.5, 0)
	spawn.CFrame = CFrame.lookAt(spawnPos, spawnPos + Vector3.xAxis) -- spawn facing down the hill
	spawn.Color = Color3.fromRGB(90, 170, 255)
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.Parent = map
end

local function buildField()
	-- Ground under everything, top at Y = 0: plain snow up to the lip, then one
	-- part per zone (own material, colour and friction; parts max 2048 studs).
	local function ground(name: string, x0: number, x1: number, material: Enum.Material, color: Color3, friction: number)
		local x = x0
		while x < x1 do
			local len = math.min(1000, x1 - x)
			part({
				Name = name,
				Size = Vector3.new(len, THICK, W.FieldWidth),
				Position = Vector3.new(x + len / 2, -THICK / 2, 0),
				Material = material,
				Color = color,
				CustomPhysicalProperties = PhysicalProperties.new(0.9, friction, 0.1, 100, 1),
			})
			x += len
		end
	end
	ground("Snowfield", -W.PlatformLength - 40, Track.Lip.X, Enum.Material.Snow, SNOW, 0.6)
	for i, z in Config.Zones do
		local x0 = Track.Lip.X + z.From
		local nextZone = Config.Zones[i + 1]
		local x1 = if nextZone then Track.Lip.X + nextZone.From else Track.FieldEndX
		ground("Zone_" .. z.Name, x0, x1, z.Material, z.Color, z.Friction)
	end

	-- Distance lines + signs every SignEvery studs past the lip.
	local d = W.SignEvery
	while d <= W.FieldLength do
		local px = Track.Lip.X + d
		local big = d % 250 == 0
		part({
			Name = "Line" .. d,
			Size = Vector3.new(big and 1.5 or 0.8, 0.1, W.FieldWidth * 0.6),
			Position = Vector3.new(px, 0.05, 0),
			Material = Enum.Material.SmoothPlastic,
			Color = big and Color3.fromRGB(230, 70, 70) or Color3.fromRGB(120, 170, 255),
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
		})
		for _, side in { -1, 1 } do
			local sign = part({
				Name = "Sign" .. d,
				Size = Vector3.new(0.6, if big then 7 else 5, if big then 14 else 10),
				Position = Vector3.new(px, if big then 9 else 7, side * (W.FieldWidth * 0.3 + 6)),
				Material = Enum.Material.SmoothPlastic,
				Color = if big then GOLD else BLUE,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
			})
			part({
				Name = "Post",
				Size = Vector3.new(0.8, if big then 6 else 5, 0.8),
				Position = Vector3.new(px, if big then 3 else 2.5, side * (W.FieldWidth * 0.3 + 6)),
				Material = Enum.Material.SmoothPlastic,
				Color = Color3.fromRGB(240, 240, 245),
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = sign,
			})
			local gui = Instance.new("SurfaceGui")
			gui.Face = Enum.NormalId.Left -- faces -X, towards the runner
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud -- otherwise a fixed 800x600 canvas gets stretched
			gui.PixelsPerStud = 40
			gui.Parent = sign
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.Text = d .. "m"
			label.TextScaled = true
			label.Font = Enum.Font.FredokaOne
			label.TextColor3 = Color3.new(1, 1, 1)
			local stroke = Instance.new("UIStroke")
			stroke.Thickness = 5
			stroke.Color = Color3.fromRGB(19, 23, 42)
			stroke.Parent = label
			label.Parent = gui
		end
		d += W.SignEvery
	end
end


-- Thin strip lying on a slab surface (top line a -> b), e.g. kicker stripes.
local function strip(name: string, a: Vector3, b: Vector3, along: number, width: number, color: Color3, material: Enum.Material?)
	local dir = (b - a).Unit
	local angle = math.atan2(dir.Y, dir.X)
	local p = part({
		Name = name,
		Size = Vector3.new(along, 0.12, width),
		CFrame = CFrame.new(a) * CFrame.Angles(0, 0, angle) * CFrame.new(along / 2, 0.06, 0),
		Material = material or Enum.Material.SmoothPlastic,
		Color = color,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	return p
end

local function decorate()
	local top, bottom = Track.SlopeTop, Track.SlopeBottom
	local scenery = Instance.new("Folder")
	scenery.Name = "Scenery"
	scenery.Parent = map
	local rng = Random.new(11)

	-- START arch at the top of the slope (riders pass under it).
	Models.startArch(scenery, top + Vector3.new(-2, 0, 0), W.SlopeWidth, "SLED CRASH")

	-- Gate flags on both snowbanks, alternating red / blue.
	local steps = math.floor(W.SlopeLength / 40)
	for i = 1, steps do
		local t = i / (steps + 1)
		local p = top:Lerp(bottom, t) + Vector3.new(0, W.BankHeight, 0)
		for _, side in { -1, 1 } do
			Models.flag(scenery, p + Vector3.new(0, 0, side * (W.SlopeWidth / 2 + 2)), if i % 2 == 0 then RED else BLUE)
		end
	end

	-- Kicker: yellow chevron stripes and a red lip line.
	local kickLen = (Track.Lip - Track.RunoutEnd).Magnitude
	local kdir = (Track.Lip - Track.RunoutEnd).Unit
	local n = 5
	for i = 0, n - 1 do
		local a = Track.RunoutEnd + kdir * (i * kickLen / n + 1)
		strip("KickStripe", a, Track.Lip, 2, W.SlopeWidth - 6, if i % 2 == 0 then GOLD else Color3.fromRGB(255, 140, 40))
	end
	strip("LipLine", Track.Lip - kdir * 1.5, Track.Lip, 1.5, W.SlopeWidth, RED, Enum.Material.Neon)
	-- Light guide line down the middle of the slope.
	strip("Centerline", top, bottom, (bottom - top).Magnitude, 1, Color3.fromRGB(170, 200, 240))

	-- Pine forest: beside the mountain, around the start and along the snowfield.
	local function plant(x0: number, x1: number, z0: number, z1: number, count: number, scale0: number, scale1: number)
		for _ = 1, count do
			local side = if rng:NextNumber() < 0.5 then -1 else 1
			local pos = surfaceAt(rng:NextNumber(x0, x1), side * rng:NextNumber(z0, z1))
			Models.pine(scenery, pos - Vector3.new(0, 0.5, 0), rng:NextNumber(scale0, scale1), rng)
		end
	end
	plant(-W.PlatformLength - 30, Track.Lip.X, W.SlopeWidth / 2 + 12, W.FieldWidth / 2 - 10, 60, 1.1, 2)
	plant(Track.Lip.X + 20, Track.FieldEndX - 20, W.FieldWidth * 0.3 + 18, W.FieldWidth / 2 - 8, 80, 0.9, 1.6)
end

-- Boost pads on the slope (Course.Pads): yellow pad with two chevrons pointing downhill.
local function buildPads()
	local pads = Instance.new("Folder")
	pads.Name = "BoostPads"
	pads.Parent = map
	local size = Config.Course.PadSize
	for _, cf in Course.Pads do
		part({ Name = "Pad", Size = size, CFrame = cf, Color = GOLD, Material = Enum.Material.Neon, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 0.15, Parent = pads })
		for k = -1, 1, 2 do
			for _, side in { -1, 1 } do
				-- one arm of a ">" chevron
				local arm = cf * CFrame.new(k * 2.2 - 0.6, size.Y / 2 + 0.05, side * 1.7) * CFrame.Angles(0, side * math.rad(40), 0)
				part({ Name = "Chevron", Size = Vector3.new(4.4, 0.12, 0.9), CFrame = arm, Color = Color3.fromRGB(255, 120, 30), Material = Enum.Material.Neon, CanCollide = false, CanQuery = false, CanTouch = false, Parent = pads })
			end
		end
	end
end

-- Zone gates, igloos, ice canyon, crystals, rocks.
local function buildZones()
	local zones = Instance.new("Folder")
	zones.Name = "Zones"
	zones.Parent = map
	local rng = Random.new(23)
	local function zoneRange(name: string): (number, number)
		for i, z in Config.Zones do
			if z.Name == name then
				local nextZone = Config.Zones[i + 1]
				return Track.Lip.X + z.From, if nextZone then Track.Lip.X + nextZone.From else Track.FieldEndX
			end
		end
		return 0, 0
	end
	-- a gate at the start of every zone after the first
	for i, z in Config.Zones do
		if i > 1 then
			Models.startArch(zones, Vector3.new(Track.Lip.X + z.From, 0, 0), 130, string.upper(z.Name), false)
		end
	end
	local side = function(): number
		return if rng:NextNumber() < 0.5 then -1 else 1
	end
	-- Frozen Lake: ice crystals along the shore
	local a, b = zoneRange("Frozen Lake")
	for _ = 1, 26 do
		Models.iceCrystals(zones, Vector3.new(rng:NextNumber(a, b), 0, side() * rng:NextNumber(60, 120)), rng:NextNumber(3, 6), rng)
	end
	-- Igloo Village: igloos on both sides, doors facing the run
	a, b = zoneRange("Igloo Village")
	local x = a + 40
	while x < b - 20 do
		for _, sgn in { -1, 1 } do
			if rng:NextNumber() < 0.8 then
				local z = sgn * rng:NextNumber(62, 120)
				Models.igloo(zones, Vector3.new(x + rng:NextNumber(-15, 15), 0, z), rng:NextNumber(14, 22), Vector3.new(0, 0, -sgn))
			end
		end
		x += 70
	end
	-- Ice Canyon: tall glacier walls and ice arches over the run
	a, b = zoneRange("Ice Canyon")
	x = a
	while x < b do
		for _, sgn in { -1, 1 } do
			local h = rng:NextNumber(35, 80)
			local w = rng:NextNumber(30, 55)
			part({
				Name = "CanyonWall",
				Size = Vector3.new(rng:NextNumber(40, 70), h, w),
				CFrame = CFrame.new(x, h / 2 - 2, sgn * (80 + w / 2)) * CFrame.Angles(0, rng:NextNumber(-0.25, 0.25), 0),
				Material = Enum.Material.Glacier,
				Color = Color3.fromRGB(170, 215, 245):Lerp(Color3.fromRGB(210, 235, 255), rng:NextNumber()),
				Parent = zones,
			})
		end
		x += 50
	end
	for ax = a + 150, b - 100, 300 do
		Models.iceArch(zones, Vector3.new(ax, 0, 0), 55)
	end
	-- rocks scattered along the whole field edge
	for _ = 1, 40 do
		Models.rock(zones, surfaceAt(rng:NextNumber(Track.Lip.X, Track.FieldEndX), side() * rng:NextNumber(55, 190)), rng:NextNumber(4, 9), rng)
	end
end

-- Snowy terrain hills around the course (Roblox Terrain: smooth, cheap to render).
local function buildTerrain()
	local terrain = Workspace.Terrain
	local rng = Random.new(5)
	local function hill(x: number, z: number, r: number, height: number)
		terrain:FillBall(Vector3.new(x, height - r, z), r, Enum.Material.Snow)
	end
	-- beside the mountain (a valley around the slope)
	for x = -40, Track.Lip.X, 70 do
		for _, sgn in { -1, 1 } do
			local r = rng:NextNumber(55, 90)
			local t = math.clamp(1 - x / Track.Lip.X, 0, 1)
			hill(x, sgn * (r + 45), r, 25 + 140 * t * rng:NextNumber(0.6, 1))
		end
	end
	-- rolling hills beyond the field edges, and mountains past the end
	for x = Track.Lip.X, Track.FieldEndX + 200, 110 do
		for _, sgn in { -1, 1 } do
			local r = rng:NextNumber(70, 130)
			hill(x + rng:NextNumber(-30, 30), sgn * (W.FieldWidth / 2 + r * 0.55), r, rng:NextNumber(30, 70))
		end
	end
	for z = -300, 300, 120 do
		hill(Track.FieldEndX + 180, z, rng:NextNumber(120, 180), rng:NextNumber(110, 180))
	end
end

local function lighting()
	-- pcall: a lighting property a script may not set must never stop the map from building
	pcall(function()
		Lighting.ClockTime = 14.5
		Lighting.Brightness = 2.6
		Lighting.Ambient = Color3.fromRGB(110, 125, 150)
		Lighting.OutdoorAmbient = Color3.fromRGB(160, 180, 210)
		Lighting.EnvironmentDiffuseScale = 0.5
		Lighting.EnvironmentSpecularScale = 0.5
		Lighting.GlobalShadows = true
	end)
	local function effect(className: string, props: { [string]: any })
		local e = Lighting:FindFirstChild("SledCrash" .. className) or Instance.new(className)
		e.Name = "SledCrash" .. className
		for k, v in props do
			(e :: any)[k] = v
		end
		e.Parent = Lighting
	end
	effect("Atmosphere", {
		Density = 0.3,
		Offset = 0.15,
		Color = Color3.fromRGB(205, 225, 255),
		Decay = Color3.fromRGB(120, 150, 200),
		Glare = 0.2,
		Haze = 1.4,
	})
	effect("ColorCorrectionEffect", { Saturation = 0.15, Contrast = 0.05, TintColor = Color3.fromRGB(250, 252, 255) })
	effect("BloomEffect", { Intensity = 0.35, Size = 24, Threshold = 1.6 })
	effect("SunRaysEffect", { Intensity = 0.06, Spread = 0.6 })
end

function World.build()
	map = Instance.new("Folder")
	map.Name = "Map"
	map.Parent = Workspace
	registerGroups()
	buildTrack()
	buildField()
	buildTerrain() -- first: trees and rocks are placed on its surface
	decorate()
	buildPads()
	buildZones()
	lighting()
	World.LaunchZone = map:FindFirstChild("LaunchZone") :: Part
end

-- Is this point inside the launch zone?
function World.inLaunchZone(p: Vector3): boolean
	local zone = World.LaunchZone
	local rel = zone.CFrame:PointToObjectSpace(p)
	local half = zone.Size / 2
	return math.abs(rel.X) <= half.X and math.abs(rel.Y) <= half.Y and math.abs(rel.Z) <= half.Z
end

World.LaunchZone = (nil :: any) :: Part

return World
