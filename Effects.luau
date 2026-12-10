-- NITRO STRIKE - client visuals: wheel spin, car turn-around, boost flames, ball, hit sparks,
-- goal explosions, crowd cheering and sounds. Pure cosmetics; physics lives in CarPhysics.

local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local NS = ReplicatedStorage:WaitForChild("NitroStrike")
local Config = require(NS:WaitForChild("Config"))
local Remotes = NS:WaitForChild("Remotes")

local Effects = {}
Effects.LocalCar = nil :: Model?
Effects.LocalPhys = nil
Effects.Camera = nil
Effects.Arena = nil :: Model?

local HALF_H = Config.Car.RideHeight
local cars = {}
local balls = {}
local crowd = {}
local cheerUntil = 0

-- SOUND ---------------------------------------------------------------------------
local soundBank = NS:FindFirstChild("Sounds")
function Effects.Play(name: string, where: (BasePart | Vector3)?, volume: number?, pitch: number?)
	local src = soundBank and soundBank:FindFirstChild(name)
	if not src or src.SoundId == "" then
		return nil
	end
	local s = src:Clone()
	if volume then
		s.Volume = src.Volume * volume
	end
	if pitch then
		s.PlaybackSpeed = src.PlaybackSpeed * pitch
	end
	if typeof(where) == "Instance" then
		s.Parent = where
	else
		s.Parent = SoundService
	end
	s:Play()
	Debris:AddItem(s, math.max(s.TimeLength, 1) / s.PlaybackSpeed + 1.5)
	return s
end

local function newEmitter(parent: Instance, props)
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.LightEmission = 1
	pe.LightInfluence = 0
	pe.Enabled = false
	for k, v in props do
		pe[k] = v
	end
	pe.Parent = parent
	return pe
end

-- CARS ------------------------------------------------------------------------------
local function setupCar(car: Model)
	if cars[car] then
		return
	end
	local hb = car:WaitForChild("Hitbox", 5)
	local vis = car:WaitForChild("Visual", 5)
	if not hb or not vis then
		return
	end
	local weld = hb:WaitForChild("VisualWeld", 5)
	local root = vis:WaitForChild("Root", 5)
	if not weld or not root then
		return
	end
	local st = {
		Car = car,
		Hitbox = hb,
		Visual = vis,
		Weld = weld,
		Yaw = ((car:GetAttribute("Facing") or 1) > 0) and 0 or math.pi,
		Spin = 0,
		Tires = {},
		WasBoosting = false,
	}
	for _, p in vis:GetChildren() do
		if p:IsA("BasePart") and p.Name:match("_Tire$") then
			local m = p:FindFirstChild("RootWeld")
			if m then
				table.insert(st.Tires, { Motor = m, Base = p:GetAttribute("BaseC0") or m.C0, Axle = p:GetAttribute("Axle") or Vector3.xAxis })
			end
		end
	end
	local flame = vis:FindFirstChild("Car_Flame")
	if flame then
		st.Flame = flame
		st.FlameWeld = flame:FindFirstChild("RootWeld")
		st.FlameC0 = st.FlameWeld and st.FlameWeld.C0
		st.FlameSize = flame.Size
		st.FlameBase = vis:GetAttribute("FlameBase") or Vector3.zero
		flame.Transparency = 1
	end
	local boostColor = vis:GetAttribute("BoostColor") or Color3.fromRGB(255, 150, 40)
	local ex = root:FindFirstChild("ExhaustAttachment")
	if ex then
		st.Emitter = newEmitter(ex, {
			Color = ColorSequence.new(Color3.new(1, 1, 1), boostColor),
			Lifetime = NumberRange.new(0.22, 0.45),
			Speed = NumberRange.new(14, 30),
			SpreadAngle = Vector2.new(14, 14),
			Rate = 140,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 0) }),
			Transparency = NumberSequence.new(0.1, 1),
			EmissionDirection = Enum.NormalId.Front,
		})
		st.Smoke = newEmitter(ex, {
			Texture = "rbxasset://textures/particles/smoke_main.dds",
			Color = ColorSequence.new(boostColor),
			LightEmission = 0.6,
			Lifetime = NumberRange.new(0.5, 0.9),
			Speed = NumberRange.new(4, 9),
			SpreadAngle = Vector2.new(20, 20),
			Rate = 40,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 3.5) }),
			Transparency = NumberSequence.new(0.55, 1),
			EmissionDirection = Enum.NormalId.Front,
		})
	end
	-- engine hum
	local eng = soundBank and soundBank:FindFirstChild("Engine")
	if eng and eng.SoundId ~= "" then
		local s = eng:Clone()
		s.Looped = true
		s.Parent = hb
		s:Play()
		st.Engine = s
	end
	cars[car] = st
