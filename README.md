# Sled Crash

Ragdoll sled game. Sled down, launch off the kicker, ragdoll across the
snowfield, smash things, earn coins, upgrade. No monetization yet.

```
rojo serve --port 34874
```

(Crush It uses 34873, WarChest the default.) Connect from the Rojo plugin in
an empty Baseplate place. Delete the Baseplate part (the map is built in code
at Y = 0). The avatar must be R15 (the default).

## Loop

GO → sled down a 400-stud, 25° slope → kicker → ragdoll launch → tumble over
the 1500-stud snowfield → distance + smashes → coins → upgrade Sled / Ramp.

## Files

| File | What |
|---|---|
| `src/shared/Config.luau` | every number: speeds, launch, prices, coin values |
| `src/shared/Track.luau` | track geometry + distance (server and client agree) |
| `src/shared/Ragdoll.luau` | R15 ragdoll: build sockets once, toggle on/off |
| `src/shared/Groups.luau`, `Net.luau` | collision group names, remotes |
| `src/server/World.luau` | map, launch zone, signs, collision groups |
| `src/server/RunService.luau` | run lifecycle, distance clamp, coins, respawn |
| `src/server/SledController.luau` | create / weld / detach the sled |
| `src/server/Breakables.luau` | snowmen, presents, trees: smash + respawn |
| `src/server/Upgrades.luau` | player progress on the saved profile: coins, best, levels, stats; purchases |
| `src/server/Kit/DataService.luau` | saving (from Crush It's kit): session lock, retries, autosave, BindToClose |
| `src/server/Models.luau` | part-built sled, snowman, present, Christmas tree, pines, arch, flags |
| `src/shared/Kit/Style.luau` | Crush It's UI kit (panels, buttons, bold text) |
| `src/client/Juice.luau` | FOV, speed lines, launch punch, impact shake, smash bursts |
| `src/client/Ambience.luau` | snowfall |
| `src/client/SledClient.luau` | drives the sled, steering, local launch + ragdoll |
| `src/client/RunUI.luau`, `UpgradeUI.luau` | GO, distance, result, upgrade panel |

## Who does what

The server owns run state, coins, upgrades, smashes and the final distance
(clamped to what your upgrade levels can reach). The client only sends `Go`
and `Buy`. A player's character (and the sled welded to it) is simulated by
that player's client, so the sled's movers, steering and the ragdoll state
change run there.

## Saving

`Upgrades.luau` is the only code that changes player data; the profile in
`Kit/DataService` is the source of truth (store `SledCrash_v1`, key
`player_<UserId>`, `Schema = 1`). A session that can't load or loses its lock
gets `SaveOff = true`: it never writes, and the HUD says "Saving is off".

Studio plays on an in-memory test save by default, so testing never touches
live data. Set the ServerStorage attribute `RealData = true` to test the real
DataStore (the place must be published, with Studio API access on).

Before any release that changes data code: snapshot the DataStore first.
