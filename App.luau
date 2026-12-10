-- NITRO STRIKE - client app: main menu, matchmaking, garage, controls, HUD, results.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NS = ReplicatedStorage:WaitForChild("NitroStrike")
local Config = require(NS:WaitForChild("Config"))
local Cosmetics = require(NS:WaitForChild("Cosmetics"))
local Remotes = NS:WaitForChild("Remotes")
local Assets = NS:WaitForChild("Assets")

local Input = require(script.Parent.Input)
local Cam = require(script.Parent.CameraController)
local Effects = require(script.Parent.Effects)
local CarController = require(script.Parent.CarController)

local App = {}

local player = Players.LocalPlayer
local TEAM_COLOR = { Blue = Color3.fromRGB(60, 150, 255), Orange = Color3.fromRGB(255, 140, 40) }

local function tween(obj, t, props, style)
	local tw = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quint, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function fmtTime(s: number): string
	s = math.max(0, math.ceil(s - 1e-3))
	return string.format("%d:%02d", s // 60, s % 60)
end

function App.Start()
	local pg = player:WaitForChild("PlayerGui")
	for _, core in { Enum.CoreGuiType.Backpack, Enum.CoreGuiType.Health, Enum.CoreGuiType.EmotesMenu } do
		pcall(function()
			StarterGui:SetCoreGuiEnabled(core, false)
		end)
	end

	local UIF = NS:WaitForChild("UI")
	local menu = UIF.MainMenu:Clone()
	local hud = UIF.HUD:Clone()
	local results = UIF.Results:Clone()
	local touchGui = UIF.TouchControls:Clone()
	for _, g in { menu, hud, results, touchGui } do
		g.Parent = pg
	end

	-- scale the 1600x900 layouts to any screen
	local function rescale()
		local vp = workspace.CurrentCamera.ViewportSize
		local s = math.clamp(math.min(vp.X / 1600, vp.Y / 900), 0.45, 1.5)
		for _, g in { menu, hud, results, touchGui } do
			g.AutoScale.Scale = s
		end
	end
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

	local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	Input.BindTouch(touchGui)
	Cam.Start()
	Effects.Start(Cam)

	local state = {
		Mode = "Bot",
		Difficulty = "Pro",
		Queued = false,
		QueueStart = 0,
		MatchId = nil :: number?,
		Folder = nil :: Model?,
		Team = nil :: string?,
		Loadout = table.clone(Config.DefaultLoadout),
		BannerToken = 0,
	}

	-- SHOWROOM (menu background) --------------------------------------------------
	local showArena = workspace:WaitForChild("ShowroomArena", 15)
	local showCF = CFrame.new(0, 0, 3)
	local preview = Assets.CarVisual:Clone()
	for _, p in preview:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true
			if p.Name == "Car_Flame" then
				p.Transparency = 1
			end
		end
	end
	preview.Name = "GaragePreview"
	preview.Parent = workspace
	local previewBall = Assets.BallVisual:Clone()
	for _, p in previewBall:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true
		end
	end
	previewBall:PivotTo(CFrame.new(24, 10.05, -6))
	previewBall.Parent = workspace
	-- studio lights for the showroom
	for i, off in { Vector3.new(-6, 14, 14), Vector3.new(10, 9, -6) } do
		local lp = Instance.new("Part")
		lp.Name = "ShowroomLight" .. i
		lp.Anchored = true
		lp.CanCollide = false
		lp.CanQuery = false
		lp.CanTouch = false
		lp.Transparency = 1
		lp.Size = Vector3.one
		lp.CFrame = showCF + off
		lp.Parent = workspace
		local pl = Instance.new("PointLight")
		pl.Range = 40
		pl.Brightness = i == 1 and 2.4 or 1.4
		pl.Color = i == 1 and Color3.fromRGB(235, 240, 255) or Color3.fromRGB(170, 140, 255)
		pl.Parent = lp
	end
	Cam.SetMenu(showCF)
	Effects.UseArena(showArena)
	local spinT = 0
	local garageOpen = false
	RunService.RenderStepped:Connect(function(dt)
		if preview.Parent then
			spinT += dt * (garageOpen and 0.45 or 0.3)
			preview:PivotTo(showCF * CFrame.Angles(0, spinT, 0) * CFrame.lookAt(Vector3.zero, Vector3.xAxis))
		end
	end)
	local function refreshPreview()
		Cosmetics.Apply(preview, "Blue", state.Loadout)
	end

	-- MENU WIRING --------------------------------------------------------------------
	local left = menu.Left
	local btns = left.Buttons
	local queue = menu.Queue
	local garage = menu.GaragePanel
	local controls = menu.ControlsPanel

	local function toast(text: string)
		menu.Toast.Text = text
		menu.Toast.TextTransparency = 0
		task.delay(3, function()
			if menu.Toast.Text == text then
				tween(menu.Toast, 0.5, { TextTransparency = 1 })
			end
		end)
	end

	-- hover / click feedback on every button
	local function hookButton(b: GuiButton)
		local sc = b:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
		sc.Parent = b
		b.MouseEnter:Connect(function()
			tween(sc, 0.15, { Scale = 1.04 })
			Effects.Play("Hover", nil, 0.4)
		end)
		b.MouseLeave:Connect(function()
			tween(sc, 0.15, { Scale = 1 })
		end)
		b.Activated:Connect(function()
			Effects.Play("Click", nil, 0.7)
		end)
	end
	for _, g in { menu, hud, results } do
		for _, d in g:GetDescendants() do
			if d:IsA("TextButton") and d:GetAttribute("Button") then
				hookButton(d)
			end
		end
	end

	local function setDifficulty(d: string)
		state.Difficulty = d
		for _, c in btns.Difficulty:GetChildren() do
			if c:IsA("TextButton") then
				local on = c.Name == d
				c.TextColor3 = on and Color3.new(1, 1, 1) or Color3.fromRGB(150, 160, 195)
				c.BackgroundColor3 = on and Color3.fromRGB(200, 95, 30) or Color3.fromRGB(22, 28, 56)
			end
		end
	end
	for _, c in btns.Difficulty:GetChildren() do
		if c:IsA("TextButton") then
			c.Activated:Connect(function()
				setDifficulty(c.Name)
				Effects.Play("Click", nil, 0.6)
			end)
		end
	end
	setDifficulty("Pro")

	local function updateStats()
		left.Stats.Text = string.format("WINS %d   ·   MATCHES %d   ·   GOALS %d", player:GetAttribute("Wins") or 0, player:GetAttribute("Matches") or 0, player:GetAttribute("Goals") or 0)
	end
	for _, a in { "Wins", "Matches", "Goals" } do
		player:GetAttributeChangedSignal(a):Connect(updateStats)
	end
	updateStats()

	local function panelMode(which: string?)
		garageOpen = which == "Garage"
		previewBall.Parent = (garageOpen or not menu.Enabled) and nil or workspace
		garage.Visible = which == "Garage"
		controls.Visible = which == "Controls"
		left.Visible = which == nil
		Cam.SetGarage(garageOpen)
	end

	local function showMenu()
		menu.Enabled = true
		hud.Enabled = false
		touchGui.Enabled = false
		panelMode(nil)
		preview.Parent = workspace
		previewBall.Parent = workspace
		Cam.SetMenu(showCF)
		Effects.UseArena(showArena)
		Input.Clear()
	end

	local busy = false
	local function requestPlay(mode: string)
		if busy or state.MatchId then
			return
		end
		busy = true
		state.Mode = mode
		local ok, msg = Remotes.RequestPlay:InvokeServer(mode, state.Difficulty)
		busy = false
		if not ok then
			toast(tostring(msg))
			return
		end
		if msg == "Queued" then
			state.Queued = true
			state.QueueStart = os.clock()
			queue.Visible = true
		end
	end
	btns.PlayOnline.Activated:Connect(function()
		requestPlay("Online")
	end)
	btns.PlayBot.Activated:Connect(function()
		if state.Queued then
			Remotes.CancelQueue:FireServer()
			state.Queued = false
			queue.Visible = false
		end
		requestPlay("Bot")
	end)
	queue.Cancel.Activated:Connect(function()
		Remotes.CancelQueue:FireServer()
		state.Queued = false
		queue.Visible = false
	end)
	btns.Garage.Activated:Connect(function()
		panelMode("Garage")
	end)
	btns.Controls.Activated:Connect(function()
		panelMode("Controls")
	end)

	-- GARAGE ------------------------------------------------------------------------------
	local sections = {
		{ Key = "Paint", List = Config.Paints },
		{ Key = "Rim", List = Config.Rims },
		{ Key = "Boost", List = Config.Boosts },
	}
	local function refreshGarage()
		for _, sec in sections do
			local row = garage[sec.Key .. "Row"]
			for i, def in sec.List do
				local sw = row:FindFirstChild(tostring(i))
				if sw then
					sw.BackgroundColor3 = def.Color or Color3.new(1, 1, 1)
					sw.Sel.Transparency = (state.Loadout[sec.Key] == i) and 0 or 1
					if not def.Color and not sw:FindFirstChild("TeamTag") then
						local g = Instance.new("UIGradient")
						g.Name = "TeamTag"
						g.Color = ColorSequence.new({
							ColorSequenceKeypoint.new(0, TEAM_COLOR.Blue),
							ColorSequenceKeypoint.new(0.5, TEAM_COLOR.Blue),
							ColorSequenceKeypoint.new(0.501, TEAM_COLOR.Orange),
							ColorSequenceKeypoint.new(1, TEAM_COLOR.Orange),
						})
						g.Rotation = 45
						sw.BackgroundColor3 = Color3.new(1, 1, 1)
						g.Parent = sw
					end
				end
			end
			local cur = sec.List[state.Loadout[sec.Key]]
			garage[sec.Key .. "Name"].Text = cur and string.upper(cur.Name) or ""
		end
		refreshPreview()
	end
	for _, sec in sections do
		local row = garage[sec.Key .. "Row"]
		for i in sec.List do
			local sw = row:FindFirstChild(tostring(i))
			if sw then
				sw.Activated:Connect(function()
					state.Loadout[sec.Key] = i
					Effects.Play("Click", nil, 0.6)
					refreshGarage()
					Remotes.SetLoadout:FireServer(state.Loadout)
				end)
			end
		end
	end
	garage.Done.Activated:Connect(function()
		panelMode(nil)
	end)

	-- CONTROLS / REBINDING ----------------------------------------------------------------
	local function refreshBinds()
		for _, a in Config.BindOrder do
			local row = controls:FindFirstChild("Row_" .. a)
			if row then
				row.Key.Text = Input.KeyLabel(Input.Binds[a])
			end
		end
	end
	for _, a in Config.BindOrder do
		local row = controls:FindFirstChild("Row_" .. a)
		if row then
			row.Key.Activated:Connect(function()
				row.Key.Text = "PRESS A KEY"
				Input.Rebinding = function(name)
					if name then
						for other, key in Input.Binds do
							if key == name and other ~= a then
								Input.Binds[other] = Input.Binds[a] -- swap so no action is left unbound
							end
						end
						Input.Binds[a] = name
						Remotes.SetBinds:FireServer(Input.Binds)
					end
					refreshBinds()
				end
			end)
		end
	end
	controls.Reset.Activated:Connect(function()
		Input.Binds = table.clone(Config.DefaultBinds)
		Remotes.SetBinds:FireServer(Input.Binds)
		refreshBinds()
	end)
	controls.Back.Activated:Connect(function()
		Input.Rebinding = nil
		refreshBinds()
		panelMode(nil)
	end)

	-- profile from the server
	local function loadProfile()
		state.Loadout.Paint = player:GetAttribute("Paint") or state.Loadout.Paint
		state.Loadout.Rim = player:GetAttribute("Rim") or state.Loadout.Rim
		state.Loadout.Boost = player:GetAttribute("Boost") or state.Loadout.Boost
		Input.LoadBinds(player:GetAttribute("Binds"))
		refreshGarage()
		refreshBinds()
		updateStats()
	end
	if player:GetAttribute("ProfileLoaded") then
		loadProfile()
	else
		player:GetAttributeChangedSignal("ProfileLoaded"):Once(loadProfile)
		refreshGarage()
		refreshBinds()
	end

	-- HUD ---------------------------------------------------------------------------------
	local sb = hud.Scoreboard
	local banner = hud.Banner
	local countdown = hud.Countdown
	hud.Hint.Visible = not isTouch
	if isTouch then
		-- keep the boost meter clear of the on-screen buttons
		hud.Boost.AnchorPoint = Vector2.new(1, 0)
		hud.Boost.Position = UDim2.new(1, -30, 0, 74)
		hud.Leave.Position = UDim2.new(1, -150, 0, 20)
	end

	local function showBanner(title: string, sub: string, color: Color3, dur: number)
		state.BannerToken += 1
		local token = state.BannerToken
		banner.Title.Text = title
		banner.Sub.Text = sub
		banner.Title.Glow.Color = color
		banner.Visible = true
		banner.Title.TextTransparency = 0
		banner.Sub.TextTransparency = 0
		banner.Title.Glow.Transparency = 0.1
		banner.Size = UDim2.new(0, 1300, 0, 240)
		tween(banner, 0.35, { Size = UDim2.new(0, 900, 0, 170) }, Enum.EasingStyle.Back)
		task.delay(dur, function()
			if state.BannerToken == token then
				tween(banner.Title, 0.4, { TextTransparency = 1 })
				tween(banner.Sub, 0.4, { TextTransparency = 1 })
				tween(banner.Title.Glow, 0.4, { Transparency = 1 })
				task.delay(0.45, function()
					if state.BannerToken == token then
						banner.Visible = false
					end
				end)
			end
		end)
	end

	local function popCountdown(text: string, color: Color3)
		countdown.Text = text
		countdown.TextColor3 = color
		countdown.TextTransparency = 0
		countdown.Size = UDim2.new(0, 640, 0, 300)
		tween(countdown, 0.4, { Size = UDim2.new(0, 400, 0, 190) }, Enum.EasingStyle.Back)
	end

	hud.Leave.Activated:Connect(function()
		Remotes.LeaveMatch:FireServer()
	end)

	local countdownConn: RBXScriptConnection? = nil
	local function enterMatch(msg)
		local id = msg.MatchId
		local folder = workspace:WaitForChild("Match_" .. id, 15)
		if not folder or state.MatchId ~= id then
			return
		end
		local car = folder:WaitForChild("Cars"):WaitForChild(tostring(player.UserId), 15)
		local ballModel = folder:WaitForChild("Ball", 15)
		local arena = folder:WaitForChild("Arena", 15)
		if not car or not ballModel or not arena then
			return
		end
		state.Folder = folder
		state.Team = car:GetAttribute("Team")
		menu.Enabled = false
		results.Enabled = false
		hud.Enabled = true
		touchGui.Enabled = isTouch
		banner.Visible = false
		preview.Parent = nil
		previewBall.Parent = nil
		Input.Clear()
		Cam.SetMatch(msg.Origin, car, ballModel:WaitForChild("Sphere"))
		CarController.Attach(car, arena:WaitForChild("Collision"))
		CarController.Kickoff()
		Effects.UseArena(arena)
		for _, c in folder.Cars:GetChildren() do
			local t = c:GetAttribute("Team")
			local panel = t == "Blue" and sb.BluePanel or sb.OrangePanel
			local n = c:GetAttribute("DisplayName") or t
			panel.PlayerName.Text = string.upper(#n > 14 and (n:sub(1, 13) .. "…") or n)
		end
		if countdownConn then
			countdownConn:Disconnect()
		end
		countdownConn = folder:GetAttributeChangedSignal("Countdown"):Connect(function()
			local n = folder:GetAttribute("Countdown")
			if n and n > 0 then
				popCountdown(tostring(n), Color3.new(1, 1, 1))
				Effects.Play("Countdown", nil, 0.8)
			end
		end)
		local n = folder:GetAttribute("Countdown")
		if n and n > 0 then
			popCountdown(tostring(n), Color3.new(1, 1, 1))
		end
	end

	local function leaveMatchView()
		CarController.Detach()
		if countdownConn then
			countdownConn:Disconnect()
			countdownConn = nil
		end
		state.MatchId = nil
		state.Folder = nil
		hud.Enabled = false
		touchGui.Enabled = false
	end

	local handlers = {}
	function handlers.Start(msg)
		state.MatchId = msg.MatchId
		state.Queued = false
		queue.Visible = false
		results.Enabled = false
		task.spawn(enterMatch, msg)
	end
	function handlers.Kickoff(msg)
		CarController.Kickoff()
	end
	function handlers.Go(msg)
		popCountdown("GO!", Color3.fromRGB(120, 255, 170))
		Effects.Play("Go", nil, 0.9)
		task.delay(0.7, function()
			tween(countdown, 0.35, { TextTransparency = 1 })
		end)
	end
	function handlers.Goal(msg)
		local title = msg.OwnGoal and "OWN GOAL" or "GOAL!"
		local sub = (msg.Scorer ~= "" and string.upper(msg.Scorer) .. "   ·   " or "") .. tostring(msg.Speed) .. " KM/H"
		showBanner(title, sub, TEAM_COLOR[msg.Team] or Color3.new(1, 1, 1), 2.6)
		local panel = msg.Team == "Blue" and sb.BluePanel or sb.OrangePanel
		panel.Size = UDim2.new(0, 200, 0, 82)
		tween(panel, 0.5, { Size = UDim2.new(0, 180, 0, 72) }, Enum.EasingStyle.Back)
	end
	function handlers.Save(msg)
		showBanner("SAVE!", string.upper(msg.Name or ""), TEAM_COLOR[msg.Team] or Color3.new(1, 1, 1), 1.1)
	end
	function handlers.Overtime(msg)
		showBanner("OVERTIME", "NEXT GOAL WINS", Color3.fromRGB(255, 190, 80), 2.4)
	end
	function handlers.End(msg)
		if msg.MatchId ~= state.MatchId then
			return
		end
		Input.Clear()
		local won = state.Team == msg.Winner
		local card = results.Card
		card.Outcome.Text = won and "VICTORY" or "DEFEAT"
		card.Outcome.UIGradient.Color = won and ColorSequence.new(Color3.fromRGB(255, 220, 120), Color3.fromRGB(120, 200, 255)) or ColorSequence.new(Color3.fromRGB(255, 110, 90), Color3.fromRGB(180, 60, 120))
		card.Final.Blue.Text = tostring(msg.Blue)
		card.Final.Orange.Text = tostring(msg.Orange)
		card.Reason.Text = msg.Reason == "forfeit" and "OPPONENT FORFEITED" or (won and "GREAT MATCH!" or "SO CLOSE - RUN IT BACK?")
		if msg.Reason == "forfeit" and not won then
			card.Reason.Text = "YOU FORFEITED"
		end
		table.sort(msg.Players, function(a, b)
			return a.Score > b.Score
		end)
		for i = 1, 2 do
			local row = card.Table:FindFirstChild("Row" .. i)
			local p = msg.Players[i]
			row.Visible = p ~= nil
			if p then
				row.PlayerName.Text = string.upper(p.Name)
				row.Goals.Text = tostring(p.Goals)
				row.Shots.Text = tostring(p.Shots)
				row.Saves.Text = tostring(p.Saves)
				row.Score.Text = tostring(p.Score)
				row.TeamBar.BackgroundColor3 = TEAM_COLOR[p.Team]
			end
		end
		task.delay(1.2, function()
			if state.MatchId == msg.MatchId or state.MatchId == nil then
				results.Enabled = true
				card.Position = UDim2.new(0.5, 0, 0.58, 0)
				tween(card, 0.45, { Position = UDim2.new(0.5, 0, 0.5, 0) }, Enum.EasingStyle.Back)
				Effects.Play(won and "Win" or "Lose", nil, 0.9)
			end
		end)
	end
	function handlers.Closed(msg)
		if msg.MatchId ~= state.MatchId then
			return
		end
		leaveMatchView()
		if not results.Enabled then
			showMenu()
		end
	end
	function handlers.Error(msg)
		state.Queued = false
		queue.Visible = false
		toast(msg.Text or "Something went wrong")
	end
	Remotes.MatchEvent.OnClientEvent:Connect(function(msg)
		local h = handlers[msg.Type]
		if h then
			h(msg)
		end
	end)

	results.Card.Again.Activated:Connect(function()
		results.Enabled = false
		leaveMatchView()
		showMenu()
		requestPlay(state.Mode)
	end)
	results.Card.Menu.Activated:Connect(function()
		results.Enabled = false
		leaveMatchView()
		showMenu()
	end)

	-- per-frame HUD -------------------------------------------------------------------------
	local shownBoost = 0
	RunService.RenderStepped:Connect(function(dt)
		if state.Queued then
			local t = os.clock() - state.QueueStart
			queue.Sub.Text = fmtTime(t) .. "  ·  invite a friend to this server"
			queue.Spinner.Position = UDim2.new(0, 8 + (math.sin(t * 4) + 1) * 6, 0, 8)
		end
		local f = state.Folder
		if not (f and f.Parent and hud.Enabled) then
			return
		end
		local blue, orange = f:GetAttribute("BlueScore") or 0, f:GetAttribute("OrangeScore") or 0
		sb.BluePanel.Score.Text = tostring(blue)
		sb.OrangePanel.Score.Text = tostring(orange)
		local ot = f:GetAttribute("Overtime")
		local tl = f:GetAttribute("TimeLeft") or 0
		sb.ClockPanel.Clock.Text = ot and ("+" .. fmtTime(tl)) or fmtTime(tl)
		sb.ClockPanel.OT.Text = ot and "OVERTIME" or ""
		sb.ClockPanel.Clock.TextColor3 = (not ot and tl <= 10) and Color3.fromRGB(255, 120, 100) or Color3.new(1, 1, 1)
		local b = CarController.BoostAmount()
		shownBoost += (b - shownBoost) * math.min(1, dt * 14)
		hud.Boost.Value.Text = tostring(math.floor(shownBoost + 0.5))
		hud.Boost.Bar.Fill.Size = UDim2.new(math.clamp(shownBoost / Config.Car.BoostMax, 0, 1), 0, 1, 0)
		-- jumbotron
		local arena = f:FindFirstChild("Arena")
		local screen = arena and arena:FindFirstChild("Stadium") and arena.Stadium:FindFirstChild("Stadium_Screen")
		local sg = screen and screen:FindFirstChild("Scoreboard")
		if sg then
			local fr = sg:FindFirstChildOfClass("Frame")
			fr.Blue.Text = tostring(blue)
			fr.Orange.Text = tostring(orange)
			fr.Time.Text = sb.ClockPanel.Clock.Text
		end
	end)

	showMenu()
	menu.Enabled = true
end

return App
