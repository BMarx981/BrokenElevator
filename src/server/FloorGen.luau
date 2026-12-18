--[[
	Builds one floor of a building (and the roof).

	Plan (studs, relative to the run origin and the floor's base height):
	  Hallway            x -60..60, z -10..10
	  South rooms (4)    x -60..-30 | -30..0 | 0..30 | 30..60, z -40..-11, doors on z=-10
	  North rooms (2)    x -60..-38 | 38..60, z 11..40, doors at x=+-49 on z=10
	  Elevator bank on the hallway's north wall (z=10):
	      shaft W  x=-24   car A x=-8   call panel x=0   car B x=8   shaft E x=24
	  Shaft columns: W x -30..-18, E x 18..30, z 11..22 (built by Shaft.luau).
	Even floors leave through shaft E, odd floors through shaft W; you arrive
	through the other one.
]]

local CollectionService = game:GetService("CollectionService")

local Builder = require(script.Parent.Builder)
local Props = require(script.Parent.Props)
local Rooms = require(script.Parent.Rooms)

local FloorGen = {}

local V = Vector3.new
local C = Color3.fromRGB
local M = Enum.Material

FloorGen.CAR_X = { A = -8, B = 8 }
FloorGen.SHAFT_X = { W = -24, E = 24 }
FloorGen.SHAFT_Z = 16.5 -- centre of a shaft column's interior (z 11..22)
FloorGen.CAR_Z = 16 -- centre of a car's interior (z 11.2..20.8)

local GRAFFITI = {
	"IT HEARS YOU",
	"LISTEN FOR\nTHE BREATHING",
	"DON'T GET IN\nIF IT GROWLS",
	"THE VENTS\nARE SAFE",
	"FIND THE\nCROWBAR",
	"RUN WHEN\nIT BREATHES",
	"NOT ALL\nELEVATORS\nARE ELEVATORS",
}

function FloorGen.departureCol(index)
	return index % 2 == 0 and "E" or "W"
end

function FloorGen.arrivalCol(index)
	return index % 2 == 0 and "W" or "E"
end

-- Sliding two-panel door in the hallway's north wall, centred on x = cx.
local function buildDoorPair(parent, w, cx, color, material, name)
	local closedL = CFrame.new(w(cx - 1.52, 4.5, 10.5))
	local closedR = CFrame.new(w(cx + 1.52, 4.5, 10.5))
	local style = { color = color, material = material }
	local l = Builder.part(parent, closedL, V(3.04, 9, 0.35), style)
	local r = Builder.part(parent, closedR, V(3.04, 9, 0.35), style)
	l.Name = name .. "_DoorL"
	r.Name = name .. "_DoorR"
	-- Frame on the hallway face.
	local trim = { color = C(90, 92, 96), material = M.Metal }
	Builder.box(parent, w(cx - 3.4, 0, 9.7), w(cx - 3, 9.6, 10), trim)
	Builder.box(parent, w(cx + 3, 0, 9.7), w(cx + 3.4, 9.6, 10), trim)
	Builder.box(parent, w(cx - 3.4, 9, 9.7), w(cx + 3.4, 9.6, 10), trim)
	return {
		l = l,
		r = r,
		closedL = closedL,
		closedR = closedR,
		openL = closedL * CFrame.new(-3, 0, 0),
		openR = closedR * CFrame.new(3, 0, 0),
		cx = cx,
	}
end

local function tape(parent, w, cx)
	local parts = {}
	for _, a in { 24, -24 } do
		local p = Builder.part(parent, CFrame.new(w(cx, 4.6, 10.15)) * CFrame.Angles(0, 0, math.rad(a)), V(7.4, 0.55, 0.06), {
			color = C(235, 200, 30),
			material = M.Fabric,
			canCollide = false,
		})
		Builder.label(p, Enum.NormalId.Front, "CAUTION  CAUTION  CAUTION", { color = C(20, 20, 20), font = Enum.Font.GothamBlack, stroke = 1, pps = 20 })
		table.insert(parts, p)
	end
	local sign = Builder.part(parent, CFrame.new(w(cx, 6.8, 10.12)), V(4.4, 1.4, 0.06), { color = C(240, 236, 220), canCollide = false })
	Builder.label(sign, Enum.NormalId.Front, "OUT OF ORDER", { color = C(170, 20, 20), font = Enum.Font.PermanentMarker, stroke = 1 })
	table.insert(parts, sign)
	return parts
end

local function addLight(parent, pos, th, rng, brokenChance)
	local roll = rng:NextNumber()
	if roll < brokenChance then
		-- Broken: dangles from one end, dark.
		local p = Builder.part(parent, CFrame.new(pos + V(0, -1.2, 0)) * CFrame.Angles(0, 0, math.rad(rng:NextNumber(25, 40))), V(5, 0.3, 1.4), {
			color = C(70, 70, 70),
			material = M.SmoothPlastic,
			canCollide = false,
		})
		return p
	end
	local p = Builder.part(parent, CFrame.new(pos), V(5, 0.3, 1.4), { color = th.light, material = M.Neon, canCollide = false, shadow = false })
	Builder.light(p, th.light, 22, 0.9)
	if roll < brokenChance + 0.3 then
		CollectionService:AddTag(p, "Flicker")
	end
	return p
end

local function hallX(rng, doors)
	-- Random x along the hallway that keeps clear of door openings.
	for _ = 1, 20 do
		local x = rng:NextNumber(-56, 56)
		local ok = true
		for _, d in doors do
			if math.abs(x - d) < 5 then
				ok = false
				break
			end
		end
		if ok then
			return x
		end
	end
	return 0
end

function FloorGen.build(run, index)
	local cfg = run.cfg
	local th = cfg.theme
	local rng = run.rng
	local O = run.origin
	local base = O.Y + index * cfg.climb
	local OFF = V(O.X, base, O.Z) -- wall helpers take floor-local coordinates
	local function w(x, y, z)
		return V(O.X + x, base + y, O.Z + z)
	end

	local folder = Instance.new("Folder")
	folder.Name = "Floor" .. (index + 1)
	folder.Parent = run.folder
	local shell = Instance.new("Folder")
	shell.Name = "Shell"
	shell.Parent = folder

	local floorStyle = { color = th.floor, material = th.floorMat }
	local ceilStyle = { color = th.ceiling, material = th.ceilingMat }
	local wallStyle = { color = th.wall, material = th.wallMat }
	local outerStyle = { color = th.wall, material = th.wallMat }
	local lowerStyle = { color = th.lower, material = th.lowerMat }
	local trimStyle = { color = th.trim, material = th.trimMat }
	local H = 14

	-- Slabs
	for _, r in {
		{ -61, -11, 61, 11 },
		{ -61, -41, 61, -11 },
		{ -61, 11, -37, 41 },
		{ 37, 11, 61, 41 },
	} do
		Builder.box(shell, w(r[1], -1, r[2]), w(r[3], 0, r[4]), floorStyle)
		Builder.box(shell, w(r[1], H, r[2]), w(r[3], H + 1, r[4]), ceilStyle)
	end

	local southDoors = { -45, -15, 15, 45 }
	local northDoors = { -49, -24, -8, 8, 24, 49 }

	-- Exterior walls with window openings.
	local winS, winN = {}, {}
	for _, x in southDoors do
		table.insert(winS, { x - 3, x + 3, 4, 9 })
	end
	table.insert(winN, { -52, -46, 4, 9 })
	table.insert(winN, { 46, 52, 4, 9 })
	Builder.wallX(shell, -61, 61, -41, -40, 0, H, winS, outerStyle, OFF)
	Builder.wallX(shell, -61, -37, 40, 41, 0, H, { winN[1] }, outerStyle, OFF)
	Builder.wallX(shell, 37, 61, 40, 41, 0, H, { winN[2] }, outerStyle, OFF)
	Builder.wallZ(shell, -41, 41, -61, -60, 0, H, { { -3, 3, 4, 9 } }, outerStyle, OFF)
	Builder.wallZ(shell, -41, 41, 60, 61, 0, H, { { -3, 3, 0, 9 } }, outerStyle, OFF)
	for _, x in southDoors do
		Props.boardedWindow(shell, CFrame.new(w(x, 6.5, -40.5)) * CFrame.Angles(0, math.pi, 0), rng)
	end
	Props.boardedWindow(shell, CFrame.new(w(-49, 6.5, 40.5)), rng)
	Props.boardedWindow(shell, CFrame.new(w(49, 6.5, 40.5)), rng)
	Props.boardedWindow(shell, CFrame.new(w(-60.5, 6.5, 0)) * CFrame.Angles(0, -math.pi / 2, 0), rng)

	-- Hallway walls
	local southHoles, northHoles = {}, {}
	for _, x in southDoors do
		table.insert(southHoles, { x - 3, x + 3, 0, 9 })
	end
	for _, x in northDoors do
		table.insert(northHoles, { x - 3, x + 3, 0, 9 })
	end
	Builder.wallX(shell, -60, 60, -11, -10, 0, H, southHoles, wallStyle, OFF)
	Builder.wallX(shell, -60, 60, 10, 11, 0, H, northHoles, wallStyle, OFF)
	-- Wainscot + rail on the hallway faces
	Builder.wallX(shell, -60, 60, -10, -9.85, 0, 3.6, southHoles, lowerStyle, OFF)
	Builder.wallX(shell, -60, 60, 9.85, 10, 0, 3.6, northHoles, lowerStyle, OFF)
	Builder.wallX(shell, -60, 60, -10, -9.75, 3.6, 3.95, southHoles, trimStyle, OFF)
	Builder.wallX(shell, -60, 60, 9.75, 10, 3.6, 3.95, northHoles, trimStyle, OFF)
	-- Room dividers
	for _, x in { -30, 0, 30 } do
		Builder.wallZ(shell, -40, -11, x - 0.5, x + 0.5, 0, H, {}, wallStyle, OFF)
	end
	Builder.wallZ(shell, 11, 40, -38, -37, 0, H, {}, wallStyle, OFF)
	Builder.wallZ(shell, 11, 40, 37, 38, 0, H, {}, wallStyle, OFF)

	-- Car hoistways (dark boxes behind the A/B doors)
	local shaftStyle = { color = C(46, 44, 42), material = M.Concrete }
	for _, cx in { -8, 8 } do
		Builder.box(shell, w(cx - 5.9, -2, 11), w(cx - 4.9, H + 1, 22.3), shaftStyle)
		Builder.box(shell, w(cx + 4.9, -2, 11), w(cx + 5.9, H + 1, 22.3), shaftStyle)
		Builder.box(shell, w(cx - 5.9, -2, 21.3), w(cx + 5.9, H + 1, 22.3), shaftStyle)
		Builder.box(shell, w(cx - 4.9, -2, 11), w(cx + 4.9, -1, 21.3), shaftStyle)
	end

	task.wait()

	-- Elevator doors
	local doorColor, doorMat = C(150, 150, 146), M.Metal
	local elev = { busy = false, slots = {} }
	for name, cx in FloorGen.CAR_X do
		local d = buildDoorPair(folder, w, cx, doorColor, doorMat, "Car" .. name)
		local ind = Builder.box(folder, w(cx - 1.4, 10, 9.7), w(cx + 1.4, 11.6, 10), { color = C(20, 18, 16) })
		d.indicator = Builder.label(ind, Enum.NormalId.Front, tostring(index + 1), { color = C(255, 170, 40), font = Enum.Font.Arcade, brightness = 2, lightInfluence = 0 })
		d.name = name
		d.inUse = false
		elev.slots[name] = d
	end

	local shaftDoors = {}
	for name, cx in FloorGen.SHAFT_X do
		local d = buildDoorPair(folder, w, cx, C(110, 96, 80), M.CorrodedMetal, "Shaft" .. name)
		d.tape = tape(folder, w, cx)
		d.name = name
		d.opened = false
		shaftDoors[name] = d
	end

	-- Call panel
	local panel = Builder.part(folder, CFrame.new(w(0, 4.6, 9.88)), V(1.4, 2.4, 0.24), { color = C(130, 130, 126), material = M.Metal, name = "CallPanel" })
	local button = Builder.part(folder, CFrame.new(w(0, 4.9, 9.72)), V(0.55, 0.55, 0.12), { color = C(255, 170, 40), material = M.Neon, name = "CallButton" })
	local callPrompt = Builder.prompt(panel, "Call Elevator", "Elevators (risky!)", 0.4, 8)
	local elevSign = Builder.part(folder, CFrame.new(w(0, 12, 9.9)), V(10, 1.6, 0.1), { color = C(30, 28, 26) })
	Builder.label(elevSign, Enum.NormalId.Front, "ELEVATORS", { color = th.trim:Lerp(Color3.new(1, 1, 1), 0.4) })
	Props.graffiti(folder, CFrame.new(w(0, 7.6, 9.85)), "LISTEN FIRST", 4.5, 1.4)

	-- Floor number signs
	for _, x in { -36.5, 36.5 } do
		local s = Builder.part(folder, CFrame.new(w(x, 7, 9.9)), V(6, 2.4, 0.1), { color = C(30, 28, 26) })
		Builder.label(s, Enum.NormalId.Front, "FLOOR " .. (index + 1), { color = th.trim:Lerp(Color3.new(1, 1, 1), 0.5) })
	end

	-- Stairwell (the NPCs come out of here; players can't use it)
	local stair = Builder.box(folder, w(59.6, 0, -3), w(60, 9, 3), { color = th.door, material = th.doorMat })
	for i = 1, 3 do
		Builder.part(folder, CFrame.new(w(59.4, 1.5 + i * 2, 0)) * CFrame.Angles(math.rad(rng:NextNumber(-15, 15)), 0, 0), V(0.25, 0.8, 7), { color = C(120, 90, 60), material = M.WoodPlanks })
	end
	local stairSign = Builder.box(folder, w(59.4, 9.6, -3), w(59.5, 11.4, 3), { color = C(30, 28, 26) })
	Builder.label(stairSign, Enum.NormalId.Left, "STAIRS - COLLAPSED", { color = C(220, 60, 60) })

	-- Rooms
	local roomDefs = {}
	for i, x in southDoors do
		table.insert(roomDefs, {
			id = i,
			cf = CFrame.new(w(x, 0, -25.5)) * CFrame.Angles(0, math.pi, 0),
			w = 29,
			d = 29,
			doorX = x,
			doorZ = -10.5,
			south = true,
		})
	end
	table.insert(roomDefs, { id = 5, cf = CFrame.new(w(-49, 0, 25.5)), w = 21, d = 29, doorX = -49, doorZ = 10.5, south = false })
	table.insert(roomDefs, { id = 6, cf = CFrame.new(w(49, 0, 25.5)), w = 21, d = 29, doorX = 49, doorZ = 10.5, south = false })

	local roomsFolder = Instance.new("Folder")
	roomsFolder.Name = "Rooms"
	roomsFolder.Parent = folder
	for i, room in roomDefs do
		room.kind = cfg.rooms[i] or "Storage"
		room.folder = Instance.new("Folder")
		room.folder.Name = "Room" .. i .. "_" .. room.kind
		room.folder.Parent = roomsFolder
		room.spots = Rooms.furnish(room, room.folder, th, rng)
		room.lightPart = addLight(room.folder, (room.cf * CFrame.new(0, 13.7, 2)).Position, th, rng, 0.3)
		room.doorCF = CFrame.new(w(room.doorX, 4.5, room.doorZ))
		room.signPos = w(room.doorX, 10.6, room.south and -9.9 or 9.9)
		room.inside = (room.cf * CFrame.new(0, 3, -8)).Position
		task.wait()
	end

	-- Broken doors hanging in the doorways (the puzzle replaces one with a locked door)
	for _, room in roomDefs do
		room.brokenDoor = Instance.new("Model")
		room.brokenDoor.Name = "BrokenDoor"
		room.brokenDoor.Parent = room.folder
		local roll = rng:NextNumber()
		local inward = room.south and -1 or 1
		if roll < 0.45 then
			Builder.part(room.brokenDoor, CFrame.new(w(room.doorX - 3.2, 4.5, room.doorZ + inward * 3.6)) * CFrame.Angles(0, math.rad(rng:NextNumber(-15, 5)), 0), V(0.3, 9, 6), { color = th.door, material = th.doorMat })
		elseif roll < 0.8 then
			Builder.part(room.brokenDoor, CFrame.new(w(room.doorX + 1.5, 0.2, room.doorZ + inward * 6)) * CFrame.Angles(0, math.rad(rng:NextNumber(-25, 25)), 0), V(6, 0.3, 9), { color = th.door, material = th.doorMat })
		end
	end

	-- Hallway lights (the working ones are kept for the evil elevator's build-up)
	local hallLights = {}
	for x = -54, 54, 12 do
		local p = addLight(folder, w(x, 13.7, 0), th, rng, 0.25)
		if p:FindFirstChildWhichIsA("Light") then
			table.insert(hallLights, p)
		end
	end

	-- Hallway disrepair
	local decor = Instance.new("Model")
	decor.Name = "Decor"
	decor.Parent = folder
	local allDoors = { -49, -45, -24, -15, -8, 0, 8, 15, 24, 45, 49 }
	for _ = 1, 3 do
		local side = rng:NextNumber() < 0.5 and -1 or 1
		Props.rubble(decor, CFrame.new(w(hallX(rng, allDoors), 0, side * 7)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), th, rng, rng:NextNumber(0.6, 1))
	end
	for _ = 1, 2 do
		Props.puddle(decor, w(rng:NextNumber(-50, 50), 0, rng:NextNumber(-6, 6)), rng)
		Props.fallenTile(decor, w(hallX(rng, allDoors), 0, rng:NextNumber(-6, 6)), rng)
		Props.hangingPanel(decor, CFrame.new(w(rng:NextNumber(-50, 50), H, rng:NextNumber(-6, 6))) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), rng)
		local ox, oz = rng:NextNumber(-50, 50), rng:NextNumber(-5, 5)
		Builder.box(decor, w(ox - 2, H - 0.06, oz - 2), w(ox + 2, H - 0.02, oz + 2), { color = C(8, 8, 8), canCollide = false })
	end
	Props.papers(decor, w(rng:NextNumber(-30, 30), 0, 0), rng, 8)
	for _ = 1, 10 do
		local x = hallX(rng, allDoors)
		local y = rng:NextNumber(6, 12)
		if rng:NextNumber() < 0.5 then
			Props.crack(decor, CFrame.new(w(x, y, 9.98)), rng)
		else
			Props.crack(decor, CFrame.new(w(x, y, -9.98)) * CFrame.Angles(0, math.pi, 0), rng)
		end
	end
	local used = {}
	for _, x in { -30, 0, 30 } do
		if rng:NextNumber() < 0.75 then
			local text
			repeat
				text = GRAFFITI[rng:NextInteger(1, #GRAFFITI)]
			until not used[text]
			used[text] = true
			Props.graffiti(decor, CFrame.new(w(x, 7.5, -9.85)) * CFrame.Angles(0, math.pi, rng:NextNumber(-0.08, 0.08)), text, 9, 3.4)
		end
	end
	-- Leaky pipe along the ceiling
	local pipeStyle = { color = C(110, 60, 36), material = M.CorrodedMetal }
	local gap = rng:NextNumber(-40, 40)
	Builder.cylinder(decor, CFrame.new(w((-60 + gap - 1) / 2, 12.8, -8.6)), gap - 1 + 60, 0.8, pipeStyle)
	Builder.cylinder(decor, CFrame.new(w((60 + gap + 1) / 2, 12.8, -8.6)), 60 - gap - 1, 0.8, pipeStyle)
	local drip = Builder.part(decor, CFrame.new(w(gap, 12.4, -8.6)), V(0.4, 0.2, 0.4), { transparency = 1, canCollide = false })
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(C(150, 180, 200))
	pe.Size = NumberSequence.new(0.12)
	pe.Lifetime = NumberRange.new(0.8)
	pe.Rate = 8
	pe.Speed = NumberRange.new(0)
	pe.Acceleration = V(0, -40, 0)
	pe.Transparency = NumberSequence.new(0.3)
	pe.Parent = drip
	Props.puddle(decor, w(gap, 0, -8), rng)

	-- Ground floor gets a reception desk and the building's name.
	if index == 0 then
		Props.reception(decor, CFrame.new(w(-51, 0, 6.5)) * CFrame.Angles(0, math.pi, 0), th, rng)
		local s = Builder.box(decor, w(-59.9, 9.5, -8), w(-59.8, 12.5, 8), { color = C(20, 18, 16) })
		Builder.label(s, Enum.NormalId.Right, cfg.name:upper(), { color = th.trim:Lerp(Color3.new(1, 1, 1), 0.3) })
		Props.plant(decor, CFrame.new(w(-58, 0, -8)), th, rng)
	end

	-- NPC navigation points
	local waypoints = {}
	for x = -50, 50, 10 do
		table.insert(waypoints, w(x, 3, rng:NextNumber(-5, 5)))
	end
	for _, room in roomDefs do
		table.insert(waypoints, room.inside)
	end

	return {
		index = index,
		base = base,
		run = run,
		folder = folder,
		w = w,
		rooms = roomDefs,
		elev = elev,
		hallLights = hallLights,
		shaftDoors = shaftDoors,
		callPanel = panel,
		callButton = button,
		callPrompt = callPrompt,
		callUsed = false,
		departureCol = FloorGen.departureCol(index),
		arrivalCol = FloorGen.arrivalCol(index),
		spawnCF = CFrame.lookAt(w(-48, 3.5, 0), w(0, 3.5, 0)),
		npcSpawnCF = CFrame.lookAt(w(56, 3.5, 0), w(0, 3.5, 0)),
		waypoints = waypoints,
		npcs = {},
		active = false,
		lastNpcCall = 0,
	}
end

function FloorGen.buildRoof(run, index)
	local cfg = run.cfg
	local th = cfg.theme
	local rng = run.rng
	local O = run.origin
	local base = O.Y + index * cfg.climb
	local OFF = V(O.X, base, O.Z) -- wall helpers take floor-local coordinates
	local function w(x, y, z)
		return V(O.X + x, base + y, O.Z + z)
	end
	local folder = Instance.new("Folder")
	folder.Name = "Roof"
	folder.Parent = run.folder

	local gravel = { color = C(70, 68, 64), material = M.Slate }
	local wall = { color = th.wall, material = M.Concrete }
	Builder.box(folder, w(-61, -1, -41), w(61, 0, 41), gravel)
	Builder.wallX(folder, -61, 61, -41, -40, 0, 3.5, {}, wall, OFF)
	Builder.wallX(folder, -61, 61, 40, 41, 0, 3.5, {}, wall, OFF)
	Builder.wallZ(folder, -40, 40, -61, -60, 0, 3.5, {}, wall, OFF)
	Builder.wallZ(folder, -40, 40, 60, 61, 0, 3.5, {}, wall, OFF)

	-- Machine room over the elevator core; the last shaft opens out of its front wall.
	local arrival = FloorGen.arrivalCol(index)
	local ax = FloorGen.SHAFT_X[arrival]
	Builder.wallX(folder, -38, 38, 10, 11, 0, 14, { { ax - 3, ax + 3, 0, 9 } }, wall, OFF)
	Builder.wallZ(folder, 11, 40, -38, -37, 0, 14, {}, wall, OFF)
	Builder.wallZ(folder, 11, 40, 37, 38, 0, 14, {}, wall, OFF)
	Builder.box(folder, w(-38, 14, 10), w(38, 15, 40), wall)
	local shaftDoors = {}
	local d = buildDoorPair(folder, w, ax, C(110, 96, 80), M.CorrodedMetal, "Shaft" .. arrival)
	d.tape = tape(folder, w, ax)
	d.name = arrival
	d.opened = false
	shaftDoors[arrival] = d
	local sign = Builder.box(folder, w(-14, 10, 9.8), w(14, 13.5, 9.9), { color = C(20, 18, 16) })
	Builder.label(sign, Enum.NormalId.Front, "ROOF - YOU ESCAPED!", { color = C(120, 255, 140), brightness = 2, lightInfluence = 0 })

	-- Helipad
	local pad = Builder.cylinder(folder, CFrame.new(w(0, 0.05, -24)) * CFrame.Angles(0, 0, math.rad(90)), 0.1, 26, { color = C(50, 50, 54), material = M.Asphalt })
	pad.CanCollide = false
	local hStyle = { color = C(255, 210, 40), material = M.Neon, canCollide = false }
	Builder.box(folder, w(-4.5, 0.06, -30), w(-2.5, 0.16, -18), hStyle)
	Builder.box(folder, w(2.5, 0.06, -30), w(4.5, 0.16, -18), hStyle)
	Builder.box(folder, w(-2.5, 0.06, -25), w(2.5, 0.16, -23), hStyle)

	-- Rooftop clutter
	for _, p in { { -45, -20 }, { 45, -20 }, { -45, 0 } } do
		Builder.box(folder, w(p[1] - 4, 0, p[2] - 3), w(p[1] + 4, 5, p[2] + 3), { color = C(150, 150, 146), material = M.Metal })
		Builder.cylinder(folder, CFrame.new(w(p[1], 5.2, p[2])) * CFrame.Angles(0, 0, math.rad(90)), 0.4, 4.5, { color = C(40, 40, 40), material = M.Metal })
	end
	Builder.box(folder, w(48, 0, 4), w(49, 26, 5), { color = C(90, 90, 92), material = M.Metal })
	local beacon = Builder.ball(folder, w(48.5, 26.6, 4.5), 1.2, { color = C(255, 40, 40), material = M.Neon })
	CollectionService:AddTag(beacon, "Blink")
	Props.rubble(folder, CFrame.new(w(-20, 0, -10)), th, rng, 1.2)

	return {
		index = index,
		base = base,
		run = run,
		folder = folder,
		w = w,
		isRoof = true,
		shaftDoors = shaftDoors,
		arrivalCol = arrival,
		spawnCF = CFrame.lookAt(w(0, 3.5, -6), w(0, 3.5, -30)),
		npcs = {},
	}
end

return FloorGen
