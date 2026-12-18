--!strict
-- Recipes.MeadowNature (v125)
-- The Snowy Meadow's landscape pass, layered over Recipes.Meadow:
--
--   ground   walkable snow rises: banks along the rim that climb toward the
--            cliffs, and a few low knolls inside the field
--   stream   the frozen stream as a meander of varying width, sunk between
--            low snow banks, with frozen-over stretches and a log crossing
--            (the trail keeps its footbridge)
--   trees    tall pines and firs in layers: a dense background ring along
--            the cliffs, groves on the knolls, a few framing trees at the
--            entrance -- never on the trail, the stream or an ice spot
--   detail   rocks, stumps, fallen logs and bushes in small groups
--   ice      any ice spawn point a new feature covers is moved to the
--            nearest free flat spot (attribute MovedBy); the count is kept
--
-- Everything is placed from numbers and one seeded Random, so a rebuild
-- gives the same meadow. Runs after Recipes.Meadow and before Colliders.

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GridConfig = require(ReplicatedStorage.Shared.Config.GridConfig)

local MeadowNature = {}

local TAU = math.pi * 2
local AREA = "SnowyMeadow"

-- The stream before v125, so a rebuild over an old map can clear its art.
local OLD_STREAM = {
	Vector3.new(-566, 0, 62), Vector3.new(-535, 0, 36), Vector3.new(-498, 0, 4),
	Vector3.new(-462, 0, -24), Vector3.new(-428, 0, -46), Vector3.new(-398, 0, -66),
	Vector3.new(-372, 0, -84),
}

local rng = Random.new(2512)
local layer: Folder = nil :: any
local map: Instance = nil :: any
local top = 27
local inside: (x: number, z: number) -> boolean = nil :: any
local hills: { { p: Vector3, r: number, h: number } } = {}
local taken: { { p: Vector3, r: number } } = {}
local spawns: { BasePart } = {}
local stats = { models = 0, hills = 0, trees = 0, moved = 0, unmovable = 0 }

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

local function nativeHeight(src: Model): number
	return (src:GetAttribute("NativeHeight") :: number?) or src:GetExtentsSize().Y
end

