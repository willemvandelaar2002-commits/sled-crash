--!strict
-- Hall of Meat (after Skate): a small body figure on the right during the
-- flight and the result. Every broken bone lights its body part up red, the
-- MEAT score counts up, special bones (skull, spine, pelvis) and multi-bone
-- combos get a short shout. Replaces the old "CRACK! ..." text pop.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Net = require(ReplicatedStorage.Shared.Net)
local Style = require(ReplicatedStorage.Shared.Kit.Style)
local RunUI = require(script.Parent.RunUI)

local player = Players.LocalPlayer
local C = Color3.fromRGB
local BONE = C(235, 235, 225)
local HURT = C(235, 45, 50)

local MeatUI = {}

-- Which figure piece shows which bone.
local PIECE_OF: { [string]: string } = {
	Skull = "Head", Jaw = "Head", Nose = "Head",
	Collarbone = "Chest", Ribs = "Chest",
	Spine = "Pelvis", Tailbone = "Pelvis", Pelvis = "Pelvis",
	["Left arm"] = "LUpperArm", ["Left wrist"] = "LLowerArm",
	["Right arm"] = "RUpperArm", ["Right wrist"] = "RLowerArm",
	["Left femur"] = "LThigh", ["Left knee"] = "LShin", ["Left ankle"] = "LShin",
	["Right femur"] = "RThigh", ["Right knee"] = "RShin", ["Right ankle"] = "RShin",
}

-- name = { x, y, w, h, rotation, round }
local LAYOUT: { [string]: { number } } = {
	Head = { 60, 8, 34, 34, 0, 1 },
	Chest = { 55, 46, 44, 46, 0, 0 },
	Pelvis = { 57, 94, 40, 22, 0, 0 },
	LUpperArm = { 36, 50, 14, 38, 12, 0 },
	LLowerArm = { 28, 88, 13, 36, 6, 0 },
	RUpperArm = { 104, 50, 14, 38, -12, 0 },
	RLowerArm = { 113, 88, 13, 36, -6, 0 },
	LThigh = { 58, 118, 17, 44, 3, 0 },
	LShin = { 57, 164, 15, 46, 0, 0 },
	RThigh = { 79, 118, 17, 44, -3, 0 },
	RShin = { 82, 164, 15, 46, 0, 0 },
}

local function bold(parent: Instance, props: { [string]: any }, thickness: number?): TextLabel
	local l = Instance.new("TextLabel")
	l.TextColor3 = Color3.new(1, 1, 1)
	for k, v in props do
		(l :: any)[k] = v
	end
	l.BackgroundTransparency = 1
	l.Font = Style.Font
	l.TextScaled = true
	l.Parent = parent
	Style.bold(l, thickness)
	return l
end

function MeatUI.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "MeatUI"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")
	local scale = Instance.new("UIScale")
	scale.Scale = if Style.compact() then 0.7 else 1
	scale.Parent = gui

	local panel = Instance.new("Frame")
	panel.Name = "HallOfMeat"
	panel.AnchorPoint = Vector2.new(1, 0.5)
	panel.Position = UDim2.new(1, -16, 0.5, 20)
	panel.Size = UDim2.fromOffset(154, 290)
	panel.Visible = false
	panel.Parent = gui
	Style.panel(panel, C(40, 50, 75))
	bold(panel, { Position = UDim2.fromOffset(8, 6), Size = UDim2.new(1, -16, 0, 20), Text = "HALL OF MEAT", TextColor3 = C(255, 120, 120), ZIndex = 4 }, 2)
	local body = Instance.new("Frame")
	body.Position = UDim2.fromOffset(0, 30)
	body.Size = UDim2.fromOffset(154, 214)
	body.BackgroundTransparency = 1
	body.ZIndex = 4
	body.Parent = panel
	local pieces: { [string]: Frame } = {}
	for name, l in LAYOUT do
		local f = Instance.new("Frame")
		f.Name = name
		f.Position = UDim2.fromOffset(l[1], l[2])
		f.Size = UDim2.fromOffset(l[3], l[4])
		f.Rotation = l[5]
		f.BackgroundColor3 = BONE
		f.ZIndex = 5
		f.Parent = body
		local corner = Instance.new("UICorner")
		corner.CornerRadius = if l[6] == 1 then UDim.new(1, 0) else UDim.new(0, 6)
		corner.Parent = f
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2.5
		stroke.Color = Style.Colors.Ink
		stroke.Parent = f
		pieces[name] = f
	end
	local meat = bold(panel, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.new(1, -16, 0, 34), Text = "MEAT 0", TextColor3 = C(255, 222, 70), ZIndex = 4 }, 3)

	local score = 0
	local function reset()
		score = 0
		meat.Text = "MEAT 0"
		for _, f in pieces do
			f.BackgroundColor3 = BONE
		end
	end

	local function flash(f: Frame)
		f.BackgroundColor3 = Color3.new(1, 1, 1)
		TweenService:Create(f, TweenInfo.new(0.35), { BackgroundColor3 = HURT }):Play()
		local s = f:FindFirstChild("Pop") :: UIScale? or Instance.new("UIScale")
		s.Name = "Pop"
		s.Parent = f
		s.Scale = 1.6
		TweenService:Create(s, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end

	Net.event("Bone").OnClientEvent:Connect(function(hit: any)
		panel.Visible = true
		local special = nil
		for _, b in hit.bones do
			local f = pieces[PIECE_OF[b.name] or ""]
			if f then
				flash(f)
			end
			if b.special then
				special = b.name
			end
		end
		score += hit.total
		meat.Text = "MEAT " .. score
		local s = meat:FindFirstChild("Pop") :: UIScale? or Instance.new("UIScale")
		s.Name = "Pop"
		s.Parent = meat
		s.Scale = 1.3
		TweenService:Create(s, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		RunUI.play("Land", 0.6)
		-- only the special moments get a word on screen
		if special then
			RunUI.popText(string.upper(special) .. "!", C(255, 90, 90), 0.5, 0.42, 72, (math.random() - 0.5) * 10)
		elseif #hit.bones >= 2 then
			RunUI.popText(string.format("x%d COMBO!", #hit.bones), C(255, 150, 90), 0.5, 0.42, 60)
		end
	end)

	local function onState()
		local state = player:GetAttribute("RunState")
		if state == "Sledding" then
			reset()
			panel.Visible = false
		elseif state == "Flying" then
			panel.Visible = true
		elseif state == "Idle" then
			panel.Visible = false
		end
	end
	player:GetAttributeChangedSignal("RunState"):Connect(onState)
	onState()
end

return MeatUI
