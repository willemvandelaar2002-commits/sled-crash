--!strict
-- Run lifecycle (server-authoritative). Not Roblox's RunService: that one is
-- required below as `Engine`.
--
--   Idle --Go--> Sledding --root in LaunchZone--> Flying --stopped / 15 s--> Result --3 s--> respawn, Idle
--
-- Player attribute RunState carries the state to the client UI.
-- Character attribute Ragdoll = true tells the owning client to go limp
-- (it usually already did, the moment it crossed the lip itself).

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Engine = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Track = require(ReplicatedStorage.Shared.Track)
local Course = require(ReplicatedStorage.Shared.Course)
local Groups = require(ReplicatedStorage.Shared.Groups)
local Ragdoll = require(ReplicatedStorage.Shared.Ragdoll)
local Models = require(ReplicatedStorage.Shared.Models)
local Net = require(ReplicatedStorage.Shared.Net)
local World = require(script.Parent.World)
local SledController = require(script.Parent.SledController)
local Breakables = require(script.Parent.Breakables)
local Upgrades = require(script.Parent.Upgrades)
local Quests = require(script.Parent.Quests)
local Leaderboard = require(script.Parent.Leaderboard)

type Run = {
	state: string,
	character: Model,
	root: BasePart,
	sled: BasePart?,
	startedAt: number,
	launchedAt: number,
	lastRoot: Vector3,
	lastSled: Vector3?,
	stillTime: number,
	smashes: number,
	smashCoins: number,
	kinds: { [string]: number },
	coinsTaken: { [number]: boolean },
	pickupCoins: number,
	airStart: number?,
	airTime: number,
	airCoins: number,
	bones: { string },
	boneCoins: number,
	winStart: number,
	winPos: Vector3?,
	winVel: Vector3?,
	lastBone: number,
	lastDistPush: number,
	zoneSeen: number,
	sledLevel: number,
	rampLevel: number,
	sledId: string,
	glideLevel: number,
	maxDistance: number,
	padsUsed: { [number]: boolean },
	padAllowance: number,
	ended: boolean,
}

local RunService = {}
local runs: { [Player]: Run } = {}
local lastGo: { [Player]: number } = {}

local function setState(player: Player, state: string)
	player:SetAttribute("RunState", state)
	if state == "Idle" or state == "Sledding" then
		player:SetAttribute("RunDistance", if state == "Idle" then nil else 0) -- SLIDING NOW list
	end
end

-- Rough upper bound for how far these upgrade levels can fly + tumble.
local function maxDistanceFor(sledLevel: number, rampLevel: number, sledId: string, glideLevel: number): number
	local v = Config.topSpeed(sledLevel, sledId) * (1 + 2 * Config.Course.BoostAmount) -- boost pads
	local lv = Config.launchVelocity(v, 0, rampLevel, sledId) * (1 + Config.Poses.Torpedo.Boost) -- torpedo burst
	-- the glider and the Eagle pose both lower gravity in flight
	local g = Workspace.Gravity * math.max(0.2, 1 - Config.glide(glideLevel) - Config.Poses.Eagle.Lift)
	local peak = Track.Lip.Y + (lv.Y * lv.Y) / (2 * g)
	local airTime = lv.Y / g + math.sqrt(2 * peak / g)
	return (lv.X * airTime + Config.Distance.SlideAllowance) * Config.Distance.Slack
end

-- Extra flight one snowfield bounce pad can add, for the distance clamp.
local function padAllowanceFor(sledLevel: number, rampLevel: number, sledId: string, glideLevel: number): number
	local F = Config.Field
	local v = Config.topSpeed(sledLevel, sledId) * (1 + 2 * Config.Course.BoostAmount)
	local forward = math.max(F.PadMinForward, Config.launchVelocity(v, 0, rampLevel, sledId).X * (1 + Config.Poses.Torpedo.Boost))
	local g = Workspace.Gravity * math.max(0.2, 1 - Config.glide(glideLevel) - Config.Poses.Eagle.Lift)
	return forward * (2 * F.PadUp / g) * Config.Distance.Slack
