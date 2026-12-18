-- Broken Elevator: server entry point.
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(script.Parent.Remotes)
local RunManager = require(script.Parent.RunManager)
local Lobby = require(script.Parent.Lobby)
local Elevator = require(script.Parent.Elevator)
local Shaft = require(script.Parent.Shaft)

Players.RespawnTime = Config.RespawnTime

-- The Baseplate template's own spawn and floor would compete with the lobby.
for _, d in workspace:GetChildren() do
	if d:IsA("SpawnLocation") or (d.Name == "Baseplate" and d:IsA("BasePart")) then
		d:Destroy()
	end
end

-- Night-time, foggy, no atmosphere (fog is set per zone on the client).
for _, d in Lighting:GetChildren() do
	if d:IsA("Atmosphere") or d:IsA("Clouds") or d:IsA("SunRaysEffect") then
		d:Destroy()
	end
end
Lighting.ClockTime = 0
Lighting.Brightness = 1
Lighting.Ambient = Color3.fromRGB(50, 44, 44)
Lighting.OutdoorAmbient = Color3.fromRGB(30, 30, 36)
Lighting.EnvironmentDiffuseScale = 0
Lighting.EnvironmentSpecularScale = 0
Lighting.FogColor = Color3.fromRGB(20, 16, 16)
Lighting.FogStart = 30
Lighting.FogEnd = 300

Lobby.build()
RunManager.init(Lobby.spawnCF, Lobby.padCF)
Lobby.start(RunManager)

-- Studio test hooks: ServerStorage.DevCommand:Invoke("start", "Hotel") etc.
local dev = Instance.new("BindableFunction")
dev.Name = "DevCommand"
dev.OnInvoke = function(cmd, a, b)
	local player = Players:GetPlayers()[1]
	if cmd == "start" then
		local cfg = Config.ById[a or "Hotel"]
		task.spawn(RunManager.start, cfg, Players:GetPlayers())
		return "starting " .. cfg.id
	end
	local run = player and RunManager.runOf[player]
	if not run then
		return "no run"
	end
	local st = run.players[player]
	local floor = run:floorAt(st.floor)
	if cmd == "state" then
		local pz = floor.puzzle
		return {
			building = run.cfg.id,
			floor = st.floor,
			alive = st.alive,
			escaped = st.escaped,
			puzzle = pz and pz.type,
			locked = pz and pz.lockedRoom.kind,
			code = pz and pz.code,
			npcs = floor.npcs and #floor.npcs,
			origin = run.origin,
		}
	elseif cmd == "call" then
		run.forceKind = a
		local ok, kind, slot = Elevator.call(floor, false)
		return { ok, kind, slot }
	elseif cmd == "crowbar" then
		floor.puzzle.doorOpen = true
		floor.puzzle.hasCrowbar = true
		run:refreshHud()
		return "crowbar given"
	elseif cmd == "openshaft" then
		local seg = run.segments[st.floor + 1]
		floor.puzzle.hasCrowbar = true
		local door = floor.shaftDoors[floor.departureCol]
		door.opened = true
		for _, p in door.tape do
			p:Destroy()
		end
		Shaft.slideDoor(door, true, 1)
		Shaft.start(seg)
		return "shaft open"
	elseif cmd == "tp" then
		local pos = floor.w(a or 0, 3.5, b or 0)
		player.Character:PivotTo(CFrame.new(pos))
		return pos
	elseif cmd == "tpshaft" then
		local seg = run.segments[st.floor + 1]
		player.Character:PivotTo(CFrame.new(seg.origin + Vector3.new(a or -3, 3.5, b or 0)))
		return seg.origin
	elseif cmd == "kill" then
		run:killPlayer(player, a or "elevator")
		return "killed"
	elseif cmd == "escape" then
		run:setFloor(player, run.cfg.floors)
		return string.format("escaped; call button %d won, %d lost", run.gambles.won, run.gambles.lost)
	end
	return "unknown command"
end
dev.Parent = ServerStorage

print("[BrokenElevator] server ready")
