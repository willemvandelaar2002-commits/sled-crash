--!strict
-- Sled Crash entry point. Prototype: no saving, no monetization.

local World = require(script.Parent.World)
local Breakables = require(script.Parent.Breakables)
local Upgrades = require(script.Parent.Upgrades)
local RunService = require(script.Parent.RunService)

World.build()
Breakables.build()
Upgrades.start()
RunService.start()
