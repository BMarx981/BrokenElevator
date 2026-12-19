--[[
	One shaft climb, from floor N (through its OUT OF ORDER door) up to floor N+1
	(or the roof).

	Shaft-local frame: x -6..6, z -5.5..5.5 (z = -5.5 is the hallway side), y = 0 at
	floor N. It is a real hoistway: the middle is left clear for the car, which
	fills it wall to wall, riding on guide rails on the side walls.

	Two maintenance ladders are bolted to the hallway wall, one each side of the
	landing doors (|x| 3.2..5.8). Every VentStep * ventEvery studs a pair of vents
	opens in the side walls right beside the ladders (z -5.5..-1.5): climb level
	with one and jump, and the client hops you in (humanoids can't shimmy sideways
	on a ladder, and a plain jump off one throws you backwards). Each vent has an
	invisible VentMouth marker tagged ShaftVent that the client's hop reads.
	Standing inside a vent (|x| > 5.9) keeps you clear of the car.
	At the top the ladders end under the landing sill: climb over onto it and
	walk along the wall through the open landing door.
]]

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage.Shared.Config)
local Audio = require(ReplicatedStorage.Shared.Audio)
local Builder = require(script.Parent.Builder)
local FloorGen = require(script.Parent.FloorGen)
local Props = require(script.Parent.Props)

local Shaft = {}

local V = Vector3.new
local C = Color3.fromRGB
local M = Enum.Material

-- The car's centre sits this far back from the shaft centre, leaving room for
-- the ladders between its front and the hallway wall.
local CAR_Z = 0.25
local CAR_SIZE = V(11, 12, 10.1) -- z -4.8..5.3
local CAR_TOP = CAR_SIZE.Y / 2 + 0.8 -- crosshead, where the hoist ropes attach
local LADDER_X = { 3.2, 5.8 } -- inner and outer edge of each ladder, mirrored
local VENT_Z = { -5.5, -1.5 }
local VENT_H = 6.5
local VENT_DEPTH = 9.5 -- vents run from the wall face (x 6) out to here

