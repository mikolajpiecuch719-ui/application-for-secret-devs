-- NITRO STRIKE - server entry point: player data, matchmaking queue, arena slots, remotes.
-- Location: ServerScriptService > NitroStrike > MatchService (Script)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")

local NS = ReplicatedStorage:WaitForChild("NitroStrike")
local Config = require(NS.Config)
local Remotes = NS.Remotes
local Match = require(script.Parent.Match)

workspace.Gravity = Config.Gravity
Players.CharacterAutoLoads = false

local store
do
	local ok, res = pcall(function()
		return DataStoreService:GetDataStore("NitroStrike_Profiles_v1")
	end)
	if ok then
		store = res
	end
end

local Service = {}
Service.Matches = {}
Service.Slots = {}
Service.Queue = {}
Service.Profiles = {}
Service.CanSave = {}

-- PLAYER DATA -----------------------------------------------------------------------
local function defaultProfile()
	return {
		Loadout = table.clone(Config.DefaultLoadout),
		Binds = table.clone(Config.DefaultBinds),
		Wins = 0,
		Matches = 0,
		Goals = 0,
	}
end

local function publish(player: Player, prof)
	player:SetAttribute("Paint", prof.Loadout.Paint)
	player:SetAttribute("Rim", prof.Loadout.Rim)
	player:SetAttribute("Boost", prof.Loadout.Boost)
	player:SetAttribute("Binds", HttpService:JSONEncode(prof.Binds))
	player:SetAttribute("Wins", prof.Wins)
	player:SetAttribute("Matches", prof.Matches)
	player:SetAttribute("Goals", prof.Goals)
end

local function load(player: Player)
	local prof = defaultProfile()
	local canSave = store ~= nil
	if store then
		local ok, data = pcall(function()
			return store:GetAsync("u_" .. player.UserId)
		end)
		if not ok then
			warn("[NitroStrike] profile load failed, progress will not save this session:", data)
			canSave = false
		end
		if ok and type(data) == "table" then
			for k, v in data do
				if type(prof[k]) == "table" and type(v) == "table" then
					for k2, v2 in v do
						prof[k][k2] = v2
					end
				elseif prof[k] ~= nil then
					prof[k] = v
				end
			end
		end
	end
	if not player.Parent then
		return
	end
	Service.Profiles[player] = prof
	Service.CanSave[player] = canSave
	publish(player, prof)
	player:SetAttribute("ProfileLoaded", true)
end

local MAX_SAVE_ATTEMPTS = 3

local function save(player: Player)
	local prof = Service.Profiles[player]
	if not prof or not store or not Service.CanSave[player] then
		return
	end
	local userId = player.UserId
	for attempt = 1, MAX_SAVE_ATTEMPTS do
		local ok, err = pcall(function()
			store:UpdateAsync("u_" .. userId, function()
				return prof, { userId }
			end)
		end)
		if ok then
			return
		end
		warn(string.format("[NitroStrike] save failed for %d (attempt %d/%d): %s", userId, attempt, MAX_SAVE_ATTEMPTS, tostring(err)))
		if attempt < MAX_SAVE_ATTEMPTS then
			task.wait(2 ^ attempt)
		end
	end
end

function Service:RecordResult(player: Player, won: boolean, goals: number)
	local prof = self.Profiles[player]
	if not prof then
		return
	end
	prof.Matches += 1
	prof.Goals += goals
	if won then
		prof.Wins += 1
	end
	publish(player, prof)
	task.spawn(save, player)
end

-- MATCHES ----------------------------------------------------------------------------
local function freeSlot(): number?
	for i = 1, Config.Match.MaxArenas do
		if not Service.Slots[i] then
			return i
		end
	end
	return nil
end

local function participantFor(player: Player, team: string)
	local prof = Service.Profiles[player] or defaultProfile()
	return { Player = player, Team = team, Name = player.DisplayName, Loadout = prof.Loadout }
end

local BOT_NAMES = { "Vortex", "Nova", "Blitz", "Comet", "Rogue", "Apex", "Turbo", "Pulse" }

function Service:StartMatch(participants, mode: string)
	local slot = freeSlot()
	if not slot then
		return nil
	end
	local m
	local ok, err = pcall(function()
		m = Match.new(self, slot, participants, mode)
	end)
	if not ok then
		warn("[NitroStrike] match failed to start:", err)
		return nil
	end
	self.Slots[slot] = m
	self.Matches[m] = true
	return m
end

function Service:ReleaseMatch(m)
	self.Matches[m] = nil
	if self.Slots[m.Slot] == m then
		self.Slots[m.Slot] = nil
	end
end

function Service:FindMatch(player: Player)
	for m in self.Matches do
		if m.State == "Ended" then
			continue -- results screen; the player is free to queue again
		end
		for _, p in m.Participants do
			if p.Player == player and not p.Left then
				return m
			end
		end
	end
	return nil
end

local function removeFromQueue(player: Player)
	for i, q in Service.Queue do
		if q == player then
			table.remove(Service.Queue, i)
			break
		end
	end
	player:SetAttribute("Queued", false)
end

