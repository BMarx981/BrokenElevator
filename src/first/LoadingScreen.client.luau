-- Broken Elevator: the screen you see while joining. Closed elevator doors with a
-- glitching floor indicator; when everything has loaded it dings, the doors slide
-- open and the camera "walks through" into the lobby.
-- Lives in ReplicatedFirst so it shows before anything else replicates.
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContentProvider = game:GetService("ContentProvider")
local TweenService = game:GetService("TweenService")

local MIN_TIME = 3.5 -- seconds the doors stay closed at least
local MAX_TIME = 25 -- give up waiting and open anyway
local W, H = 520, 500 -- design size of the centre stack

local player = Players.LocalPlayer
local C = Color3.fromRGB
local AMBER = C(255, 170, 60)
local started = os.clock()

local function make(class, props, parent)
	local i = Instance.new(class)
	for k, v in props do
		i[k] = v
	end
	i.Parent = parent
	return i
end
local function corner(parent, r)
	make("UICorner", { CornerRadius = UDim.new(0, r) }, parent)
end

local gui = make("ScreenGui", {
	Name = "JoinScreen",
	IgnoreGuiInset = true,
	ScreenInsets = Enum.ScreenInsets.None, -- cover the whole phone, notch and edges too
	ResetOnSpawn = false,
	DisplayOrder = 100,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, player:WaitForChild("PlayerGui"))
ReplicatedFirst:RemoveDefaultLoadingScreen()

local root = make("CanvasGroup", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = C(9, 7, 7),
}, gui)
-- a dim glow in the middle, darker top and bottom (its own layer: a gradient
-- on the CanvasGroup itself would tint and see-through everything)
local shade = make("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
}, root)
make("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, C(6, 5, 5)),
		ColorSequenceKeypoint.new(0.5, C(24, 17, 15)),
		ColorSequenceKeypoint.new(1, C(6, 5, 5)),
	}),
	Rotation = 90,
}, shade)

local stage = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(W, H),
	BackgroundTransparency = 1,
}, root)
local stageScale = make("UIScale", {}, stage)

local title = make("TextLabel", {
	Size = UDim2.fromOffset(W, 64),
	BackgroundTransparency = 1,
	Text = "BROKEN ELEVATOR",
	TextColor3 = C(255, 45, 40),
	Font = Enum.Font.Creepster,
	TextScaled = true,
}, stage)
make("UIStroke", { Color = C(60, 0, 0), Thickness = 2 }, title)

-- floor indicator above the doors
local panel = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 80),
	Size = UDim2.fromOffset(140, 56),
	BackgroundColor3 = C(16, 12, 10),
}, stage)
corner(panel, 8)
make("UIStroke", { Color = C(90, 80, 70), Thickness = 2 }, panel)
local arrow = make("TextLabel", {
	Position = UDim2.fromOffset(10, 8),
	Size = UDim2.fromOffset(40, 40),
	BackgroundTransparency = 1,
	Text = "▼",
	TextColor3 = AMBER,
	Font = Enum.Font.GothamBlack,
	TextScaled = true,
}, panel)
local digit = make("TextLabel", {
	Position = UDim2.fromOffset(56, 4),
	Size = UDim2.fromOffset(76, 48),
	BackgroundTransparency = 1,
	Text = "9",
	TextColor3 = AMBER,
	Font = Enum.Font.Arcade,
	TextScaled = true,
}, panel)

-- flickering light strip over the doors
local strip = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0, W / 2, 0, 146),
	Size = UDim2.fromOffset(200, 4),
	BackgroundColor3 = C(255, 225, 190),
	BorderSizePixel = 0,
}, stage)

-- the doors
local frame = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 156),
	Size = UDim2.fromOffset(256, 300),
	BackgroundColor3 = C(62, 64, 68),
}, stage)
corner(frame, 4)
local opening = make("Frame", {
	Position = UDim2.fromOffset(8, 8),
	Size = UDim2.new(1, -16, 1, -8),
	BackgroundColor3 = C(40, 30, 24), -- warm dark lobby behind the doors
	ClipsDescendants = true,
}, frame)
local DOOR_W = 120
local function door(x)
	local d = make("Frame", {
		Position = UDim2.fromOffset(x, 0),
		Size = UDim2.new(0, DOOR_W, 1, 0),
		BackgroundColor3 = C(128, 130, 134),
		BorderSizePixel = 0,
	}, opening)
	make("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, C(150, 152, 156)),
			ColorSequenceKeypoint.new(0.5, C(200, 202, 206)),
			ColorSequenceKeypoint.new(1, C(110, 112, 116)),
		}),
	}, d)
	return d
end
local leftDoor = door(0)
local rightDoor = door(DOOR_W)
make("Frame", { -- seam
	Position = UDim2.new(1, -1, 0, 0),
	Size = UDim2.new(0, 2, 1, 0),
	BackgroundColor3 = C(30, 30, 32),
	BorderSizePixel = 0,
}, leftDoor)
-- tape across both doors; it falls off when they open
local sign = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.42, 0),
	Size = UDim2.fromOffset(170, 30),
	Rotation = -8,
	BackgroundColor3 = C(255, 210, 40),
	Text = "OUT OF ORDER",
	TextColor3 = C(20, 16, 10),
	Font = Enum.Font.Oswald,
	TextScaled = true,
	ZIndex = 3,
}, opening)
make("UIPadding", { PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5) }, sign)

