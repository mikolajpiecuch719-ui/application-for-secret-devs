-- NITRO STRIKE - one 1v1 match: arena, cars, ball, kickoff, scoring, timer, overtime, results.
-- Location: ServerScriptService > NitroStrike > Match

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NS = ReplicatedStorage:WaitForChild("NitroStrike")
local Config = require(NS.Config)
local CarPhysics = require(NS.CarPhysics)
local Remotes = NS.Remotes
local CarFactory = require(script.Parent.CarFactory)
local BotBrain = require(script.Parent.BotBrain)

local M = Config.Match
local AR = Config.Arena
local BALL_R = Config.Ball.Diameter / 2

local Match = {}
Match.__index = Match

local nextId = 0

-- participants = { { Player = Player?, Team = "Blue"|"Orange", Name, Loadout, IsBot } }
function Match.new(service, slot: number, participants, mode: string)
	nextId += 1
	local self = setmetatable({}, Match)
	self.Service = service
	self.Id = nextId
	self.Slot = slot
	self.Mode = mode
	self.Origin = Vector3.new(slot * M.ArenaSpacing, 0, 0)
	self.Participants = participants
	self.Score = { Blue = 0, Orange = 0 }
	self.TimeLeft = M.Length
	self.Overtime = false
	self.State = "Starting"
	self.StateTime = 0
	self.Connections = {}
	self.Cars = {}
	self.Bots = {}
	self.Stats = {}
	self.LastTouch = {}
	self.Ended = false

	local folder = Instance.new("Model")
	folder.Name = "Match_" .. self.Id
	folder:SetAttribute("MatchId", self.Id)
	folder:SetAttribute("Origin", self.Origin)
	folder:SetAttribute("Mode", mode)
	self.Folder = folder

	local arena = ServerStorage.NitroStrike.ArenaTemplate:Clone()
	arena.Name = "Arena"
	arena:PivotTo(CFrame.new(self.Origin))
	arena.Parent = folder
	self.Arena = arena
	self.Collision = arena.Collision

	local carsFolder = Instance.new("Folder")
	carsFolder.Name = "Cars"
	carsFolder.Parent = folder

	for _, p in participants do
		local spawn = (p.Team == "Blue") and AR.BlueSpawn or AR.OrangeSpawn
		local car = CarFactory.BuildCar({
			Name = p.Player and tostring(p.Player.UserId) or ("Bot_" .. p.Team),
			DisplayName = p.Name,
			Team = p.Team,
			Loadout = p.Loadout,
			Position = self.Origin + spawn,
			Facing = p.Team == "Blue" and 1 or -1,
			OwnerUserId = p.Player and p.Player.UserId or nil,
			IsBot = p.IsBot,
		})
		car.Parent = carsFolder
		p.Car = car
		self.Cars[car] = p
		self.Stats[p] = { Goals = 0, Shots = 0, Saves = 0, Touches = 0, Score = 0 }
		if p.IsBot then
			local phys = CarPhysics.new(car, self.Collision)
			phys.OnFacingChanged = function(f)
				car:SetAttribute("Facing", f)
			end
			p.Physics = phys
		end
		if p.Player then
			p.Player:SetAttribute("MatchId", self.Id)
			p.Player:SetAttribute("Team", p.Team)
		end
	end

	self.BallModel = CarFactory.BuildBall(self.Origin + AR.BallSpawn)
	self.BallModel.Parent = folder
	self.Ball = self.BallModel.Sphere

	for _, p in participants do
		if p.IsBot then
			local attack = p.Team == "Blue" and 1 or -1
			p.Brain = BotBrain.new(p.Physics, self.Ball, self.Origin, attack, p.Skill)
		end
	end

	self:_setAttrs()
	folder.Parent = workspace

	table.insert(self.Connections, self.Ball.Touched:Connect(function(hit)
		self:_onBallTouched(hit)
	end))
	table.insert(self.Connections, RunService.Stepped:Connect(function(_, dt)
		self:_stepBots(dt)
	end))
	table.insert(self.Connections, RunService.Heartbeat:Connect(function(dt)
		self:_update(dt)
	end))

	self:_broadcast({ Type = "Start", MatchId = self.Id, Origin = self.Origin, Mode = mode })
	task.delay(0.6, function()
		if not self.Ended then
			self:Kickoff()
		end
	end)
	return self
