--!strict
-- Sled shop: a SLEDS button (top left) opens a window with one card per sled
-- type: a spinning 3D preview, its speed / launch bonus, and BUY / EQUIP /
-- EQUIPPED. Owned and equipped sleds come from player attributes OwnedSleds
-- and Sled; the server validates every purchase (Upgrades.onSledShop).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Engine = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Models = require(ReplicatedStorage.Shared.Models)
local Style = require(ReplicatedStorage.Shared.Kit.Style)
local RunUI = require(script.Parent.RunUI)

local player = Players.LocalPlayer
local C = Color3.fromRGB
local GREY = C(120, 128, 140)

local SledShop = {}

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

-- A sled model for a ViewportFrame (built by the same code as the real one).
local function preview(viewport: ViewportFrame, def: Config.SledType): Model
	local model = Instance.new("Model")
	local base = Instance.new("Part")
	base.Size = Config.Sled.Size
	base.Transparency = 1
	base.Anchored = true
	base.CFrame = CFrame.new()
	base.Parent = model
	model.PrimaryPart = base
	Models.dressSled(base, def)
	model.Parent = viewport
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.CFrame = CFrame.lookAt(Vector3.new(4.6, 3.4, 5.8), Vector3.new(0, 0.3, 0))
	cam.Parent = viewport
	viewport.CurrentCamera = cam
	return model
end

local function owned(id: string): boolean
	local list = (player:GetAttribute("OwnedSleds") :: string?) or ""
	return table.find(string.split(list, ","), id) ~= nil
end

local function coins(): number
	local ls = player:FindFirstChild("leaderstats")
	local c = ls and ls:FindFirstChild("Coins") :: IntValue?
	return c and c.Value or 0
end

