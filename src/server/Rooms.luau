--[[
	Furnishes one room. Room-local frame: origin at the room's floor centre,
	+Z toward the back wall, door in the middle of the -Z wall.
	Keep |x| < 4, z < -8 clear so the doorway is never blocked.

	Returns a list of world positions where puzzle items can be hidden.
]]

local Props = require(script.Parent.Props)

local Rooms = {}

local function cfAt(room, x, z, yaw)
	return room.cf * CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(yaw or 0), 0)
end

local function add(spots, list)
	for _, s in list or {} do
		table.insert(spots, s)
	end
end

local layouts = {}

function layouts.HotelRoom(room, m, th, rng, spots)
	local hw = room.w / 2
	add(spots, Props.bed(m, cfAt(room, -hw + 4.5, 9, 0), th, rng))
	add(spots, Props.nightstand(m, cfAt(room, -hw + 9.2, 13, 0), th, rng))
	add(spots, Props.tv(m, cfAt(room, hw - 2, 7, 90), th, rng))
	add(spots, Props.armchair(m, cfAt(room, hw - 5, -5, -140), th, rng))
	add(spots, Props.crates(m, cfAt(room, -hw + 3, -10, 0), th, rng))
end

function layouts.Lounge(room, m, th, rng, spots)
	local hw = room.w / 2
	add(spots, Props.sofa(m, cfAt(room, 0, 11, 0), th, rng))
	add(spots, Props.sofa(m, cfAt(room, -hw + 2.5, 1, -90), th, rng))
	add(spots, Props.tableTop(m, cfAt(room, 0, 3, 0), th, rng, 5, 3))
	add(spots, Props.counter(m, cfAt(room, hw - 2, 2, 90), th, rng, 12))
	Props.plant(m, cfAt(room, -hw + 2, 13, 0), th, rng)
	Props.plant(m, cfAt(room, hw - 2, -12, 0), th, rng)
end

function layouts.Laundry(room, m, th, rng, spots)
	local hw = room.w / 2
	local n = math.floor((room.w - 4) / 4)
	for i = 0, n - 1 do
		local x = -hw + 3 + i * 4
		add(spots, Props.washer(m, cfAt(room, x, 13, 0), th, rng))
	end
	add(spots, Props.tableTop(m, cfAt(room, 0, 2, 0), th, rng, 7, 3))
	add(spots, Props.crates(m, cfAt(room, hw - 3, -9, 0), th, rng))
	Props.puddle(m, (cfAt(room, -4, 7)).Position, rng)
end

function layouts.Apartment(room, m, th, rng, spots)
	local hw = room.w / 2
	add(spots, Props.sofa(m, cfAt(room, -3, 7, 0), th, rng))
	add(spots, Props.tv(m, cfAt(room, -3, 1, 180), th, rng))
	add(spots, Props.counter(m, cfAt(room, hw - 1.5, 8, 90), th, rng, 11))
	add(spots, Props.fridge(m, cfAt(room, hw - 2, -1, 90), th, rng))
	add(spots, Props.tableTop(m, cfAt(room, -hw + 5, -6, 0), th, rng, 5, 4))
	Props.chair(m, cfAt(room, -hw + 5, -9, 180), th, rng)
	Props.chair(m, cfAt(room, -hw + 8, -6, -90), th, rng)
end

function layouts.Storage(room, m, th, rng, spots)
	local hw = room.w / 2
	add(spots, Props.shelf(m, cfAt(room, -hw + 6, 13.5, 0), th, rng, 8))
	add(spots, Props.shelf(m, cfAt(room, hw - 6, 13.5, 0), th, rng, 8))
	add(spots, Props.shelf(m, cfAt(room, -hw + 1.5, 2, -90), th, rng, 8))
	for _ = 1, 4 do
		add(spots, Props.crates(m, cfAt(room, rng:NextNumber(-hw + 5, hw - 5), rng:NextNumber(-4, 9), rng:NextNumber(0, 90)), th, rng))
	end
end

