--!strict
-- leaderstats (Coins, Best) and the two upgrades. In memory only: no saving yet.
-- Levels live in player attributes SledLevel / RampLevel so the client UI can read them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)

local Upgrades = {}

local lastBuy: { [Player]: number } = {}

local function stat(player: Player, name: string): IntValue?
	local ls = player:FindFirstChild("leaderstats")
	return ls and ls:FindFirstChild(name) :: IntValue?
end

function Upgrades.addCoins(player: Player, amount: number)
	local c = stat(player, "Coins")
	if c then
		c.Value += amount
	end
end

-- Returns true if this is a new best.
function Upgrades.submitDistance(player: Player, distance: number): boolean
	local b = stat(player, "Best")
	if b and distance > b.Value then
		b.Value = distance
		return true
	end
	return false
end

function Upgrades.level(player: Player, name: string): number
	return (player:GetAttribute(name .. "Level") :: number?) or 0
end

local function setup(player: Player)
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

local function onBuy(player: Player, name: unknown)
	-- Validate everything: type, known upgrade, state, rate, max level, coins.
	if typeof(name) ~= "string" or Config.Upgrades[name] == nil then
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
	local level = Upgrades.level(player, name)
	if level >= Config.Upgrades[name].MaxLevel then
		return
	end
	local price = Config.price(name, level)
	local coins = stat(player, "Coins")
	if not coins or coins.Value < price then
		Net.event("Notice"):FireClient(player, "Not enough coins")
		return
	end
	coins.Value -= price
	player:SetAttribute(name .. "Level", level + 1)
end

function Upgrades.start()
	Players.PlayerAdded:Connect(setup)
	for _, p in Players:GetPlayers() do
		setup(p)
	end
	Players.PlayerRemoving:Connect(function(p)
		lastBuy[p] = nil
	end)
	Net.event("Buy").OnServerEvent:Connect(onBuy)
end

return Upgrades
