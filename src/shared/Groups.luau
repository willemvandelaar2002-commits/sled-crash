--!strict
-- Collision group names (registered by server/World).
--   Players  : standing characters  — not with Players/Riders/Ragdolls/Sleds
--   Riders   : characters on a sled  — collide with nothing (only the sled touches snow)
--   Ragdolls : launched bodies       — world only, never other players
--   Sleds    : sleds                 — world only
--   Debris   : smashed breakable bits — world only, never slows a runner
return {
	Players = "Players",
	Riders = "Riders",
	Ragdolls = "Ragdolls",
	Sleds = "Sleds",
	Debris = "Debris",
}
