-- Broken Elevator: client. HUD, notifications, jumpscare, keypad, shaft warning,
-- per-zone lighting/ambience and flickering lights.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Audio = require(ReplicatedStorage.Shared:WaitForChild("Audio"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer
local C = Color3.fromRGB

local gui = Instance.new("ScreenGui")
gui.Name = "BrokenElevatorHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 5
gui.Parent = player:WaitForChild("PlayerGui")

local function make(class, props, parent)
	local i = Instance.new(class)
	for k, v in props do
		i[k] = v
	end
	i.Parent = parent
	return i
end

-- The HUD stays inside the phone's safe area, so full-screen covers (fade,
-- jumpscare) would leave the notch and edges showing the game. This gui sits
-- just below it, spans the whole device, and copies those covers.
local edges = make("ScreenGui", {
	Name = "BrokenElevatorEdges",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	ScreenInsets = Enum.ScreenInsets.None,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	DisplayOrder = gui.DisplayOrder - 1,
}, gui.Parent)
local function coverEdges(frame)
	local copy = make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BorderSizePixel = 0,
		ZIndex = frame.ZIndex,
	}, edges)
	local function sync()
		copy.Visible = frame.Visible
		copy.BackgroundColor3 = frame.BackgroundColor3
		copy.BackgroundTransparency = frame.BackgroundTransparency
	end
	for _, prop in { "Visible", "BackgroundColor3", "BackgroundTransparency" } do
		frame:GetPropertyChangedSignal(prop):Connect(sync)
	end
	sync()
end

local function corner(parent, r)
	make("UICorner", { CornerRadius = UDim.new(0, r or 10) }, parent)
end

local function text(parent, props)
	local base = {
		BackgroundTransparency = 1,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextScaled = true,
		TextWrapped = true,
		RichText = true,
	}
	for k, v in props do
		base[k] = v
	end
	return make("TextLabel", base, parent)
end

---------------------------------------------------------------- HUD panel

local hud = make("Frame", {
	Name = "Hud",
	Position = UDim2.new(0, 14, 0, 64),
	Size = UDim2.new(0, 380, 0, 196),
	BackgroundColor3 = C(12, 10, 10),
	BackgroundTransparency = 0.25,
	Visible = false,
}, gui)
corner(hud, 12)
make("UIStroke", { Color = C(120, 30, 30), Thickness = 2 }, hud)
make("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 8) }, hud)
local hudTitle = text(hud, { Size = UDim2.new(1, -38, 0, 22), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C(255, 90, 80), Font = Enum.Font.GothamBlack })
local hudFloor = text(hud, { Position = UDim2.new(0, 0, 0, 24), Size = UDim2.new(1, 0, 0, 28), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBlack })
local hudObjective = text(hud, { Position = UDim2.new(0, 0, 0, 54), Size = UDim2.new(1, 0, 0, 44), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextScaled = false, TextSize = 17, Font = Enum.Font.GothamMedium })
local hudHint = text(hud, { Position = UDim2.new(0, 0, 0, 100), Size = UDim2.new(1, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C(255, 200, 90), TextScaled = false, TextSize = 14, Font = Enum.Font.GothamMedium })
-- glow behind the objective when it changes
local objectiveFlash = make("Frame", {
	Position = UDim2.new(0, -6, 0, 52),
	Size = UDim2.new(1, 12, 0, 46),
	BackgroundColor3 = C(255, 190, 70),
	BackgroundTransparency = 1,
	ZIndex = 0,
}, hud)
corner(objectiveFlash, 6)
local hudItems = make("Frame", {
	Name = "Items",
	Position = UDim2.new(0, 0, 0, 122),
	Size = UDim2.new(1, 0, 0, 34),
	BackgroundTransparency = 1,
}, hud)
make("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
	VerticalAlignment = Enum.VerticalAlignment.Center,
}, hudItems)
local hudToggle = make("TextButton", {
	Name = "Collapse",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, 6, 0, -2),
	Size = UDim2.fromOffset(34, 34),
	BackgroundColor3 = C(40, 30, 30),
	BackgroundTransparency = 0.2,
	Text = "–",
	TextColor3 = C(230, 220, 210),
	Font = Enum.Font.GothamBlack,
	TextSize = 22,
}, hud)
corner(hudToggle, 8)

-- full: everything. compact (touch): no call hint, so it covers less of a
-- phone screen. collapsed: just the building and floor.
local hudCompact, hudCollapsed = false, false
local function layoutHud()
	local showBody = not hudCollapsed
	hudObjective.Visible = showBody
	hudItems.Visible = showBody
	hudHint.Visible = showBody and not hudCompact
	hudItems.Position = UDim2.new(0, 0, 0, hudCompact and 100 or 122)
	local h = hudCollapsed and 62 or (hudCompact and 142 or 166)
	hud.Size = UDim2.new(0, 380, 0, h)
	hudToggle.Text = hudCollapsed and "+" or "–"
end

---------------------------------------------------------------- HUD item icons

-- Each item is a little 3D model in a ViewportFrame: grey while you don't have
-- it, full colour (with a spin and a pop) the moment you do.
local ICON = 34
local CAM_DIST = 7.5

local function iconPart(model, size, cf, color, material, shape)
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.Metal
	if shape then
		p.Shape = shape
	end
	p.Parent = model
	return p
end

local function at(x, y, deg)
	return CFrame.new(x, y, 0) * CFrame.Angles(0, 0, math.rad(deg or 0))
end

