--!strict
-- Game feel, all client-side and cosmetic:
--   sledding   FOV widens with speed, speed lines at the screen edges
--   launch     FOV punch, white flash, boom, a little shake
--   flying     FOV eases back; hard impacts = camera shake + snow puff + thud
--   smashes    particle burst at the smashed object (snow / confetti / needles)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local Engine = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Style = require(ReplicatedStorage.Shared.Kit.Style)
local Track = require(ReplicatedStorage.Shared.Track)
local RunUI = require(script.Parent.RunUI)
local SledClient = require(script.Parent.SledClient)

local player = Players.LocalPlayer
local J = Config.Juice
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"

local Juice = {}

------------------------------------------------------------------ camera shake

local shake = 0 -- current strength (radians), decays every frame
function Juice.shake(amount: number)
	shake = math.min(J.MaxShake, math.max(shake, amount))
end

------------------------------------------------------------------ particles

local fxFolder: Folder? = nil
local function burst(position: Vector3, color: ColorSequence, count: number, texture: string, speed: number, size: number)
	if not fxFolder then
		local f = Instance.new("Folder")
		f.Name = "ClientFx"
		f.Parent = Workspace
		fxFolder = f
	end
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = position
	anchor.Parent = fxFolder
	local e = Instance.new("ParticleEmitter")
	e.Texture = texture
	e.Color = color
	e.Rate = 0
	e.Lifetime = NumberRange.new(0.6, 1.2)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, -40, 0)
	e.Drag = 3
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, size * 1.8) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	e.RotSpeed = NumberRange.new(-120, 120)
	e.Rotation = NumberRange.new(0, 360)
	e.Parent = anchor
	e:Emit(if Style.lite() then math.ceil(count / 2) else count)
	task.delay(1.5, function()
		anchor:Destroy()
	end)
end

local SNOW = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(215, 230, 255))
local CONFETTI = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 70, 90)),
	ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 215, 60)),
	ColorSequenceKeypoint.new(0.66, Color3.fromRGB(80, 170, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(110, 230, 110)),
})
local NEEDLES = ColorSequence.new(Color3.fromRGB(40, 150, 80), Color3.fromRGB(255, 220, 70))

function Juice.snowPuff(position: Vector3, strength: number)
	burst(position, SNOW, math.floor(10 + 25 * strength), SMOKE, 18 + 30 * strength, 2 + 2 * strength)
end

------------------------------------------------------------------ speed lines + flash

local function buildOverlay(): (Frame, { Frame }, Frame)
	local gui = Instance.new("ScreenGui")
	gui.Name = "JuiceOverlay"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -1 -- under the HUD
	gui.Parent = player:WaitForChild("PlayerGui")
	local holder = Instance.new("Frame")
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.Parent = gui
	local lines: { Frame } = {}
	for _ = 1, 18 do
		local l = Instance.new("Frame")
		l.AnchorPoint = Vector2.new(0.5, 0.5)
		l.BorderSizePixel = 0
		l.BackgroundColor3 = Color3.new(1, 1, 1)
		l.BackgroundTransparency = 1
		l.Size = UDim2.fromOffset(4, 90)
		l.Parent = holder
		table.insert(lines, l)
	end
	local flash = Instance.new("Frame")
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.Parent = gui
	return holder, lines, flash
end

-- Place each line on a ring around the screen centre, pointing at it.
local function updateLines(lines: { Frame }, strength: number)
	for _, l in lines do
		if strength <= 0.02 then
			l.BackgroundTransparency = 1
			continue
		end
		local a = math.random() * math.pi * 2
		local r = 0.38 + math.random() * 0.14
		l.Position = UDim2.fromScale(0.5 + math.cos(a) * r, 0.5 + math.sin(a) * r * 1.1)
		l.Rotation = math.deg(a) + 90
		l.Size = UDim2.fromOffset(3, 40 + 120 * strength)
		l.BackgroundTransparency = 1 - 0.55 * strength * math.random()
	end
end

------------------------------------------------------------------ main

