-- NITRO STRIKE - keyboard (rebindable), arrow keys, gamepad and touch input -> {X, Y, Jump, Boost}

local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("NitroStrike"):WaitForChild("Config"))

local Input = {}
Input.Binds = table.clone(Config.DefaultBinds)
Input.Touch = { X = 0, Y = 0, Jump = false, Boost = false }
Input.Pad = { X = 0, Y = 0 }
Input.Rebinding = nil :: ((string) -> ())?

local keysDown: { [Enum.KeyCode]: string } = {}

local FIXED = {
	[Enum.KeyCode.Left] = "Left",
	[Enum.KeyCode.Right] = "Right",
	[Enum.KeyCode.Up] = "Up",
	[Enum.KeyCode.Down] = "Down",
	[Enum.KeyCode.ButtonA] = "Jump",
	[Enum.KeyCode.ButtonB] = "Boost",
	[Enum.KeyCode.ButtonR2] = "Boost",
	[Enum.KeyCode.ButtonX] = "Boost",
	[Enum.KeyCode.DPadLeft] = "Left",
	[Enum.KeyCode.DPadRight] = "Right",
	[Enum.KeyCode.DPadUp] = "Up",
	[Enum.KeyCode.DPadDown] = "Down",
}

local function actionFor(kc: Enum.KeyCode): string?
	for action, key in Input.Binds do
		if kc.Name == key then
			return action
		end
	end
	return FIXED[kc]
end

function Input.LoadBinds(json: string?)
	if type(json) ~= "string" then
		return
	end
	local ok, t = pcall(function()
		return HttpService:JSONDecode(json)
	end)
	if ok and type(t) == "table" then
		for _, a in Config.BindOrder do
			if type(t[a]) == "string" then
				Input.Binds[a] = t[a]
			end
		end
	end
end

function Input.Clear()
	table.clear(keysDown)
	Input.Touch.X, Input.Touch.Y, Input.Touch.Jump, Input.Touch.Boost = 0, 0, false, false
end

function Input.KeyLabel(name: string): string
	local pretty = {
		LeftShift = "L-SHIFT",
		RightShift = "R-SHIFT",
		LeftControl = "L-CTRL",
		RightControl = "R-CTRL",
		Space = "SPACE",
		LeftAlt = "L-ALT",
		Return = "ENTER",
	}
	return pretty[name] or string.upper(name)
end

UserInputService.InputBegan:Connect(function(io, processed)
	if Input.Rebinding and io.UserInputType == Enum.UserInputType.Keyboard then
		local cb = Input.Rebinding
		Input.Rebinding = nil
		if io.KeyCode ~= Enum.KeyCode.Escape then
			cb(io.KeyCode.Name)
		else
			cb(nil)
		end
		return
	end
	if UserInputService:GetFocusedTextBox() then
		return
	end
	local a = actionFor(io.KeyCode)
	if a then
		keysDown[io.KeyCode] = a
	end
end)

UserInputService.InputEnded:Connect(function(io)
	keysDown[io.KeyCode] = nil
end)

UserInputService.InputChanged:Connect(function(io)
	if io.KeyCode == Enum.KeyCode.Thumbstick1 then
		local p = io.Position
		local x = math.abs(p.X) > 0.25 and p.X or 0
		local y = math.abs(p.Y) > 0.25 and p.Y or 0
		Input.Pad.X, Input.Pad.Y = x, y
	end
end)

UserInputService.WindowFocusReleased:Connect(Input.Clear)

function Input.Get()
	local held = {}
	for _, a in keysDown do
		held[a] = true
	end
	local x = (held.Right and 1 or 0) - (held.Left and 1 or 0) + Input.Pad.X + Input.Touch.X
	local y = (held.Up and 1 or 0) - (held.Down and 1 or 0) + Input.Pad.Y + Input.Touch.Y
	return {
		X = math.clamp(x, -1, 1),
		Y = math.clamp(y, -1, 1),
		Jump = held.Jump == true or Input.Touch.Jump,
		Boost = held.Boost == true or Input.Touch.Boost,
	}
end

-- on-screen controls for phones / tablets
function Input.BindTouch(gui: ScreenGui)
	local stick = gui:WaitForChild("Stick") :: Frame
	local knob = stick:WaitForChild("Knob") :: Frame
	local active: InputObject? = nil
	local function update(pos: Vector3)
		local center = stick.AbsolutePosition + stick.AbsoluteSize / 2
		local d = Vector2.new(pos.X, pos.Y) - center
		local r = stick.AbsoluteSize.X / 2
		if d.Magnitude > r then
			d = d.Unit * r
		end
		knob.Position = UDim2.new(0.5, d.X / (stick.AbsoluteSize.X / stick.Size.X.Offset), 0.5, d.Y / (stick.AbsoluteSize.Y / stick.Size.Y.Offset))
		local n = d / r
		Input.Touch.X = math.abs(n.X) > 0.25 and n.X or 0
		Input.Touch.Y = math.abs(n.Y) > 0.35 and -n.Y or 0
	end
	stick.InputBegan:Connect(function(io)
		if io.UserInputType == Enum.UserInputType.Touch or io.UserInputType == Enum.UserInputType.MouseButton1 then
			active = io
			update(io.Position)
		end
	end)
	UserInputService.InputChanged:Connect(function(io)
		if active and (io == active or (io.UserInputType == Enum.UserInputType.MouseMovement and active.UserInputType == Enum.UserInputType.MouseButton1)) then
			update(io.Position)
		end
	end)
	UserInputService.InputEnded:Connect(function(io)
		if active and (io == active or io.UserInputType == active.UserInputType) then
			active = nil
			knob.Position = UDim2.fromScale(0.5, 0.5)
			Input.Touch.X, Input.Touch.Y = 0, 0
		end
	end)
	for _, name in { "Jump", "Boost" } do
		local b = gui:WaitForChild(name) :: GuiButton
		b.InputBegan:Connect(function(io)
			if io.UserInputType == Enum.UserInputType.Touch or io.UserInputType == Enum.UserInputType.MouseButton1 then
				Input.Touch[name] = true
				b.BackgroundTransparency = 0
			end
		end)
		b.InputEnded:Connect(function(io)
			if io.UserInputType == Enum.UserInputType.Touch or io.UserInputType == Enum.UserInputType.MouseButton1 then
				Input.Touch[name] = false
				b.BackgroundTransparency = 0.2
			end
		end)
	end
end

return Input
