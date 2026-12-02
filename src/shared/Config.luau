--!strict
-- Every tunable number in Sled Crash. Change values here, press Play, feel it.
-- Speeds are studs/second, times are seconds.

local Config = {}

-- The track (built by server/World). The run goes along +X; +Z is the player's right.
Config.World = {
	SlopeLength = 400, -- along the slope surface
	SlopeAngle = 25, -- degrees down
	SlopeWidth = 60,
	RunoutLength = 20, -- short flat between slope and kicker (softens the bump)
	RunoutY = 20, -- height of that flat; the slope top is computed from it
	KickerLength = 30,
	KickerAngle = 22, -- degrees up
	FieldLength = 8000, -- snowfield after the lip, at Y = 0; fully maxed players reach ~5,500-6,500
	FieldWidth = 400, -- invisible walls at both edges and at the end keep bodies in
	GroundThickness = 40, -- thick, so fast-falling bodies can't tunnel through
	PlatformLength = 24, -- start platform at the top
	BankHeight = 6, -- snowbanks along the slope edges
	SignEvery = 50, -- distance signs on the snowfield
	FallY = -60, -- below this the run ends (flew off the end of the world)
}

-- Sled ride (driven on the owning client, see client/SledClient).
Config.Sled = {
	BaseTopSpeed = 110,
	StartSpeed = 25,
	Accel = 45, -- speed gained per second until top speed
	SteerSpeed = 28, -- sideways speed at full A/D
	EdgeMargin = 5, -- steering stops this far from the slope edge
	SeatOffset = 2.4, -- HumanoidRootPart height above the sled's centre
	MaxForce = 1e6,
	Size = Vector3.new(6, 0.8, 3),
}

-- Launch at the ramp lip.
Config.Launch = {
	Forward = 1.3, -- launch forward speed = sled speed x this x Ramp multiplier
	Up = 1.0, -- launch up speed = sled speed x this x Ramp multiplier (higher arc = time for air poses)
	Spin = 6, -- random tumble (rad/s) so no two crashes look the same
	SledShare = 0.75, -- the empty sled gets this share of the launch
}

-- Run end and scoring.
Config.Run = {
	StillSpeed = 1, -- "stopped" below this speed...
	StillTime = 1.5, -- ...for this long
	MaxFlightTime = 15,
	MaxSledTime = 30, -- safety: never reached the ramp
	ResultTime = 3, -- result panel, then respawn
	CoinsPerStud = 1,
}

-- Anti-exploit: the server clamps distance to what the upgrades can reach.
Config.Distance = {
	SlideAllowance = 600, -- tumbling after landing (the Frozen Lake is slippery)
	Slack = 1.5,
}

-- Coin trails on the slope (steer into them) and boost pads.
-- Trails: from / to = fraction along the slope, z = sideways offset, wave = sideways swing.
Config.Course = {
	CoinValue = 2,
	CoinSpacing = 7,
	CoinRadius = 3.5, -- pickup reach around the rider
	Trails = {
		{ from = 0.06, to = 0.3, z = -14, wave = 6 },
		{ from = 0.34, to = 0.58, z = 13, wave = 8 },
		{ from = 0.62, to = 0.9, z = 0, wave = 16 },
	},
	-- Boost pads: fraction along the slope, z offset. Touching one adds BoostAmount x top speed
	-- (above top speed), which then fades by BoostDecay x top speed per second.
	Pads = {
		{ t = 0.25, z = 10 },
		{ t = 0.48, z = -12 },
		{ t = 0.72, z = 14 },
		{ t = 0.86, z = -6 },
	},
	PadSize = Vector3.new(10, 0.4, 10),
	BoostAmount = 0.3,
	BoostDecay = 0.18,
}

