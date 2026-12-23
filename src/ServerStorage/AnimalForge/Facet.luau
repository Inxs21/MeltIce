--!strict
-- Facet
-- Edit-time solid modelling for the faceted animal style (see the vault note
-- "Animal Model Style"). Every mass is a bevelled block, optionally tapered or
-- cut by planes, then split into tone bands so the facets read under the
-- game's soft blue-hour light. Never call this at runtime: it is slow (tens
-- of ms per operation) and only the finished templates ship.
--
-- A piece spec (all lengths in design units, local axes of the piece):
--   size: Vector3            bounding block
--   at: Vector3              centre, model space (feet at y = 0, facing +Z)
--   rot: Vector3?            degrees, applied as CFrame.fromOrientation (YXZ)
--   bevel: number?           corner cut depth; default 18% of the smallest side
--   taper: { x: number?, z: number? }?  top face scale (frustum), 1 = none
--   tip: { len: number, axis: "Y"|"Z"? }?  pyramid point at +axis over `len`
--   vtip: { len: number }?   V point at -Y (sawtooth fur, feather tips)
--   hex: boolean?            hexagonal prism around local Y (crystals)
--   cuts: { { n: Vector3, d: number } }?  keep the side where n·p <= d
--   paint: string            Body | Belly | Accent | Marking | Feature | Eye | Crystal | Glow
--   color: string            key into the recipe palette
--   bands: "tone" | "flat" | nil   default "tone" (flat for Eye/Feature/Glow)
--   split: { y: number, paint: string, color: string }?  recolour below local y
--   stripes: { axis: "Y"|"Z", count: number, colors: { string } }?
--   mirror: boolean?         also build the piece mirrored across X
--   material: string?        Enum.Material name override (e.g. "Neon", "Glass")
--   Boss rigs only (GuardianService reads these; animals leave them nil):
--   group: string?           rig group (Torso, Head, LeftArm, MagicCore, Dormant...)
--   armor: number?           ArmorSection 1-4, hidden when that section breaks
--   core: boolean?           IsCore: recoloured when the guardian is exposed
--   eye: boolean?            IsEye: lit while the guardian is awake

local GeometryService = game:GetService("GeometryService")

local Facet = {}

local OPTS = {
	CollisionFidelity = Enum.CollisionFidelity.Box,
	RenderFidelity = Enum.RenderFidelity.Precise,
	SplitApart = false,
}

local SQRT2 = math.sqrt(2)

local function block(size: Vector3, cf: CFrame): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	return p
end

-- A cube whose face lies on the plane {p : n·p = d} (in `frame` space),
-- filling the side to be removed (n·p > d).
local function halfSpace(frame: CFrame, n: Vector3, d: number, reach: number): Part
	local unit = n.Unit
	local onPlane = unit * d
	local centre = onPlane + unit * (reach / 2)
	-- any basis with one axis along n will do for a cube (lookAt breaks when n
	-- is vertical)
	local helper = if math.abs(unit.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis
	local right = helper:Cross(unit).Unit
	local up = unit:Cross(right).Unit
	local cf = CFrame.fromMatrix(centre, right, up, unit)
	return block(Vector3.new(reach, reach, reach), frame * cf)
end

-- Tone steps: +1 lit top, 0 base, -1 shaded underside (a cool lavender shade,
-- never grey, per Art Direction).
function Facet.tone(c: Color3, t: number): Color3
	if t > 0 then
		return c:Lerp(Color3.new(1, 1, 1), 0.3)
	elseif t < 0 then
		return Color3.new(c.R * 0.84, c.G * 0.83, c.B * 0.9)
	end
	return c
end

local function cframeOf(spec): CFrame
	local r = spec.rot or Vector3.zero
	return CFrame.new(spec.at) * CFrame.fromOrientation(math.rad(r.X), math.rad(r.Y), math.rad(r.Z))
end

-- Plane cuts in local space that a spec implies (taper, tips, explicit cuts).
local function impliedCuts(spec): { { n: Vector3, d: number } }
	local cuts = {}
	local s = spec.size
	local hx, hy, hz = s.X / 2, s.Y / 2, s.Z / 2
	if spec.taper then
		local tx = spec.taper.x or 1
		local tz = spec.taper.z or 1
		if tx < 1 then
			for _, side in ipairs({ -1, 1 }) do
				-- plane through (side*hx, -hy) and (side*hx*tx, hy) in the XY plane
				local n = Vector3.new(side * (2 * hy), hx * (1 - tx), 0).Unit
				table.insert(cuts, { n = n, d = n:Dot(Vector3.new(side * hx, -hy, 0)) })
			end
		end
		if tz < 1 then
			for _, side in ipairs({ -1, 1 }) do
				local n = Vector3.new(0, hz * (1 - tz), side * (2 * hy)).Unit
				table.insert(cuts, { n = n, d = n:Dot(Vector3.new(0, -hy, side * hz)) })
			end
		end
	end
	if spec.tip then
		local axis = spec.tip.axis or "Y"
		local len = spec.tip.len
		if axis == "Y" then
			local apex = Vector3.new(0, hy, 0)
			for _, v in ipairs({ Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1) }) do
				local half = if v.X ~= 0 then hx else hz
				local n = (v * len + Vector3.new(0, half, 0)).Unit
				table.insert(cuts, { n = n, d = n:Dot(apex) })
			end
		else -- "Z"
			local apex = Vector3.new(0, 0, hz)
			for _, v in ipairs({ Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 1, 0), Vector3.new(0, -1, 0) }) do
				local half = if v.X ~= 0 then hx else hy
				local n = (v * len + Vector3.new(0, 0, half)).Unit
				table.insert(cuts, { n = n, d = n:Dot(apex) })
			end
		end
	end
	if spec.hexTip then
		-- pointed hexagonal crystal: six planes meeting at the top centre
		local len = spec.hexTip
		local apex = Vector3.new(0, hy, 0)
		for k = 0, 5 do
			local a = math.rad(60 * k) -- flat-face normals of the hexagon
			local v = Vector3.new(math.cos(a), 0, math.sin(a))
			local n = (v * len + Vector3.new(0, hx, 0)).Unit
			table.insert(cuts, { n = n, d = n:Dot(apex) })
		end
	end
	if spec.vtip then
		local apex = Vector3.new(0, -hy, 0)
		for _, side in ipairs({ -1, 1 }) do
			local n = Vector3.new(side * spec.vtip.len, -hx, 0).Unit
			table.insert(cuts, { n = n, d = n:Dot(apex) })
		end
	end
	for _, c in ipairs(spec.cuts or {}) do
		table.insert(cuts, c)
	end
	return cuts
