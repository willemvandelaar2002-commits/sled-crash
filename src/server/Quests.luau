--!strict
-- Daily quests. Every UTC day each player gets Config.Quests.PerDay quests from
-- the pool (same set all day: seeded by day + UserId), saved in the profile
-- (data.Quests = { Day, List = { { Id, Goal, Reward, Progress, Claimed } } }).
-- Progress comes from finished runs; the client claims finished quests for
-- coins (server re-checks). State goes to the owner via the QuestState remote.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local DataService = require(script.Parent.Kit.DataService)
local Upgrades = require(script.Parent.Upgrades)

local Q = Config.Quests

local Quests = {}

local lastClaim: { [Player]: number } = {}

local function today(): number
	return math.floor(os.time() / 86400)
end

local function poolEntry(id: string): any
	for _, e in Q.Pool do
		if e.Id == id then
			return e
		end
	end
	return nil
end

local function roll(player: Player, data: any)
	local day = today()
	local rng = Random.new(day * 7919 + player.UserId % 1000003)
	local best = data.Best
	local eligible = {}
	for _, e in Q.Pool do
		if best >= (e.MinBest or 0) then
			table.insert(eligible, e)
		end
	end
	-- Fisher-Yates with the seeded rng
	for i = #eligible, 2, -1 do
		local j = rng:NextInteger(1, i)
		eligible[i], eligible[j] = eligible[j], eligible[i]
	end
	local list = {}
	local scale = 1 + best * Q.RewardPerBest
	for i = 1, math.min(Q.PerDay, #eligible) do
		local e = eligible[i]
		local goal: number
		if e.Id == "Flight" then
			-- just above what this player can do: the first tier past 80% of their best
			goal = e.Goals[#e.Goals]
			for _, g in e.Goals do
				if g > best * 0.8 then
					goal = g
					break
				end
			end
		else
			goal = e.Goals[rng:NextInteger(1, #e.Goals)]
		end
		table.insert(list, { Id = e.Id, Goal = goal, Reward = math.floor(e.Reward * scale / 10) * 10, Progress = 0, Claimed = false })
	end
	data.Quests = { Day = day, List = list }
end

local function push(player: Player, data: any)
	local out = {}
	for _, q in data.Quests.List do
		local e = poolEntry(q.Id)
		table.insert(out, {
			text = if e then string.format(e.Text, q.Goal) else q.Id,
			goal = q.Goal,
			progress = q.Progress,
			reward = q.Reward,
			claimed = q.Claimed,
		})
	end
	Net.event("QuestState"):FireClient(player, { list = out, resetAt = (data.Quests.Day + 1) * 86400 })
end

local function ensure(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	if data.Quests.Day ~= today() then
		roll(player, data)
	end
	push(player, data)
end

-- After every finished run. kinds = { [kind] = count } smashed this run.
function Quests.onRun(player: Player, distance: number, smashes: number, kinds: { [string]: number })
	local data = DataService.get(player)
	if not data then
		return
	end
	if data.Quests.Day ~= today() then
		roll(player, data)
	end
	local presents = (kinds.Present or 0) + (kinds.GoldPresent or 0)
	for _, q in data.Quests.List do
		local gain = 0
		if q.Id == "Runs" then
			gain = 1
		elseif q.Id == "Total" then
			gain = distance
		elseif q.Id == "Smash" then
			gain = smashes
		elseif q.Id == "Presents" then
			gain = presents
		elseif q.Id == "Gold" then
			gain = kinds.GoldPresent or 0
		elseif q.Id == "Bones" then
			gain = kinds.Bones or 0
		end
		if q.Id == "Flight" then
			q.Progress = math.min(q.Goal, math.max(q.Progress, math.floor(distance)))
		else
			q.Progress = math.min(q.Goal, q.Progress + math.floor(gain))
		end
	end
	push(player, data)
end

local function onClaim(player: Player, action: unknown, index: unknown)
	if action ~= "Claim" or typeof(index) ~= "number" then
		return
	end
	local now = os.clock()
	if now - (lastClaim[player] or 0) < 0.3 then
		return
	end
	lastClaim[player] = now
	local data = DataService.get(player)
	if not data or data.Quests.Day ~= today() then
		return
	end
	local q = data.Quests.List[index]
	if not q or q.Claimed or q.Progress < q.Goal then
		return
	end
	q.Claimed = true -- mark first, then pay (one payout per quest)
	Upgrades.addCoins(player, q.Reward)
	push(player, data)
end

function Quests.start()
	DataService.Loaded:Connect(function(player)
		ensure(player)
	end)
	for _, p in Players:GetPlayers() do
		task.spawn(ensure, p)
	end
	Players.PlayerRemoving:Connect(function(p)
		lastClaim[p] = nil
	end)
	Net.event("Quests").OnServerEvent:Connect(onClaim)
	-- the client asks once its UI exists (the first push can come before that)
	local lastAsk: { [Player]: number } = {}
	Net.event("QuestState").OnServerEvent:Connect(function(player)
		if os.clock() - (lastAsk[player] or 0) < 2 then
			return
		end
		lastAsk[player] = os.clock()
		ensure(player)
	end)
	-- day rollover for players who stay online past midnight UTC
	task.spawn(function()
		while true do
			task.wait(60)
			for _, p in Players:GetPlayers() do
				local data = DataService.get(p)
				if data and data.Quests.Day ~= today() then
					ensure(p)
				end
			end
		end
	end)
end

return Quests