-- Out on the snowfield: coin trails (some arcing up, worth flying through) and bounce
-- pads that throw the body up and forward again. Positions are fixed (Course.luau).
Config.Field = {
	CoinEvery = 110, -- studs between coin trails
	CoinsPerTrail = 6,
	CoinSpacing = 6,
	CoinValue = 4, -- x the zone multiplier where the coin is
	PadEvery = 330, -- studs between bounce pads
	PadRadius = 8,
	PadUp = 115, -- upward speed a pad gives (studs/s)
	PadMinForward = 90, -- forward speed is at least this after a pad
	PadSideKeep = 0.5, -- sideways speed kept
}

-- Air poses (client physics, keys 1-3 or the on-screen buttons; again = go limp).
-- UnlockZone = index into Config.Zones that unlocks the pose (1 = from the start).
Config.Poses = {
	Order = { "Eagle", "Cannonball", "Torpedo" },
	Steer = 40, -- sideways air control (studs/s^2) in any pose; x EagleSteer for the Eagle
	Eagle = { Name = "EAGLE", Icon = "🦅", Key = Enum.KeyCode.One, UnlockZone = 1, Lift = 0.15, SteerMult = 2.5 },
	Cannonball = { Name = "CANNON", Icon = "💣", Key = Enum.KeyCode.Two, UnlockZone = 2, Spin = 12, Bounce = 0.85 },
	Torpedo = { Name = "TORPEDO", Icon = "🚀", Key = Enum.KeyCode.Three, UnlockZone = 3, Boost = 0.12, SkimFriction = 0.25 },
}

-- Air time: coins per second spent in the air (more than Min seconds at a time).
Config.Air = {
	CoinsPerSecond = 25,
	Min = 0.4,
	GroundCheck = 4, -- studs below the body that still count as "on the ground"
}

-- Bone breaks: a hard impact breaks random bones you haven't broken this run.
-- The server measures velocity from the body's position over short windows;
-- a velocity change of ImpactDelta+ studs/s near the ground is an impact, and
-- breaks one bone per PerBone of change (max MaxPerImpact). Hitting a tree breaks one too.
Config.Bones = {
	ImpactDelta = 55,
	PerBone = 45,
	MaxPerImpact = 4,
	Window = 0.1,
	Cooldown = 0.3,
	-- Region = the body part that has to hit the ground (the server checks which
	-- part is lowest at the impact). Special bones are worth much more.
	List = {
		{ Name = "Skull", Region = "Head", Coins = 120, Special = true },
		{ Name = "Jaw", Region = "Head", Coins = 50 },
		{ Name = "Nose", Region = "Head", Coins = 30 },
		{ Name = "Collarbone", Region = "Torso", Coins = 40 },
		{ Name = "Ribs", Region = "Torso", Coins = 60 },
		{ Name = "Spine", Region = "Torso", Coins = 100, Special = true },
		{ Name = "Tailbone", Region = "Torso", Coins = 40 },
		{ Name = "Pelvis", Region = "Torso", Coins = 80, Special = true },
		{ Name = "Left arm", Region = "LeftArm", Coins = 30 },
		{ Name = "Left wrist", Region = "LeftArm", Coins = 20 },
		{ Name = "Right arm", Region = "RightArm", Coins = 30 },
		{ Name = "Right wrist", Region = "RightArm", Coins = 20 },
		{ Name = "Left femur", Region = "LeftLeg", Coins = 50 },
		{ Name = "Left knee", Region = "LeftLeg", Coins = 30 },
		{ Name = "Left ankle", Region = "LeftLeg", Coins = 20 },
		{ Name = "Right femur", Region = "RightLeg", Coins = 50 },
		{ Name = "Right knee", Region = "RightLeg", Coins = 30 },
		{ Name = "Right ankle", Region = "RightLeg", Coins = 20 },
	},
	-- More bones in one impact: the impact's points x (1 + ComboBonus x (bones - 1)).
	ComboBonus = 0.5,
}

