-- NITRO STRIKE - builds physics cars and the ball from the Blender visuals.
-- Location: ServerScriptService > NitroStrike > CarFactory

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local NS = ReplicatedStorage:WaitForChild("NitroStrike")
local Config = require(NS.Config)
local Cosmetics = require(NS.Cosmetics)
local Assets = NS.Assets

local CarFactory = {}

local function attach(parent: BasePart, name: string): Attachment
	local a = Instance.new("Attachment")
	a.Name = name
	a.Parent = parent
	return a
end

-- in-plane locks shared by cars and the ball
local function addPlaneLock(part: BasePart, att: Attachment)
	local lv = Instance.new("LinearVelocity")
	lv.Name = "PlaneLock"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Line
	lv.LineDirection = Vector3.zAxis
	lv.LineVelocity = 0
	lv.ForceLimitMode = Enum.ForceLimitMode.Magnitude
	lv.MaxForce = 1e8
	lv.Parent = part
	return lv
end

function CarFactory.TeamColor(team: string): Color3
	return Config.Teams[team].Color
end

function CarFactory.ApplyLoadout(visual: Model, team: string, loadout)
	Cosmetics.Apply(visual, team, loadout)
end

-- opts = { Name, Team, Loadout, Position (Vector3 world), Facing, OwnerUserId?, IsBot }
function CarFactory.BuildCar(opts): Model
	local C = Config.Car
	local car = Instance.new("Model")
	car.Name = opts.Name

	local hb = Instance.new("Part")
	hb.Name = "Hitbox"
	hb.Size = C.HitboxSize
	hb.Transparency = 1
	hb.CanCollide = true
	hb.CanTouch = true
	hb.CanQuery = false
	hb.CastShadow = false
	hb.CollisionGroup = "NS_Car"
	hb.CustomPhysicalProperties = PhysicalProperties.new(C.Density, 0, 0.05, 100, 100)
	hb.TopSurface = Enum.SurfaceType.Smooth
	hb.BottomSurface = Enum.SurfaceType.Smooth
	hb.CFrame = CFrame.fromMatrix(opts.Position + Vector3.new(0, C.RideHeight + 0.05, 0), Vector3.zAxis, Vector3.yAxis)
	hb.Anchored = true
	hb.Parent = car
	car.PrimaryPart = hb

	local skid = hb:Clone()
	skid.Name = "Skid"
	skid.Size = C.SkidSize
	skid.Anchored = false
	skid.CFrame = hb.CFrame * CFrame.new(0, -C.RideHeight + C.SkidSize.Y / 2, 0)
	skid.Parent = car
	local sw = Instance.new("WeldConstraint")
	sw.Part0 = hb
	sw.Part1 = skid
	sw.Parent = skid

	local center = attach(hb, "Center")
	addPlaneLock(hb, center)
	local ao = Instance.new("AlignOrientation")
	ao.Name = "Upright"
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = center
	ao.AlignType = Enum.AlignType.PrimaryAxisParallel
	ao.PrimaryAxis = Vector3.zAxis
	ao.RigidityEnabled = true
	ao.Parent = hb
	local av = Instance.new("AngularVelocity")
	av.Name = "Spin"
	av.Attachment0 = center
	av.RelativeTo = Enum.ActuatorRelativeTo.World
	av.AngularVelocity = Vector3.zero
	av.MaxTorque = 1e9
	av.Parent = hb

	local visual = Assets.CarVisual:Clone()
	visual.Name = "Visual"
	local root = visual.Root
	for _, p in visual:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = false
			p.Massless = true
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
		end
	end
	local facing = opts.Facing or 1
	local w = Instance.new("Weld")
	w.Name = "VisualWeld"
	w.Part0 = hb
	w.Part1 = root
	w.C0 = CFrame.new(0, -C.RideHeight, 0) * (facing < 0 and CFrame.Angles(0, math.pi, 0) or CFrame.new())
	w.Parent = hb
	root.CFrame = hb.CFrame * w.C0
	visual.Parent = car
	CarFactory.ApplyLoadout(visual, opts.Team, opts.Loadout or Config.DefaultLoadout)

	car:SetAttribute("Team", opts.Team)
	car:SetAttribute("Facing", facing)
	car:SetAttribute("Boosting", false)
	car:SetAttribute("PlaneZ", opts.Position.Z)
	car:SetAttribute("DisplayName", opts.DisplayName or opts.Name)
	car:SetAttribute("IsBot", opts.IsBot == true)
	if opts.OwnerUserId then
		car:SetAttribute("OwnerUserId", opts.OwnerUserId)
	end
	car:AddTag("NS_Car")
	return car
end

function CarFactory.BuildBall(position: Vector3): Model
	local B = Config.Ball
	local model = Instance.new("Model")
	model.Name = "Ball"
	local ball = Instance.new("Part")
	ball.Name = "Sphere"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.one * B.Diameter
	ball.Transparency = 1
	ball.CastShadow = false
	ball.CollisionGroup = "NS_Ball"
	ball.CustomPhysicalProperties = PhysicalProperties.new(B.Density, B.Friction, B.Elasticity, 1, 3)
	ball.CFrame = CFrame.new(position)
	ball.Anchored = true
	ball.CanQuery = false
	ball.Parent = model
	model.PrimaryPart = ball
	local att = attach(ball, "Center")
	addPlaneLock(ball, att)
	local vis = Assets.BallVisual:Clone()
	vis.Name = "Visual"
	for _, p in vis:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = false
			p.Massless = true
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
			local wc = Instance.new("WeldConstraint")
			wc.Part0 = ball
			wc.Part1 = p
			p.CFrame = ball.CFrame * p.CFrame
			wc.Parent = p
		end
	end
	vis.Parent = model
	-- trail
	local a0 = attach(ball, "TrailA")
	a0.Position = Vector3.new(0, 2.5, 0)
	local a1 = attach(ball, "TrailB")
	a1.Position = Vector3.new(0, -2.5, 0)
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.35
	trail.MinLength = 0.5
	trail.FaceCamera = true
	trail.LightEmission = 1
	trail.Transparency = NumberSequence.new(0.55, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Color = ColorSequence.new(Color3.fromRGB(230, 235, 255))
	trail.Enabled = false
	trail.Parent = ball
	model:AddTag("NS_Ball")
	return model
end

return CarFactory
