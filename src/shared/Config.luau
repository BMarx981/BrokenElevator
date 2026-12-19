--[[
	Broken Elevator: shared tuning values.
	Every building, its difficulty knobs, theme colours and sound ids live here.
]]

local C = Color3.fromRGB
local M = Enum.Material

local Config = {}

Config.GameName = "BROKEN ELEVATOR"

Config.Sounds = {
	Ding = "rbxassetid://18192219147",
	ElevatorMusic = "rbxassetid://1841647093", -- APM "Life in an Elevator"
	DoorOpen = "rbxassetid://6431334087",
	ScaryApproach = "rbxassetid://9112863181", -- deep breathing rumble (the warning sound)
	ScaryRoar = "rbxassetid://9113980319",
	Spark = "rbxassetid://9114237705",
	FuseZap = "rbxassetid://9114237487",
	KeyPickup = "rbxassetid://9116172359",
	CrowbarPickup = "rbxassetid://9114006693",
	Pry = "rbxassetid://9116892712",
	BuildingHum = "rbxassetid://9125636103",
	LobbyMusic = "rbxassetid://1843821342",
	ShaftRumble = "rbxassetid://9125970426",
	-- the evil elevator's build-up (Elevator.luau, client "evil elevator build-up")
	DoorBang = "rbxassetid://9116889379", -- something slams into the doors from inside
	DoorCreak = "rbxassetid://9116604318", -- the doors part a crack
	HeartThud = "rbxassetid://9119882039", -- low thud, played twice per heartbeat
}

-- Seconds into an evil elevator's approach (ElevatorApproachTime long). Until
-- `dread`, only the breathing gives it away: listening stays the skill.
Config.EvilBuildUp = {
	dread = 3, -- the floor starts to notice: heartbeat, lights stutter, indicator glitches
	bangs = { 4.2, 5.2 }, -- it slams into the doors
	crack = 5.8, -- the doors part a crack, red light spills out
	shut = 6.35, -- they snap shut, the breathing stops and the lights die
}

Config.MaxTeam = 4
Config.QueueCountdown = 15
Config.FullTeamCountdown = 5
Config.RespawnTime = 4
Config.LoadingCardMinTime = 4.5 -- seconds the building loading card stays up at least

-- Geometry (studs). Every floor uses the same plan; see FloorGen.
Config.FloorHeight = 14 -- floor to ceiling
Config.VentStep = 10 -- shaft vents sit on multiples of this height (ventEvery * VentStep apart)
Config.ElevatorApproachTime = 7 -- seconds of warning sound before an elevator opens
-- How often building residents call the elevator. They leave the button alone
-- for firstDelay seconds after players reach a floor, wait at least cooldown
-- seconds between calls, and hold off while a player who still has their
-- press is within yieldRadius studs of the button, so the gamble stays yours.
Config.NpcCall = { firstDelay = 40, cooldown = 55, chance = 0.35, yieldRadius = 18 }
Config.DoorOpenTime = 6
Config.ScaryOpenTime = 3.5 -- seconds a normal elevator waits with doors open