local ICON_BUILDERS = {
	crowbar = function(m)
		local red = C(190, 30, 30)
		iconPart(m, Vector3.new(3.2, 0.24, 0.24), at(0, 0, 35), red)
		iconPart(m, Vector3.new(0.8, 0.24, 0.24), at(-1.64, -0.69, 145), red) -- the claw
		iconPart(m, Vector3.new(0.5, 0.14, 0.3), at(1.5, 0.97, 15), C(160, 160, 165)) -- flat tip
	end,
	key = function(m)
		local gold = C(235, 185, 60)
		local tilt = CFrame.Angles(0, 0, math.rad(30))
		local cyl = CFrame.Angles(0, math.rad(90), 0)
		iconPart(m, Vector3.new(0.2, 1.15, 1.15), tilt * CFrame.new(-1, 0, 0) * cyl, gold, nil, Enum.PartType.Cylinder)
		iconPart(m, Vector3.new(0.22, 0.45, 0.45), tilt * CFrame.new(-1, 0, 0.02) * cyl, C(28, 24, 22), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		iconPart(m, Vector3.new(2, 0.26, 0.2), tilt * CFrame.new(0.45, 0, 0), gold)
		iconPart(m, Vector3.new(0.22, 0.42, 0.2), tilt * CFrame.new(1.0, -0.3, 0), gold)
		iconPart(m, Vector3.new(0.22, 0.3, 0.2), tilt * CFrame.new(1.35, -0.24, 0), gold)
	end,
	fuse = function(m)
		local tilt = CFrame.Angles(0, 0, math.rad(30))
		local glass = iconPart(m, Vector3.new(1.6, 0.75, 0.75), tilt, C(215, 230, 235), Enum.Material.Glass, Enum.PartType.Cylinder)
		glass.Transparency = 0.35
		iconPart(m, Vector3.new(1.6, 0.08, 0.08), tilt, C(255, 140, 40), Enum.Material.Neon)
		for _, x in { -0.95, 0.95 } do
			iconPart(m, Vector3.new(0.35, 0.82, 0.82), tilt * CFrame.new(x, 0, 0), C(175, 175, 180), nil, Enum.PartType.Cylinder)
		end
	end,
}

local function makeChip(kind, order, extraWidth, accent)
	local chip = make("Frame", {
		Name = kind,
		Size = UDim2.fromOffset(ICON + (extraWidth or 0), ICON),
		BackgroundColor3 = C(30, 25, 22),
		LayoutOrder = order,
		Visible = false,
	}, hudItems)
	corner(chip, 8)
	local stroke = make("UIStroke", { Color = C(80, 70, 64), Thickness = 1.5 }, chip)
	local scale = make("UIScale", {}, chip)
	local c = { frame = chip, stroke = stroke, scale = scale, accent = accent, have = false }
	if ICON_BUILDERS[kind] then
		local vf = make("ViewportFrame", {
			Size = UDim2.fromOffset(ICON, ICON),
			BackgroundTransparency = 1,
			Ambient = C(150, 145, 140),
			LightColor = C(255, 245, 230),
			LightDirection = Vector3.new(-1, -1, -1),
		}, chip)
		local model = Instance.new("Model")
		ICON_BUILDERS[kind](model)
		model.Parent = vf
		local cam = Instance.new("Camera")
		cam.FieldOfView = 30
		cam.CFrame = CFrame.new(0, 0, CAM_DIST)
		cam.Parent = vf
		vf.CurrentCamera = cam
		c.viewport, c.cam = vf, cam
	end
	return c
end

local chips = {
	crowbar = makeChip("crowbar", 1, 0, C(120, 255, 140)),
	key = makeChip("key", 2, 0, C(255, 210, 74)),
	fuse = makeChip("fuse", 3, 40, C(255, 150, 50)),
	code = makeChip("code", 4, 62, C(90, 255, 120)),
}
local fuseCount = text(chips.fuse.frame, {
	Position = UDim2.fromOffset(ICON, 0),
	Size = UDim2.new(1, -ICON - 4, 1, 0),
	Font = Enum.Font.GothamBlack,
	TextColor3 = C(200, 190, 180),
	TextScaled = false,
	TextSize = 15,
})
local codeLcd = text(chips.code.frame, {
	Position = UDim2.fromOffset(4, 4),
	Size = UDim2.new(1, -8, 1, -8),
	BackgroundTransparency = 0,
	BackgroundColor3 = C(8, 20, 10),
	TextColor3 = C(90, 255, 120),
	Font = Enum.Font.Arcade,
})
corner(codeLcd, 5)

local function popChip(c)
	c.scale.Scale = 1.5
	TweenService:Create(c.scale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	if c.cam then
		task.spawn(function()
			local t0 = os.clock()
			while os.clock() - t0 < 0.6 do
				local a = (os.clock() - t0) / 0.6 * math.pi * 2
				c.cam.CFrame = CFrame.Angles(0, a, 0) * CFrame.new(0, 0, CAM_DIST)
				RunService.RenderStepped:Wait()
			end
			c.cam.CFrame = CFrame.new(0, 0, CAM_DIST)
		end)
	end
end

-- have: show it in colour. Pops when it turns on, unless this is a fresh floor.
local function setChip(c, shown, have, pop)
	c.frame.Visible = shown
	if not shown then
		c.have = false
		return
	end
	if c.viewport then
		c.viewport.ImageColor3 = have and Color3.new(1, 1, 1) or C(150, 150, 150)
		c.viewport.ImageTransparency = have and 0 or 0.25
	end
	c.stroke.Color = have and c.accent or C(80, 70, 64)
	if have and not c.have and pop then
		popChip(c)
	end
	c.have = have
end

local lastFloorKey, lastFuses, lastCode = nil, 0, ""
local function updateItems(data)
	-- a new floor (or building) starts its items from scratch, without pops
	local floorKey = data.building .. "#" .. data.floor
	local pop = floorKey == lastFloorKey
	lastFloorKey = floorKey

	setChip(chips.crowbar, data.crowbar ~= nil, data.crowbar == true, pop)
	setChip(chips.key, data.key ~= nil, data.key == true, pop)

	local found, needed = 0, 0
	if data.fuses then
		found, needed = string.match(data.fuses, "(%d+)/(%d+)")
		found, needed = tonumber(found) or 0, tonumber(needed) or 0
	end
	local hadFuse = chips.fuse.have
	setChip(chips.fuse, data.fuses ~= nil, found > 0, pop)
	if data.fuses then
		fuseCount.Text = string.format("%d/%d", found, needed)
		fuseCount.TextColor3 = (found >= needed and needed > 0) and chips.fuse.accent or C(200, 190, 180)
		if pop and hadFuse and found > lastFuses then
			popChip(chips.fuse) -- every later fuse pops too, not just the first
		end
	end
	lastFuses = found

	local code = data.code or ""
	local hadDigit = chips.code.have
	setChip(chips.code, data.code ~= nil, code:find("%d") ~= nil, pop)
	codeLcd.Text = code
	if pop and hadDigit and code ~= lastCode then
		popChip(chips.code) -- a new digit found
	end
	lastCode = code
end

local function flashObjective()
	objectiveFlash.BackgroundTransparency = 0.55
	TweenService:Create(objectiveFlash, TweenInfo.new(1.4, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
	hudObjective.TextColor3 = C(255, 215, 120)
	TweenService:Create(hudObjective, TweenInfo.new(1.4, Enum.EasingStyle.Quad), { TextColor3 = Color3.new(1, 1, 1) }):Play()
end

Remotes.Hud.OnClientEvent:Connect(function(data)
	if not data then
		hud.Visible = false
		return
	end
	hud.Visible = true
	hudTitle.Text = string.format("%s  %s%s", data.building:upper(), string.rep("★", data.stars), string.rep("☆", 5 - data.stars))
	hudFloor.Text = string.format("FLOOR %d / %d", data.floor, data.floors)
	local objective = data.objective or ""
	if objective ~= hudObjective.Text and hudObjective.Text ~= "" and objective ~= "" then
		flashObjective()
	end
	hudObjective.Text = objective
	hudHint.Text = data.callHint or ""
	updateItems(data)
end)

---------------------------------------------------------------- notifications

local toasts = make("Frame", {
	Name = "Toasts",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 70),
	Size = UDim2.new(0.5, 0, 0.4, 0),
	BackgroundTransparency = 1,
}, gui)
make("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, toasts)
local toastOrder = 0

local function toast(msg, color)
	toastOrder += 1
	local f = make("Frame", {
		-- narrow (phone) toasts get room for two or three lines
		Size = UDim2.new(1, 0, 0, toasts.AbsoluteSize.X < 320 and 64 or (toasts.AbsoluteSize.X < 500 and 52 or 40)),
		BackgroundColor3 = C(14, 12, 12),
		BackgroundTransparency = 0.2,
		LayoutOrder = toastOrder,
	}, toasts)
	corner(f, 8)
	make("UIStroke", { Color = color or C(255, 255, 255), Thickness = 1.5, Transparency = 0.3 }, f)
	local t = text(f, {
		Size = UDim2.new(1, -16, 1, -8),
		Position = UDim2.new(0, 8, 0, 4),
		Text = msg,
		TextColor3 = color or Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
	})
	task.delay(4.5, function()
		TweenService:Create(f, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(t, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
		task.wait(0.6)
		f:Destroy()
	end)
	local kids = {}
	for _, c in toasts:GetChildren() do
		if c:IsA("Frame") then
			table.insert(kids, c)
		end
	end
	if #kids > 4 then
		kids[1]:Destroy()
	end
end
Remotes.Notify.OnClientEvent:Connect(toast)

---------------------------------------------------------------- fade

local fade = make("Frame", {
	Name = "Fade",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 1,
	ZIndex = 50,
}, gui)
coverEdges(fade)
local fadeText = text(fade, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.6, 0.08),
	TextTransparency = 1,
	ZIndex = 51,
	Font = Enum.Font.GothamBlack,
	TextColor3 = C(230, 220, 210),
})

local function setFade(on, msg)
	fadeText.Text = msg or ""
	TweenService:Create(fade, TweenInfo.new(on and 0.4 or 0.8), { BackgroundTransparency = on and 0 or 1 }):Play()
	TweenService:Create(fadeText, TweenInfo.new(on and 0.4 or 0.8), { TextTransparency = on and 0 or 1 }):Play()
end
Remotes.Fade.OnClientEvent:Connect(setFade)

---------------------------------------------------------------- building loading card

local TIPS = {
	"The CALL BUTTON is a gamble: one try per floor.",
	"Hear elevator music? Safe. Hear breathing? RUN!",
	"Find the CROWBAR to pry open the OUT OF ORDER shaft door.",
	"In the shaft, hide in a green vent when you hear breathing.",
	"Code notes are scattered around the floor. Find them all.",
	"Some doors need a KEY. Others need FUSES in the fuse box.",
}

local card = make("CanvasGroup", {
	Name = "LoadingCard",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.9, 0.8),
	BackgroundColor3 = C(14, 11, 11),
	GroupTransparency = 1,
	Visible = false,
	ZIndex = 52,
}, gui)
make("UISizeConstraint", { MaxSize = Vector2.new(620, 400) }, card)
corner(card, 14)
local cardStroke = make("UIStroke", { Color = C(120, 30, 30), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, card)

local cardDifficulty = text(card, {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.05),
	Size = UDim2.fromScale(0.3, 0.075),
	BackgroundTransparency = 0,
	TextColor3 = C(10, 10, 10),
	Font = Enum.Font.GothamBlack,
})
corner(cardDifficulty, 6)
local cardName = text(card, {
	Position = UDim2.fromScale(0.05, 0.14),
	Size = UDim2.fromScale(0.9, 0.2),
	Font = Enum.Font.Creepster,
	TextColor3 = C(235, 225, 215),
})
local cardStars = text(card, {
	Position = UDim2.fromScale(0.05, 0.34),
	Size = UDim2.fromScale(0.9, 0.085),
	TextColor3 = C(255, 205, 70),
})
local cardTagline = text(card, {
	Position = UDim2.fromScale(0.05, 0.44),
	Size = UDim2.fromScale(0.9, 0.07),
	Font = Enum.Font.GothamMedium,
	TextColor3 = C(170, 160, 155),
})
local cardFacts = text(card, {
	Position = UDim2.fromScale(0.05, 0.54),
	Size = UDim2.fromScale(0.9, 0.065),
	Font = Enum.Font.GothamBold,
})
local cardTip = text(card, {
	Position = UDim2.fromScale(0.08, 0.64),
	Size = UDim2.fromScale(0.84, 0.13),
	Font = Enum.Font.GothamMedium,
	TextColor3 = C(255, 200, 90),
})
local barBack = make("Frame", {
	Position = UDim2.fromScale(0.08, 0.82),
	Size = UDim2.fromScale(0.84, 0.035),
	BackgroundColor3 = C(40, 34, 34),
}, card)
corner(barBack, 6)
local barFill = make("Frame", {
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = C(200, 60, 50),
}, barBack)
corner(barFill, 6)
local cardStatus = text(card, {
	Position = UDim2.fromScale(0.08, 0.875),
	Size = UDim2.fromScale(0.84, 0.06),
	Font = Enum.Font.Gotham,
	TextColor3 = C(150, 145, 140),
})

local loadToken = 0

local function hideCard(token)
	if token ~= loadToken or not card.Visible then
		return
	end
	loadToken += 1 -- stops the tip and flicker loops
	local hidToken = loadToken
	TweenService:Create(card, TweenInfo.new(0.5), { GroupTransparency = 1 }):Play()
	setFade(false)
	task.delay(0.5, function()
		if loadToken == hidToken then
			card.Visible = false
		end
	end)
end

local function showCard(buildingId)
	local b = Config.ById[buildingId]
	if not b then
		setFade(true, "Entering...")
		return
	end
	loadToken += 1
	local token = loadToken

	cardDifficulty.Text = b.difficulty
	cardDifficulty.BackgroundColor3 = b.padColor
	cardStroke.Color = b.padColor:Lerp(Color3.new(0, 0, 0), 0.4)
	barFill.BackgroundColor3 = b.padColor
	cardName.Text = b.name:upper()
	cardStars.Text = string.rep("★", b.stars) .. string.rep("☆", 5 - b.stars)
	cardTagline.Text = b.tagline or ""
	cardFacts.Text = string.format(
		"%d FLOORS   •   %s",
		b.floors,
		b.respawn and "<font color='#7dff8a'>Eaten? You respawn on the same floor</font>"
			or "<font color='#ff6a5a'>Eaten = OUT for the run</font>"
	)
	cardStatus.Text = "Entering " .. b.name .. "..."
	barFill.Size = UDim2.fromScale(0, 1)

	setFade(true)
	card.Visible = true
	TweenService:Create(card, TweenInfo.new(0.4), { GroupTransparency = 0 }):Play()

	-- rotate tips, starting at a random one
	task.spawn(function()
		local i = math.random(#TIPS)
		while token == loadToken do
			cardTip.Text = "TIP: " .. TIPS[i]
			i = i % #TIPS + 1
			task.wait(3.5)
		end
	end)
	-- the building name flickers like a dying sign
	task.spawn(function()
		while token == loadToken do
			task.wait(math.random() * 1.6 + 0.4)
			for _ = 1, math.random(1, 3) do
				cardName.TextTransparency = 0.75
				task.wait(0.04 + math.random() * 0.06)
				cardName.TextTransparency = 0
				task.wait(0.04)
			end
		end
		cardName.TextTransparency = 0
	end)
	-- safety net if the server never says "done"
	task.delay(30, hideCard, token)
end

Remotes.Loading.OnClientEvent:Connect(function(kind, a, b)
	if kind == "start" then
		showCard(a)
	elseif kind == "progress" then
		TweenService:Create(barFill, TweenInfo.new(0.25), { Size = UDim2.fromScale(math.clamp(a, 0, 1), 1) }):Play()
		cardStatus.Text = b or ""
	elseif kind == "done" then
		if card.Visible then
			barFill.Size = UDim2.fromScale(1, 1)
			Audio.oneShot2D(SoundService, Config.Sounds.Ding, 1.5, 4)
			hideCard(loadToken)
		else
			setFade(false)
		end
	end
end)

---------------------------------------------------------------- elevator ride

-- An old brass floor indicator: a row of floor lamps and a big amber number.
-- The lamp moves up one floor, with a jolt halfway, while elevator music plays.
local AMBER = C(255, 170, 60)
local LAMP_OFF = C(52, 42, 32)

local ridePanel = make("CanvasGroup", {
	Name = "RidePanel",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(380, 190),
	BackgroundColor3 = C(26, 21, 16),
	GroupTransparency = 1,
	Visible = false,
	ZIndex = 52,
}, gui)
corner(ridePanel, 16)
make("UIStroke", { Color = C(170, 136, 62), Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, ridePanel)
local lampRow = make("Frame", {
	Position = UDim2.new(0, 0, 0, 16),
	Size = UDim2.new(1, 0, 0, 30),
	BackgroundTransparency = 1,
}, ridePanel)
make("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	Padding = UDim.new(0, 8),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, lampRow)
local rideArrow = text(ridePanel, {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(0.5, -58, 0, 102),
	Size = UDim2.fromOffset(52, 52),
	Text = "▲",
	TextColor3 = AMBER,
	Font = Enum.Font.GothamBlack,
})
local rideNumber = text(ridePanel, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0, 102),
	Size = UDim2.fromOffset(130, 90),
	TextColor3 = AMBER,
	Font = Enum.Font.Arcade,
})
local rideCaption = text(ridePanel, {
	Position = UDim2.new(0, 0, 0, 150),
	Size = UDim2.new(1, 0, 0, 24),
	TextColor3 = C(170, 155, 130),
	Font = Enum.Font.GothamBold,
})

local function floorLabel(n, floors)
	return n > floors and "R" or tostring(n)
end

local lamps = {}
local function setLamp(n, lit)
	local l = lamps[n]
	if l then
		l.BackgroundColor3 = lit and AMBER or LAMP_OFF
		l.TextColor3 = lit and C(40, 24, 8) or C(120, 100, 72)
	end
end

local rideToken = 0
local rideSounds = {}
local rideTo, rideFloors = 0, 0

local function stopRideSounds()
	for _, s in rideSounds do
		TweenService:Create(s, TweenInfo.new(0.6), { Volume = 0 }):Play()
		task.delay(0.7, function()
			s:Destroy()
		end)
	end
	table.clear(rideSounds)
end

-- a short thud of the camera as the car settles
local function arrivalThud()
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < 0.45 do
			local k = 1 - (os.clock() - t0) / 0.45
			hum.CameraOffset = Vector3.new(math.random(-10, 10) / 100 * k, math.random(-25, 5) / 100 * k, 0)
			RunService.RenderStepped:Wait()
		end
		hum.CameraOffset = Vector3.zero
	end)
end

local function endRide(token)
	if token ~= rideToken or not ridePanel.Visible then
		return
	end
	rideToken += 1
	local doneToken = rideToken
	stopRideSounds()
	TweenService:Create(ridePanel, TweenInfo.new(0.4), { GroupTransparency = 1 }):Play()
	setFade(false)
	if rideTo > rideFloors then
		-- the roof has no elevator doors to ding, so ding here
		Audio.oneShot2D(SoundService, Config.Sounds.Ding, 2, 4)
	end
	arrivalThud()
	task.delay(0.45, function()
		if rideToken == doneToken then
			ridePanel.Visible = false
			ridePanel.Position = UDim2.fromScale(0.5, 0.5)
		end
	end)
end

local function startRide(from, to, floors)
	rideToken += 1
	local token = rideToken
	rideTo, rideFloors = to, floors

	for _, l in lamps do
		l:Destroy()
	end
	table.clear(lamps)
	for n = 1, floors + 1 do
		local l = text(lampRow, {
			Size = UDim2.fromOffset(30, 30),
			BackgroundTransparency = 0,
			Text = floorLabel(n, floors),
			Font = Enum.Font.GothamBlack,
			LayoutOrder = n,
		})
		corner(l, 15)
		lamps[n] = l
		setLamp(n, n == from)
	end
	rideNumber.Text = floorLabel(from, floors)
	rideCaption.Text = to > floors and "TO THE ROOF..." or "GOING UP..."

	stopRideSounds()
	local music = Audio.make2D(SoundService, Config.Sounds.ElevatorMusic, 0.3, true)
	local rumble = Audio.make2D(SoundService, Config.Sounds.ShaftRumble, 0.35, true)
	music:Play()
	rumble:Play()
	rideSounds = { music, rumble }

	setFade(true)
	ridePanel.Visible = true
	TweenService:Create(ridePanel, TweenInfo.new(0.3), { GroupTransparency = 0 }):Play()

	task.spawn(function()
		local t0 = os.clock()
		local jolted, moved = false, false
		while token == rideToken do
			local t = os.clock() - t0
			-- the jolt: a hard shake and the lamps cut out for a moment
			local shake = (t > 0.9 and t < 1.2) and 8 or 2
			ridePanel.Position = UDim2.new(0.5, math.random(-shake, shake), 0.5, math.random(-shake, shake))
			if t > 0.9 and not jolted then
				jolted = true
				task.spawn(function()
					for _ = 1, 2 do
						for n in lamps do
							setLamp(n, false)
						end
						rideNumber.TextTransparency = 0.85
						task.wait(0.08)
						for n in lamps do
							setLamp(n, n == (moved and to or from))
						end
						rideNumber.TextTransparency = 0
						task.wait(0.07)
					end
				end)
			end
			if t > 1.6 and not moved then
				moved = true
				setLamp(from, false)
				setLamp(to, true)
				rideNumber.Text = floorLabel(to, floors)
			end
			rideArrow.TextTransparency = (math.floor(t / 0.35) % 2 == 0) and 0 or 0.8
			task.wait(0.03)
		end
		rideNumber.TextTransparency = 0
	end)
	-- safety net if the server never says "done"
	task.delay(10, endRide, token)
end

Remotes.Ride.OnClientEvent:Connect(function(kind, from, to, floors)
	if kind == "start" then
		startRide(from, to, floors)
	elseif kind == "done" then
		endRide(rideToken)
	end
end)

---------------------------------------------------------------- jumpscare
-- About 1.1 s, inside the 1.3 s before the server kills: a white flash, the face
-- slams in already huge with its jaw dropping, then shakes, glitches and
-- lunges until a pair of screen-sized jaws snaps shut and it cuts to black.
-- Two flashes in all (well under 3 a second) for photosensitive players.

local HapticService = game:GetService("HapticService")

local SCARE_RED = C(58, 0, 6)
local LUNGE_AT = 0.88 -- the face rushes in so you end up inside the mouth
local JAWS_AT = 1.0 -- the screen jaws start to close
local CHOMP_AT = 1.1 -- and meet

local scare = make("Frame", {
	Name = "Jumpscare",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = SCARE_RED,
	Visible = false,
	ZIndex = 60,
	ClipsDescendants = true,
}, gui)
coverEdges(scare)

local FACE_COLOR = C(82, 10, 16)
local face = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.55),
	Size = UDim2.fromScale(1.05, 1.05),
	BackgroundColor3 = FACE_COLOR,
	ZIndex = 61,
}, scare)
make("UIAspectRatioConstraint", { AspectRatio = 1, DominantAxis = Enum.DominantAxis.Height }, face)
corner(face, 1000)
make("UIStroke", { Color = C(14, 0, 2), Thickness = 14 }, face)
-- shade the brow and chin so the face looks lit from the middle
make("UIGradient", {
	Rotation = 90,
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, C(70, 70, 70)),
		ColorSequenceKeypoint.new(0.45, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, C(50, 50, 50)),
	}),
}, face)
local faceScale = make("UIScale", {}, face)