end

function Match:_setAttrs()
	local f = self.Folder
	f:SetAttribute("BlueScore", self.Score.Blue)
	f:SetAttribute("OrangeScore", self.Score.Orange)
	f:SetAttribute("TimeLeft", self.TimeLeft)
	f:SetAttribute("Overtime", self.Overtime)
	f:SetAttribute("State", self.State)
end

function Match:_broadcast(msg)
	msg.MatchId = self.Id
	for _, p in self.Participants do
		if p.Player and p.Player.Parent then
			Remotes.MatchEvent:FireClient(p.Player, msg)
		end
	end
end

function Match:_setState(s: string)
	self.State = s
	self.StateTime = 0
	self.Folder:SetAttribute("State", s)
end

function Match:_freeze(part: BasePart, cf: CFrame)
	part.Anchored = true
	part.AssemblyLinearVelocity = Vector3.zero
	part.AssemblyAngularVelocity = Vector3.zero
	part.CFrame = cf
end

function Match:Kickoff()
	if self.Ended then
		return
	end
	self:_setState("Countdown")
	self.LastTouch = {}
	for car, p in self.Cars do
		local spawn = (p.Team == "Blue") and AR.BlueSpawn or AR.OrangeSpawn
		local facing = p.Team == "Blue" and 1 or -1
		car:SetAttribute("Facing", facing)
		car:SetAttribute("Boosting", false)
		local pos = self.Origin + spawn + Vector3.new(0, Config.Car.RideHeight + 0.05, 0)
		self:_freeze(car.Hitbox, CFrame.fromMatrix(pos, Vector3.zAxis, Vector3.yAxis))
		if p.Physics then
			p.Physics.Facing = facing
			p.Physics:ResetState(Config.Car.BoostStart)
		end
		if p.Brain then
			p.Brain:OnKickoff()
		end
	end
	self.BallModel.Visual:SetAttribute("Hidden", false)
	self.Ball:SetAttribute("Exploded", false)
	self:_freeze(self.Ball, CFrame.new(self.Origin + AR.BallSpawn))
	self.Ball.Trail.Enabled = false
	self:_broadcast({ Type = "Kickoff" })
	for n = M.Countdown, 1, -1 do
		self.Folder:SetAttribute("Countdown", n)
		task.wait(1)
		if self.Ended then
			return
		end
	end
	self.Folder:SetAttribute("Countdown", 0)
	self:_go()
end

function Match:_go()
	self.Ball.Anchored = false
	self.Ball:SetNetworkOwner(nil)
	self.Ball.Trail.Enabled = true
	for car, p in self.Cars do
		car.Hitbox.Anchored = false
		if p.Player and p.Player.Parent then
			car.Hitbox:SetNetworkOwner(p.Player)
		else
			car.Hitbox:SetNetworkOwner(nil)
		end
	end
	self:_setState("Playing")
	self:_broadcast({ Type = "Go" })
end

function Match:_stepBots(dt: number)
	for _, p in self.Participants do
		if p.IsBot and p.Physics then
			local input = p.Brain:Think(dt)
			p.Physics:Step(dt, input)
			if p.Car:GetAttribute("Boosting") ~= p.Physics.Boosting then
				p.Car:SetAttribute("Boosting", p.Physics.Boosting)
			end
		end
	end
end

