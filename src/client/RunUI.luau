--!strict
-- The HUD, in Crush It's Style kit look (chunky studded panels, glossy
-- buttons, Fredoka with a heavy outline):
--   top right    coins + best distance pills (coins count up, "+X" pop)
--   Idle         big GO! button + steering hint
--   Sledding     speed bar + steering hint
--   Flying       huge distance counter, progress bar to your best, smash pop-ups
--   Result       result card: distance, smashes, coin breakdown, NEW RECORD!, countdown

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Engine = game:GetService("RunService")

local Track = require(ReplicatedStorage.Shared.Track)
local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Style = require(ReplicatedStorage.Shared.Kit.Style)

local player = Players.LocalPlayer
local C = Color3.fromRGB

local RunUI = {}

local function make(className: string, props: { [string]: any }): any
	local i = Instance.new(className)
	for k, v in props do
		if k ~= "Parent" then
			(i :: any)[k] = v
		end
	end
	i.Parent = props.Parent
	return i
end

local sounds: { [string]: Sound } = {}
function RunUI.play(name: string, volume: number?)
	local id = (Config.Sounds :: any)[name]
	if not id then
		return
	end
	local s = sounds[name]
	if not s then
		s = Instance.new("Sound")
		s.SoundId = "rbxassetid://" .. id
		s.Volume = volume or 0.5
		s.Parent = SoundService
		sounds[name] = s
	end
	SoundService:PlayLocalSound(s)
end

-- A bold text label (Style.bold: thick outline + drop shadow).
local function bold(parent: Instance, props: { [string]: any }, thickness: number?): TextLabel
	local l = make("TextLabel", { TextColor3 = Color3.new(1, 1, 1) })
	for k, v in props do
		if k ~= "Parent" then
			(l :: any)[k] = v
		end
	end
	l.BackgroundTransparency = 1
	l.Font = Style.Font
	l.TextScaled = true
	l.Parent = parent
	Style.bold(l, thickness)
	return l
end

local function steerHint(): string
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return "Steer with the stick"
	end
	return "Steer with  A / D"
end

local function bestDistance(): number
	local ls = player:FindFirstChild("leaderstats")
	local b = ls and ls:FindFirstChild("Best") :: IntValue?
	return b and b.Value or 0
end

local function popIn(gui: GuiObject)
	local scale = gui:FindFirstChild("PopScale") :: UIScale? or make("UIScale", { Name = "PopScale", Parent = gui })
	scale.Scale = 0.4
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