-- Teeth and gum strips are sized off their parent's width (RelativeXX) so they
-- keep their size while the mouth opens.
local function tooth(parent, x, y, size, color, z)
	make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromScale(size, size),
		SizeConstraint = Enum.SizeConstraint.RelativeXX,
		Rotation = 45,
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = z,
	}, parent)
end

-- deep dark sockets with glowing slit eyes, half shut under a heavy brow
local SOCKET = C(16, 0, 2)
local pupils = {}
local function eye(x)
	local socket = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, 0.33),
		Size = UDim2.fromScale(0.27, 0.27),
		BackgroundColor3 = SOCKET,
		ZIndex = 62,
	}, face)
	corner(socket, 1000)
	local iris = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.56),
		Size = UDim2.fromScale(0.56, 0.56),
		BackgroundColor3 = C(255, 205, 50),
		ZIndex = 63,
	}, socket)
	corner(iris, 1000)
	make("UIStroke", { Color = C(255, 50, 0), Thickness = 8, Transparency = 0.15 }, iris)
	local pupil = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.32, 0.9),
		BackgroundColor3 = Color3.new(0, 0, 0),
		ZIndex = 64,
	}, iris)
	corner(pupil, 1000)
	table.insert(pupils, pupil)
	make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.12),
		Size = UDim2.fromScale(1.35, 0.5),
		Rotation = x < 0.5 and 20 or -20,
		BackgroundColor3 = SOCKET,
		BorderSizePixel = 0,
		ZIndex = 65,
	}, socket)
end
eye(0.3)
eye(0.7)

-- a CanvasGroup so the rotated teeth are clipped to the mouth
local mouth = make("CanvasGroup", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.86, 0.1),
	BackgroundColor3 = C(6, 0, 0),
	ZIndex = 62,
}, face)
corner(mouth, 50)
local throat = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.55),
	Size = UDim2.fromScale(0.3, 0.55),
	BackgroundColor3 = C(90, 0, 10),
	BackgroundTransparency = 0.6,
	ZIndex = 63,
}, mouth)
corner(throat, 1000)
local tongue = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 1),
	Size = UDim2.fromScale(0.46, 0.38),
	BackgroundColor3 = C(120, 22, 40),
	ZIndex = 64,
}, mouth)
corner(tongue, 1000)
for _, top in { true, false } do
	make("Frame", {
		AnchorPoint = Vector2.new(0, top and 0 or 1),
		Position = UDim2.fromScale(0, top and 0 or 1),
		Size = UDim2.fromScale(1, 0.035),
		SizeConstraint = Enum.SizeConstraint.RelativeXX,
		BackgroundColor3 = C(150, 30, 46),
		BorderSizePixel = 0,
		ZIndex = 65,
	}, mouth)
end
-- uneven, yellowed fangs; a fixed seed keeps the same grin every time
local rng = Random.new(13)
local x = 0
while x < 1.05 do
	local size = rng:NextNumber(0.09, 0.15)
	local shade = rng:NextInteger(170, 230)
	tooth(mouth, x + size * 0.35, 0.02, size, C(shade + 15, shade, shade - 60), 66)
	x += size * 0.72
end
x = rng:NextNumber(0, 0.04)
while x < 1.05 do
	local size = rng:NextNumber(0.08, 0.13)
	local shade = rng:NextInteger(170, 230)
	tooth(mouth, x + size * 0.35, 0.98, size, C(shade + 15, shade, shade - 60), 66)
	x += size * 0.72
end

-- horizontal tears drawn on glitch frames
local TEAR_COLORS = { Color3.new(0, 0, 0), C(255, 40, 40), C(40, 220, 255), C(100, 12, 20) }
local tears = {}
for _ = 1, 5 do
	table.insert(tears, make("Frame", {
		BorderSizePixel = 0,
		BackgroundTransparency = 0.15,
		ZIndex = 66,
		Visible = false,
	}, scare))
end

-- screen-sized jaws: the gum sits above its teeth so only their points show
local function jaw(top)
	local j = make("Frame", {
		Size = UDim2.fromScale(1, 0.5),
		BackgroundTransparency = 1,
		ZIndex = 67,
		Visible = false,
	}, scare)
	local gum = make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C(130, 18, 34),
		BorderSizePixel = 0,
		ZIndex = 69,
	}, j)
	-- darker away from the teeth
	make("UIGradient", {
		Rotation = top and 90 or -90,
		Color = ColorSequence.new(C(25, 25, 25), Color3.new(1, 1, 1)),
	}, gum)
	-- sized off the jaw's height so the bite looks the same on any screen shape
	local jx = top and 0 or 0.04
	while jx < 1.05 do
		local size = rng:NextNumber(0.28, 0.4)
		local shade = rng:NextInteger(170, 230)
		make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(jx, top and 1 or 0),
			Size = UDim2.fromScale(size, size),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
			Rotation = 45,
			BackgroundColor3 = C(shade + 15, shade, shade - 60),
			BorderSizePixel = 0,
			ZIndex = 68,
		}, j)
		jx += 0.08
	end
	return j
