--[[
	The waiting area. One queue pad per building in front of a row of broken
	elevator doors. Stand on a pad to join that team (up to 4); a countdown starts
	with the first player and the team is sent in when it hits zero.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage.Shared.Config)
local Builder = require(script.Parent.Builder)
local Props = require(script.Parent.Props)

local Lobby = {}

local V = Vector3.new
local C = Color3.fromRGB
local M = Enum.Material

local pads = {}
local folder

local function stars(n)
	return string.rep("★", n) .. string.rep("☆", 5 - n)
end

function Lobby.spawnCF()
	return CFrame.lookAt(V(math.random(-8, 8), 4, 30 + math.random(-4, 4)), V(0, 4, -40))
end

function Lobby.build()
	folder = Instance.new("Folder")
	folder.Name = "Lobby"
	folder.Parent = workspace
	local rng = Random.new(42)
	local th = { bedding = C(180, 180, 180), sofa = C(70, 60, 80) }

	local wall = { color = C(74, 72, 70), material = M.Concrete }
	local H = 26
	Builder.box(folder, V(-71, -1, -51), V(71, 0, 51), { color = C(96, 92, 86), material = M.Marble })
	Builder.box(folder, V(-71, H, -51), V(71, H + 1, 51), { color = C(60, 58, 56), material = M.Concrete })
	Builder.wallX(folder, -71, 71, -52, -51, -1, H + 1, {}, wall)
	Builder.wallX(folder, -71, 71, 51, 52, -1, H + 1, {}, wall)
	Builder.wallZ(folder, -51, 51, -72, -71, -1, H + 1, {}, wall)
	Builder.wallZ(folder, -51, 51, 71, 72, -1, H + 1, {}, wall)
	Builder.wallX(folder, -71, 71, -51, -50.8, 0, 4, {}, { color = C(50, 46, 44), material = M.Wood })

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Anchored = true
	spawn.Size = V(10, 1, 10)
	spawn.CFrame = CFrame.lookAt(V(0, -0.45, 30), V(0, -0.45, 0))
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = folder

	-- Title
	local title = Builder.box(folder, V(-40, 17, -50.9), V(40, 24, -50.7), { color = C(20, 10, 10) })
	Builder.label(title, Enum.NormalId.Back, Config.GameName, { color = C(255, 40, 40), font = Enum.Font.Creepster, brightness = 3, lightInfluence = 0, pps = 20 })
	local glow = Builder.box(folder, V(-30, 16.6, -50.6), V(30, 16.9, -50.5), { color = C(255, 40, 40), material = M.Neon, canCollide = false })
	Builder.light(glow, C(255, 40, 40), 30, 1.5)
	CollectionService:AddTag(glow, "Flicker")

	-- Queue pads
	for i, b in Config.Buildings do
		local x = -48 + (i - 1) * 24
		-- broken elevator door on the wall
		Builder.box(folder, V(x - 4.4, 0, -50.8), V(x - 3.8, 10.6, -50.3), { color = C(90, 92, 96), material = M.Metal })
		Builder.box(folder, V(x + 3.8, 0, -50.8), V(x + 4.4, 10.6, -50.3), { color = C(90, 92, 96), material = M.Metal })
		Builder.box(folder, V(x - 4.4, 10, -50.8), V(x + 4.4, 10.6, -50.3), { color = C(90, 92, 96), material = M.Metal })
		Builder.box(folder, V(x - 3.8, 0, -50.9), V(x + 3.8, 10, -50.8), { color = C(5, 5, 6) })
		Builder.part(folder, CFrame.new(x - 2.4, 5, -50.6) * CFrame.Angles(0, 0, math.rad(-3)), V(3, 10, 0.3), { color = C(150, 150, 146), material = M.Metal })
		Builder.part(folder, CFrame.new(x + 2.4, 5, -50.6) * CFrame.Angles(0, 0, math.rad(2)), V(3, 10, 0.3), { color = C(150, 150, 146), material = M.Metal })
		local sign = Builder.box(folder, V(x - 9, 11.2, -50.8), V(x + 9, 15.8, -50.6), { color = C(18, 16, 15) })
		Builder.label(sign, Enum.NormalId.Back, string.format("<b>%s</b>\n%s  %s", b.name:upper(), stars(b.stars), b.difficulty), {
			color = b.padColor,
			brightness = 2,
			lightInfluence = 0,
			pps = 25,
		})
		local signLight = Builder.box(folder, V(x - 8, 15.9, -50.6), V(x + 8, 16.1, -50.4), { color = b.padColor, material = M.Neon, canCollide = false })
		Builder.light(signLight, b.padColor, 16, 0.8)

		local pad = Builder.box(folder, V(x - 6, 0, -44), V(x + 6, 0.2, -32), { color = b.padColor, material = M.Neon, transparency = 0.55, canCollide = false })
		Builder.box(folder, V(x - 5.4, 0, -43.4), V(x + 5.4, 0.22, -32.6), { color = C(20, 20, 22), canCollide = false })
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromScale(10, 3.6)
		bb.StudsOffsetWorldSpace = V(0, 5.5, 0)
		bb.MaxDistance = 90
		bb.LightInfluence = 0
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextStrokeTransparency = 0.3
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.RichText = true
		label.Parent = bb
		bb.Parent = pad

		local info = string.format("%d floors · %s", b.floors, b.respawn and "respawns" or "one life")
		table.insert(pads, {
			cfg = b,
			center = V(x, 0, -38),
			label = label,
			info = info,
			deadline = nil,
		})
	end

	-- How to play board on the east wall
	local board = Builder.box(folder, V(70.6, 4, -24), V(70.9, 20, 24), { color = C(24, 30, 26) })
	Builder.label(board, Enum.NormalId.Left, table.concat({
		"<b>HOW TO ESCAPE</b>",
		"",
		"1. Stand on a pad to join a team (up to 4).",
		"2. Solve each floor's puzzle to find the CROWBAR.",
		"3. Pry open the OUT OF ORDER shaft door. Climb the LADDERS.",
		"4. Hear BREATHING? Jump off the ladder into a green VENT!",
		"5. At the top, step onto the ledge and walk out the door.",
		"",
		"The CALL BUTTON works once per floor.",
		"Elevator music = free ride up.",
		"Deep breathing = the EVIL ELEVATOR. RUN!",
	}, "\n"), { font = Enum.Font.GothamMedium, color = C(230, 235, 225), pps = 20, stroke = 1 })

	-- Waiting-room clutter
	for _, z in { 4, 12, 20 } do
		for _, x in { -36, -12, 12, 36 } do
			Props.bench(folder, CFrame.new(x, 0, z), th, rng)
		end
	end
	Props.vending(folder, CFrame.new(-66, 0, 10) * CFrame.Angles(0, math.rad(-90), 0), th, rng)
	Props.vending(folder, CFrame.new(-66, 0, 16) * CFrame.Angles(0, math.rad(-90), 0), th, rng)
	Props.reception(folder, CFrame.new(-50, 0, 42) * CFrame.Angles(0, math.pi, 0), th, rng)
	for _, p in { { -66, -20 }, { 66, 40 }, { -66, 46 }, { 60, -46 } } do
		Props.plant(folder, CFrame.new(p[1], 0, p[2]), th, rng)
	end
	Props.rubble(folder, CFrame.new(54, 0, 30), th, rng, 1.4)
	Props.rubble(folder, CFrame.new(-56, 0, -20), th, rng, 1)
	for _ = 1, 4 do
		Props.puddle(folder, V(rng:NextNumber(-60, 60), 0, rng:NextNumber(-25, 45)), rng)
	end
	for _ = 1, 3 do
		Props.hangingPanel(folder, CFrame.new(rng:NextNumber(-55, 55), H, rng:NextNumber(-20, 40)), rng)
	end
	for _ = 1, 12 do
		Props.crack(folder, CFrame.new(rng:NextNumber(-68, 68), rng:NextNumber(6, 20), 50.98), rng)
	end
	Props.graffiti(folder, CFrame.new(0, 7, 50.9), "THE ELEVATORS ARE HUNGRY", 22, 4)

	-- Lights
	for x = -56, 56, 28 do
		for _, z in { -30, 0, 30 } do
			local p = Builder.part(folder, CFrame.new(x, H - 0.3, z), V(6, 0.3, 1.6), { color = C(255, 220, 180), material = M.Neon, canCollide = false, shadow = false })
			Builder.light(p, C(255, 210, 170), 30, 1)
			if rng:NextNumber() < 0.35 then
				CollectionService:AddTag(p, "Flicker")
			end
		end
	end
end

-- standing on a building's queue pad (for PLAY AGAIN)
function Lobby.padCF(buildingId)
	for _, pad in pads do
		if pad.cfg.id == buildingId then
			local p = pad.center + V(math.random(-3, 3), 4, math.random(-3, 3))
			return CFrame.lookAt(p, p + V(0, 0, -1))
		end
	end
	return nil
end

local function inPad(pad, root)
	local d = root.Position - pad.center
	return math.abs(d.X) < 6 and math.abs(d.Z) < 6 and d.Y < 10 and d.Y > -2
end

local function isLoaded(player)
	local ok, connected = pcall(function()
		return player.Presence == Enum.PlayerPresence.Connected
	end)
	return (not ok) or connected
end

function Lobby.start(RunManager)
	task.spawn(function()
		while true do
			local now = os.clock()
			local taken = {}
			for _, pad in pads do
				local inside = {}
				for _, p in Players:GetPlayers() do
					local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
					local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
					if root and hum and hum.Health > 0 and not RunManager.runOf[p] and not taken[p] and isLoaded(p) and inPad(pad, root) then
						if #inside < Config.MaxTeam then
							table.insert(inside, p)
							taken[p] = true
						end
					end
				end
				if #inside > 0 then
					pad.deadline = pad.deadline or (now + Config.QueueCountdown)
					if #inside >= Config.MaxTeam then
						pad.deadline = math.min(pad.deadline, now + Config.FullTeamCountdown)
					end
					local left = math.max(0, math.ceil(pad.deadline - now))
					pad.label.Text = string.format("%d/%d players\n<font color='#ffd24a'>Starting in %d</font>\n<font color='#bbbbbb'>%s</font>", #inside, Config.MaxTeam, left, pad.info)
					if now >= pad.deadline then
						pad.deadline = nil
						pad.label.Text = "Going up..."
						task.spawn(RunManager.start, pad.cfg, inside)
					end
				else
					pad.deadline = nil
					pad.label.Text = string.format("Step in to join  0/%d\n<font color='#bbbbbb'>%s</font>", Config.MaxTeam, pad.info)
				end
			end
			task.wait(0.25)
		end
	end)
end

return Lobby