function RunUI.start()
	local gui = make("ScreenGui", {
		Name = "HUD",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})
	local uiScale = make("UIScale", { Parent = gui })
	local function rescale()
		uiScale.Scale = if Style.compact() then 0.7 else 1
	end
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

	------------------------------------------------------------------ stat pills
	local stats = make("Frame", {
		Name = "Stats",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 10),
		Size = UDim2.fromOffset(220, 124),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	local function pill(order: number, color: Color3): (Frame, Frame)
		local p = make("Frame", { Position = UDim2.fromOffset(0, (order - 1) * 64), Size = UDim2.fromOffset(220, 54), Parent = stats })
		Style.panel(p, color)
		local iconBox = make("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, -10, 0.5, 0),
			Size = UDim2.fromOffset(64, 64),
			BackgroundTransparency = 1,
			ZIndex = 3,
			Parent = p,
		})
		return p, iconBox
	end
	local coinPill, coinIcon = pill(1, C(255, 196, 40))
	Style.icon(coinIcon, "Cash")
	local coinLabel = bold(coinPill, {
		Position = UDim2.fromOffset(58, 6),
		Size = UDim2.new(1, -68, 1, -12),
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "0",
		ZIndex = 4,
	})
	local bestPill, bestIcon = pill(2, Style.Colors.Blue)
	bold(bestIcon, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.55, 0.5),
		Size = UDim2.fromScale(0.8, 0.45),
		Text = "BEST",
		ZIndex = 4,
	}, 2)
	local bestLabel = bold(bestPill, {
		Position = UDim2.fromOffset(58, 6),
		Size = UDim2.new(1, -68, 1, -12),
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "0 m",
		ZIndex = 4,
	})

	-- Coins count up; a "+X" pops next to the pill on income.
	local shownCoins = 0
	local coinTween: Tween? = nil
	local counter = make("IntValue", { Parent = coinPill })
	counter.Changed:Connect(function(v: number)
		coinLabel.Text = string.format("%d", v)
	end)
	local function onCoins(value: number)
		if coinTween then
			coinTween:Cancel()
		end
		if value > shownCoins then
			local gain = value - shownCoins
			local pop = bold(gui, {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -20, 0, 66),
				Size = UDim2.fromOffset(180, 38),
				TextXAlignment = Enum.TextXAlignment.Right,
				Text = "+" .. gain,
				TextColor3 = C(255, 222, 70),
				ZIndex = 10,
			})
			TweenService:Create(pop, TweenInfo.new(1.2, Enum.EasingStyle.Quad), { Position = UDim2.new(1, -20, 0, 120) }):Play()
			task.delay(1.2, function()
				pop:Destroy()
			end)
			coinTween = TweenService:Create(counter, TweenInfo.new(0.8, Enum.EasingStyle.Quad), { Value = value })
			;(coinTween :: Tween):Play()
		else
			counter.Value = value -- spending: snap
		end
		shownCoins = value
	end
	task.spawn(function()
		local ls = player:WaitForChild("leaderstats")
		local coins = ls:WaitForChild("Coins") :: IntValue
		local best = ls:WaitForChild("Best") :: IntValue
		shownCoins = coins.Value
		counter.Value = coins.Value
		coins.Changed:Connect(onCoins)
		bestLabel.Text = best.Value .. " m"
		best.Changed:Connect(function(v)
			bestLabel.Text = v .. " m"
		end)
	end)

	-- Saving off (load failed or another server owns the profile): say so plainly.
	local saveOff = make("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 138),
		Size = UDim2.fromOffset(220, 40),
		Visible = false,
		Parent = gui,
	})
	Style.panel(saveOff, Style.Colors.Red)
	bold(saveOff, {
		Position = UDim2.fromOffset(8, 6),
		Size = UDim2.new(1, -16, 1, -12),
		Text = "Saving is off - rejoin",
		ZIndex = 4,
	}, 2)
	local function onSaveOff()
		saveOff.Visible = player:GetAttribute("SaveOff") == true
	end
	player:GetAttributeChangedSignal("SaveOff"):Connect(onSaveOff)
	onSaveOff()

	------------------------------------------------------------------ GO
	local goHolder = make("Frame", {
		Name = "GoHolder",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -30),
		Size = UDim2.fromOffset(300, 150),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	local go = make("TextButton", {
		Name = "Go",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(280, 104),
		Text = "",
		Parent = goHolder,
	})
	Style.button(go, Style.Colors.Green)
	Style.buttonStuds(go, Style.Colors.Green)
	bold(go, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.47),
		Size = UDim2.fromScale(0.8, 0.72),
		Text = "GO!",
		ZIndex = 5,
	}, 4)
	Style.wobble(go, 2, 1.2)
	bold(goHolder, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(300, 30),
		Text = steerHint(),
		TextColor3 = C(220, 236, 255),
	}, 2)

	go.Activated:Connect(function()
		goHolder.Visible = false -- hide at once; RunState confirms (or Idle brings it back)
		Net.event("Go"):FireServer()
		task.delay(1.5, function()
			if player:GetAttribute("RunState") == "Idle" then
				goHolder.Visible = true -- server refused (e.g. still spawning)
			end
		end)
	end)

	------------------------------------------------------------------ speed bar (sledding)
	local speedBox = make("Frame", {
		Name = "Speed",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -40),
		Size = UDim2.fromOffset(360, 74),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	local speedBar = make("Frame", { Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 0, 34), Parent = speedBox })
	Style.panel(speedBar, C(40, 50, 75))
	local speedFill = make("Frame", {
		Position = UDim2.fromOffset(6, 6),
		Size = UDim2.new(0, 0, 1, -12),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = speedBar,
	})
	make("UICorner", { CornerRadius = UDim.new(0, 6), Parent = speedFill })
	make("UIGradient", {
		Color = ColorSequence.new(C(90, 220, 255), C(255, 90, 90)),
		Parent = speedFill,
	})
	local speedLabel = bold(speedBar, {
		Size = UDim2.fromScale(1, 1),
		Text = "SPEED",
		ZIndex = 5,
	}, 2)
	bold(speedBox, { Size = UDim2.new(1, 0, 0, 28), Text = steerHint(), TextColor3 = C(220, 236, 255) }, 2)

	------------------------------------------------------------------ distance (flying)
	local flight = make("Frame", {
		Name = "Flight",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 14),
		Size = UDim2.fromOffset(460, 160),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	local distLabel = bold(flight, { Size = UDim2.new(1, 0, 0, 96), Text = "0 m" }, 5)
	local recordTag = bold(flight, {
		Position = UDim2.fromOffset(0, 96),
		Size = UDim2.new(1, 0, 0, 30),
		Text = "NEW RECORD!",
		TextColor3 = C(255, 222, 70),
		Visible = false,
	}, 3)
	local progress = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 132),
		Size = UDim2.fromOffset(360, 22),
		Parent = flight,
	})
	Style.panel(progress, C(40, 50, 75))
	local progressFill = make("Frame", {
		Position = UDim2.fromOffset(5, 5),
		Size = UDim2.new(0, 0, 1, -10),
		BackgroundColor3 = C(255, 210, 68),
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = progress,
	})
	make("UICorner", { CornerRadius = UDim.new(0, 5), Parent = progressFill })
	local progressText = bold(progress, {
		Size = UDim2.fromScale(1, 1),
		Text = "",
		ZIndex = 5,
	}, 2)

	------------------------------------------------------------------ result card
	local result = make("Frame", {
		Name = "Result",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromOffset(440, 330),
		Visible = false,
		Parent = gui,
	})
	Style.panel(result, C(52, 118, 230), C(28, 56, 140))
	Style.sunburst(result, { center = UDim2.fromScale(0.5, 0.36), count = 14, alpha = 0.75, spin = 12, gate = result, zIndex = 1 })
	local rTitle = bold(result, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 14),
		Size = UDim2.new(1, -40, 0, 40),
		Text = "RUN OVER",
		ZIndex = 4,
	}, 3)
	local rDist = bold(result, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 56),
		Size = UDim2.new(1, -40, 0, 84),
		Text = "0 m",
		ZIndex = 4,
	}, 5)
	local rows = make("Frame", {
		Position = UDim2.fromOffset(30, 150),
		Size = UDim2.new(1, -60, 0, 120),
		BackgroundTransparency = 1,
		ZIndex = 4,
		Parent = result,
	})
	local function row(y: number, left: string, color: Color3?): (TextLabel, TextLabel)
		local l = bold(rows, {
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.new(0.62, 0, 0, 32),
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = left,
			ZIndex = 5,
		}, 2)
		local r = bold(rows, {
			Position = UDim2.new(0.62, 0, 0, y),
			Size = UDim2.new(0.38, 0, 0, 32),
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = "",
			TextColor3 = color or C(255, 222, 70),
			ZIndex = 5,
		}, 2)
		return l, r
	end
	local _, rDistCoins = row(0, "Distance")
	local rSmashL, rSmashCoins = row(38, "Smashes")
	make("Frame", { Position = UDim2.fromOffset(0, 78), Size = UDim2.new(1, 0, 0, 3), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.4, BorderSizePixel = 0, ZIndex = 5, Parent = rows })
	local _, rTotal = row(86, "Total")
	local rFooter = bold(result, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.new(1, -40, 0, 26),
		Text = "",
		TextColor3 = C(200, 220, 255),
		ZIndex = 4,
	}, 2)
	local rainbow: UIGradient? = nil

	------------------------------------------------------------------ notice
	local notice = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -200),
		Size = UDim2.fromOffset(360, 46),
		Visible = false,
		Parent = gui,
	})
	Style.panel(notice, Style.Colors.Red)
	local noticeText = bold(notice, { Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -20, 1, -12), Text = "", ZIndex = 4 }, 2)

	------------------------------------------------------------------ state machine
	local loop: RBXScriptConnection? = nil
	local runBest = 0
	local function stopLoop()
		if loop then
			loop:Disconnect()
			loop = nil
		end
	end

	local function onState()
		local state = player:GetAttribute("RunState")
		goHolder.Visible = state == "Idle"
		speedBox.Visible = state == "Sledding"
		flight.Visible = state == "Flying"
		if state == "Idle" then
			result.Visible = false
		end
		stopLoop()
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if state == "Sledding" and root and char then
			runBest = bestDistance()
			loop = Engine.RenderStepped:Connect(function()
				local top = (char:GetAttribute("TopSpeed") :: number?) or Config.Sled.BaseTopSpeed
				local v = root.AssemblyLinearVelocity.Magnitude
				local f = math.clamp(v / top, 0, 1)
				speedFill.Size = UDim2.new(f, -12 * f, 1, -12)
				speedLabel.Text = string.format("%d", math.floor(v))
			end)
		elseif state == "Flying" and root then
			recordTag.Visible = false
			distLabel.TextColor3 = Color3.new(1, 1, 1)
			loop = Engine.RenderStepped:Connect(function()
				local d = math.floor(Track.distance(root.Position))
				distLabel.Text = d .. " m"
				if runBest > 0 then
					local f = math.clamp(d / runBest, 0, 1)
					progressFill.Size = UDim2.new(f, -10 * f, 1, -10)
					progressText.Text = if d > runBest then "BEST BEATEN!" else ("BEST " .. runBest .. " m")
					if d > runBest and not recordTag.Visible then
						recordTag.Visible = true
						distLabel.TextColor3 = C(255, 222, 70)
						popIn(recordTag)
					end
				else
					progressFill.Size = UDim2.new(0, 0, 1, -10)
					progressText.Text = "FIRST FLIGHT!"
				end
			end)
		end
	end
	player:GetAttributeChangedSignal("RunState"):Connect(onState)
	onState()

	------------------------------------------------------------------ smash pop-ups
	local SMASH_COLORS = { Snowman = C(220, 240, 255), Present = C(255, 120, 170), Tree = C(120, 230, 110), GoldPresent = C(255, 215, 60) }
	local SMASH_NAMES = { Snowman = "SNOWMAN", Present = "PRESENT", Tree = "TREE", GoldPresent = "GOLD PRESENT" }
	Net.event("Smashed").OnClientEvent:Connect(function(h: any)
		RunUI.play(if h.kind == "Snowman" then "SmashSoft" else "SmashWood", 0.7)
		if h.kind == "GoldPresent" then
			RunUI.play("Record", 0.4)
		end
		local x = 0.5 + (math.random() - 0.5) * 0.3
		local y = 0.42 + (math.random() - 0.5) * 0.12
		local pop = bold(gui, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, y),
			Size = UDim2.fromOffset(300, 64),
			Text = if (h.zone or 1) > 1
				then string.format("%s! +%d  x%.1f", SMASH_NAMES[h.kind] or h.kind, h.coins, h.zone)
				else string.format("%s! +%d", SMASH_NAMES[h.kind] or h.kind, h.coins),
			TextColor3 = SMASH_COLORS[h.kind] or Color3.new(1, 1, 1),
			Rotation = (math.random() - 0.5) * 16,
			ZIndex = 10,
		}, 4)
		popIn(pop)
		TweenService:Create(pop, TweenInfo.new(1.1, Enum.EasingStyle.Quad), { Position = UDim2.fromScale(x, y - 0.12) }):Play()
		task.delay(1.1, function()
			pop:Destroy()
		end)
	end)

	------------------------------------------------------------------ result
	Net.event("RunResult").OnClientEvent:Connect(function(r: any)
		rTitle.Text = if r.newRecord then "NEW RECORD!" else "RUN OVER"
		if r.newRecord then
			if not rainbow then
				local face = rTitle:FindFirstChild("Face") :: TextLabel?
				if face then
					rainbow = Style.rainbow(face, 0.6)
				end
			end
			RunUI.play("Record", 0.6)
		else
			if rainbow then
				rainbow:Destroy()
				rainbow = nil
			end
			RunUI.play("Coin", 0.6)
		end
		rDist.Text = r.distance .. " m"
		rDistCoins.Text = "+" .. (r.distanceCoins or r.distance)
		rSmashL.Text = string.format("Smashes  x%d", r.smashes)
		rSmashCoins.Text = "+" .. (r.smashCoins or 0)
		rTotal.Text = "+" .. r.coins
		result.Visible = true
		popIn(result)
		task.spawn(function()
			for i = Config.Run.ResultTime, 1, -1 do
				if not result.Visible then
					return
				end
				rFooter.Text = "Back to the top in " .. i
				task.wait(1)
			end
		end)
		task.delay(Config.Run.ResultTime + 0.5, function()
			result.Visible = false
		end)
	end)

	local noticeId = 0
	Net.event("Notice").OnClientEvent:Connect(function(text: string)
		noticeId += 1
		local id = noticeId
		noticeText.Text = text
		notice.Visible = true
		popIn(notice)
		task.delay(2, function()
			if noticeId == id then
				notice.Visible = false
			end
		end)
	end)
end

return RunUI
