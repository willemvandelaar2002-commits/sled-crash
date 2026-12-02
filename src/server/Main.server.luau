--!strict
-- Sled Crash server entry point.

local World = require(script.Parent.World)
local Breakables = require(script.Parent.Breakables)
local Upgrades = require(script.Parent.Upgrades)
local RunService = require(script.Parent.RunService)
local Quests = require(script.Parent.Quests)
local Leaderboard = require(script.Parent.Leaderboard)

World.build()
Breakables.build()
Upgrades.start()
Quests.start()
Leaderboard.start()
RunService.start()