end

-- Glider wings on the rider's back (server-side so everyone sees them; they go
-- away with the character on respawn). Bigger with every Glider level.
local function addWings(character: Model, glideLevel: number)
	local torso = (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) :: BasePart?
	local wings = glideLevel > 0 and torso and Models.asset("Wings")
	if not (wings and torso) then
		return
	end
	local _, size = wings:GetBoundingBox()
	local width = 4 + math.min(glideLevel, 10) * 0.35 -- studs from tip to tip
	wings:ScaleTo(wings:GetScale() * width / math.max(size.X, 0.1))
	wings.Name = "GliderWings"
	-- pivot is the bottom of the wings: start them at the small of the back so the head stays clear
	wings:PivotTo(torso.CFrame * CFrame.new(0, -torso.Size.Y * 0.45, torso.Size.Z / 2 + 0.2))
	for _, d in wings:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.Massless = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = torso, d
			w.Parent = d
		end
	end
	wings.Parent = character
end

local function setGroup(character: Model, group: string)
	character:SetAttribute("Group", group)
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") then
			d.CollisionGroup = group
		end
	end
end

local function endRun(player: Player, run: Run)
	if run.ended then
		return
	end
	run.ended = true
	local raw = if run.state == "Flying" then Track.distance(run.lastRoot) else 0
	local distance = math.floor(math.min(raw, run.maxDistance))
	if raw > run.maxDistance then
		warn(("[SledCrash] %s distance %.0f clamped to %.0f"):format(player.Name, raw, run.maxDistance))
	end
	local distanceCoins = math.floor(distance * Config.Run.CoinsPerStud)
	-- an unfinished air time counts when the run ends mid-air
	if run.airStart then
		local dur = os.clock() - run.airStart
		if dur >= Config.Air.Min then
			run.airTime += dur
			run.airCoins += math.floor(dur * Config.Air.CoinsPerSecond)
		end
		run.airStart = nil
	end
	run.kinds.Bones = #run.bones
	local coins = distanceCoins + run.smashCoins + run.pickupCoins + run.airCoins + run.boneCoins
	Upgrades.addCoins(player, coins)
	local newRecord = distance > 0 and Upgrades.submitDistance(player, distance)
	Upgrades.recordRun(player, distance, run.smashes)
	Quests.onRun(player, distance, run.smashes, run.kinds)
	if newRecord then
		Leaderboard.submit(player, distance)
		Leaderboard.redrawSoon()
	end
	run.state = "Result"
	setState(player, "Result")
	Net.event("RunResult"):FireClient(player, {
		distance = distance,
		smashes = run.smashes,
		distanceCoins = distanceCoins,
		smashCoins = run.smashCoins,
		pickupCoins = run.pickupCoins,
		airTime = run.airTime,
		airCoins = run.airCoins,
		bones = run.bones,
		boneCoins = run.boneCoins,
		coins = coins,
		newRecord = newRecord,
	})
	task.delay(Config.Run.ResultTime, function()
		SledController.remove(run.sled)
		if runs[player] == run then
			runs[player] = nil
		end
		if player.Parent then
			setState(player, "Idle")
			player:LoadCharacter() -- simplest clean un-ragdoll: a fresh body at the top
		end
	end)
end

