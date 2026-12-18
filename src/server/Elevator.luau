--[[
	Elevator visits on a floor.

	Pressing the call button (players get one press per floor; NPCs press it too)
	brings a car to door A or B. While it comes, it makes a sound:
	  normal  elevator music, then a ding; doors stay open and anyone inside rides
	          up one floor.
	  scary   a deep breathing rumble; the doors burst open on a mouth full of teeth
	          and everyone standing in front of the doors (or inside) is eaten.
	Listening for the difference is the whole trick.
]]

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage.Shared.Config)
local Audio = require(ReplicatedStorage.Shared.Audio)
local Builder = require(script.Parent.Builder)
local Props = require(script.Parent.Props)
local Shaft = require(script.Parent.Shaft)
local FloorGen = require(script.Parent.FloorGen)
local Remotes = require(script.Parent.Remotes)

local Elevator = {}

local V = Vector3.new
local C = Color3.fromRGB
local M = Enum.Material

local function buildCar(floor, slot, kind)
	local w = floor.w
	local cx = slot.cx
	local cz = FloorGen.CAR_Z
	local model = Instance.new("Model")
	model.Name = kind == "scary" and "ScaryCar" or "Car"
	local origin = CFrame.new(w(cx, 0, cz))
	local root = Builder.part(model, origin * CFrame.new(0, -0.2, 0), V(9.4, 0.4, 9.6), { color = C(80, 80, 84), material = M.DiamondPlate, name = "Root" })
	local function part(off, size, color, mat, extra)
		local style = { color = color, material = mat }
		for k2, v2 in extra or {} do
			style[k2] = v2
		end
		return Builder.part(model, origin * CFrame.new(off), size, style)
	end
	local wallColor = kind == "scary" and C(46, 8, 10) or C(126, 86, 54)
	local wallMat = kind == "scary" and M.Slate or M.Wood
	part(V(-4.75, 5, 0), V(0.3, 10, 9.6), wallColor, wallMat)
	part(V(4.75, 5, 0), V(0.3, 10, 9.6), wallColor, wallMat)
	part(V(0, 5, 4.85), V(9.8, 10, 0.3), wallColor, wallMat)
	part(V(0, 10.2, 0), V(9.8, 0.4, 9.8), C(60, 60, 62), M.Metal)
	local lamp = part(V(0, 9.95, 0), V(4, 0.1, 4), kind == "scary" and C(255, 30, 30) or C(255, 230, 190), M.Neon, { canCollide = false })
	Builder.light(lamp, kind == "scary" and C(255, 30, 30) or C(255, 220, 170), 16, kind == "scary" and 2.2 or 1.4)

	if kind == "normal" then
		part(V(0, 3.4, 4.55), V(8, 0.3, 0.3), C(170, 160, 120), M.Metal)
		part(V(0, 6.5, 4.68), V(6, 4, 0.05), C(170, 190, 200), M.Glass, { reflectance = 0.4 })
		part(V(4.55, 4.5, -3.4), V(0.12, 2.6, 1), C(150, 150, 150), M.Metal)
		for i = 0, 3 do
			part(V(4.48, 3.6 + i * 0.6, -3.4), V(0.05, 0.3, 0.3), C(255, 200, 80), M.Neon, { canCollide = false })
		end
	else
		CollectionService:AddTag(lamp, "Flicker")
		local maw = Props.mesh("ElevatorMaw", model, origin * CFrame.new(0, 0, -4.3))
		if not maw then
			-- Part-built mouth: rows of teeth around the opening, eyes in the dark.
			local tooth = { color = C(226, 214, 170), material = M.SmoothPlastic, canCollide = false }
			for i = -3, 3 do
				local s = 1 + (math.abs(i) % 2) * 0.4
				Builder.part(model, origin * CFrame.new(i * 1.25, 9.7, -4.4) * CFrame.Angles(0, 0, math.rad(45)), V(s, s, 0.5), tooth)
				Builder.part(model, origin * CFrame.new(i * 1.25 + 0.6, 0.3, -4.4) * CFrame.Angles(0, 0, math.rad(45)), V(s * 0.9, s * 0.9, 0.5), tooth)
			end
			for _, sx in { -1, 1 } do
				for j = 1, 5 do
					Builder.part(model, origin * CFrame.new(sx * 4.5, 1 + j * 1.6, -4.4) * CFrame.Angles(0, 0, math.rad(45)), V(1.1, 1.1, 0.5), tooth)
				end
			end
			part(V(0, 9.9, -4.3), V(9.4, 0.8, 0.6), C(120, 18, 28), M.SmoothPlastic, { canCollide = false })
			part(V(0, 0.1, -4.3), V(9.4, 0.4, 0.6), C(120, 18, 28), M.SmoothPlastic, { canCollide = false })
			for _, sx in { -2.2, 2.2 } do
				local eye = Builder.ball(model, (origin * CFrame.new(sx, 7, 3.6)).Position, 1.8, { color = C(255, 210, 40), material = M.Neon, canCollide = false })
				Builder.light(eye, C(255, 200, 40), 8, 1.5)
				part(V(sx, 7, 2.7), V(0.35, 1.5, 0.2), C(5, 5, 5), M.SmoothPlastic, { canCollide = false })
			end
			part(V(0, 0.3, 1), V(4, 0.8, 6), C(170, 60, 80), M.SmoothPlastic, { canCollide = false })
		end
	end
	Builder.weldTo(model, root)
	return { model = model, root = root, final = root.CFrame, cx = cx }
