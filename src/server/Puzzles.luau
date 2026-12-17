--[[
	Every floor hides its crowbar behind one locked room. Three kinds of lock:
	  key    find the key somewhere on the floor
	  fuses  find N fuses and put them in the fuse box to power the door
	  code   read the notes to learn each digit, then use the keypad
	Progress is shared by the whole team.
]]

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Audio = require(ReplicatedStorage.Shared.Audio)
local Builder = require(script.Parent.Builder)
local Props = require(script.Parent.Props)

local Puzzles = {}

local V = Vector3.new
local C = Color3.fromRGB
local M = Enum.Material

local LABELS = { key = "STORAGE", fuses = "MAINTENANCE", code = "SECURITY" }
local ORDINAL = { "1st", "2nd", "3rd", "4th", "5th" }

local function sparkle(part, color)
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(color)
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(0.6, 1)
	pe.Rate = 5
	pe.Speed = NumberRange.new(1, 2)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Parent = part
	Builder.light(part, color, 8, 1.4)
end

local function pickSpot(room, rng, preferHigh)
	local spots = room.spots
	if #spots == 0 then
		return room.inside
	end
	local idx = rng:NextInteger(1, #spots)
	if preferHigh then
		for _ = 1, 6 do
			local i = rng:NextInteger(1, #spots)
			if spots[i].Y - room.cf.Position.Y > 1 then
				idx = i
				break
			end
		end
	end
	return table.remove(spots, idx)
end

local function makeItem(kind, parent, pos, rng, text)
	local m = Instance.new("Model")
	m.Name = kind
	local main
	local cf = CFrame.new(pos + V(0, 0.2, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	if kind == "Key" then
		local gold = { color = C(230, 180, 50), material = M.Metal, canCollide = false }
		main = Builder.part(m, cf * CFrame.new(0, 0.1, 0), V(1.6, 0.18, 0.25), gold)
		Builder.part(m, cf * CFrame.new(-0.95, 0.1, 0), V(0.7, 0.2, 0.7), gold)
		Builder.part(m, cf * CFrame.new(0.65, 0.1, 0.25), V(0.18, 0.18, 0.35), gold)
		Builder.part(m, cf * CFrame.new(0.35, 0.1, 0.25), V(0.18, 0.18, 0.3), gold)
		sparkle(main, C(255, 210, 80))
	elseif kind == "Fuse" then
		main = Builder.cylinder(m, cf * CFrame.new(0, 0.3, 0), 1.2, 0.5, { color = C(90, 255, 130), material = M.Neon, transparency = 0.15, canCollide = false })
		for _, x in { -0.65, 0.65 } do
			Builder.cylinder(m, cf * CFrame.new(x, 0.3, 0), 0.2, 0.6, { color = C(180, 180, 180), material = M.Metal, canCollide = false })
		end
		sparkle(main, C(90, 255, 130))
	elseif kind == "Note" then
		main = Builder.part(m, cf * CFrame.new(0, 0.05, 0), V(1.6, 0.06, 2), { color = C(236, 230, 205), canCollide = false })
		Builder.label(main, Enum.NormalId.Top, text or "?", { font = Enum.Font.PermanentMarker, color = C(30, 30, 120), stroke = 1, pps = 50 })
		sparkle(main, C(255, 255, 230))
	elseif kind == "Crowbar" then
		local mesh = Props.mesh("Crowbar", m, cf)
		if mesh then
			main = mesh:IsA("BasePart") and mesh or mesh:FindFirstChildWhichIsA("BasePart", true)
		else
			main = Builder.cylinder(m, cf * CFrame.new(0, 0.2, 0), 3.2, 0.25, { color = C(165, 28, 24), material = M.Metal, canCollide = false })
			Builder.part(m, cf * CFrame.new(1.75, 0.45, 0) * CFrame.Angles(0, 0, math.rad(50)), V(0.7, 0.22, 0.22), { color = C(150, 152, 156), material = M.Metal, canCollide = false })
			Builder.part(m, cf * CFrame.new(1.85, 0.8, 0) * CFrame.Angles(0, 0, math.rad(-20)), V(0.55, 0.2, 0.2), { color = C(150, 152, 156), material = M.Metal, canCollide = false })
			Builder.part(m, cf * CFrame.new(-1.7, 0.2, 0) * CFrame.Angles(0, 0, math.rad(-12)), V(0.4, 0.08, 0.3), { color = C(150, 152, 156), material = M.Metal, canCollide = false })
		end
		sparkle(main, C(255, 90, 70))
	end
	m.PrimaryPart = main
	m.Parent = parent
	return m, main
end

local function soundAt(floor, pos: Vector3, asset: string, volume: number?)
	local p = Builder.part(floor.folder, CFrame.new(pos), V(0.5, 0.5, 0.5), { transparency = 1, canCollide = false })
	Audio.oneShot3D(p, asset, volume or 1.5, 6)
	game:GetService("Debris"):AddItem(p, 6)
end

local function openDoor(pz)
	pz.doorOpen = true
	local door = pz.door
	door.CanCollide = false
	TweenService:Create(door, TweenInfo.new(1.4, Enum.EasingStyle.Quad), { CFrame = door.CFrame * CFrame.new(6, 0, 0) }):Play()
end

function Puzzles.setup(floor)
	local run = floor.run
	local cfg = run.cfg
	local rng = run.rng
	local th = cfg.theme

	local types = { "key", "fuses", "code" }
	local ptype = floor.index == 0 and "key" or types[rng:NextInteger(1, #types)]
	local lockedIdx = rng:NextInteger(1, #floor.rooms)
	local locked = floor.rooms[lockedIdx]
	local others = {}
	for i, r in floor.rooms do
		if i ~= lockedIdx then
			table.insert(others, r)
		end
	end
	for i = #others, 2, -1 do
		local j = rng:NextInteger(1, i)
		others[i], others[j] = others[j], others[i]
	end

	local label = LABELS[ptype]
	local pz = {
		type = ptype,
		label = label,
		lockedRoom = locked,
		doorOpen = false,
		hasCrowbar = false,
		hasKey = false,
		fusesNeeded = cfg.fuses,
		fusesFound = 0,
		fusesInserted = 0,
		code = "",
		found = {},
	}
	floor.puzzle = pz

	locked.brokenDoor:Destroy()
	pz.door = Builder.part(locked.folder, locked.doorCF, V(6, 9, 0.4), { color = th.door, material = th.doorMat, name = "LockedDoor" })
	local face = locked.south and Enum.NormalId.Back or Enum.NormalId.Front
	local sign = Builder.part(locked.folder, CFrame.new(locked.signPos), V(6, 1.4, 0.1), { color = C(26, 24, 22) })
	Builder.label(sign, face, label, { color = C(255, 210, 90) })
	local handle = Builder.part(locked.folder, locked.doorCF * CFrame.new(2.2, -0.5, locked.south and 0.3 or -0.3), V(0.3, 0.3, 0.3), { color = C(200, 180, 90), material = M.Metal })
	handle.Parent = pz.door

	local items = Instance.new("Folder")
	items.Name = "PuzzleItems"
	items.Parent = floor.folder
	local doorPrompt = Builder.prompt(pz.door, "Open", label, 0.3, 8)

	-- The crowbar waits inside the locked room.
	local crowbar, crowbarMain = makeItem("Crowbar", items, pickSpot(locked, rng, true), rng)
	local crowbarPrompt = Builder.prompt(crowbarMain, "Take", "Crowbar", 0.5, 9)
	crowbarPrompt.Triggered:Connect(function(player)
		if not run:isMember(player) or pz.hasCrowbar then
			return
		end
		pz.hasCrowbar = true
		soundAt(floor, crowbarMain.Position, Config.Sounds.CrowbarPickup)
		crowbar:Destroy()
		run:notifyFloor(floor, player.DisplayName .. " grabbed the CROWBAR! Pry open the OUT OF ORDER shaft door by the elevators.", C(255, 120, 90))
		run:refreshHud()
	end)

	-- Hallway wall position next to the locked door, for a fuse box or keypad.
	local sx = locked.doorX + ((locked.doorX > 0 and locked.south == false) and -4.5 or 4.5)
	local wallZ = locked.south and -9.8 or 9.8
	local panelCF = CFrame.new(floor.w(sx, 4.6, wallZ))

	if ptype == "key" then
		local key, keyMain = makeItem("Key", items, pickSpot(others[1], rng), rng)
		local p = Builder.prompt(keyMain, "Pick Up", "Key", 0.3, 9)
		p.Triggered:Connect(function(player)
			if not run:isMember(player) or pz.hasKey then
				return
			end
			pz.hasKey = true
			soundAt(floor, keyMain.Position, Config.Sounds.KeyPickup)
			key:Destroy()
			run:notifyFloor(floor, player.DisplayName .. " found the KEY! Unlock the " .. label .. " room.", C(255, 220, 90))
			run:refreshHud()
		end)
		doorPrompt.ActionText = "Unlock"
		doorPrompt.Triggered:Connect(function(player)
			if not run:isMember(player) or pz.doorOpen then
				return
			end
			if pz.hasKey then
				Audio.oneShot3D(pz.door, Config.Sounds.KeyPickup, 1.5, 4)
				openDoor(pz)
				doorPrompt.Enabled = false
				run:notifyFloor(floor, "The " .. label .. " room is open!", C(255, 220, 90))
				run:refreshHud()
			else
				run:notify(player, "Locked. Find the KEY somewhere on this floor.", C(255, 180, 80))
			end
		end)
	elseif ptype == "fuses" then
		for i = 1, pz.fusesNeeded do
			local room = others[(i - 1) % #others + 1]
			local fuse, fuseMain = makeItem("Fuse", items, pickSpot(room, rng), rng)
			local p = Builder.prompt(fuseMain, "Pick Up", "Fuse", 0.3, 9)
			p.Triggered:Connect(function(player)
				if not run:isMember(player) or not fuse.Parent then
					return
				end
				soundAt(floor, fuseMain.Position, Config.Sounds.KeyPickup)
				fuse:Destroy()
				pz.fusesFound += 1
				run:notifyFloor(floor, player.DisplayName .. " found a FUSE (" .. pz.fusesFound .. "/" .. pz.fusesNeeded .. ")", C(120, 255, 150))
				run:refreshHud()
			end)
		end
		local box = Builder.part(items, panelCF, V(2.4, 3, 0.5), { color = C(90, 96, 92), material = M.Metal, name = "FuseBox" })
		Builder.label(box, locked.south and Enum.NormalId.Back or Enum.NormalId.Front, "FUSES\n0/" .. pz.fusesNeeded, { color = C(255, 230, 80), font = Enum.Font.Arcade })
		local boxLabel = box:FindFirstChildOfClass("SurfaceGui"):FindFirstChildOfClass("TextLabel")
		local p = Builder.prompt(box, "Insert Fuses", "Fuse Box", 0.6, 8)
		doorPrompt.ActionText = "Open"
		doorPrompt.ObjectText = label .. " (no power)"
		doorPrompt.Triggered:Connect(function(player)
			if run:isMember(player) and not pz.doorOpen then
				run:notify(player, "No power. Put " .. pz.fusesNeeded .. " FUSES in the fuse box next to this door.", C(255, 180, 80))
			end
		end)
		p.Triggered:Connect(function(player)
			if not run:isMember(player) or pz.doorOpen then
				return
			end
			if pz.fusesFound > pz.fusesInserted then
				pz.fusesInserted = pz.fusesFound
				Audio.oneShot3D(box, Config.Sounds.FuseZap, 1.5, 4)
				boxLabel.Text = "FUSES\n" .. pz.fusesInserted .. "/" .. pz.fusesNeeded
			end
			if pz.fusesInserted >= pz.fusesNeeded then
				openDoor(pz)
				p.Enabled = false
				doorPrompt.Enabled = false
				boxLabel.Text = "POWER\nON"
				run:notifyFloor(floor, "Power is back! The " .. label .. " door opened.", C(120, 255, 150))
			else
				run:notify(player, "Need " .. (pz.fusesNeeded - pz.fusesInserted) .. " more FUSES.", C(255, 180, 80))
			end
			run:refreshHud()
		end)
	else -- code
		local digits = cfg.codeDigits
		for i = 1, digits do
			local d = tostring(rng:NextInteger(0, 9))
			pz.code ..= d
			pz.found[i] = false
			local room = others[(i - 1) % #others + 1]
			local note, noteMain = makeItem("Note", items, pickSpot(room, rng), rng, ORDINAL[i] .. " digit\n" .. d)
			local p = Builder.prompt(noteMain, "Read", "Note", 0.2, 9)
			p.Triggered:Connect(function(player)
				if not run:isMember(player) or pz.found[i] then
					return
				end
				pz.found[i] = true
				note:Destroy()
				run:notifyFloor(floor, player.DisplayName .. " found a note: the " .. ORDINAL[i] .. " digit is " .. d, C(200, 220, 255))
				run:refreshHud()
			end)
		end
		local pad = Builder.part(items, panelCF, V(1.6, 2.4, 0.4), { color = C(40, 42, 46), material = M.Metal, name = "Keypad" })
		Builder.label(pad, locked.south and Enum.NormalId.Back or Enum.NormalId.Front, "[ # ]\nCODE", { color = C(90, 255, 120), font = Enum.Font.Arcade, brightness = 2, lightInfluence = 0 })
		pz.keypad = pad
		local p = Builder.prompt(pad, "Enter Code", "Keypad", 0, 8)
		p.Triggered:Connect(function(player)
			if run:isMember(player) and not pz.doorOpen then
				run.remotes.OpenKeypad:FireClient(player, floor.index, digits)
			end
		end)
		doorPrompt.Triggered:Connect(function(player)
			if run:isMember(player) and not pz.doorOpen then
				run:notify(player, "Locked. Use the keypad next to the door.", C(255, 180, 80))
			end
		end)
		pz.keypadPrompt = p
		pz.doorPrompt = doorPrompt
	end
end

function Puzzles.submitCode(floor, player, code)
	local pz = floor.puzzle
	if not pz or pz.type ~= "code" or pz.doorOpen then
		return false
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root or (root.Position - pz.keypad.Position).Magnitude > 16 then
		return false
	end
	if tostring(code) == pz.code then
		openDoor(pz)
		pz.keypadPrompt.Enabled = false
		pz.doorPrompt.Enabled = false
		Audio.oneShot3D(pz.keypad, Config.Sounds.Ding, 1.5, 4)
		floor.run:notifyFloor(floor, "Code accepted! The SECURITY door opened.", C(120, 255, 150))
		floor.run:refreshHud()
		return true
	end
	return false
end

function Puzzles.codeDisplay(pz)
	local out = {}
	for i = 1, #pz.code do
		table.insert(out, pz.found[i] and pz.code:sub(i, i) or "_")
	end
	return table.concat(out, " ")
end

function Puzzles.objective(floor)
	local pz = floor.puzzle
	if not pz then
		return ""
	end
	local depDoor = floor.shaftDoors[floor.departureCol]
	if not pz.doorOpen then
		if pz.type == "key" then
			return pz.hasKey and ("Unlock the " .. pz.label .. " room") or ("Find the KEY to the " .. pz.label .. " room")
		elseif pz.type == "fuses" then
			if pz.fusesFound >= pz.fusesNeeded then
				return "Put the fuses in the fuse box by the " .. pz.label .. " door"
			end
			return "Find FUSES (" .. pz.fusesFound .. "/" .. pz.fusesNeeded .. ") to power the " .. pz.label .. " door"
		else
			return "Find the code notes (" .. Puzzles.codeDisplay(pz) .. ") and use the " .. pz.label .. " keypad"
		end
	elseif not pz.hasCrowbar then
		return "Grab the CROWBAR in the " .. pz.label .. " room"
	elseif not depDoor.opened then
		return "Pry open the OUT OF ORDER shaft door by the elevators"
	end
	return "Climb the shaft! Hide in a green vent when you hear breathing"
end

return Puzzles
