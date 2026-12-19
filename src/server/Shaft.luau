--[[
	One shaft climb, from floor N (through its OUT OF ORDER door) up to floor N+1
	(or the roof).

	Shaft-local frame: x -6..6, z -5.5..5.5 (z = -5.5 is the hallway side), y = 0 at
	floor N. Ledges every LedgeStep studs alternate right (odd) and left (even).
	A truss in the middle (x -1..1) joins each ledge to the next: walk sideways into
	it from the ledge below, climb, and step over its top onto the next ledge.
	Some ledges have a vent cut into the side wall; standing inside it (|x| > 6.5)
	keeps you safe from the car.
]]

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Audio = require(ReplicatedStorage.Shared.Audio)
local Builder = require(script.Parent.Builder)
local FloorGen = require(script.Parent.FloorGen)

local Shaft = {}

local V = Vector3.new
local C = Color3.fromRGB
local M = Enum.Material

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

function Shaft.build(run, lower, upper)
	local cfg = run.cfg
	local col = lower.departureCol
	local cx = FloorGen.SHAFT_X[col]
	local cz = FloorGen.SHAFT_Z
	local O = run.origin
	local y0 = lower.base
	local Hc = cfg.climb
	local S = Config.LedgeStep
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
	local ledgeStyle = { color = C(92, 70, 52), material = M.DiamondPlate }
	local ventStyle = { color = C(120, 124, 128), material = M.Metal }

	Builder.box(folder, L(-6, -1, -5.5), L(6, 0, 5.5), { color = C(40, 36, 32), material = M.Concrete })
	Builder.box(folder, L(-7, Hc + 14, -6.5), L(7, Hc + 15, 6.5), wallStyle)
	Builder.box(folder, L(-7, -1, 5.5), L(7, Hc + 15, 6.5), wallStyle)
	Builder.box(folder, L(-7, 14, -6.5), L(7, Hc, -5.5), wallStyle)

	local holes = { [1] = {}, [-1] = {} }
	local lamps = {}
	local vents = 0
	local ventBoxes = {} -- the hollow inside each vent, sent to clients for the warning arrow
	for i = 1, k do
		local y = i * S
		local s = (i % 2 == 1) and 1 or -1
		Builder.box(folder, L(s * 1, y - 1, -3.5), L(s * 6, y, 5.5), ledgeStyle)

		local truss = Instance.new("TrussPart")
		truss.Size = V(2, S, 2)
		truss.CFrame = CFrame.new(L(0, y - S / 2, (i % 2 == 1) and 1 or -1))
		truss.Anchored = true
		truss.Color = C(120, 64, 36)
		truss.Material = M.CorrodedMetal
		truss.Parent = folder

		local lamp = Builder.box(folder, L(s * 3.5 - 0.5, y + 6.5, 5.3), L(s * 3.5 + 0.5, y + 7.1, 5.5), { color = C(60, 10, 10), material = M.SmoothPlastic, canCollide = false })
		local lampLight = Builder.light(lamp, C(255, 40, 30), 14, 1.4)
		lampLight.Enabled = false
		table.insert(lamps, { part = lamp, light = lampLight })

		if i < k and i % cfg.ventEvery == 0 then
			vents += 1
			table.insert(ventBoxes, { cf = CFrame.new(L(s * 8, y + 3, 2.5)), size = V(4, 6, 4) })
			table.insert(holes[s], { Z(0.5), Z(4.5), Y(y), Y(y + 6) })
			Builder.box(folder, L(s * 7, y - 1, 0.5), L(s * 10, y, 4.5), ventStyle)
			Builder.box(folder, L(s * 7, y + 6, 0.5), L(s * 10, y + 7, 4.5), ventStyle)
			Builder.box(folder, L(s * 6, y - 1, -0.5), L(s * 11, y + 7, 0.5), ventStyle)
			Builder.box(folder, L(s * 6, y - 1, 4.5), L(s * 11, y + 7, 5.5), ventStyle)
			Builder.box(folder, L(s * 10, y - 1, 0.5), L(s * 11, y + 7, 4.5), ventStyle)
			local strip = Builder.box(folder, L(s * 5.85, y + 6.15, 0.6), L(s * 5.95, y + 6.6, 4.4), { color = C(60, 255, 120), material = M.Neon, canCollide = false })
			Builder.light(strip, C(60, 255, 120), 8, 0.6)
		end
	end
	Builder.wallZ(folder, Z(-6.5), Z(6.5), X(6), X(7), Y(-1), Y(Hc + 15), holes[1], wallStyle)
	Builder.wallZ(folder, Z(-6.5), Z(6.5), X(-7), X(-6), Y(-1), Y(Hc + 15), holes[-1], wallStyle)
	Builder.box(folder, L(-6, Hc - 1, -5.5), L(6, Hc, -3.5), ledgeStyle)

	-- Cables and a couple of dim work lights so the climb is readable.
	for _, x in { -4.6, 4.6 } do
		Builder.box(folder, L(x - 0.1, 0, -4.9), L(x + 0.1, Hc + 14, -4.7), { color = C(20, 20, 20), canCollide = false, shadow = false })
	end
	for _, y in { 2, Hc + 8 } do
		local bulb = Builder.box(folder, L(-0.4, y + 9, 5.1), L(0.4, y + 9.6, 5.5), { color = C(255, 220, 160), material = M.Neon, canCollide = false })
		Builder.light(bulb, C(255, 200, 140), 22, 0.7)
	end

	-- The car that races through the shaft.
	local car = Instance.new("Model")
	car.Name = "ShaftCar"
	local body = Builder.part(car, CFrame.new(L(0, -60, 0)), V(11.6, 12, 10.6), { color = C(58, 40, 34), material = M.DiamondPlate, canCollide = false, name = "Body" })
	local top = Builder.part(car, CFrame.new(L(0, -53.8, 0)), V(3, 0.6, 3), { color = C(255, 40, 30), material = M.Neon, canCollide = false })
	Builder.light(top, C(255, 40, 30), 26, 2)
	local bottom = Builder.part(car, CFrame.new(L(0, -66.2, 0)), V(3, 0.6, 3), { color = C(255, 40, 30), material = M.Neon, canCollide = false })
	Builder.light(bottom, C(255, 40, 30), 26, 2)
	for _, x in { -5.82, 5.82 } do
		for _, y in { -3, 0, 3 } do
			Builder.part(car, CFrame.new(L(x, -60 + y, 0)), V(0.1, 0.4, 10.4), { color = C(30, 30, 30), canCollide = false })
		end
	end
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
		rumble = rumble,
		warnSound = warnSound,
		lamps = lamps,
		vents = vents,
		ventBoxes = ventBoxes,
		active = false,
	}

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
		run:notifyFloor(lower, "The shaft is open! Climb up, and hide in the green vents when you hear breathing!", C(120, 255, 140))
		Shaft.start(seg)
		run:refreshHud()
	end)
	seg.prompt = prompt

	return seg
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
	seg.car.CFrame = CFrame.new(base + V(0, startY, 0))
	seg.rumble:Play()
	local t0 = os.clock()
	while true do
		local a = math.min((os.clock() - t0) / dur, 1)
		local y = startY + (endY - startY) * a
		seg.car.CFrame = CFrame.new(base + V(0, y, 0))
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
	seg.car.CFrame = CFrame.new(base + V(0, -60, 0))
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