end
local topJaw = jaw(true)
local bottomJaw = jaw(false)
local TOP_OPEN, TOP_SHUT = -0.7, -0.08
local BOTTOM_OPEN, BOTTOM_SHUT = 1.2, 0.58

local flash = make("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 75,
}, scare)

local eatenText = text(scare, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.7, 0.14),
	Text = "YOU GOT EATEN!",
	TextColor3 = C(255, 50, 50),
	Font = Enum.Font.Creepster,
	ZIndex = 70,
	Visible = false,
})
local textScale = make("UIScale", {}, eatenText)

local function rumble(level)
	for _, input in { Enum.UserInputType.Gamepad1, Enum.UserInputType.Touch } do
		pcall(function()
			if HapticService:IsVibrationSupported(input) then
				HapticService:SetMotor(input, Enum.VibrationMotor.Large, level)
				HapticService:SetMotor(input, Enum.VibrationMotor.Small, level)
			end
		end)
	end
end

local function backOut(x)
	local c1 = 1.70158
	return 1 + (c1 + 1) * (x - 1) ^ 3 + c1 * (x - 1) ^ 2
end

---------------------------------------------------------------- 3D jumpscare
-- The Blender monster (art/props/build_scare.py) lives in
-- ReplicatedStorage.ElevatorScare. A copy stands far above the map; for the
-- scare the camera is pointed at it, rushes into the mouth and the doors slam
-- shut on it. If the model is missing, the 2D face plays.
-- It is lit by Lighting.Ambient only: point lights this far from the
-- character take longer than the whole scare to show up.

local ContentProvider = game:GetService("ContentProvider")

local STUD = 1 / 0.28 -- studs per metre the model was built in
local STAGE_AT = CFrame.new(0, 4000, 0)

local stage -- set up once, the first time the model is there

local function findPart(model, name)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name == name then
			return d
		end
	end
	return nil
end

local function getStage()
	if stage then
		return stage
	end
	local src = ReplicatedStorage:FindFirstChild("ElevatorScare")
	if not src then
		return nil
	end
	local m = src:Clone()
	m.Name = "ScareStage"
	m:PivotTo(STAGE_AT)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	local doorL, doorR, throat = findPart(m, "DoorL"), findPart(m, "DoorR"), findPart(m, "Throat")
	if not (doorL and doorR and throat) then
		warn("[BrokenElevator] ElevatorScare is missing DoorL/DoorR/Throat; using the 2D scare")
		m:Destroy()
		return nil
	end
	-- work out the monster's frame from its parts, so the import's pivot doesn't matter
	local mid = (doorL.Position + doorR.Position) / 2
	local side = (doorR.Position - doorL.Position) * Vector3.new(1, 0, 1)
	local out = (mid - throat.Position) * Vector3.new(1, 0, 1)
	side, out = side.Unit, out.Unit
	local s = {
		model = m,
		mid = mid,
		side = side,
		out = out,
		doorL = doorL,
		doorR = doorR,
		doorLShut = doorL.CFrame,
		doorRShut = doorR.CFrame,
		doorSlide = 0.67 * STUD, -- each door slides this far into the wall
		needle = findPart(m, "Needle"),
		tongue = findPart(m, "Tongue"),
		pupils = findPart(m, "Pupils"),
	}
	s.needleBase = s.needle and s.needle.CFrame
	s.tongueBase = s.tongue and s.tongue.CFrame
	s.pupilsBase = s.pupils and s.pupils.CFrame
	m.Parent = workspace
	stage = s
	-- fetch the textures now so they don't pop in during the scare
	task.spawn(function()
		pcall(ContentProvider.PreloadAsync, ContentProvider, { m })
	end)
	return s
end

-- the model can arrive after this script starts
task.spawn(function()
	if ReplicatedStorage:WaitForChild("ElevatorScare", 60) then
		getStage()
	end
end)