local function rootOf(player: Player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return nil
	end
	return char:FindFirstChild("HumanoidRootPart")
end
Shaft.rootOf = rootOf

function Shaft.slideDoor(door, open: boolean, t: number?)
	local info = TweenInfo.new(t or 1, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
	TweenService:Create(door.l, info, { CFrame = open and door.openL or door.closedL }):Play()
	TweenService:Create(door.r, info, { CFrame = open and door.openR or door.closedR }):Play()
end

-- A steel rung ladder standing off the hallway wall (z -5.5), from y0 up to the
-- landing sill at y1. Humanoids climb rungs spaced like these on their own, and
-- climb over the top onto the sill. The stile on the door side stops at the sill
-- so you can walk along it; the outer one carries on as a handrail. The rungs
-- stand proud of the stiles: if the stiles stick out, wide avatars catch their
-- arms on them and never get close enough to the rungs to start climbing.
local function buildLadder(folder, L, x0, x1, y0, y1, doorSideLow: boolean)
	local stile = { color = C(96, 92, 84), material = M.Metal }
	local rung = { color = C(184, 140, 40), material = M.Metal }
	local top0 = doorSideLow and y1 or y1 + 4
	local top1 = doorSideLow and y1 + 4 or y1
	Builder.box(folder, L(x0, y0, -5.5), L(x0 + 0.25, top0, -5.15), stile)
	Builder.box(folder, L(x1 - 0.25, y0, -5.5), L(x1, top1, -5.15), stile)
	local y = y0 + 0.8
	while y < y1 - 0.6 do
		Builder.box(folder, L(x0 + 0.25, y, -5.45), L(x1 - 0.25, y + 0.25, -4.95), rung)
		y += 1
	end
	-- wall brackets, spaced far apart so they don't read as a second ladder
	local by = y0 + 3
	while by < y1 do
		for _, x in { x0, x1 - 0.3 } do
			Builder.box(folder, L(x - 0.1, by, -5.5), L(x + 0.4, by + 0.5, -5.4), stile)
		end
		by += 9
	end
end

-- A side vent at height yv on side s (1 = +x, -1 = -x): a short sheet-metal duct
-- behind a hole in the side wall, with its kicked-out cover lying inside.
local function buildVent(folder, L, s, yv)
	local duct = { color = C(118, 122, 126), material = M.Metal }
	local dark = { color = C(70, 72, 76), material = M.CorrodedMetal }
	local z0, z1 = VENT_Z[1], VENT_Z[2]
	local D = VENT_DEPTH
	Builder.box(folder, L(s * 5.9, yv - 1, z0 - 0.9), L(s * D, yv, z1 + 1), duct) -- floor, with a lip on the shaft side
	Builder.box(folder, L(s * 6, yv + VENT_H, z0 - 0.9), L(s * D, yv + VENT_H + 1, z1 + 1), duct)
	Builder.box(folder, L(s * D, yv - 1, z0 - 0.9), L(s * (D + 1), yv + VENT_H + 1, z1 + 1), duct)
	Builder.box(folder, L(s * 7, yv, z0 - 0.9), L(s * D, yv + VENT_H, z0), duct)
	Builder.box(folder, L(s * 7, yv, z1), L(s * D, yv + VENT_H, z1 + 1), duct)

	-- the cover, leaning against the back of the duct
	local gcf = CFrame.new(L(s * (D - 0.9), yv + 1.6, (z0 + z1) / 2)) * CFrame.Angles(0, 0, s * math.rad(-18))
	Builder.part(folder, gcf * CFrame.new(0, 0, -1.75), V(0.14, 3.2, 0.3), dark)
	Builder.part(folder, gcf * CFrame.new(0, 0, 1.75), V(0.14, 3.2, 0.3), dark)
	for j = -2, 2 do
		Builder.part(folder, gcf * CFrame.new(0, j * 0.62, 0), V(0.1, 0.22, 3.3), dark)
	end

	-- green strip over the mouth so it reads from anywhere in the shaft
	local strip = Builder.box(folder, L(s * 5.85, yv + VENT_H + 0.15, z0 + 0.1), L(s * 5.95, yv + VENT_H + 0.6, z1 - 0.1), { color = C(60, 255, 120), material = M.Neon, canCollide = false })
	Builder.light(strip, C(60, 255, 120), 9, 0.7)

	return { VENT_Z[1], VENT_Z[2], yv, yv + VENT_H }
end

function Shaft.build(run, lower, upper)
	local cfg = run.cfg
	local col = lower.departureCol
	local cx = FloorGen.SHAFT_X[col]
	local cz = FloorGen.SHAFT_Z
	local O = run.origin
	local y0 = lower.base
	local Hc = cfg.climb
	local S = Config.VentStep
	local k = Hc // S
	local function L(x, y, z)
		return V(O.X + cx + x, y0 + y, O.Z + cz + z)
	end
	local function X(x)
		return O.X + cx + x
	end
	local function Y(y)
		return y0 + y
	end
	local function Z(z)
		return O.Z + cz + z
	end

	local folder = Instance.new("Folder")
	folder.Name = "Shaft" .. (lower.index + 1)
	folder.Parent = run.folder

	local wallStyle = { color = C(52, 50, 48), material = M.Concrete }
	local steel = { color = C(74, 76, 80), material = M.Metal }

	-- Pit floor, ceiling, back wall and the hallway wall between the two landings.
	Builder.box(folder, L(-6, -1, -5.5), L(6, 0, 5.5), { color = C(40, 36, 32), material = M.Concrete })
	Builder.box(folder, L(-7, Hc + 14, -6.5), L(7, Hc + 15, 6.5), wallStyle)
	Builder.box(folder, L(-7, -1, 5.5), L(7, Hc + 15, 6.5), wallStyle)
	Builder.box(folder, L(-7, 14, -6.5), L(7, Hc, -5.5), wallStyle)

	-- Guide rails the car rides on, down the middle of each side wall.
	for _, s in { 1, -1 } do
		Builder.box(folder, L(s * 5.72, -1, CAR_Z - 0.3), L(s * 6, Hc + 14, CAR_Z + 0.3), { color = C(40, 40, 42), material = M.Metal })
		Builder.box(folder, L(s * 5.55, -1, CAR_Z - 0.06), L(s * 5.72, Hc + 14, CAR_Z + 0.06), { color = C(150, 150, 154), material = M.Metal, reflectance = 0.1 })
	end

	-- Ladders on the hallway wall, one each side of the landing doors.
	for _, s in { 1, -1 } do
		local xa, xb = s * LADDER_X[1], s * LADDER_X[2]
		buildLadder(folder, L, math.min(xa, xb), math.max(xa, xb), 0, Hc - 0.4, s == 1)
	end
	-- Landing sill at the top door, running out over both ladders: climb over the
	-- top onto it and walk along the wall into the doorway. It stays in front of
	-- the car (z -4.8), like a real sill.
	Builder.box(folder, L(-LADDER_X[2], Hc - 0.4, -5.5), L(LADDER_X[2], Hc, -4.85), steel)

	local holes = { [1] = {}, [-1] = {} }
	local lamps = {}
	local vents = 0
	local ventBoxes = {} -- the hollow inside each vent, sent to clients for the warning arrow
	for i = 1, k do
		local y = i * S
		local s = (i % 2 == 1) and 1 or -1
		local lamp = Builder.box(folder, L(s * 3.5 - 0.5, y + 6.5, 5.3), L(s * 3.5 + 0.5, y + 7.1, 5.5), { color = C(60, 10, 10), material = M.SmoothPlastic, canCollide = false })
		local lampLight = Builder.light(lamp, C(255, 40, 30), 14, 1.4)
		lampLight.Enabled = false
		table.insert(lamps, { part = lamp, light = lampLight })

		if i < k and i % cfg.ventEvery == 0 then
			for _, side in { 1, -1 } do
				vents += 1
				local h = buildVent(folder, L, side, y)
				table.insert(holes[side], { Z(h[1]), Z(h[2]), Y(h[3]), Y(h[4]) })
				local inner = 5.9
				local box = {
					cf = CFrame.new(L(side * (inner + VENT_DEPTH) / 2, y + VENT_H / 2, (VENT_Z[1] + VENT_Z[2]) / 2)),
					size = V(VENT_DEPTH - inner, VENT_H, VENT_Z[2] - VENT_Z[1]),
				}
				table.insert(ventBoxes, box)
				-- An invisible marker the client's vent hop reads: the hollow, where to
				-- stand inside it, and where to grab the ladder beside it.
				local mark = Builder.part(folder, box.cf, box.size, { transparency = 1, canCollide = false, name = "VentMouth" })
				mark.CanQuery = false
				mark.CanTouch = false
				mark:SetAttribute("Stand", L(side * 7.6, y + 3, (VENT_Z[1] + VENT_Z[2]) / 2))
				mark:SetAttribute("Ladder", L(side * (LADDER_X[1] + LADDER_X[2]) / 2, y + 3, -4.4))
				mark:SetAttribute("Side", side)
				CollectionService:AddTag(mark, "ShaftVent")
			end
		end
	end
	Builder.wallZ(folder, Z(-6.5), Z(6.5), X(6), X(7), Y(-1), Y(Hc + 15), holes[1], wallStyle)
	Builder.wallZ(folder, Z(-6.5), Z(6.5), X(-7), X(-6), Y(-1), Y(Hc + 15), holes[-1], wallStyle)

	-- How to use the vents, painted where you see it: on the back wall as you walk
	-- in (left of the hoist ropes), and on the bare concrete between the ladders
	-- as you climb (below that is the hallway's own wallpaper).
	local back = L(-3.5, 5.5, 5.5)
	Props.graffiti(folder, CFrame.lookAt(back, back - V(0, 0, 1)), "IT BREATHES?\nCLIMB TO A\nVENT. JUMP!", 4.8, 3.2)
	local front = L(0, 16.5, -5.5)
	Props.graffiti(folder, CFrame.lookAt(front, front + V(0, 0, 1)), "AT A VENT?\nJUMP!", 5.6, 2.6)

	-- Overhead sheave beam, and a couple of dim work lights so the climb is readable.
	Builder.box(folder, L(-2, Hc + 12.6, CAR_Z - 0.6), L(2, Hc + 14, CAR_Z + 0.6), steel)
	Builder.cylinder(folder, CFrame.new(L(0, Hc + 12.4, CAR_Z)), 1.6, 2.2, { color = C(40, 40, 42), material = M.Metal })
	for _, y in { 2, Hc + 8 } do
		local bulb = Builder.box(folder, L(-0.4, y + 9, 5.1), L(0.4, y + 9.6, 5.5), { color = C(255, 220, 160), material = M.Neon, canCollide = false })
		Builder.light(bulb, C(255, 200, 140), 22, 0.7)
	end

	-- Hoist ropes from the sheave down to the car's crosshead (resized as the car moves).
	local ropes = {}
	for _, x in { -0.45, 0, 0.45 } do
		local rope = Builder.part(folder, CFrame.new(L(x, 0, CAR_Z)), V(0.16, 1, 0.16), { color = C(24, 24, 24), material = M.Metal, canCollide = false, shadow = false, name = "HoistRope" })
		table.insert(ropes, { part = rope, x = x })
	end

	-- The car that races through the shaft: a rusted cab on a steel sling.
	local car = Instance.new("Model")
	car.Name = "ShaftCar"
	local cc = L(0, 0, CAR_Z)
	local function cp(dx, dy, dz, size, style)
		return Builder.part(car, CFrame.new(cc + V(dx, dy, dz)), size, style)
	end
	local hy, hz = CAR_SIZE.Y / 2, CAR_SIZE.Z / 2
	local body = cp(0, 0, 0, CAR_SIZE, { color = C(58, 40, 34), material = M.DiamondPlate, canCollide = false, name = "Body" })
	local sling = { color = C(34, 34, 36), material = M.Metal, canCollide = false }
	cp(0, hy + 0.4, 0, V(CAR_SIZE.X, 0.8, 1.2), sling) -- crosshead
	cp(0, -hy - 0.4, 0, V(CAR_SIZE.X, 0.8, 1.2), sling) -- safety plank
	for _, x in { -5.45, 5.45 } do
		cp(x, 0, 0, V(0.2, CAR_SIZE.Y + 1.6, 1), sling) -- uprights
		for _, y in { hy + 0.4, -hy - 0.4 } do
			cp(x, y, 0, V(0.3, 0.9, 0.7), { color = C(150, 120, 40), material = M.Metal, canCollide = false }) -- guide shoes
		end
	end
	-- landing doors on the cab's front, with a dark seam
	cp(0, -0.6, -hz - 0.03, V(6, 9.6, 0.06), { color = C(96, 88, 80), material = M.CorrodedMetal, canCollide = false })
	cp(0, -0.6, -hz - 0.07, V(0.12, 9.6, 0.04), { color = C(10, 10, 10), canCollide = false })
	-- top-of-car rail
	for _, x in { -4.8, 4.8 } do
		cp(x, hy + 1.5, 3.2, V(0.15, 3, 0.15), sling)
	end
	cp(0, hy + 3, 3.2, V(9.75, 0.15, 0.15), sling)
	local top = cp(2.5, hy + 0.3, -2.5, V(1.6, 0.6, 1.6), { color = C(255, 40, 30), material = M.Neon, canCollide = false })
	Builder.light(top, C(255, 40, 30), 26, 2)
	local bottom = cp(0, -hy - 1, 0, V(3, 0.6, 3), { color = C(255, 40, 30), material = M.Neon, canCollide = false })
	Builder.light(bottom, C(255, 40, 30), 26, 2)
	Builder.weldTo(car, body)
	car.Parent = folder
	local rumble = Audio.make3D(body, Config.Sounds.ShaftRumble, 2.5, true, 120)

	local warnSource = Builder.part(folder, CFrame.new(L(0, Hc / 2, 0)), V(1, 1, 1), { transparency = 1, canCollide = false })
	local warnSound = Audio.make3D(warnSource, Config.Sounds.ScaryApproach, 3, true, 150)

	local seg = {
		run = run,
		lower = lower,
		upper = upper,
		col = col,
		folder = folder,
		origin = L(0, 0, 0),
		height = Hc,
		car = body,
		ropes = ropes,
		rumble = rumble,
		warnSound = warnSound,
		lamps = lamps,
		vents = vents,
		ventBoxes = ventBoxes,
		active = false,
	}
	-- Idle cars wait far below the building, out of every other shaft.
	seg.parkY = -300 - seg.origin.Y
	Shaft.placeCar(seg, seg.parkY)

	-- Pry-open prompt on floor N's OUT OF ORDER door.
	local door = lower.shaftDoors[col]
	local promptPart = Builder.part(lower.folder, CFrame.new(lower.w(cx, 4.5, 10.05)), V(5.8, 8, 0.1), { transparency = 1, canCollide = false, name = "PryPoint" })
	local prompt = Builder.prompt(promptPart, "Pry Open", "Shaft door", 1.5, 9)
	prompt.Triggered:Connect(function(player)
		if not run:isMember(player) or door.opened then
			return
		end
		if not (lower.puzzle and lower.puzzle.hasCrowbar) then
			run:notify(player, "It's jammed shut. Your team needs a CROWBAR!", C(255, 180, 80))
			return
		end
		door.opened = true
		prompt.Enabled = false
		Audio.oneShot3D(promptPart, Config.Sounds.Pry, 2, 6)
		for _, p in door.tape do
			p:Destroy()
		end
		Shaft.slideDoor(door, true, 1.6)
		run:notifyFloor(lower, "The shaft is open! Climb the ladders, and duck into a green vent when you hear breathing!", C(120, 255, 140))
		Shaft.start(seg)
		run:refreshHud()
	end)
	seg.prompt = prompt

	return seg
end

-- Moves the car so its centre is y studs above floor N, and stretches the hoist
-- ropes from the sheave down to its crosshead.
function Shaft.placeCar(seg, y: number)
	local base = seg.origin
	seg.car.CFrame = CFrame.new(base + V(0, y, CAR_Z))
	local top = seg.height + 12.4
	local bot = math.max(y + CAR_TOP, 0)
	for _, r in seg.ropes do
		if bot >= top - 0.1 then
			r.part.Transparency = 1
		else
			r.part.Transparency = 0
			r.part.Size = V(0.16, top - bot, 0.16)
			r.part.CFrame = CFrame.new(base + V(r.x, (top + bot) / 2, CAR_Z))
		end
	end
end

function Shaft.inside(seg, root: BasePart, margin: number?)
	local rel = root.Position - seg.origin
	local m = margin or 0
	return math.abs(rel.X) < 6.5 + m and math.abs(rel.Z) < 6 and rel.Y > -2 and rel.Y < seg.height + 14, rel
end

local function flashLamps(seg, on)
	for _, l in seg.lamps do
		l.light.Enabled = on
		l.part.Material = on and M.Neon or M.SmoothPlastic
		l.part.Color = on and C(255, 40, 30) or C(60, 10, 10)
	end
end

local function passCar(seg)
	local run = seg.run
	local cfg = run.cfg
	local Hc = seg.height
	local down = run.rng:NextNumber() < 0.5
	local startY, endY = Hc + 28, -22
	if not down then
		startY, endY = endY, startY
	end
	local dur = math.abs(endY - startY) / cfg.carSpeed
	local base = seg.origin
	Shaft.placeCar(seg, startY)
	seg.rumble:Play()
	local t0 = os.clock()
	while true do
		local a = math.min((os.clock() - t0) / dur, 1)
		local y = startY + (endY - startY) * a
		Shaft.placeCar(seg, y)
		for player, st in run.players do
			if st.alive and not st.escaped then
				local root = rootOf(player)
				if root then
					local rel = root.Position - base
					if math.abs(rel.X) < 5.9 and math.abs(rel.Z) < 5.4 and math.abs(rel.Y - y) < 8.6 then
						run:killPlayer(player, "shaft")
					end
				end
			end
		end
		if a >= 1 or run.ended then
			break
		end
		RunService.Heartbeat:Wait()
	end
	seg.rumble:Stop()
	Shaft.placeCar(seg, seg.parkY)
end

function Shaft.start(seg)
	if seg.active then
		return
	end
	seg.active = true
	local run = seg.run
	local cfg = run.cfg
	task.spawn(function()
		task.wait(3)
		while seg.active and not run.ended do
			task.wait(run.rng:NextNumber(cfg.carWait[1], cfg.carWait[2]))
			if run.ended then
				break
			end
			seg.warnSound:Play()
			local t0 = os.clock()
			-- warn everyone in the shaft, including anyone who climbs in mid-warning,
			-- with the seconds that are left
			local told = {}
			local function warnInside()
				local left = cfg.warnTime - (os.clock() - t0)
				for player, st in run.players do
					local root = rootOf(player)
					if not told[player] and root and st.alive and Shaft.inside(seg, root, 5) then
						told[player] = true
						run.remotes.ShaftWarning:FireClient(player, left, seg.ventBoxes)
					end
				end
			end
			local on = false
			while os.clock() - t0 < cfg.warnTime and not run.ended do
				warnInside()
				on = not on
				flashLamps(seg, on)
				task.wait(0.25)
			end
			seg.warnSound:Stop()
			flashLamps(seg, true)
			passCar(seg)
			flashLamps(seg, false)
		end
	end)
end

-- Called often by the run: opens the door at the top when someone gets close,
-- and moves players who step through it up a floor.
function Shaft.checkExits(seg)
	local run = seg.run
	local upperDoor = seg.upper.shaftDoors[seg.col]
	for player, st in run.players do
		if st.alive and not st.escaped and st.floor == seg.lower.index then
			local root = rootOf(player)
			if root then
				local isIn, rel = Shaft.inside(seg, root, 0)
				if isIn and rel.Y > seg.height - 4 and not upperDoor.opened then
					upperDoor.opened = true
					for _, p in upperDoor.tape do
						p:Destroy()
					end
					Audio.oneShot3D(upperDoor.l, Config.Sounds.Pry, 1.5, 5)
					Shaft.slideDoor(upperDoor, true, 1)
				end
				local relAll = root.Position - seg.origin
				if math.abs(relAll.X) < 6 and relAll.Y > seg.height - 1 and relAll.Y < seg.height + 8 and relAll.Z < -5.6 then
					run:setFloor(player, seg.upper.index)
				end
			end
		end
	end
end

return Shaft
