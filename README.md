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
| `src/shared/Models.luau` | part-built sleds (5 styles), snowman, presents, gold present, Christmas tree, pines, arch, flags |
| `src/client/SledShop.luau` | SLEDS button + shop window with 3D previews |
| `src/server/Quests.luau`, `src/client/QuestUI.luau` | daily quests (3 per UTC day), QUESTS button + window |
| `src/client/GoalsUI.luau` | NEXT GOAL bar, MAP window, NEW ZONE DISCOVERED card |
| `src/server/Leaderboard.luau` | global longest-flight board (OrderedDataStore `BestDistance_v1`) by the spawn |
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

## A run

- Slope: coin trails to steer into (`Config.Course`, positions in
  `shared/Course.luau`, drawn per player by `client/Pickups.luau`, paid by the
  server from your path) and boost pads (+30% speed, fading).
- Flight: air-time coins (server raycasts under the body), smashes, and the
  Hall of Meat: hard impacts (server velocity from position windows) break 1-4
  bones from the body part that hit the ground (lowest part); special bones
  (skull, spine, pelvis) pay most; several bones in one hit = combo bonus.
  `client/MeatUI.luau` shows a body figure that lights up red.
- Ragdoll (`shared/Ragdoll.luau`): loose joint limits, per-limb spin at
  launch; handles Motor6D *and* AnimationConstraint joints (Roblox's avatar
  joint upgrade replaces Motor6Ds; without this the body flew rigid).
- Field (8000 m, `Config.Zones`): Snowfield, Frozen Lake (slippery ice),
  Igloo Village, Ice Canyon, Pine Forest, Aurora Plains, Glacier Peaks,
  Yeti Valley, North Pole. HUD shows the zone and "NEXT". Invisible walls at
  the edges and the end; the ground is 40 studs thick and lives in a
  Persistent model (`Map.Ground`) so fast bodies never outrun streaming.
- Balance: upgrade levels act through a square root (`Config.effective`), so
  distance grows ~linearly: level 0 ~250 m, mid-game ~1.6 km, maxed ~5.8 km.
- SLIDING NOW (top left) lists everyone on a run with their live distance.

## Air poses

Keys 1-3 or the buttons at the bottom; pick one on the slope and it snaps on
at the lip; press again to go limp. `client/AirControl.luau`, numbers in
`Config.Poses`:
- EAGLE (from the start): spread, belly down, -15% gravity, strong A/D steer.
- CANNON (Frozen Lake): tucked, spinning, very bouncy -> more impacts/bones.
- TORPEDO (Igloo Village): straight, head first, +12% speed once, skims on landing.
Poses are client-only "muscles" (an AlignOrientation per joint on the ragdoll
sockets) - re-enabling the joints doesn't work, the server's ragdoll state
replicates over it. A/D steers a little in any pose.

## Goals

- The zones are the long-term goal. First time in a zone (checked by the
  server mid-flight, distance capped like the result): +coins (250 ... 50,000)
  and a flight trail unlock, with a NEW ZONE DISCOVERED card.
- NEXT GOAL bar between runs, MAP window (zones, rewards, equip trails),
  result card shows the next zone and how far it is.
- Saved as `Progress.Zone` and `Trails` in the profile.

## Progression

- Upgrades (coins, x1.6 price per level): Faster Sled (+8% speed), Bigger Ramp
  (+10% launch), Glider (-3% gravity in flight per level, max 10).
- Sleds (bought once, equip any owned): Wooden, Racer, Bobsled, Rocket Sled,
  Golden Sled; each multiplies speed and launch (`Config.SledTypes`).
- Smash coins grow with distance: x1.5 per 250 m past the lip; 8 gold presents
  (150 coins) sit past 800 m.

## Daily quests and leaderboard

- 3 quests per UTC day from `Config.Quests.Pool`, seeded by day + UserId, saved
  in the profile. Progress from finished runs; CLAIM pays coins (reward grows
  with your best distance). The "Fly X m in one run" goal sits just above your best.
- Leaderboard: best distances in an OrderedDataStore, only ever raised, written
  at most once a minute per player (and on leave); top 10 refreshed every
  minute. Studio shows a test board from this server's players.

## Saving

`Upgrades.luau` is the only code that changes player data; the profile in
`Kit/DataService` is the source of truth (store `SledCrash_v1`, key
`player_<UserId>`, `Schema = 1`). A session that can't load or loses its lock
gets `SaveOff = true`: it never writes, and the HUD says "Saving is off".

Studio plays on an in-memory test save by default, so testing never touches
live data. Set the ServerStorage attribute `RealData = true` to test the real
DataStore (the place must be published, with Studio API access on).

Before any release that changes data code: snapshot the DataStore first.
