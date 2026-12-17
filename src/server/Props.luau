--[[
	Furniture and disrepair props.

	Each builder is f(parent, cf, theme, rng) where cf sits on the floor at the
	item's centre and the item's front faces cf's -Z. Builders return a list of
	world positions where a puzzle item could be hidden on or near them.

	If ServerStorage.Props holds a model with the matching Blender mesh name
	(imported from art/props), that mesh is used instead of the part version.
]]

local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")

local Builder = require(script.Parent.Builder)

local Props = {}

local V = Vector3.new
local C = Color3.fromRGB
local M = Enum.Material

local COL = {
	wood = C(110, 74, 44),
	dark = C(66, 44, 28),
	metal = C(150, 152, 156),
	rust = C(122, 62, 32),
	white = C(212, 210, 200),
	black = C(30, 30, 32),
	paper = C(228, 222, 200),
	concrete = C(128, 124, 118),
	concreteDark = C(84, 82, 78),
	red = C(165, 28, 24),
	green = C(62, 86, 64),
	gray = C(96, 100, 108),
	glass = C(170, 210, 225),
	screen = C(18, 22, 26),
	cardboard = C(150, 115, 75),
	dirt = C(40, 32, 26),
}
Props.COL = COL

local function rot(r: Vector3?)
	if not r then
		return CFrame.identity
	end
	return CFrame.Angles(math.rad(r.X), math.rad(r.Y), math.rad(r.Z))
end

local function P(m, cf, off, size, color, mat, r, extra)
	local style = { color = color, material = mat }
	if extra then
		for k, v in extra do
			style[k] = v
		end
	end
	return Builder.part(m, cf * CFrame.new(off) * rot(r), size, style)
end
Props.P = P

local function at(cf, x, y, z)
	return (cf * CFrame.new(x, y, z)).Position
end

local function model(parent, name)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

-- Clone an imported Blender mesh if it exists. Pivot is expected at bottom-centre, front = -Z.
function Props.mesh(name: string, parent: Instance, cf: CFrame)
	local folder = ServerStorage:FindFirstChild("Props")
	local src = folder and folder:FindFirstChild(name)
	if not src then
		return nil
	end
	local c = src:Clone()
	c:PivotTo(cf)
	c.Parent = parent
	return c
end

---------------------------------------------------------------- furniture

function Props.bed(parent, cf, th, rng)
	local m = model(parent, "Bed")
	P(m, cf, V(0, 0.75, 0), V(6, 1.5, 8), COL.dark, M.Wood)
	P(m, cf, V(0.3, 1.9, -0.2), V(5.6, 0.9, 7.4), th.bedding, M.Fabric, V(0, rng:NextNumber(-8, 8), 3))
	P(m, cf, V(0, 2.8, 3.85), V(6, 4, 0.5), COL.dark, M.Wood)
	P(m, cf, V(-1.4, 2.6, 2.6), V(2, 0.6, 1.3), COL.white, M.Fabric)
	P(m, cf, V(2.6, 0.3, -5), V(2, 0.6, 1.3), COL.white, M.Fabric, V(0, 30, 0))
	return { at(cf, 0, 2.6, -1), at(cf, 2.4, 0.2, -4.4) }
end

function Props.nightstand(parent, cf, th, rng)
	local m = model(parent, "Nightstand")
	P(m, cf, V(0, 1.25, 0), V(2.2, 2.5, 2), COL.dark, M.Wood)
	P(m, cf, V(0.7, 0.35, -1.6), V(0.7, 0.7, 1.4), COL.white, M.SmoothPlastic, V(90, 0, 30))
	return { at(cf, 0, 2.6, 0) }
end

