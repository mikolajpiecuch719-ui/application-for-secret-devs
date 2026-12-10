-- NITRO STRIKE - drives the local player's car: feeds input into CarPhysics every physics frame
-- and reports facing / boost to the server so other players see flames and turns.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local NS = ReplicatedStorage:WaitForChild("NitroStrike")
local Config = require(NS:WaitForChild("Config"))
local CarPhysics = require(NS:WaitForChild("CarPhysics"))
local Remotes = NS:WaitForChild("Remotes")

local Input = require(script.Parent.Input)
local Effects = require(script.Parent.Effects)

local CarController = {}
CarController.Phys = nil
CarController.Car = nil :: Model?
local conn: RBXScriptConnection? = nil
local lastBoost = false
local lastSend = 0

function CarController.Attach(car: Model, collision: Instance)
	CarController.Detach()
	local phys = CarPhysics.new(car, collision)
	CarController.Phys = phys
	CarController.Car = car
	Effects.LocalCar = car
	Effects.LocalPhys = phys
	phys.OnFacingChanged = function(f)
		Remotes.CarState:FireServer(f, phys.Boosting)
	end
	phys.OnJump = function(kind)
		Effects.Play(kind == "Flip" and "Flip" or "Jump", car:FindFirstChild("Hitbox"), 0.8)
	end
	lastBoost = false
	conn = RunService.PreSimulation:Connect(function(dt)
		if not car.Parent then
			CarController.Detach()
			return
		end
		phys:Step(dt, Input.Get())
		local now = os.clock()
		if phys.Boosting ~= lastBoost or now - lastSend > 1 then
			lastBoost = phys.Boosting
			lastSend = now
			Remotes.CarState:FireServer(phys.Facing, phys.Boosting)
		end
	end)
end

function CarController.Kickoff()
	local phys = CarController.Phys
	if phys then
		phys:ResetState(Config.Car.BoostStart)
		phys.Facing = CarController.Car:GetAttribute("Facing") or phys.Facing
		phys.JumpHeld = true -- ignore a jump key held through the countdown until it is released
	end
end

function CarController.BoostAmount(): number
	return CarController.Phys and CarController.Phys.BoostAmount or 0
end

function CarController.Detach()
	if conn then
		conn:Disconnect()
		conn = nil
	end
	CarController.Phys = nil
	CarController.Car = nil
	Effects.LocalCar = nil
	Effects.LocalPhys = nil
end

return CarController
