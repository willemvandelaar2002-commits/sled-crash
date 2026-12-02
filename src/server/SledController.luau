--!strict
-- Server side of the sled: make it, weld the rider on, detach it at launch,
-- clean it up. The DRIVING (speed ramp + steering) happens on the owning
-- client in client/SledClient, because the client simulates its own
-- character assembly and the sled is welded into it.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Track = require(ReplicatedStorage.Shared.Track)
local Groups = require(ReplicatedStorage.Shared.Groups)
local Models = require(ReplicatedStorage.Shared.Models)

local SledController = {}

local folder = Instance.new("Folder")
folder.Name = "Sleds"
folder.Parent = Workspace

function SledController.mount(player: Player, character: Model, sledId: string): BasePart?
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end

	local sled = Instance.new("Part")
	sled.Name = player.Name .. "_Sled"
	sled.Size = Config.Sled.Size
	sled.Transparency = 1 -- invisible physics base; Models.dressSled adds the wooden sled
	sled.CollisionGroup = Groups.Sleds
	-- No friction: speed comes from the client's LinearVelocity, not from grip.
	sled.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0, 0, 100, 1)
	sled.CFrame = CFrame.new(Track.SledStart)
	Models.dressSled(sled, Config.sledType(sledId))

	-- One attachment for the client's movers. Axis = Z: AlignOrientation keeps the
	-- sled's sideways axis level with world Z, so it can pitch with the slope but not yaw or roll.
	local att = Instance.new("Attachment")
	att.Name = "Drive"
	att.Axis = Vector3.zAxis
	att.SecondaryAxis = Vector3.yAxis
	att.Parent = sled

	-- Put the rider in place, facing +X (down the hill), then weld.
	local seat = Track.SledStart + Vector3.new(0, Config.Sled.SeatOffset, 0)
	character:PivotTo(CFrame.lookAt(seat, seat + Vector3.xAxis))
	root.AssemblyLinearVelocity = Vector3.zero

	local weld = Instance.new("Weld")
	weld.Name = "SledWeld"
	weld.Part0 = sled
	weld.Part1 = root
	weld.C0 = CFrame.new(0, Config.Sled.SeatOffset, 0) * CFrame.Angles(0, -math.pi / 2, 0)
	weld.Parent = sled

	character:SetAttribute("Group", Groups.Riders)
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") then
			d.CollisionGroup = Groups.Riders
		end
	end

	sled.Parent = folder
	return sled
end

-- Break the weld and throw the empty sled. The server takes ownership of the
-- loose sled so it tumbles the same for everyone and its hits are trustworthy.
function SledController.launch(sled: BasePart, launchVelocity: Vector3)
	local weld = sled:FindFirstChild("SledWeld")
	if weld then
		weld:Destroy()
	end
	if not sled:IsDescendantOf(Workspace) then
		return
	end
	sled:SetNetworkOwner(nil)
	local spin = Config.Launch.Spin
	sled.AssemblyLinearVelocity = launchVelocity * Config.Launch.SledShare
	sled.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * spin * 2
end

function SledController.remove(sled: BasePart?)
	if sled then
		sled:Destroy()
	end
end

return SledController