local status = make("TextLabel", {
	Position = UDim2.fromOffset(0, 466),
	Size = UDim2.fromOffset(W, 20),
	BackgroundTransparency = 1,
	Text = "Calling the elevator...",
	TextColor3 = C(180, 170, 160),
	Font = Enum.Font.SpecialElite, -- typewritten, like the HUD notes
	TextScaled = true,
}, stage)
local barBack = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 494),
	Size = UDim2.fromOffset(240, 6),
	BackgroundColor3 = C(40, 34, 30),
}, stage)
corner(barBack, 3)
local bar = make("Frame", {
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = AMBER,
}, barBack)
corner(bar, 3)

local closing = false -- the doors are opening

-- fit small screens
local function fit()
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	stageScale.Scale = math.min(1, vp.X * 0.9 / W, vp.Y * 0.92 / H)
end
fit()
task.spawn(function()
	while gui.Parent and not closing do
		fit()
		task.wait(0.5)
	end
end)

-- fetch the fonts first so the title doesn't pop in as Arial
task.spawn(function()
	pcall(function()
		ContentProvider:PreloadAsync({ title, digit, status, sign })
	end)
end)

---------------------------------------------------------------- waiting

local function hasCharacter()
	local char = player.Character
	return char ~= nil and char:FindFirstChild("HumanoidRootPart") ~= nil
end

-- each step, in order, with what to say while we're stuck on it
local steps = {
	{ say = "Calling the elevator...", done = function()
		return game:IsLoaded()
	end },
	{ say = "Untangling the cables...", done = function()
		return ReplicatedStorage:FindFirstChild("Remotes") ~= nil and ReplicatedStorage:FindFirstChild("Shared") ~= nil
	end },
	{ say = "Waking up the lobby...", done = function()
		return player:GetAttribute("ClientReady") == true
	end },
	{ say = "Something is breathing in the shaft...", done = hasCharacter },
}

local shown = 0

-- glitchy indicator and flickering strip until the doors open
task.spawn(function()
	local floors = { "9", "8", "7", "6", "5", "4", "3", "2", "1" }
	local i = 1
	while not closing do
		if math.random() < 0.12 then
			digit.Text = ({ "?", "13", "B", "--" })[math.random(1, 4)]
		else
			digit.Text = floors[i]
			i = i % #floors + 1
		end
		arrow.TextTransparency = (arrow.TextTransparency == 0) and 0.7 or 0
		strip.BackgroundTransparency = math.random() < 0.25 and 0.85 or 0
		task.wait(0.32 + math.random() * 0.15)
	end
end)

local function progress()
	local done = 0
	for _, s in steps do
		if not s.done() then
			status.Text = s.say
			break
		end
		done += 1
	end
	-- the asset queue (sounds, textures) counts as the last bit
	local queue = ContentProvider.RequestQueueSize
	local frac = done / (#steps + 1) + (done == #steps and 1 / (#steps + 1) / (1 + queue / 10) or 0)
	return done == #steps, frac
end

while true do
	local ready, frac = progress()
	shown += (frac - shown) * 0.25
	bar.Size = UDim2.fromScale(math.clamp(shown, 0.03, 1), 1)
	local waited = os.clock() - started
	local assetsSettled = ContentProvider.RequestQueueSize <= 4 or waited > 12
	if (ready and assetsSettled and waited >= MIN_TIME) or waited >= MAX_TIME then
		break
	end
	task.wait(0.1)
end

---------------------------------------------------------------- doors open

closing = true
status.Text = "Going up..."
bar.Size = UDim2.fromScale(1, 1)
arrow.TextTransparency = 0
arrow.Text = "▲"
digit.Text = "L"
strip.BackgroundTransparency = 0

local okAudio, Audio = pcall(function()
	return require(ReplicatedStorage:WaitForChild("Shared", 2):WaitForChild("Audio", 2))
end)
local okCfg, Config = pcall(function()
	return require(ReplicatedStorage.Shared:WaitForChild("Config", 2))
end)
if okAudio and okCfg and Config.Sounds and Config.Sounds.Ding then
	pcall(Audio.oneShot2D, gui, Config.Sounds.Ding, 0.8, 3)
end
task.wait(0.6)

local slide = TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
TweenService:Create(leftDoor, slide, { Position = UDim2.fromOffset(-DOOR_W, 0) }):Play()
TweenService:Create(rightDoor, slide, { Position = UDim2.fromOffset(DOOR_W * 2, 0) }):Play()
TweenService:Create(sign, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
	Position = UDim2.new(0.35, 0, 1.2, 0),
	Rotation = -70,
}):Play()
task.wait(0.7)

-- walk through: zoom into the doorway while the screen fades away
local walk = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
stage.AnchorPoint = Vector2.new(0.5, (156 + 150) / H) -- zoom on the doorway's middle
stage.Position = UDim2.new(0.5, 0, 0.5, (156 + 150) - H / 2)
TweenService:Create(stageScale, walk, { Scale = stageScale.Scale * 3.2 }):Play()
local fade = TweenService:Create(root, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.2), { GroupTransparency = 1 })
fade:Play()
fade.Completed:Wait()
gui:Destroy()
