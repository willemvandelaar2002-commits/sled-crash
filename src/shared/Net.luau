--!strict
-- RemoteEvents. The server creates them in ReplicatedStorage.Remotes; clients wait.
--
--   Go         client -> server : (nothing) start a run (server checks state)
--   Buy        client -> server : upgradeName ("Sled" | "Ramp")
--   RunResult  server -> client : { distance, smashes, coins, newRecord }
--   Notice     server -> client : text (e.g. "Not enough coins")
--   SledShop   client -> server : ("Buy" | "Equip", sledId)
--   Quests     client -> server : ("Claim", index)
--   QuestState server -> client : { list = { {text, goal, progress, reward, claimed} }, resetAt }
--   Smashed    server -> client : { kind, coins, zone, position }
--   Pickup     server -> client : coinIndex (a slope coin you took; paid at run end)
--   AirTime    server -> client : { seconds, coins }
--   Bone       server -> client : { name, coins }
--   ZoneReached server -> client : { index, name, coins, trail } — first time in a zone
--   Trail      client -> server : trailId (equip an owned trail) — you smashed something (pop-up + sound)
--
-- Steering has no remote: the client owns its character + sled physics, so it
-- steers locally (Roblox: movers added by the server to a player's character
-- arrive late). The server only trusts what it can check: run state, coins,
-- upgrades and a clamped distance.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES = { "Go", "Buy", "RunResult", "Notice", "Smashed", "SledShop", "Quests", "QuestState", "Pickup", "AirTime", "Bone", "ZoneReached", "Trail" }

local folder: Instance
if RunService:IsServer() then
	folder = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
	folder.Name = "Remotes"
	for _, name in NAMES do
		if not folder:FindFirstChild(name) then
			local e = Instance.new("RemoteEvent")
			e.Name = name
			e.Parent = folder
		end
	end
	folder.Parent = ReplicatedStorage
else
	folder = ReplicatedStorage:WaitForChild("Remotes")
end

local Net = {}

function Net.event(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

return Net
