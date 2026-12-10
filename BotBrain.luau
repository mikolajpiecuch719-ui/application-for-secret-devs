-- NITRO STRIKE - opponent AI for practice matches.
-- Location: ServerScriptService > NitroStrike > BotBrain
-- Produces the same input table a player sends ({X, Y, Jump, Boost}); CarPhysics does the rest.

local BotBrain = {}
BotBrain.__index = BotBrain

local function signedAngle(a: Vector3, b: Vector3)
	return math.atan2(a:Cross(b).Z, a:Dot(b))
end

-- attackDir: +1 attacks the right goal, -1 the left goal
function BotBrain.new(physics, ballPart: BasePart, origin: Vector3, attackDir: number, skill: number?)
	local self = setmetatable({}, BotBrain)
	self.P = physics
	self.Ball = ballPart
	self.Origin = origin
	self.A = attackDir
	self.Skill = skill or 0.7
	self.Input = { X = 0, Y = 0, Jump = false, Boost = false }
	self.JumpAt = -10
	self.NextJump = 0
	self.WantJump = false
	self.Noise = 0
	self.NoiseAt = 0
	self.FlipDone = true
	self.WaitUntil = 0
	return self
end

-- humans need a moment to react to "GO!"; weaker bots react slower
function BotBrain:OnKickoff()
	self.WaitUntil = os.clock() + 3 + (1 - self.Skill) * 0.9 + math.random() * 0.25
	self.NextJump = 0
end

function BotBrain:_press(want: boolean)
	-- jumps are edge-triggered: release for a frame between presses
	if want and not self.Input.Jump then
		self.Input.Jump = true
		return true
	end
	self.Input.Jump = false
	return false
end

function BotBrain:Think(dt: number)
	local P = self.P
	local hb: BasePart = P.Hitbox
	local now = os.clock()
	local input = self.Input
	input.X, input.Y, input.Boost = 0, 0, false
	if hb.Anchored or now < self.WaitUntil then
		self:_press(false)
		return input
	end
	local rookie = self.Skill < 0.5
	local A = self.A
	local pos = hb.Position - self.Origin
	local vel = hb.AssemblyLinearVelocity
	local bp = self.Ball.Position - self.Origin
	local bv = self.Ball.AssemblyLinearVelocity

	if now > self.NoiseAt then
		self.NoiseAt = now + 0.8 + math.random() * 0.6
		self.Noise = (math.random() - 0.5) * 14 * (1 - self.Skill)
	end

	local lead = math.clamp((bp - pos).Magnitude / 90, 0, 0.7) * self.Skill
	local pb = bp + bv * lead
	pb = Vector3.new(math.clamp(pb.X, -100, 100), math.max(pb.Y, 10), 0)
	local ownGoalX = -A * 110
	local ahead = (pb.X - pos.X) * A > 2 -- ball is between us and the enemy goal
	local danger = (bp.X - ownGoalX) * A < 70 and bv.X * A < -8
	local targetX
	if danger and not ahead then
		targetX = ownGoalX + A * 18
	elseif ahead then
		targetX = pb.X - A * 6
	else
		targetX = pb.X - A * 38
	end
	targetX += self.Noise
	local dx = targetX - pos.X
	local nose = hb.CFrame.LookVector * P.Facing
	local rel = bp - pos
	local want = false

	if P.Grounded then
		self.FlipDone = false
		if P.Normal.Y > 0.7 then
			if math.abs(dx) > 2.5 then
				input.X = math.sign(dx)
			end
			if math.abs(dx) > (rookie and 90 or 50) and nose.X * math.sign(dx) > 0.8 and P.BoostAmount > 25 then
				input.Boost = true
			end
			-- power shot when lined up behind a low ball
			if not rookie and ahead and math.abs(rel.X) < 42 and rel.Y < 18 and nose.X * A > 0.7 and P.BoostAmount > 8 then
				input.Boost = true
			end
			-- jump at a ball overhead
			local reach = 20 + math.abs(vel.X) * 0.14
			if math.abs(rel.X) < reach and rel.Y > 12 and rel.Y < 42 and now > self.NextJump and (ahead or danger) then
				want = true
				self.JumpAt = now
				self.NextJump = now + 1.1
			end
		else
			-- on a wall or ceiling: drop back down
			if now > self.NextJump then
				want = true
				self.NextJump = now + 0.8
			end
		end
	else
		local up = hb.CFrame.UpVector
		local ang = signedAngle(up, Vector3.yAxis)
		input.X = math.clamp(-ang * 1.6, -1, 1)
		local since = now - self.JumpAt
		if not self.FlipDone and not rookie and since > 0.16 and since < 1.0 and P.CanSecondJump then
			if rel.Magnitude < 26 + self.Skill * 8 then
				input.X = rel.X >= 0 and 1 or -1
				input.Y = math.clamp(rel.Y / 12, -1, 1)
				want = true
				self.FlipDone = true
			elseif since > 0.55 and rel.Y > 11 then
				want = true -- double jump higher
				self.FlipDone = true
			end
		end
		if ahead and rel.Magnitude < 40 and nose:Dot(rel.Unit) > 0.85 and P.BoostAmount > 10 then
			input.Boost = true
		end
	end
	self:_press(want)
	return input
end

return BotBrain