-- scare lighting: dark, foggy and contrasty (the place's own bloom makes the eyes glow)
local scareFx = {
	make("ColorCorrectionEffect", { Name = "ScareGrade", Enabled = false, Contrast = 0.25, Saturation = 0.1, TintColor = C(255, 235, 230) }, Lighting),
}
local SCARE_AMBIENT = C(150, 104, 92)
local LIGHTING_KEYS = { "Ambient", "OutdoorAmbient", "Brightness", "FogColor", "FogStart", "FogEnd", "ExposureCompensation" }

local function play3D(s)
	local cam = workspace.CurrentCamera
	local saved = {}
	for _, k in LIGHTING_KEYS do
		saved[k] = Lighting[k]
	end
	local savedCam = { type = cam.CameraType, fov = cam.FieldOfView }
	Lighting.Ambient = SCARE_AMBIENT
	Lighting.OutdoorAmbient = C(70, 46, 40)
	Lighting.Brightness = 0
	Lighting.FogColor = Color3.new(0, 0, 0)
	Lighting.FogStart = 12
	Lighting.FogEnd = 48
	Lighting.ExposureCompensation = 0.5
	for _, fx in scareFx do
		fx.Enabled = true
	end
	cam.CameraType = Enum.CameraType.Scriptable

	scare.BackgroundTransparency = 1
	scare.Visible = true
	face.Visible = false -- the 2D face and jaws belong to the fallback
	topJaw.Visible = false
	bottomJaw.Visible = false
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.BackgroundTransparency = 0

	local up = Vector3.yAxis
	local CREEP_END, SLAM_AT, BITE_AT = 0.82, 0.96, 1.08
	local doorOpen = function(k) -- 0 shut .. 1 open
		s.doorL.CFrame = s.doorLShut + (-s.side) * s.doorSlide * k
		s.doorR.CFrame = s.doorRShut + s.side * s.doorSlide * k
	end
	local t0 = os.clock()
	local calmed = false
	while true do
		local t = os.clock() - t0
		if t >= BITE_AT then
			break
		end
		-- the doors burst open, then slam shut on you at the end
		if t < 0.14 then
			doorOpen(backOut(t / 0.14))
		elseif t < SLAM_AT then
			doorOpen(1 + 0.02 * math.sin(t * 50))
		else
			doorOpen(1 - ((t - SLAM_AT) / (BITE_AT - SLAM_AT)) ^ 2)
		end
		-- the camera creeps closer, then rushes right up to the doorway
		local dist, h, fov, shake
		if t < CREEP_END then
			local k = t / CREEP_END
			dist = 8.5 - 2.5 * k
			h = 1.3 - 0.2 * k
			fov = 70 + 10 * k
			shake = if t < 0.3 then 1.4 else 0.5
		else
			local k = math.clamp((t - CREEP_END) / (SLAM_AT - CREEP_END), 0, 1) ^ 2
			dist = 6 - 4.6 * k
			h = 1.1 - 0.6 * k
			fov = 80 + 12 * k
			shake = 2.2
		end
		local eye = s.mid + s.out * dist + up * h
		local target = s.mid - s.out * 3 + up * 0.3
		local jitter = CFrame.Angles(math.rad(math.random(-10, 10) / 10 * shake), math.rad(math.random(-10, 10) / 10 * shake),
			math.rad(math.random(-10, 10) / 10 * shake * 0.6))
		cam.CFrame = CFrame.lookAt(eye, target) * jitter
		cam.Focus = CFrame.new(s.mid) -- render detail centres on Focus, not the camera
		cam.FieldOfView = fov
		-- the dial needle thrashes, the eyes twitch, the tongue licks
		if s.needle then
			local a = math.sin(t * 31) * 1.3 + math.random(-10, 10) / 40
			local p = s.needleBase.Position
			s.needle.CFrame = CFrame.new(p) * CFrame.fromAxisAngle(s.out, a) * (s.needleBase - p)
		end
		if s.pupils then
			s.pupils.CFrame = s.pupilsBase + s.side * math.random(-10, 10) / 100 + up * math.random(-6, 6) / 100
		end
		if s.tongue then
			local hinge = s.tongueBase.Position - s.out * 1.75 * STUD -- its root, back in the throat
			local a = 0.07 * math.sin(t * 9)
			s.tongue.CFrame = CFrame.new(hinge) * CFrame.fromAxisAngle(s.side, a) * (s.tongueBase - hinge)
		end
		-- the light buzzes and now and then nearly dies
		local k = if math.random() < 0.06 then 0.3 else 0.85 + math.random() * 0.3
		Lighting.Ambient = SCARE_AMBIENT:Lerp(Color3.new(0, 0, 0), 1 - math.min(k, 1))
		-- odd torn frames, like a broken camera feed
		local glitch = math.random() < 0.07
		for _, bar in tears do
			bar.Visible = glitch and math.random() < 0.7
			if bar.Visible then
				bar.Position = UDim2.fromScale(0, math.random())
				bar.Size = UDim2.fromScale(1, 0.01 + math.random() * 0.04)
				bar.BackgroundColor3 = TEAR_COLORS[math.random(#TEAR_COLORS)]
			end
		end
		flash.BackgroundTransparency = math.clamp(t / 0.16, 0, 1)
		if not calmed and t > 0.3 then
			calmed = true
			rumble(0.45)
		end
		RunService.RenderStepped:Wait()
	end

	-- the bite: black, then put the world back behind it
	scare.BackgroundColor3 = Color3.new(0, 0, 0)
	scare.BackgroundTransparency = 0
	for _, bar in tears do
		bar.Visible = false
	end
	doorOpen(0)
	if s.needle then
		s.needle.CFrame = s.needleBase
	end
	if s.pupils then
		s.pupils.CFrame = s.pupilsBase
	end
	if s.tongue then
		s.tongue.CFrame = s.tongueBase
	end
	for _, fx in scareFx do
		fx.Enabled = false
	end
	for k, v in saved do
		Lighting[k] = v
	end
	cam.FieldOfView = savedCam.fov
	cam.CameraType = if savedCam.type == Enum.CameraType.Scriptable then Enum.CameraType.Custom else savedCam.type
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		cam.CameraSubject = hum
	end
end

local function play2D()
	scare.BackgroundColor3 = SCARE_RED
	scare.BackgroundTransparency = 0
	scare.Visible = true
	face.Visible = true
	topJaw.Visible = true
	bottomJaw.Visible = true
	topJaw.Position = UDim2.fromScale(0, TOP_OPEN)
	bottomJaw.Position = UDim2.fromScale(0, BOTTOM_OPEN)
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.BackgroundTransparency = 0

	local t0 = os.clock()
	local calmed = false
	while true do
		local t = os.clock() - t0
		if t >= CHOMP_AT then
			break
		end
		-- size: slam in, creep closer, then rush in so the mouth fills the screen
		local s, y = 1.35, 0.55
		if t < 0.14 then
			s = 0.55 + 0.55 * backOut(t / 0.14)
		elseif t < LUNGE_AT then
			s = 1.1 + 0.25 * (t - 0.14) / (LUNGE_AT - 0.14)
		else
			local k = ((t - LUNGE_AT) / (CHOMP_AT - LUNGE_AT)) ^ 2
			s = 1.35 + 2.2 * k
			y = 0.55 - 0.7 * k
		end
		faceScale.Scale = s
		-- the jaw drops open and quivers; the pupils shrink to slits
		local open = 0.1 + 0.32 * backOut(math.clamp((t - 0.03) / 0.2, 0, 1)) + 0.025 * math.sin(t * 45)
		mouth.Size = UDim2.fromScale(0.86, open)
		local pw = 0.32 - 0.24 * math.clamp(t / 0.18, 0, 1)
		for _, p in pupils do
			p.Size = UDim2.fromScale(pw, 0.9)
		end
		-- shake, with the odd glitch frame that tears the picture sideways
		local amp = if t < 0.3 then 36 elseif t < LUNGE_AT then 18 else 44
		local dx, dy = math.random(-amp, amp), math.random(-amp, amp)
		local glitch = math.random() < 0.12
		if glitch then
			dx += math.random(-140, 140)
		end
		face.Position = UDim2.new(0.5, dx, y, dy)
		face.Rotation = math.random(-40, 40) / 10
		for _, bar in tears do
			bar.Visible = glitch and math.random() < 0.7
			if bar.Visible then
				bar.Position = UDim2.fromScale(0, math.random())
				bar.Size = UDim2.fromScale(1, 0.01 + math.random() * 0.05)
				bar.BackgroundColor3 = TEAR_COLORS[math.random(#TEAR_COLORS)]
			end
		end
		flash.BackgroundTransparency = math.clamp(t / 0.16, 0, 1)
		local jk = math.clamp((t - JAWS_AT) / (CHOMP_AT - JAWS_AT), 0, 1) ^ 2
		topJaw.Position = UDim2.fromScale(0, TOP_OPEN + (TOP_SHUT - TOP_OPEN) * jk)
		bottomJaw.Position = UDim2.fromScale(0, BOTTOM_OPEN + (BOTTOM_SHUT - BOTTOM_OPEN) * jk)
		if not calmed and t > 0.3 then
			calmed = true
			rumble(0.45)
		end
		RunService.RenderStepped:Wait()
	end

	for _, bar in tears do
		bar.Visible = false
	end
	face.Visible = false
	scare.BackgroundColor3 = Color3.new(0, 0, 0)
	local t1 = os.clock()
	while os.clock() - t1 < 0.16 do
		local ox = math.random(-22, 22)
		topJaw.Position = UDim2.new(0, ox, TOP_SHUT, math.random(-12, 12))
		bottomJaw.Position = UDim2.new(0, ox, BOTTOM_SHUT, math.random(-12, 12))
		RunService.RenderStepped:Wait()
	end
	topJaw.Visible = false
	bottomJaw.Visible = false
end

local scaring = false
Remotes.Jumpscare.OnClientEvent:Connect(function(_cause)
	if scaring then
		return
	end
	scaring = true
	-- one roar stacked three ways: raw, a pitched-up screech and a sub rumble
	local roar = Config.Sounds.ScaryRoar
	Audio.oneShot2DFx(SoundService, roar, { volume = 4, distortion = 0.5, life = 6 })
	Audio.oneShot2DFx(SoundService, roar, { volume = 2.5, speed = 1.6, distortion = 0.7, life = 4 })
	Audio.oneShot2DFx(SoundService, roar, { volume = 4, speed = 0.5, distortion = 0.3, life = 10 })
	rumble(1)
	eatenText.Visible = false

	local s = getStage()
	local ok, err = pcall(function()
		if s then
			play3D(s)
		else
			play2D()
		end
	end)
	if not ok then
		warn("[BrokenElevator] jumpscare failed: " .. tostring(err))
		local cam = workspace.CurrentCamera
		cam.CameraType = Enum.CameraType.Custom
		cam.FieldOfView = 70
	end

	-- CHOMP
	scare.Visible = true
	scare.BackgroundColor3 = Color3.new(0, 0, 0)
	scare.BackgroundTransparency = 0
	Audio.oneShot2DFx(SoundService, Config.Sounds.ScaryRoar, { volume = 5, speed = 0.35, distortion = 0.85, life = 8 })
	rumble(1)
	flash.BackgroundColor3 = C(170, 0, 0)
	flash.BackgroundTransparency = 0.25
	TweenService:Create(flash, TweenInfo.new(0.25), { BackgroundTransparency = 1 }):Play()

	-- a beat of black, then the words slam in
	task.wait(0.3)
	rumble(0)
	eatenText.Visible = true
	textScale.Scale = 2.6
	TweenService:Create(textScale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.spawn(function()
		local t2 = os.clock()
		while eatenText.Visible and os.clock() - t2 < 0.6 do
			local fade = 1 - (os.clock() - t2) / 0.6
			local a = math.floor(14 * fade)
			eatenText.Position = UDim2.new(0.5, math.random(-a, a), 0.5, math.random(-a, a))
			eatenText.Rotation = math.random(-30, 30) / 10 * fade
			RunService.RenderStepped:Wait()
		end
		eatenText.Position = UDim2.fromScale(0.5, 0.5)
		eatenText.Rotation = 0
	end)

	-- stays black until the next character spawns (or a few seconds pass)
	local t3 = os.clock()
	local spawned = false
	local conn = player.CharacterAdded:Connect(function()
		spawned = true
	end)
	while not spawned and os.clock() - t3 < Config.RespawnTime + 3 do
		task.wait(0.1)
	end
	conn:Disconnect()
	task.wait(0.4)
	TweenService:Create(scare, TweenInfo.new(0.8), { BackgroundTransparency = 1 }):Play()
	task.wait(0.8)
	scare.Visible = false
	scare.BackgroundColor3 = SCARE_RED
	eatenText.Visible = false
	faceScale.Scale = 1
	face.Position = UDim2.fromScale(0.5, 0.55)
	face.Rotation = 0
	scaring = false
end)

---------------------------------------------------------------- evil elevator build-up
-- Elevator.luau (server) sends Remotes.Dread while an evil car comes to this
-- floor: "start", "bang" (twice), "blackout", then "burst" as the doors open.
-- Lights flicker at most a few times a second (photosensitivity).

local dread -- the build-up in progress, if any
local HEART_SLOW, HEART_FAST = 0.95, 0.38 -- seconds between heartbeats, first and last

local function nearDoor(pos)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return 0
	end
	return math.clamp(1 - ((root.Position - pos).Magnitude - 12) / 50, 0, 1)
end

local function setLamp(part, s, on)
	if s.on == on then
		return
	end
	s.on = on
	part.Material = on and s.material or Enum.Material.SmoothPlastic
	part.Color = on and s.color or s.color:Lerp(Color3.new(0, 0, 0), 0.8)
	if s.light then
		s.light.Enabled = on and s.enabled
	end
end

local function dreadEnd()
	local d = dread
	if not d then
		return
	end
	dread = nil
	RunService:UnbindFromRenderStep("DreadShake")
	for part, s in d.lights do
		if part.Parent then
			setLamp(part, s, true)
		end
	end
	Lighting.ExposureCompensation = d.exposure
	rumble(0)
end

local function heartbeat(d, k)
	local vol = (0.7 + 1.5 * k) * (0.6 + 0.4 * nearDoor(d.door))
	Audio.oneShot2DFx(SoundService, Config.Sounds.HeartThud, { volume = vol, speed = 0.75, life = 2 })
	task.delay(0.17, function()
		if dread == d and not d.dark then
			Audio.oneShot2DFx(SoundService, Config.Sounds.HeartThud, { volume = vol * 0.65, speed = 0.85, life = 2 })
		end
	end)
end

local function dreadStart(doorPos, lights, length)
	dreadEnd()
	local d = {
		door = doorPos,
		t0 = os.clock(),
		length = length,
		lights = {},
		kick = 0,
		dark = false,
		exposure = Lighting.ExposureCompensation,
	}
	dread = d
	for _, p in lights do
		if typeof(p) == "Instance" and p:IsA("BasePart") then
			local l = p:FindFirstChildWhichIsA("Light")
			d.lights[p] = {
				material = p.Material,
				color = p.Color,
				light = l,
				enabled = if l then l.Enabled else false,
				on = true,
				next = 0,
				near = math.clamp(1 - (p.Position - doorPos).Magnitude / 70, 0.2, 1),
			}
		end
	end

	task.spawn(function()
		local nextBeat = 0
		while dread == d do
			local now = os.clock()
			local t = now - d.t0
			if t > d.length + 4 then -- the burst never came (left the floor, run ended)
				dreadEnd()
				break
			end
			local k = math.clamp(t / d.length, 0, 1)
			if not d.dark then
				if now >= nextBeat then
					heartbeat(d, k)
					nextBeat = now + HEART_SLOW + (HEART_FAST - HEART_SLOW) * k
				end
				-- the lights stutter more and more, worst next to the doors
				for p, s in d.lights do
					if p.Parent and now >= s.next then
						local stress = k * s.near
						if s.on and math.random() < 0.15 + 0.85 * stress then
							setLamp(p, s, false)
							s.next = now + 0.06 + math.random() * 0.14
						else
							setLamp(p, s, true)
							s.next = now + 0.4 + math.random() * 2.4 * (1 - stress)
						end
					end
				end
			end
			task.wait(0.03)
		end
	end)

	-- the floor shudders as it comes: a growing tremble, kicks on every bang
	RunService:BindToRenderStep("DreadShake", Enum.RenderPriority.Camera.Value + 1, function(dt)
		if d.dark then
			return
		end
		local k = math.clamp((os.clock() - d.t0) / d.length, 0, 1)
		d.kick = math.max(d.kick - dt * 2.5, 0)
		local amp = (0.25 * k + 2 * d.kick) * nearDoor(d.door)
		if amp > 0.01 then
			local r = function()
				return math.rad((math.random() * 2 - 1) * amp)
			end
			local cam = workspace.CurrentCamera
			cam.CFrame *= CFrame.Angles(r(), r(), r() * 0.5)
		end
	end)
end

Remotes.Dread.OnClientEvent:Connect(function(kind, doorPos, a, b)
	if kind == "start" then
		dreadStart(doorPos, a, b)
		return
	end
	local d = dread
	if not d then
		return
	end
	if kind == "bang" then
		local strength = a or 1
		d.kick = 0.5 + 0.5 * strength
		rumble(0.4 + 0.4 * strength * nearDoor(d.door))
		task.delay(0.25, function()
			if dread == d then
				rumble(0)
			end
		end)
	elseif kind == "blackout" then
		-- the power dies with the breathing: dark, still and silent
		d.dark = true
		for p, s in d.lights do
			if p.Parent then
				setLamp(p, s, false)
			end
		end
		Lighting.ExposureCompensation = d.exposure - 1.3
		Audio.oneShot2DFx(SoundService, Config.Sounds.FuseZap, { volume = 0.8, speed = 0.6, life = 3 })
	elseif kind == "burst" then
		dreadEnd()
	end
end)
player.CharacterRemoving:Connect(dreadEnd)

---------------------------------------------------------------- shaft warning

local warnFrame = make("Frame", {
	Name = "ShaftWarning",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = C(255, 0, 0),
	BackgroundTransparency = 1,
	ZIndex = 20,
	Visible = false,
}, gui)
make("UIGradient", {
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(0.25, 1),
		NumberSequenceKeypoint.new(0.75, 1),
		NumberSequenceKeypoint.new(1, 0.2),
	}),
}, warnFrame)
local warnText = text(gui, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.3),
	Size = UDim2.fromScale(0.7, 0.09),
	Text = "",
	TextColor3 = C(255, 70, 60),
	TextStrokeTransparency = 0,
	Font = Enum.Font.GothamBlack,
	ZIndex = 21,
	Visible = false,
})
-- how to get off the ladder: humanoids can't shimmy sideways, so you jump
local warnHint = text(gui, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.37),
	Size = UDim2.fromScale(0.5, 0.05),
	Text = "JUMP TOWARD A VENT!",
	TextColor3 = C(255, 235, 200),
	TextStrokeTransparency = 0,
	Font = Enum.Font.GothamBlack,
	ZIndex = 21,
	Visible = false,
})

