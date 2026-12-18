--[[
	A "run" is one team inside one freshly generated building. Each run gets its
	own copy of the building far away from the lobby, so several teams can play at
	once on one server.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(script.Parent.Remotes)
local FloorGen = require(script.Parent.FloorGen)
local Shaft = require(script.Parent.Shaft)
local Elevator = require(script.Parent.Elevator)
local Puzzles = require(script.Parent.Puzzles)
local NPC = require(script.Parent.NPC)
local Builder = require(script.Parent.Builder)
local Audio = require(ReplicatedStorage.Shared.Audio)

local C = Color3.fromRGB

local RunManager = {
	runs = {},
	runOf = {},
	-- players knocked OUT of a run, watching their team: player -> run
	spectators = {},
	-- players who pressed PLAY AGAIN on the results screen: player -> building id
	playAgain = {},
}

local lobbySpawn: () -> CFrame = function()
	return CFrame.new(0, 5, 30)
end
local padSpawn: (string) -> CFrame? = function()
	return nil
end
local usedSlots = {}

local Run = {}
Run.__index = Run

---------------------------------------------------------------- helpers

function Run:floorAt(index)
	if index >= self.cfg.floors then
		return self.roof
	end
	return self.floors[index + 1]
end

function Run:isMember(player)
	local st = self.players[player]
	return st ~= nil and st.alive and not st.escaped and not self.ended
end

function Run:notify(player, text, color)
	Remotes.Notify:FireClient(player, text, color)
end

function Run:notifyAll(text, color)
	for p in self.players do
		if RunManager.runOf[p] == self then
			Remotes.Notify:FireClient(p, text, color)
		end
	end
end

function Run:notifyFloor(floor, text, color)
	for p, st in self.players do
		if st.floor == floor.index and RunManager.runOf[p] == self then
			Remotes.Notify:FireClient(p, text, color)
		end
	end
end

function Run:zoneFor()
	local th = self.cfg.theme
	return { zone = "building", name = self.cfg.name, fog = th.fog, ambient = th.ambient, light = th.light }
end

function Run:hudFor(player)
	local st = self.players[player]
	local cfg = self.cfg
	local team = {}
	for p, s in self.players do
		local status = s.escaped and "ESCAPED" or (s.out and "EATEN") or (not s.alive and "eaten...") or ("Floor " .. (s.floor + 1))
		-- floor is 1-based and floors + 1 is the roof; state drives the climb tracker
		local state = s.escaped and "escaped" or (s.out and "out") or (not s.alive and "dead") or "alive"
		table.insert(team, {
			name = p.DisplayName,
			status = status,
			userId = p.UserId,
			floor = s.escaped and cfg.floors + 1 or math.min(s.floor + 1, cfg.floors + 1),
			state = state,
		})
	end
	local data = {
		building = cfg.name,
		difficulty = cfg.difficulty,
		stars = cfg.stars,
		floor = math.min(st.floor + 1, cfg.floors),
		floors = cfg.floors,
		team = team,
	}
	if st.escaped then
		data.objective = "You escaped! Waiting for your team..."
	elseif not st.alive then
		data.objective = cfg.respawn and "Respawning..." or "You're OUT. Watch your team climb!"
	else
		local floor = self:floorAt(st.floor)
		data.objective = Puzzles.objective(floor)
		data.callHint = (not floor.callUsed) and "Or gamble on the CALL BUTTON (one try per floor)" or nil
		local pz = floor.puzzle
		if pz then
			data.code = pz.type == "code" and Puzzles.codeDisplay(pz) or nil
			data.fuses = pz.type == "fuses" and (pz.fusesFound .. "/" .. pz.fusesNeeded) or nil
			if pz.type == "key" then
				data.key = pz.hasKey == true -- (`and pz.hasKey or nil` turned false into nil)
			end
			data.crowbar = pz.hasCrowbar
		end
	end
	return data
end

-- teammates still climbing, for spectators to watch
function Run:spectateTargets()
	local ids = {}
	for p, s in self.players do
		if p.Parent and not s.out and not s.escaped then
			table.insert(ids, p.UserId)
		end
	end
	return ids
end

function Run:sendSpectate(player)
	Remotes.Hud:FireClient(player, self:hudFor(player))
	Remotes.Spectate:FireClient(player, "targets", self:spectateTargets(), self:zoneFor())
end

function Run:refreshHud()
	for p in self.players do
		if RunManager.runOf[p] == self then
			Remotes.Hud:FireClient(p, self:hudFor(p))
		elseif RunManager.spectators[p] == self and p.Parent then
			self:sendSpectate(p)
		end
	end
end

function RunManager.stopSpectating(player)
	if RunManager.spectators[player] then
		RunManager.spectators[player] = nil
		Remotes.Spectate:FireClient(player, "stop")
		Remotes.Hud:FireClient(player, nil)
	end
end

function Run:updateActivation()
	local counts = {}
	for p, st in self.players do
		if not st.out and not st.escaped and RunManager.runOf[p] == self then
			counts[st.floor] = (counts[st.floor] or 0) + 1
		end
	end
	for _, floor in self.floors do
		if (counts[floor.index] or 0) > 0 and not self.ended then
			NPC.activate(floor, Elevator)
		else
			NPC.deactivate(floor)
		end
	end
end

---------------------------------------------------------------- players

function Run:hookCharacter(player, char)
	local hum = char:WaitForChild("Humanoid", 5)
	if not hum then
		return
	end
	hum.Died:Connect(function()
		self:onDied(player)
	end)
end

function Run:killPlayer(player, cause)
	local st = self.players[player]
	if not st or not st.alive or st.dying or st.escaped then
		return
	end
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	st.dying = true
	hum.WalkSpeed = 0
	hum.JumpHeight = 0
	hum.JumpPower = 0
	Remotes.Jumpscare:FireClient(player, cause)
	task.delay(1.3, function()
		if hum.Parent and hum.Health > 0 then
			hum.Health = 0
		end
	end)
end

function Run:onDied(player)
	local st = self.players[player]
	if not st or not st.alive then
		return
	end
	st.alive = false
	st.dying = false
	st.deaths = (st.deaths or 0) + 1
	local name = player.DisplayName
	if self.cfg.respawn then
		self:notifyAll(name .. " got eaten! They'll be back in a moment.", C(255, 90, 90))
	else
		st.out = true
		self:notifyAll(name .. " got eaten and is OUT!", C(255, 60, 60))
		RunManager.runOf[player] = nil
		RunManager.spectators[player] = self -- they respawn in the lobby, watching
	end
	self:updateActivation()
	self:refreshHud()
	self:checkEnd()
end

function Run:onCharacterAdded(player, char)
	local st = self.players[player]
	if not st or st.out or st.escaped then
		return
	end
	local root = char:WaitForChild("HumanoidRootPart", 5)
	if not root then
		return
	end
	task.wait()
	char:PivotTo(self:floorAt(st.floor).spawnCF)
	st.alive = true
	st.dying = false
	self:hookCharacter(player, char)
	Remotes.Zone:FireClient(player, self:zoneFor())
	self:refreshHud()
end

function Run:setFloor(player, index)
	local st = self.players[player]
	if not st or st.floor == index then
		return
	end
	st.floor = index
	if index >= self.cfg.floors then
		st.escaped = true
		st.escapeTime = self.startTime and (os.clock() - self.startTime) or nil
		Remotes.Escaped:FireClient(player)
		self:notifyAll(player.DisplayName .. " ESCAPED to the roof!", C(120, 255, 140))
		self:checkEnd()
	else
		self:notify(player, "Floor " .. (index + 1) .. " of " .. self.cfg.floors, C(220, 220, 255))
	end
	self:updateActivation()
	self:refreshHud()
end

function Run:ridePlayers(floor, slotName, riders)
	local nextIndex = floor.index + 1
	-- the ride screen: floor numbers are 1-based, and floors + 1 is the roof
	for _, p in riders do
		Remotes.Ride:FireClient(p, "start", floor.index + 1, nextIndex + 1, self.cfg.floors)
	end
	task.wait(2.6)
	if nextIndex >= self.cfg.floors then
		for i, p in riders do
			if p.Character then
				p.Character:PivotTo(self.roof.spawnCF * CFrame.new((i - 1) * 3 - 4, 0, 0))
			end
			self:setFloor(p, nextIndex)
			Remotes.Ride:FireClient(p, "done")
		end
	else
		task.spawn(Elevator.arrive, self:floorAt(nextIndex), slotName, riders)
		task.wait(0.3)
		for _, p in riders do
			Remotes.Ride:FireClient(p, "done")
		end
	end
end

function Run:eatNpc(npc, mouth)
	NPC.eat(npc, mouth)
end

function Run:sendToLobby(player)
	if player.Character then
		local again = RunManager.playAgain[player]
		RunManager.playAgain[player] = nil
		player.Character:PivotTo(again and padSpawn(again) or lobbySpawn())
	end
	Remotes.Zone:FireClient(player, { zone = "lobby" })
	Remotes.Hud:FireClient(player, nil)
end

function Run:removePlayer(player)
	self.players[player] = nil
	if RunManager.runOf[player] == self then
		RunManager.runOf[player] = nil
	end
	self:updateActivation()
	self:refreshHud()
	self:checkEnd()
end

function Run:checkEnd()
	if self.ended then
		return
	end
	for _, st in self.players do
		if not st.out and not st.escaped then
			return
		end
	end
	self:finish()
end

function Run:finish()
	if self.ended then
		return
	end
	self.ended = true
	local cfg = self.cfg
	local results = {
		building = cfg.name,
		id = cfg.id,
		stars = cfg.stars,
		floors = cfg.floors,
		respawn = cfg.respawn,
		time = self.startTime and (os.clock() - self.startTime) or 0,
		gambles = self.gambles,
		players = {},
	}
	for p, st in self.players do
		table.insert(results.players, {
			name = p.DisplayName,
			userId = p.UserId,
			escaped = st.escaped,
			floor = math.min(st.floor + 1, cfg.floors),
			deaths = st.deaths or 0,
			escapeTime = st.escapeTime,
		})
	end
	for p in self.players do
		if p.Parent then
			Remotes.RunEnd:FireClient(p, results)
		end
		if RunManager.spectators[p] == self then
			RunManager.stopSpectating(p)
		end
	end
	for _, seg in self.segments or {} do
		seg.active = false
	end
	for _, floor in self.floors do
		NPC.deactivate(floor)
	end
	task.wait(6)
	for p in self.players do
		if p.Parent and RunManager.runOf[p] == self then
			RunManager.runOf[p] = nil
			self:sendToLobby(p)
		end
	end
	self.folder:Destroy()
	usedSlots[self.slot] = nil
	local i = table.find(RunManager.runs, self)
	if i then
		table.remove(RunManager.runs, i)
	end
end

---------------------------------------------------------------- setup

local function hookCallButton(run, floor)
	floor.callPrompt.Triggered:Connect(function(player)
		local st = run.players[player]
		if not run:isMember(player) or st.floor ~= floor.index then
			return
		end
		if floor.callUsed then
			run:notify(player, "The call button is broken. Find the crowbar!", C(255, 180, 80))
			return
		end
		if floor.elev.busy then
			run:notify(player, "An elevator is already coming... LISTEN!", C(255, 180, 80))
			return
		end
		local ok, kind = Elevator.call(floor, false)
		if not ok then
			return
		end
		if kind == "scary" then
			run.gambles.lost += 1
		else
			run.gambles.won += 1
		end
		floor.callUsed = true
		floor.callPrompt.ActionText = "Broken"
		floor.callButton.Color = C(50, 40, 30)
		floor.callButton.Material = Enum.Material.SmoothPlastic
		Audio.oneShot3D(floor.callPanel, Config.Sounds.Spark, 1.5, 4)
		local pe = Instance.new("ParticleEmitter")
		pe.Color = ColorSequence.new(C(255, 200, 90))
		pe.LightEmission = 1
		pe.Size = NumberSequence.new(0.15, 0)
		pe.Lifetime = NumberRange.new(0.3, 0.6)
		pe.Speed = NumberRange.new(6, 10)
		pe.SpreadAngle = Vector2.new(70, 70)
		pe.Acceleration = Vector3.new(0, -30, 0)
		pe.Rate = 0
		pe.Parent = floor.callButton
		pe:Emit(30)
		run:notifyFloor(floor, player.DisplayName .. " pressed the call button... LISTEN! Music is safe. Breathing means RUN!", C(255, 220, 120))
		run:refreshHud()
	end)
end

function RunManager.start(cfg, players)
	local slot = 1
	while usedSlots[slot] do
		slot += 1
	end
	usedSlots[slot] = true

	local run = setmetatable({}, Run)
	run.cfg = cfg
	run.remotes = Remotes
	run.rng = Random.new()
	run.slot = slot
	run.origin = Vector3.new(4000 + slot * 400, 0, 0)
	run.players = {}
	run.ended = false
	run.gambles = { won = 0, lost = 0 } -- call button: free rides vs evil elevators
	for _, p in players do
		RunManager.stopSpectating(p)
		run.players[p] = { floor = 0, alive = true, out = false, escaped = false }
		RunManager.runOf[p] = run
		Remotes.Loading:FireClient(p, "start", cfg.id)
	end
	table.insert(RunManager.runs, run)
	local loadStart = os.clock()

	-- loading card progress: one step per floor, one per shaft, one for puzzles
	local steps, done = cfg.floors * 2 + 1, 0
	local function progress(label)
		done += 1
		for p in run.players do
			Remotes.Loading:FireClient(p, "progress", done / steps, label)
		end
	end

	run.folder = Instance.new("Folder")
	run.folder.Name = "Run" .. slot .. "_" .. cfg.id
	run.folder.Parent = workspace

	run.floors = {}
	for i = 0, cfg.floors - 1 do
		run.floors[i + 1] = FloorGen.build(run, i)
		progress(string.format("Building floor %d / %d", i + 1, cfg.floors))
		task.wait()
	end
	run.roof = FloorGen.buildRoof(run, cfg.floors)
	run.segments = {}
	for i = 0, cfg.floors - 1 do
		local lower = run.floors[i + 1]
		local upper = run:floorAt(i + 1)
		run.segments[i + 1] = Shaft.build(run, lower, upper)
		progress(string.format("Rigging the shaft %d / %d", i + 1, cfg.floors))
		task.wait()
	end
	for _, floor in run.floors do
		Puzzles.setup(floor)
		hookCallButton(run, floor)
	end
	progress("Hiding the crowbars...")

	local n = 0
	for p in run.players do
		if p.Parent and p.Character then
			n += 1
			p.Character:PivotTo(run.floors[1].spawnCF * CFrame.new((n - 1) * 3 - 4.5, 0, 0))
			task.spawn(run.hookCharacter, run, p, p.Character)
			Remotes.Zone:FireClient(p, run:zoneFor())
		end
	end
	-- keep the card up long enough to read, even when the build is quick
	task.wait(math.max(0.6, Config.LoadingCardMinTime - (os.clock() - loadStart)))
	for p in run.players do
		Remotes.Loading:FireClient(p, "done")
	end
	run.startTime = os.clock() -- the run clock starts when the loading card clears
	run:updateActivation()
	run:refreshHud()
	run:notifyAll("Find the CROWBAR to open the shaft... or risk the call button!", C(255, 220, 120))

	task.spawn(function()
		while not run.ended do
			for _, seg in run.segments do
				if seg.lower.shaftDoors[seg.col].opened then
					Shaft.checkExits(seg)
				end
			end
			task.wait(0.15)
		end
	end)
	return run
end

function RunManager.init(spawnFn, padFn)
	lobbySpawn = spawnFn
	padSpawn = padFn or padSpawn

	local function onCharacter(player, char)
		local run = RunManager.runOf[player]
		if run then
			run:onCharacterAdded(player, char)
		else
			Remotes.Zone:FireClient(player, { zone = "lobby" })
			local watching = RunManager.spectators[player]
			if watching and not watching.ended then
				watching:sendSpectate(player) -- knocked out: respawned in the lobby, now watching
			else
				Remotes.Hud:FireClient(player, nil)
			end
		end
	end
	local function onPlayer(player)
		player.CharacterAdded:Connect(function(char)
			onCharacter(player, char)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		local run = RunManager.runOf[player]
		if run then
			run:removePlayer(player)
		end
		RunManager.runOf[player] = nil
		RunManager.spectators[player] = nil
		RunManager.playAgain[player] = nil
	end)

	-- results screen: PLAY AGAIN puts you back on that building's queue pad
	Remotes.RunEnd.OnServerEvent:Connect(function(player, cmd, buildingId)
		if cmd ~= "again" or typeof(buildingId) ~= "string" or not Config.ById[buildingId] then
			return
		end
		local run = RunManager.runOf[player]
		if run and not run.ended then
			return -- still playing
		end
		RunManager.stopSpectating(player)
		if run then
			RunManager.playAgain[player] = buildingId -- moved to the pad when the run sends everyone back
		elseif player.Character then
			local cf = padSpawn(buildingId)
			if cf then
				player.Character:PivotTo(cf)
			end
		end
	end)

	Remotes.Spectate.OnServerEvent:Connect(function(player, cmd)
		if cmd == "stop" then
			RunManager.stopSpectating(player)
		end
	end)

	local lastSubmit = {}
	Remotes.SubmitCode.OnServerInvoke = function(player, floorIndex, code)
		if os.clock() - (lastSubmit[player] or 0) < 0.5 then
			return false
		end
		lastSubmit[player] = os.clock()
		local run = RunManager.runOf[player]
		if not run or typeof(floorIndex) ~= "number" or typeof(code) ~= "string" or #code > 8 then
			return false
		end
		local st = run.players[player]
		if not st or st.floor ~= floorIndex or not run:isMember(player) then
			return false
		end
		return Puzzles.submitCode(run:floorAt(floorIndex), player, code)
	end
end

return RunManager