-- extra "pop" on touches so hits feel punchy, plus touch / shot / save stats
function Match:_onBallTouched(hit: BasePart)
	if self.State ~= "Playing" or (hit.Name ~= "Hitbox" and hit.Name ~= "Skid") then
		return
	end
	local car = hit.Parent
	hit = car and car:FindFirstChild("Hitbox") or hit
	local p = car and self.Cars[car]
	if not p then
		return
	end
	local now = os.clock()
	if self.LastTouch[car] and now - self.LastTouch[car] < Config.Ball.HitCooldown then
		return
	end
	self.LastTouch[car] = now
	local ball = self.Ball
	local dir = ball.Position - hit.Position
	dir = Vector3.new(dir.X, dir.Y, 0)
	if dir.Magnitude < 0.01 then
		return
	end
	dir = dir.Unit
	local cv = hit.AssemblyLinearVelocity
	local bv = ball.AssemblyLinearVelocity
	local rel = (cv - bv):Dot(dir)
	if rel < 2 then
		return
	end
	local pop = rel * Config.Ball.HitBoost + Config.Ball.HitMin
	local newV = bv + dir * pop
	if newV.Magnitude > Config.Ball.MaxSpeed then
		newV = newV.Unit * Config.Ball.MaxSpeed
	end
	ball.AssemblyLinearVelocity = Vector3.new(newV.X, newV.Y, 0)
	self.LastToucher = p
	local st = self.Stats[p]
	st.Touches += 1
	st.Score += 2
	local attack = p.Team == "Blue" and 1 or -1
	local bp = ball.Position - self.Origin
	if newV.X * attack > 40 and (bp.X * attack) > 20 then
		st.Shots += 1
		st.Score += 10
	end
	if bv.X * attack < -30 and (bp.X * attack) < -70 and newV.X * attack > 0 then
		st.Saves += 1
		st.Score += 25
		self:_broadcast({ Type = "Save", Name = p.Name, Team = p.Team })
	end
	Remotes.FX:FireAllClients("Hit", ball.Position, math.clamp(pop / 60, 0.2, 1.5))
end

function Match:_resetCar(car: Model, p)
	local spawn = (p.Team == "Blue") and AR.BlueSpawn or AR.OrangeSpawn
	local pos = self.Origin + spawn + Vector3.new(0, Config.Car.RideHeight + 1, 0)
	car.Hitbox.CFrame = CFrame.fromMatrix(pos, Vector3.zAxis, Vector3.yAxis)
	car.Hitbox.AssemblyLinearVelocity = Vector3.zero
end

function Match:_update(dt: number)
	if self.Ended then
		return
	end
	self.StateTime += dt
	local ball = self.Ball
	local bp = ball.Position - self.Origin

	-- keep the ball on its plane and calm its spin axis
	if not ball.Anchored then
		ball.PlaneLock.LineVelocity = math.clamp(-bp.Z * 12, -40, 40)
		local av = ball.AssemblyAngularVelocity
		if math.abs(av.X) + math.abs(av.Y) > 0.5 then
			ball.AssemblyAngularVelocity = Vector3.new(0, 0, av.Z)
		end
		local v = ball.AssemblyLinearVelocity
		if v.Magnitude > Config.Ball.MaxSpeed then
			ball.AssemblyLinearVelocity = v.Unit * Config.Ball.MaxSpeed
		end
	end

	if self.State == "Playing" then
		-- goal check: the whole ball must cross the line inside the goal mouth
		if math.abs(bp.X) > AR.HalfWidth + BALL_R * 0.98 and bp.Y > AR.GoalBottom - 2 and bp.Y < AR.GoalTop + 2 then
			self:_goal(bp.X > 0 and "Blue" or "Orange")
			return
		end
		-- safety: anything that escapes the arena is put back
		local K = AR.KillBox
		if bp.X < K.MinX or bp.X > K.MaxX or bp.Y < K.MinY or bp.Y > K.MaxY then
			task.spawn(function()
				self:Kickoff()
			end)
			return
		end
		for car, p in self.Cars do
			local cp = car.Hitbox.Position - self.Origin
			if cp.X < K.MinX or cp.X > K.MaxX or cp.Y < K.MinY or cp.Y > K.MaxY then
				self:_resetCar(car, p)
			end
		end
		-- clock
		if self.Overtime then
			self.TimeLeft += dt
		else
			self.TimeLeft = math.max(0, self.TimeLeft - dt)
			if self.TimeLeft <= 0 then
				if self.Score.Blue ~= self.Score.Orange then
					self:_finish()
					return
				else
					self.Overtime = true
					self.TimeLeft = 0
					self.Folder:SetAttribute("Overtime", true)
					self:_broadcast({ Type = "Overtime" })
					task.spawn(function()
						self:Kickoff()
					end)
				end
			end
		end
		self.Folder:SetAttribute("TimeLeft", self.TimeLeft)
	end
