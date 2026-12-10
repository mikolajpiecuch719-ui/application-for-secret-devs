-- NITRO STRIKE - arcade car physics for a 2D (X/Y plane) arena.
-- Location: ReplicatedStorage > NitroStrike > CarPhysics
-- Runs wherever the car is simulated: the owning player's client, or the server for bots.
-- The car is a real unanchored physics body (Hitbox). This module only adds forces/velocity:
-- drive, wall sticking, jumps, flips, boost and in-plane rotation. Collisions with the ball,
-- walls and other cars are resolved by the Roblox physics engine.

local Config = require(script.Parent.Config)
local C = Config.Car

local CarPhysics = {}
CarPhysics.__index = CarPhysics

local function signedAngle(fromV: Vector3, toV: Vector3): number
	return math.atan2(fromV:Cross(toV).Z, fromV:Dot(toV))
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, v.Y, 0)
end

function CarPhysics.new(car: Model, collisionRoot: Instance)
	local self = setmetatable({}, CarPhysics)
	self.Car = car
	self.Hitbox = car:WaitForChild("Hitbox") :: BasePart
	self.PlaneLock = self.Hitbox:WaitForChild("PlaneLock") :: LinearVelocity
	self.Spin = self.Hitbox:WaitForChild("Spin") :: AngularVelocity
	self.PlaneZ = car:GetAttribute("PlaneZ") or 0
	self.Facing = car:GetAttribute("Facing") or 1
	self.BoostAmount = C.BoostStart
	self.Boosting = false
	self.Grounded = false
	self.Normal = Vector3.yAxis
	self.AngVel = 0
	self.JumpHeld = false
	self.CanSecondJump = false
	self.LastJumpTime = -100
	self.NoGroundUntil = 0
	self.FlipUntil = 0
	self.FlipSpin = 0
	self.RightingUntil = 0
	self.StuckTime = 0
	self.TouchTime = 0
	self.RightNormal = Vector3.yAxis
	self.LastBoostTime = -100
	self.ThrottleKey = nil
	self.ThrottleSign = 0
	self.OnFacingChanged = nil :: ((number) -> ())?
	self.OnJump = nil :: ((string) -> ())?

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { collisionRoot }
	self.RayParams = params
	return self
end

function CarPhysics:ResetState(boost: number?)
	self.BoostAmount = boost or C.BoostStart
	self.Boosting = false
	self.AngVel = 0
	self.CanSecondJump = false
	self.FlipUntil = 0
	self.RightingUntil = 0
	self.StuckTime = 0
	self.ThrottleKey = nil
	self.Facing = self.Car:GetAttribute("Facing") or self.Facing
end

function CarPhysics:SetFacing(f: number)
	if f ~= self.Facing then
		self.Facing = f
		if self.OnFacingChanged then
			self.OnFacingChanged(f)
		end
	end
end

-- Works out which way along the surface tangent the player wants to drive.
-- The choice is locked while the same keys stay held, so holding one direction
-- carries the car up walls and along the ceiling.
function CarPhysics:_throttle(input, t: Vector3, n: Vector3): number
	local x, y = input.X, input.Y
	if math.abs(x) < 0.2 and math.abs(y) < 0.2 then
		self.ThrottleKey = nil
		return 0
	end
	local key = (x > 0.2 and "R" or (x < -0.2 and "L" or "")) .. (y > 0.2 and "U" or (y < -0.2 and "D" or ""))
	if self.ThrottleKey == key then
		return self.ThrottleSign
	end
	local d = Vector3.new(x, y, 0).Unit:Dot(t)
	local sign
	if math.abs(d) > 0.25 then
		sign = d > 0 and 1 or -1
	elseif math.abs(n.Y) > 0.7 and math.abs(x) < 0.2 then
		sign = 0 -- pressing straight into the floor / ceiling does nothing
	else
		sign = self.Facing
	end
	self.ThrottleKey = key
	self.ThrottleSign = sign
	return sign
end

