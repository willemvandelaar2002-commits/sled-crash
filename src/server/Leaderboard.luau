--!strict
-- Global "longest flight" leaderboard.
--   * OrderedDataStore BestDistance_v1, key = UserId, value = best distance.
--     Written with UpdateAsync that only ever raises the value, at most once
--     per player per WriteEvery seconds (and on leave), so a run spree doesn't
--     burn the write budget.
--   * Top 10 read every RefreshEvery seconds and drawn on a board next to the
--     start platform (SurfaceGui).
--   * Studio: in-memory (same rule as Kit/DataService) unless ServerStorage
--     attribute RealData = true. If the real store fails, the board shows this
--     server's players so it is never empty.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Track = require(ReplicatedStorage.Shared.Track)
local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.Kit.DataService)

local STORE = "BestDistance_v1"
local WRITE_EVERY = 60
local REFRESH_EVERY = 60
local TOP = 10

local Leaderboard = {}

local store: OrderedDataStore? = nil
local mock: { [string]: number } = {}
local pending: { [Player]: number } = {} -- best not yet written
local lastWrite: { [Player]: number } = {}
local names: { [number]: string } = {}
local rows: { TextLabel } = {}
local footer: TextLabel? = nil

local function useMock(): boolean
	return store == nil
end

local function write(player: Player)
	local best = pending[player]
	if not best then
		return
	end
	pending[player] = nil
	lastWrite[player] = os.clock()
	local key = tostring(player.UserId)
	names[player.UserId] = player.DisplayName
	if useMock() then
		mock[key] = math.max(mock[key] or 0, best)
		return
	end
	local ok, err = pcall(function()
		(store :: OrderedDataStore):UpdateAsync(key, function(old)
			old = tonumber(old) or 0
			if best <= old then
				return nil -- never lower a record; nil = no write
			end
			return best
		end)
	end)
	if not ok then
		warn("[Leaderboard] write failed: " .. tostring(err))
		pending[player] = math.max(pending[player] or 0, best) -- try again next round
	end
end

-- Called with the player's (new) best distance.
function Leaderboard.submit(player: Player, best: number)
	if best <= 0 then
		return
	end
	pending[player] = math.max(pending[player] or 0, math.floor(best))
	if os.clock() - (lastWrite[player] or -1e9) >= WRITE_EVERY then
		task.spawn(write, player)
	end
end

local function nameOf(userId: number): string
	if names[userId] then
		return names[userId]
	end
	local p = Players:GetPlayerByUserId(userId)
	if p then
		names[userId] = p.DisplayName
		return p.DisplayName
	end
	local ok, n = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	names[userId] = if ok and n then n else ("Player " .. userId)
	return names[userId]
end

type Entry = { userId: number, best: number }

local function fetchTop(): { Entry }
	local list: { Entry } = {}
	if not useMock() then
		local ok, err = pcall(function()
			local pages = (store :: OrderedDataStore):GetSortedAsync(false, TOP)
			for _, item in pages:GetCurrentPage() do
				table.insert(list, { userId = tonumber(item.key) or 0, best = tonumber(item.value) or 0 })
			end
		end)
		if ok then
			return list
		end
		warn("[Leaderboard] read failed: " .. tostring(err))
	end
	-- mock / fallback: the in-memory store plus everyone in this server
	local merged: { [number]: number } = {}
	for k, v in mock do
		merged[tonumber(k) or 0] = v
	end
	for _, p in Players:GetPlayers() do
		local ls = p:FindFirstChild("leaderstats")
		local b = ls and ls:FindFirstChild("Best") :: IntValue?
		if b and b.Value > 0 then
			merged[p.UserId] = math.max(merged[p.UserId] or 0, b.Value)
			names[p.UserId] = p.DisplayName
		end
	end
	for id, best in merged do
		table.insert(list, { userId = id, best = best })
	end
	table.sort(list, function(a, b)
		return a.best > b.best
	end)
	while #list > TOP do
		table.remove(list)
	end
	return list