end

function Match:_goal(team: string)
	self:_setState("Goal")
	self.Score[team] += 1
	self.Folder:SetAttribute(team .. "Score", self.Score[team])
	local scorer = self.LastToucher
	local scorerName = ""
	local ownGoal = false
	if scorer then
		scorerName = scorer.Name
		if scorer.Team == team then
			local st = self.Stats[scorer]
			st.Goals += 1
			st.Score += 100
		else
			ownGoal = true
		end
	end
	local pos = self.Ball.Position
	local speed = self.Ball.AssemblyLinearVelocity.Magnitude
	self.Ball:SetAttribute("Exploded", true)
	self.Ball.Trail.Enabled = false
	self.Ball.Anchored = true
	self:_broadcast({
		Type = "Goal",
		Team = team,
		Scorer = scorerName,
		OwnGoal = ownGoal,
		Speed = math.floor(speed * 0.28 * 3.6 + 0.5), -- km/h (1 stud = 0.28 m)
		Blue = self.Score.Blue,
		Orange = self.Score.Orange,
	})
	Remotes.FX:FireAllClients("Goal", pos, team)
	task.delay(M.GoalPause, function()
		if self.Ended then
			return
		end
		if self.Overtime or (self.TimeLeft <= 0 and self.Score.Blue ~= self.Score.Orange) then
			self:_finish()
		else
			self:Kickoff()
		end
	end)
end

function Match:_results(winner: string, reason: string?)
	local list = {}
	for _, p in self.Participants do
		local st = self.Stats[p]
		table.insert(list, {
			Name = p.Name,
			Team = p.Team,
			IsBot = p.IsBot == true,
			UserId = p.Player and p.Player.UserId or 0,
			Goals = st.Goals,
			Shots = st.Shots,
			Saves = st.Saves,
			Score = st.Score,
		})
	end
	return { Type = "End", Winner = winner, Blue = self.Score.Blue, Orange = self.Score.Orange, Players = list, Reason = reason }
end

function Match:_finish(forcedWinner: string?, reason: string?)
	if self.Ended or self.State == "Ended" then
		return
	end
	local winner = forcedWinner
	if not winner then
		winner = (self.Score.Blue > self.Score.Orange) and "Blue" or "Orange"
	end
	self:_setState("Ended")
	self.Folder:SetAttribute("Winner", winner)
	self.Ball.Anchored = true
	for car in self.Cars do
		car.Hitbox.Anchored = true
	end
	for _, p in self.Participants do
		if p.Player and p.Player.Parent then
			self.Service:RecordResult(p.Player, p.Team == winner, self.Stats[p].Goals)
		end
	end
	self:_broadcast(self:_results(winner, reason))
	task.delay(M.EndPause, function()
		self:Destroy()
	end)
end

-- a player left or forfeited
function Match:RemovePlayer(player: Player, forfeit: boolean)
	for _, p in self.Participants do
		if p.Player == player then
			p.Left = true
			player:SetAttribute("MatchId", nil)
			player:SetAttribute("Team", nil)
			if self.State ~= "Ended" then
				local other = p.Team == "Blue" and "Orange" or "Blue"
				local humans = 0
				for _, q in self.Participants do
					if q.Player and not q.Left then
						humans += 1
					end
				end
				if humans == 0 and not (forfeit and player.Parent) then
					self:Destroy()
				else
					self:_finish(other, "forfeit")
				end
			end
			return
		end
	end
end

function Match:Destroy()
	if self.Ended then
		return
	end
	self.Ended = true
	for _, c in self.Connections do
		c:Disconnect()
	end
	for _, p in self.Participants do
		if p.Player and p.Player.Parent and not p.Left then
			if p.Player:GetAttribute("MatchId") == self.Id then
				p.Player:SetAttribute("MatchId", nil)
				p.Player:SetAttribute("Team", nil)
			end
			Remotes.MatchEvent:FireClient(p.Player, { Type = "Closed", MatchId = self.Id })
		end
	end
	self.Folder:Destroy()
	self.Service:ReleaseMatch(self)
end

return Match
