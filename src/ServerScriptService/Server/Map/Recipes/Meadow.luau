--!strict
-- Recipes.Meadow
-- The art pass over Snowy Meadow, the climb to Frosty's Den and the arena,
-- painted with the imported winter models over the box map (which stays
-- underneath as collision). Every piece is placed from numbers here, so a
-- change is an edit and a rebuild.
--
--   cliffRing   the terraces' box sides become layered snowy cliffs
--   trail       a winding packed-snow trail from the village ramp to Frosty's
--   stream      a frozen stream from a pond to a waterfall over the rim,
--               crossed by the trail on a wooden footbridge
--   clusters    groves and boulder vignettes in small groups, never a scatter,
--               kept off the ice fields, the trail and the stream
--   ramps       the climbing causeways become rocky ridges with fences
--   frosty      a monumental snowy stone archway into Frosty's Den, the
--               arena's lanterns, crystals and banners, and the ice arch over
--               the Frozen Lake gate
--   aurora      a few soft bands of northern light in the sky

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GridConfig = require(Shared.Config.GridConfig)

local Meadow = {}

local TAU = math.pi * 2
local BASE = GridConfig.GROUND_Y - 2      -- cliffs stand on the valley floor, a little buried
local SNOW = Color3.fromRGB(239, 243, 252)
local SNOW_SHADE = Color3.fromRGB(222, 228, 246)
local WOOD = Color3.fromRGB(150, 104, 72)
local WOOD_DARK = Color3.fromRGB(96, 64, 50)
local PLUM = Color3.fromRGB(104, 62, 150)
local GOLD = Color3.fromRGB(242, 192, 86)
local LANTERN = Color3.fromRGB(255, 186, 104)
local CYAN = Color3.fromRGB(120, 220, 255)

local layer: Instance = nil :: any
local map: Instance = nil :: any
local rng = Random.new(5150)
local stats = { models = 0, lights = 0 }

---------------------------------------------------------------------------
-- kit
---------------------------------------------------------------------------
local function find(name: string): Model?
	local lib = ServerStorage:FindFirstChild("AssetLibrary")
	if not lib then return nil end
	for _, f in ipairs(lib:GetChildren()) do
		local m = f:FindFirstChild(name)
		if m and m:IsA("Model") then return m end
	end
	return nil
end

-- One model standing on `at`, front toward `facing` (0 = +Z), `height` tall
-- (or `scale` times its native size). Paint only.
local function put(name: string, at: Vector3, facing: number, height: number?, label: string?, scale: number?, parent: Instance?): Model?
	local source = find(name)
	if not source then
		warn(`Meadow: '{name}' is not in the AssetLibrary`)
		return nil
	end
	local m = source:Clone()
	m.Name = label or name
	local native = (source:GetAttribute("NativeHeight") :: number?) or source:GetExtentsSize().Y
	-- relative to the library copy's own scale (imports are stored pre-scaled)
	m:ScaleTo(source:GetScale() * (scale or ((height :: number) / native)))
	m:PivotTo(CFrame.new(at) * CFrame.Angles(0, facing + math.pi, 0))
	local tall = (height or native * (scale or 1)) > 3
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = tall
		end
	end
	m.Parent = parent or layer
	stats.models += 1
	return m
end

local function sizeOf(name: string, height: number): Vector3
	local source = find(name)
	if not source then return Vector3.one end
	local native = (source:GetAttribute("NativeHeight") :: number?) or source:GetExtentsSize().Y
	return source:GetExtentsSize() * (height / native)
end