function Juice.start()
	local _, lines, flash = buildOverlay()
	local cam = Workspace.CurrentCamera
	local fovTarget = J.BaseFov
	local lineStrength = 0
	local lastSpeed = 0
	local lastImpact = 0
	local launchedFx = false
	local onLaunch: () -> () = function() end

	-- Shake runs after the default camera has placed itself.
	Engine:BindToRenderStep("SledCrashShake", Enum.RenderPriority.Camera.Value + 1, function(dt)
		cam = Workspace.CurrentCamera
		if shake > 0.0005 then
			local t = os.clock() * 40
			cam.CFrame *= CFrame.Angles(math.noise(t, 0) * shake, math.noise(0, t) * shake, math.noise(t, t) * shake * 0.5)
			shake *= math.exp(-dt * 7)
		else
			shake = 0
		end
		-- FOV eases towards its target
		cam.FieldOfView += (fovTarget - cam.FieldOfView) * math.min(1, dt * 6)
	end)

	local function root(): BasePart?
		local c = player.Character
		return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	end

	Engine.RenderStepped:Connect(function()
		local state = player:GetAttribute("RunState")
		local r = root()
		local speed = if r then r.AssemblyLinearVelocity.Magnitude else 0
		if state == "Sledding" and r and not launchedFx and r.Position.X >= Track.Lip.X - 0.5 then
			-- the client launches itself at the lip (SledClient); punch right then, not a ping later
			launchedFx = true
			onLaunch()
		end
		if state == "Sledding" then
			local char = player.Character
			local top = (char and char:GetAttribute("TopSpeed") :: number?) or Config.Sled.BaseTopSpeed
			local f = math.clamp(speed / top, 0, 1)
			fovTarget = J.BaseFov + J.SpeedFov * f
			lineStrength = f * f
		elseif state == "Flying" then
			fovTarget = J.BaseFov + J.SpeedFov * math.clamp(speed / 200, 0, 1)
			lineStrength = math.clamp((speed - 60) / 150, 0, 1)
			-- impact: a sudden speed drop near the ground
			if r and lastSpeed - speed > J.ImpactSpeedDrop and r.Position.Y < 10 and os.clock() - lastImpact > 0.25 then
				lastImpact = os.clock()
				local lost = lastSpeed - speed
				Juice.shake(lost * J.ImpactShake / 40)
				Juice.snowPuff(r.Position - Vector3.new(0, 1.5, 0), math.clamp(lost / 120, 0.2, 1))
				RunUI.play("Land", math.clamp(lost / 150, 0.3, 0.8))
			end
		else
			fovTarget = J.BaseFov
			lineStrength = 0
		end
		lastSpeed = speed
		updateLines(lines, lineStrength)
	end)

	-- Launch: punch, flash, boom.
	onLaunch = function()
		local c = Workspace.CurrentCamera
		c.FieldOfView = J.LaunchFov
		flash.BackgroundTransparency = 0.45
		TweenService:Create(flash, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
		Juice.shake(0.03)
		RunUI.play("Launch", 0.6)
		local r = root()
		if r then
			Juice.snowPuff(r.Position - Vector3.new(0, 2, 0), 0.8)
		end
	end
	player:GetAttributeChangedSignal("RunState"):Connect(function()
		local state = player:GetAttribute("RunState")
		if state == "Flying" and not launchedFx then
			launchedFx = true
			onLaunch()
		elseif state == "Sledding" or state == "Idle" then
			launchedFx = false
		end
	end)

	-- Boost pad: a smaller punch + whoosh.
	SledClient.Boosted:Connect(function()
		local c = Workspace.CurrentCamera
		c.FieldOfView = math.min(J.LaunchFov, c.FieldOfView + 12)
		flash.BackgroundTransparency = 0.75
		TweenService:Create(flash, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
		RunUI.play("Launch", 0.35)
		Juice.shake(0.015)
	end)

	-- Bone breaks: a sharp shake.
	Net.event("Bone").OnClientEvent:Connect(function()
		Juice.shake(0.06)
	end)

	-- Smash bursts.
	Net.event("Smashed").OnClientEvent:Connect(function(h: any)
		local pos = h.position :: Vector3
		if h.kind == "Present" or h.kind == "GoldPresent" then
			burst(pos, CONFETTI, 40, SPARKLE, 45, 0.8)
		elseif h.kind == "Tree" then
			burst(pos, NEEDLES, 35, SPARKLE, 40, 0.7)
			Juice.snowPuff(pos, 0.5)
		else
			Juice.snowPuff(pos, 0.9)
		end
		Juice.shake(0.02)
	end)
end

return Juice
