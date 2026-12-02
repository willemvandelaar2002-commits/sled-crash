--!strict
-- Builds the map in code: start platform, slope, runout, kicker, launch zone,
-- snowfield with distance lines + signs, and the collision groups.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Track = require(ReplicatedStorage.Shared.Track)
local Groups = require(ReplicatedStorage.Shared.Groups)

local W = Config.World
local SNOW = Color3.fromRGB(240, 246, 255)
local ROCK = Color3.fromRGB(150, 165, 185)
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
		slab("Bank", top + up, bottom + up, 4, W.BankHeight + THICK, 3, 0, z, SNOW)
		slab("Bank", bottom + up, Track.RunoutEnd + up, 4, W.BankHeight + THICK, 3, 0, z, SNOW)
		slab("Bank", Track.RunoutEnd + up, Track.Lip + up, 4, W.BankHeight + THICK, 0, 0, z, SNOW)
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
	spawn.Position = Track.SpawnPoint + Vector3.new(0, 0.5, 0)
	spawn.Color = Color3.fromRGB(90, 170, 255)
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.Parent = map
end

local function buildField()
	-- Ground under everything, top at Y = 0 (split: parts max 2048 studs per axis).
	local startX = -W.PlatformLength - 40
	local endX = Track.FieldEndX
	local chunk = 1000
	local x = startX
	while x < endX do
		local len = math.min(chunk, endX - x)
		part({
			Name = "Snowfield",
			Size = Vector3.new(len, THICK, W.FieldWidth),
			Position = Vector3.new(x + len / 2, -THICK / 2, 0),
			Material = Enum.Material.Snow,
			Color = SNOW,
		})
		x += len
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
				Size = Vector3.new(0.5, 5, 10),
				Position = Vector3.new(px, 7, side * (W.FieldWidth * 0.3 + 6)),
				Material = Enum.Material.Wood,
				Color = Color3.fromRGB(120, 80, 50),
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
			})
			part({
				Name = "Post",
				Size = Vector3.new(0.6, 5, 0.6),
				Position = Vector3.new(px, 2.5, side * (W.FieldWidth * 0.3 + 6)),
				Material = Enum.Material.Wood,
				Color = Color3.fromRGB(90, 60, 40),
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Parent = sign,
			})
			local gui = Instance.new("SurfaceGui")
			gui.Face = Enum.NormalId.Left -- faces -X, towards the runner
			gui.PixelsPerStud = 40
			gui.Parent = sign
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.Text = tostring(d)
			label.TextScaled = true
			label.Font = Enum.Font.GothamBlack
			label.TextColor3 = Color3.new(1, 1, 1)
			label.Parent = gui
		end
		d += W.SignEvery
	end
end

function World.build()
	map = Instance.new("Folder")
	map.Name = "Map"
	map.Parent = Workspace
	registerGroups()
	buildTrack()
	buildField()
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