end

local function draw()
	local list = fetchTop()
	for i, label in rows do
		local e = list[i]
		label.Text = if e then string.format("%d. %s   %d m", i, nameOf(e.userId), e.best) else (i .. ".  ---")
	end
	if footer then
		footer.Text = if useMock() then "test board (Studio)" else "updates every minute"
	end
end

local function buildBoard()
	local C = Color3.fromRGB
	local top = Track.SlopeTop
	local W = Config.World
	-- beside the start platform (its -Z edge), text facing the platform
	local board = Instance.new("Part")
	board.Name = "Leaderboard"
	board.Anchored = true
	board.Size = Vector3.new(24, 20, 1)
	board.CFrame = CFrame.new(top.X - W.PlatformLength / 2, top.Y + 11, -(W.SlopeWidth / 2 + 5))
	board.Color = C(52, 118, 230)
	board.Material = Enum.Material.SmoothPlastic
	board.Parent = Workspace:FindFirstChild("Map") or Workspace
	for _, x in { -11, 11 } do
		local post = Instance.new("Part")
		post.Anchored = true
		post.Size = Vector3.new(1.2, 12, 1.2)
		post.CFrame = board.CFrame * CFrame.new(x, -15.5, 0)
		post.Color = C(240, 240, 245)
		post.Material = Enum.Material.SmoothPlastic
		post.Parent = board
	end
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back -- +Z: towards the platform
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.Parent = board
	local function label(y: number, h: number, text: string, color: Color3, stroke: number): TextLabel
		local l = Instance.new("TextLabel")
		l.Position = UDim2.new(0, 24, 0, y)
		l.Size = UDim2.new(1, -48, 0, h)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.FredokaOne
		l.TextScaled = true
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.Text = text
		l.TextColor3 = color
		local s = Instance.new("UIStroke")
		s.Thickness = stroke
		s.Color = C(19, 23, 42)
		s.Parent = l
		l.Parent = gui
		return l
	end
	local title = label(14, 70, "LONGEST FLIGHTS", C(255, 222, 70), 5)
	title.TextXAlignment = Enum.TextXAlignment.Center
	for i = 1, TOP do
		table.insert(rows, label(96 + (i - 1) * 46, 40, i .. ".  ---", if i == 1 then C(255, 222, 70) else Color3.new(1, 1, 1), 3))
	end
	footer = label(560, 30, "", C(200, 220, 255), 2)
	;(footer :: TextLabel).TextXAlignment = Enum.TextXAlignment.Center
end

function Leaderboard.start()
	local wantReal = not RunService:IsStudio() or (ServerStorage:GetAttribute("RealData") == true and ServerStorage:GetAttribute("MockData") ~= true)
	if wantReal then
		local ok, s = pcall(function()
			return DataStoreService:GetOrderedDataStore(STORE)
		end)
		if ok then
			store = s
		else
			warn("[Leaderboard] OrderedDataStore unavailable; showing this server only")
		end
	end
	buildBoard()
	-- saved records count too (a player's best from earlier sessions)
	DataService.Loaded:Connect(function(p: Player, data: any)
		Leaderboard.submit(p, data.Best)
	end)
	Players.PlayerRemoving:Connect(function(p)
		task.spawn(write, p) -- flush a pending best on leave
		lastWrite[p] = nil
	end)
	game:BindToClose(function()
		for p in pending do
			task.spawn(write, p)
		end
		task.wait(2) -- let the writes go out (DataService waits for profiles separately)
	end)
	task.spawn(function()
		task.wait(3)
		while true do
			for p in pending do
				if os.clock() - (lastWrite[p] or -1e9) >= WRITE_EVERY then
					task.spawn(write, p)
				end
			end
			draw()
			task.wait(REFRESH_EVERY)
		end
	end)
end

-- Redraw now (e.g. right after someone sets a new best in a quiet Studio test).
function Leaderboard.redrawSoon()
	task.delay(1, draw)
end

return Leaderboard