end

local function setupBall(model: Model)
	local sphere = model:WaitForChild("Sphere", 5)
	local vis = model:WaitForChild("Visual", 5)
	if sphere and vis then
		balls[model] = { Sphere = sphere, Visual = vis, Hidden = false }
	end
end

function Effects.SetFacingNow(car: Model, facing: number)
	local st = cars[car]
	if st then
		st.TargetYaw = facing > 0 and 0 or math.pi
	end
end

function Effects.UseArena(arena: Model?)
	Effects.Arena = arena
	table.clear(crowd)
	if arena then
		local st = arena:FindFirstChild("Stadium")
		if st then
			for _, p in st:GetChildren() do
				if p:IsA("BasePart") and p.Name:match("^Crowd_") then
					table.insert(crowd, { Part = p, Base = p.CFrame, Phase = math.random() * 6 })
				end
			end
		end
	end
end

local function update(dt: number)
	local now = os.clock()
	for car, st in cars do
		if not car.Parent then
			cars[car] = nil
			continue
		end
		local hb = st.Hitbox
		local isLocal = (car == Effects.LocalCar) and Effects.LocalPhys ~= nil
		local facing = isLocal and Effects.LocalPhys.Facing or (car:GetAttribute("Facing") or 1)
		local boosting = if isLocal then Effects.LocalPhys.Boosting else car:GetAttribute("Boosting") == true
		if hb.Anchored then
			boosting = false
		end

		-- quick 180 when the car changes direction
		local target = facing > 0 and 0 or math.pi
		local diff = target - st.Yaw
		if math.abs(diff) > 1e-3 then
			local stepA = math.min(math.abs(diff), dt * 17)
			st.Yaw += math.sign(diff) * stepA
		end
		st.Weld.C0 = CFrame.new(0, -HALF_H, 0) * CFrame.Angles(0, st.Yaw, 0)

		-- wheels roll with the car
		local look = (hb.CFrame * st.Weld.C0).LookVector
		local v = hb.AssemblyLinearVelocity
		local speed = v:Dot(look)
		st.Spin = (st.Spin - speed / Config.Car.WheelRadius * dt) % (2 * math.pi)
		for _, w in st.Tires do
			w.Motor.C0 = CFrame.new(w.Base.Position) * CFrame.fromAxisAngle(w.Axle, st.Spin) * w.Base.Rotation
		end

		-- boost flame
		if st.Flame then
			if boosting then
				local f = 0.8 + math.random() * 0.45
				st.Flame.Transparency = 0.05
				st.Flame.Size = st.FlameSize * f
				if st.FlameWeld then
					local B = st.FlameBase
					st.FlameWeld.C0 = CFrame.new(B + (st.FlameC0.Position - B) * f) * st.FlameC0.Rotation
				end
			else
				st.Flame.Transparency = 1
			end
		end
		if st.Emitter then
			st.Emitter.Enabled = boosting
			st.Smoke.Enabled = boosting
		end
		if boosting and not st.WasBoosting then
			Effects.Play("Boost", hb, isLocal and 1 or 0.6)
		end
		st.WasBoosting = boosting
		if st.Engine then
			local spd = v.Magnitude
			st.Engine.PlaybackSpeed = 0.7 + math.min(spd / 120, 1) * 0.9 + (boosting and 0.15 or 0)
			st.Engine.Volume = (isLocal and 0.35 or 0.2) * (hb.Anchored and 0.4 or 1)
		end
	end

	for model, b in balls do
		if not model.Parent then
			balls[model] = nil
			continue
		end
		local hide = b.Sphere:GetAttribute("Exploded") == true
		if hide ~= b.Hidden then
			b.Hidden = hide
			for _, p in b.Visual:GetDescendants() do
				if p:IsA("BasePart") then
					p.LocalTransparencyModifier = hide and 1 or 0
				end
			end
		end
	end

	if #crowd > 0 then
		local cheering = now < cheerUntil
		for _, c in crowd do
			local amp = cheering and 1.1 or 0.12
			local speedC = cheering and 13 or 2
			c.Part.CFrame = c.Base * CFrame.new(0, math.abs(math.sin(now * speedC + c.Phase)) * amp, 0)
		end
	end
