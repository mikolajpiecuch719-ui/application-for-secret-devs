--!strict
-- NITRO STRIKE - shared tuning values (server + client)
-- Location: ReplicatedStorage > NitroStrike > Config

local Config = {}

Config.GameName = "NITRO STRIKE"
Config.Gravity = 105

-- MATCH -------------------------------------------------------------------
Config.Match = {
	Length = 120, -- seconds of regulation time
	Countdown = 3, -- kickoff countdown seconds
	GoalPause = 3.2, -- celebration time after a goal
	EndPause = 7, -- results screen before cleanup
	ArenaSpacing = 1200, -- X offset between arena slots
	MaxArenas = 6,
}

Config.Teams = {
	Blue = { Name = "BLUE", Color = Color3.fromRGB(45, 140, 255), Dark = Color3.fromRGB(14, 58, 170), Side = -1 },
	Orange = { Name = "ORANGE", Color = Color3.fromRGB(255, 125, 25), Dark = Color3.fromRGB(165, 60, 8), Side = 1 },
}

-- ARENA (relative to arena origin) ---------------------------------------------
Config.Arena = {
	HalfWidth = 110, -- goal line / side walls at x = +-110
	Height = 96, -- ceiling
	GoalBottom = 9.29, -- goal mouth sits on the wall, above the launch ramp
	GoalTop = 41.5,
	ViewMinX = -150,
	ViewMaxX = 150,
	BallSpawn = Vector3.new(0, 10.05, 0),
	BlueSpawn = Vector3.new(-62, 0, 0),
	OrangeSpawn = Vector3.new(62, 0, 0),
	KillBox = { MinX = -160, MaxX = 160, MinY = -20, MaxY = 130 },
}

-- BALL -----------------------------------------------------------------------
Config.Ball = {
	Diameter = 20,
	Density = 0.12,
	Friction = 0.35,
	Elasticity = 0.62,
	MaxSpeed = 175,
	HitBoost = 0.55, -- extra impulse on touch (fraction of car speed toward ball)
	HitMin = 18, -- minimum extra pop on any real touch
	HitCooldown = 0.12,
}

-- CAR ------------------------------------------------------------------------
Config.Car = {
	-- stepped hitbox: full-length body box + shorter skid underneath, so nose/tail clear curved walls
	HitboxSize = Vector3.new(8.4, 3.2, 15.7), -- main box: X width (depth axis), Y height, Z length
	SkidSize = Vector3.new(8.4, 1.7, 11.4), -- lower box, bottom on the wheels' contact plane
	RideHeight = 3.1, -- main box centre above the ground
	WheelRadius = 1.47,
	Density = 2.2,
	MaxDriveSpeed = 72,
	MaxBoostSpeed = 118,
	MaxSpeed = 135,
	DriveAccel = 120,
	BrakeAccel = 210,
	CoastDecel = 30,
	BoostAccel = 125,
	TurnAroundSpeed = 14, -- below this speed the car turns around instead of braking

	JumpVelocity = 47,
	DoubleJumpVelocity = 40,
	FlipVelocity = 54,
	FlipDuration = 0.42,
	DoubleJumpWindow = 1.6,

	AirRotateSpeed = 7.2, -- rad/s
	AirRotateResponse = 11,
	GroundAlign = 22,
	StickAccel = 70, -- pushes the car into walls / ceiling
	WallMinSpeed = 16, -- below this a car without throttle drops off walls & ceiling
	GroundProbe = 0.75, -- extra ray length for ground detection
	AutoLandProbe = 7.5, -- ray length that auto-aligns wheels to nearby surfaces in the air

	BoostMax = 100,
	BoostDrain = 34, -- per second
	BoostRegen = 13, -- per second when not boosting
	BoostRegenDelay = 0.7,
	BoostStart = 50,
}

-- CAMERA ---------------------------------------------------------------------
Config.Camera = {
	FOV = 44,
	MinDistance = 108,
	MaxDistance = 168,
	HeightOffset = 7,
	Smooth = 6,
	LookBallWeight = 0.45,
}

-- CUSTOMISATION -----------------------------------------------------------------
Config.Paints = {
	{ Name = "Crimson", Color = Color3.fromRGB(210, 30, 40) },
	{ Name = "Volt", Color = Color3.fromRGB(190, 230, 30) },
	{ Name = "Arctic", Color = Color3.fromRGB(235, 238, 245) },
	{ Name = "Carbon", Color = Color3.fromRGB(32, 34, 40) },
	{ Name = "Ultra Violet", Color = Color3.fromRGB(125, 45, 220) },
	{ Name = "Sunburst", Color = Color3.fromRGB(255, 185, 20) },
	{ Name = "Ocean", Color = Color3.fromRGB(20, 110, 200) },
	{ Name = "Mint", Color = Color3.fromRGB(40, 200, 150) },
}
Config.Rims = {
	{ Name = "Chrome", Color = Color3.fromRGB(205, 210, 220) },
	{ Name = "Gunmetal", Color = Color3.fromRGB(60, 63, 72) },
	{ Name = "Gold", Color = Color3.fromRGB(230, 180, 60) },
	{ Name = "Team", Color = nil },
}
Config.Boosts = {
	{ Name = "Team", Color = nil },
	{ Name = "Inferno", Color = Color3.fromRGB(255, 120, 30) },
	{ Name = "Plasma", Color = Color3.fromRGB(190, 80, 255) },
	{ Name = "Toxic", Color = Color3.fromRGB(120, 255, 60) },
}
Config.DefaultLoadout = { Paint = 1, Rim = 1, Boost = 1 }

-- CONTROLS (defaults, players can rebind) -------------------------------------
Config.DefaultBinds = {
	Left = "A",
	Right = "D",
	Up = "W",
	Down = "S",
	Jump = "Space",
	Boost = "LeftShift",
}
Config.BindOrder = { "Left", "Right", "Up", "Down", "Jump", "Boost" }

return Config
