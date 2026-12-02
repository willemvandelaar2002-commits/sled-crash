--!strict
-- Player progress: coins, best distance, upgrade levels and lifetime stats.
-- The saved profile (Kit/DataService) is the one source of truth; leaderstats
-- and the SledLevel / RampLevel attributes are mirrors for the UI.
-- Only this module changes player data.
--
-- Until a profile has loaded the player can't run or buy (RunService checks
-- Upgrades.isLoaded). A session that can't save gets SaveOff = true (HUD warns).
--
-- Studio uses DataService's in-memory store by default, so testing never
-- touches live saves (ServerStorage attribute RealData = true opts in).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local DataService = require(script.Parent.Kit.DataService)

local STORE = "SledCrash_v1"
local SCHEMA = 1

-- New fields added later just appear on old saves (DataService reconciles).
local DEFAULTS = {
	Schema = SCHEMA,
	Coins = 0,
	Best = 0,
	Upgrades = { Sled = 0, Ramp = 0, Glide = 0 },
	Sleds = { Owned = { Wooden = true }, Equipped = "Wooden" },
	Quests = { Day = 0, List = {} }, -- managed by Quests.luau
	Progress = { Zone = 1 }, -- furthest zone reached (index into Config.Zones)
	Trails = { Owned = { Default = true }, Equipped = "Default" },
	Stats = { Runs = 0, TotalDistance = 0, Smashes = 0 },
}

local Upgrades = {}

local lastBuy: { [Player]: number } = {}