function SledShop.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "SledShop"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	-- the button
	local openBtn = Style.iconButton(gui, { name = "SledsButton", icon = "🛷", label = "SLEDS", a = Style.Colors.Pink, size = 66 })
	openBtn.AnchorPoint = Vector2.new(0, 1)
	openBtn.Position = UDim2.new(0, 16, 1, -16) -- bottom left, clear of the upgrade cards

	-- the window
	local CARD_W, GAP = 128, 10
	local panel = Instance.new("Frame")
	panel.Name = "SledShopPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(#Config.SledTypes * (CARD_W + GAP) + 30, 400)
	panel.Visible = false
	panel.ZIndex = 5
	panel.Parent = gui
	Style.panel(panel, C(52, 118, 230), C(28, 56, 140))
	Style.modal(panel)

	bold(panel, {
		Position = UDim2.fromOffset(20, 12),
		Size = UDim2.new(1, -100, 0, 44),
		Text = "SLEDS",
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 6,
	}, 3)
	local close = Instance.new("TextButton")
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -14, 0, 12)
	close.Size = UDim2.fromOffset(46, 46)
	close.Text = ""
	close.ZIndex = 6
	close.Parent = panel
	Style.button(close, Style.Colors.Red)
	bold(close, { Size = UDim2.fromScale(1, 1), Text = "X", ZIndex = 7 }, 2)
	close.Activated:Connect(function()
		Style.setOpen(panel, false)
	end)
	openBtn.Activated:Connect(function()
		if panel.Visible then
			Style.setOpen(panel, false)
		else
			panel.Visible = true
		end
	end)

	local row = Instance.new("Frame")
	row.Position = UDim2.fromOffset(15, 68)
	row.Size = UDim2.new(1, -30, 1, -82)
	row.BackgroundTransparency = 1
	row.ZIndex = 6
	row.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row

	local refreshers: { () -> () } = {}
	local spinners: { Model } = {}

	for i, def in Config.SledTypes do
		local card = Instance.new("Frame")
		card.Name = def.Id
		card.LayoutOrder = i
		card.Size = UDim2.new(0, CARD_W, 1, 0)
		card.ZIndex = 6
		card.Parent = row
		Style.panel(card, def.Color)

		local vp = Instance.new("ViewportFrame")
		vp.Position = UDim2.fromOffset(6, 8)
		vp.Size = UDim2.new(1, -12, 0, 104)
		vp.BackgroundTransparency = 1
		vp.Ambient = C(200, 200, 210)
		vp.LightColor = Color3.new(1, 1, 1)
		vp.ZIndex = 7
		vp.Parent = card
		table.insert(spinners, preview(vp, def))

		bold(card, { Position = UDim2.fromOffset(6, 114), Size = UDim2.new(1, -12, 0, 28), Text = def.Name, ZIndex = 7 }, 2)
		bold(card, {
			Position = UDim2.fromOffset(6, 146),
			Size = UDim2.new(1, -12, 0, 22),
			Text = string.format("Speed x%.2f", def.Speed),
			TextColor3 = C(255, 235, 150),
			ZIndex = 7,
		}, 2)
		bold(card, {
			Position = UDim2.fromOffset(6, 170),
			Size = UDim2.new(1, -12, 0, 22),
			Text = string.format("Launch x%.2f", def.Launch),
			TextColor3 = C(200, 230, 255),
			ZIndex = 7,
		}, 2)

		local btn = Instance.new("TextButton")
		btn.AnchorPoint = Vector2.new(0.5, 1)
		btn.Position = UDim2.new(0.5, 0, 1, -10)
		btn.Size = UDim2.new(1, -16, 0, 46)
		btn.Text = ""
		btn.ZIndex = 7
		btn.Parent = card
		Style.button(btn, Style.Colors.Green)
		local label = bold(btn, { Position = UDim2.fromOffset(6, 7), Size = UDim2.new(1, -12, 1, -14), Text = "", ZIndex = 8 }, 2)

		btn.Activated:Connect(function()
			if player:GetAttribute("Sled") == def.Id then
				return
			end
			Net.event("SledShop"):FireServer(if owned(def.Id) then "Equip" else "Buy", def.Id)
		end)

		table.insert(refreshers, function()
			if player:GetAttribute("Sled") == def.Id then
				label.Text = "EQUIPPED"
				Style.setButtonColor(btn, GREY)
			elseif owned(def.Id) then
				label.Text = "EQUIP"
				Style.setButtonColor(btn, Style.Colors.Blue)
			else
				local afford = coins() >= def.Price
				label.Text = (if afford then "BUY " else "") .. string.format("%d", def.Price)
				Style.setButtonColor(btn, if afford then Style.Colors.Green else GREY)
			end
		end)
	end

	local function refresh()
		for _, f in refreshers do
			f()
		end
	end
	local lastSled = player:GetAttribute("Sled")
	player:GetAttributeChangedSignal("Sled"):Connect(function()
		local now = player:GetAttribute("Sled")
		if lastSled ~= nil and now ~= lastSled then
			RunUI.play("Buy", 0.5)
		end
		lastSled = now
		refresh()
	end)
	player:GetAttributeChangedSignal("OwnedSleds"):Connect(refresh)
	task.spawn(function()
		local c = player:WaitForChild("leaderstats"):WaitForChild("Coins") :: IntValue
		c.Changed:Connect(refresh)
		refresh()
	end)
	refresh()

	-- spin the previews while the window is open
	Engine.RenderStepped:Connect(function()
		if not panel.Visible then
			return
		end
		local cf = CFrame.Angles(0, os.clock() * 0.8, 0)
		for _, m in spinners do
			m:PivotTo(cf)
		end
	end)

	-- hide the button during a run (and close the window)
	local function onState()
		local state = player:GetAttribute("RunState")
		local running = state == "Sledding" or state == "Flying"
		openBtn.Visible = not running
		if running and panel.Visible then
			Style.setOpen(panel, false)
		end
	end
	player:GetAttributeChangedSignal("RunState"):Connect(onState)
	onState()
end

return SledShop