-- A white streak behind the flying body (server-side so everyone sees it;
-- it goes away with the character on respawn).
local function addTrail(root: BasePart, trailId: string)
	local def = Config.trail(trailId)
	local a0 = Instance.new("Attachment")
	local half = if def.Wide then 1.1 else 0.5
	a0.Position = Vector3.new(0, half, 0)
	a0.Parent = root
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -half, 0)
	a1.Parent = root
	local t = Instance.new("Trail")
	t.Attachment0, t.Attachment1 = a0, a1
	t.Lifetime = if def.Wide then 0.45 else 0.3
	t.MinLength = 0.2
	t.FaceCamera = true
	t.LightEmission = if def.Glow then 1 else 0.3
	local keys = {}
	for i, c in def.Colors do
		table.insert(keys, ColorSequenceKeypoint.new((i - 1) / math.max(1, #def.Colors - 1), c))
	end
	t.Color = ColorSequence.new(keys)
	t.Transparency = NumberSequence.new(if def.Id == "Default" then 0.55 else 0.25, 1)
	t.WidthScale = NumberSequence.new(1, 0.2)
	t.Parent = root
end

local function launch(player: Player, run: Run)
	run.state = "Flying"
	run.launchedAt = os.clock()
	setState(player, "Flying")
	-- Speed as the server sees it, capped at what the Sled level allows.
	local v = run.root.AssemblyLinearVelocity
	local speed = math.clamp(v.X, 0, Config.topSpeed(run.sledLevel, run.sledId) * (1 + 2 * Config.Course.BoostAmount))
	local launchVelocity = Config.launchVelocity(speed, v.Z, run.rampLevel, run.sledId)
	if run.sled then
		SledController.launch(run.sled, launchVelocity)
		run.lastSled = run.sled.Position
	end
	setGroup(run.character, Groups.Ragdolls)
	Ragdoll.set(run.character, true)
	addTrail(run.root, Upgrades.equippedTrail(player))
	run.character:SetAttribute("LaunchVelocity", launchVelocity)
	run.character:SetAttribute("Ragdoll", true)
end

local function onGo(player: Player)
	local now = os.clock()
	if now - (lastGo[player] or 0) < 1 then
		return
	end
	lastGo[player] = now
	if runs[player] then
		return
	end
	local state = player:GetAttribute("RunState")
	if state ~= nil and state ~= "Idle" then
		return
	end
	if not Upgrades.isLoaded(player) then
		Net.event("Notice"):FireClient(player, "Loading your save...")
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (character and humanoid and root) or humanoid.Health <= 0 then
		return
	end
	local sledLevel = Upgrades.level(player, "Sled")
	local rampLevel = Upgrades.level(player, "Ramp")
	local glideLevel = Upgrades.level(player, "Glide")
	local sledId = Upgrades.equippedSled(player)
	local sled = SledController.mount(player, character, sledId)
	if not sled then
		return
	end
	local run: Run = {
		state = "Sledding",
		character = character,
		root = root,
		sled = sled,
		startedAt = now,
		launchedAt = 0,
		lastRoot = root.Position,
		lastSled = nil,
		stillTime = 0,
		smashes = 0,
		smashCoins = 0,
		kinds = {},
		coinsTaken = {},
		pickupCoins = 0,
		airStart = nil,
		airTime = 0,
		airCoins = 0,
		bones = {},
		boneCoins = 0,
		winStart = 0,
		winPos = nil,
		winVel = nil,
		lastBone = 0,
		lastDistPush = 0,
		zoneSeen = 1,
		sledLevel = sledLevel,
		rampLevel = rampLevel,
		sledId = sledId,
		glideLevel = glideLevel,
		maxDistance = maxDistanceFor(sledLevel, rampLevel, sledId, glideLevel),
		padsUsed = {},
		padAllowance = padAllowanceFor(sledLevel, rampLevel, sledId, glideLevel),
		ended = false,
	}
	runs[player] = run
	addWings(character, glideLevel)
	-- Levels the client should drive with (snapshot at Go).
	character:SetAttribute("TopSpeed", Config.topSpeed(sledLevel, sledId))
	character:SetAttribute("RampLevel", rampLevel)
	character:SetAttribute("SledId", sledId)
	character:SetAttribute("Glide", Config.glide(glideLevel))
	setState(player, "Sledding")
	humanoid.Died:Once(function()
		endRun(player, run)
	end)
end

local function segmentDistance(a: Vector3, b: Vector3, c: Vector3): number
	local ab = b - a
	local len2 = ab:Dot(ab)
	if len2 < 1e-6 then
		return (c - a).Magnitude
	end
	local t = math.clamp((c - a):Dot(ab) / len2, 0, 1)
	return (a + ab * t - c).Magnitude
end

-- Which body region is lowest right now (= what hit the ground).
local function lowestRegion(character: Model): string?
	local lowest, region = math.huge, nil
	for _, d in character:GetChildren() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			local r = Config.BoneRegions[d.Name]
			if r and d.Position.Y < lowest then
				lowest, region = d.Position.Y, r
			end
		end
	end
	return region
end

-- Break up to `count` bones not yet broken this run, preferring the region that
-- hit the ground. One impact = one Bone event; several bones in one impact get
-- the combo bonus. Pays at run end.
local function breakBones(player: Player, run: Run, count: number, region: string?)
	local broken = {}
	for _ = 1, count do
		local inRegion, anywhere = {}, {}
		for _, b in Config.Bones.List do
			if not table.find(run.bones, b.Name) then
				table.insert(anywhere, b)
				if b.Region == region then
					table.insert(inRegion, b)
				end
			end
		end
		local pool = if #inRegion > 0 then inRegion else anywhere
		if #pool == 0 then
			break
		end
		local b = pool[math.random(1, #pool)]
		table.insert(run.bones, b.Name)
		table.insert(broken, b)
	end
	if #broken == 0 then
		return
	end
	local combo = 1 + Config.Bones.ComboBonus * (#broken - 1)
	local base = 0
	local list = {}
	for _, b in broken do
		base += b.Coins
		table.insert(list, { name = b.Name, region = b.Region, coins = b.Coins, special = b.Special == true })
	end
	local total = math.floor(base * combo)
	run.boneCoins += total
	Net.event("Bone"):FireClient(player, { bones = list, combo = combo, total = total })
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include

-- Air time (no ground under the body) and bone breaks (hard impacts near the ground).
local function airAndBones(player: Player, run: Run, pos: Vector3, now: number)
	local map = Workspace:FindFirstChild("Map")
	if map then
		groundParams.FilterDescendantsInstances = { map }
	end
	local hit = Workspace:Raycast(pos, Vector3.new(0, -(Config.Air.GroundCheck + 2), 0), groundParams)
	if not hit and not run.airStart then
		run.airStart = now
	elseif hit and run.airStart then
		local dur = now - run.airStart
		run.airStart = nil
		if dur >= Config.Air.Min then
			local coins = math.floor(dur * Config.Air.CoinsPerSecond)
			run.airTime += dur
			run.airCoins += coins
			Net.event("AirTime"):FireClient(player, { seconds = dur, coins = coins })
		end
	end
	-- Velocity from position over short windows (the server's copy of a
	-- client-owned body's velocity misses the sharp landing spike).
	local B = Config.Bones
	if not run.winPos then
		run.winPos, run.winStart = pos, now
	elseif now - run.winStart >= B.Window then
		local v = (pos - (run.winPos :: Vector3)) / (now - run.winStart)
		if run.winVel then
			local change = (v - (run.winVel :: Vector3)).Magnitude
			if change >= B.ImpactDelta and now - run.lastBone > B.Cooldown and now - run.launchedAt > 0.3 then
				local near = hit or Workspace:Raycast(pos, Vector3.new(0, -8, 0), groundParams)
				if near then
					run.lastBone = now
					breakBones(player, run, math.clamp(math.floor(change / B.PerBone), 1, B.MaxPerImpact), lowestRegion(run.character))
				end
			end
		end
		run.winVel, run.winPos, run.winStart = v, pos, now
	end
end

-- Coins in [first, last] along the path this frame (paid at run end).
local function collectCoins(player: Player, run: Run, pos: Vector3, first: number, last: number)
	local reach = Config.Course.CoinRadius
	local lo, hi = math.min(run.lastRoot.X, pos.X) - reach, math.max(run.lastRoot.X, pos.X) + reach
	for i = first, last do
		local c = Course.Coins[i]
		if not run.coinsTaken[i] and c.X >= lo and c.X <= hi and segmentDistance(run.lastRoot, pos, c) <= reach then
			run.coinsTaken[i] = true
			run.pickupCoins += Course.Value[i]
			Net.event("Pickup"):FireClient(player, i)
		end
	end
end

local function step(dt: number)
	local now = os.clock()
	for player, run in runs do
		if run.ended then
			continue
		end
		if not run.root:IsDescendantOf(Workspace) then
			endRun(player, run) -- character gone (reset, removed)
			continue
		end
		local pos = run.root.Position
		if run.state == "Sledding" then
			if World.inLaunchZone(pos) or pos.X > Track.Lip.X + 2 then
				launch(player, run)
			elseif now - run.startedAt > Config.Run.MaxSledTime or pos.Y < Config.World.FallY then
				endRun(player, run)
				continue
			end
			-- slope coins along the path this frame (paid at run end)
			collectCoins(player, run, pos, 1, Course.FieldFirst - 1)
			run.lastRoot = pos
		elseif run.state == "Flying" then
			-- snowfield coins along the path this frame
			collectCoins(player, run, pos, Course.FieldFirst, #Course.Coins)
			-- Bounce pads: the client throws the body; the server just allows the extra flight.
			local pad = Course.fieldPadAt(pos, 6) or Course.fieldPadAt((pos + run.lastRoot) / 2, 6)
			if pad and not run.padsUsed[pad] then
				run.padsUsed[pad] = true
				run.maxDistance += run.padAllowance
			end
			-- Smashes: the body's path and the loose sled's path this frame.
			local hits = Breakables.sweep(run.lastRoot, pos, dt)
			local sled = run.sled
			if sled and run.lastSled then
				for _, h in Breakables.sweep(run.lastSled, sled.Position, dt) do
					table.insert(hits, h)
				end
				run.lastSled = sled.Position
			end
			for _, h in hits do
				run.smashCoins += h.coins
				run.smashes += 1
				run.kinds[h.kind] = (run.kinds[h.kind] or 0) + 1
				Net.event("Smashed"):FireClient(player, h)
				if h.kind == "Tree" then
					breakBones(player, run, 1, nil) -- trees hurt
				end
			end

			-- Stopped? Use position change (replicated positions arrive in bursts, so
			-- single zero-movement frames are normal; 1.5 s of them is not).
			local speed = (pos - run.lastRoot).Magnitude / math.max(dt, 1e-3)
			run.lastRoot = pos
			local flight = now - run.launchedAt
			if speed < Config.Run.StillSpeed and flight > 0.5 then
				run.stillTime += dt
			else
				run.stillTime = 0
			end
			airAndBones(player, run, pos, now)
			-- zone discoveries (distance capped like the final result)
			local zi = Config.zoneAt(math.min(Track.distance(pos), run.maxDistance))
			if zi > run.zoneSeen then
				run.zoneSeen = zi
				Upgrades.reachZone(player, zi)
			end
			if now - run.lastDistPush > 0.25 then
				run.lastDistPush = now
				player:SetAttribute("RunDistance", math.floor(Track.distance(pos)))
			end
			if run.stillTime >= Config.Run.StillTime or flight >= Config.Run.MaxFlightTime or pos.Y < Config.World.FallY then
				endRun(player, run)
			end
		end
	end
end

local function onCharacter(player: Player, character: Model)
	character:WaitForChild("HumanoidRootPart")
	character:WaitForChild("Humanoid")
	Ragdoll.build(character)
	setGroup(character, Groups.Players)
	character.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") then
			d.CollisionGroup = (character:GetAttribute("Group") :: string?) or Groups.Players -- accessories that load late
		end
	end)
	if player:GetAttribute("RunState") == nil then
		setState(player, "Idle")
	end
end

function RunService.start()
	local function added(player: Player)
		player.CharacterAdded:Connect(function(c)
			onCharacter(player, c)
		end)
		if player.Character then
			onCharacter(player, player.Character)
		end
		setState(player, "Idle")
	end
	Players.PlayerAdded:Connect(added)
	for _, p in Players:GetPlayers() do
		added(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		local run = runs[player]
		if run then
			SledController.remove(run.sled)
		end
		runs[player] = nil
		lastGo[player] = nil
	end)
	Net.event("Go").OnServerEvent:Connect(onGo)
	Engine.Heartbeat:Connect(step)
end

return RunService