end

-- ONE-SHOT FX ------------------------------------------------------------------------
local function fxAnchor(pos: Vector3, life: number)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.one
	p.CFrame = CFrame.new(pos)
	p.Parent = workspace
	Debris:AddItem(p, life)
	return p
end

function Effects.Hit(pos: Vector3, power: number)
	local a = fxAnchor(pos, 1.5)
	local pe = newEmitter(a, {
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(150, 200, 255)),
		Lifetime = NumberRange.new(0.2, 0.5),
		Speed = NumberRange.new(20, 50),
		SpreadAngle = Vector2.new(180, 180),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.4), NumberSequenceKeypoint.new(1, 0) }),
		Drag = 4,
	})
	pe:Emit(math.floor(8 + 16 * power))
	Effects.Play("Hit", a, 0.5 + 0.6 * math.min(power, 1), 0.9 + math.random() * 0.2)
	if Effects.Camera and power > 0.7 then
		Effects.Camera.AddShake(0.4 * power)
	end
end

function Effects.Goal(pos: Vector3, team: string)
	local color = Config.Teams[team] and Config.Teams[team].Color or Color3.new(1, 1, 1)
	local a = fxAnchor(pos, 4)
	local sparks = newEmitter(a, {
		Color = ColorSequence.new(Color3.new(1, 1, 1), color),
		Lifetime = NumberRange.new(0.6, 1.4),
		Speed = NumberRange.new(60, 130),
		SpreadAngle = Vector2.new(180, 180),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 0) }),
		Drag = 3,
		Acceleration = Vector3.new(0, -40, 0),
	})
	sparks:Emit(140)
	local smoke = newEmitter(a, {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(color),
		LightEmission = 0.8,
		Lifetime = NumberRange.new(1, 2),
		Speed = NumberRange.new(10, 30),
		SpreadAngle = Vector2.new(180, 180),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 6), NumberSequenceKeypoint.new(1, 18) }),
		Transparency = NumberSequence.new(0.3, 1),
		Drag = 2,
	})
	smoke:Emit(40)
	local orb = Instance.new("Part")
	orb.Shape = Enum.PartType.Ball
	orb.Material = Enum.Material.Neon
	orb.Color = color
	orb.Anchored = true
	orb.CanCollide = false
	orb.CanQuery = false
	orb.CanTouch = false
	orb.CastShadow = false
	orb.Size = Vector3.one * 4
	orb.CFrame = CFrame.new(pos)
	orb.Transparency = 0.1
	orb.Parent = workspace
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 60
	light.Brightness = 8
	light.Parent = orb
	TweenService:Create(orb, TweenInfo.new(0.7, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = Vector3.one * 70, Transparency = 1 }):Play()
	TweenService:Create(light, TweenInfo.new(1.2), { Brightness = 0 }):Play()
	Debris:AddItem(orb, 1.3)
	Effects.Play("Explosion", nil, 1)
	local cheer = Effects.Play("Cheer", nil, 1)
	if cheer then
		task.delay(3.2, function()
			TweenService:Create(cheer, TweenInfo.new(1.5), { Volume = 0 }):Play()
			task.delay(1.6, function()
				cheer:Destroy()
			end)
		end)
	end
	cheerUntil = os.clock() + 3
	if Effects.Camera then
		Effects.Camera.AddShake(2.6)
	end
end

function Effects.Start(camera)
	Effects.Camera = camera
	for _, c in CollectionService:GetTagged("NS_Car") do
		task.spawn(setupCar, c)
	end
	CollectionService:GetInstanceAddedSignal("NS_Car"):Connect(function(c)
		task.spawn(setupCar, c)
	end)
	for _, b in CollectionService:GetTagged("NS_Ball") do
		task.spawn(setupBall, b)
	end
	CollectionService:GetInstanceAddedSignal("NS_Ball"):Connect(function(b)
		task.spawn(setupBall, b)
	end)
	RunService.RenderStepped:Connect(update)
	Remotes.FX.OnClientEvent:Connect(function(kind, pos, extra)
		if kind == "Hit" then
			Effects.Hit(pos, extra)
		elseif kind == "Goal" then
			Effects.Goal(pos, extra)
		end
	end)
end

return Effects
