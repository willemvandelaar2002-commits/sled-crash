--!strict
-- Models. The imported mesh models (Willem's asset pack, Dec 2026) live in
-- ReplicatedStorage.Assets (saved in the place, not in Rojo); every builder
-- uses its mesh when it's there and falls back to a part-built version when
-- it isn't, so a missing asset never breaks the game.
-- Everything faces -X (towards the runner coming down the hill).

local Models = {}

local C = Color3.fromRGB
local SMOOTH = Enum.Material.SmoothPlastic

export type PartProps = { [string]: any }

-- An anchored, non-colliding decoration part.
function Models.part(parent: Instance, shape: Enum.PartType | string, size: Vector3, cf: CFrame, color: Color3, props: PartProps?): BasePart
	local p: BasePart
	if shape == "Wedge" then
		p = Instance.new("WedgePart")
	else
		local part = Instance.new("Part")
		part.Shape = shape :: Enum.PartType
		p = part
	end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = SMOOTH
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for k, v in props do
			(p :: any)[k] = v
		end
	end
	p.Parent = parent
	return p
end
local part = Models.part

-- A fresh copy of an imported model from ReplicatedStorage.Assets, or nil.
function Models.asset(name: string?): Model?
	if not name then
		return nil
	end
	local folder = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
	local src = folder and folder:FindFirstChild(name)
	if src and src:IsA("Model") then
		return src:Clone()
	end
	return nil
end

function Models.hasAsset(name: string): boolean
	local folder = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
	return folder ~= nil and folder:FindFirstChild(name) ~= nil
end

-- Set the same properties on every part of a model.
local function eachPart(m: Instance, props: PartProps)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			for k, v in props do
				(d :: any)[k] = v
			end
		end
	end
end

-- Scale a model by `k` relative to its current size.
local function scaleBy(m: Model, k: number)
	if math.abs(k - 1) > 1e-3 then
		m:ScaleTo(m:GetScale() * k)
	end
end

-- Vertical cylinder (Roblox cylinders run along X).
local function cylinder(parent: Instance, height: number, diameter: number, center: Vector3, color: Color3, props: PartProps?): BasePart
	return part(parent, Enum.PartType.Cylinder, Vector3.new(height, diameter, diameter), CFrame.new(center) * CFrame.Angles(0, 0, math.pi / 2), color, props)
end

-- A four-sided pyramid tier out of 4 wedges (high side towards the centre).
local function tier(parent: Instance, base: Vector3, width: number, height: number, color: Color3, props: PartProps?)
	for _, d in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
		local pos = base + d * (width / 4) + Vector3.new(0, height / 2, 0)
		part(parent, "Wedge", Vector3.new(width, height, width / 2), CFrame.lookAt(pos, pos + d), color, props)
	end
end

------------------------------------------------------------------ sled

-- Dresses the (invisible) physics base as one of the sled types (Config.SledTypes):
-- shared runners + struts, then a body per Style. All massless, non-colliding,
-- welded to the base. `look` = { Style, Color, Trim }.
local function sledEffects(base: BasePart, style: string)
	local C3 = C
	if style == "Rocket" then
		local att = Instance.new("Attachment")
		att.Position = Vector3.new(-base.Size.X / 2 - 0.8, 0.75, 0)
		att.Parent = base
		local fire = Instance.new("ParticleEmitter")
		fire.Texture = "rbxasset://textures/particles/fire_main.dds"
		fire.Color = ColorSequence.new(C3(255, 200, 80), C3(255, 80, 30))
		fire.Size = NumberSequence.new(0.8, 0.1)
		fire.Lifetime = NumberRange.new(0.15, 0.3)
		fire.Speed = NumberRange.new(6, 10)
		fire.EmissionDirection = Enum.NormalId.Left
		fire.Rate = 60
		fire.LightEmission = 1
		fire.Parent = att
	elseif style == "Gold" then
		local att = Instance.new("Attachment")
		att.Parent = base
		local sparkle = Instance.new("ParticleEmitter")
		sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparkle.Color = ColorSequence.new(C3(255, 230, 120))
		sparkle.Size = NumberSequence.new(0.4, 0)
		sparkle.Lifetime = NumberRange.new(0.5, 1)
		sparkle.Speed = NumberRange.new(1, 3)
		sparkle.SpreadAngle = Vector2.new(180, 180)
		sparkle.Rate = 20
		sparkle.LightEmission = 1
		sparkle.Parent = att
	end
end

function Models.dressSled(base: BasePart, look: { [string]: any })
	-- imported mesh: bottom-centre pivot, front -Z; the sled runs along +X
	local mesh = Models.asset(look.Asset)
	if mesh then
		eachPart(mesh, { Anchored = base.Anchored, Massless = true, CanCollide = false, CanQuery = false, CanTouch = false, CollisionGroup = base.CollisionGroup })
		mesh:PivotTo(base.CFrame * CFrame.new(0, -base.Size.Y / 2, 0) * CFrame.Angles(0, math.pi / 2, 0))
		for _, d in mesh:GetDescendants() do
			if d:IsA("BasePart") then
				local w = Instance.new("WeldConstraint")
				w.Part0 = base
				w.Part1 = d
				w.Parent = d
			end
		end
		mesh.Parent = base
		sledEffects(base, look.Style or "")
		return
	end
	local s = base.Size
	local cf = base.CFrame
	local function add(shape: Enum.PartType | string, size: Vector3, offset: CFrame, c: Color3, material: Enum.Material?, extra: PartProps?): BasePart
		local p = part(base, shape, size, cf * offset, c, {
			Anchored = false,
			Massless = true,
			CanQuery = false,
			CollisionGroup = base.CollisionGroup,
			Material = material or SMOOTH,
		})
		if extra then
			for k, v in extra do
				(p :: any)[k] = v
			end
		end
		local w = Instance.new("WeldConstraint")
		w.Part0 = base
		w.Part1 = p
		w.Parent = p
		return p
	end
	local style = look.Style or "Wood"
	local color, trim = look.Color, look.Trim
	local gold = style == "Gold"
	local metal = if gold then C(255, 215, 90) else C(60, 64, 78)
	local metalMat = if gold then Enum.Material.Foil else Enum.Material.Metal

	-- runners + struts + front curls (every sled)
	for _, z in { -s.Z / 2 + 0.25, s.Z / 2 - 0.25 } do
		add(Enum.PartType.Block, Vector3.new(s.X + 0.4, 0.22, 0.3), CFrame.new(0.1, -0.29, z), metal, metalMat)
		for _, x in { -s.X / 2 + 0.8, 0, s.X / 2 - 1 } do
			add(Enum.PartType.Block, Vector3.new(0.25, 0.35, 0.25), CFrame.new(x, -0.05, z), metal, metalMat)
		end
		add(Enum.PartType.Cylinder, Vector3.new(0.3, 1.1, 1.1), CFrame.new(s.X / 2 + 0.35, 0.15, z) * CFrame.Angles(0, math.pi / 2, 0), metal, metalMat)
	end

	if style == "Bob" then
		-- a closed shell with a rounded nose and a stripe
		add(Enum.PartType.Block, Vector3.new(s.X - 0.4, 0.9, s.Z), CFrame.new(-0.2, 0.45, 0), color)
		for _, z in { -s.Z / 2 + 0.12, s.Z / 2 - 0.12 } do
			add(Enum.PartType.Block, Vector3.new(s.X - 1.6, 0.7, 0.24), CFrame.new(-0.6, 1.2, z), color)
			add(Enum.PartType.Block, Vector3.new(s.X - 1.6, 0.2, 0.26), CFrame.new(-0.6, 1.0, z), trim)
		end
		add(Enum.PartType.Ball, Vector3.new(2.2, 1.6, s.Z), CFrame.new(s.X / 2 - 0.4, 0.7, 0), color)
		add(Enum.PartType.Block, Vector3.new(0.5, 0.9, s.Z), CFrame.new(-s.X / 2 + 0.25, 1.1, 0), color)
		return
	end

	-- plank / panel deck
	local deckMat = if style == "Wood" then Enum.Material.Wood else SMOOTH
	for i = -1, 1 do
		local c = if i == 0 then (if style == "Wood" then color:Lerp(Color3.new(1, 1, 1), 0.12) else trim) else color
		add(Enum.PartType.Block, Vector3.new(s.X - 0.6, 0.28, s.Z / 3 - 0.08), CFrame.new(-0.2, 0.2, i * s.Z / 3), c, if gold then Enum.Material.Foil else deckMat)
	end
	-- curled front board
	add("Wedge", Vector3.new(s.Z - 0.1, 0.9, 1.2), CFrame.new(s.X / 2 - 0.2, 0.6, 0) * CFrame.Angles(0, math.pi / 2, 0), color, if gold then Enum.Material.Foil else deckMat)
	-- side rails
	for _, z in { -s.Z / 2 + 0.1, s.Z / 2 - 0.1 } do
		add(Enum.PartType.Block, Vector3.new(s.X - 1.4, 0.2, 0.2), CFrame.new(-0.4, 0.55, z), trim, if style == "Wood" then Enum.Material.Wood else SMOOTH)
	end

	if style == "Wood" then
		add(Enum.PartType.Block, Vector3.new(0.15, 0.15, s.Z - 0.4), CFrame.new(s.X / 2 + 0.2, 1.05, 0), C(235, 205, 120))
	elseif style == "Racer" then
		-- windshield + fins
		add(Enum.PartType.Block, Vector3.new(0.15, 0.8, s.Z - 0.6), CFrame.new(s.X / 2 - 0.9, 0.95, 0) * CFrame.Angles(0, 0, -0.5), C(170, 220, 255), SMOOTH, { Transparency = 0.4 })
		for _, z in { -s.Z / 2 + 0.2, s.Z / 2 - 0.2 } do
			add("Wedge", Vector3.new(0.15, 0.9, 1.2), CFrame.new(-s.X / 2 + 0.6, 0.8, z) * CFrame.Angles(0, -math.pi / 2, 0), trim)
		end
	elseif style == "Rocket" then
		-- twin boosters with glowing exhaust
		for _, z in { -0.75, 0.75 } do
			add(Enum.PartType.Cylinder, Vector3.new(2.2, 0.9, 0.9), CFrame.new(-s.X / 2 + 0.6, 0.75, z), C(200, 205, 215), Enum.Material.Metal)
			add(Enum.PartType.Cylinder, Vector3.new(0.3, 0.7, 0.7), CFrame.new(-s.X / 2 - 0.55, 0.75, z), trim, Enum.Material.Neon)
		end
		local att = Instance.new("Attachment")
		att.Position = Vector3.new(-s.X / 2 - 0.8, 0.75, 0)
		att.Parent = base
		local fire = Instance.new("ParticleEmitter")
		fire.Texture = "rbxasset://textures/particles/fire_main.dds"
		fire.Color = ColorSequence.new(C(255, 200, 80), C(255, 80, 30))
		fire.Size = NumberSequence.new(0.8, 0.1)
		fire.Lifetime = NumberRange.new(0.15, 0.3)
		fire.Speed = NumberRange.new(6, 10)
		fire.EmissionDirection = Enum.NormalId.Left -- out of the back (-X)
		fire.Rate = 60
		fire.LightEmission = 1
		fire.Parent = att
	elseif gold then
		local att = Instance.new("Attachment")
		att.Parent = base
		local sparkle = Instance.new("ParticleEmitter")
		sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparkle.Color = ColorSequence.new(C(255, 230, 120))
		sparkle.Size = NumberSequence.new(0.4, 0)
		sparkle.Lifetime = NumberRange.new(0.5, 1)
		sparkle.Speed = NumberRange.new(1, 3)
		sparkle.SpreadAngle = Vector2.new(180, 180)
		sparkle.Rate = 20
		sparkle.LightEmission = 1
		sparkle.Parent = att
	end
end

------------------------------------------------------------------ breakables

local function snowmanParts(m: Model, base: Vector3)
	local white = C(250, 252, 255)
	local snow = { Material = Enum.Material.Snow }
	part(m, Enum.PartType.Ball, Vector3.one * 5, CFrame.new(base + Vector3.new(0, 2.5, 0)), white, snow)
	part(m, Enum.PartType.Ball, Vector3.one * 3.6, CFrame.new(base + Vector3.new(0, 6.3, 0)), white, snow)
	part(m, Enum.PartType.Ball, Vector3.one * 2.5, CFrame.new(base + Vector3.new(0, 9.2, 0)), white, snow)
	local coal = C(30, 32, 40)
	for _, z in { -0.42, 0.42 } do
		part(m, Enum.PartType.Ball, Vector3.one * 0.38, CFrame.new(base + Vector3.new(-1.08, 9.5, z)), coal)
	end
	for _, y in { 5.6, 6.6 } do
		part(m, Enum.PartType.Ball, Vector3.one * 0.42, CFrame.new(base + Vector3.new(-1.72, y, 0)), coal)
	end
	part(m, Enum.PartType.Ball, Vector3.one * 0.5, CFrame.new(base + Vector3.new(-2.45, 3.2, 0)), coal)
	-- carrot nose (a cylinder along X, pointing at the runner)
	part(m, Enum.PartType.Cylinder, Vector3.new(1.4, 0.36, 0.36), CFrame.new(base + Vector3.new(-1.75, 9.15, 0)), C(255, 140, 30))
	-- scarf with a hanging end
	local red = C(220, 40, 50)
	cylinder(m, 0.55, 3, base + Vector3.new(0, 8.05, 0), red)
	part(m, Enum.PartType.Block, Vector3.new(0.3, 1.6, 0.7), CFrame.new(base + Vector3.new(-1.35, 7.3, 0.7)) * CFrame.Angles(0, 0, 0.25), red)
	-- top hat
	cylinder(m, 0.22, 3, base + Vector3.new(0, 10.35, 0), coal)
	cylinder(m, 1.6, 1.8, base + Vector3.new(0, 11.2, 0), coal)
	cylinder(m, 0.32, 1.86, base + Vector3.new(0, 10.6, 0), red)
	-- stick arms
	local stick = C(110, 70, 40)
	part(m, Enum.PartType.Block, Vector3.new(0.25, 0.25, 3), CFrame.new(base + Vector3.new(0, 7, 2.7)) * CFrame.Angles(-0.5, 0, 0), stick)
	part(m, Enum.PartType.Block, Vector3.new(0.25, 0.25, 3), CFrame.new(base + Vector3.new(0, 7, -2.7)) * CFrame.Angles(0.5, 0, 0), stick)
end

local PRESENT_COLORS = { C(230, 50, 60), C(65, 140, 255), C(60, 190, 95), C(170, 80, 230), C(255, 150, 40) }
local function presentParts(m: Model, base: Vector3, rng: Random)
	local size = rng:NextNumber(3.6, 4.8)
	local box = PRESENT_COLORS[rng:NextInteger(1, #PRESENT_COLORS)]
	local ribbon = if rng:NextNumber() < 0.5 then C(255, 215, 60) else C(250, 250, 255)
	local c = CFrame.new(base + Vector3.new(0, size / 2, 0)) * CFrame.Angles(0, math.rad(rng:NextNumber(0, 90)), 0)
	part(m, Enum.PartType.Block, Vector3.one * size, c, box)
	part(m, Enum.PartType.Block, Vector3.new(size + 0.15, size + 0.15, 0.7), c, ribbon)
	part(m, Enum.PartType.Block, Vector3.new(0.7, size + 0.15, size + 0.15), c, ribbon)
	-- bow: two loops and a knot
	local top = c * CFrame.new(0, size / 2 + 0.45, 0)
	part(m, Enum.PartType.Ball, Vector3.new(1.6, 0.9, 0.7), top * CFrame.new(-0.6, 0, 0) * CFrame.Angles(0, 0, 0.5), ribbon)
	part(m, Enum.PartType.Ball, Vector3.new(1.6, 0.9, 0.7), top * CFrame.new(0.6, 0, 0) * CFrame.Angles(0, 0, -0.5), ribbon)
	part(m, Enum.PartType.Ball, Vector3.one * 0.7, top, ribbon)
end

-- Rare gold present far out: shiny, glowing ribbon, sparkles.
local function goldPresentParts(m: Model, base: Vector3, rng: Random)
	local size = 4.6
	local c = CFrame.new(base + Vector3.new(0, size / 2, 0)) * CFrame.Angles(0, math.rad(rng:NextNumber(0, 90)), 0)
	local box = part(m, Enum.PartType.Block, Vector3.one * size, c, C(255, 200, 50), { Material = Enum.Material.Foil })
	local ribbon = C(255, 80, 120)
	part(m, Enum.PartType.Block, Vector3.new(size + 0.15, size + 0.15, 0.7), c, ribbon, { Material = Enum.Material.Neon })
	part(m, Enum.PartType.Block, Vector3.new(0.7, size + 0.15, size + 0.15), c, ribbon, { Material = Enum.Material.Neon })
	local top = c * CFrame.new(0, size / 2 + 0.5, 0)
	part(m, Enum.PartType.Ball, Vector3.new(1.8, 1, 0.8), top * CFrame.new(-0.7, 0, 0) * CFrame.Angles(0, 0, 0.5), ribbon, { Material = Enum.Material.Neon })
	part(m, Enum.PartType.Ball, Vector3.new(1.8, 1, 0.8), top * CFrame.new(0.7, 0, 0) * CFrame.Angles(0, 0, -0.5), ribbon, { Material = Enum.Material.Neon })
	local att = Instance.new("Attachment")
	att.Parent = box
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkle.Color = ColorSequence.new(C(255, 235, 140))
	sparkle.Size = NumberSequence.new(0.7, 0)
	sparkle.Lifetime = NumberRange.new(0.8, 1.4)
	sparkle.Speed = NumberRange.new(2, 4)
	sparkle.SpreadAngle = Vector2.new(180, 180)
	sparkle.Rate = 12
	sparkle.LightEmission = 1
	sparkle.Parent = att
	local light = Instance.new("PointLight")
	light.Color = C(255, 220, 120)
	light.Range = 14
	light.Brightness = 1.5
	light.Parent = box
end

local ORNAMENTS = { C(255, 60, 60), C(255, 215, 60), C(80, 160, 255), C(255, 120, 220) }
local function christmasTreeParts(m: Model, base: Vector3, rng: Random)
	local green = C(30, 125, 70)
	cylinder(m, 2, 1.3, base + Vector3.new(0, 1, 0), C(110, 70, 40), { Material = Enum.Material.Wood })
	local tiers = { { y = 1.6, w = 7.2, h = 3.8 }, { y = 4.1, w = 5.6, h = 3.3 }, { y = 6.3, w = 4, h = 2.8 } }
	for _, t in tiers do
		tier(m, base + Vector3.new(0, t.y, 0), t.w, t.h, green)
		-- ornaments on the four slopes
		for _, d in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
			local side = d:Cross(Vector3.yAxis) * rng:NextNumber(-0.25, 0.25) * t.w
			-- the slope surface at 0.3 x width out is at 0.4 x height: sit the ball just on it
			local pos = base + Vector3.new(0, t.y + t.h * 0.47, 0) + d * (t.w * 0.3) + side
			part(m, Enum.PartType.Ball, Vector3.one * 0.8, CFrame.new(pos), ORNAMENTS[rng:NextInteger(1, #ORNAMENTS)], { Material = Enum.Material.Neon })
		end
	end
	-- star
	local star = base + Vector3.new(0, 9.4, 0)
	part(m, Enum.PartType.Block, Vector3.new(0.4, 1.3, 1.3), CFrame.new(star) * CFrame.Angles(math.rad(45), 0, 0), C(255, 220, 60), { Material = Enum.Material.Neon })
	part(m, Enum.PartType.Block, Vector3.new(0.4, 1.3, 1.3), CFrame.new(star), C(255, 220, 60), { Material = Enum.Material.Neon })
end

------------------------------------------------------------------ scenery

local function pineParts(parent: Instance, base: Vector3, scale: number, rng: Random): Model
	local m = Instance.new("Model")
	m.Name = "Pine"
	local green = C(34, 110, 70):Lerp(C(50, 140, 85), rng:NextNumber())
	local quiet = { CanQuery = false }
	cylinder(m, 2.5 * scale, 1.4 * scale, base + Vector3.new(0, 1.25 * scale, 0), C(100, 65, 40), quiet)
	local y = 2 * scale
	local w, h = 9 * scale, 5 * scale
	for _ = 1, 3 do
		tier(m, base + Vector3.new(0, y, 0), w, h, green, quiet)
		-- snow cap on each tier
		tier(m, base + Vector3.new(0, y + h * 0.62, 0), w * 0.38, h * 0.38, C(245, 250, 255), quiet)
		y += h * 0.62
		w *= 0.75
		h *= 0.85
	end
	m.Parent = parent
	return m
end

-- Striped gate flag on a pole (slope edges).
function Models.flag(parent: Instance, base: Vector3, color: Color3)
	part(parent, Enum.PartType.Cylinder, Vector3.new(6, 0.3, 0.3), CFrame.new(base + Vector3.new(0, 3, 0)) * CFrame.Angles(0, 0, math.pi / 2), C(240, 240, 245), { CanQuery = false })
	part(parent, Enum.PartType.Block, Vector3.new(2.4, 1.6, 0.12), CFrame.new(base + Vector3.new(-1.2, 5.1, 0)) * CFrame.Angles(0, 0, 0), color, { CanQuery = false })
end

-- Igloo: a half-buried snow dome with an entrance tunnel facing `facing`.
local function iglooParts(parent: Instance, base: Vector3, size: number, facing: Vector3)
	local m = Instance.new("Model")
	m.Name = "Igloo"
	local snow = { Material = Enum.Material.Snow, CanCollide = true }
	part(m, Enum.PartType.Ball, Vector3.one * size, CFrame.new(base), C(245, 250, 255), snow)
	local dir = Vector3.new(facing.X, 0, facing.Z).Unit
	local t = base + dir * (size * 0.48) + Vector3.new(0, size * 0.14, 0)
	part(m, Enum.PartType.Cylinder, Vector3.new(size * 0.35, size * 0.36, size * 0.36), CFrame.lookAt(t, t + dir) * CFrame.Angles(0, math.pi / 2, 0), C(235, 242, 252), snow)
	part(m, Enum.PartType.Cylinder, Vector3.new(0.2, size * 0.26, size * 0.26), CFrame.lookAt(t + dir * (size * 0.18), t + dir * 2) * CFrame.Angles(0, math.pi / 2, 0), C(40, 50, 70))
	-- block lines (the ice bricks)
	for i = 1, 3 do
		local r = size / 2
		local y = r * (i / 4)
		local ringR = math.sqrt(r * r - y * y)
		part(m, Enum.PartType.Cylinder, Vector3.new(0.15, ringR * 2 + 0.1, ringR * 2 + 0.1), CFrame.new(base + Vector3.new(0, y, 0)) * CFrame.Angles(0, 0, math.pi / 2), C(200, 220, 245))
	end
	m.Parent = parent
end

-- A snow-capped boulder made of a few rotated blocks.
local function rockParts(parent: Instance, base: Vector3, size: number, rng: Random)
	local m = Instance.new("Model")
	m.Name = "Rock"
	local grey = C(120, 130, 145):Lerp(C(150, 160, 175), rng:NextNumber())
	for _ = 1, 3 do
		local s = size * rng:NextNumber(0.6, 1)
		local off = Vector3.new(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 0.25), rng:NextNumber(-0.3, 0.3)) * size
		part(m, Enum.PartType.Block, Vector3.new(s, s * 0.7, s * 0.85), CFrame.new(base + off + Vector3.new(0, s * 0.25, 0)) * CFrame.Angles(rng:NextNumber(-0.4, 0.4), rng:NextNumber(0, 6.28), rng:NextNumber(-0.4, 0.4)), grey, { Material = Enum.Material.Slate, CanCollide = true })
	end
	part(m, Enum.PartType.Block, Vector3.new(size * 0.8, size * 0.18, size * 0.7), CFrame.new(base + Vector3.new(0, size * 0.62, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0.1), C(245, 250, 255), { Material = Enum.Material.Snow })
	m.Parent = parent
end

-- Ice crystal cluster (glowing pale blue shards).
local function iceCrystalParts(parent: Instance, base: Vector3, size: number, rng: Random)
	local m = Instance.new("Model")
	m.Name = "IceCrystals"
	for _ = 1, 4 do
		local h = size * rng:NextNumber(0.6, 1.4)
		local w = size * 0.25
		local cf = CFrame.new(base + Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)) * size * 0.3)
			* CFrame.Angles(rng:NextNumber(-0.35, 0.35), rng:NextNumber(0, 6.28), rng:NextNumber(-0.35, 0.35))
			* CFrame.new(0, h / 2, 0)
		part(m, Enum.PartType.Block, Vector3.new(w, h, w), cf, C(170, 225, 255), { Material = Enum.Material.Glass, Transparency = 0.25, Reflectance = 0.2 })
		part(m, "Wedge", Vector3.new(w, w * 1.2, w), cf * CFrame.new(0, h / 2 + w * 0.6, 0), C(200, 240, 255), { Material = Enum.Material.Neon, Transparency = 0.3 })
	end
	m.Parent = parent
end

-- Big ice arch over the run (a ring of blocks).
local function iceArchParts(parent: Instance, center: Vector3, radius: number)
	local m = Instance.new("Model")
	m.Name = "IceArch"
	local n = 14
	for i = 0, n do
		local a = math.pi * i / n
		local p = center + Vector3.new(0, math.sin(a) * radius, math.cos(a) * radius)
		part(m, Enum.PartType.Block, Vector3.new(6, 7, radius * math.pi / n + 1.5), CFrame.new(p) * CFrame.Angles(-(a + math.pi / 2), 0, 0), C(150, 210, 250), { Material = Enum.Material.Glacier })
	end
	m.Parent = parent
end

-- START arch across the platform (also the zone gates; solid = posts collide).
function Models.startArch(parent: Instance, center: Vector3, width: number, title: string, solid: boolean?)
	local m = Instance.new("Model")
	m.Name = "StartArch"
	local height = 16
	for _, side in { -1, 1 } do
		local z = side * (width / 2 + 1)
		for i = 0, 7 do
			local c = if i % 2 == 0 then C(230, 45, 55) else C(250, 250, 255)
			part(m, Enum.PartType.Block, Vector3.new(1.6, height / 8, 1.6), CFrame.new(center + Vector3.new(0, (i + 0.5) * height / 8, z)), c, { CanCollide = solid ~= false })
		end
		part(m, Enum.PartType.Ball, Vector3.one * 2.2, CFrame.new(center + Vector3.new(0, height + 0.9, z)), C(255, 215, 60), { Material = Enum.Material.Neon })
	end
	local banner = part(m, Enum.PartType.Block, Vector3.new(0.8, 4.4, width + 3.6), CFrame.new(center + Vector3.new(0, height - 2.2, 0)), C(65, 151, 255))
	for _, face in { Enum.NormalId.Left, Enum.NormalId.Right } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 30
		gui.Parent = banner
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = title
		label.TextScaled = true
		label.Font = Enum.Font.FredokaOne
		label.TextColor3 = Color3.new(1, 1, 1)
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 6
		stroke.Color = C(19, 23, 42)
		stroke.Parent = label
		label.Parent = gui
	end
	m.Parent = parent
end

------------------------------------------------------------------ mesh-or-parts builders

function Models.snowman(m: Model, base: Vector3)
	local mesh = Models.asset("Snowman")
	if not mesh then
		return snowmanParts(m, base)
	end
	mesh:PivotTo(CFrame.new(base) * CFrame.Angles(0, -math.pi / 2, 0)) -- face -X, towards the runner
	mesh.Parent = m
end

function Models.present(m: Model, base: Vector3, rng: Random)
	local mesh = Models.asset("Present_Red")
	if not mesh then
		return presentParts(m, base, rng)
	end
	mesh:PivotTo(CFrame.new(base) * CFrame.Angles(0, math.rad(rng:NextNumber(0, 90)), 0))
	mesh.Parent = m
end

function Models.goldPresent(m: Model, base: Vector3, rng: Random)
	local mesh = Models.asset("Present_Gold")
	if not mesh then
		return goldPresentParts(m, base, rng)
	end
	mesh:PivotTo(CFrame.new(base) * CFrame.Angles(0, math.rad(rng:NextNumber(0, 90)), 0))
	mesh.Parent = m
	local box = mesh:FindFirstChild("Box", true) or mesh:FindFirstChildWhichIsA("BasePart", true)
	if box then
		local att = Instance.new("Attachment")
		att.Parent = box
		local sparkle = Instance.new("ParticleEmitter")
		sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparkle.Color = ColorSequence.new(C(255, 235, 140))
		sparkle.Size = NumberSequence.new(0.7, 0)
		sparkle.Lifetime = NumberRange.new(0.8, 1.4)
		sparkle.Speed = NumberRange.new(2, 4)
		sparkle.SpreadAngle = Vector2.new(180, 180)
		sparkle.Rate = 12
		sparkle.LightEmission = 1
		sparkle.Parent = att
		local light = Instance.new("PointLight")
		light.Color = C(255, 220, 120)
		light.Range = 14
		light.Brightness = 1.5
		light.Parent = box
	end
end

function Models.christmasTree(m: Model, base: Vector3, rng: Random)
	local mesh = Models.asset("Christmas_Tree")
	if not mesh then
		return christmasTreeParts(m, base, rng)
	end
	mesh:PivotTo(CFrame.new(base) * CFrame.Angles(0, math.rad(rng:NextNumber(0, 360)), 0))
	mesh.Parent = m
end

function Models.pine(parent: Instance, base: Vector3, scale: number, rng: Random): Model
	local mesh = Models.asset(if rng:NextNumber() < 0.5 then "Pine_Slim" else "Pine_Wide")
	if not mesh then
		return pineParts(parent, base, scale, rng)
	end
	scaleBy(mesh, scale * 0.85) -- the part-built pine was ~13 studs at scale 1, the mesh is 15
	eachPart(mesh, { CanQuery = false })
	mesh.Name = "Pine"
	mesh:PivotTo(CFrame.new(base) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	mesh.Parent = parent
	return mesh
end

function Models.rock(parent: Instance, base: Vector3, size: number, rng: Random)
	local names = { "Boulder_A", "Boulder_B", "Boulder_C" }
	local mesh = Models.asset(names[rng:NextInteger(1, 3)])
	if not mesh then
		return rockParts(parent, base, size, rng)
	end
	scaleBy(mesh, size / 5)
	eachPart(mesh, { CanCollide = true })
	mesh.Name = "Rock"
	mesh:PivotTo(CFrame.new(base - Vector3.new(0, size * 0.08, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	mesh.Parent = parent
end

function Models.igloo(parent: Instance, base: Vector3, size: number, facing: Vector3)
	local mesh = Models.asset("Igloo")
	if not mesh then
		return iglooParts(parent, base, size, facing)
	end
	scaleBy(mesh, size / 18)
	eachPart(mesh, { CanCollide = true })
	local f = Vector3.new(facing.X, 0, facing.Z)
	mesh:PivotTo(CFrame.lookAt(base, base + (if f.Magnitude > 0 then f.Unit else Vector3.xAxis))) -- door (front, -Z) faces `facing`
	mesh.Parent = parent
end

-- Turn (radians) that brings each decoration mesh's front to -Z, so `facing` below
-- can point it anywhere.
local FRONT_YAW: { [string]: number } = {
	-- the Studio-generated decorations all face +Z
	Yeti = math.pi,
	Santa_Workshop = math.pi,
	Penguin = math.pi,
	Reindeer = math.pi,
	Ski_Lodge = math.pi,
	Fishing_Hut = math.pi,
	Candy_Cane = math.pi,
	Ice_Crystals = math.pi,
}

-- Place a decoration mesh from ReplicatedStorage.Assets. Decorations have no part-built
-- version: if the asset is missing they are simply left out (returns nil).
-- `height` is the wanted height in studs, `facing` the direction its front should look.
function Models.prop(parent: Instance, name: string, base: Vector3, height: number, facing: Vector3?, solid: boolean?): Model?
	local mesh = Models.asset(name)
	if not mesh then
		return nil
	end
	local _, size = mesh:GetBoundingBox()
	if size.Y > 0 then
		scaleBy(mesh, height / size.Y)
	end
	eachPart(mesh, { Anchored = true, CanCollide = solid == true, CanTouch = false, CanQuery = solid == true })
	local f = facing and Vector3.new(facing.X, 0, facing.Z)
	local look = if f and f.Magnitude > 0 then CFrame.lookAt(base, base + f.Unit) else CFrame.new(base)
	mesh:PivotTo(look * CFrame.Angles(0, FRONT_YAW[name] or 0, 0))
	mesh.Parent = parent
	return mesh
end

-- Ice crystal cluster: the mesh if there is one, otherwise glowing blocks.
function Models.iceCrystals(parent: Instance, base: Vector3, size: number, rng: Random)
	local yaw = rng:NextNumber(0, math.pi * 2)
	if not Models.prop(parent, "Ice_Crystals", base, size * 1.4, Vector3.new(math.cos(yaw), 0, math.sin(yaw))) then
		iceCrystalParts(parent, base, size, rng)
	end
end

function Models.iceArch(parent: Instance, center: Vector3, radius: number)
	local mesh = Models.asset("Ice_Arch")
	if not mesh then
		return iceArchParts(parent, center, radius)
	end
	scaleBy(mesh, radius * 2 / 100) -- the mesh spans 100 studs
	mesh:PivotTo(CFrame.new(center) * CFrame.Angles(0, math.pi / 2, 0)) -- span across the run (Z)
	mesh.Parent = parent
end

return Models