function Props.sofa(parent, cf, th, rng)
	if Props.mesh("TornSofa", parent, cf) then
		return { at(cf, 1, 1.9, 0), at(cf, 2, 0.2, -3.5) }
	end
	local m = model(parent, "Sofa")
	local fab = th.sofa or COL.green
	P(m, cf, V(0, 0.8, 0), V(7, 1.6, 3), fab, M.Fabric)
	P(m, cf, V(0, 2.3, 1.2), V(7, 2.4, 0.8), fab, M.Fabric, V(-6, 0, 0))
	P(m, cf, V(-3.4, 1.2, 0), V(0.8, 2.4, 3), fab, M.Fabric)
	P(m, cf, V(3.4, 1.2, 0), V(0.8, 2.4, 3), fab, M.Fabric)
	P(m, cf, V(-1.5, 1.85, -0.2), V(2.6, 0.5, 2.2), fab, M.Fabric, V(0, 0, 3))
	P(m, cf, V(2.2, 0.3, -2.8), V(2.6, 0.5, 2.2), fab, M.Fabric, V(60, 20, 0))
	for i = 1, 3 do
		P(m, cf, V(rng:NextNumber(0.4, 2.4), 1.9, rng:NextNumber(-0.8, 0.4)), V(0.6, 0.4, 0.6), COL.white, M.Fabric)
	end
	return { at(cf, 1, 2, -0.2), at(cf, 2, 0.2, -3.5) }
end

function Props.tableTop(parent, cf, th, rng, w, d)
	w = w or 6
	d = d or 4
	local m = model(parent, "Table")
	local broken = rng:NextNumber() < 0.35
	local tilt = broken and 7 or 0
	P(m, cf, V(0, broken and 2.6 or 3, 0), V(w, 0.4, d), COL.wood, M.Wood, V(0, 0, tilt))
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local h = (broken and sx > 0) and 2.3 or 2.9
			P(m, cf, V(sx * (w / 2 - 0.4), h / 2, sz * (d / 2 - 0.4)), V(0.4, h, 0.4), COL.dark, M.Wood)
		end
	end
	return { at(cf, -w / 4, 3.4, 0), at(cf, w / 4, 0.2, d / 2 + 1) }
end

function Props.chair(parent, cf, th, rng, toppled)
	local m = model(parent, "Chair")
	if toppled == nil then
		toppled = rng:NextNumber() < 0.4
	end
	local base = toppled and cf * CFrame.new(0, 1, 0) * CFrame.Angles(math.rad(85), 0, 0) * CFrame.new(0, -1, 0) or cf
	P(m, base, V(0, 1.6, 0), V(1.8, 0.25, 1.8), COL.wood, M.Wood)
	P(m, base, V(0, 2.9, 0.8), V(1.8, 2.4, 0.2), COL.wood, M.Wood)
	for _, sx in { -0.75, 0.75 } do
		for _, sz in { -0.75, 0.75 } do
			P(m, base, V(sx, 0.75, sz), V(0.2, 1.5, 0.2), COL.dark, M.Wood)
		end
	end
	return {}
end

function Props.desk(parent, cf, th, rng)
	local m = model(parent, "Desk")
	P(m, cf, V(0, 3, 0), V(6, 0.3, 3), COL.dark, M.Wood)
	P(m, cf, V(2, 1.45, 0), V(1.8, 2.9, 2.8), COL.dark, M.Wood)
	P(m, cf, V(-2.8, 1.45, 0), V(0.3, 2.9, 2.8), COL.dark, M.Wood)
	if rng:NextNumber() < 0.5 then
		P(m, cf, V(-1, 3.9, 0.6), V(2, 1.4, 0.2), COL.black, M.SmoothPlastic)
	else
		P(m, cf, V(-1, 0.15, -2.4), V(2, 0.2, 1.4), COL.black, M.SmoothPlastic, V(0, 25, 0))
	end
	return { at(cf, 1.5, 3.3, -0.4), at(cf, -1.2, 0.2, 0) }
end