-- Which region an R15 / R6 body part belongs to.
Config.BoneRegions = {
	Head = "Head",
	UpperTorso = "Torso", LowerTorso = "Torso", Torso = "Torso",
	LeftUpperArm = "LeftArm", LeftLowerArm = "LeftArm", LeftHand = "LeftArm", ["Left Arm"] = "LeftArm",
	RightUpperArm = "RightArm", RightLowerArm = "RightArm", RightHand = "RightArm", ["Right Arm"] = "RightArm",
	LeftUpperLeg = "LeftLeg", LeftLowerLeg = "LeftLeg", LeftFoot = "LeftLeg", ["Left Leg"] = "LeftLeg",
	RightUpperLeg = "RightLeg", RightLowerLeg = "RightLeg", RightFoot = "RightLeg", ["Right Leg"] = "RightLeg",
}

-- Zones on the snowfield (From = studs past the lip). Friction < 1 = slippery.
-- Grippy, slightly bouncy snow makes a landing body tumble instead of sliding
-- like a plank (Config.GroundBounce); the ice zones stay slippery.
Config.GroundBounce = 0.35
Config.Zones = {
	{ Name = "Snowfield", From = 0, Material = Enum.Material.Snow, Color = Color3.fromRGB(240, 246, 255), Friction = 0.9 },
	{ Name = "Frozen Lake", From = 400, Material = Enum.Material.Ice, Color = Color3.fromRGB(175, 220, 255), Friction = 0.15, Reward = 250, Trail = "Frost" },
	{ Name = "Igloo Village", From = 800, Material = Enum.Material.Snow, Color = Color3.fromRGB(236, 242, 255), Friction = 0.9, Reward = 600, Trail = "Snow" },
	{ Name = "Ice Canyon", From = 1300, Material = Enum.Material.Glacier, Color = Color3.fromRGB(200, 230, 255), Friction = 0.3, Reward = 1500, Trail = "Ice" },
	{ Name = "Pine Forest", From = 1900, Material = Enum.Material.Snow, Color = Color3.fromRGB(232, 244, 240), Friction = 0.9, Reward = 3000, Trail = "Pine" },
	{ Name = "Aurora Plains", From = 2600, Material = Enum.Material.Snow, Color = Color3.fromRGB(225, 235, 255), Friction = 0.8, Reward = 6000, Trail = "Aurora" },
	{ Name = "Glacier Peaks", From = 3400, Material = Enum.Material.Glacier, Color = Color3.fromRGB(190, 225, 250), Friction = 0.3, Reward = 12000, Trail = "Glacier" },
	{ Name = "Yeti Valley", From = 4300, Material = Enum.Material.Snow, Color = Color3.fromRGB(238, 240, 250), Friction = 0.9, Reward = 25000, Trail = "Yeti" },
	{ Name = "North Pole", From = 5300, Material = Enum.Material.Snow, Color = Color3.fromRGB(250, 245, 245), Friction = 0.9, Reward = 50000, Trail = "Gold" },
}

-- Flight trails: the first one is free, every zone (after the first) unlocks one.
-- Colors = the trail's colour from head to tail.
Config.Trails = {
	{ Id = "Default", Name = "Classic", Colors = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(150, 200, 255) } },
	{ Id = "Frost", Name = "Frost", Colors = { Color3.fromRGB(170, 240, 255), Color3.fromRGB(60, 160, 255) } },
	{ Id = "Snow", Name = "Snowstorm", Colors = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(220, 230, 255) }, Wide = true },
	{ Id = "Ice", Name = "Glacial", Colors = { Color3.fromRGB(120, 255, 240), Color3.fromRGB(40, 120, 200) } },
	{ Id = "Pine", Name = "Evergreen", Colors = { Color3.fromRGB(120, 255, 140), Color3.fromRGB(20, 120, 60) } },
	{ Id = "Aurora", Name = "Aurora", Colors = { Color3.fromRGB(90, 255, 170), Color3.fromRGB(120, 140, 255), Color3.fromRGB(220, 100, 255) } },
	{ Id = "Glacier", Name = "Crystal", Colors = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(150, 220, 255), Color3.fromRGB(255, 255, 255) }, Wide = true },
	{ Id = "Yeti", Name = "Yeti Fur", Colors = { Color3.fromRGB(240, 240, 255), Color3.fromRGB(140, 150, 190) }, Wide = true },
	{ Id = "Gold", Name = "Golden", Colors = { Color3.fromRGB(255, 240, 150), Color3.fromRGB(255, 170, 30) }, Glow = true },
}