-- marker that points at the nearest vent: sits over it when on screen,
-- clings to the screen edge with an arrow when it isn't
local VENT_GREEN = C(60, 255, 120)
local ventMarker = make("Frame", {
	Name = "VentMarker",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromOffset(140, 104),
	BackgroundTransparency = 1,
	ZIndex = 22,
	Visible = false,
}, gui)
local ventArrow = text(ventMarker, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.3),
	Size = UDim2.fromOffset(64, 64),
	Text = "▼",
	TextColor3 = VENT_GREEN,
	TextStrokeTransparency = 0,
	ZIndex = 23,
})
local ventLabel = text(ventMarker, {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.6),
	Size = UDim2.new(1, 0, 0.36, 0),
	TextColor3 = VENT_GREEN,
	TextStrokeTransparency = 0,
	Font = Enum.Font.GothamBlack,
	ZIndex = 23,
})

local function inBox(box, pos, margin)
	local p = box.cf:PointToObjectSpace(pos)
	local h = box.size / 2 + Vector3.one * margin
	return math.abs(p.X) <= h.X and math.abs(p.Y) <= h.Y and math.abs(p.Z) <= h.Z
end

local function placeVentMarker(target, dist, t)
	local cam = workspace.CurrentCamera
	local vp = cam.ViewportSize
	local sp, onScreen = cam:WorldToViewportPoint(target)
	ventLabel.Text = string.format("VENT  %d", math.floor(dist + 0.5))
	if onScreen then
		-- bob just above the vent, arrow pointing down at it
		local bob = math.sin(t * 8) * 6
		ventMarker.Position = UDim2.fromOffset(sp.X, sp.Y - 50 + bob)
		ventArrow.Text = "▼"
		ventArrow.Rotation = 0
		return
	end
	local center = vp / 2
	local dir = Vector2.new(sp.X, sp.Y) - center
	if sp.Z < 0 then
		dir = -dir -- behind the camera: the projection is mirrored
	end
	if dir.Magnitude < 1 then
		dir = Vector2.new(0, 1)
	end
	local margin = 70
	local scale = math.min((center.X - margin) / math.max(math.abs(dir.X), 1e-3), (center.Y - margin) / math.max(math.abs(dir.Y), 1e-3))
	local edge = center + dir * scale
	ventMarker.Position = UDim2.fromOffset(edge.X, edge.Y)
	ventArrow.Text = "▲"
	ventArrow.Rotation = math.deg(math.atan2(dir.Y, dir.X)) + 90
end

local warnToken = 0
Remotes.ShaftWarning.OnClientEvent:Connect(function(seconds, ventBoxes)
	warnToken += 1
	local token = warnToken
	warnFrame.Visible = true
	warnText.Visible = true
	local t0 = os.clock()
	while os.clock() - t0 < seconds and token == warnToken do
		local t = os.clock() - t0
		local left = math.ceil(seconds - t)
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")

		-- find the nearest vent, and whether we're already in one
		local nearest, nearestDist, safe = nil, math.huge, false
		if root and ventBoxes then
			for _, box in ventBoxes do
				if inBox(box, root.Position, 0.5) then
					safe = true
				end
				local d = (box.cf.Position - root.Position).Magnitude
				if d < nearestDist then
					nearest, nearestDist = box, d
				end
			end
		end

		if safe then
			warnText.Text = "SAFE IN THE VENT! STAY PUT! " .. left
			warnText.TextColor3 = VENT_GREEN
			warnFrame.BackgroundColor3 = C(0, 200, 80)
			ventMarker.Visible = false
			warnHint.Visible = false
		else
			warnText.Text = "SOMETHING IS COMING! GET IN A VENT! " .. left
			warnText.TextColor3 = C(255, 70, 60)
			warnFrame.BackgroundColor3 = C(255, 0, 0)
			ventMarker.Visible = nearest ~= nil
			warnHint.Visible = true
			if nearest then
				placeVentMarker(nearest.cf.Position, nearestDist, t)
			end
		end
		warnFrame.BackgroundTransparency = 0.55 + 0.35 * math.abs(math.sin(t * 6))
		RunService.RenderStepped:Wait()
	end
	if token == warnToken then
		warnFrame.Visible = false
		warnText.Visible = false
		warnHint.Visible = false
		ventMarker.Visible = false
		warnText.TextColor3 = C(255, 70, 60)
		warnFrame.BackgroundColor3 = C(255, 0, 0)
	end
end)

---------------------------------------------------------------- keypad

local keypad = make("Frame", {
	Name = "Keypad",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(300, 430),
	BackgroundColor3 = C(28, 30, 34),
	Visible = false,
	ZIndex = 30,
}, gui)
corner(keypad, 14)
make("UIStroke", { Color = C(90, 255, 120), Thickness = 2 }, keypad)
local display = text(keypad, {
	Position = UDim2.new(0, 20, 0, 20),
	Size = UDim2.new(1, -40, 0, 60),
	BackgroundTransparency = 0,
	BackgroundColor3 = C(8, 20, 10),
	TextColor3 = C(90, 255, 120),
	Font = Enum.Font.Arcade,
	ZIndex = 31,
})
corner(display, 8)
local entry, needed, keypadFloor = "", 4, 0
local function refreshDisplay(msg)
	if msg then
		display.Text = msg
		return
	end
	local s = {}
	for i = 1, needed do
		table.insert(s, entry:sub(i, i) ~= "" and entry:sub(i, i) or "_")
	end
	display.Text = table.concat(s, " ")
end
local function closeKeypad()
	keypad.Visible = false
end
local busy = false
local function submit()
	if busy or #entry < needed then
		return
	end
	busy = true
	local ok = Remotes.SubmitCode:InvokeServer(keypadFloor, entry)
	if ok then
		refreshDisplay("OPEN")
		task.wait(0.6)
		closeKeypad()
	else
		refreshDisplay("WRONG")
		task.wait(0.7)
		entry = ""
		refreshDisplay()
	end
	busy = false
end
local keys = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "CLR", "0", "OK" }
for i, k in keys do
	local col = (i - 1) % 3
	local row = math.floor((i - 1) / 3)
	local b = make("TextButton", {
		Position = UDim2.new(0, 20 + col * 90, 0, 100 + row * 75),
		Size = UDim2.fromOffset(80, 65),
		BackgroundColor3 = k == "OK" and C(40, 120, 60) or (k == "CLR" and C(120, 50, 40) or C(55, 58, 64)),
		Text = k,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		ZIndex = 31,
	}, keypad)
	corner(b, 8)
	b.Activated:Connect(function()
		if busy then
			return
		end
		if k == "CLR" then
			entry = ""
		elseif k == "OK" then
			task.spawn(submit)
			return
		elseif #entry < needed then
			entry ..= k
		end
		refreshDisplay()
	end)
end
local closeButton = make("TextButton", {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -6, 0, -36),
	Size = UDim2.fromOffset(30, 30),
	BackgroundColor3 = C(120, 40, 40),
	Text = "X",
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBlack,
	TextScaled = true,
	ZIndex = 31,
}, keypad)
corner(closeButton, 6)
closeButton.Activated:Connect(closeKeypad)

Remotes.OpenKeypad.OnClientEvent:Connect(function(floorIndex, digits)
	keypadFloor = floorIndex
	needed = digits
	entry = ""
	refreshDisplay()
	keypad.Visible = true
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if not keypad.Visible or processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.Escape then
		closeKeypad()
	elseif input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter then
		task.spawn(submit)
	elseif input.KeyCode == Enum.KeyCode.Backspace then
		entry = entry:sub(1, -2)
		refreshDisplay()
	else
		local name = input.KeyCode.Name
		local digit = name:match("^Keypad(%d)$")
		if not digit then
			local words = { Zero = "0", One = "1", Two = "2", Three = "3", Four = "4", Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9" }
			digit = words[name]
		end
		if digit and #entry < needed and not busy then
			entry ..= digit
			refreshDisplay()
		end
	end
end)

---------------------------------------------------------------- escaped / run end

local banner = text(gui, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.4),
	Size = UDim2.fromScale(0.7, 0.14),
	Text = "",
	TextColor3 = C(120, 255, 140),
	TextStrokeTransparency = 0,
	Font = Enum.Font.GothamBlack,
	Visible = false,
	ZIndex = 40,
})

Remotes.Escaped.OnClientEvent:Connect(function()
	banner.Text = "YOU ESCAPED!"
	banner.Visible = true
	Audio.oneShot2D(SoundService, Config.Sounds.Ding, 2, 4)
	task.delay(5, function()
		banner.Visible = false
	end)
end)

-- The results screen: your result, the run's time and call-button gambles, a
-- row per player, and PLAY AGAIN / LOBBY. It stays up until you pick one.
local RESULTS_W, ROW, ROWS_Y = 480, 38, 146
local GREEN, RED = C(120, 255, 140), C(255, 90, 80)

local results = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(RESULTS_W, 300),
	BackgroundColor3 = C(14, 12, 12),
	BackgroundTransparency = 0.05,
	Visible = false,
	ZIndex = 45,
}, gui)
corner(results, 14)
local resultsStroke = make("UIStroke", { Color = C(255, 80, 70), Thickness = 2 }, results)
local resultsHead = text(results, {
	Position = UDim2.fromOffset(20, 14),
	Size = UDim2.new(1, -40, 0, 42),
	Font = Enum.Font.GothamBlack,
	ZIndex = 46,
})
local resultsSub = text(results, {
	Position = UDim2.fromOffset(20, 58),
	Size = UDim2.new(1, -40, 0, 20),
	Font = Enum.Font.GothamBold,
	TextColor3 = C(170, 160, 150),
	ZIndex = 46,
})

local function statBox(x, label)
	local box = make("Frame", {
		Position = UDim2.new(x, x == 0 and 20 or 6, 0, 88),
		Size = UDim2.new(0.5, -26, 0, 46),
		BackgroundColor3 = C(30, 25, 22),
		ZIndex = 46,
	}, results)
	corner(box, 8)
	text(box, {
		Position = UDim2.fromOffset(0, 4),
		Size = UDim2.new(1, 0, 0, 14),
		Text = label,
		Font = Enum.Font.GothamBold,
		TextColor3 = C(150, 140, 130),
		ZIndex = 47,
	})
	return text(box, {
		Position = UDim2.fromOffset(6, 18),
		Size = UDim2.new(1, -12, 0, 24),
		Font = Enum.Font.GothamBlack,
		ZIndex = 47,
	})