--[[
	Buildings, easiest first.
	climb       height of one shaft climb between floors (multiple of VentStep)
	ventEvery   a pair of vents every ventEvery * VentStep studs (bigger = fewer vents)
	carSpeed    studs/second of the elevator car racing through the shaft
	carWait     {min, max} seconds between shaft cars
	warnTime    seconds of warning sound before a shaft car arrives
	scaryChance chance the scary elevator answers the call button
	respawn     true: eaten players come back on the same floor; false: out for the run
]]
Config.Buildings = {
	{
		id = "Hotel",
		name = "Grand Hotel",
		stars = 1,
		difficulty = "EASY",
		tagline = "Check in... if you dare.",
		floors = 3,
		climb = 40,
		ventEvery = 1,
		carSpeed = 32,
		carWait = { 11, 17 },
		warnTime = 5,
		scaryChance = 0.25,
		respawn = true,
		codeDigits = 3,
		fuses = 3,
		npcs = 3,
		padColor = C(80, 200, 90),
		rooms = { "HotelRoom", "HotelRoom", "Lounge", "HotelRoom", "Laundry", "HotelRoom" },
		npcNames = { "Bellhop", "Guest", "Maid", "Night Manager", "Tourist" },
		theme = {
			wall = C(112, 46, 50), wallMat = M.Fabric,
			lower = C(70, 42, 30), lowerMat = M.Wood,
			floor = C(95, 24, 34), floorMat = M.Carpet,
			ceiling = C(150, 136, 112), ceilingMat = M.Plaster,
			trim = C(170, 136, 62), trimMat = M.Metal,
			door = C(84, 52, 32), doorMat = M.Wood,
			bedding = C(196, 186, 160),
			light = C(255, 200, 140),
			fog = C(26, 12, 12), ambient = C(52, 36, 36),
		},
	},
	{
		id = "Apartments",
		name = "Rotten Apartments",
		stars = 2,
		difficulty = "MEDIUM",
		tagline = "The neighbors never came back.",
		floors = 4,
		climb = 50,
		ventEvery = 2,
		carSpeed = 38,
		carWait = { 10, 16 },
		warnTime = 4.5,
		scaryChance = 0.35,
		respawn = true,
		codeDigits = 3,
		fuses = 3,
		npcs = 3,
		padColor = C(170, 210, 70),
		rooms = { "Apartment", "Apartment", "Laundry", "Apartment", "Storage", "Apartment" },
		npcNames = { "Neighbor", "Landlord", "Pizza Guy", "Old Lady", "Plumber" },
		theme = {
			wall = C(160, 150, 120), wallMat = M.Plaster,
			lower = C(118, 98, 78), lowerMat = M.Wood,
			floor = C(110, 80, 55), floorMat = M.WoodPlanks,
			ceiling = C(170, 165, 150), ceilingMat = M.Plaster,
			trim = C(90, 70, 50), trimMat = M.Wood,
			door = C(100, 70, 45), doorMat = M.Wood,
			bedding = C(150, 160, 190),
			light = C(255, 225, 170),
			fog = C(18, 16, 12), ambient = C(46, 44, 38),
		},
	},
	{
		id = "School",
		name = "Crumbling School",
		stars = 3,
		difficulty = "HARD",
		tagline = "Class is never dismissed.",
		floors = 4,
		climb = 50,
		ventEvery = 2,
		carSpeed = 42,
		carWait = { 9, 14 },
		warnTime = 4,
		scaryChance = 0.45,
		respawn = true,
		codeDigits = 4,
		fuses = 4,
		npcs = 4,
		padColor = C(240, 210, 60),
		rooms = { "Classroom", "Classroom", "Cafeteria", "Classroom", "Library", "Storage" },
		npcNames = { "Janitor", "Teacher", "Student", "Principal", "Lunch Lady" },
		theme = {
			wall = C(150, 176, 152), wallMat = M.CeramicTiles,
			lower = C(60, 110, 80), lowerMat = M.SmoothPlastic,
			floor = C(200, 196, 182), floorMat = M.CeramicTiles,
			ceiling = C(182, 182, 176), ceilingMat = M.Plaster,
			trim = C(40, 90, 60), trimMat = M.SmoothPlastic,
			door = C(60, 90, 120), doorMat = M.Metal,
			bedding = C(190, 190, 190),
			light = C(220, 240, 255),
			fog = C(12, 18, 14), ambient = C(54, 62, 56),
		},
	},
	{
		id = "Office",
		name = "Dead-End Office Tower",
		stars = 4,
		difficulty = "VERY HARD",
		tagline = "Overtime lasts forever.",
		floors = 5,
		climb = 60,
		ventEvery = 3,
		carSpeed = 50,
		carWait = { 7, 12 },
		warnTime = 3.5,
		scaryChance = 0.55,
		respawn = false,
		codeDigits = 4,
		fuses = 4,
		npcs = 3,
		padColor = C(240, 140, 50),
		rooms = { "Cubicles", "Cubicles", "Meeting", "BreakRoom", "Office", "Storage" },
		npcNames = { "Intern", "Manager", "Accountant", "IT Guy", "Boss" },
		theme = {
			wall = C(140, 140, 134), wallMat = M.Plaster,
			lower = C(90, 92, 96), lowerMat = M.SmoothPlastic,
			floor = C(80, 86, 94), floorMat = M.Carpet,
			ceiling = C(170, 170, 165), ceilingMat = M.Plaster,
			trim = C(60, 62, 66), trimMat = M.Metal,
			door = C(110, 110, 116), doorMat = M.Metal,
			bedding = C(180, 180, 180),
			light = C(210, 230, 255),
			fog = C(12, 14, 18), ambient = C(52, 54, 64),
		},
	},
	{
		id = "Hospital",
		name = "Haunted Hospital",
		stars = 5,
		difficulty = "NIGHTMARE",
		tagline = "Visiting hours are over.",
		floors = 6,
		climb = 70,
		ventEvery = 3,
		carSpeed = 60,
		carWait = { 6, 10 },
		warnTime = 3,
		scaryChance = 0.65,
		respawn = false,
		codeDigits = 4,
		fuses = 5,
		npcs = 3,
		padColor = C(220, 50, 50),
		rooms = { "Ward", "Ward", "Surgery", "Pharmacy", "Waiting", "Ward" },
		npcNames = { "Nurse", "Doctor", "Patient", "Orderly", "Visitor" },
		theme = {
			wall = C(190, 196, 188), wallMat = M.CeramicTiles,
			lower = C(90, 140, 115), lowerMat = M.SmoothPlastic,
			floor = C(160, 172, 165), floorMat = M.Marble,
			ceiling = C(185, 188, 182), ceilingMat = M.Plaster,
			trim = C(70, 120, 95), trimMat = M.SmoothPlastic,
			door = C(150, 160, 150), doorMat = M.Metal,
			bedding = C(214, 218, 210),
			light = C(200, 255, 220),
			fog = C(10, 18, 14), ambient = C(52, 66, 58),
		},
	},
}

Config.ById = {}
for _, b in Config.Buildings do
	Config.ById[b.id] = b
end

return Config