end

-- The raw solid of one piece (uncoloured PartOperation or Part).
function Facet.solid(spec): BasePart?
	local s: Vector3 = spec.size
	local cf = cframeOf(spec)
	local minSide = math.min(s.X, s.Y, s.Z)
	local d = spec.bevel or minSide * 0.18
	d = math.clamp(d, 0, minSide * 0.49)
	local big = math.max(s.X, s.Y, s.Z) * 2.2

	local base: BasePart = block(s, cf)
	local cutters: { BasePart } = {}
	if spec.hex then
		-- hexagonal prism around local Y: the block (its X is the across-flats
		-- width) intersected with copies turned 60 and 120 degrees
		table.insert(cutters, block(Vector3.new(s.X, s.Y, big), cf * CFrame.Angles(0, math.rad(60), 0)))
		table.insert(cutters, block(Vector3.new(s.X, s.Y, big), cf * CFrame.Angles(0, math.rad(120), 0)))
		base = block(Vector3.new(s.X, s.Y, big), cf)
	elseif d > 0.001 then
		local a, b, c = s.X, s.Y, s.Z
		local w = (a / 2 + b / 2 - d) * SQRT2
		local wx = (b / 2 + c / 2 - d) * SQRT2
		local wy = (a / 2 + c / 2 - d) * SQRT2
		table.insert(cutters, block(Vector3.new(w, w, big), cf * CFrame.Angles(0, 0, math.rad(45))))
		table.insert(cutters, block(Vector3.new(big, wx, wx), cf * CFrame.Angles(math.rad(45), 0, 0)))
		table.insert(cutters, block(Vector3.new(wy, big, wy), cf * CFrame.Angles(0, math.rad(45), 0)))
	end

	local shape: BasePart = base
	if #cutters > 0 then
		local ok, res = pcall(function()
			return GeometryService:IntersectAsync(base, cutters, OPTS)
		end)
		if not ok or not res or not res[1] then
			warn("[Facet] bevel failed", ok, res)
			return nil
		end
		shape = res[1]
	end

	local cuts = impliedCuts(spec)
	if #cuts > 0 then
		local reach = big * 2
		local removers: { BasePart } = {}
		for _, c in ipairs(cuts) do
			table.insert(removers, halfSpace(cf, c.n, c.d, reach))
		end
		local ok, res = pcall(function()
			return GeometryService:SubtractAsync(shape, removers, OPTS)
		end)
		if not ok or not res or not res[1] then
			warn("[Facet] cut failed", ok, res)
			return nil
		end
		shape = res[1]
	end
	return shape
end

