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

local scare = make("Frame", {
	Name = "Jumpscare",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = C(20, 0, 0),
	Visible = false,
	ZIndex = 60,
}, gui)
local face = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.55),
	Size = UDim2.fromScale(0.9, 1.1),
	BackgroundColor3 = C(110, 14, 22),
	ZIndex = 61,
}, scare)
make("UIAspectRatioConstraint", { AspectRatio = 1 }, face)
corner(face, 1000)
local function eye(x)
	local e = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, 0.3),
		Size = UDim2.fromScale(0.2, 0.2),
		BackgroundColor3 = C(255, 214, 40),
		ZIndex = 62,
	}, face)
	corner(e, 1000)
	make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.18, 0.85),
		BackgroundColor3 = Color3.new(0, 0, 0),
		ZIndex = 63,
	}, e)
end
eye(0.3)
eye(0.7)
local mouth = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.68),
	Size = UDim2.fromScale(0.78, 0.4),
	BackgroundColor3 = C(10, 0, 0),
	ZIndex = 62,
	ClipsDescendants = true,
}, face)
corner(mouth, 40)
for i = 0, 8 do
	for _, top in { true, false } do
		local t = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.06 + i * 0.11, top and 0 or 1),
			Size = UDim2.fromScale(0.12, 0.32),
			Rotation = 45,
			BackgroundColor3 = C(232, 222, 182),
			ZIndex = 63,
		}, mouth)
		make("UIAspectRatioConstraint", { AspectRatio = 1 }, t)
	end
end
local eatenText = text(scare, {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.fromScale(0.5, 0.95),
	Size = UDim2.fromScale(0.6, 0.08),
	Text = "YOU GOT EATEN!",
	TextColor3 = C(255, 60, 60),
	Font = Enum.Font.Creepster,
	ZIndex = 70,
	Visible = false,
})

local scaring = false
Remotes.Jumpscare.OnClientEvent:Connect(function(cause)
	if scaring then
		return
	end
	scaring = true
	Audio.oneShot2D(SoundService, Config.Sounds.ScaryRoar, 3, 6)
	scare.Visible = true
	scare.BackgroundTransparency = 0
	face.Visible = true
	eatenText.Visible = false
	face.Size = UDim2.fromScale(0.25, 0.3)
	TweenService:Create(face, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromScale(1.5, 1.8) }):Play()
	local t0 = os.clock()
	while os.clock() - t0 < 1.3 do
		face.Position = UDim2.new(0.5, math.random(-30, 30), 0.55, math.random(-30, 30))
		task.wait(0.03)
	end
	face.Visible = false
	scare.BackgroundColor3 = Color3.new(0, 0, 0)
	eatenText.Visible = true
	-- stays black until the next character spawns (or a few seconds pass)
	local t1 = os.clock()
	local spawned = false
	local conn = player.CharacterAdded:Connect(function()
		spawned = true
	end)
	while not spawned and os.clock() - t1 < Config.RespawnTime + 3 do
		task.wait(0.1)
	end
	conn:Disconnect()
	task.wait(0.4)
	TweenService:Create(scare, TweenInfo.new(0.8), { BackgroundTransparency = 1 }):Play()
	task.wait(0.8)
	scare.Visible = false
	scare.BackgroundColor3 = C(20, 0, 0)
	eatenText.Visible = false
	scaring = false
end)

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
		else
			warnText.Text = "SOMETHING IS COMING! GET IN A VENT! " .. left
			warnText.TextColor3 = C(255, 70, 60)
			warnFrame.BackgroundColor3 = C(255, 0, 0)
			ventMarker.Visible = nearest ~= nil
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

local results = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(460, 300),
	BackgroundColor3 = C(14, 12, 12),
	BackgroundTransparency = 0.1,
	Visible = false,
	ZIndex = 45,
}, gui)
corner(results, 14)
make("UIStroke", { Color = C(255, 80, 70), Thickness = 2 }, results)
local resultsText = text(results, {
	Position = UDim2.new(0, 20, 0, 16),
	Size = UDim2.new(1, -40, 1, -32),
	TextScaled = false,
	TextSize = 20,
	TextYAlignment = Enum.TextYAlignment.Top,
	ZIndex = 46,
})

Remotes.RunEnd.OnClientEvent:Connect(function(data)
	local esc = #data.escaped > 0 and table.concat(data.escaped, ", ") or "nobody"
	local eaten = #data.eaten > 0 and table.concat(data.eaten, ", ") or "nobody"
	resultsText.Text = string.format(
		"<font size='30'><b>%s</b></font>\n\n<font color='#7dff8a'>ESCAPED:</font> %s\n\n<font color='#ff6a5a'>EATEN:</font> %s\n\n<font color='#aaaaaa'>Back to the lobby in a moment...</font>",
		data.building:upper(),
		esc,
		eaten
	)
	results.Visible = true
	task.delay(6.5, function()
		results.Visible = false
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
	resultsScale.Scale = fit(vp, 460, 300, 0.9, 0.85)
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

---------------------------------------------------------------- flickering lights

task.spawn(function()
	local state = {}
	local blinkOn = false
	local lastBlink = 0
	while true do
		local cam = workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position or Vector3.zero
		for _, p in CollectionService:GetTagged("Flicker") do
			if p:IsA("BasePart") and p:IsDescendantOf(workspace) and (p.Position - camPos).Magnitude < 160 then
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
