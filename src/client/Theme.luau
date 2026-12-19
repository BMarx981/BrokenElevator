-- Broken Elevator: the look of every HUD. Old elevator hardware: soot-black
-- steel plates with thin brass trim and rivets, amber floor-indicator lamps,
-- green LCDs, yellow-and-black hazard tape, typewritten maintenance notes and
-- green emergency signs. Kept dim and thin so the building stays the star.
local Theme = {}

local C = Color3.fromRGB

Theme.Color = {
	plate = C(19, 16, 13), -- soot-black steel
	plateHi = C(36, 31, 26), -- lit edge of the steel
	inset = C(9, 7, 6), -- recessed indicator windows
	brass = C(176, 140, 76),
	brassDim = C(98, 78, 46),
	amber = C(255, 170, 60),
	amberDim = C(150, 96, 36),
	lampOff = C(52, 42, 32),
	cream = C(232, 220, 196), -- body text: warm, never pure white
	muted = C(150, 136, 114),
	rust = C(222, 78, 56), -- danger
	lcd = C(110, 255, 140),
	lcdBg = C(8, 20, 10),
	exit = C(28, 150, 72), -- emergency sign green
	exitLit = C(90, 255, 130),
	hazard = C(236, 186, 40),
	paper = C(204, 190, 158), -- aged report paper
	ink = C(44, 36, 28),
	inkGreen = C(40, 110, 58),
	inkRed = C(164, 34, 28),
}

-- hex strings for RichText <font color>
Theme.Hex = {
	amber = "#ffaa3c",
	brass = "#b08c4c",
	muted = "#968872",
	good = "#7dff8a",
	bad = "#ff6a5a",
	inkGreen = "#286e3a",
	inkRed = "#a4221c",
	inkMuted = "#6e604e",
}

Theme.Font = {
	sign = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Medium),
	signBold = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold),
	type = Font.new("rbxasset://fonts/families/SpecialElite.json"),
	mono = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Medium),
	monoBold = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Bold),
	lcd = Font.fromEnum(Enum.Font.Arcade),
	horror = Font.fromEnum(Enum.Font.Creepster),
}

local function make(class, props, parent)
	local i = Instance.new(class)
	for k, v in props do
		i[k] = v
	end
	i.Parent = parent
	return i
end

-- A steel plate: square-ish corners, thin brass trim and a faint brushed
-- sheen (lighter at the top). fade = 0..1 makes the right side see-through,
-- for panels that should melt into the game instead of boxing it off.
function Theme.plate(frame, opts)
	local o = opts or {}
	frame.BackgroundColor3 = o.color or Theme.Color.plate
	frame.BorderSizePixel = 0
	make("UICorner", { CornerRadius = UDim.new(0, o.radius or 4) }, frame)
	local stroke
	if o.stroke ~= false then
		stroke = make("UIStroke", {
			Color = o.strokeColor or Theme.Color.brassDim,
			Thickness = o.thickness or 1,
			Transparency = o.strokeTransparency or 0.2,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}, frame)
	end
	local base = o.transparency or 0
	local fade = o.fade or 0
	make("UIGradient", {
		Rotation = fade > 0 and 0 or 90,
		Color = fade > 0 and ColorSequence.new(Color3.new(1, 1, 1))
			or ColorSequence.new(Color3.new(1, 1, 1), C(150, 150, 150)),
		Transparency = NumberSequence.new(base, math.min(1, base + fade)),
	}, frame)
	frame.BackgroundTransparency = 0
	return stroke
end

-- four little brass rivets in the corners
function Theme.rivets(frame, inset, size, z)
	local s = size or 6
	local i = inset or 6
	for _, a in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
		local r = make("Frame", {
			AnchorPoint = a,
			Position = UDim2.new(a.X, a.X == 0 and i or -i, a.Y, a.Y == 0 and i or -i),
			Size = UDim2.fromOffset(s, s),
			BackgroundColor3 = Theme.Color.brassDim,
			BorderSizePixel = 0,
			ZIndex = z or frame.ZIndex,
		}, frame)
		make("UICorner", { CornerRadius = UDim.new(1, 0) }, r)
		make("UIGradient", {
			Rotation = 45,
			Color = ColorSequence.new(C(255, 230, 170), C(90, 70, 40)),
		}, r)
	end
end

-- Yellow-and-black hazard tape: a row of square tiles, each carrying two
-- diagonal stripe pairs, so the stripes run unbroken across tiles.
local function stripeSequence(color)
	local k, dark = {}, C(16, 13, 10)
	local e = 0.001
	for n = 0, 3 do
		local c = n % 2 == 0 and color or dark
		local a, b = n * 0.25, (n + 1) * 0.25
		table.insert(k, ColorSequenceKeypoint.new(a == 0 and 0 or a + e, c))
		table.insert(k, ColorSequenceKeypoint.new(b == 1 and 1 or b, c))
	end
	return ColorSequence.new(k)
end

function Theme.hazard(parent, props, tiles)
	local strip = make("Frame", {
		BackgroundColor3 = Theme.Color.hazard,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, parent)
	for k, v in props do
		strip[k] = v
	end
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder }, strip)
	local grads = {}
	for n = 1, tiles or 40 do
		local tile = make("Frame", {
			Size = UDim2.fromScale(1, 1),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			LayoutOrder = n,
			ZIndex = strip.ZIndex,
		}, strip)
		table.insert(grads, make("UIGradient", { Rotation = 45, Color = stripeSequence(Theme.Color.hazard) }, tile))
	end
	return {
		frame = strip,
		setColor = function(color)
			local seq = stripeSequence(color)
			for _, g in grads do
				g.Color = seq
			end
		end,
	}
end

-- a thin line that fades out at both ends
function Theme.rule(parent, props, color)
	local line = make("Frame", {
		BackgroundColor3 = color or Theme.Color.brass,
		BorderSizePixel = 0,
	}, parent)
	for k, v in props do
		line[k] = v
	end
	make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.2),
			NumberSequenceKeypoint.new(0.8, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, line)
	return line
end

-- the cloud fonts, so they can be fetched before they are needed
function Theme.preloadTargets(parent)
	local out = {}
	for _, f in { Theme.Font.sign, Theme.Font.signBold, Theme.Font.type, Theme.Font.mono, Theme.Font.monoBold } do
		table.insert(out, make("TextLabel", { FontFace = f, Text = "Aa1", Visible = false }, parent))
	end
	return out
end

return Theme