function Config.trail(id: string?): any
	for _, t in Config.Trails do
		if t.Id == id then
			return t
		end
	end
	return Config.Trails[1]
end

function Config.zoneAt(distance: number): (number, any)
	local index = 1
	for i, z in Config.Zones do
		if distance >= z.From then
			index = i
		end
	end
	return index, Config.Zones[index]
end

-- Breakables on the snowfield.
Config.Breakables = {
	Count = 100,
	RespawnTime = 20,
	MinSpacing = 18,
	FirstX = 40, -- studs past the lip
	LastX = 7400,
	SpreadZ = 45,
	HitMargin = 2.5, -- extra reach around the runner/sled
	Impulse = 60, -- outward speed of the pieces
	Seed = 7,
	Kinds = {
		Snowman = { Coins = 10, Weight = 14, Radius = 3.5 },
		Present = { Coins = 25, Weight = 10, Radius = 3.5 },
		Tree = { Coins = 50, Weight = 6, Radius = 4 },
		GoldPresent = { Coins = 150, Weight = 0, Radius = 3.8 }, -- only placed far out (below)
	},
	-- Further out pays more: coins x (1 + ZoneBonus per ZoneEvery studs past the lip).
	ZoneEvery = 250,
	ZoneBonus = 0.5,
	GoldCount = 16,
	GoldFrom = 800, -- studs past the lip
}

function Config.zoneMultiplier(distance: number): number
	return 1 + math.floor(math.max(0, distance) / Config.Breakables.ZoneEvery) * Config.Breakables.ZoneBonus
end

-- Sounds (Creator Store ids, the same ones Crush It uses; they load in Play).
Config.Sounds = {
	Click = 15675059323, -- every UI button (Style kit)
	Coin = 607665037,
	Buy = 112485797063762,
	Record = 9067124098,
	SmashSoft = 116062165012558, -- snowman
	SmashWood = 9120828958, -- present, tree
	Launch = 140278004623742, -- boom at the lip
	Land = 9116488438, -- thud on hard impacts
}

-- Game feel (client only).
Config.Juice = {
	BaseFov = 70,
	SpeedFov = 22, -- extra FOV at top speed on the sled
	LaunchFov = 105, -- FOV punch at the lip, eases back
	ImpactSpeedDrop = 40, -- a speed drop this big in one frame near the ground = an impact
	ImpactShake = 0.035, -- camera shake per stud/s of speed lost (radians, capped)
	MaxShake = 0.09,
}

-- Daily quests: PerDay quests from the pool, new set every UTC day.
-- Reward grows with your best distance (late-game quests stay worth doing).
Config.Quests = {
	PerDay = 3,
	RewardPerBest = 1 / 800, -- reward x (1 + best / 800)
	Pool = {
		{ Id = "Runs", Text = "Do %d runs", Goals = { 5, 10 }, Reward = 150 },
		{ Id = "Flight", Text = "Fly %d m in one run", Goals = { 300, 500, 800, 1200, 1800, 2400 }, Reward = 250 },
		{ Id = "Total", Text = "Fly %d m in total", Goals = { 2000, 4000 }, Reward = 250 },
		{ Id = "Smash", Text = "Smash %d things", Goals = { 10, 20 }, Reward = 200 },
		{ Id = "Presents", Text = "Smash %d presents", Goals = { 5, 10 }, Reward = 200 },
		{ Id = "Gold", Text = "Smash %d gold present", Goals = { 1 }, Reward = 400, MinBest = 600 },
		{ Id = "Bones", Text = "Break %d bones", Goals = { 10, 25 }, Reward = 200 },
	},
}