local function tryQueue()
	while #Service.Queue >= 2 do
		local a = table.remove(Service.Queue, 1)
		local b = table.remove(Service.Queue, 1)
		a:SetAttribute("Queued", false)
		b:SetAttribute("Queued", false)
		if a.Parent and b.Parent then
			local m = Service:StartMatch({ participantFor(a, "Blue"), participantFor(b, "Orange") }, "Online")
			if not m then
				Remotes.MatchEvent:FireClient(a, { Type = "Error", Text = "All arenas are busy, try again shortly." })
				Remotes.MatchEvent:FireClient(b, { Type = "Error", Text = "All arenas are busy, try again shortly." })
			end
		else
			if a.Parent then
				table.insert(Service.Queue, 1, a)
				a:SetAttribute("Queued", true)
			end
			if b.Parent then
				table.insert(Service.Queue, 1, b)
				b:SetAttribute("Queued", true)
			end
			break
		end
	end
end

Remotes.RequestPlay.OnServerInvoke = function(player: Player, mode, difficulty)
	if Service:FindMatch(player) then
		return false, "Already in a match"
	end
	if mode == "Bot" then
		removeFromQueue(player)
		local skill = ({ Rookie = 0.35, Pro = 0.7, AllStar = 0.95 })[difficulty] or 0.7
		local botLoadout = { Paint = math.random(1, #Config.Paints), Rim = math.random(1, #Config.Rims), Boost = 1 }
		local bot = { IsBot = true, Team = "Orange", Name = BOT_NAMES[math.random(1, #BOT_NAMES)] .. " (Bot)", Loadout = botLoadout, Skill = skill }
		local m = Service:StartMatch({ participantFor(player, "Blue"), bot }, "Bot")
		if not m then
			return false, "All arenas are busy, try again shortly."
		end
		return true, "Started"
	elseif mode == "Online" then
		if not table.find(Service.Queue, player) then
			table.insert(Service.Queue, player)
			player:SetAttribute("Queued", true)
		end
		tryQueue()
		return true, "Queued"
	end
	return false, "Unknown mode"
end

Remotes.CancelQueue.OnServerEvent:Connect(function(player)
	removeFromQueue(player)
end)

Remotes.LeaveMatch.OnServerEvent:Connect(function(player)
	local m = Service:FindMatch(player)
	if m then
		m:RemovePlayer(player, true)
	end
end)

Remotes.SetLoadout.OnServerEvent:Connect(function(player, loadout)
	local prof = Service.Profiles[player]
	if not prof or type(loadout) ~= "table" then
		return
	end
	local function pick(v, list, cur)
		v = tonumber(v)
		if v and list[v] then
			return math.floor(v)
		end
		return cur
	end
	prof.Loadout.Paint = pick(loadout.Paint, Config.Paints, prof.Loadout.Paint)
	prof.Loadout.Rim = pick(loadout.Rim, Config.Rims, prof.Loadout.Rim)
	prof.Loadout.Boost = pick(loadout.Boost, Config.Boosts, prof.Loadout.Boost)
	publish(player, prof)
	task.delay(2, save, player)
end)

Remotes.SetBinds.OnServerEvent:Connect(function(player, binds)
	local prof = Service.Profiles[player]
	if not prof or type(binds) ~= "table" then
		return
	end
	for _, action in Config.BindOrder do
		local key = binds[action]
		if type(key) == "string" and #key < 32 and Enum.KeyCode:FromName(key) then
			prof.Binds[action] = key
		end
	end
	publish(player, prof)
	task.delay(2, save, player)
end)

-- the owning client reports facing + boost so every client can draw flames / turn the car
local CAR_STATE_BURST = 10
local CAR_STATE_REFILL = 20
local lastCarState = {}

local function allowCarState(player: Player): boolean
	local now = os.clock()
	local bucket = lastCarState[player]
	if not bucket then
		bucket = { Tokens = CAR_STATE_BURST, Time = now }
		lastCarState[player] = bucket
	end
	bucket.Tokens = math.min(CAR_STATE_BURST, bucket.Tokens + (now - bucket.Time) * CAR_STATE_REFILL)
	bucket.Time = now
	if bucket.Tokens < 1 then
		return false
	end
	bucket.Tokens -= 1
	return true
end

Remotes.CarState.OnServerEvent:Connect(function(player, facing, boosting)
	if not allowCarState(player) then
		return
	end
	local m = Service:FindMatch(player)
	if not m then
		return
	end
	local car = m.Folder.Cars:FindFirstChild(tostring(player.UserId))
	if not car then
		return
	end
	if facing == 1 or facing == -1 then
		car:SetAttribute("Facing", facing)
	end
	car:SetAttribute("Boosting", boosting == true)
end)

Players.PlayerAdded:Connect(load)
for _, p in Players:GetPlayers() do
	task.spawn(load, p)
end

Players.PlayerRemoving:Connect(function(player)
	lastCarState[player] = nil
	removeFromQueue(player)
	local m = Service:FindMatch(player)
	if m then
		m:RemovePlayer(player, false)
	end
	save(player)
	Service.Profiles[player] = nil
	Service.CanSave[player] = nil
end)

game:BindToClose(function()
	local pending = 0
	for _, p in Players:GetPlayers() do
		pending += 1
		task.spawn(function()
			save(p)
			pending -= 1
		end)
	end
	while pending > 0 do
		task.wait()
	end
end)

-- showroom arena (menu background) at slot 0
do
	local show = ServerStorage.NitroStrike.ArenaTemplate:Clone()
	show.Name = "ShowroomArena"
	show:PivotTo(CFrame.new())
	show.Parent = workspace
end