end

local function inBox(pos: Vector3, minV: Vector3, maxV: Vector3)
	return pos.X >= minV.X and pos.X <= maxV.X and pos.Y >= minV.Y and pos.Y <= maxV.Y and pos.Z >= minV.Z and pos.Z <= maxV.Z
end

local function carBox(floor, slot)
	local w = floor.w
	return w(slot.cx - 4.4, -1, 11.1), w(slot.cx + 4.4, 9, 20.8)
end

local function dangerBox(floor, slot)
	local w = floor.w
	return w(slot.cx - 5.5, -1, 1.5), w(slot.cx + 5.5, 10, 20.8)
end

local GLITCH_TEXT = { "?", "!!", "X", "--", "13", "#", "0", "??" }

-- Blinks the floor indicator while a car comes. Past `glitchAt` seconds (the
-- evil car only) it stutters red with garbage, like the display is breaking.
local function blinkIndicator(slot, seconds, glitchAt: number?, rng: Random)
	task.spawn(function()
		local label = slot.indicator
		local base, baseColor = label.Text, label.TextColor3
		local t0 = os.clock()
		local on = false
		while os.clock() - t0 < seconds do
			local t = os.clock() - t0
			if glitchAt and t >= glitchAt then
				label.Text = GLITCH_TEXT[rng:NextInteger(1, #GLITCH_TEXT)]
				label.TextColor3 = rng:NextNumber() < 0.7 and C(255, 30, 20) or baseColor
				task.wait(rng:NextNumber(0.05, 0.2))
			else
				on = not on
				label.Text = on and "v" or base
				task.wait(0.35)
			end
		end
		label.Text = base
		label.TextColor3 = baseColor
	end)
end

-- Players on this floor who are still in the game.
local function onFloor(run, floor)
	local list = {}
	for player, st in run.players do
		if st.floor == floor.index and st.alive and not st.escaped then
			table.insert(list, player)
		end
	end
	return list
end

local function tellFloor(run, floor, ...)
	for _, player in onFloor(run, floor) do
		Remotes.Dread:FireClient(player, ...)
	end
end

-- Moves both doors of a slot to `fraction` open (0 shut, 1 open), pushed `push` studs out into the hall.
local function setDoors(slot, fraction, push, t, style)
	local out = CFrame.new(0, 0, 0) -- doors face the hall along -Z (see FloorGen.buildDoorPair)
	if push ~= 0 then
		out = CFrame.new(0, 0, -push)
	end
	local info = TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(slot.l, info, { CFrame = out * slot.closedL:Lerp(slot.openL, fraction) }):Play()
	TweenService:Create(slot.r, info, { CFrame = out * slot.closedR:Lerp(slot.openR, fraction) }):Play()
end

--[[
	The evil car's approach. For the first seconds only the breathing gives it
	away; then the floor starts to tell everyone: a heartbeat, stuttering lights
	and a glitching indicator (client side, "evil elevator build-up"), it slams
	into the doors twice, prises them open a crack to show red light, snaps them
	shut, and the breathing and lights die for a beat of silence before the
	doors burst open. Returns false if the run ended meanwhile.
]]
local function buildUp(floor, slot, approach)
	local run = floor.run
	local B = Config.EvilBuildUp
	local T = Config.ElevatorApproachTime
	local t0 = os.clock()
	local function untilT(t)
		local left = t - (os.clock() - t0)
		if left > 0 then
			task.wait(left)
		end
		return not run.ended
	end
	local doorPos = (slot.closedL.Position + slot.closedR.Position) / 2
	local spill = Builder.part(floor.folder, CFrame.new(doorPos + V(0, 0, 1.2)), V(1, 1, 1), { transparency = 1, canCollide = false, name = "EvilSpill" })
	local spillLight = Builder.light(spill, C(255, 30, 20), 18, 0)
	local function finish()
		spill:Destroy()
		setDoors(slot, 0, 0, 0.1)
	end

	-- the breathing swells as it comes
	approach.Volume = 1.5
	TweenService:Create(approach, TweenInfo.new(B.shut, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Volume = 5 }):Play()

	if not untilT(B.dread) then
		return finish()
	end
	tellFloor(run, floor, "start", doorPos, floor.hallLights, B.shut - B.dread)
	for i, at in B.bangs do
		if not untilT(at) then
			return finish()
		end
		Audio.oneShot3D(spill, Config.Sounds.DoorBang, 2.5 + i, 4, 120)
		tellFloor(run, floor, "bang", doorPos, i / #B.bangs)
		setDoors(slot, 0, 0.35 + 0.15 * i, 0.05)
		task.delay(0.08, setDoors, slot, 0, 0, 0.35, Enum.EasingStyle.Elastic)
	end
	if not untilT(B.crack) then
		return finish()
	end
	Audio.oneShot3D(spill, Config.Sounds.DoorCreak, 3, 4, 100)
	setDoors(slot, 0.12, 0, B.shut - B.crack - 0.05, Enum.EasingStyle.Sine)
	TweenService:Create(spillLight, TweenInfo.new(0.3), { Brightness = 4 }):Play()
	if not untilT(B.shut) then
		return finish()
	end
	-- snap shut: then nothing at all, for a moment
	setDoors(slot, 0, 0, 0.06)
	Audio.oneShot3D(spill, Config.Sounds.DoorBang, 2, 4, 100)
	approach:Stop()
	spillLight.Brightness = 0
	tellFloor(run, floor, "blackout", doorPos)
	if not untilT(T) then
		return finish()
	end
	spill:Destroy()
	tellFloor(run, floor, "burst", doorPos)
	return true
end

local function depart(car, dy)
	local tween = TweenService:Create(car.root, TweenInfo.new(3, Enum.EasingStyle.Sine, Enum.EasingDirection.In), { CFrame = car.final + V(0, dy, 0) })
	tween:Play()
	task.delay(3.2, function()
		car.model:Destroy()
	end)
end

local function visit(floor, slot, kind, isNpcCall)
	local run = floor.run
	slot.inUse = true
	local car = buildCar(floor, slot, kind)
	-- move the whole model: setting only the root while it is outside workspace re-bases the welds
	car.model:PivotTo(car.model:GetPivot() + V(0, 24, 0))
	car.model.Parent = floor.folder

	local approach = Audio.make3D(car.root, kind == "scary" and Config.Sounds.ScaryApproach or Config.Sounds.ElevatorMusic, kind == "scary" and 3.5 or 1.2, true, 150)
	approach:Play()
	blinkIndicator(slot, Config.ElevatorApproachTime, kind == "scary" and Config.EvilBuildUp.dread or nil, run.rng)
	TweenService:Create(car.root, TweenInfo.new(Config.ElevatorApproachTime, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { CFrame = car.final }):Play()
	if kind == "scary" then
		buildUp(floor, slot, approach)
	else
		task.wait(Config.ElevatorApproachTime)
	end
	if run.ended then
		car.model:Destroy()
		return
	end

	if kind == "normal" then
		Audio.oneShot3D(car.root, Config.Sounds.Ding, 2, 4)
		task.wait(0.5)
		Audio.oneShot3D(car.root, Config.Sounds.DoorOpen, 1.2, 4)
		Shaft.slideDoor(slot, true, 1)
		task.wait(1)
		-- NPCs who were waiting step in.
		for _, npc in floor.npcs do
			if npc:GetAttribute("WaitingFor") == slot.name then
				local hum = npc:FindFirstChildOfClass("Humanoid")
				if hum then
					hum:MoveTo(floor.w(slot.cx + run.rng:NextNumber(-2, 2), 0, 17))
				end
			end
		end
		task.wait(Config.DoorOpenTime)
		Shaft.slideDoor(slot, false, 1.2)
		task.wait(1.3)
		approach:Stop()
		local a, b = carBox(floor, slot)
		local riders = {}
		for player, st in run.players do
			local root = Shaft.rootOf(player)
			if root and st.alive and not st.escaped and inBox(root.Position, a, b) then
				table.insert(riders, player)
			end
		end
		for i = #floor.npcs, 1, -1 do
			local npc = floor.npcs[i]
			local r = npc:FindFirstChild("HumanoidRootPart")
			if r and inBox(r.Position, a, b) then
				table.remove(floor.npcs, i)
				npc:Destroy()
			end
		end
		if #riders > 0 then
			task.spawn(function()
				run:ridePlayers(floor, slot.name, riders)
			end)
		end
		depart(car, 26)
	else
		approach:Stop()
		Audio.oneShot3D(car.root, Config.Sounds.ScaryRoar, 4, 6, 160)
		Shaft.slideDoor(slot, true, 0.22)
		local a, b = dangerBox(floor, slot)
		local t0 = os.clock()
		-- the mouth stays open long enough to see (and to be eaten by)
		while os.clock() - t0 < Config.ScaryOpenTime do
			for player, st in run.players do
				local root = Shaft.rootOf(player)
				if root and st.alive and not st.escaped and inBox(root.Position, a, b) then
					run:killPlayer(player, "elevator")
				end
			end
			for i = #floor.npcs, 1, -1 do
				local npc = floor.npcs[i]
				local r = npc:FindFirstChild("HumanoidRootPart")
				if r and inBox(r.Position, a, b) then
					table.remove(floor.npcs, i)
					run:eatNpc(npc, car.final.Position + V(0, 4, 2))
				end
			end
			task.wait(0.1)
		end
		Shaft.slideDoor(slot, false, 0.4)
		task.wait(0.5)
		depart(car, -30)
	end
	task.wait(3.2)
	slot.inUse = false
end

-- Returns ok, kind, slotName
function Elevator.call(floor, isNpcCall: boolean)
	local elev = floor.elev
	if elev.busy then
		return false
	end
	local run = floor.run
	local options = {}
	for name, slot in elev.slots do
		if not slot.inUse then
			table.insert(options, name)
		end
	end
	if #options == 0 then
		return false
	end
	elev.busy = true
	table.sort(options)
	local slotName = options[run.rng:NextInteger(1, #options)]
	local chance = run.cfg.scaryChance + (isNpcCall and 0.25 or 0)
	local kind = run.rng:NextNumber() < chance and "scary" or "normal"
	if run.forceKind then
		kind = run.forceKind
	end
	task.spawn(function()
		local ok, err = pcall(visit, floor, elev.slots[slotName], kind, isNpcCall)
		if not ok then
			warn("[Elevator] visit failed: " .. tostring(err))
		end
		elev.busy = false
	end)
	return true, kind, slotName
end

-- Riders from the floor below arrive here: the car is already in place, doors closed.
function Elevator.arrive(floor, slotName, players)
	local run = floor.run
	local slot = floor.elev.slots[slotName]
	if slot.inUse then
		slot = floor.elev.slots[slotName == "A" and "B" or "A"]
	end
	slot.inUse = true
	local car = buildCar(floor, slot, "normal")
	car.model.Parent = floor.folder
	for i, player in players do
		local char = player.Character
		if char then
			local offset = V(((i - 1) % 2) * 3 - 1.5, 3.5, math.floor((i - 1) / 2) * 3 - 1)
			char:PivotTo(CFrame.lookAt(car.final.Position + offset, car.final.Position + offset - V(0, 0, 10)))
		end
		run:setFloor(player, floor.index)
	end
	task.wait(1)
	Audio.oneShot3D(car.root, Config.Sounds.Ding, 2, 4)
	task.wait(0.4)
	Shaft.slideDoor(slot, true, 1)
	task.wait(Config.DoorOpenTime)
	Shaft.slideDoor(slot, false, 1.2)
	task.wait(1.3)
	depart(car, 26)
	task.wait(3.2)
	slot.inUse = false
end

return Elevator