type Band = { lo: number, hi: number, tone: number, paint: string, color: string }

-- Intervals along an axis that a piece is split into, each with its tone,
-- paint and colour key.
local function bandsFor(spec): (string, { Band })
	local s: Vector3 = spec.size
	local paint: string = spec.paint
	local flatByDefault = paint == "Eye" or paint == "Feature" or paint == "Glow"
	local mode = spec.bands or (if flatByDefault then "flat" else "tone")
	local INF = 1e4

	if spec.stripes then
		local st = spec.stripes
		local axis = st.axis or "Z"
		local len = if axis == "Z" then s.Z else s.Y
		local out: { Band } = {}
		for i = 1, st.count do
			local lo = -len / 2 + (i - 1) * len / st.count
			local hi = lo + len / st.count
			if i == 1 then lo = -INF end
			if i == st.count then hi = INF end
			table.insert(out, { lo = lo, hi = hi, tone = 0, paint = paint, color = st.colors[(i - 1) % #st.colors + 1] })
		end
		return axis, out
	end

	local points: { number } = {}
	local d = spec.bevel or math.min(s.X, s.Y, s.Z) * 0.18
	local hy = s.Y / 2
	if mode == "tone" then
		table.insert(points, -hy + d)
		table.insert(points, hy - d)
	end
	if spec.split then
		table.insert(points, spec.split.y)
	end
	table.sort(points)
	local edges = { -INF }
	for _, p in ipairs(points) do
		table.insert(edges, p)
	end
	table.insert(edges, INF)

	local out: { Band } = {}
	for i = 1, #edges - 1 do
		local lo, hi = edges[i], edges[i + 1]
		if hi - lo > 1e-3 then
			local mid = (math.max(lo, -hy) + math.min(hi, hy)) / 2
			local tone = 0
			if mode == "tone" then
				if mid > hy - d then
					tone = 1
				elseif mid < -hy + d then
					tone = -1
				end
			end
			local p, c = paint, spec.color
			if spec.split and mid < spec.split.y then
				p, c = spec.split.paint, spec.split.color
			end
			table.insert(out, { lo = lo, hi = hi, tone = tone, paint = p, color = c })
		end
	end
	return "Y", out
end

-- Build one piece into coloured band parts, tagged for merging.
--   regions: { { n: Vector3, d: number, color: string, paint: string? } }?
--   Local half-spaces (n·p > d) painted another colour, claimed in order. This
--   is how patches and bellies are drawn ON a solid instead of being stuck on
--   as extra blocks.
function Facet.piece(spec, palette: { [string]: Color3 }, into: { BasePart })
	local shape = Facet.solid(spec)
	if not shape then
		return
	end
	local cf = cframeOf(spec)
	local s: Vector3 = spec.size
	local reach = math.max(s.X, s.Y, s.Z) * 4

	local portions = {}
	local rest: BasePart? = shape
	for _, r in ipairs(spec.regions or {}) do
		if not rest then
			break
		end
		local keep = rest :: BasePart
		local ok1, inside = pcall(function()
			return GeometryService:IntersectAsync(keep, { halfSpace(cf, r.n, r.d, reach) }, OPTS)
		end)
		local ok2, outside = pcall(function()
			return GeometryService:SubtractAsync(keep, { halfSpace(cf, r.n, r.d, reach) }, OPTS)
		end)
		if ok1 and inside and inside[1] and inside[1].Size.Magnitude > 1e-3 then
			table.insert(portions, { part = inside[1], paint = r.paint or spec.paint, color = r.color })
		end
		rest = if ok2 and outside and outside[1] and outside[1].Size.Magnitude > 1e-3 then outside[1] else nil
	end
	if rest then
		table.insert(portions, { part = rest, paint = spec.paint, color = spec.color })
	end

	for _, portion in ipairs(portions) do
		local sub = table.clone(spec)
		sub.paint = portion.paint
		sub.color = portion.color
		Facet.bandPortion(sub, portion.part, cf, palette, into)
	end
end

function Facet.bandPortion(spec, shape: BasePart, cf: CFrame, palette: { [string]: Color3 }, into: { BasePart })
	local s: Vector3 = spec.size
	local axis, bands = bandsFor(spec)
	local big = math.max(s.X, s.Y, s.Z) * 3

	for _, band in ipairs(bands) do
		local part: BasePart? = shape
		if #bands > 1 then
			local lo = math.max(band.lo, -big)
			local hi = math.min(band.hi, big)
			local len = hi - lo
			local centre = (lo + hi) / 2
			local slab = if axis == "Z"
				then block(Vector3.new(big, big, len), cf * CFrame.new(0, 0, centre))
				else block(Vector3.new(big, len, big), cf * CFrame.new(0, centre, 0))
			local ok, res = pcall(function()
				return GeometryService:IntersectAsync(shape, { slab }, OPTS)
			end)
			part = if ok and res then res[1] else nil
		end
		-- skip slivers (a band edge landing on a region edge leaves a ~0 thick
		-- solid, and unioning one corrupts the merged mesh's bounds)
		local thin = part and math.min(part.Size.X, part.Size.Y, part.Size.Z) < 0.02
		if part and not thin then
			local base = palette[band.color]
			if not base then
				warn(`[Facet] missing palette colour '{band.color}'`)
				base = Color3.new(1, 0, 1)
			end
			part:SetAttribute("Paint", band.paint)
			part:SetAttribute("Tone", band.tone)
			part:SetAttribute("ColorKey", band.color)
			part:SetAttribute("Material", spec.material or "SmoothPlastic")
			part:SetAttribute("Group", spec.group)
			part:SetAttribute("ArmorSection", spec.armor)
			part:SetAttribute("IsCore", spec.core)
			part:SetAttribute("IsEye", spec.eye)
			part.Color = Facet.tone(base, band.tone)
			table.insert(into, part)
		end
	end
end

function Facet.mirrored(spec)
	local m = table.clone(spec)
	m.at = Vector3.new(-spec.at.X, spec.at.Y, spec.at.Z)
	if spec.rot then
		m.rot = Vector3.new(spec.rot.X, -spec.rot.Y, -spec.rot.Z)
	end
	for _, field in ipairs({ "cuts", "regions" }) do
		if spec[field] then
			local list = {}
			for _, c in ipairs(spec[field]) do
				local copy = table.clone(c)
				copy.n = Vector3.new(-c.n.X, c.n.Y, c.n.Z)
				table.insert(list, copy)
			end
			m[field] = list
		end
	end
	m.mirror = nil
	return m
end

-- Union every band part sharing (paint, colour, tone) into one mesh. Keeps the
-- instance count per animal near the number of distinct colours.
function Facet.merge(parts: { BasePart }, palette: { [string]: Color3 }): { BasePart }
	local groups: { [string]: { BasePart } } = {}
	local order: { string } = {}
	for _, p in ipairs(parts) do
		local key = `{p:GetAttribute("Paint")}|{p:GetAttribute("ColorKey")}|{p:GetAttribute("Tone")}|{p:GetAttribute("Material")}`
		-- Boss rig tags split merges too, so a left arm never fuses with a right
		-- one and each armour section breaks off on its own.
		local rigKey = `{p:GetAttribute("Group")}|{p:GetAttribute("ArmorSection")}|{p:GetAttribute("IsCore")}|{p:GetAttribute("IsEye")}`
		if rigKey ~= "nil|nil|nil|nil" then
			key = key .. "#" .. rigKey
		end
		if not groups[key] then
			groups[key] = {}
			table.insert(order, key)
		end
		table.insert(groups[key], p)
	end
	local out: { BasePart } = {}
	for _, key in ipairs(order) do
		local list = groups[key]
		local first = list[1]
		local merged: BasePart = first
		if #list > 1 then
			local rest = table.move(list, 2, #list, 1, {})
			local ok, res = pcall(function()
				return GeometryService:UnionAsync(first, rest, OPTS)
			end)
			if ok and res and res[1] then
				merged = res[1]
			else
				warn("[Facet] merge failed for", key, res)
			end
		end
		local paint, colorKey, tone, material = string.match((string.split(key, "#"))[1], "^(.-)|(.-)|(.-)|(.-)$")
		for _, attr in ipairs({ "Group", "ArmorSection", "IsCore", "IsEye" }) do
			merged:SetAttribute(attr, first:GetAttribute(attr))
		end
		merged.Name = `{paint}_{colorKey}_{tone}`
		merged:SetAttribute("Paint", paint)
		merged:SetAttribute("ColorKey", colorKey)
		merged:SetAttribute("Tone", tonumber(tone))
		merged:SetAttribute("BaseColor", palette[colorKey])
		if merged:IsA("PartOperation") then
			merged.UsePartColor = true
		end
		merged.Color = Facet.tone(palette[colorKey] or Color3.new(1, 0, 1), tonumber(tone) or 0)
		merged.Material = (Enum.Material :: any)[material] or Enum.Material.SmoothPlastic
		merged.Anchored = true
		merged.CanCollide = false
		merged.CanQuery = false
		merged.CanTouch = false
		merged.CastShadow = not (paint == "Eye" or paint == "Feature" or paint == "Glow")
		table.insert(out, merged)
	end
	return out
end

return Facet