-- Whole, finite, non-negative number (never store NaN or infinity).
local function count(v: any, max: number?): number
	if typeof(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return 0
	end
	v = math.max(0, math.floor(v))
	return if max then math.min(v, max) else v
end

local function sanitize(data: any): any
	-- Only Schema 1 exists. When Schema 2 is added: ordered migration steps go
	-- here, and a profile with a newer Schema than this server knows must not load.
	if typeof(data.Schema) ~= "number" then
		data.Schema = SCHEMA
	end
	for _, k in { "Upgrades", "Stats", "Sleds", "Quests", "Progress", "Trails" } do
		if typeof(data[k]) ~= "table" then
			data[k] = {}
		end
	end
	data.Coins = count(data.Coins)
	data.Best = count(data.Best)
	for name, def in Config.Upgrades do
		data.Upgrades[name] = count(data.Upgrades[name], def.MaxLevel)
	end
	for k in DEFAULTS.Stats do
		data.Stats[k] = count(data.Stats[k])
	end
	-- sleds: only known ids, always the free one, equipped must be owned
	local owned = {}
	if typeof(data.Sleds.Owned) == "table" then
		for id, v in data.Sleds.Owned do
			if v == true and Config.sledType(id).Id == id then
				owned[id] = true
			end
		end
	end
	owned[Config.SledTypes[1].Id] = true
	data.Sleds.Owned = owned
	-- zone progress + trails (a reached zone always owns its trail)
	data.Progress.Zone = math.clamp(count(data.Progress.Zone), 1, #Config.Zones)
	local trails = { Default = true }
	if typeof(data.Trails.Owned) == "table" then
		for id, v in data.Trails.Owned do
			if v == true and Config.trail(id).Id == id then
				trails[id] = true
			end
		end
	end
	for i = 2, data.Progress.Zone do
		local t = Config.Zones[i].Trail
		if t then
			trails[t] = true
		end
	end
	data.Trails.Owned = trails
	if typeof(data.Trails.Equipped) ~= "string" or not trails[data.Trails.Equipped] then
		data.Trails.Equipped = "Default"
	end
	-- quests: any malformed entry -> drop the whole day's list (Quests.luau re-rolls it)
	local okQuests = typeof(data.Quests.Day) == "number" and typeof(data.Quests.List) == "table"
	if okQuests then
		for i, q in data.Quests.List do
			if typeof(i) ~= "number" or typeof(q) ~= "table" or typeof(q.Id) ~= "string" or typeof(q.Goal) ~= "number" then
				okQuests = false
				break
			end
			q.Goal = math.max(1, count(q.Goal))
			q.Progress = math.min(count(q.Progress), q.Goal)
			q.Reward = count(q.Reward)
			q.Claimed = q.Claimed == true
		end
	end
	if not okQuests then
		data.Quests = { Day = 0, List = {} }
	end
	if typeof(data.Sleds.Equipped) ~= "string" or not owned[data.Sleds.Equipped] then
		data.Sleds.Equipped = Config.SledTypes[1].Id
	end
	return data
end

local function stat(player: Player, name: string): IntValue?
	local ls = player:FindFirstChild("leaderstats")
	return ls and ls:FindFirstChild(name) :: IntValue?
end

local function ensureLeaderstats(player: Player)
	if player:FindFirstChild("leaderstats") then
		return
	end
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	for _, name in { "Coins", "Best" } do
		local v = Instance.new("IntValue")
		v.Name = name
		v.Parent = ls
	end
	ls.Parent = player
	for name in Config.Upgrades do
		player:SetAttribute(name .. "Level", 0)
	end
end

-- Push the profile into leaderstats + attributes.
local function mirror(player: Player, data: any)
	ensureLeaderstats(player)
	local coins, best = stat(player, "Coins"), stat(player, "Best")
	if coins then
		coins.Value = data.Coins
	end
	if best then
		best.Value = data.Best
	end
	for name in Config.Upgrades do
		player:SetAttribute(name .. "Level", data.Upgrades[name])
	end
	local owned = {}
	for _, t in Config.SledTypes do
		if data.Sleds.Owned[t.Id] then
			table.insert(owned, t.Id)
		end
	end
	player:SetAttribute("OwnedSleds", table.concat(owned, ","))
	player:SetAttribute("Sled", data.Sleds.Equipped)
	local ownedTrails = {}
	for _, t in Config.Trails do
		if data.Trails.Owned[t.Id] then
			table.insert(ownedTrails, t.Id)
		end
	end
	player:SetAttribute("OwnedTrails", table.concat(ownedTrails, ","))
	player:SetAttribute("Trail", data.Trails.Equipped)
	player:SetAttribute("ZoneReached", data.Progress.Zone)
	player:SetAttribute("Runs", data.Stats.Runs)
end

function Upgrades.isLoaded(player: Player): boolean
	return DataService.get(player) ~= nil
end

function Upgrades.addCoins(player: Player, amount: number)
	local data = DataService.get(player)
	if not data then
		return
	end
	data.Coins += count(amount)
	mirror(player, data)
end

-- Returns true if this is a new best.
function Upgrades.submitDistance(player: Player, distance: number): boolean
	local data = DataService.get(player)
	if not data then
		return false
	end
	local d = count(distance)
	if d > data.Best then
		data.Best = d
		mirror(player, data)
		return true
	end
	return false
end

function Upgrades.recordRun(player: Player, distance: number, smashes: number)
	local data = DataService.get(player)
	if not data then
		return
	end
	data.Stats.Runs += 1
	player:SetAttribute("Runs", data.Stats.Runs)
	data.Stats.TotalDistance += count(distance)
	data.Stats.Smashes += count(smashes)
end

function Upgrades.level(player: Player, name: string): number
	local data = DataService.get(player)
	return if data then data.Upgrades[name] or 0 else 0
end

-- First time a player reaches zone `index` (and any skipped before it): pay the
-- zone reward, unlock its trail, tell the client. Called by RunService mid-flight.
function Upgrades.reachZone(player: Player, index: number)
	local data = DataService.get(player)
	if not data or index <= data.Progress.Zone then
		return
	end
	for i = data.Progress.Zone + 1, math.min(index, #Config.Zones) do
		local z = Config.Zones[i]
		data.Coins += z.Reward or 0
		local trailName = nil
		if z.Trail then
			data.Trails.Owned[z.Trail] = true
			trailName = Config.trail(z.Trail).Name
		end
		data.Progress.Zone = i
		Net.event("ZoneReached"):FireClient(player, { index = i, name = z.Name, coins = z.Reward or 0, trail = trailName })
	end
	mirror(player, data)
end

function Upgrades.equippedTrail(player: Player): string
	local data = DataService.get(player)
	return if data then data.Trails.Equipped else "Default"
end

local function onTrail(player: Player, id: unknown)
	if typeof(id) ~= "string" then
		return
	end
	local data = DataService.get(player)
	if not data or not data.Trails.Owned[id] then
		return
	end
	data.Trails.Equipped = id
	mirror(player, data)
end

function Upgrades.equippedSled(player: Player): string
	local data = DataService.get(player)
	return if data then data.Sleds.Equipped else Config.SledTypes[1].Id
end

local function onSledShop(player: Player, action: unknown, id: unknown)
	if (action ~= "Buy" and action ~= "Equip") or typeof(id) ~= "string" then
		return
	end
	local def = Config.sledType(id)
	if def.Id ~= id then
		return -- unknown sled
	end
	local data = DataService.get(player)
	if not data then
		return
	end
	local now = os.clock()
	if now - (lastBuy[player] or 0) < 0.2 then
		return
	end
	lastBuy[player] = now
	local state = player:GetAttribute("RunState")
	if state == "Sledding" or state == "Flying" then
		Net.event("Notice"):FireClient(player, "Change sleds after your run")
		return
	end
	if action == "Buy" then
		if data.Sleds.Owned[id] then
			return
		end
		if data.Coins < def.Price then
			Net.event("Notice"):FireClient(player, "Not enough coins")
			return
		end
		data.Coins -= def.Price
		data.Sleds.Owned[id] = true
	elseif not data.Sleds.Owned[id] then
		return -- can't equip what you don't own
	end
	data.Sleds.Equipped = id -- buying equips it straight away
	mirror(player, data)
end

local function onBuy(player: Player, name: unknown)
	-- Validate everything: type, known upgrade, loaded, state, rate, max level, coins.
	if typeof(name) ~= "string" or Config.Upgrades[name] == nil then
		return
	end
	local data = DataService.get(player)
	if not data then
		return
	end
	local now = os.clock()
	if now - (lastBuy[player] or 0) < 0.2 then
		return
	end
	lastBuy[player] = now
	local state = player:GetAttribute("RunState")
	if state == "Sledding" or state == "Flying" then
		Net.event("Notice"):FireClient(player, "Upgrade after your run")
		return
	end
	local level = data.Upgrades[name]
	if level >= Config.Upgrades[name].MaxLevel then
		return
	end
	local price = Config.price(name, level)
	if data.Coins < price then
		Net.event("Notice"):FireClient(player, "Not enough coins")
		return
	end
	data.Coins -= price
	data.Upgrades[name] = level + 1
	mirror(player, data)
end

function Upgrades.start()
	-- leaderstats first: the Studio mock store can load a profile synchronously.
	Players.PlayerAdded:Connect(ensureLeaderstats)
	for _, p in Players:GetPlayers() do
		ensureLeaderstats(p)
	end
	DataService.Loaded:Connect(mirror)
	DataService.start(STORE, DEFAULTS, sanitize)
	Players.PlayerRemoving:Connect(function(p)
		lastBuy[p] = nil
	end)
	Net.event("Buy").OnServerEvent:Connect(onBuy)
	Net.event("SledShop").OnServerEvent:Connect(onSledShop)
	Net.event("Trail").OnServerEvent:Connect(onTrail)
end

return Upgrades