-- One decorative model standing on `at` (bottom at at.Y), `height` tall.
local function put(name: string, at: Vector3, facing: number, height: number, label: string): Model?
	local src = find(name)
	if not src then
		warn(`MeadowNature: '{name}' is not in the AssetLibrary`)
		return nil
	end
	local m = src:Clone()
	m.Name = label
	m:ScaleTo(src:GetScale() * height / nativeHeight(src))
	m:PivotTo(CFrame.new(at) * CFrame.Angles(0, facing + math.pi, 0))
	-- sit the model's lowest point on the ground
	local cf, size = m:GetBoundingBox()
	m:PivotTo(m:GetPivot() + Vector3.new(0, at.Y - (cf.Position.Y - size.Y / 2), 0))
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			d.CastShadow = height > 3
		end
	end
	m.Parent = layer
	stats.models += 1
	return m
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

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
	local d = flat(s[math.min(#s, i + 1)] - s[math.max(1, i - 1)])
	return if d.Magnitude > 0.01 then d.Unit else Vector3.new(0, 0, 1)
end

-- The walkable box map under a point (land slabs only).
local function landY(x: number, z: number): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map:FindFirstChild("Islands") :: Instance }
	local hit = workspace:Raycast(Vector3.new(x, top + 40, z), Vector3.new(0, -80, 0), params)
	return if hit then hit.Position.Y else nil
end

-- The surface a model should stand on: a hill if there is one, else land.
local function surfaceY(x: number, z: number): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local list: { Instance } = { map:FindFirstChild("Islands") :: Instance }
	local hf = layer:FindFirstChild("Hills")
	if hf then table.insert(list, hf) end
	params.FilterDescendantsInstances = list
	local hit = workspace:Raycast(Vector3.new(x, top + 60, z), Vector3.new(0, -100, 0), params)
	return if hit then hit.Position.Y else nil
end

local function onField(x: number, z: number): boolean
	local y = landY(x, z)
	return y ~= nil and math.abs(y - top) < 1.5
end

local M = GridConfig.Meadow
local function streamDist(p: Vector3): number
	return GridConfig.polylineDistance(p, M.stream)
end
local function trailDist(p: Vector3): number
	return GridConfig.polylineDistance(p, M.trail)
end
local function pondDist(p: Vector3): number
	return flat(p - M.pond).Magnitude
end

-- Places a player must be able to reach or see: the way in from the
-- village, the climb to Frosty's, and the waterfall lip.
local KEEP_OPEN = {
	{ p = Vector3.new(-318, 0, 0), r = 30 },      -- top of the village climb
	{ p = Vector3.new(-510, 0, -122), r = 26 },   -- foot of the climb to Frosty's
	{ p = Vector3.new(-352, 0, -98), r = 26 },    -- where the stream falls
}

local function openSpace(p: Vector3, pad: number): boolean
	for _, k in ipairs(KEEP_OPEN) do
		if flat(p - k.p).Magnitude < k.r + pad then return false end
	end
	return not GridConfig.nearAscentPath(p, 8 + pad)
end

local function clearOfLines(p: Vector3, pad: number): boolean
	return trailDist(p) > M.trailWidth / 2 + pad
		and streamDist(p) > M.streamWidth / 2 + pad
		and pondDist(p) > 24 + pad
end

local function free(p: Vector3, r: number): boolean
	for _, t in ipairs(taken) do
		if flat(p - t.p).Magnitude < r + t.r then return false end
	end
	return true
end

-- True if the hill meshes cover p or any point `pad` around it (a real
-- raycast: banks are long ellipses, so a radius test is not enough).
local function onHill(p: Vector3, pad: number): boolean
	local hf = layer:FindFirstChild("Hills")
	if not hf then return false end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { hf }
	for k = 0, 8 do
		local q = if k == 0 then p else p + Vector3.new(math.cos(k / 8 * TAU), 0, math.sin(k / 8 * TAU)) * pad
		if workspace:Raycast(Vector3.new(q.X, top + 40, q.Z), Vector3.new(0, -45, 0), params) then
			return true
		end
	end
	return false
end

local function nearSpawn(p: Vector3, pad: number): boolean
	for _, s in ipairs(spawns) do
		if flat(s.Position - p).Magnitude < pad then return true end
	end
	return false
end

-- How far a point is inside the meadow's edge (0 at the edge), up to `max`.
local function depth(p: Vector3, max: number): number
	for r = 2, max, 2 do
		for k = 0, 7 do
			local a = k / 8 * TAU
			if not inside(p.X + math.cos(a) * r, p.Z + math.sin(a) * r) then return r end
		end
	end
	return max
end

---------------------------------------------------------------------------
-- ground: rim banks and knolls
---------------------------------------------------------------------------
-- SNOW_16_HillMedium is a plateau: its sides are near-vertical up to ~75%
-- of its height and only the top quarter is a dome (measured v125; a
-- character could not step onto the first pass). So the mesh is buried to
-- 72% of its height and only the dome shows: `h` is the visible rise.
local BURY = 0.72
local function hill(p: Vector3, w: number, h: number, d: number, yaw: number)
	local src = find("SNOW_16_HillMedium")
	if not src then return end
	local m = src:Clone()
	m.Name = "Hill"
	local mp = m:FindFirstChildWhichIsA("MeshPart", true) :: MeshPart
	local full = h / (1 - BURY)
	mp.Size = Vector3.new(w, full, d)
	mp.CFrame = CFrame.new(p.X, top - BURY * full + full / 2, p.Z) * CFrame.Angles(0, yaw, 0)
	mp.Anchored = true
	mp.CanCollide = true
	mp.CanQuery = true
	mp.CanTouch = false
	mp.CastShadow = true
	mp.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
	m.Parent = layer:FindFirstChild("Hills")
	-- trees and rocks may stand on a hill; only ice may not
	table.insert(hills, { p = flat(p), r = math.min(w, d) / 2, h = h })
	stats.hills += 1
end

local function ground()
	local area = GridConfig.area(AREA)
	local c = area.origin
	-- Rim banks: walk round the field; each bank sits just inside the edge,
	-- long side along it, so the ground rises toward the cliffs.
	local n = 40
	for k = 0, n - 1 do
		local a = k / n * TAU + 0.05
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local e = c
		for r = 4, 260, 3 do
			if not inside(c.X + dir.X * r, c.Z + dir.Z * r) then
				break
			end
			e = c + dir * r
		end
		-- shallow: they climb the last stretch to the cliff foot, outside
		-- the ice field (spawn points start about 20 studs in)
		local w = rng:NextNumber(34, 48)
		local d = rng:NextNumber(16, 22)
		local h = rng:NextNumber(3.5, 5.5) * (if k % 3 == 0 then 1.25 else 1)
		local p = e - dir * (d / 2 - 3)
		if openSpace(p, d / 2) and clearOfLines(p, d / 2 + 2) and landY(p.X, p.Z) ~= nil then
			hill(p, w, h, d, math.atan2(dir.X, dir.Z) + math.pi / 2 + rng:NextNumber(-0.25, 0.25))
		end
	end
	-- Knolls: a few low rises in the field, where they cost the fewest ice
	-- spots, never on a line or near another knoll.
	local cands = {}
	for x = c.X - area.size.X / 2 + 40, c.X + area.size.X / 2 - 40, 8 do
		for z = c.Y - area.size.Y / 2 + 40, c.Y + area.size.Y / 2 - 40, 8 do
			local p = Vector3.new(x, 0, z)
			if inside(x, z) and depth(p, 40) >= 36 and openSpace(p, 22) and clearOfLines(p, 26) and onField(x, z) then
				local cost = 0
				for _, s in ipairs(spawns) do
					if flat(s.Position - p).Magnitude < 26 then cost += 1 end
				end
				table.insert(cands, { p = p, cost = cost + rng:NextNumber() * 0.5 })
			end
		end
	end
	table.sort(cands, function(a, b) return a.cost < b.cost end)
	local knolls = 0
	for _, cand in ipairs(cands) do
		if knolls >= 5 then break end
		local ok = true
		for _, h in ipairs(hills) do
			if flat(cand.p - h.p).Magnitude < 70 then ok = false break end
		end
		if ok then
			hill(cand.p, rng:NextNumber(38, 48), rng:NextNumber(3.5, 5), rng:NextNumber(32, 40), rng:NextNumber() * TAU)
			knolls += 1
		end
	end
	layer:SetAttribute("Knolls", knolls)
end

---------------------------------------------------------------------------
-- stream
---------------------------------------------------------------------------
local function clearOldStream()
	local art = map:FindFirstChild("MeadowArt")
	if not art then return end
	for _, m in ipairs(art:GetChildren()) do
		if m.Name == "Stream" or m.Name == "StreamBank" then
			m:Destroy()
		elseif m.Name == "SnowPatch" and m:IsA("BasePart") then
			-- the old banks' snow patches sat 10.5 studs off the old line
			if GridConfig.polylineDistance(m.Position, OLD_STREAM) < 18 then m:Destroy() end
		end
	end
end

local function widthAt(t: number): number
	return 11 + 4.5 * math.sin(t * 9.2 + 0.6) + 1.5 * math.sin(t * 23 + 2)
end

local function stream()
	clearOldStream()
	local s = spline(M.stream, 2)
	local total = #s
	local i = 1
	local frozen = { { 0.16, 0.27 }, { 0.58, 0.68 } }
	while i <= total do
		local t = (i - 1) / (total - 1)
		local w = widthAt(t)
		local p = s[i]
		local dir = dirAt(s, i)
		local icy = false
		for _, r in ipairs(frozen) do
			if t >= r[1] and t <= r[2] then icy = true end
		end
		local tile = put(if icy then "ICE_13_PartiallyFrozenStream" else "ICE_08_StreamStraight",
			Vector3.new(p.X, top - 0.6, p.Z), math.atan2(dir.X, dir.Z) + math.pi / 2, 0.32 * w / 4, "Stream")
		if tile then
			-- flatten: keep the tile thin however wide it gets
			for _, d in ipairs(tile:GetDescendants()) do
				if d:IsA("BasePart") then d.CastShadow = false end
			end
		end
		if icy and i % 3 == 0 then
			put("ICE_12_BrokenIceCluster", Vector3.new(p.X, top - 0.3, p.Z) + Vector3.new(-dir.Z, 0, dir.X) * rng:NextNumber(-w / 4, w / 4),
				rng:NextNumber() * TAU, 0.5, "StreamIce")
		end
		i += math.max(1, math.floor(w * 0.45 / 2))
	end

	-- banks: low snow on both sides, broken up, with stones and reeds; never
	-- across the trail where it crosses
	for k = 2, total - 2, 3 do
		local t = (k - 1) / (total - 1)
		local w = widthAt(t)
		local p = s[k]
		local dir = dirAt(s, k)
		local perp = Vector3.new(-dir.Z, 0, dir.X)
		for _, side in ipairs({ 1, -1 }) do
			local q = p + perp * side * (w / 2 + 1.2)
			if trailDist(q) > M.trailWidth / 2 + 3 and pondDist(q) > 22 and onField(q.X, q.Z) then
				local roll = rng:NextNumber()
				local yaw = math.atan2(dir.X, dir.Z) + math.pi / 2 + rng:NextNumber(-0.2, 0.2)
				if roll < 0.55 then
					put(if roll < 0.3 then "SNOW_11_SnowbankMedium" else "SNOW_13_SnowDrift", Vector3.new(q.X, top - 0.25, q.Z), yaw, rng:NextNumber(1.3, 2.2), "StreamBank")
				elseif roll < 0.72 then
					put(if roll < 0.64 then "ROCK_07_ClusterSmall" else "ROCK_05_FlatBoulder", Vector3.new(q.X, top - 0.3, q.Z), rng:NextNumber() * TAU, rng:NextNumber(1.4, 2.6), "StreamBank")
				elseif roll < 0.85 then
					put("PLANT_09_WinterReeds", Vector3.new(q.X, top - 0.2, q.Z), rng:NextNumber() * TAU, rng:NextNumber(2.8, 4), "StreamBank")
				end
			end
		end
	end

	-- a second crossing: a log bridge where the stream is narrow, away from
	-- the trail's footbridge
	local best, bestK = math.huge, nil
	for k = math.floor(total * 0.2), math.floor(total * 0.45) do
		local w = widthAt((k - 1) / (total - 1))
		if w < best and trailDist(s[k]) > 40 then best, bestK = w, k end
	end
	if bestK then
		local p = s[bestK]
		local dir = dirAt(s, bestK)
		put("PROP_07_LogBridgeSnowy", Vector3.new(p.X, top - 0.2, p.Z), math.atan2(dir.X, dir.Z), 2.2, "LogBridge")
		table.insert(taken, { p = flat(p), r = 8 })
	end
end

---------------------------------------------------------------------------
-- trees and detail
---------------------------------------------------------------------------
-- Full-crowned trees only: TallThin, PineSparse and Windblown read as bare
-- poles at 50+ studs (tried in the first v125 pass). SM_Pine_Snowy_Large
-- matches the cone pines Recipes.Meadow already planted.
local TALL = { "TREE_09_FirLargeSnowy", "TREE_01_PineLargeSnowy", "TREE_06_PineDense", "SM_Pine_Snowy_Large", "TREE_09_FirLargeSnowy" }
local MID = { "TREE_10_FirMediumSnowy", "TREE_02_PineMediumSnowy", "TREE_05_PineWide", "SM_Pine_Snowy_Medium" }
local SMALL = { "TREE_03_PineSmallSnowy", "TREE_11_FirSmallSnowy", "TREE_08_PineYoung" }

local function canTree(p: Vector3, r: number): boolean
	-- 8 studs: an ice block is about 9 across, so a trunk this far from a
	-- spawn point still leaves a gap; the crown overhead is fine
	return inside(p.X, p.Z) and openSpace(p, 4) and clearOfLines(p, 5) and free(p, r) and not nearSpawn(p, 8)
end

local function tree(list: { string }, p: Vector3, h: number, label: string, r: number): boolean
	if not canTree(p, r) then return false end
	local y = surfaceY(p.X, p.Z)
	if not y or y < top - 4 then return false end
	local m = put(list[rng:NextInteger(1, #list)], Vector3.new(p.X, y - 0.5, p.Z), rng:NextNumber() * TAU, h, label)
	if m then
		table.insert(taken, { p = flat(p), r = r })
		stats.trees += 1
	end
	return m ~= nil
end

local function detail(at: Vector3, spread: number, n: number)
	for _ = 1, n do
		local p = at + Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)).Unit * rng:NextNumber(3, spread)
		if inside(p.X, p.Z) and openSpace(p, 0) and clearOfLines(p, 3) and free(p, 1.5) and not nearSpawn(p, 7) then
			local y = surfaceY(p.X, p.Z)
			if y and y >= top - 4 then
				local roll = rng:NextNumber()
				local at2 = Vector3.new(p.X, y - 0.2, p.Z)
				if roll < 0.3 then
					put(if roll < 0.15 then "ROCK_09_SnowyFormation" else "ROCK_03_LargeBoulder", at2, rng:NextNumber() * TAU, rng:NextNumber(3, 6.5), "Boulder")
					table.insert(taken, { p = flat(p), r = 3 })
				elseif roll < 0.5 then
					put(if roll < 0.4 then "PLANT_06_BushMedium" else "SM_Bush_Snowy", at2, rng:NextNumber() * TAU, rng:NextNumber(2.5, 4.2), "Bush")
				elseif roll < 0.62 then
					put("LOG_01_SnowyStump", at2, rng:NextNumber() * TAU, rng:NextNumber(1.6, 2.4), "Stump")
				elseif roll < 0.72 then
					put(if roll < 0.67 then "LOG_02_FallenLogSnowy" else "LOG_03_FallenLogFrosted", at2, rng:NextNumber() * TAU, 1.6, "Log")
				elseif roll < 0.86 then
					put("ROCK_08_ClusterLarge", at2, rng:NextNumber() * TAU, rng:NextNumber(1.6, 2.6), "Pebbles")
				else
					put("PLANT_08_FrostedShrub", at2, rng:NextNumber() * TAU, rng:NextNumber(1.4, 2.2), "Undergrowth")
				end
			end
		end
	end
end

local function trees()
	local area = GridConfig.area(AREA)
	local c = area.origin
	-- Background: groups of tall trees along the rim, thick but with gaps
	-- that let the cliffs show through.
	local n = 44
	for k = 0, n - 1 do
		if k % 6 ~= 2 then -- every sixth stretch is left open
			local a = k / n * TAU
			local dir = Vector3.new(math.cos(a), 0, math.sin(a))
			local e = c
			for r = 4, 260, 3 do
				if not inside(c.X + dir.X * r, c.Z + dir.Z * r) then break end
				e = c + dir * r
			end
			local perp = Vector3.new(-dir.Z, 0, dir.X)
			local group = rng:NextInteger(3, 5)
			for g = 1, group do
				local p = e - dir * rng:NextNumber(3, 13) + perp * rng:NextNumber(-12, 12)
				local tall = g <= 2
				tree(if tall then TALL else MID, p, if tall then rng:NextNumber(52, 74) else rng:NextNumber(30, 44), if tall then "Pine" else "MidTree", if tall then 6 else 4.5)
			end
			if rng:NextNumber() < 0.6 then
				detail(e - dir * 12, 9, 2)
			end
		end
	end
	-- Middle ground: a grove on every knoll.
	for _, h in ipairs(hills) do
		if depth(h.p, 40) >= 30 then -- the knolls, not the rim banks
			tree(TALL, h.p + Vector3.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3)), rng:NextNumber(46, 60), "Pine", 6)
			for g = 1, 4 do
				local a = g / 4 * TAU + rng:NextNumber(-0.4, 0.4)
				local p = h.p + Vector3.new(math.cos(a), 0, math.sin(a)) * h.r * rng:NextNumber(0.45, 0.8)
				if g <= 2 then
					tree(MID, p, rng:NextNumber(24, 34), "MidTree", 4)
				else
					tree(SMALL, p, rng:NextNumber(12, 18), "MidTree", 3)
				end
			end
			detail(h.p, h.r + 6, 6)
		end
	end
	-- Foreground: trees that frame the view as you arrive from the village,
	-- either side of the trail, well clear of it.
	local arrive = { Vector3.new(-350, 0, 34), Vector3.new(-346, 0, -30), Vector3.new(-372, 0, 44), Vector3.new(-368, 0, -40) }
	for k, p in ipairs(arrive) do
		tree(if k <= 2 then MID else TALL, p, if k <= 2 then rng:NextNumber(26, 34) else rng:NextNumber(44, 54), if k <= 2 then "MidTree" else "Pine", 5)
		detail(p, 8, 2)
	end
	-- Along the stream: a few small trees and shrubs on the outside of bends.
	local s = spline(M.stream, 6)
	for k = 4, #s - 3, 5 do
		local dir = dirAt(s, k)
		local side = if k % 2 == 0 then 1 else -1
		local p = s[k] + Vector3.new(-dir.Z, 0, dir.X) * side * rng:NextNumber(16, 22)
		if not tree(SMALL, p, rng:NextNumber(10, 16), "MidTree", 3) then
			detail(p, 4, 1)
		end
	end
end

---------------------------------------------------------------------------
-- ice spawn points: move the ones a new feature covers
---------------------------------------------------------------------------
local function spotOk(p: Vector3, self: BasePart?): boolean
	if not inside(p.X, p.Z) or depth(p, 14) < 10 then return false end
	if not openSpace(p, 0) or not clearOfLines(p, 6) or onHill(p, 7) then return false end
	if GridConfig.nearAscentPath(p, 8) then return false end
	for _, t in ipairs(taken) do
		if flat(p - t.p).Magnitude < t.r + 6 then return false end
	end
	for _, s in ipairs(spawns) do
		if s ~= self and flat(s.Position - p).Magnitude < 14 then return false end
	end
	return onField(p.X, p.Z)
end

local function reseat()
	for _, s in ipairs(spawns) do
		local p = s.Position
		if not spotOk(p, s) then
			local best, bestD = nil, math.huge
			for r = 4, 60, 4 do
				for k = 0, math.max(8, r) - 1 do
					local a = k / math.max(8, r) * TAU
					local q = p + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
					if spotOk(q, s) then best, bestD = q, r break end
				end
				if best then break end
			end
			if best then
				s.Position = Vector3.new(best.X, p.Y, best.Z)
				s:SetAttribute("MovedBy", `MeadowNature v125 ({math.floor(bestD)} studs)`)
				stats.moved += 1
			else
				-- No room to move it: the ice spot wins. Clear any hill on it
				-- and leave it where it was (it was valid before this pass).
				local hf = layer:FindFirstChild("Hills") :: Instance
				local params = RaycastParams.new()
				params.FilterType = Enum.RaycastFilterType.Include
				for _ = 1, 4 do
					local hitAny = false
					for k = 0, 8 do
						local q = if k == 0 then p else p + Vector3.new(math.cos(k / 8 * TAU), 0, math.sin(k / 8 * TAU)) * 7
						params.FilterDescendantsInstances = { hf }
						local hit = workspace:Raycast(Vector3.new(q.X, top + 40, q.Z), Vector3.new(0, -45, 0), params)
						if hit then
							local m = hit.Instance:FindFirstAncestorWhichIsA("Model") or hit.Instance
							m:Destroy()
							stats.hills -= 1
							hitAny = true
						end
					end
					if not hitAny then break end
				end
				stats.unmovable += 1
				s:SetAttribute("MovedBy", "MeadowNature v125: kept; hill removed instead")
			end
		end
	end
end

---------------------------------------------------------------------------
function MeadowNature.build(parent: Instance)
	map = parent
	local art = parent:FindFirstChild("MeadowArt")
	assert(art, "MeadowNature: build Recipes.Meadow first")
	local old = art:FindFirstChild("Nature")
	if old then old:Destroy() end
	layer = Instance.new("Folder")
	layer.Name = "Nature"
	layer.Parent = art
	local hf = Instance.new("Folder")
	hf.Name = "Hills"
	hf.Parent = layer

	rng = Random.new(2512)
	hills, taken, spawns = {}, {}, {}
	stats = { models = 0, hills = 0, trees = 0, moved = 0, unmovable = 0 }
	top = GridConfig.surface(AREA)
	local Zones = require(script.Parent.Zones)
	local area = GridConfig.area(AREA)
	local mask = Zones.maskFor(AREA)
	inside = function(x: number, z: number): boolean
		return mask(x - area.origin.X, z - area.origin.Z)
	end
	local field = parent:FindFirstChild("IceSpawnPoints")
	field = field and field:FindFirstChild(AREA)
	if field then
		for _, s in ipairs(field:GetChildren()) do
			if s:IsA("BasePart") then table.insert(spawns, s) end
		end
	end
	-- existing trees and props already standing in the meadow
	for _, m in ipairs(art:GetChildren()) do
		if m:IsA("Model") and (m.Name == "Pine" or m.Name == "Boulder" or m.Name == "BergRock" or m.Name == "Footbridge") then
			local cf, size = m:GetBoundingBox()
			if inside(cf.X, cf.Z) then
				table.insert(taken, { p = flat(cf.Position), r = math.min(size.X, size.Z) * 0.3 })
			end
		end
	end

	ground()
	task.wait()
	stream()
	task.wait()
	reseat()
	task.wait()
	trees()
	layer:SetAttribute("Stats", `models {stats.models}, hills {stats.hills}, trees {stats.trees}, ice moved {stats.moved}, unmovable {stats.unmovable}`)
	return stats
end

return MeadowNature