function Props.shelf(parent, cf, th, rng, w)
	w = w or 8
	local m = model(parent, "Shelf")
	for _, sx in { -1, 1 } do
		P(m, cf, V(sx * w / 2, 4, 0), V(0.3, 8, 2), COL.metal, M.Metal)
	end
	for i, y in { 0.4, 2.4, 4.4, 6.4 } do
		local tilt = (i == 3 and rng:NextNumber() < 0.4) and 8 or 0
		P(m, cf, V(0, y, 0), V(w, 0.2, 2), COL.metal, M.Metal, V(0, 0, tilt))
		for _ = 1, rng:NextInteger(0, 3) do
			local s = rng:NextNumber(0.8, 1.6)
			P(m, cf, V(rng:NextNumber(-w / 2 + 1, w / 2 - 1), y + s / 2 + 0.1, 0), V(s, s, s), COL.cardboard, M.Cardboard, V(0, rng:NextNumber(0, 40), 0))
		end
	end
	return { at(cf, rng:NextNumber(-w / 3, w / 3), 2.7, 0), at(cf, 0, 0.2, -1.8) }
end

function Props.bookshelf(parent, cf, th, rng, w)
	w = w or 8
	local m = model(parent, "Bookshelf")
	P(m, cf, V(0, 4, 0.8), V(w, 8, 0.3), COL.dark, M.Wood)
	for _, sx in { -1, 1 } do
		P(m, cf, V(sx * w / 2, 4, 0), V(0.3, 8, 2), COL.dark, M.Wood)
	end
	local colors = { C(120, 30, 30), C(30, 60, 110), C(40, 90, 50), C(150, 120, 40), C(80, 50, 90) }
	for _, y in { 0.3, 2.3, 4.3, 6.3 } do
		P(m, cf, V(0, y, 0), V(w, 0.2, 2), COL.dark, M.Wood)
		local x = -w / 2 + 0.6
		while x < w / 2 - 0.6 do
			if rng:NextNumber() < 0.75 then
				local h = rng:NextNumber(1.1, 1.6)
				P(m, cf, V(x, y + h / 2 + 0.1, 0.1), V(0.35, h, 1.4), colors[rng:NextInteger(1, #colors)], M.SmoothPlastic, V(0, 0, rng:NextNumber() < 0.1 and 20 or 0))
			end
			x += 0.4
		end
	end
	for _ = 1, 4 do
		P(m, cf, V(rng:NextNumber(-w / 2, w / 2), 0.2, rng:NextNumber(-3, -1.5)), V(1.4, 0.35, 1.1), colors[rng:NextInteger(1, #colors)], M.SmoothPlastic, V(0, rng:NextNumber(0, 180), 0))
	end
	return { at(cf, 0, 0.2, -2.2) }
end

function Props.lockers(parent, cf, th, rng)
	if Props.mesh("LockerBankDented", parent, cf) then
		return { at(cf, 0, 0.2, -2.5) }
	end
	local m = model(parent, "Lockers")
	for i = 0, 3 do
		local x = (i - 1.5) * 1.6
		local color = i == 1 and C(100, 80, 60) or C(62, 92, 120)
		P(m, cf, V(x, 3.25, 0), V(1.55, 6.5, 1.6), color, M.Metal)
		if i == 2 then
			P(m, cf, V(x - 1.2, 3.25, -1.1), V(1.5, 6.2, 0.1), color, M.Metal, V(0, -100, 0))
			P(m, cf, V(x, 3.25, -0.81), V(1.3, 6, 0.05), C(14, 14, 16), M.SmoothPlastic)
		end
	end
	return { at(cf, 0, 0.2, -2.5) }
end

function Props.schoolDesk(parent, cf, th, rng)
	local m = model(parent, "SchoolDesk")
	local toppled = rng:NextNumber() < 0.25
	local base = toppled and cf * CFrame.new(0, 1.2, 0) * CFrame.Angles(0, 0, math.rad(88)) * CFrame.new(0, -1.2, 0) or cf
	P(m, base, V(0, 2.6, 0), V(3, 0.2, 2), C(170, 140, 90), M.Wood)
	for _, sx in { -1.3, 1.3 } do
		P(m, base, V(sx, 1.25, 0), V(0.2, 2.5, 1.6), COL.metal, M.Metal)
	end
	P(m, base, V(0, 1.5, 1.8), V(1.8, 0.2, 1.6), C(60, 90, 140), M.SmoothPlastic)
	P(m, base, V(0, 2.5, 2.6), V(1.8, 1.8, 0.2), C(60, 90, 140), M.SmoothPlastic)
	return toppled and { at(cf, 0, 0.2, -1.6) } or { at(cf, 0, 2.8, 0) }
end

function Props.board(parent, cf, th, rng, text, white)
	local m = model(parent, "Board")
	P(m, cf, V(0, 6, 0), V(12.4, 5.4, 0.3), COL.dark, M.Wood)
	local face = P(m, cf, V(0, 6, -0.2), V(12, 5, 0.1), white and C(220, 222, 218) or C(30, 60, 42), M.SmoothPlastic)
	Builder.label(face, Enum.NormalId.Front, text, {
		font = Enum.Font.PermanentMarker,
		color = white and C(160, 20, 20) or C(235, 235, 225),
		stroke = 1,
		pps = 30,
	})
	return {}
end

function Props.hospitalBed(parent, cf, th, rng)
	if Props.mesh("HospitalBedRusty", parent, cf) then
		return { at(cf, 0, 2.6, 0) }
	end
	local m = model(parent, "HospitalBed")
	for _, sx in { -1.6, 1.6 } do
		P(m, cf, V(sx, 2, 0), V(0.2, 0.2, 7.2), COL.metal, M.Metal)
	end
	for _, sx in { -1.5, 1.5 } do
		for _, sz in { -3.3, 3.3 } do
			local short = sx > 0 and sz < 0
			P(m, cf, V(sx, short and 1.2 or 1, sz), V(0.2, short and 1.6 or 2, 0.2), COL.metal, M.Metal)
		end
	end
	P(m, cf, V(0, 2.4, 0.2), V(3, 0.6, 6.8), th.bedding, M.Fabric, V(0, 0, rng:NextNumber(-4, 4)))
	P(m, cf, V(0, 3, 3.6), V(3.4, 2.2, 0.2), COL.white, M.SmoothPlastic)
	P(m, cf, V(1.9, 1.3, -1), V(0.15, 2.4, 3.2), C(200, 205, 195), M.Fabric, V(14, 0, 0))
	return { at(cf, 0, 2.9, -1.5), at(cf, -2.4, 0.2, 2) }
end

function Props.ivStand(parent, cf, th, rng)
	local m = model(parent, "IVStand")
	local fallen = rng:NextNumber() < 0.4
	local base = fallen and cf * CFrame.Angles(math.rad(84), 0, 0) * CFrame.new(0, 0.2, 0) or cf
	P(m, base, V(0, 3, 0), V(0.2, 6, 0.2), COL.metal, M.Metal)
	P(m, base, V(0, 0.1, 0), V(1.6, 0.2, 1.6), COL.metal, M.Metal)
	P(m, base, V(0.4, 5.3, 0), V(0.7, 1.1, 0.3), C(220, 220, 170), M.Glass, nil, { transparency = 0.3 })
	return {}
end

function Props.curtain(parent, cf, th, rng, w)
	w = w or 8
	local m = model(parent, "Curtain")
	P(m, cf, V(0, 9, 0), V(w, 0.2, 0.2), COL.metal, M.Metal)
	local torn = rng:NextNumber() < 0.5
	P(m, cf, V(torn and -w / 4 or 0, 5.6, 0), V(torn and w / 2 or w, 6.6, 0.12), C(150, 180, 160), M.Fabric, nil, { transparency = 0.15 })
	if torn then
		P(m, cf, V(w / 4, 0.2, -0.8), V(w / 2, 0.15, 2), C(150, 180, 160), M.Fabric, V(0, 10, 0))
	end
	return {}
end

function Props.vending(parent, cf, th, rng)
	if Props.mesh("SmashedVendingMachine", parent, cf) then
		return { at(cf, 0.5, 0.2, -3) }
	end
	local m = model(parent, "Vending")
	local body = cf * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-5, 5)))
	P(m, body, V(0, 3.25, 0), V(3.2, 6.5, 2.8), COL.red, M.SmoothPlastic)
	P(m, body, V(-0.4, 3.6, -1.41), V(2, 4.6, 0.05), COL.screen, M.Glass)
	P(m, body, V(1.1, 4, -1.41), V(0.6, 1.6, 0.05), COL.metal, M.Metal)
	local snack = { C(220, 170, 30), C(40, 120, 200), C(60, 170, 70) }
	for i = 1, 6 do
		P(m, cf, V(rng:NextNumber(-1.5, 1.5), 0.1, rng:NextNumber(-3.5, -1.8)), V(0.3, 0.1, 0.5), snack[1 + i % 3], M.SmoothPlastic, V(0, rng:NextNumber(0, 180), 0))
	end
	return { at(cf, 0.5, 0.2, -3) }
end

function Props.fridge(parent, cf, th, rng)
	local m = model(parent, "Fridge")
	P(m, cf, V(0, 3.5, 0), V(3, 7, 2.8), COL.white, M.SmoothPlastic)
	P(m, cf, V(-1.9, 5, -1.9), V(0.2, 3.8, 2.8), COL.white, M.SmoothPlastic, V(0, -40, 0))
	P(m, cf, V(0, 5, -1.3), V(2.6, 3.6, 0.1), C(25, 30, 30), M.SmoothPlastic)
	return { at(cf, 0, 0.2, -2.6) }
end

function Props.counter(parent, cf, th, rng, w)
	w = w or 10
	local m = model(parent, "Counter")
	P(m, cf, V(0, 1.5, 0), V(w, 3, 2.4), COL.wood, M.Wood)
	P(m, cf, V(0, 3.15, 0), V(w + 0.2, 0.3, 2.6), C(160, 160, 155), M.Marble)
	for _ = 1, 3 do
		P(m, cf, V(rng:NextNumber(-w / 2 + 1, w / 2 - 1), 3.5, rng:NextNumber(-0.6, 0.6)), V(0.6, 0.6, 0.6), C(rng:NextInteger(100, 200), 90, 70), M.SmoothPlastic)
	end
	return { at(cf, rng:NextNumber(-w / 3, w / 3), 3.5, 0) }
end

function Props.tv(parent, cf, th, rng)
	local m = model(parent, "TV")
	P(m, cf, V(0, 1, 0), V(5, 2, 1.8), COL.dark, M.Wood)
	local screen = P(m, cf, V(0, 3.6, 0), V(4.6, 2.8, 0.3), COL.black, M.SmoothPlastic, V(0, 0, rng:NextNumber(-6, 6)))
	P(m, cf, V(0.6, 3.6, -0.17), V(0.08, 2.4, 0.02), C(120, 120, 120), M.Glass, V(0, 0, 35), { canCollide = false })
	return { at(cf, 1.6, 2.2, 0) }, screen
end

function Props.washer(parent, cf, th, rng)
	local m = model(parent, "Washer")
	P(m, cf, V(0, 1.7, 0), V(3, 3.4, 3), COL.white, M.SmoothPlastic)
	Builder.cylinder(m, cf * CFrame.new(0, 1.7, -1.5) * CFrame.Angles(0, math.rad(90), 0), 0.2, 1.8, { color = C(30, 40, 50), material = M.Glass })
	return { at(cf, 0, 3.6, 0) }
end

function Props.copier(parent, cf, th, rng)
	local m = model(parent, "Copier")
	P(m, cf, V(0, 1.75, 0), V(3.5, 3.5, 2.5), C(190, 190, 185), M.SmoothPlastic)
	P(m, cf, V(0, 3.6, 0.3), V(3.2, 0.2, 1.8), C(60, 60, 60), M.SmoothPlastic)
	for _ = 1, 5 do
		P(m, cf, V(rng:NextNumber(-3, 3), 0.05, rng:NextNumber(-4, -1.5)), V(0.85, 0.02, 1.1), COL.paper, M.SmoothPlastic, V(0, rng:NextNumber(0, 180), 0))
	end
	return { at(cf, 0, 3.8, 0) }
end

function Props.waterCooler(parent, cf, th, rng)
	local m = model(parent, "WaterCooler")
	P(m, cf, V(0, 1.6, 0), V(1.4, 3.2, 1.4), COL.white, M.SmoothPlastic)
	Builder.cylinder(m, cf * CFrame.new(0, 4, 0) * CFrame.Angles(0, 0, math.rad(90)), 1.6, 1.2, { color = C(120, 170, 220), material = M.Glass, transparency = 0.4 })
	return {}
end

function Props.cubicle(parent, cf, th, rng)
	if Props.mesh("CollapsedCubicle", parent, cf) then
		return { at(cf, 0, 2.6, 1), at(cf, 1, 0.2, -1) }
	end
	local m = model(parent, "Cubicle")
	P(m, cf, V(0, 2.5, 2.9), V(6, 5, 0.3), C(96, 100, 108), M.Fabric)
	P(m, cf, V(-2.9, 2.5, 0), V(0.3, 5, 6), C(96, 100, 108), M.Fabric)
	P(m, cf, V(0.5, 1.5, -2.8), V(6, 5, 0.3), C(96, 100, 108), M.Fabric, V(62, 0, 8))
	P(m, cf, V(0, 2.6, 1.7), V(5.4, 0.2, 2.2), COL.dark, M.Wood, V(0, 0, -5))
	return { at(cf, 0.5, 2.9, 1.7), at(cf, 1, 0.2, -1) }
end

function Props.plant(parent, cf, th, rng)
	if Props.mesh("DeadPlant", parent, cf) then
		return {}
	end
	local m = model(parent, "Plant")
	Builder.cylinder(m, cf * CFrame.new(0, 0.7, 0) * CFrame.Angles(0, 0, math.rad(90)), 1.4, 1.3, { color = C(150, 80, 52), material = M.Slate })
	for i = 1, 3 do
		P(m, cf, V(0, 2.2, 0), V(0.12, 2.6, 0.12), C(112, 88, 46), M.Wood, V(rng:NextNumber(-25, 25), i * 60, rng:NextNumber(-25, 25)))
	end
	return {}
end

function Props.crates(parent, cf, th, rng)
	local m = model(parent, "Crates")
	local n = rng:NextInteger(2, 4)
	local spots = {}
	for i = 1, n do
		local s = rng:NextNumber(1.6, 2.6)
		local off = V(rng:NextNumber(-1.5, 1.5), 0, rng:NextNumber(-1.5, 1.5))
		local y = (i == n and n > 2) and s * 1.5 or s / 2
		P(m, cf, off + V(0, y, 0), V(s, s, s), COL.cardboard, M.Cardboard, V(0, rng:NextNumber(0, 60), 0))
		table.insert(spots, at(cf, off.X, y + s / 2 + 0.1, off.Z))
	end
	return spots
end

function Props.rubble(parent, cf, th, rng, scale)
	scale = scale or 1
	if Props.mesh("RubblePile", parent, cf) then
		return { at(cf, 2.5, 0.2, 2.5) }
	end
	local m = model(parent, "Rubble")
	for _ = 1, math.floor(10 * scale) do
		local r = rng:NextNumber(0, 2.6 * scale)
		local a = rng:NextNumber(0, math.pi * 2)
		local s = V(rng:NextNumber(0.4, 1.3), rng:NextNumber(0.3, 0.9), rng:NextNumber(0.4, 1.2)) * scale
		local y = (1 - r / (2.6 * scale)) * 1.2 * scale * rng:NextNumber(0.3, 1) + s.Y / 2
		P(m, cf, V(math.cos(a) * r, y, math.sin(a) * r), s, rng:NextNumber() < 0.6 and COL.concrete or COL.concreteDark, M.Concrete, V(rng:NextNumber(-30, 30), rng:NextNumber(0, 360), rng:NextNumber(-30, 30)))
	end
	P(m, cf, V(0.4, 1.2 * scale, 0.2), V(0.15, 3 * scale, 0.15), COL.rust, M.CorrodedMetal, V(30, 20, 15))
	return { at(cf, 2.8 * scale, 0.2, 0) }
end

function Props.reception(parent, cf, th, rng)
	if Props.mesh("BrokenReceptionDesk", parent, cf) then
		return { at(cf, -1.5, 4.1, 0) }
	end
	local m = model(parent, "Reception")
	P(m, cf, V(-2, 2, -1.2), V(4.4, 4, 0.3), COL.wood, M.Wood)
	P(m, cf, V(2.4, 1, -1.2), V(3.6, 2, 0.3), COL.wood, M.Wood, V(0, 0, -6))
	P(m, cf, V(-2, 4.1, 0), V(4.6, 0.25, 2.6), COL.dark, M.Wood)
	P(m, cf, V(2.4, 3.6, 0), V(3.8, 0.25, 2.6), COL.dark, M.Wood, V(0, 0, -10))
	for _, sx in { -4.3, 4.3 } do
		P(m, cf, V(sx, 2, 0), V(0.3, 4, 2.6), COL.wood, M.Wood)
	end
	for _ = 1, 6 do
		P(m, cf, V(rng:NextNumber(-5, 5), 0.05, rng:NextNumber(-4, -1.6)), V(0.85, 0.02, 1.1), COL.paper, M.SmoothPlastic, V(0, rng:NextNumber(0, 180), 0))
	end
	return { at(cf, -1.5, 4.4, 0) }
end

function Props.bench(parent, cf, th, rng)
	local m = model(parent, "Bench")
	P(m, cf, V(0, 1.6, 0), V(6, 0.3, 1.6), COL.wood, M.Wood, V(0, 0, rng:NextNumber() < 0.3 and 8 or 0))
	for _, sx in { -2.6, 2.6 } do
		P(m, cf, V(sx, 0.75, 0), V(0.3, 1.5, 1.4), COL.metal, M.Metal)
	end
	return { at(cf, 0, 0.2, -1.4) }
end

function Props.operatingTable(parent, cf, th, rng)
	local m = model(parent, "OperatingTable")
	P(m, cf, V(0, 2.2, 0), V(2.6, 0.4, 7), C(170, 175, 170), M.Metal)
	P(m, cf, V(0, 1, 0), V(0.8, 2, 0.8), COL.metal, M.Metal)
	local lamp = Builder.cylinder(m, cf * CFrame.new(0, 10.4, 0) * CFrame.Angles(0, 0, math.rad(90)), 0.6, 3, { color = C(220, 230, 220), material = M.Neon })
	Builder.light(lamp, C(200, 255, 220), 14, 0.8)
	CollectionService:AddTag(lamp, "Flicker")
	P(m, cf, V(0, 12.3, 0), V(0.2, 3, 0.2), COL.metal, M.Metal)
	return { at(cf, 0, 2.6, 2) }
end

function Props.armchair(parent, cf, th, rng)
	local m = model(parent, "Armchair")
	local fab = th.sofa or C(90, 60, 50)
	P(m, cf, V(0, 0.8, 0), V(3, 1.6, 3), fab, M.Fabric)
	P(m, cf, V(0, 2.2, 1.2), V(3, 2.6, 0.6), fab, M.Fabric)
	P(m, cf, V(-1.5, 1.4, 0), V(0.5, 1.6, 3), fab, M.Fabric)
	P(m, cf, V(1.5, 1.4, 0), V(0.5, 1.6, 3), fab, M.Fabric)
	return { at(cf, 0, 1.8, -0.4) }
end

---------------------------------------------------------------- disrepair

function Props.puddle(parent, pos: Vector3, rng)
	local s = rng:NextNumber(3, 7)
	Builder.part(parent, CFrame.new(pos + V(0, 0.03, 0)) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), V(s, 0.05, s * rng:NextNumber(0.5, 0.9)), {
		color = C(22, 28, 34),
		material = M.Glass,
		reflectance = 0.25,
		transparency = 0.2,
		canCollide = false,
		shadow = false,
	})
end

function Props.papers(parent, pos: Vector3, rng, n)
	for _ = 1, n or 5 do
		Builder.part(parent, CFrame.new(pos + V(rng:NextNumber(-4, 4), 0.03, rng:NextNumber(-4, 4))) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), V(0.85, 0.02, 1.1), {
			color = COL.paper,
			canCollide = false,
			shadow = false,
		})
	end
end

-- A tile hanging from the ceiling (top of the prop at cf).
function Props.hangingPanel(parent, cf, rng)
	if Props.mesh("HangingCeilingPanel", parent, cf) then
		return
	end
	local m = model(parent, "HangingPanel")
	P(m, cf, V(0.8, -1.1, -0.6), V(2.1, 0.12, 2.1), C(196, 186, 160), M.Plaster, V(-55, 0, 0), { canCollide = false })
	P(m, cf, V(-0.7, -1.6, 0.4), V(0.06, 3.2, 0.06), C(25, 25, 25), M.SmoothPlastic, V(6, 0, 4), { canCollide = false })
	P(m, cf, V(-0.9, -1.3, 0.2), V(0.06, 2.6, 0.06), C(200, 165, 40), M.SmoothPlastic, V(-5, 0, -6), { canCollide = false })
	local spark = Builder.ball(m, (cf * CFrame.new(-0.5, -3.2, 0.6)).Position, 0.2, { color = C(255, 160, 60), material = M.Neon, canCollide = false })
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(C(255, 200, 90))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new(0.12, 0)
	pe.Lifetime = NumberRange.new(0.3, 0.6)
	pe.Rate = 6
	pe.Speed = NumberRange.new(4, 8)
	pe.SpreadAngle = Vector2.new(60, 60)
	pe.Acceleration = V(0, -30, 0)
	pe.Parent = spark
end

function Props.fallenTile(parent, pos: Vector3, rng)
	Builder.part(parent, CFrame.new(pos + V(0, 0.6, 0)) * CFrame.Angles(math.rad(rng:NextNumber(10, 35)), rng:NextNumber(0, 3), 0), V(4, 0.2, 4), {
		color = C(196, 186, 160),
		material = M.Plaster,
	})
end

-- Zig-zag crack on a wall. cf: on the wall surface, -Z pointing out of the wall.
function Props.crack(parent, cf, rng)
	local p = cf
	for _ = 1, rng:NextInteger(3, 5) do
		local len = rng:NextNumber(1, 2.6)
		local ang = rng:NextNumber(-60, 60)
		local seg = p * CFrame.Angles(0, 0, math.rad(ang))
		Builder.part(parent, seg * CFrame.new(0, -len / 2, -0.03), V(0.14, len, 0.06), {
			color = C(28, 24, 22),
			canCollide = false,
			shadow = false,
		})
		p = seg * CFrame.new(0, -len, 0) * CFrame.Angles(0, 0, math.rad(-ang))
	end
end

-- Red spray-painted warning on a wall. cf: on the wall, -Z out of the wall.
function Props.graffiti(parent, cf, text, w, h)
	local p = Builder.part(parent, cf * CFrame.new(0, 0, -0.06), V(w or 8, h or 3, 0.05), {
		transparency = 1,
		canCollide = false,
		shadow = false,
	})
	Builder.label(p, Enum.NormalId.Front, text, {
		font = Enum.Font.PermanentMarker,
		color = C(170, 20, 20),
		stroke = 1,
		pps = 30,
		lightInfluence = 0.8,
	})
	return p
end

function Props.boardedWindow(parent, cf, rng)
	-- cf: centre of the window on the wall, -Z points into the room.
	Builder.part(parent, cf * CFrame.new(0, 0, 0.05), V(6, 5, 0.1), { color = C(10, 12, 18), material = M.Glass, reflectance = 0.2 })
	for i = 1, 3 do
		Builder.part(parent, cf * CFrame.new(0, (i - 2) * 1.6, -0.15) * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-12, 12))), V(7, 0.8, 0.2), {
			color = C(120, 90, 60),
			material = M.WoodPlanks,
		})
	end
end

return Props