function layouts.Classroom(room, m, th, rng, spots)
	local lines = { "DON'T CALL\nTHE ELEVATOR", "LISTEN FOR\nTHE GROWL", "HIDE IN\nTHE VENTS!!", "2 + 2 = RUN" }
	Props.board(m, cfAt(room, 0, 14.6, 0), th, rng, lines[rng:NextInteger(1, #lines)], false)
	add(spots, Props.desk(m, cfAt(room, 0, 10, 180), th, rng))
	for _, x in { -8, -3, 3, 8 } do
		if math.abs(x) < room.w / 2 - 2 then
			for _, z in { -5, 0, 5 } do
				add(spots, Props.schoolDesk(m, cfAt(room, x, z, 180), th, rng))
			end
		end
	end
end

function layouts.Cafeteria(room, m, th, rng, spots)
	local hw = room.w / 2
	for _, z in { 2, 10 } do
		add(spots, Props.tableTop(m, cfAt(room, -1, z, 0), th, rng, math.min(14, room.w - 8), 4))
		Props.bench(m, cfAt(room, -4, z - 3, 0), th, rng)
		Props.bench(m, cfAt(room, 3, z + 3, 180), th, rng)
	end
	add(spots, Props.vending(m, cfAt(room, hw - 2, -5, 90), th, rng))
	add(spots, Props.crates(m, cfAt(room, -hw + 3, -9, 0), th, rng))
end

function layouts.Library(room, m, th, rng, spots)
	local hw = room.w / 2
	for _, z in { 5, 11 } do
		add(spots, Props.bookshelf(m, cfAt(room, -hw + 6, z, 0), th, rng, 8))
		add(spots, Props.bookshelf(m, cfAt(room, hw - 6, z, 0), th, rng, 8))
	end
	add(spots, Props.tableTop(m, cfAt(room, 0, -3, 0), th, rng, 6, 4))
	Props.chair(m, cfAt(room, -4, -3, 90), th, rng)
end

function layouts.Cubicles(room, m, th, rng, spots)
	local hw = room.w / 2
	for _, x in { -6, 6 } do
		if math.abs(x) < hw - 3 then
			for _, z in { 2, 10 } do
				add(spots, Props.cubicle(m, cfAt(room, x, z, x < 0 and 0 or 180), th, rng))
			end
		end
	end
	add(spots, Props.copier(m, cfAt(room, -hw + 2.5, -8, -90), th, rng))
end

function layouts.Meeting(room, m, th, rng, spots)
	Props.board(m, cfAt(room, 0, 14.6, 0), th, rng, "Q3 GOALS:\n1. Survive\n2. Don't take the elevator", true)
	add(spots, Props.tableTop(m, cfAt(room, 0, 4, 0), th, rng, math.min(16, room.w - 8), 5))
	for _, x in { -5, 0, 5 } do
		Props.chair(m, cfAt(room, x, 0, 180), th, rng)
		Props.chair(m, cfAt(room, x, 8, 0), th, rng)
	end
end

function layouts.BreakRoom(room, m, th, rng, spots)
	local hw = room.w / 2
	add(spots, Props.counter(m, cfAt(room, -2, 13.6, 0), th, rng, math.min(14, room.w - 8)))
	add(spots, Props.fridge(m, cfAt(room, hw - 2, 12.5, 0), th, rng))
	add(spots, Props.tableTop(m, cfAt(room, 0, 2, 0), th, rng, 5, 4))
	add(spots, Props.vending(m, cfAt(room, -hw + 2, 3, -90), th, rng))
	Props.waterCooler(m, cfAt(room, hw - 1.5, -6, 0), th, rng)
	Props.chair(m, cfAt(room, 0, -1, 180), th, rng)
end

function layouts.Office(room, m, th, rng, spots)
	local hw = room.w / 2
	add(spots, Props.desk(m, cfAt(room, 0, 8, 180), th, rng))
	Props.chair(m, cfAt(room, 0, 11, 180), th, rng)
	add(spots, Props.shelf(m, cfAt(room, -hw + 6, 13.6, 0), th, rng, 7))
	add(spots, Props.bookshelf(m, cfAt(room, hw - 1.5, 4, 90), th, rng, 8))
	Props.plant(m, cfAt(room, -hw + 2, -10, 0), th, rng)
	add(spots, Props.armchair(m, cfAt(room, -hw + 4, 0, -90), th, rng))
end

function layouts.Ward(room, m, th, rng, spots)
	local hw = room.w / 2
	for _, z in { -3, 7 } do
		add(spots, Props.hospitalBed(m, cfAt(room, -hw + 4.5, z, 90), th, rng))
		Props.ivStand(m, cfAt(room, -hw + 2, z + 3, 0), th, rng)
		Props.curtain(m, cfAt(room, -hw + 4.5, z + 4.5, 0), th, rng, 8)
		if hw > 12 then
			add(spots, Props.hospitalBed(m, cfAt(room, hw - 4.5, z, -90), th, rng))
		end
	end
end

function layouts.Surgery(room, m, th, rng, spots)
	local hw = room.w / 2
	add(spots, Props.operatingTable(m, cfAt(room, 0, 5, 0), th, rng))
	add(spots, Props.tableTop(m, cfAt(room, 4, 3, 0), th, rng, 3, 2))
	add(spots, Props.shelf(m, cfAt(room, -hw + 6, 13.6, 0), th, rng, 7))
	Props.ivStand(m, cfAt(room, -3, 7, 0), th, rng)
	Props.curtain(m, cfAt(room, 0, -3, 0), th, rng, 10)
end

function layouts.Pharmacy(room, m, th, rng, spots)
	local hw = room.w / 2
	add(spots, Props.counter(m, cfAt(room, -3, -1, 0), th, rng, math.min(16, room.w - 10)))
	add(spots, Props.shelf(m, cfAt(room, -hw + 6, 13.6, 0), th, rng, 8))
	add(spots, Props.shelf(m, cfAt(room, hw - 6, 13.6, 0), th, rng, 8))
	add(spots, Props.shelf(m, cfAt(room, hw - 1.5, 4, 90), th, rng, 8))
end

function layouts.Waiting(room, m, th, rng, spots)
	local hw = room.w / 2
	add(spots, Props.reception(m, cfAt(room, 0, 11, 180), th, rng))
	for _, z in { -2, 4 } do
		add(spots, Props.bench(m, cfAt(room, -hw + 6, z, 0), th, rng))
		add(spots, Props.bench(m, cfAt(room, hw - 6, z, 0), th, rng))
	end
	add(spots, Props.vending(m, cfAt(room, hw - 2, 11, 90), th, rng))
	Props.plant(m, cfAt(room, -hw + 2, 13, 0), th, rng)
end

-- room = {cf = CFrame, w = width, d = depth, kind = string}
function Rooms.furnish(room, parent, th, rng)
	local m = Instance.new("Model")
	m.Name = "Furniture"
	m.Parent = parent
	local spots = {}
	local layout = layouts[room.kind] or layouts.Storage
	layout(room, m, th, rng, spots)

	-- Disrepair on top of every room.
	local hw = room.w / 2
	if rng:NextNumber() < 0.6 then
		add(spots, Props.rubble(m, cfAt(room, rng:NextNumber(-hw + 4, hw - 4), rng:NextNumber(-2, 6), rng:NextNumber(0, 360)), th, rng, rng:NextNumber(0.7, 1.2)))
	end
	if rng:NextNumber() < 0.5 then
		Props.puddle(m, cfAt(room, rng:NextNumber(-hw + 4, hw - 4), rng:NextNumber(-6, 4)).Position, rng)
	end
	if rng:NextNumber() < 0.5 then
		Props.fallenTile(m, cfAt(room, rng:NextNumber(-hw + 3, hw - 3), rng:NextNumber(-4, 8)).Position, rng)
	end
	Props.papers(m, cfAt(room, 0, 0).Position, rng, rng:NextInteger(2, 7))

	-- Floor corners always count as spots so every room has somewhere to hide things.
	table.insert(spots, cfAt(room, -hw + 2, -12).Position + Vector3.new(0, 0.2, 0))
	table.insert(spots, cfAt(room, hw - 2, 12).Position + Vector3.new(0, 0.2, 0))
	return spots
end

return Rooms
