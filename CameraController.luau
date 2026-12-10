-- NITRO STRIKE - side-view match camera, menu showroom orbit, garage close-up, screen shake.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("NitroStrike"):WaitForChild("Config"))
local CC = Config.Camera

local Cam = {}
Cam.Mode = "Menu"
Cam.Shake = 0
Cam.ShowPivot = CFrame.new(0, 0, 0)
Cam.Origin = Vector3.zero
Cam.Car = nil :: Model?
Cam.Ball = nil :: BasePart?
Cam.Current = nil :: CFrame?
Cam.Focus = nil :: Vector3?

local camera = workspace.CurrentCamera

function Cam.SetMenu(showPivot: CFrame)
	Cam.Mode = "Menu"
	Cam.ShowPivot = showPivot
end

function Cam.SetGarage(on: boolean)
	Cam.Mode = on and "Garage" or "Menu"
end

function Cam.SetMatch(origin: Vector3, car: Model, ball: BasePart)
	Cam.Mode = "Match"
	Cam.Origin = origin
	Cam.Car = car
	Cam.Ball = ball
	Cam.Focus = nil
end

function Cam.AddShake(amount: number)
	Cam.Shake = math.min(Cam.Shake + amount, 4)
end

local t0 = os.clock()
local function step(dt: number)
	camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	local target: CFrame
	local alpha = 1 - math.exp(-CC.Smooth * dt)
	local t = os.clock() - t0
	if Cam.Mode == "Match" and Cam.Car and Cam.Car.Parent and Cam.Ball and Cam.Ball.Parent then
		camera.FieldOfView = CC.FOV
		local o = Cam.Origin
		local cp = Cam.Car.Hitbox.Position
		local bp = Cam.Ball.Position
		local focus = cp:Lerp(bp, CC.LookBallWeight)
		local sep = (Vector3.new(cp.X, cp.Y, 0) - Vector3.new(bp.X, bp.Y, 0)).Magnitude
		local dist = math.clamp(CC.MinDistance + sep * 0.42, CC.MinDistance, CC.MaxDistance)
		local halfH = dist * math.tan(math.rad(CC.FOV / 2))
		local aspect = camera.ViewportSize.X / math.max(camera.ViewportSize.Y, 1)
		local halfW = halfH * aspect
		local minX, maxX = o.X + Config.Arena.ViewMinX + halfW, o.X + Config.Arena.ViewMaxX - halfW
		local fx = (minX < maxX) and math.clamp(focus.X, minX, maxX) or o.X
		local minY, maxY = o.Y + halfH - 16, o.Y + Config.Arena.Height + 12 - halfH
		local fy = (minY < maxY) and math.clamp(focus.Y, minY, maxY) or (o.Y + 46)
		local f = Vector3.new(fx, fy, o.Z)
		if not Cam.Focus then
			Cam.Focus = f
			Cam.Dist = dist
		end
		Cam.Focus = Cam.Focus:Lerp(f, alpha)
		Cam.Dist += (dist - Cam.Dist) * (1 - math.exp(-2.5 * dt))
		local eye = Cam.Focus + Vector3.new(0, CC.HeightOffset, Cam.Dist)
		target = CFrame.lookAt(eye, Cam.Focus)
		camera.CFrame = target
	else
		local p = Cam.ShowPivot.Position
		local goal: CFrame
		if Cam.Mode == "Garage" then
			camera.FieldOfView = 40
			goal = CFrame.lookAt(p + Vector3.new(-3, 8, 30), p + Vector3.new(-9.5, 2.6, 0))
		else
			camera.FieldOfView = 50
			local sway = math.sin(t * 0.25) * 3
			goal = CFrame.lookAt(p + Vector3.new(-19 + sway, 11, 46), p + Vector3.new(-23 + sway * 0.5, 8, 0))
		end
		Cam.Current = (Cam.Current or goal):Lerp(goal, 1 - math.exp(-3 * dt))
		target = Cam.Current
		camera.CFrame = target
	end
	if Cam.Shake > 0.01 then
		local s = Cam.Shake
		camera.CFrame = camera.CFrame * CFrame.new((math.random() - 0.5) * s, (math.random() - 0.5) * s, 0)
		Cam.Shake = math.max(0, Cam.Shake - dt * 5)
	end
end

function Cam.Start()
	RunService:BindToRenderStep("NitroStrikeCamera", Enum.RenderPriority.Camera.Value + 1, step)
end

return Cam