end
local statTime = statBox(0, "TIME")
local statCalls = statBox(0.5, "CALL BUTTON")

local resultsRows = make("Frame", {
	Position = UDim2.fromOffset(20, ROWS_Y),
	Size = UDim2.new(1, -40, 0, 0),
	BackgroundTransparency = 1,
	ZIndex = 46,
}, results)

local function resultsButton(label, x, color)
	local b = make("TextButton", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(x, x == 0 and 20 or 6, 1, -16),
		Size = UDim2.new(0.5, -26, 0, 48),
		BackgroundColor3 = color,
		Text = label,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBlack,
		TextSize = 20,
		ZIndex = 47,
	}, results)
	corner(b, 10)
	return b
end
local againButton = resultsButton("PLAY AGAIN", 0, C(40, 130, 60))
local lobbyButton = resultsButton("LOBBY", 0.5, C(70, 60, 56))

local function clock(seconds)
	seconds = math.max(0, math.floor(seconds or 0))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local resultsToken = 0
local resultsBuilding
local function closeResults()
	resultsToken += 1
	results.Visible = false
end
againButton.Activated:Connect(function()
	if resultsBuilding then
		Remotes.RunEnd:FireServer("again", resultsBuilding)
	end
	closeResults()
end)
lobbyButton.Activated:Connect(closeResults)

Remotes.RunEnd.OnClientEvent:Connect(function(data)
	resultsBuilding = data.id
	local list = table.clone(data.players or {})
	-- escapers first (fastest first), then by how high they got
	table.sort(list, function(a, b)
		if a.escaped ~= b.escaped then
			return a.escaped
		end
		if a.escaped then
			return (a.escapeTime or 0) < (b.escapeTime or 0)
		end
		return (a.floor or 0) > (b.floor or 0)
	end)

	local me
	for _, r in list do
		if r.userId == player.UserId then
			me = r
		end
	end
	local won = me and me.escaped
	resultsHead.Text = won and "YOU ESCAPED!" or "YOU GOT EATEN"
	resultsHead.TextColor3 = won and GREEN or RED
	resultsStroke.Color = won and C(90, 220, 110) or C(255, 80, 70)
	resultsSub.Text = string.format("%s   %s%s", (data.building or ""):upper(), string.rep("★", data.stars or 0), string.rep("☆", 5 - (data.stars or 0)))

	statTime.Text = clock(data.time)
	local g = data.gambles or { won = 0, lost = 0 }
	if g.won + g.lost == 0 then
		statCalls.Text = "<font color='#999999'>never pressed</font>"
	else
		statCalls.Text = string.format("<font color='#7dff8a'>%d ride%s</font>  ·  <font color='#ff6a5a'>%d evil</font>", g.won, g.won == 1 and "" or "s", g.lost)
	end

	resultsRows:ClearAllChildren()
	for i, r in list do
		local row = make("Frame", {
			Position = UDim2.fromOffset(0, (i - 1) * ROW),
			Size = UDim2.new(1, 0, 0, ROW - 6),
			BackgroundColor3 = r.userId == player.UserId and C(44, 36, 28) or C(26, 22, 20),
			ZIndex = 46,
		}, resultsRows)
		corner(row, 8)
		local headImg = make("ImageLabel", {
			Position = UDim2.fromOffset(4, 3),
			Size = UDim2.fromOffset(26, 26),
			BackgroundColor3 = C(40, 34, 30),
			Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=48&h=48", r.userId or 0),
			ZIndex = 47,
		}, row)
		corner(headImg, 13)
		text(row, {
			Position = UDim2.fromOffset(38, 6),
			Size = UDim2.new(0.5, -40, 0, 20),
			Text = r.name or "?",
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Enum.Font.GothamBold,
			ZIndex = 47,
		})
		local outcome
		if r.escaped then
			outcome = string.format("<font color='#7dff8a'>ESCAPED  %s</font>", clock(r.escapeTime))
		else
			outcome = string.format("<font color='#ff6a5a'>EATEN</font> <font color='#aaaaaa'>on floor %d</font>", r.floor or 1)
		end
		if data.respawn and (r.deaths or 0) > 0 then
			outcome ..= string.format("  <font color='#aaaaaa'>☠ %d</font>", r.deaths)
		end
		text(row, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -10, 0, 7),
			Size = UDim2.new(0.5, 0, 0, 18),
			Text = outcome,
			TextXAlignment = Enum.TextXAlignment.Right,
			Font = Enum.Font.GothamBold,
			ZIndex = 47,
		})
	end
	results.Size = UDim2.fromOffset(RESULTS_W, ROWS_Y + #list * ROW + 8 + 48 + 16)

	resultsToken += 1
	local token = resultsToken
	results.Visible = true
	-- don't leave it up forever if nobody clicks
	task.delay(45, function()
		if resultsToken == token then
			closeResults()
		end
	end)
end)

---------------------------------------------------------------- climb tracker

-- A thin shaft on the right edge: one row per floor (R = roof at the top) with
-- each teammate's avatar head on the floor they're on.
local ROW_H, HEAD, HEAD_STEP, LABEL_W = 24, 20, 14, 18
local STATE_RING = {
	alive = C(230, 220, 210),
	dead = C(255, 70, 60),
	out = C(110, 100, 100),
	escaped = C(90, 255, 120),
}

local climb = make("Frame", {
	Name = "Climb",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -14, 0.5, 0),
	Size = UDim2.fromOffset(104, 100),
	BackgroundColor3 = C(12, 10, 10),
	BackgroundTransparency = 0, -- bright (HDR) wall signs shine through any transparency
	Visible = false,
}, gui)
corner(climb, 10)
make("UIStroke", { Color = C(120, 30, 30), Thickness = 1.5, Transparency = 0.3 }, climb)
local climbRows = make("Frame", {
	Position = UDim2.fromOffset(8, 6),
	Size = UDim2.new(1, -16, 1, -12),
	BackgroundTransparency = 1,
}, climb)
local shaftLine = make("Frame", {
	BackgroundColor3 = C(70, 56, 46),
	BorderSizePixel = 0,
}, climbRows)

local refitScreen -- set once the screen-fit code below exists
local climbFloors = 0
local rowLabels = {}
local heads = {} -- userId -> { frame, ring, image, cross }

local function rowY(floorNum)
	return (climbFloors + 1 - floorNum) * ROW_H
end

local function buildRows(floors)
	climbFloors = floors
	for _, l in rowLabels do
		l:Destroy()
	end
	table.clear(rowLabels)
	for n = 1, floors + 1 do
		rowLabels[n] = text(climbRows, {
			Position = UDim2.fromOffset(0, rowY(n) + 4),
			Size = UDim2.fromOffset(LABEL_W, ROW_H - 8),
			Text = n > floors and "R" or tostring(n),
			Font = Enum.Font.GothamBlack,
			TextColor3 = n > floors and C(90, 255, 120) or C(150, 135, 120),
		})
	end
	local lineX = LABEL_W + 4 + HEAD / 2
	shaftLine.Position = UDim2.fromOffset(lineX - 1, ROW_H / 2)
	shaftLine.Size = UDim2.fromOffset(2, floors * ROW_H)
	climb.Size = UDim2.fromOffset(104, (floors + 1) * ROW_H + 12)
	if refitScreen then
		refitScreen()
	end
end

local function makeHead(m)
	local f = make("Frame", {
		Size = UDim2.fromOffset(HEAD, HEAD),
		BackgroundColor3 = C(40, 34, 30),
	}, climbRows)
	corner(f, HEAD)
	local ring = make("UIStroke", { Thickness = 1.5 }, f)
	local img = make("ImageLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=48&h=48", m.userId),
	}, f)
	corner(img, HEAD)
	local cross = text(f, {
		Size = UDim2.fromScale(1, 1),
		Text = "✖",
		TextColor3 = C(255, 70, 60),
		Font = Enum.Font.GothamBlack,
		Visible = false,
		ZIndex = 3,
	})
	return { frame = f, ring = ring, image = img, cross = cross, floor = m.floor }
end

local function updateClimb(data)
	if not data then
		climb.Visible = false
		return
	end
	if data.floors ~= climbFloors then
		buildRows(data.floors)
	end
	climb.Visible = true

	-- stable order so heads don't swap places on every update
	local team = table.clone(data.team or {})
	table.sort(team, function(a, b)
		return (a.userId or 0) < (b.userId or 0)
	end)
	local perRow, seen, myFloor = {}, {}, nil
	for _, m in team do
		if m.userId and m.floor then
			seen[m.userId] = true
			local h = heads[m.userId]
			if not h then
				h = makeHead(m)
				heads[m.userId] = h
				h.frame.Position = UDim2.fromOffset(0, rowY(m.floor) + (ROW_H - HEAD) / 2)
			end
			local col = perRow[m.floor] or 0
			perRow[m.floor] = col + 1
			local isMe = m.userId == player.UserId
			if isMe then
				myFloor = m.floor
			end
			local target = UDim2.fromOffset(LABEL_W + 4 + col * HEAD_STEP, rowY(m.floor) + (ROW_H - HEAD) / 2)
			if h.frame.Position ~= target then
				TweenService:Create(h.frame, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = target }):Play()
			end
			h.ring.Color = isMe and m.state == "alive" and AMBER or STATE_RING[m.state] or STATE_RING.alive
			h.ring.Thickness = isMe and 2.5 or 1.5
			h.frame.ZIndex = isMe and 2 or 1
			h.image.ZIndex = h.frame.ZIndex
			h.image.ImageTransparency = (m.state == "dead" or m.state == "out") and 0.55 or 0
			h.image.ImageColor3 = m.state == "out" and C(120, 120, 120) or Color3.new(1, 1, 1)
			h.cross.Visible = m.state == "out"
		end
	end
	for id, h in heads do
		if not seen[id] then
			h.frame:Destroy()
			heads[id] = nil
		end
	end
	for n, l in rowLabels do
		l.TextColor3 = n == myFloor and AMBER or (n > climbFloors and C(90, 255, 120) or C(150, 135, 120))
	end
end
Remotes.Hud.OnClientEvent:Connect(updateClimb)

---------------------------------------------------------------- fitting the screen (phones)

-- Panels built at fixed pixel sizes shrink with a UIScale so they always fit;
-- touch players also get the compact HUD.
local hudScale = make("UIScale", {}, hud)
local keypadScale = make("UIScale", {}, keypad)
local resultsScale = make("UIScale", {}, results)
local markerScale = make("UIScale", {}, ventMarker)
local rideScale = make("UIScale", {}, ridePanel)
local climbScale = make("UIScale", {}, climb)

-- largest scale (up to 1) at which a w x h box fits in the given share of the screen
local function fit(vp, w, h, shareW, shareH)
	return math.min(1, vp.X * shareW / w, vp.Y * shareH / h)
end

local function isTouch()
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