-- Upgrades. Price = floor(BasePrice x PriceGrowth ^ level).
Config.PriceGrowth = 1.6
Config.Upgrades = {
	Sled = { BasePrice = 50, Step = 0.08, MaxLevel = 30, Label = "Faster Sled", Stat = "Top speed", Color = Color3.fromRGB(250, 70, 70) },
	Ramp = { BasePrice = 75, Step = 0.10, MaxLevel = 30, Label = "Bigger Ramp", Stat = "Launch power", Color = Color3.fromRGB(65, 151, 255) },
	-- Glide: each level cancels Step of gravity while you fly (longer, floatier flights)
	Glide = { BasePrice = 120, Step = 0.03, MaxLevel = 10, Label = "Glider", Stat = "Gravity", Color = Color3.fromRGB(153, 83, 238) },
}
Config.UpgradeOrder = { "Sled", "Ramp", "Glide" }

-- Sled types, bought once and equipped (shop). Speed / Launch multiply on top of upgrades.
export type SledType = { Id: string, Asset: string?, Name: string, Price: number, Speed: number, Launch: number, Style: string, Color: Color3, Trim: Color3 }
Config.SledTypes = {
	{ Id = "Wooden", Asset = "Classic_Sled", Name = "Wooden Sled", Price = 0, Speed = 1.0, Launch = 1.0, Style = "Wood", Color = Color3.fromRGB(205, 60, 50), Trim = Color3.fromRGB(250, 230, 180) },
	{ Id = "Racer", Asset = "Racer_Sled", Name = "Racer", Price = 600, Speed = 1.08, Launch = 1.0, Style = "Racer", Color = Color3.fromRGB(240, 50, 60), Trim = Color3.fromRGB(250, 250, 255) },
	{ Id = "Bobsled", Asset = "Bobsled", Name = "Bobsled", Price = 3000, Speed = 1.15, Launch = 1.05, Style = "Bob", Color = Color3.fromRGB(40, 110, 230), Trim = Color3.fromRGB(255, 215, 60) },
	{ Id = "Rocket", Asset = "Rocket_Sled", Name = "Rocket Sled", Price = 12000, Speed = 1.22, Launch = 1.1, Style = "Rocket", Color = Color3.fromRGB(70, 75, 90), Trim = Color3.fromRGB(255, 120, 30) },
	{ Id = "Golden", Asset = "Golden_Sled", Name = "Golden Sled", Price = 50000, Speed = 1.3, Launch = 1.15, Style = "Gold", Color = Color3.fromRGB(255, 200, 50), Trim = Color3.fromRGB(255, 245, 200) },
} :: { SledType }

function Config.sledType(id: string?): SledType
	for _, t in Config.SledTypes do
		if t.Id == id then
			return t
		end
	end
	return Config.SledTypes[1]
end

function Config.glide(level: number): number
	return Config.Upgrades.Glide.Step * level
end

function Config.price(name: string, level: number): number
	local u = Config.Upgrades[name]
	return math.floor(u.BasePrice * Config.PriceGrowth ^ level)
end

function Config.multiplier(name: string, level: number): number
	return 1 + Config.Upgrades[name].Step * level
end

-- Upgrade levels act through a square root: flight distance grows with speed
-- squared, so this keeps distance growing about linearly with upgrades
-- (level 0 ~300 m, mid-game ~1-2k, everything maxed ~10k).
function Config.effective(name: string, level: number): number
	return math.sqrt(Config.multiplier(name, level))
end

function Config.topSpeed(sledLevel: number, sledId: string?): number
	return Config.Sled.BaseTopSpeed * Config.effective("Sled", sledLevel) * Config.sledType(sledId).Speed
end

-- Launch velocity from the sled's current speed and sideways speed.
function Config.launchVelocity(speed: number, sideways: number, rampLevel: number, sledId: string?): Vector3
	local m = Config.effective("Ramp", rampLevel) * Config.sledType(sledId).Launch
	return Vector3.new(speed * Config.Launch.Forward * m, speed * Config.Launch.Up * m, sideways)
end

return Config