local function part(cf: CFrame, size: Vector3, color: Color3, name: string, shape: Enum.PartType?, neon: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then p.Shape = shape end
	p.Parent = layer
	return p
end

local function glow(host: Instance?, color: Color3, range: number, brightness: number)
	if not host then return end
	local target: BasePart? = nil
	if host:IsA("BasePart") then
		target = host
	else
		for _, d in ipairs(host:GetDescendants()) do
			if d:IsA("BasePart") and d.Material == Enum.Material.Neon then target = d break end
		end
		if not target then target = host:FindFirstChildWhichIsA("BasePart", true) end
	end
	if not target then return end
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = target
	stats.lights += 1
end

-- the ground under a point: the box map's walkable top
local function ground(x: number, z: number, hint: number): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local list = {}
	for _, n in ipairs({ "Islands", "Ascent" }) do
		local f = map:FindFirstChild(n)
		if f then table.insert(list, f) end
	end
	params.FilterDescendantsInstances = list
	local hit = workspace:Raycast(Vector3.new(x, hint + 40, z), Vector3.new(0, -120, 0), params)
	return if hit then hit.Position.Y else nil
end

local function onTop(x: number, z: number, y: number): boolean
	local g = ground(x, z, y)
	return g ~= nil and math.abs(g - y) < 2.5
end

local iceMarkers: { Vector3 } = {}
local function clearOfIce(p: Vector3, pad: number): boolean
	for _, m in ipairs(iceMarkers) do
		if Vector3.new(m.X - p.X, 0, m.Z - p.Z).Magnitude < pad then return false end
	end
	return true
end

-- a soft, irregular patch of snow: a few overlapping flat discs
local function snowPatch(at: Vector3, radius: number)
	for k = 1, rng:NextInteger(3, 5) do
		local r = radius * rng:NextNumber(0.45, 0.85)
		local off = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)) * radius * 0.55
		local c = if k % 2 == 0 then SNOW_SHADE else SNOW
		part(CFrame.new(at + off + Vector3.new(0, 0.08 + k * 0.03, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Vector3.new(0.2, r * 2, r * 2), c, "SnowPatch", Enum.PartType.Cylinder)
	end
end

local function textBoard(board: BasePart, title: string, sub: string?)
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 24
		gui.LightInfluence = 0.3
		gui.Parent = board
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(0.92, if sub then 0.6 else 0.84)
		t.Position = UDim2.fromScale(0.04, if sub then 0.05 else 0.08)
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.Text = title
		t.TextColor3 = Color3.fromRGB(255, 244, 222)
		t.Parent = gui
		if sub then
			local s = Instance.new("TextLabel")
			s.BackgroundTransparency = 1
			s.Size = UDim2.fromScale(0.8, 0.26)
			s.Position = UDim2.fromScale(0.1, 0.68)
			s.Font = Enum.Font.FredokaOne
			s.TextScaled = true
			s.Text = sub
			s.TextColor3 = GOLD
			s.Parent = gui
		end
	end
end

local function banner(cf: CFrame, w: number, h: number, cloth: Color3?)
	part(cf * CFrame.new(0, 0.3, 0), Vector3.new(w + 1.2, 0.5, 0.5), WOOD_DARK, "BannerRod")
	part(cf * CFrame.new(0, -h / 2, 0), Vector3.new(w, h, 0.2), cloth or PLUM, "Banner")
	part(cf * CFrame.new(0, -0.5, 0), Vector3.new(w + 0.06, 0.5, 0.3), GOLD, "BannerTrim")
	part(cf * CFrame.new(0, -h + 0.3, 0), Vector3.new(w + 0.06, 0.5, 0.3), GOLD, "BannerTrim")
	-- a six-armed snowflake, flat strokes
	for k = 0, 2 do
		part(cf * CFrame.new(0, -h * 0.48, 0) * CFrame.Angles(0, 0, k * math.pi / 3), Vector3.new(w * 0.62, w * 0.09, 0.3), Color3.fromRGB(226, 240, 255), "BannerEmblem")
	end
end

-- smooth a polyline through its points, sampled about `step` apart
local function spline(pts: { Vector3 }, step: number): { Vector3 }
	local out = {}
	for i = 1, #pts - 1 do
		local p0, p1, p2, p3 = pts[math.max(1, i - 1)], pts[i], pts[i + 1], pts[math.min(#pts, i + 2)]
		local n = math.max(1, math.floor((p2 - p1).Magnitude / step))
		for k = 0, n - 1 do
			local t = k / n
			local t2, t3 = t * t, t * t * t
			table.insert(out, 0.5 * ((2 * p1) + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (3 * p1 - p0 - 3 * p2 + p3) * t3))
		end
	end
	table.insert(out, pts[#pts])
	return out
end

local function dirAt(s: { Vector3 }, i: number): Vector3
	local a, b = s[math.max(1, i - 1)], s[math.min(#s, i + 1)]
	local d = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	return if d.Magnitude > 0.01 then d.Unit else Vector3.new(0, 0, 1)
end

---------------------------------------------------------------------------
-- terrace edges: layered cliffs instead of box sides
---------------------------------------------------------------------------
local function rim(areaName: string, spacing: number)
	local Zones = require(script.Parent.Zones)
	local area = GridConfig.area(areaName)
	local mask = Zones.maskFor(areaName)
	local hx, hz = area.size.X / 2, area.size.Y / 2
	local n = math.floor(TAU * math.sqrt((hx * hx + hz * hz) / 2) / spacing)
	local pts = {}
	for i = 0, n - 1 do
		local th = i / n * TAU
		local c, s = math.cos(th), math.sin(th)
		local r = math.max(hx, hz) * 1.25
		while r > 0 and not mask(c * r, s * r) do r -= 2 end
		if r > 0 then
			table.insert(pts, {
				p = Vector3.new(area.origin.X + c * r, 0, area.origin.Z + s * r),
				n = Vector3.new(c / hx, 0, s / hz).Unit,
				th = th,
			})
		end
	end
	return pts
end

local CLIFFS = { "ROCK_12_CliffLarge", "ROCK_11_CliffMedium", "ROCK_13_CliffCorner", "ROCK_12_CliffLarge", "ROCK_15_IcyCliffFormation", "ROCK_11_CliffMedium" }
local BOULDERS = { "ROCK_08_ClusterLarge", "ROCK_03_LargeBoulder", "ROCK_09_SnowyFormation", "ROCK_06_FrostedBoulder" }

local function cliffRing(areaName: string, spacing: number, skip: ((any) -> boolean)?, falls: ((any) -> boolean)?)
	local top = GridConfig.surface(areaName)
	for i, r in ipairs(rim(areaName, spacing)) do
		if GridConfig.nearAscentPath(r.p, 4) or (skip and skip(r)) then
			continue
		end
		local facing = math.atan2(r.n.X, r.n.Z)
		if falls and falls(r) then
			local h = top - BASE + 3
			local d = sizeOf("HERO_02_FrozenWaterfall", h).Z
			local at = r.p + r.n * (d / 2 - 4)
			put("HERO_02_FrozenWaterfall", Vector3.new(at.X, BASE, at.Z), facing, h, "TerraceFall")
			put("ICE_01_PondSmall", Vector3.new(at.X, GridConfig.GROUND_Y + 0.6, at.Z) + r.n * (d / 2 + 6), facing, nil, "FallPool", 5)
			continue
		end
		local name = CLIFFS[(i % #CLIFFS) + 1]
		local foot = BASE
		local probe = r.p + r.n * 12
		local gy = ground(probe.X, probe.Z, BASE + 10)
		if not gy or gy < BASE then foot = (gy or GridConfig.GROUND_Y - 8) - 2 end
		local h = top - foot + rng:NextNumber(1, 3.5)
		local d = sizeOf(name, h).Z
		local at = r.p + r.n * (d / 2 - 3)
		if not clearOfIce(at, d * 0.6) or GridConfig.nearAscentPath(at, d * 0.45) then
			continue
		end
		put(name, Vector3.new(at.X, foot, at.Z), facing + rng:NextNumber(-0.14, 0.14), h, "TerraceCliff")
		-- a lower row of boulders in front, so the face reads in layers
		if i % 2 == 0 and ground(r.p.X + r.n.X * d, r.p.Z + r.n.Z * d, BASE + 8) then
			local b = r.p + r.n * (d - 1) + Vector3.new(-r.n.Z, 0, r.n.X) * rng:NextNumber(-8, 8)
			put(BOULDERS[rng:NextInteger(1, #BOULDERS)], Vector3.new(b.X, BASE + 1, b.Z), facing + rng:NextNumber(-1, 1), (top - BASE) * rng:NextNumber(0.28, 0.45), "CliffBoulder")
		end
		-- a drift along the rim on top, softening the edge
		local s = r.p - r.n * 5
		if onTop(s.X, s.Z, top) then put("SNOW_14_WindSweptDrift", Vector3.new(s.X, top - 0.4, s.Z), facing + math.pi / 2, 2.6, "RimDrift") end
	end
end

---------------------------------------------------------------------------
-- the meadow floor: trail, stream, pond, bridge, waterfall
---------------------------------------------------------------------------
local function meadowLines()
	local M = GridConfig.Meadow
	local top = GridConfig.surface("SnowyMeadow")
	-- the stream runs on past its last point to the rim, then falls
	local Zones = require(script.Parent.Zones)
	local area = GridConfig.area("SnowyMeadow")
	local mask = Zones.maskFor("SnowyMeadow")
	local last, prev = M.stream[#M.stream], M.stream[#M.stream - 1]
	local d = Vector3.new(last.X - prev.X, 0, last.Z - prev.Z).Unit
	local lip = last
	while mask(lip.X - area.origin.X, lip.Z - area.origin.Z) do lip += d * 2 end
	local streamPts = table.clone(M.stream)
	table.insert(streamPts, lip - d * 4)
	local stream = spline(streamPts, 10)
	for i, p in ipairs(stream) do
		local dir = dirAt(stream, i)
		put("ICE_08_StreamStraight", Vector3.new(p.X, top - 0.55, p.Z), math.atan2(dir.X, dir.Z) + math.pi / 2, nil, "Stream", 4)
	end
	-- the banks: stones, reeds and snow in small groups, alternating sides
	for i = 3, #stream - 2, 3 do
		local p = stream[i]
		local dir = dirAt(stream, i)
		local side = if (i // 3) % 2 == 0 then 1 else -1
		local perp = Vector3.new(-dir.Z, 0, dir.X) * side
		local q = p + perp * 10.5
		if not GridConfig.polylineDistance(q, M.trail) or GridConfig.polylineDistance(q, M.trail) > M.trailWidth / 2 + 4 then
			put(if (i // 3) % 3 == 0 then "ROCK_07_ClusterSmall" else "ROCK_05_FlatBoulder", Vector3.new(q.X, top - 0.3, q.Z), math.atan2(dir.X, dir.Z) + i, 2.2, "StreamBank")
			local r = q + dir * 4 + perp * 1.5
			put("PLANT_09_WinterReeds", Vector3.new(r.X, top - 0.2, r.Z), i * 0.7, 3.6, "StreamBank")
			if (i // 3) % 4 == 1 then
				local c = q - dir * 4
				put("FROST_02_ClusterMedium", Vector3.new(c.X, top - 0.2, c.Z), i, 2, "StreamBank")
			end
			snowPatch(Vector3.new(q.X, top, q.Z), 6)
		end
	end
	put("ICE_02_PondMedium", Vector3.new(M.pond.X, top - 1.4, M.pond.Z), 0.4, nil, "Pond", 5)
	for k = 0, 5 do
		local a = k / 6 * TAU + 0.3
		local q = M.pond + Vector3.new(math.cos(a) * 27, 0, math.sin(a) * 20)
		if onTop(q.X, q.Z, top) then put(if k % 2 == 0 then "PLANT_09_WinterReeds" else "ROCK_07_ClusterSmall", Vector3.new(q.X, top - 0.2, q.Z), a, if k % 2 == 0 then 4 else 2.4, "PondEdge") end
	end
	-- the fall over the rim, a pool below
	local fallH = top - BASE + 3
	local fd = sizeOf("HERO_02_FrozenWaterfall", fallH).Z
	local fAt = lip + d * (fd / 2 - 5)
	put("HERO_02_FrozenWaterfall", Vector3.new(fAt.X, BASE, fAt.Z), math.atan2(d.X, d.Z), fallH, "StreamFall")
	put("ICE_02_PondMedium", Vector3.new(fAt.X, GridConfig.GROUND_Y + 0.5, fAt.Z) + d * (fd / 2 + 10), math.atan2(d.X, d.Z), nil, "FallPool", 4)
	Meadow.streamLip = lip

	-- the trail, and where it crosses the stream
	local trail = spline(M.trail, 10)
	local cross, crossI, best = trail[1], 1, math.huge
	for i, p in ipairs(trail) do
		local dist = GridConfig.polylineDistance(p, M.stream)
		if dist < best then best, cross, crossI = dist, p, i end
	end
	for i, p in ipairs(trail) do
		if (p - cross).Magnitude > 12 then
			local dir = dirAt(trail, i)
			local y = ground(p.X, p.Z, top) or top
			put("SNOW_05_PathStraight", Vector3.new(p.X, y - 0.95, p.Z), math.atan2(dir.X, dir.Z), nil, "Trail", 3.5)
		end
	end
	local cdir = dirAt(trail, crossI)
	put("PROP_06_WoodFootbridgeSnowy", Vector3.new(cross.X, top - 0.7, cross.Z), math.atan2(cdir.X, cdir.Z) + math.pi / 2, nil, "Footbridge", 3.6)
	for _, s in ipairs({ -1, 1 }) do
		for _, e in ipairs({ -1, 1 }) do
			local q = cross + cdir * (e * 15) + Vector3.new(-cdir.Z, 0, cdir.X) * (s * 7)
			local m = put("PROP_10_LanternPost", Vector3.new(q.X, top, q.Z), math.atan2(cdir.X, cdir.Z), 8, "BridgeLantern")
			if e == 1 then glow(m, LANTERN, 16, 1.3) end
		end
	end

	-- lanterns along the trail, alternating sides, and short fence runs
	local walked, side = 0, 1
	for i = 2, #trail do
		walked += (trail[i] - trail[i - 1]).Magnitude
		if walked > 34 and (trail[i] - cross).Magnitude > 24 then
			walked = 0
			side = -side
			local dir = dirAt(trail, i)
			local q = trail[i] + Vector3.new(-dir.Z, 0, dir.X) * (side * 10.5)
			local y = ground(q.X, q.Z, top)
			if y then
				glow(put("PROP_10_LanternPost", Vector3.new(q.X, y, q.Z), math.atan2(-side * -dir.Z, -side * dir.X), 9, "TrailLantern"), LANTERN, 16, 1.25)
			end
		end
	end
	for _, run in ipairs({ { 4, 1 }, { 11, -1 }, { 17, 1 } }) do
		for k = 0, 3 do
			local i = math.min(#trail, run[1] + k)
			local dir = dirAt(trail, i)
			local q = trail[i] + Vector3.new(-dir.Z, 0, dir.X) * (run[2] * 9.5)
			local y = ground(q.X, q.Z, top)
			if y and (q - cross).Magnitude > 16 then
				put(if k == 2 then "PROP_03_FenceBrokenSnowy" else "PROP_01_FenceStraightSnowy", Vector3.new(q.X, y, q.Z), math.atan2(dir.X, dir.Z) + math.pi / 2, 3.4, "TrailFence")
			end
		end
	end
end

---------------------------------------------------------------------------
-- clusters: groves and boulder vignettes
---------------------------------------------------------------------------
local PINES = { "SM_Pine_Snowy_Large", "SM_Pine_Snowy_Medium", "SM_Pine_Snowy_Large" }

local okY = 0
local function okSpot(p: Vector3, pad: number): boolean
	return onTop(p.X, p.Z, okY) and clearOfIce(p, pad) and not GridConfig.onMeadowFeature(p, 5) and not GridConfig.nearAscentPath(p, 6)
end

local function grove(at: Vector3, y: number, big: boolean)
	okY = y
	local Dressing = require(script.Parent.Dressing)
	local n = rng:NextInteger(3, 5)
	for k = 1, n do
		local off = if k == 1 then Vector3.zero else Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)).Unit * rng:NextNumber(9, 17)
		local p = at + off
		local h = if k == 1 then (if big then rng:NextNumber(62, 74) else rng:NextNumber(40, 52))
			elseif k <= 3 then rng:NextNumber(26, 36) else rng:NextNumber(14, 20)
		if okSpot(p, 9) then
			local gy = ground(p.X, p.Z, y) or y
			Dressing.place(layer, PINES[rng:NextInteger(1, #PINES)], Vector3.new(p.X, gy - 0.4, p.Z), rng:NextNumber() * TAU, h, "Pine")
		end
	end
	for k = 1, 3 do
		local p = at + Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)).Unit * rng:NextNumber(5, 12)
		if okSpot(p, 6) then
			put(if k == 1 then "PLANT_06_BushMedium" else "SM_Bush_Snowy", Vector3.new(p.X, y - 0.2, p.Z), rng:NextNumber() * TAU, rng:NextNumber(3, 4.5), "Bush")
		end
	end
	local s = at + Vector3.new(rng:NextNumber(-8, 8), 0, rng:NextNumber(-8, 8))
	if okSpot(s, 5) then
		put(if rng:NextNumber() < 0.5 then "LOG_01_SnowyStump" else "LOG_04_ExposedRootCluster", Vector3.new(s.X, y - 0.1, s.Z), rng:NextNumber() * TAU, 2.4, "Stump")
		put("Mushroom_Laetiporus", Vector3.new(s.X + 1.6, y + 0.3, s.Z + 0.8), rng:NextNumber() * TAU, 1.2, "Mushroom")
	end
	for k = 1, 3 do
		local p = at + Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)).Unit * rng:NextNumber(4, 13)
		if okSpot(p, 4) then
			local kind = if k == 3 then "Bush_Common" elseif k == 2 then "Plant_7" else "Fern_1"
			put(kind, Vector3.new(p.X, y - 0.1, p.Z), rng:NextNumber() * TAU, if kind == "Bush_Common" then 4.5 else rng:NextNumber(2.2, 3.2), "Undergrowth")
		end
	end
	if onTop(at.X, at.Z, y) then snowPatch(Vector3.new(at.X, y, at.Z), 16) end
end

local function vignette(want: Vector3, y: number, crystal: boolean)
	okY = y
	local at: Vector3? = nil
	for k = 0, 16 do
		local a = k * 2.4
		local q = want + Vector3.new(math.cos(a), 0, math.sin(a)) * (k * 2.5)
		if okSpot(q, 9) and onTop(q.X, q.Z, y) then at = q break end
	end
	if not at then return end
	local at = at :: Vector3
	put(BOULDERS[rng:NextInteger(1, #BOULDERS)], Vector3.new(at.X, y - 0.3, at.Z), rng:NextNumber() * TAU, rng:NextNumber(6.5, 10), "Boulder")
	local items = { { "PLANT_06_BushMedium", 4 }, { "SM_Bush_Snowy", 3.4 }, { "PLANT_04_FernFrosted", 1.6 }, { "PLANT_04_FernFrosted", 1.4 }, { "PLANT_01_GrassSnowy", 1.6 }, { "PLANT_01_GrassSnowy", 1.4 } }
	for _, it in ipairs(items) do
		local p = at + Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)).Unit * rng:NextNumber(5, 9)
		if okSpot(p, 5) then put(it[1], Vector3.new(p.X, y - 0.1, p.Z), rng:NextNumber() * TAU, it[2], "Plant") end
	end
	local lp = at + Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)).Unit * 9
	if okSpot(lp, 5) then
		local ang = rng:NextNumber() * TAU
		put(if rng:NextNumber() < 0.5 then "LOG_02_FallenLogSnowy" else "LOG_03_FallenLogFrosted", Vector3.new(lp.X, y - 0.2, lp.Z), ang, 2.2, "Log")
		put("Mushroom_Laetiporus", Vector3.new(lp.X, y + 0.2, lp.Z) + Vector3.new(math.cos(ang), 0, -math.sin(ang)) * 2.2, ang, 1, "Mushroom")
	end
	-- a few flowers and grass in every vignette
	for k = 1, 4 do
		local p = at + Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)).Unit * rng:NextNumber(4, 11)
		if okSpot(p, 4) then
			local kind = ({ "Flower_3_Group", "Grass_Common_Tall", "Flower_4_Single", "Grass_Common_Short" })[k]
			put(kind, Vector3.new(p.X, y - 0.1, p.Z), rng:NextNumber() * TAU, rng:NextNumber(2, 3), "Flora")
		end
	end
	if crystal then
		local cp = at + Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)).Unit * 6
		local c = put("SM_Ice_Crystal", Vector3.new(cp.X, y - 0.3, cp.Z), rng:NextNumber() * TAU, 5.5, "MeadowCrystal")
		put("FROST_02_ClusterMedium", Vector3.new(cp.X + 2, y, cp.Z + 1.5), rng:NextNumber() * TAU, 2.2, "MeadowFrost")
		glow(c, CYAN, 12, 0.9)
	end
	snowPatch(Vector3.new(at.X, y, at.Z), 11)
end

local FLOWERS = { "Flower_3_Group", "Flower_4_Single", "Flower_3_Group" }

-- a patch of flowers: a few close groups with grass tufts among them
local function flowerPatch(at: Vector3, y: number, n: number, radius: number)
	okY = y
	for k = 1, n do
		local p = at + Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)) * radius
		if okSpot(p, 3) then
			local kind = FLOWERS[rng:NextInteger(1, #FLOWERS)]
			put(kind, Vector3.new(p.X, y - 0.1, p.Z), rng:NextNumber() * TAU, rng:NextNumber(3, 4.6), "Flora")
		end
	end
	for k = 1, math.ceil(n / 2) do
		local p = at + Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)) * radius * 1.2
		if okSpot(p, 3) then
			put(if k % 2 == 0 then "Grass_Common_Tall" else "Grass_Common_Short", Vector3.new(p.X, y - 0.1, p.Z), rng:NextNumber() * TAU, rng:NextNumber(1.8, 3.2), "Flora")
		end
	end
end

local function meadowFlora()
	local M = GridConfig.Meadow
	local y = GridConfig.surface("SnowyMeadow")
	-- along the trail, both sides, every so often
	local trail = spline(M.trail, 10)
	for i = 2, #trail - 1, 2 do
		local dir = dirAt(trail, i)
		local side = if (i // 2) % 2 == 0 then 1 else -1
		local p = trail[i] + Vector3.new(-dir.Z, 0, dir.X) * side * rng:NextNumber(12, 16)
		flowerPatch(p, y, 11, 5)
	end
	-- round the pond
	for k = 0, 4 do
		local a = k / 5 * TAU + 0.8
		flowerPatch(M.pond + Vector3.new(math.cos(a) * 34, 0, math.sin(a) * 28), y, 6, 4)
	end
	-- stepping stones by the pond and a pebbled landing where the trail starts and ends
	for k = 0, 5 do
		local a = k / 6 * TAU
		local p = M.pond + Vector3.new(math.cos(a) * 24, 0, math.sin(a) * 18)
		if onTop(p.X, p.Z, y) then put("Pebble_Round_5", Vector3.new(p.X, y - 0.2, p.Z), a, 1.4, "Pebbles") end
	end
	for _, e in ipairs({ M.trail[1], M.trail[#M.trail] }) do
		if onTop(e.X, e.Z, y) then put("RockPath_Round_Wide", Vector3.new(e.X, y - 0.05, e.Z), rng:NextNumber() * TAU, 0.6, "Pebbles") end
	end
	-- grass tufts scattered in small groups over the open field, clear of ice
	local area = GridConfig.area("SnowyMeadow")
	for k = 1, 46 do
		local a = rng:NextNumber() * TAU
		local r = math.sqrt(rng:NextNumber()) * 0.9
		local p = Vector3.new(area.origin.X + math.cos(a) * area.size.X / 2 * r, 0, area.origin.Z + math.sin(a) * area.size.Y / 2 * r)
		okY = y
		for t = 1, 3 do
			local q = p + Vector3.new(rng:NextNumber(-2.5, 2.5), 0, rng:NextNumber(-2.5, 2.5))
			if okSpot(q, 5) then
				put(if t == 2 then "Grass_Common_Tall" else "Grass_Common_Short", Vector3.new(q.X, y - 0.1, q.Z), rng:NextNumber() * TAU, rng:NextNumber(1.6, 2.8), "Flora")
			end
		end
	end
end

local function meadowClusters()
	local area = GridConfig.area("SnowyMeadow")
	local y = GridConfig.surface("SnowyMeadow")
	local hx, hz = area.size.X / 2, area.size.Y / 2
	-- the outer ring: groves on the far sides, low vignettes on the village side
	local k = 0
	for deg = 0, 345, 21 do
		k += 1
		local a = math.rad(deg)
		local villageSide = math.cos(a) > 0.55       -- local +X faces the village
		local f = if villageSide then 0.72 else 0.84
		local at = Vector3.new(area.origin.X + math.cos(a) * hx * f, 0, area.origin.Z + math.sin(a) * hz * f)
		if villageSide then
			vignette(at, y, k % 3 == 0)
		else
			grove(at, y, k % 4 == 1)
			if k % 2 == 0 then
				local inner = Vector3.new(area.origin.X + math.cos(a + 0.15) * hx * 0.66, 0, area.origin.Z + math.sin(a + 0.15) * hz * 0.66)
				vignette(inner, y, k % 3 == 0)
			end
		end
	end
	-- a few small groups in the field, between the ice
	for _, a in ipairs({ 125, 168, 214, 252, 300 }) do
		local r = math.rad(a)
		vignette(Vector3.new(area.origin.X + math.cos(r) * hx * 0.45, 0, area.origin.Z + math.sin(r) * hz * 0.42), y, a % 2 == 0)
	end
	-- snow lies deepest along the rim and under the far trees
	for i = 0, 26 do
		local a = i / 27 * TAU
		if math.cos(a) < 0.6 then
			snowPatch(Vector3.new(area.origin.X + math.cos(a) * hx * 0.9, y, area.origin.Z + math.sin(a) * hz * 0.9), 15)
		end
	end
end

---------------------------------------------------------------------------
-- the climbing causeways: rock under them, fences and lanterns along them
---------------------------------------------------------------------------
local function ramps(names: { string })
	local Ascent = require(script.Parent.Ascent)
	for _, name in ipairs(names) do
		local route = Ascent.fitted[name]
		local spec
		for _, p in ipairs(GridConfig.Ascent.paths) do if p.name == name then spec = p end end
		if not route or not spec then continue end
		for k = 1, #route - 1 do
			local a, b = route[k], route[k + 1]
			if math.abs(b.Y - a.Y) < 0.5 then continue end
			local dir = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			local len = dir.Magnitude
			dir = dir.Unit
			local perp = Vector3.new(-dir.Z, 0, dir.X)
			local steps = math.max(1, math.floor(len / 26))
			for s = 0, steps do
				local q = a:Lerp(b, s / steps)
				for _, side in ipairs({ -1, 1 }) do
					local nm = CLIFFS[((s + side) % #CLIFFS) + 1]
					local h = q.Y - BASE - 1.6
					if h > 6 then
						local d = sizeOf(nm, h).Z
						local at = q + perp * side * (spec.width / 2 + d / 2 - 4)
						put(nm, Vector3.new(at.X, BASE, at.Z), math.atan2(perp.X * side, perp.Z * side) + rng:NextNumber(-0.2, 0.2), h, "RampCliff")
					end
				end
			end
			-- fences along both kerbs, a lantern every 30 studs
			local fsteps = math.floor(len / 7.2)
			for s = 0, fsteps do
				local q = a:Lerp(b, (s + 0.5) / (fsteps + 1))
				for _, side in ipairs({ -1, 1 }) do
					local f = q + perp * side * (spec.width / 2)
					put("PROP_01_FenceStraightSnowy", Vector3.new(f.X, f.Y + 1.2, f.Z), math.atan2(dir.X, dir.Z) + math.pi / 2, 3, "RampFence")
				end
				if s % 4 == 2 then
					local side = if s % 8 == 2 then 1 else -1
					local l = q + perp * side * (spec.width / 2 - 1.6)
					glow(put("PROP_10_LanternPost", Vector3.new(l.X, q.Y, l.Z), math.atan2(-perp.X * side, -perp.Z * side), 9, "RampLantern"), LANTERN, 16, 1.2)
				end
			end
		end
	end
end

---------------------------------------------------------------------------
-- valley floor between the village and the meadow
---------------------------------------------------------------------------
local function valleyDressing()
	local y = GridConfig.GROUND_Y + 1
	local spots = {
		Vector3.new(-262, 0, 58), Vector3.new(-250, 0, -52), Vector3.new(-292, 0, 96),
		Vector3.new(-288, 0, -96), Vector3.new(-330, 0, -168), Vector3.new(-246, 0, 118),
	}
	for i, p in ipairs(spots) do
		if not GridConfig.nearAscentPath(p, 10) then
			if i % 2 == 1 then grove(p, y, false) else vignette(p, y, true) end
		end
	end
end

---------------------------------------------------------------------------
-- Frosty's Den: the archway, the arena, the Lake gate
---------------------------------------------------------------------------
local function frostyEntrance()
	local Ascent = require(script.Parent.Ascent)
	local cf = Ascent.landmarks["Frosty's Den"]
	if not cf then return end
	local old = map.Ascent:FindFirstChild("FrostysDen")
	if old then old:Destroy() end
	-- cf looks into the arena; the gate stands just inside its edge
	local look = cf.LookVector
	local side = cf.RightVector
	local y = cf.Position.Y
	local facing = math.atan2(look.X, look.Z)
	local H = 84                                   -- opening about 46 wide, 60 tall
	local g = sizeOf("gate", H)
	local centre = cf.Position + look * (g.Z / 2 + 1)
	local stone = put("gate", Vector3.new(centre.X, y - 0.4, centre.Z), facing, H, "FrostyGate")
	if stone then
		for _, d in ipairs(stone:GetDescendants()) do
			if d:IsA("MeshPart") then d.Color = Color3.fromRGB(186, 178, 214) end
		end
	end
	-- the pillars block like stone
	for _, sx in ipairs({ -1, 1 }) do
		local leg = Instance.new("Part")
		leg.Name = "ArchCollision"
		leg.Anchored = true
		leg.Transparency = 1
		leg.CanQuery = false
		leg.CanTouch = false
		leg.Size = Vector3.new(g.X * 0.22, H, g.Z)
		leg.CFrame = CFrame.lookAt(centre, centre + look) * CFrame.new(sx * g.X * 0.39, y - centre.Y + H / 2, 0)
		leg.Parent = layer
	end
	local front = centre - look * (g.Z / 2 + 0.4)
	local toMeadow = math.atan2(-look.X, -look.Z)
	-- the gate is set into the mountain: snowy cliffs shoulder both pillars
	for _, sx in ipairs({ -1, 1 }) do
		local h1 = H * 0.7
		local d1 = sizeOf("ROCK_12_CliffLarge", h1)
		local p1 = centre + side * sx * (g.X / 2 + d1.X * 0.42) + look * (d1.Z * 0.35)
		-- a shoulder past the terrace edge stands on the ground below it
		local function shoulder(name: string, p: Vector3, f: number, h: number)
			local gy = ground(p.X, p.Z, y) or BASE
			if gy < y - 3 then
				-- taller from lower down, and so wider: step out by the extra half-width
				local w0 = sizeOf(name, h).X
				h += y - gy
				p += side * sx * (sizeOf(name, h).X - w0) / 2
				gy = ground(p.X, p.Z, y) or gy
			end
			put(name, Vector3.new(p.X, math.min(gy, y) - 2, p.Z), f, h, "GateShoulder")
		end
		shoulder("ROCK_12_CliffLarge", p1, toMeadow + sx * 0.18, h1)
		local h2 = H * 0.55
		local p2 = centre + side * sx * (g.X / 2 + d1.X * 0.95) + look * 2
		shoulder("ROCK_13_CliffCorner", p2, toMeadow - sx * 0.3, h2)
		local p3 = front + side * sx * (g.X * 0.62) - look * 4
		if onTop(p3.X, p3.Z, y) then
			put(BOULDERS[(sx + 3) % #BOULDERS + 1], Vector3.new(p3.X, y - 0.6, p3.Z), toMeadow + sx, 9, "GateBoulder")
		end
	end
	-- snow lies along the crown and on the pillar caps
	for k = -3, 3 do
		local a = k / 3 * 1.1
		local p = centre + side * (math.sin(a) * g.X * 0.36) + Vector3.new(0, y + H * (0.74 + 0.22 * math.cos(a)) - centre.Y, 0)
		part(CFrame.new(p) * CFrame.Angles(0, facing, -a), Vector3.new(9, 2.6, g.Z * 0.92), SNOW, "GateSnow", Enum.PartType.Ball)
	end
	for _, sx in ipairs({ -1, 1 }) do
		local p = centre + side * sx * g.X * 0.39 + Vector3.new(0, y + H * 0.66 - centre.Y, 0)
		part(CFrame.new(p) * CFrame.Angles(0, facing, 0), Vector3.new(g.X * 0.24, 2.2, g.Z * 0.95), SNOW_SHADE, "GateSnow")
	end
	-- icicles hang under the arch, front and back
	for k = -2, 2 do
		for _, e in ipairs({ -1, 1 }) do
			local p = centre + side * (k * 7) + look * (e * g.Z * 0.42) + Vector3.new(0, y + H * 0.7 - centre.Y - math.abs(k) * 1.6, 0)
			put("SM_Icicles", p - Vector3.new(0, 6, 0), facing, 6 - math.abs(k) * 0.6, "GateIcicles")
		end
	end
	-- name board above the keystone, Frosty's face on the keystone
	local boardCF = CFrame.lookAt(Vector3.new(front.X, y + H + 10, front.Z), Vector3.new(front.X, y + H + 10, front.Z) - look)
	local board = part(boardCF, Vector3.new(46, 11, 1.6), Color3.fromRGB(86, 58, 46), "DenBoard")
	textBoard(board, "Frosty's Den", "GUARDIAN OF THE MEADOW")
	part(boardCF * CFrame.new(0, 0, 0.2), Vector3.new(48, 12.6, 1.2), GOLD, "DenBoardFrame")
	part(boardCF * CFrame.new(0, 6.6, 0), Vector3.new(49, 1, 2.6), SNOW, "DenBoardSnow")
	for _, sx in ipairs({ -1, 1 }) do
		part(boardCF * CFrame.new(sx * 18, -9, 0.6), Vector3.new(1.2, 8, 1.2), WOOD_DARK, "DenBoardChain")
	end
	local face = CFrame.lookAt(Vector3.new(front.X, y + H * 0.9, front.Z), Vector3.new(front.X, y + H * 0.9, front.Z) - look)
	part(face * CFrame.new(0, 0, 0.6) * CFrame.Angles(0, math.pi / 2, 0), Vector3.new(1.4, 14, 14), Color3.fromRGB(120, 200, 255), "MedallionRim", Enum.PartType.Cylinder)
	part(face * CFrame.new(0, 0, 0.2), Vector3.new(11, 11, 11), SNOW, "MedallionFace", Enum.PartType.Ball)
	for _, sx in ipairs({ -1, 1 }) do
		part(face * CFrame.new(sx * 2, 1.4, -4.7), Vector3.new(1.6, 1.6, 1.6), Color3.fromRGB(40, 36, 48), "MedallionEye", Enum.PartType.Ball)
	end
	for k = -2, 2 do
		part(face * CFrame.new(k * 1.1, -2.2 + math.abs(k) * 0.4, -4.8), Vector3.new(0.8, 0.8, 0.8), Color3.fromRGB(40, 36, 48), "MedallionSmile", Enum.PartType.Ball)
	end
	part(face * CFrame.new(0, 0, -6.2) * CFrame.Angles(0, math.pi / 2, 0), Vector3.new(3.4, 1.4, 1.4), Color3.fromRGB(255, 146, 52), "MedallionNose", Enum.PartType.Cylinder)
	-- banners hang on the pillars' faces
	for _, sx in ipairs({ -1, 1 }) do
		local b = front + side * sx * g.X * 0.39 + Vector3.new(0, y + H * 0.6 - front.Y, 0)
		banner(CFrame.lookAt(b, b - look) * CFrame.new(0, 0, -0.6), 10, 26)
	end
	-- crystals at the pillars' feet inside, lanterns on the approach
	local back = centre + look * (g.Z / 2 + 2)
	for _, sx in ipairs({ -1, 1 }) do
		local l = back + side * sx * 22
		glow(put("PROP_10_LanternPost", Vector3.new(l.X, y, l.Z), facing, 11, "DenLantern"), LANTERN, 18, 1.4)
		local c = back + side * sx * (g.X * 0.46) + look * 5
		local cr = put("SM_Ice_Crystal", Vector3.new(c.X, y - 0.5, c.Z), sx, 20, "DenCrystal")
		if cr then cr:PivotTo(cr:GetPivot() * CFrame.Angles(math.rad(10), 0, math.rad(-sx * 12))) end
		put("SM_Ice_Crystal", Vector3.new(c.X, y - 0.5, c.Z) + side * sx * 6, sx * 2, 12, "DenCrystal")
		put("FROST_03_ClusterLarge", Vector3.new(c.X, y, c.Z) - side * sx * 5, sx, 6, "DenFrost")
		glow(cr, CYAN, 22, 1.1)
		local fc = front + side * sx * (g.X * 0.5 + 3) - look * 3
		if onTop(fc.X, fc.Z, y) then
			glow(put("SM_Ice_Crystal", Vector3.new(fc.X, y - 0.5, fc.Z), sx * 3, 14, "DenCrystal"), CYAN, 16, 0.9)
		end
		local a = front - look * 3 + side * sx * 19
		local ay = ground(a.X, a.Z, y)
		if ay and math.abs(ay - y) < 4 then glow(put("PROP_10_LanternPost", Vector3.new(a.X, ay, a.Z), facing, 9, "DenLantern"), LANTERN, 16, 1.2) end
	end
	Meadow.archBox = { centre = centre, half = g.X / 2 + 30 }
end

local function frostyArena()
	local area = GridConfig.area("FrostyArena")
	local y = GridConfig.surface("FrostyArena")
	local o = area.origin
	local ring = Vector3.new(o.X + 5, 0, o.Z - 25)
	-- a trodden ring marks the fighting floor
	for k = 0, 27 do
		local a = k / 28 * TAU
		local p = ring + Vector3.new(math.cos(a) * 50, 0, math.sin(a) * 50)
		put("SNOW_05_PathStraight", Vector3.new(p.X, y - 0.95, p.Z), -a, nil, "ArenaRing", 3)
	end
	for k = 0, 7 do
		local a = k / 8 * TAU + 0.2
		local p = ring + Vector3.new(math.cos(a) * 64, 0, math.sin(a) * 62)
		if onTop(p.X, p.Z, y) and not GridConfig.nearAscentPath(p, 4) then
			glow(put("PROP_10_LanternPost", Vector3.new(p.X, y, p.Z), -a + math.pi / 2, 10, "ArenaLantern"), LANTERN, 18, 1.2)
		end
	end
	-- crystals on the diagonals, groves and rocks along the far and west sides
	for k, a in ipairs({ 0.8, 2.35, 3.9, 5.5 }) do
		local p = ring + Vector3.new(math.cos(a) * 78, 0, math.sin(a) * 70)
		if onTop(p.X, p.Z, y) and onTop(p.X + 4, p.Z - 3, y) and not GridConfig.nearAscentPath(p, 8) then
			local c = put("SM_Ice_Crystal", Vector3.new(p.X, y - 0.4, p.Z), a, 14, "ArenaCrystal")
			put("SM_Ice_Crystal", Vector3.new(p.X + 4, y - 0.4, p.Z - 3), a + 1, 8, "ArenaCrystal")
			put("FROST_03_ClusterLarge", Vector3.new(p.X - 3, y, p.Z + 3), a, 4, "ArenaFrost")
			if k % 2 == 1 then glow(c, CYAN, 16, 0.9) end
		end
	end
	for _, a in ipairs({ 2.6, 3.1, 3.7, 4.3, 4.9 }) do
		local p = Vector3.new(o.X + math.cos(a) * area.size.X * 0.4, 0, o.Z + math.sin(a) * area.size.Y * 0.4)
		if onTop(p.X, p.Z, y) then grove(p, y, a > 4) end
	end
	-- tall banner poles either side of the way in
	local Ascent = require(script.Parent.Ascent)
	local cf = Ascent.landmarks["Frosty's Den"]
	if cf then
		for _, s in ipairs({ -1, 1 }) do
			local p = cf.Position + cf.LookVector * 66 + cf.RightVector * s * 34
			part(CFrame.new(p + Vector3.new(0, 14, 0)), Vector3.new(1.6, 28, 1.6), WOOD_DARK, "BannerPole")
			part(CFrame.new(p + Vector3.new(0, 28.6, 0)), Vector3.new(2.6, 1.2, 2.6), GOLD, "BannerPoleCap")
			banner(CFrame.lookAt(p + Vector3.new(0, 26, 0), p + Vector3.new(0, 26, 0) - cf.LookVector) * CFrame.new(0, 0, -1.2), 7, 16)
		end
	end
	snowPatch(Vector3.new(o.X - 60, y, o.Z - 50), 22)
	snowPatch(Vector3.new(o.X + 50, y, o.Z - 60), 18)
end

-- Frosty himself: the stand-in snowman gets a face, buttons, a purple scarf
-- and a proper top hat. Its collision stays as the Ascent recipe made it.
local function frostyDress()
	local f = map.Ascent:FindFirstChild("Frosty_Standin")
	if not f then return end
	local head, chest, body = f:FindFirstChild("Head") :: BasePart?, f:FindFirstChild("Chest") :: BasePart?, f:FindFirstChild("Body") :: BasePart?
	local nose, brim, top = f:FindFirstChild("Nose") :: BasePart?, f:FindFirstChild("HatBrim") :: BasePart?, f:FindFirstChild("HatTop") :: BasePart?
	if not (head and chest and body) then return end
	local fwd = f:GetPivot().LookVector
	local function onto(ball: BasePart, ry: number, rx: number, out: number): CFrame
		local r = ball.Size.X / 2
		local c = ball.Position
		local dir = (fwd * math.cos(rx) + f:GetPivot().RightVector * math.sin(rx)) * math.cos(ry) + Vector3.new(0, math.sin(ry), 0)
		local p = c + dir.Unit * (r + out)
		return CFrame.lookAt(p, p + dir.Unit)
	end
	local COAL = Color3.fromRGB(46, 40, 58)
	for _, b in ipairs({ head, chest, body }) do
		b.Color = SNOW
		b.Material = Enum.Material.SmoothPlastic
	end
	-- a soft shade stroke on each ball's underside, one step darker
	for _, b in ipairs({ chest, body }) do
		part(CFrame.new(b.Position - Vector3.new(0, b.Size.Y * 0.08, 0)), b.Size * 0.97, SNOW_SHADE, "FrostyShade", Enum.PartType.Ball)
	end
	local hr = head.Size.X / 2
	for _, sx in ipairs({ -1, 1 }) do
		part(onto(head, 0.22, sx * 0.36, -0.6), Vector3.new(hr * 0.32, hr * 0.38, hr * 0.2), COAL, "FrostyEye", Enum.PartType.Ball)
		part(onto(head, 0.3, sx * 0.36, 0.2) * CFrame.new(sx * hr * 0.05, hr * 0.06, 0), Vector3.new(hr * 0.1, hr * 0.1, hr * 0.06), Color3.fromRGB(255, 255, 255), "FrostyEyeShine", Enum.PartType.Ball, true)
		part(onto(head, 0.36, sx * 0.4, 0.15) * CFrame.Angles(0, 0, sx * 0.2), Vector3.new(hr * 0.42, hr * 0.08, hr * 0.12), COAL, "FrostyBrow")
		part(onto(head, -0.12, sx * 0.62, -0.5), Vector3.new(hr * 0.3, hr * 0.22, hr * 0.12), Color3.fromRGB(255, 176, 196), "FrostyCheek", Enum.PartType.Ball)
	end
	for k = -3, 3 do
		part(onto(head, -0.42 + math.abs(k) * 0.045, k * 0.12, -0.3), Vector3.new(hr * 0.14, hr * 0.14, hr * 0.14), COAL, "FrostySmile", Enum.PartType.Ball)
	end
	if nose then
		nose.Color = Color3.fromRGB(255, 140, 48)
		nose.Material = Enum.Material.SmoothPlastic
		nose.Shape = Enum.PartType.Ball
		nose.Size = Vector3.new(hr * 0.36, hr * 0.36, hr * 0.9)
		nose.CFrame = onto(head, 0, 0, hr * 0.3)
		part(nose.CFrame * CFrame.new(0, 0, -hr * 0.3), Vector3.new(hr * 0.2, hr * 0.2, hr * 0.5), Color3.fromRGB(255, 168, 80), "FrostyNoseTip", Enum.PartType.Ball)
	end
	for k = -1, 1 do
		part(onto(chest, k * 0.32, 0, -0.4), Vector3.new(2.6, 2.6, 1.4), COAL, "FrostyButton", Enum.PartType.Ball)
	end
	-- the scarf: a ring between head and chest, two tails down the front
	local neck = (head.Position + chest.Position) / 2 + Vector3.new(0, -1, 0)
	local ringR = chest.Size.X * 0.36
	for k = 0, 13 do
		local a = k / 14 * TAU
		local p = neck + (fwd * math.cos(a) + f:GetPivot().RightVector * math.sin(a)) * ringR
		part(CFrame.lookAt(p, neck) * CFrame.Angles(0, 0, 0), Vector3.new(ringR * 0.5, 5.2, 3.2), if k % 2 == 0 then PLUM else Color3.fromRGB(124, 80, 172), "FrostyScarf")
	end
	local right = f:GetPivot().RightVector
	for _, sx in ipairs({ 0.45 }) do
		local p0 = neck + fwd * (ringR + 0.6) + right * ringR * sx
		local tail = CFrame.lookAt(p0, p0 + fwd) * CFrame.new(0, -6, -1.2) * CFrame.Angles(math.rad(14), 0, math.rad(4))
		part(tail, Vector3.new(6, 13, 1.6), PLUM, "FrostyScarfTail")
		part(tail * CFrame.new(0, -5.2, -0.2), Vector3.new(5.1, 1.2, 1.7), GOLD, "FrostyScarfStripe")
		part(tail * CFrame.new(0, -2.8, -0.2), Vector3.new(5.1, 1.2, 1.7), Color3.fromRGB(150, 110, 210), "FrostyScarfStripe")
	end
	-- the hat: dark plum felt, a purple band, a sprig of holly and a crystal
	if brim and top then
		for _, p in ipairs({ brim, top }) do
			p.Color = Color3.fromRGB(58, 46, 78)
			p.Material = Enum.Material.SmoothPlastic
		end
		top.Size = Vector3.new(top.Size.X * 0.92, top.Size.Y * 1.5, top.Size.Z * 0.92)
		top.Shape = Enum.PartType.Cylinder
		top.CFrame = CFrame.new(brim.Position + Vector3.new(0, brim.Size.Y / 2 + top.Size.Y / 2 - 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		top.Size = Vector3.new(top.Size.Y, top.Size.X, top.Size.X)
		brim.Shape = Enum.PartType.Cylinder
		brim.Size = Vector3.new(brim.Size.Y, brim.Size.X * 1.15, brim.Size.X * 1.15)
		brim.CFrame = CFrame.new(brim.Position) * CFrame.Angles(0, 0, math.pi / 2)
		part(CFrame.new(brim.Position + Vector3.new(0, brim.Size.X / 2 + 1.6, 0)) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(3.2, top.Size.Y + 0.3, top.Size.Z + 0.3), PLUM, "FrostyHatBand", Enum.PartType.Cylinder)
		part(CFrame.new(brim.Position + Vector3.new(0, top.Size.X + 0.8, 0)) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(1.4, top.Size.Y + 0.4, top.Size.Z + 0.4), SNOW, "FrostyHatSnow", Enum.PartType.Cylinder)
		local side = brim.Position + Vector3.new(0, brim.Size.X / 2 + 1.6, 0) + (fwd * 0.7 + right * 0.7).Unit * (top.Size.Y / 2 + 0.4)
		local c = put("SM_Ice_Crystal", side - Vector3.new(0, 1.5, 0), 0, 5, "FrostyHatCrystal")
		glow(c, CYAN, 14, 0.8)
	end
	-- he stands on a low drift, his arms are twigs with mittens
	for _, a in ipairs(f:GetChildren()) do
		if a.Name == "Arm" and a:IsA("BasePart") then
			a.Color = Color3.fromRGB(112, 76, 54)
			local tip = a.CFrame * CFrame.new(a.Size.X / 2 * (if (a.Position - body.Position):Dot(right) > 0 then 1 else -1), 0, 0)
			part(CFrame.new(tip.Position), Vector3.new(4.2, 4.2, 4.2), PLUM, "FrostyMitten", Enum.PartType.Ball)
		end
	end
	put("SNOW_12_SnowbankLarge", body.Position - Vector3.new(0, body.Size.Y / 2 + 1.5, 0), 0, 7, "FrostyDrift")
end

local function lakeGate()
	local gate = map:FindFirstChild("ZoneGates") and map.ZoneGates:FindFirstChild("Gate_FrozenLake")
	local barrier = gate and gate:FindFirstChild("Barrier", true) :: BasePart?
	if not barrier then return end
	local dir = barrier.CFrame.LookVector
	local base = barrier.Position - Vector3.new(0, barrier.Size.Y / 2, 0)
	local SCALE = 11
	local s = sizeOf("HERO_04_LargeIceArch", 6.078 * SCALE)
	local at = base - dir * (s.Z / 2 + 0.8)
	put("HERO_04_LargeIceArch", at, math.atan2(dir.X, dir.Z), nil, "LakeGateArch", SCALE)
	for _, n in ipairs({ "GatePost", "GateLintel" }) do
		for _, d in ipairs(gate:GetDescendants()) do
			if d.Name == n and d:IsA("BasePart") then d.Transparency = 1 end
		end
	end
	local boardCF = CFrame.lookAt(base + Vector3.new(0, s.Y + 6, 0) - dir * (s.Z + 1), base + Vector3.new(0, s.Y + 6, 0) - dir * (s.Z + 3))
	local board = part(boardCF, Vector3.new(34, 8.5, 1.4), Color3.fromRGB(86, 58, 46), "LakeGateBoard")
	textBoard(board, "Frozen Lake", "THE PATH UP THE MOUNTAIN")
	part(boardCF * CFrame.new(0, 0, 0.2), Vector3.new(35.6, 10, 1), GOLD, "LakeGateFrame")
	-- the gate's stone wings become snowy rock spurs; the wings stay as the wall
	for _, w in ipairs(map.Ascent:GetChildren()) do
		if w.Name == "GateWing" and w:IsA("BasePart") and (w.Position - barrier.Position).Magnitude < 60 then
			-- one tall boulder per wing, no wider than the wing, its inner face
			-- flush with the wing's inner end so the gateway stays open
			local h = w.Size.Y + 2
			local long = if w.Size.X > w.Size.Z then w.CFrame.RightVector else w.CFrame.LookVector
			local len = math.max(w.Size.X, w.Size.Z)
			local outward = if long:Dot(w.Position - barrier.Position) > 0 then long else -long
			local sz = sizeOf("ROCK_04_TallBoulder", h)
			local p = w.Position + outward * math.max(0, (sz.X - len) / 2 + 2)
			put("ROCK_04_TallBoulder", Vector3.new(p.X, w.Position.Y - w.Size.Y / 2 - 2, p.Z), math.atan2(dir.X, dir.Z) + math.pi, h, "GateSpur")
			local footH = w.Position.Y - w.Size.Y / 2 - BASE + 2
			put("ROCK_11_CliffMedium", Vector3.new(p.X, BASE, p.Z) + outward * 4, math.atan2(outward.X, outward.Z), footH, "GateSpurFoot")
			local c = p + outward * (sz.X * 0.35) - dir * (sz.Z * 0.5)
			if onTop(c.X, c.Z, base.Y) then
				glow(put("SM_Ice_Crystal", Vector3.new(c.X, base.Y - 0.5, c.Z), rng:NextNumber() * TAU, 14, "GateCrystal"), CYAN, 16, 0.9)
			end
			w.Transparency = 1
		end
	end
	for _, sd in ipairs({ -1, 1 }) do
		local p = base - dir * 6 + barrier.CFrame.RightVector * sd * 24
		if onTop(p.X, p.Z, base.Y) then glow(put("PROP_10_LanternPost", p, math.atan2(-dir.X, -dir.Z), 10, "GateLantern"), LANTERN, 16, 1.2) end
	end
end

---------------------------------------------------------------------------
-- Frozen Lake and the Glacier Golem
---------------------------------------------------------------------------
local ICE_BLUE = Color3.fromRGB(176, 214, 246)
local DEEP_BLUE = Color3.fromRGB(58, 84, 170)
local VIOLET = Color3.fromRGB(186, 146, 255)

local function markersOf(zone: string): { Vector3 }
	local list = {}
	local f = map:FindFirstChild("IceSpawnPoints") and map.IceSpawnPoints:FindFirstChild(zone)
	if f then
		for _, m in ipairs(f:GetChildren()) do
			if m:IsA("BasePart") then table.insert(list, m.Position) end
		end
	end
	return list
end

local function recolour(m: Instance?, from: { string }?, to: Color3)
	if not m then return end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 0.5 then d.Color = to end
	end
end

-- a glowing rune: a few short neon strokes in a small panel, all numbers
local RUNES = {
	{ { 0, 0, 0 }, { 0, 1.5, 0.9 }, { 0, -1.5, -0.9 } },
	{ { 0, 0, 1.57 }, { -1, 0, 0 }, { 1, 0, 0 } },
	{ { 0, 0.8, 0.6 }, { 0, -0.8, -0.6 }, { 0, 0, 1.57 } },
	{ { -0.8, 0, 0.3 }, { 0.8, 0, -0.3 }, { 0, 1.6, 1.57 } },
}
local function rune(cf: CFrame, size: number, k: number)
	for _, st in ipairs(RUNES[(k % #RUNES) + 1]) do
		part(cf * CFrame.new(st[1] * size * 0.5, st[2] * size * 0.5, 0) * CFrame.Angles(0, 0, st[3]), Vector3.new(size * 0.16, size * 1.2, 0.3), CYAN, "Rune", nil, true)
	end
end

local function fallsFor(names: { string })
	local folder = map.Ascent:FindFirstChild("MountainGraybox")
	if not folder then return {} end
	local spots = {}
	for _, n in ipairs(names) do
		local f = folder:FindFirstChild(n)
		if f and f:IsA("BasePart") then
			-- the fall faces away from the terrace it spills from
			local areaName = if n == "Fall3" then "GolemArena" else "FrozenLake"
			local o = GridConfig.area(areaName).origin
			local d = Vector3.new(f.Position.X - o.X, 0, f.Position.Z - o.Z)
			local nrm = if math.abs(d.X) > math.abs(d.Z) then Vector3.new(math.sign(d.X), 0, 0) else Vector3.new(0, 0, math.sign(d.Z))
			local top = f.Position.Y + f.Size.Y / 2
			local h = top - BASE + 3
			local depth = sizeOf("HERO_02_FrozenWaterfall", h).Z
			local at = f.Position + nrm * (depth / 2 - 6)
			put("HERO_02_FrozenWaterfall", Vector3.new(at.X, BASE, at.Z), math.atan2(nrm.X, nrm.Z), h, "TerraceFall")
			put("ICE_02_PondMedium", Vector3.new(at.X, GridConfig.GROUND_Y + 0.5, at.Z) + nrm * (depth / 2 + 10), math.atan2(nrm.X, nrm.Z), nil, "FallPool", 4)
			-- pines frame it
			for _, sx in ipairs({ -1, 1 }) do
				local p = at + Vector3.new(nrm.Z, 0, -nrm.X) * sx * (h * 0.42) + nrm * (depth / 2 + 4)
				local gy = ground(p.X, p.Z, BASE + 6)
				if gy and gy < BASE + 10 then
					require(script.Parent.Dressing).place(layer, "SM_Pine_Snowy_Large", Vector3.new(p.X, gy - 0.4, p.Z), sx, rng:NextNumber(34, 46), "Pine")
				end
			end
			f.Transparency = 1
			table.insert(spots, f.Position)
		end
	end
	return spots
end

local function lakeSheet()
	local g = map.Ascent:FindFirstChild("LakeGraybox")
	local sheet = g and g:FindFirstChild("LakeIce") :: BasePart?
	if not sheet then return end
	local y = GridConfig.surface("FrozenLake")
	local ry, rz = sheet.Size.Y / 2, sheet.Size.Z / 2
	local function e(p: Vector3): number
		local o = sheet.CFrame:PointToObjectSpace(Vector3.new(p.X, sheet.Position.Y, p.Z))
		return (o.Y / ry) ^ 2 + (o.Z / rz) ^ 2
	end
	sheet.Color = Color3.fromRGB(111, 159, 208)
	sheet.Material = Enum.Material.SmoothPlastic
	for _, c in ipairs(g:GetChildren()) do
		if c.Name == "Crack" and c:IsA("BasePart") then c.Transparency = 1 end
	end
	-- tiles: mostly deep lake ice with cracked and frosted ones among them
	local TILES = { "ICE_03_LakeTile", "ICE_03_LakeTile", "ICE_06_CrackedIceTile", "ICE_03_LakeTile", "ICE_07_HeavyCrackedIceTile", "ICE_05_FrostedIceTile", "ICE_06_CrackedIceTile" }
	local c = sheet.Position
	local step = 15.8
	local k = 0
	for gx = -6, 6 do
		for gz = -6, 6 do
			local p = Vector3.new(c.X + gx * step, 0, c.Z + gz * step)
			if e(p) < 0.84 then
				k += 1
				local nm = TILES[(k * 5 + gx * 3 + gz) % #TILES + 1]
				put(nm, Vector3.new(p.X, y - 0.98, p.Z), (k % 4) * math.pi / 2, nil, "LakeTile", 4)
			end
		end
		task.wait()
	end
	-- the shore: ice edges, frost and drifts round the rim
	local n = 30
	for i = 0, n - 1 do
		local t = i / n * TAU
		local w = sheet.CFrame:PointToWorldSpace(Vector3.new(0, math.cos(t) * ry * 0.97, math.sin(t) * rz * 0.97))
		local w2 = sheet.CFrame:PointToWorldSpace(Vector3.new(0, math.cos(t) * ry * 1.2, math.sin(t) * rz * 1.2))
		local out = Vector3.new(w2.X - w.X, 0, w2.Z - w.Z).Unit
		local f = math.atan2(out.X, out.Z)
		put("ICE_11_IceShoreline", Vector3.new(w.X, y - 0.5, w.Z), f, nil, "Shoreline", 4)
		if i % 3 == 0 then
			local q = w + out * 9
			if onTop(q.X, q.Z, y) then put("SNOW_14_WindSweptDrift", Vector3.new(q.X, y - 0.3, q.Z), f + math.pi / 2, 2.4, "ShoreDrift") end
		elseif i % 3 == 1 then
			local q = w + out * 5
			put("FROST_05_FrozenEdgeDetail", Vector3.new(q.X, y - 0.1, q.Z), f, 2, "ShoreFrost")
		end
	end
	Meadow.lakeSheet = sheet
	Meadow.lakeE = e
end

local function lakeIslands()
	local g = map.Ascent:FindFirstChild("LakeGraybox")
	if not g then return end
	local y = GridConfig.surface("FrozenLake")
	local Dressing = require(script.Parent.Dressing)
	local sheet = Meadow.lakeSheet
	for i, isl in ipairs(g:GetChildren()) do
		if not (isl.Name:match("^Island") and isl:IsA("BasePart")) then continue end
		local r = isl.Size.Y / 2
		local top = isl.Position.Y + isl.Size.X / 2
		isl.Color = SNOW
		isl.Material = Enum.Material.SmoothPlastic
		snowPatch(Vector3.new(isl.Position.X, top, isl.Position.Z), r * 0.9)
		-- a ring of shore ice and stones round each island
		for k = 0, 7 do
			local a = k / 8 * TAU
			local p = isl.Position + Vector3.new(math.cos(a), 0, math.sin(a)) * (r + 0.5)
			put(if k % 2 == 0 then "ROCK_07_ClusterSmall" else "ICE_12_BrokenIceCluster", Vector3.new(p.X, y - 0.3, p.Z), a, if k % 2 == 0 then 2.2 else 1.4, "IslandEdge")
		end
		if r >= 14 then
			Dressing.place(layer, "SM_Pine_Snowy_Large", Vector3.new(isl.Position.X - 3, top - 0.3, isl.Position.Z + 2), 0.4, 38, "IslandPine")
			Dressing.place(layer, "SM_Pine_Snowy_Medium", Vector3.new(isl.Position.X + 7, top - 0.3, isl.Position.Z - 5), 1.4, 22, "IslandPine")
			put("ROCK_08_ClusterLarge", Vector3.new(isl.Position.X - 8, top - 0.3, isl.Position.Z - 7), 2, 6, "IslandRock")
			local l = Vector3.new(isl.Position.X + 9, top, isl.Position.Z + 6)
			glow(put("PROP_10_LanternPost", l, 0, 9, "IslandLantern"), LANTERN, 18, 1.3)
			flowerPatch(Vector3.new(isl.Position.X + 2, 0, isl.Position.Z + 8), top, 5, 3)
		elseif r >= 9 then
			local c = put("SM_Ice_Crystal", Vector3.new(isl.Position.X, top - 0.5, isl.Position.Z), i, 16, "IslandCrystal")
			put("SM_Ice_Crystal", Vector3.new(isl.Position.X + 4, top - 0.5, isl.Position.Z - 3), i + 1, 9, "IslandCrystal")
			local v = put("SM_Ice_Crystal", Vector3.new(isl.Position.X - 4, top - 0.5, isl.Position.Z + 3), i + 2, 7, "IslandCrystal")
			recolour(v, nil, VIOLET)
			put("FROST_03_ClusterLarge", Vector3.new(isl.Position.X - 2, top, isl.Position.Z - 4), i, 4, "IslandFrost")
			glow(c, CYAN, 22, 1.1)
		else
			put("ROCK_06_FrostedBoulder", Vector3.new(isl.Position.X, top - 0.4, isl.Position.Z), i, 7, "IslandRock")
			put("FROST_02_ClusterMedium", Vector3.new(isl.Position.X + 3, top, isl.Position.Z + 2), i, 2.4, "IslandFrost")
			put("Grass_Common_Tall", Vector3.new(isl.Position.X - 3, top, isl.Position.Z + 2), i, 3, "Flora")
		end
		-- a footbridge to the nearest shore when it is short enough
		if sheet then
			local o = sheet.Position
			local dir = Vector3.new(isl.Position.X - o.X, 0, isl.Position.Z - o.Z)
			if dir.Magnitude > 1 then
				dir = dir.Unit
				local edge = isl.Position
				while Meadow.lakeE(edge) < 1 do edge += dir * 2 end
				local gap = (edge - isl.Position).Magnitude - r
				if gap > 6 and gap < 42 then
					local mid = isl.Position + dir * (r + gap / 2)
					local len = gap + 8
					put("PROP_06_WoodFootbridgeSnowy", Vector3.new(mid.X, y - 0.4, mid.Z), math.atan2(dir.X, dir.Z) + math.pi / 2, nil, "IslandBridge", len / 7.4)
					local endp = isl.Position + dir * (r + gap + 3)
					if onTop(endp.X, endp.Z, y) then
						glow(put("PROP_10_LanternPost", Vector3.new(endp.X, y, endp.Z) + Vector3.new(-dir.Z, 0, dir.X) * 6, 0, 9, "BridgeLantern"), LANTERN, 16, 1.2)
					end
				end
			end
		end
	end
end

local function lakeDock()
	local g = map.Ascent:FindFirstChild("LakeGraybox")
	local dock = g and g:FindFirstChild("Dock") :: BasePart?
	if not dock then return end
	local y = GridConfig.surface("FrozenLake")
	dock.Color = WOOD
	local long = if dock.Size.X > dock.Size.Z then dock.CFrame.RightVector else dock.CFrame.LookVector
	local len = math.max(dock.Size.X, dock.Size.Z)
	local wid = math.min(dock.Size.X, dock.Size.Z)
	local o = Meadow.lakeSheet and Meadow.lakeSheet.Position or dock.Position
	local toLake = if long:Dot(o - dock.Position) > 0 then long else -long
	local across = Vector3.new(-toLake.Z, 0, toLake.X)
	-- planks across the deck, posts at the corners, a lantern at the end
	for k = 0, math.floor(len / 2) - 1 do
		local p = dock.Position - toLake * (len / 2 - 1 - k * 2) + Vector3.new(0, dock.Size.Y / 2 + 0.12, 0)
		part(CFrame.lookAt(p, p + toLake), Vector3.new(wid + 0.4, 0.25, 1.7), if k % 2 == 0 then WOOD else Color3.fromRGB(136, 94, 66), "DockPlank")
	end
	for _, e in ipairs({ -1, 1 }) do
		for _, sx in ipairs({ -1, 1 }) do
			local p = dock.Position + toLake * e * (len / 2 - 0.6) + across * sx * (wid / 2 + 0.3)
			part(CFrame.new(p + Vector3.new(0, 1, 0)), Vector3.new(0.9, 4, 0.9), WOOD_DARK, "DockPost")
			part(CFrame.new(p + Vector3.new(0, 3.1, 0)), Vector3.new(1.1, 0.5, 1.1), SNOW, "DockPostSnow")
		end
	end
	local tip = dock.Position + toLake * (len / 2 - 1) + across * (wid / 2 - 1)
	glow(put("SM_Lamp_Post", Vector3.new(tip.X, dock.Position.Y + dock.Size.Y / 2, tip.Z), 0, 8, "DockLamp"), LANTERN, 18, 1.4)
	put("SM_Sled", Vector3.new(dock.Position.X, dock.Position.Y + dock.Size.Y / 2, dock.Position.Z) - across * 1.5, math.atan2(toLake.X, toLake.Z), 1.4, "DockSled")
	-- a little shelter and campfire on the shore behind it
	local shore = dock.Position - toLake * (len / 2 + 16) + across * 10
	if onTop(shore.X, shore.Z, y) then
		put("PROP_12_WoodShelterSnowy", Vector3.new(shore.X, y, shore.Z), math.atan2(toLake.X, toLake.Z), 9, "Shelter")
		local fire = shore + toLake * 10 - across * 4
		local f = put("PROP_09_CampfireRingSnowy", Vector3.new(fire.X, y, fire.Z), 0, 1.2, "Campfire")
		glow(f, Color3.fromRGB(255, 160, 80), 20, 1.6)
		put("PROP_11_FirewoodStackSnowy", Vector3.new(shore.X, y, shore.Z) + across * 8, 1, 2.6, "Firewood")
		put("PROP_08_WinterBench", Vector3.new(fire.X, y, fire.Z) + across * 6, math.atan2(-across.X, -across.Z), 2.6, "Bench")
	end
end

-- the lake's shore band: groves, crystals and lanterns where the ice is not
local function lakeShore()
	local area = GridConfig.area("FrozenLake")
	local y = GridConfig.surface("FrozenLake")
	local hx, hz = area.size.X / 2, area.size.Y / 2
	local k = 0
	for deg = 0, 350, 18 do
		k += 1
		local a = math.rad(deg)
		local at = Vector3.new(area.origin.X + math.cos(a) * hx * 0.86, 0, area.origin.Z + math.sin(a) * hz * 0.86)
		if Meadow.lakeE and Meadow.lakeE(at) < 1.25 then continue end
		if k % 3 == 0 then grove(at, y, k % 6 == 0) else vignette(at, y, true) end
	end
	-- crystal clusters, cyan with a few violet, and lanterns round the shore
	for i = 0, 9 do
		local a = i / 10 * TAU + 0.3
		local at = Vector3.new(area.origin.X + math.cos(a) * hx * 0.78, 0, area.origin.Z + math.sin(a) * hz * 0.78)
		okY = y
		if okSpot(at, 6) and not GridConfig.nearAscentPath(at, 8) and (not Meadow.lakeE or Meadow.lakeE(at) > 1.15) then
			local c = put("SM_Ice_Crystal", Vector3.new(at.X, y - 0.4, at.Z), a, rng:NextNumber(9, 14), "ShoreCrystal")
			local v = put("SM_Ice_Crystal", Vector3.new(at.X + 3, y - 0.4, at.Z - 2), a + 1, rng:NextNumber(5, 7), "ShoreCrystal")
			if i % 3 == 0 then recolour(c, nil, VIOLET) end
			if i % 2 == 0 then glow(c, if i % 3 == 0 then VIOLET else CYAN, 16, 0.9) end
			put("FROST_02_ClusterMedium", Vector3.new(at.X - 3, y, at.Z + 2), a, 2, "ShoreFrost")
		end
		local l = Vector3.new(area.origin.X + math.cos(a + 0.3) * hx * 0.93, 0, area.origin.Z + math.sin(a + 0.3) * hz * 0.93)
		if i % 2 == 1 and onTop(l.X, l.Z, y) and not GridConfig.nearAscentPath(l, 6) then
			glow(put("PROP_10_LanternPost", Vector3.new(l.X, y, l.Z), a, 10, "ShoreLantern"), LANTERN, 18, 1.3)
		end
	end
end

local function golemEntrance()
	local Ascent = require(script.Parent.Ascent)
	local cf = Ascent.landmarks["Glacier Golem"]
	if not cf then return end
	local old = map.Ascent:FindFirstChild("GlacierGolem")
	if old then old:Destroy() end
	local look, side = cf.LookVector, cf.RightVector
	local y = cf.Position.Y
	local facing = math.atan2(look.X, look.Z)
	local toLake = math.atan2(-look.X, -look.Z)
	local H = 128                                  -- opening about 70 wide, 90 tall
	local g = sizeOf("gate", H)
	local centre = cf.Position + look * (g.Z / 2 + 1)
	local stone = put("gate", Vector3.new(centre.X, y - 0.4, centre.Z), facing, H, "GolemGate")
	recolour(stone, nil, ICE_BLUE)
	for _, sx in ipairs({ -1, 1 }) do
		local leg = Instance.new("Part")
		leg.Name = "ArchCollision"
		leg.Anchored = true
		leg.Transparency = 1
		leg.CanQuery = false
		leg.CanTouch = false
		leg.Size = Vector3.new(g.X * 0.22, H, g.Z)
		leg.CFrame = CFrame.lookAt(centre, centre + look) * CFrame.new(sx * g.X * 0.39, y - centre.Y + H / 2, 0)
		leg.Parent = layer
	end
	local front = centre - look * (g.Z / 2 + 0.4)
	-- the fortress: crystal spires at both pillars, icy cliffs beyond them
	for _, sx in ipairs({ -1, 1 }) do
		local t = centre + side * sx * (g.X / 2 + 8) - look * 4
		if not onTop(t.X, t.Z, y) then
			for k, off in ipairs({ Vector3.zero, side * sx * 22 + look * 14, -look * 18 }) do
				local q = t + off
				local gy = ground(q.X, q.Z, y - 30) or BASE
				gy = math.min(gy, BASE + 4)
				local nm = if k == 1 then "ROCK_15_IcyCliffFormation" else "ROCK_12_CliffLarge"
				put(nm, Vector3.new(q.X, gy - 2, q.Z), toLake + sx * (0.3 + k * 0.4), y - gy + 3, "GolemButtress")
			end
		end
		local c1 = put("SM_Ice_Crystal", Vector3.new(t.X, y - 1, t.Z), sx, 96, "GolemSpire")
		if c1 then c1:PivotTo(c1:GetPivot() * CFrame.Angles(0, 0, math.rad(-sx * 6))) end
		local t2 = t + side * sx * 16 + look * 10
		local c2 = put("SM_Ice_Crystal", Vector3.new(t2.X, y - 1, t2.Z), sx * 2, 62, "GolemSpire")
		if c2 then c2:PivotTo(c2:GetPivot() * CFrame.Angles(math.rad(5), 0, math.rad(-sx * 12))) end
		local t3 = t + side * sx * 6 - look * 12
		local c3 = put("SM_Ice_Crystal", Vector3.new(t3.X, y - 1, t3.Z), sx * 3, 40, "GolemSpire")
		recolour(c3, nil, VIOLET)
		glow(c1, CYAN, 40, 1.4)
		glow(c3, VIOLET, 24, 1)
		local h1 = H * 0.8
		local p1 = centre + side * sx * (g.X / 2 + sizeOf("ROCK_15_IcyCliffFormation", h1).X * 0.62) + look * 12
		local gy = ground(p1.X, p1.Z, y) or y
		put("ROCK_15_IcyCliffFormation", Vector3.new(p1.X, math.min(gy, y) - 2, p1.Z), toLake + sx * 0.25, h1 + math.max(0, y - gy), "GolemShoulder")
	end
	-- snow on the crown, icicles beneath it
	for k = -3, 3 do
		local a = k / 3 * 1.1
		local p = centre + side * (math.sin(a) * g.X * 0.36) + Vector3.new(0, y + H * (0.74 + 0.22 * math.cos(a)) - centre.Y, 0)
		part(CFrame.new(p) * CFrame.Angles(0, facing, -a), Vector3.new(15, 4, g.Z * 0.92), SNOW, "GateSnow", Enum.PartType.Ball)
	end
	for k = -3, 3 do
		for _, e in ipairs({ -1, 1 }) do
			local p = centre + side * (k * 9) + look * (e * g.Z * 0.42) + Vector3.new(0, y + H * 0.7 - centre.Y - math.abs(k) * 2.4, 0)
			put("SM_Icicles", p - Vector3.new(0, 9, 0), facing, 9 - math.abs(k) * 0.8, "GateIcicles")
		end
	end
	-- runes climb both pillars, and stand on stones along the approach
	for _, sx in ipairs({ -1, 1 }) do
		for k = 0, 3 do
			local p = front + side * sx * g.X * 0.39 + Vector3.new(0, y + 12 + k * 13 - front.Y, 0) - look * 0.3
			rune(CFrame.lookAt(p, p - look), 6, k + (sx + 1))
		end
	end
	for k = 1, 3 do
		for _, sx in ipairs({ -1, 1 }) do
			local p = front - look * (k * 15 + 6) + side * sx * 19
			local gy = ground(p.X, p.Z, y)
			if gy and math.abs(gy - y) < 6 then
				put("ROCK_04_TallBoulder", Vector3.new(p.X, gy - 0.5, p.Z), toLake + sx * 0.4, 12, "RuneStone")
				local q = Vector3.new(p.X, gy + 6.5, p.Z) + side * -sx * 3
				rune(CFrame.lookAt(q, q + side * -sx), 3, k + sx)
				glow(put("SM_Lamp_Post", Vector3.new(p.X, gy, p.Z) + side * -sx * 4 - look * 6, 0, 9, "GolemLamp"), CYAN, 16, 1.1)
			end
		end
	end
	-- banners in glacier blue, the name board, a crystal medallion
	for _, sx in ipairs({ -1, 1 }) do
		local b = front + side * sx * g.X * 0.39 + Vector3.new(0, y + H * 0.64 - front.Y, 0)
		banner(CFrame.lookAt(b, b - look) * CFrame.new(0, 0, -0.8), 13, 32, DEEP_BLUE)
	end
	local boardCF = CFrame.lookAt(Vector3.new(front.X, y + H + 12, front.Z), Vector3.new(front.X, y + H + 12, front.Z) - look)
	local board = part(boardCF, Vector3.new(60, 14, 2), Color3.fromRGB(52, 66, 120), "GolemBoard")
	textBoard(board, "Glacier Golem", "GUARDIAN OF THE LAKE")
	part(boardCF * CFrame.new(0, 0, 0.3), Vector3.new(62.5, 16.5, 1.4), Color3.fromRGB(150, 220, 255), "GolemBoardFrame")
	part(boardCF * CFrame.new(0, 8.4, 0), Vector3.new(63, 1.4, 3), SNOW, "GolemBoardSnow")
	local med = CFrame.lookAt(Vector3.new(front.X, y + H * 0.9, front.Z), Vector3.new(front.X, y + H * 0.9, front.Z) - look)
	part(med * CFrame.new(0, 0, 0.6) * CFrame.Angles(0, math.pi / 2, 0), Vector3.new(1.6, 18, 18), DEEP_BLUE, "MedallionRim", Enum.PartType.Cylinder)
	local mc = put("SM_Ice_Crystal", (med * CFrame.new(0, -6, -1.6)).Position, facing, 13, "MedallionCrystal")
	glow(mc, CYAN, 26, 1.3)
	-- crystal lanterns and big crystals inside, warm lanterns at the approach
	local back = centre + look * (g.Z / 2 + 4)
	for _, sx in ipairs({ -1, 1 }) do
		local l = back + side * sx * 30
		glow(put("SM_Lamp_Post", Vector3.new(l.X, y, l.Z), facing, 12, "GolemLamp"), CYAN, 20, 1.2)
		local a = front - look * 3 + side * sx * 16
		local ay = ground(a.X, a.Z, y)
		if ay and math.abs(ay - y) < 4 then glow(put("PROP_10_LanternPost", Vector3.new(a.X, ay, a.Z), facing, 10, "GolemLantern"), LANTERN, 18, 1.3) end
	end
	Meadow.golemBox = { centre = centre, half = g.X / 2 + 44 }
end

-- the stand-in golem becomes glacier ice armoured with crystals
local function golemDress()
	local f = map.Ascent:FindFirstChild("Golem_Standin")
	if not f then return end
	local ICE_DARK = Color3.fromRGB(120, 168, 226)
	for _, p in ipairs(f:GetChildren()) do
		if p:IsA("BasePart") then
			p.Material = Enum.Material.SmoothPlastic
			p.Transparency = 0
			if p.Name == "Torso" or p.Name == "Head" then p.Color = ICE_BLUE
			elseif p.Name == "Arm" or p.Name == "Leg" then p.Color = ICE_DARK
			elseif p.Name == "Eyes" then p.Color = CYAN; p.Material = Enum.Material.Neon
			elseif p.Name == "ShoulderCrystal" then p.Transparency = 1 end
		end
	end
	local torso, head = f:FindFirstChild("Torso") :: BasePart?, f:FindFirstChild("Head") :: BasePart?
	if not (torso and head) then return end
	local up = Vector3.new(0, 1, 0)
	-- snow on the shoulders and head, a crystal crown and shoulder spikes
	part(CFrame.new(head.Position + up * (head.Size.Y / 2 + 0.6)), Vector3.new(head.Size.X + 1, 2.4, head.Size.Z + 1), SNOW, "GolemSnow")
	part(CFrame.new(torso.Position + up * (torso.Size.Y / 2 + 0.6)), Vector3.new(torso.Size.X + 1, 2, torso.Size.Z + 1), SNOW, "GolemSnow")
	local fwd = f:GetPivot().LookVector
	local right = fwd:Cross(up)
	for k = -1, 1 do
		local c = put("SM_Ice_Crystal", head.Position + up * (head.Size.Y / 2) + right * k * 6, k, if k == 0 then 16 else 10, "GolemCrown")
		if c and k ~= 0 then c:PivotTo(c:GetPivot() * CFrame.Angles(0, 0, math.rad(-k * 18))) end
	end
	for _, a in ipairs(f:GetChildren()) do
		if a.Name == "Arm" and a:IsA("BasePart") then
			local top = a.Position + up * (a.Size.Y / 2)
			local c = put("SM_Ice_Crystal", top - up * 2, 0, 22, "GolemSpike")
			local v = put("SM_Ice_Crystal", top - up * 2 + fwd * 4, 1, 14, "GolemSpike")
			recolour(v, nil, VIOLET)
			glow(c, CYAN, 18, 0.9)
			-- boulder fists
			put("ROCK_06_FrostedBoulder", a.Position - up * (a.Size.Y / 2 + 6), 0, 14, "GolemFist")
		end
	end
	-- a brow of dark ice and a jaw line give the face some character
	local face = head.Position + fwd * (head.Size.Z / 2 + 0.2)
	part(CFrame.lookAt(face + up * 3.6, face + up * 3.6 + fwd), Vector3.new(head.Size.X * 0.8, 2, 1), ICE_DARK, "GolemBrow")
	part(CFrame.lookAt(face - up * 4, face - up * 4 + fwd), Vector3.new(head.Size.X * 0.5, 1.2, 0.6), Color3.fromRGB(70, 96, 160), "GolemMouth")
	-- crystals grow from its back
	for k = -1, 1 do
		local p = torso.Position - fwd * (torso.Size.Z / 2) + right * k * 12 + up * 8
		local c = put("SM_Ice_Crystal", p, k, 18 - math.abs(k) * 5, "GolemBack")
		if c then c:PivotTo(c:GetPivot() * CFrame.Angles(math.rad(-35), 0, 0)) end
	end
end

local function golemArena()
	local area = GridConfig.area("GolemArena")
	local y = GridConfig.surface("GolemArena")
	local o = area.origin
	local ring = Vector3.new(o.X - 10, 0, o.Z)
	for k = 0, 31 do
		local a = k / 32 * TAU
		local p = ring + Vector3.new(math.cos(a) * 56, 0, math.sin(a) * 56)
		if onTop(p.X, p.Z, y) and not GridConfig.nearAscentPath(p, 2) then
			put("ICE_05_FrostedIceTile", Vector3.new(p.X, y - 1, p.Z), -a, nil, "ArenaRing", 3)
		end
	end
	for k = 0, 9 do
		local a = k / 10 * TAU + 0.15
		local p = Vector3.new(o.X + math.cos(a) * area.size.X * 0.42, 0, o.Z + math.sin(a) * area.size.Y * 0.42)
		if onTop(p.X, p.Z, y) and not GridConfig.nearAscentPath(p, 10) and not (Meadow.golemBox and (p - Meadow.golemBox.centre).Magnitude < Meadow.golemBox.half - 20) then
			if k % 3 == 0 then
				grove(p, y, false)
			else
				local c = put("SM_Ice_Crystal", Vector3.new(p.X, y - 0.5, p.Z), a, rng:NextNumber(14, 22), "ArenaCrystal")
				local v = put("SM_Ice_Crystal", Vector3.new(p.X + 5, y - 0.5, p.Z - 3), a + 1, rng:NextNumber(7, 10), "ArenaCrystal")
				if k % 2 == 0 then recolour(v, nil, VIOLET) end
				put("ROCK_09_SnowyFormation", Vector3.new(p.X - 6, y - 0.4, p.Z + 4), a, 7, "ArenaRock")
				glow(c, CYAN, 20, 1)
			end
		end
		local l = ring + Vector3.new(math.cos(a + 0.3) * 70, 0, math.sin(a + 0.3) * 70)
		if k % 2 == 0 and onTop(l.X, l.Z, y) and not GridConfig.nearAscentPath(l, 4) then
			glow(put("SM_Lamp_Post", Vector3.new(l.X, y, l.Z), a, 11, "ArenaLamp"), CYAN, 18, 1.1)
		end
	end
	snowPatch(Vector3.new(o.X - 50, y, o.Z + 50), 24)
	snowPatch(Vector3.new(o.X + 40, y, o.Z - 60), 20)
end

-- landings on the climbs stand on rock, not slate posts
local function landings(names: { string })
	for _, n in ipairs(names) do
		local f = map.Ascent:FindFirstChild(n)
		if not f then continue end
		for _, p in ipairs(f:GetChildren()) do
			if p.Name == "LandingPier" and p:IsA("BasePart") then
				local top = p.Position.Y + p.Size.Y / 2
				for k = 0, 2 do
					local a = k / 3 * TAU + 0.4
					local q = p.Position + Vector3.new(math.cos(a), 0, math.sin(a)) * (p.Size.X * 0.32)
					put(if k == 0 then "ROCK_15_IcyCliffFormation" else "ROCK_04_TallBoulder", Vector3.new(q.X, BASE, q.Z), a, top - BASE - 1.5, "LandingRock")
				end
				p.Transparency = 1
			end
		end
	end
end

local function lakeAndGolem()
	local prev = layer
	layer = Instance.new("Folder")
	layer.Name = "LakeArt"
	-- the lake terrace's own ice: kept clear by every group on it
	iceMarkers = {}
	local falls = fallsFor({ "Fall1", "Fall2", "Fall3" })
	local function nearFall(r) for _, f in ipairs(falls) do if Vector3.new(r.p.X - f.X, 0, r.p.Z - f.Z).Magnitude < 22 then return true end end return false end
	golemEntrance()
	local gb = Meadow.golemBox
	cliffRing("FrozenLake", 30, nearFall)
	iceMarkers = markersOf("FrozenLake")
	cliffRing("GolemArena", 34, function(r)
		return nearFall(r) or (gb ~= nil and Vector3.new(r.p.X - gb.centre.X, 0, r.p.Z - gb.centre.Z).Magnitude < gb.half)
	end)
	task.wait()
	lakeSheet()
	lakeIslands()
	lakeDock()
	lakeShore()
	task.wait()
	iceMarkers = {}
	golemArena()
	golemDress()
	ramps({ "LakeRise", "GolemRise" })
	landings({ "LakeRise", "GolemRise" })
	layer.Parent = map
	layer = prev
end

---------------------------------------------------------------------------
-- aurora: soft bands of light over the mountain
---------------------------------------------------------------------------
local function aurora()
	local sky = Instance.new("Folder")
	sky.Name = "Aurora"
	-- two thin curtains low over the far north-west horizon, beyond the wall:
	-- a bright lower hem and a fainter veil above it, no overlap between strips
	local bands = {
		{ r = 1500, a0 = -2.75, a1 = -1.55, y = 300, h = 120, hem = Color3.fromRGB(120, 255, 210), veil = Color3.fromRGB(140, 150, 255) },
		{ r = 1650, a0 = -2.2, a1 = -1.15, y = 360, h = 100, hem = Color3.fromRGB(130, 230, 255), veil = Color3.fromRGB(190, 140, 255) },
	}
	for bi, b in ipairs(bands) do
		local n = 48
		local step = (b.a1 - b.a0) / n
		for k = 0, n - 1 do
			local a = b.a0 + step * (k + 0.5)
			local wave = math.sin(k * 0.22 + bi * 2) * 16
			local p = Vector3.new(math.cos(a) * b.r, b.y + wave, math.sin(a) * b.r)
			local w = b.r * step * 1.02
			local cf = CFrame.lookAt(p, Vector3.new(0, p.Y, 0))
			local fade = math.sin(math.pi * (k + 0.5) / n)        -- ends fade out
			for li, spec in ipairs({ { b.hem, 0.28, 0 }, { b.veil, 1, 0.5 } }) do
				local q = Instance.new("Part")
				q.Name = "AuroraBand"
				q.Anchored = true
				q.CanCollide = false
				q.CanQuery = false
				q.CanTouch = false
				q.CastShadow = false
				q.Material = Enum.Material.Neon
				q.Color = spec[1]
				local h = b.h * spec[2]
				q.Transparency = 1 - (if li == 1 then 0.32 else 0.14) * fade
				q.Size = Vector3.new(w, h, 1)
				q.CFrame = cf * CFrame.new(0, (if li == 1 then h / 2 else b.h * 0.28 + h / 2), 0)
				q.Parent = sky
			end
		end
	end
	sky.Parent = layer
end

-- The background mountains were boxes: each gets a face of big snowy cliffs
-- toward the player, so it reads as rock from every view. The box stays as
-- the collision under the paint.
local function massifs()
	local folder = map.Ascent:FindFirstChild("MountainGraybox")
	if not folder then return end
	local rocks = { "ROCK_12_CliffLarge", "ROCK_15_IcyCliffFormation", "ROCK_11_CliffMedium", "ROCK_13_CliffCorner" }
	local k = 0
	for _, box in ipairs(folder:GetChildren()) do
		if not (box:IsA("BasePart") and box.Name:match("^Massif%d")) then continue end
		local top = box.Position.Y + box.Size.Y / 2
		local base = -6
		local faces = {}
		if box.Size.X < box.Size.Z then
			table.insert(faces, { n = Vector3.new(1, 0, 0), span = box.Size.Z, along = Vector3.new(0, 0, 1), half = box.Size.X / 2 })
			table.insert(faces, { n = Vector3.new(0, 0, 1), span = box.Size.X, along = Vector3.new(1, 0, 0), half = box.Size.Z / 2 })
		else
			table.insert(faces, { n = Vector3.new(0, 0, 1), span = box.Size.X, along = Vector3.new(1, 0, 0), half = box.Size.Z / 2 })
			table.insert(faces, { n = Vector3.new(1, 0, 0), span = box.Size.Z, along = Vector3.new(0, 0, 1), half = box.Size.X / 2 })
		end
		for fi, f in ipairs(faces) do
			local h0 = (top - base) * (if fi == 1 then 1.04 else 0.98)
			local width = sizeOf("ROCK_12_CliffLarge", h0).X
			local count = math.max(1, math.ceil(f.span / (width * 0.62)))
			for c = 0, count - 1 do
				k += 1
				local t = if count == 1 then 0 else (c / (count - 1) - 0.5) * (f.span - width * 0.5)
				local name = rocks[(k % #rocks) + 1]
				local h = h0 * (0.86 + 0.18 * ((k * 7) % 5) / 4)
				local d = sizeOf(name, h).Z
				local at = box.Position + f.along * t + f.n * (f.half + 6 - d / 2)
				put(name, Vector3.new(at.X, base, at.Z), math.atan2(f.n.X, f.n.Z) + ((k % 3) - 1) * 0.12, h, "MassifRock")
			end
		end
		box.Transparency = 1
		for _, s in ipairs(folder:GetChildren()) do
			if s.Name == "MassifSnow" and (s.Position - Vector3.new(box.Position.X, s.Position.Y, box.Position.Z)).Magnitude < 1 then
				s.Transparency = 1
			end
		end
	end
	-- the flank fall west of Frosty's Den becomes a frozen waterfall model
	local fall = folder:FindFirstChild("Fall6")
	if fall and fall:IsA("BasePart") then
		local h = fall.Size.Y + 6
		put("HERO_02_FrozenWaterfall", Vector3.new(fall.Position.X + 4, fall.Position.Y - fall.Size.Y / 2 - 3, fall.Position.Z), math.pi / 2, h, "FlankFall")
		fall.Transparency = 1
	end
end

-- The bergs that wall the world's edge were boxes. Beyond the meadow and the
-- mountain they become icy rock formations facing the island; the boxes stay
-- underneath as the wall.
local function bergs()
	local world = map:FindFirstChild("World")
	if not world then return end
	local kinds = { "ROCK_15_IcyCliffFormation", "ROCK_13_CliffCorner", "ROCK_12_CliffLarge", "ROCK_15_IcyCliffFormation", "ROCK_11_CliffMedium" }
	local k = 0
	for _, b in ipairs(world:GetChildren()) do
		if b:IsA("BasePart") and b.Name:match("^Berg") and b.Position.X < -250 then
			k += 1
			local inward = Vector3.new(-b.Position.X, 0, -b.Position.Z).Unit
			local h = b.Size.Y * 1.06
			local name = kinds[(k % #kinds) + 1]
			local base = b.Position.Y - b.Size.Y / 2
			put(name, Vector3.new(b.Position.X, base, b.Position.Z), math.atan2(inward.X, inward.Z) + ((k % 3) - 1) * 0.2, h, "BergRock")
			b.Transparency = 1
		end
	end
end

-- Night, but a friendly one: moonlit lavender with warm lantern light, not
-- blue-black. Applied after HubPolish so this pass decides the mood.
local function night()
	local L = game:GetService("Lighting")
	L.Ambient = Color3.fromRGB(132, 124, 168)
	L.OutdoorAmbient = Color3.fromRGB(150, 144, 190)
	L.ColorShift_Top = Color3.fromRGB(236, 222, 240)
	L.Brightness = 2.2
	L.ExposureCompensation = 0.2
	local atm = L:FindFirstChildOfClass("Atmosphere")
	if atm then
		atm.Color = Color3.fromRGB(176, 166, 222)
		atm.Decay = Color3.fromRGB(118, 98, 176)
		atm.Density = 0.28
		atm.Haze = 1.2
	end
	local cc = L:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		cc.Brightness = 0.04
		cc.Saturation = 0.12
		cc.TintColor = Color3.fromRGB(255, 244, 236)
	end
end

---------------------------------------------------------------------------
function Meadow.build(parent: Instance)
	map = parent
	for _, n in ipairs({ "MeadowArt", "LakeArt" }) do
		local old = parent:FindFirstChild(n)
		if old then old:Destroy() end
	end
	layer = Instance.new("Folder")
	layer.Name = "MeadowArt"
	rng = Random.new(5150)
	stats = { models = 0, lights = 0 }
	iceMarkers = {}
	local ice = parent:FindFirstChild("IceSpawnPoints")
	local field = ice and ice:FindFirstChild("SnowyMeadow")
	if field then
		for _, m in ipairs(field:GetChildren()) do
			if m:IsA("BasePart") then table.insert(iceMarkers, m.Position) end
		end
	end
	-- the arch goes first: the arena's cliffs leave room for it
	frostyEntrance()
	local archBox = Meadow.archBox
	cliffRing("SnowyMeadow", 30, function(r)
		return Meadow.streamLip ~= nil and false
	end)
	cliffRing("FrostyArena", 36, function(r)
		return archBox ~= nil and Vector3.new(r.p.X - archBox.centre.X, 0, r.p.Z - archBox.centre.Z).Magnitude < archBox.half
	end, function(r)
		-- two frozen falls on the face the meadow looks at, either side of the climb
		local cf = require(script.Parent.Ascent).landmarks["Frosty's Den"]
		if not cf then return false end
		local rel = r.p - cf.Position
		return r.n:Dot(-cf.LookVector) > 0.75 and math.abs(rel:Dot(cf.RightVector)) > 70 and math.abs(rel:Dot(cf.RightVector)) < 105
	end)
	task.wait()
	meadowLines()
	-- cliffs on the meadow rim where the stream falls would hide it
	if Meadow.streamLip then
		for _, m in ipairs(layer:GetChildren()) do
			if m.Name == "TerraceCliff" or m.Name == "CliffBoulder" or m.Name == "RimDrift" then
				local p = m:GetPivot().Position
				if Vector3.new(p.X - Meadow.streamLip.X, 0, p.Z - Meadow.streamLip.Z).Magnitude < 22 and p.Y < 30 then
					m:Destroy()
				end
			end
		end
	end
	meadowClusters()
	meadowFlora()
	task.wait()
	ramps({ "MeadowRise", "FrostyRise" })
	valleyDressing()
	frostyArena()
	frostyDress()
	lakeGate()
	lakeAndGolem()
	-- aurora() removed v117: the user found the segmented neon bands artificial.
	-- Kept above for reference; any replacement should be a sky texture, not parts.
	local _ = aurora
	massifs()
	bergs()
	night()
	layer.Parent = parent
	parent:SetAttribute("MeadowArtModels", stats.models)
	parent:SetAttribute("MeadowArtLights", stats.lights)
end

return Meadow