local function applyScreenFit()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local vp = cam.ViewportSize
	if vp.X < 2 or vp.Y < 2 then
		return
	end
	local touch = isTouch()
	local small = vp.Y < 600

	hudCompact = touch or small
	layoutHud()
	hudScale.Scale = math.max(0.7, fit(vp, 380, hud.Size.Y.Offset, 0.4, 0.34))

	-- the keypad is centred and its close button sits 36 px above it
	keypadScale.Scale = fit(vp, 300, (215 + 36) * 2, 0.95, 0.95)
	resultsScale.Scale = fit(vp, results.Size.X.Offset, results.Size.Y.Offset, 0.9, 0.85)
	markerScale.Scale = small and 0.8 or 1
	rideScale.Scale = fit(vp, 380, 190, 0.9, 0.6)

	-- the climb tracker sits top right; on portrait screens the HUD is too wide
	-- to share the top, so the tracker drops below it
	local hudRight = 14 + 380 * hudScale.Scale + 14
	local hudBottom = 64 + hud.Size.Y.Offset * hudScale.Scale
	climbScale.Scale = math.max(0.7, fit(vp, 104, climb.Size.Y.Offset, 0.2, 0.55))
	local climbW = 104 * climbScale.Scale
	local portrait = vp.Y > vp.X
	climb.AnchorPoint = Vector2.new(1, 0)
	climb.Position = UDim2.new(1, -14, 0, portrait and hudBottom + 8 or 64)
	local rightReserve = climbW + 28 -- tracker plus its margins

	-- toasts stay clear of both: centred when there's room, between the HUD and
	-- the tracker on landscape phones, and below the HUD on portrait phones
	local centredW = math.min(vp.X * 0.5, (vp.X / 2 - math.max(hudRight, rightReserve)) * 2)
	local besideW = vp.X - hudRight - rightReserve
	if centredW >= 360 then
		toasts.AnchorPoint = Vector2.new(0.5, 0)
		toasts.Position = UDim2.new(0.5, 0, 0, 70)
		toasts.Size = UDim2.new(0, centredW, 0.4, 0)
	elseif besideW >= 260 then
		toasts.AnchorPoint = Vector2.new(1, 0)
		toasts.Position = UDim2.new(1, -rightReserve, 0, 64)
		toasts.Size = UDim2.new(0, besideW, 0.5, 0)
	else
		toasts.AnchorPoint = Vector2.new(0, 0)
		toasts.Position = UDim2.new(0, 14, 0, hudBottom + 8)
		toasts.Size = UDim2.new(1, -(14 + rightReserve), 0.4, 0)
	end
end
refitScreen = applyScreenFit

local cameraConn
local function watchCamera()
	if cameraConn then
		cameraConn:Disconnect()
	end
	local cam = workspace.CurrentCamera
	if cam then
		cameraConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(applyScreenFit)
	end
	applyScreenFit()
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(applyScreenFit)
results:GetPropertyChangedSignal("Size"):Connect(applyScreenFit) -- it grows with the team
hudToggle.Activated:Connect(function()
	hudCollapsed = not hudCollapsed
	applyScreenFit() -- collapsing changes the HUD height, so rescale too
end)
watchCamera()

---------------------------------------------------------------- zones: lighting and ambience

local ambience
local function setAmbience(asset, volume)
	if ambience then
		ambience:Destroy()
		ambience = nil
	end
	if asset then
		ambience = Audio.make2D(SoundService, asset, volume, true)
		ambience:Play()
	end
end

local function applyZone(zone)
	local building = zone and zone.zone == "building"
	local info = TweenInfo.new(1)
	if building then
		TweenService:Create(Lighting, info, {
			Ambient = zone.ambient,
			OutdoorAmbient = zone.ambient,
			FogColor = zone.fog,
			FogStart = 8,
			FogEnd = 150,
		}):Play()
		setAmbience(Config.Sounds.BuildingHum, 0.3)
	else
		TweenService:Create(Lighting, info, {
			Ambient = C(60, 52, 52),
			OutdoorAmbient = C(30, 30, 36),
			FogColor = C(20, 16, 16),
			FogStart = 30,
			FogEnd = 320,
		}):Play()
		setAmbience(Config.Sounds.LobbyMusic, 0.35)
		keypad.Visible = false
		hideCard(loadToken)
	end
end
Remotes.Zone.OnClientEvent:Connect(applyZone)
applyZone({ zone = "lobby" })

---------------------------------------------------------------- spectating

-- When you're eaten in a building with no respawns, you come back in the lobby
-- and the camera follows a teammate who is still climbing.
local spec = make("Frame", {
	Name = "Spectate",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -24),
	Size = UDim2.fromOffset(420, 64),
	BackgroundColor3 = C(14, 11, 11),
	BackgroundTransparency = 0.1,
	Visible = false,
	ZIndex = 30,
}, gui)
corner(spec, 12)
make("UIStroke", { Color = C(255, 70, 60), Thickness = 2 }, spec)
local specScale = make("UIScale", {}, spec)

local function specButton(label, pos, size, color)
	local b = make("TextButton", {
		Position = pos,
		Size = size,
		BackgroundColor3 = color or C(50, 40, 38),
		Text = label,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		ZIndex = 31,
	}, spec)
	corner(b, 8)
	make("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }, b)
	return b
end
local specPrev = specButton("◀", UDim2.fromOffset(8, 8), UDim2.fromOffset(48, 48))
local specNext = specButton("▶", UDim2.fromOffset(276, 8), UDim2.fromOffset(48, 48))
local specLobby = specButton("LOBBY", UDim2.fromOffset(332, 8), UDim2.fromOffset(80, 48), C(120, 40, 36))
text(spec, {
	Position = UDim2.fromOffset(62, 6),
	Size = UDim2.fromOffset(208, 16),
	Text = "SPECTATING",
	TextColor3 = C(255, 90, 80),
	Font = Enum.Font.GothamBlack,
	ZIndex = 31,
})
local specName = text(spec, {
	Position = UDim2.fromOffset(62, 22),
	Size = UDim2.fromOffset(208, 24),
	Font = Enum.Font.GothamBlack,
	ZIndex = 31,
})
local specFloor = text(spec, {
	Position = UDim2.fromOffset(62, 46),
	Size = UDim2.fromOffset(208, 14),
	Font = Enum.Font.GothamMedium,
	TextColor3 = C(170, 160, 150),
	ZIndex = 31,
})

local specActive = false -- the server has us watching a run
local specQuit = false -- we pressed LOBBY (until the server sends a fresh run)
local specTargets = {} -- userIds still climbing
local specIndex = 1
local specZone
local teamFloors = {} -- userId -> floor, from the HUD data

Remotes.Hud.OnClientEvent:Connect(function(data)
	table.clear(teamFloors)
	if data then
		for _, m in data.team or {} do
			if m.userId then
				teamFloors[m.userId] = m.floor
			end
		end
	end
	local f = specTargets[specIndex] and teamFloors[specTargets[specIndex]]
	specFloor.Text = f and string.format("Floor %d", f) or ""
end)

local function ownHumanoid()
	return player.Character and player.Character:FindFirstChildOfClass("Humanoid")
end

local function watchCurrent()
	local cam = workspace.CurrentCamera
	if #specTargets == 0 then
		specName.Text = "nobody left"
		specFloor.Text = ""
		return
	end
	specIndex = (specIndex - 1) % #specTargets + 1
	local target = Players:GetPlayerByUserId(specTargets[specIndex])
	local hum = target and target.Character and target.Character:FindFirstChildOfClass("Humanoid")
	specName.Text = target and target.DisplayName or "..."
	local f = teamFloors[specTargets[specIndex]]
	specFloor.Text = f and string.format("Floor %d", f) or ""
	if hum and cam then
		cam.CameraSubject = hum
	end
end

local function showSpectate(on)
	spec.Visible = on
	if on then
		local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
		specScale.Scale = math.min(1, vp.X * 0.92 / 420)
		if specZone then
			applyZone(specZone)
		end
		watchCurrent()
	else
		local cam = workspace.CurrentCamera
		local hum = ownHumanoid()
		if cam and hum then
			cam.CameraSubject = hum
		end
	end
end

local function cycle(step)
	if spec.Visible and #specTargets > 0 then
		specIndex += step
		watchCurrent()
	end
end
specPrev.Activated:Connect(function()
	cycle(-1)
end)
specNext.Activated:Connect(function()
	cycle(1)
end)
specLobby.Activated:Connect(function()
	specQuit = true
	showSpectate(false)
	applyZone({ zone = "lobby" })
	Remotes.Spectate:FireServer("stop")
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not spec.Visible then
		return
	end
	local k = input.KeyCode
	if k == Enum.KeyCode.Q or k == Enum.KeyCode.ButtonL1 then
		cycle(-1)
	elseif k == Enum.KeyCode.E or k == Enum.KeyCode.ButtonR1 then
		cycle(1)
	end
end)

Remotes.Spectate.OnClientEvent:Connect(function(kind, targets, zone)
	if kind == "stop" then
		specActive, specQuit = false, false
		if spec.Visible then
			showSpectate(false)
			applyZone({ zone = "lobby" })
		end
		return
	end
	-- "targets": who is still climbing. Keep watching the same person if we can.
	local current = specTargets[specIndex]
	specTargets = targets or {}
	specZone = zone
	specIndex = table.find(specTargets, current) or 1
	if specQuit then
		return
	end
	if not specActive then
		specActive = true
		-- let the jumpscare finish before the camera jumps away
		task.spawn(function()
			while scaring do
				task.wait(0.1)
			end
			if specActive and not specQuit then
				showSpectate(true)
			end
		end)
	elseif spec.Visible then
		watchCurrent()
	end
end)

-- the camera resets to our own character on respawn; point it back
player.CharacterAdded:Connect(function()
	if spec.Visible then
		task.wait(0.2)
		watchCurrent()
	end
end)

---------------------------------------------------------------- flickering lights

task.spawn(function()
	local state = {}
	local blinkOn = false
	local lastBlink = 0
	while true do
		local cam = workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position or Vector3.zero
		for _, p in CollectionService:GetTagged("Flicker") do
			local underDread = dread and dread.lights[p] -- the build-up drives these
			if not underDread and p:IsA("BasePart") and p:IsDescendantOf(workspace) and (p.Position - camPos).Magnitude < 160 then
				local s = state[p]
				if not s then
					s = { color = p.Color, on = true, next = 0 }
					state[p] = s
				end
				local now = os.clock()
				if now >= s.next then
					s.on = not s.on
					if s.on then
						s.next = now + math.random() * 2.5 + 0.2
					else
						s.next = now + math.random() * 0.25 + 0.03
					end
					p.Material = s.on and Enum.Material.Neon or Enum.Material.SmoothPlastic
					p.Color = s.on and s.color or s.color:Lerp(Color3.new(0, 0, 0), 0.7)
					local l = p:FindFirstChildWhichIsA("Light")
					if l then
						l.Enabled = s.on
					end
				end
			end
		end
		if os.clock() - lastBlink > 0.8 then
			lastBlink = os.clock()
			blinkOn = not blinkOn
			for _, p in CollectionService:GetTagged("Blink") do
				if p:IsA("BasePart") then
					p.Transparency = blinkOn and 0 or 0.8
				end
			end
		end
		for p in state do
			if not p.Parent then
				state[p] = nil
			end
		end
		task.wait(0.05)
	end
end)

-- tells the join screen (ReplicatedFirst) that the HUD and lobby are set up
player:SetAttribute("ClientReady", true)