function CarPhysics:_probe(pos: Vector3, look: Vector3, up: Vector3, len: number)
	local hits, nsum, dmin = 0, Vector3.zero, math.huge
	local reach = C.HitboxSize.Z * 0.38
	for _, off in { reach, 0, -reach } do
		local r = workspace:Raycast(pos + look * off, -up * len, self.RayParams)
		if r then
			hits += 1
			nsum += r.Normal
			dmin = math.min(dmin, r.Distance)
		end
	end
	if hits == 0 then
		return nil
	end
	local n = flat(nsum)
	if n.Magnitude < 1e-3 then
		return nil
	end
	return n.Unit, dmin, hits
end

-- input = { X = -1..1, Y = -1..1, Jump = bool (held), Boost = bool (held) }
function CarPhysics:Step(dt: number, input)
	local hb = self.Hitbox
	if hb.Anchored or not hb:IsDescendantOf(workspace) then
		self.Boosting = false
		self.JumpHeld = input.Jump
		return
	end
	dt = math.min(dt, 1 / 20)
	local now = os.clock()
	local cf = hb.CFrame
	local pos = cf.Position
	local look, up = cf.LookVector, cf.UpVector
	local v = flat(hb.AssemblyLinearVelocity)

	-- keep the car on its 2D plane
	self.PlaneLock.LineVelocity = math.clamp((self.PlaneZ - pos.Z) * 12, -40, 40)

	local jumpPressed = input.Jump and not self.JumpHeld
	self.JumpHeld = input.Jump

	-- ground detection --------------------------------------------------------
	local half = C.HitboxSize.Y / 2
	local ride = C.RideHeight
	local normal, dist
	if now >= self.NoGroundUntil then
		normal, dist = self:_probe(pos, look, up, ride + C.GroundProbe)
	end
	local grounded = normal ~= nil

	if grounded then
		self.Grounded = true
		self.Normal = normal
		self.CanSecondJump = false
		self.FlipUntil = 0
		self.RightingUntil = 0
		local t = Vector3.new(normal.Y, -normal.X, 0) -- surface tangent (hitbox look when aligned)
		local isFloor = normal.Y > 0.7

		-- rotate wheels onto the surface
		self.AngVel = math.clamp(signedAngle(up, normal) * C.GroundAlign, -14, 14)

		-- drive / brake
		local vt = v:Dot(t)
		local throttle = self:_throttle(input, t, normal)
		if throttle ~= 0 then
			if throttle ~= self.Facing and (math.abs(vt) < C.TurnAroundSpeed or vt * throttle > 0) then
				self:SetFacing(throttle)
			end
			local dv = 0
			if vt * throttle < -1 then
				dv = throttle * C.BrakeAccel * dt
			elseif vt * throttle < C.MaxDriveSpeed then
				dv = throttle * math.min(C.DriveAccel * dt, C.MaxDriveSpeed - vt * throttle)
			end
			v += t * dv
		else
			local dec = math.min(math.abs(vt), C.CoastDecel * dt)
			v -= t * (dec * math.sign(vt))
		end

		-- stick to walls and ceiling while moving
		if not isFloor then
			if math.abs(vt) > C.WallMinSpeed or throttle ~= 0 then
				local g = Vector3.new(0, -workspace.Gravity, 0)
				local gn = g:Dot(normal)
				if gn > 0 then
					v -= normal * gn * dt
				end
				v -= normal * C.StickAccel * dt
				if throttle ~= 0 then
					-- tyres grip: most of gravity along the wall is cancelled while driving
					local gt = g - normal * gn
					v -= gt * 0.75 * dt
				end
			else
				self.NoGroundUntil = now + 0.35 -- let go
			end
		else
			v -= normal * 12 * dt
		end
		-- no bouncing off the surface we are driving on
		local vn = v:Dot(normal)
		if vn > 2 then
			v -= normal * (vn - 2)
		end

		if jumpPressed then
			v += normal * C.JumpVelocity
			self.NoGroundUntil = now + 0.22
			self.LastJumpTime = now
			self.CanSecondJump = true
			self.Grounded = false
			if self.OnJump then
				self.OnJump("Jump")
			end
		end
	else
		self.Grounded = false
		self.ThrottleKey = nil
		local usedJump = false
		if jumpPressed and self.CanSecondJump and (now - self.LastJumpTime) < C.DoubleJumpWindow then
			self.CanSecondJump = false
			usedJump = true
			if math.abs(input.X) > 0.3 then
				-- directional flip (dodge)
				local d = Vector3.new(input.X, input.Y * 0.6, 0).Unit
				v = Vector3.new(v.X, math.max(v.Y, 0) * 0.35, 0) + d * C.FlipVelocity
				self.FlipUntil = now + C.FlipDuration
				self.FlipSpin = -math.sign(input.X) * (2 * math.pi / C.FlipDuration)
				if self.OnJump then
					self.OnJump("Flip")
				end
			else
				v += up * C.DoubleJumpVelocity
				if self.OnJump then
					self.OnJump("DoubleJump")
				end
			end
		end

		-- touching a surface with something other than the wheels (roof, nose, side)?
		local touchN
		if now >= self.NoGroundUntil then
			local halfL = C.HitboxSize.Z / 2
			for _, probe in { { up, half + 0.9 }, { look, halfL + 0.9 }, { -look, halfL + 0.9 }, { -up, ride + 1.6 } } do
				local r = workspace:Raycast(pos, probe[1] * probe[2], self.RayParams)
				if r then
					local rn = flat(r.Normal)
					if rn.Magnitude > 0.1 then
						touchN = rn.Unit
						break
					end
				end
			end
		end
		if touchN then
			self.TouchTime += dt
			-- scrape along the surface instead of sliding forever
			local tt = Vector3.new(touchN.Y, -touchN.X, 0)
			local vt = v:Dot(tt)
			v -= tt * (math.sign(vt) * math.min(math.abs(vt), 55 * dt))
			if (self.TouchTime > 0.25 or (jumpPressed and not usedJump)) and now >= self.RightingUntil then
				self.TouchTime = 0
				v += touchN * 24
				self.RightNormal = touchN
				self.RightingUntil = now + 0.65
				self.NoGroundUntil = now + 0.15
			end
		else
			self.TouchTime = 0
		end
		-- last resort: nearly stopped in mid-air contact for a while
		if v.Magnitude < 4 then
			self.StuckTime += dt
		else
			self.StuckTime = 0
		end
		if self.StuckTime > 0.6 and now >= self.RightingUntil then
			self.StuckTime = 0
			v += Vector3.new(0, 26, 0)
			self.RightNormal = Vector3.yAxis
			self.RightingUntil = now + 0.8
		end

		if now < self.FlipUntil then
			self.AngVel = self.FlipSpin
		elseif now < self.RightingUntil then
			self.AngVel = math.clamp(signedAngle(up, self.RightNormal or Vector3.yAxis) * 11, -12, 12)
		else
			local target = -input.X * C.AirRotateSpeed
			local a = 1 - math.exp(-C.AirRotateResponse * dt)
			self.AngVel += (target - self.AngVel) * a
			-- landing assist: line the wheels up with a surface we are about to touch
			if math.abs(input.X) < 0.2 and now >= self.NoGroundUntil then
				local r = workspace:Raycast(pos, -up * C.AutoLandProbe, self.RayParams)
				if r then
					local rn = flat(r.Normal)
					if rn.Magnitude > 0.1 then
						self.AngVel = math.clamp(signedAngle(up, rn.Unit) * 9, -7, 7)
					end
				end
			end
		end
	end

	-- boost ----------------------------------------------------------------------
	local nose = look * self.Facing
	if input.Boost and self.BoostAmount > 0 then
		self.Boosting = true
		self.BoostAmount = math.max(0, self.BoostAmount - C.BoostDrain * dt)
		self.LastBoostTime = now
		if v:Dot(nose) < C.MaxBoostSpeed then
			v += nose * C.BoostAccel * dt
		end
	else
		self.Boosting = false
		if now - self.LastBoostTime > C.BoostRegenDelay then
			self.BoostAmount = math.min(C.BoostMax, self.BoostAmount + C.BoostRegen * dt)
		end
	end

	if v.Magnitude > C.MaxSpeed then
		v = v.Unit * C.MaxSpeed
	end
	hb.AssemblyLinearVelocity = Vector3.new(v.X, v.Y, hb.AssemblyLinearVelocity.Z)
	self.Spin.AngularVelocity = Vector3.new(0, 0, self.AngVel)
end

return CarPhysics
