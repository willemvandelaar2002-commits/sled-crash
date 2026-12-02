--!strict
-- GO button, live distance counter, result panel, short notices.
-- Prototype look on purpose: plain frames, no art.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Engine = game:GetService("RunService")

local Track = require(ReplicatedStorage.Shared.Track)
local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)

local player = Players.LocalPlayer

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

local function corner(parent: Instance, r: number)
	make("UICorner", { CornerRadius = UDim.new(0, r), Parent = parent })
end

function RunUI.start()
	local gui = make("ScreenGui", {
		Name = "RunUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		Parent = player:WaitForChild("PlayerGui"),
	})

	local go = make("TextButton", {
		Name = "Go",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -40),
		Size = UDim2.fromOffset(260, 110),
		BackgroundColor3 = Color3.fromRGB(60, 200, 90),
		Text = "GO",
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		TextColor3 = Color3.new(1, 1, 1),
		Parent = gui,
	})
	corner(go, 18)
	make("UIPadding", { PaddingTop = UDim.new(0, 14), PaddingBottom = UDim.new(0, 14), Parent = go })

	local dist = make("TextLabel", {
		Name = "Distance",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 20),
		Size = UDim2.fromOffset(320, 70),
		BackgroundTransparency = 1,
		Text = "0 m",
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.3,
		Visible = false,
		Parent = gui,
	})

	local result = make("Frame", {
		Name = "Result",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(340, 220),
		BackgroundColor3 = Color3.fromRGB(25, 35, 55),
		BackgroundTransparency = 0.1,
		Visible = false,
		Parent = gui,
	})
	corner(result, 16)
	make("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = result,
	})
	local function line(order: number, size: number, color: Color3): TextLabel
		return make("TextLabel", {
			LayoutOrder = order,
			Size = UDim2.new(1, -20, 0, size),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			TextScaled = true,
			TextColor3 = color,
			Text = "",
			Parent = result,
		})
	end
	local record = line(1, 34, Color3.fromRGB(255, 210, 60))
	local rDist = line(2, 48, Color3.new(1, 1, 1))
	local rSmash = line(3, 28, Color3.fromRGB(190, 215, 255))
	local rCoins = line(4, 32, Color3.fromRGB(255, 220, 90))

	local notice = make("TextLabel", {
		Name = "Notice",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -160),
		Size = UDim2.fromOffset(360, 32),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextScaled = true,
		TextColor3 = Color3.fromRGB(255, 120, 120),
		TextStrokeTransparency = 0.4,
		Text = "",
		Parent = gui,
	})

	go.Activated:Connect(function()
		go.Visible = false -- hide at once; the server's RunState confirms (or Idle brings it back)
		Net.event("Go"):FireServer()
		task.delay(1.5, function()
			if player:GetAttribute("RunState") == "Idle" then
				go.Visible = true -- server refused (e.g. still spawning)
			end
		end)
	end)

	local distConn: RBXScriptConnection? = nil
	local function onState()
		local state = player:GetAttribute("RunState")
		go.Visible = state == "Idle"
		if state == "Idle" then
			result.Visible = false
		end
		if state == "Flying" then
			dist.Visible = true
			if not distConn then
				distConn = Engine.RenderStepped:Connect(function()
					local char = player.Character
					local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
					if root then
						dist.Text = string.format("%d m", math.floor(Track.distance(root.Position)))
					end
				end)
			end
		else
			dist.Visible = false
			if distConn then
				distConn:Disconnect()
				distConn = nil
			end
		end
	end
	player:GetAttributeChangedSignal("RunState"):Connect(onState)
	onState()

	Net.event("RunResult").OnClientEvent:Connect(function(r: any)
		record.Text = if r.newRecord then "NEW RECORD!" else ""
		record.Visible = r.newRecord == true
		rDist.Text = string.format("%d m", r.distance)
		rSmash.Text = string.format("Smashes: %d", r.smashes)
		rCoins.Text = string.format("+%d coins", r.coins)
		result.Visible = true
		task.delay(Config.Run.ResultTime + 0.5, function()
			result.Visible = false
		end)
	end)

	local noticeId = 0
	Net.event("Notice").OnClientEvent:Connect(function(text: string)
		noticeId += 1
		local id = noticeId
		notice.Text = text
		task.delay(2, function()
			if noticeId == id then
				notice.Text = ""
			end
		end)
	end)
end

return RunUI
