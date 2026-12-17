--[[
	Geometry helpers. Everything in the buildings is axis-aligned anchored Parts,
	so walls are described by min/max corners, with rectangular holes for doors,
	windows and vents.
]]

local Builder = {}

export type Style = {
	color: Color3?,
	material: Enum.Material?,
	transparency: number?,
	name: string?,
	canCollide: boolean?,
	shadow: boolean?,
	reflectance: number?,
}

function Builder.part(parent: Instance, cf: CFrame, size: Vector3, style: Style?): Part
	local s = style or {}
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = s.color or Color3.fromRGB(128, 128, 128)
	p.Material = s.material or Enum.Material.SmoothPlastic
	if s.transparency then
		p.Transparency = s.transparency
	end
	if s.reflectance then
		p.Reflectance = s.reflectance
	end
	if s.canCollide == false then
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
	end
	if s.shadow == false then
		p.CastShadow = false
	end
	if s.name then
		p.Name = s.name
	end
	p.Parent = parent
	return p
end

-- Box from two opposite corners (world space).
function Builder.box(parent: Instance, a: Vector3, b: Vector3, style: Style?): Part?
	local mn, mx = a:Min(b), a:Max(b)
	local size = mx - mn
	if size.X < 0.05 or size.Y < 0.05 or size.Z < 0.05 then
		return nil
	end
	return Builder.part(parent, CFrame.new((mn + mx) / 2), size, style)
end

function Builder.cylinder(parent: Instance, cf: CFrame, length: number, diameter: number, style: Style?): Part
	local p = Builder.part(parent, cf, Vector3.new(length, diameter, diameter), style)
	p.Shape = Enum.PartType.Cylinder
	return p
end

function Builder.ball(parent: Instance, pos: Vector3, diameter: number, style: Style?): Part
	local p = Builder.part(parent, CFrame.new(pos), Vector3.new(diameter, diameter, diameter), style)
	p.Shape = Enum.PartType.Ball
	return p
end

-- Splits the rectangle u0..u1 x v0..v1 into solid rectangles around the holes {u0,u1,v0,v1}.
local function solidRects(u0, u1, v0, v1, holes)
	local cuts = { u0, u1 }
	for _, h in holes do
		table.insert(cuts, math.clamp(h[1], u0, u1))
		table.insert(cuts, math.clamp(h[2], u0, u1))
	end
	table.sort(cuts)
	local rects = {}
	for i = 1, #cuts - 1 do
		local a, b = cuts[i], cuts[i + 1]
		if b - a > 0.01 then
			local mid = (a + b) / 2
			local covering = {}
			for _, h in holes do
				if h[1] <= mid and h[2] >= mid then
					table.insert(covering, h)
				end
			end
			table.sort(covering, function(x, y)
				return x[3] < y[3]
			end)
			local v = v0
			local spans = {}
			for _, h in covering do
				if h[3] > v + 0.01 then
					table.insert(spans, { v, math.min(h[3], v1) })
				end
				v = math.max(v, h[4])
			end
			if v1 > v + 0.01 then
				table.insert(spans, { v, v1 })
			end
			for _, s in spans do
				local prev = rects[#rects]
				if prev and prev[2] == a and prev[3] == s[1] and prev[4] == s[2] and #spans == 1 then
					prev[2] = b
				else
					table.insert(rects, { a, b, s[1], s[2] })
				end
			end
		end
	end
	return rects
end

-- Wall running along X (thickness along Z). holes = {{x0, x1, y0, y1}, ...}
-- `offset` (optional) is added to every corner, so callers can pass local coordinates.
function Builder.wallX(parent, x0, x1, z0, z1, y0, y1, holes, style, offset: Vector3?)
	local o = offset or Vector3.zero
	local parts = {}
	for _, r in solidRects(x0, x1, y0, y1, holes or {}) do
		table.insert(parts, Builder.box(parent, o + Vector3.new(r[1], r[3], z0), o + Vector3.new(r[2], r[4], z1), style))
	end
	return parts
end

-- Wall running along Z (thickness along X). holes = {{z0, z1, y0, y1}, ...}
function Builder.wallZ(parent, z0, z1, x0, x1, y0, y1, holes, style, offset: Vector3?)
	local o = offset or Vector3.zero
	local parts = {}
	for _, r in solidRects(z0, z1, y0, y1, holes or {}) do
		table.insert(parts, Builder.box(parent, o + Vector3.new(x0, r[3], r[1]), o + Vector3.new(x1, r[4], r[2]), style))
	end
	return parts
end

function Builder.label(part: BasePart, face: Enum.NormalId, text: string, opts: { [string]: any }?)
	local o = opts or {}
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = o.pps or 40
	gui.LightInfluence = o.lightInfluence or 0.3
	gui.Brightness = o.brightness or 1
	gui.MaxDistance = o.maxDistance or 150
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = text
	t.TextScaled = true
	t.RichText = true
	t.Font = o.font or Enum.Font.GothamBlack
	t.TextColor3 = o.color or Color3.new(1, 1, 1)
	t.TextStrokeTransparency = o.stroke or 0.6
	t.TextWrapped = true
	t.Rotation = o.rotation or 0
	t.Parent = gui
	gui.Parent = part
	return t
end

function Builder.prompt(part: Instance, action: string, object: string?, hold: number?, distance: number?)
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object or ""
	p.HoldDuration = hold or 0
	p.MaxActivationDistance = distance or 9
	p.RequiresLineOfSight = false
	p.Parent = part
	return p
end

function Builder.light(part: Instance, color: Color3, range: number?, brightness: number?, shadows: boolean?)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range or 16
	l.Brightness = brightness or 1
	l.Shadows = shadows or false
	l.Parent = part
	return l
end

-- Welds every BasePart of `model` to `root`; root stays anchored, the rest follow it.
function Builder.weldTo(model: Instance, root: BasePart)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d ~= root then
			local w = Instance.new("WeldConstraint")
			w.Part0 = root
			w.Part1 = d
			w.Parent = d
			d.Anchored = false
			d.Massless = true
		end
	end
	root.Anchored = true
end

return Builder
