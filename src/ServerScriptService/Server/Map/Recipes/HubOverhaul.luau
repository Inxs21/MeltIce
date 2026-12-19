--!strict
-- Recipes.HubOverhaul
-- Environmental redesign and visual quality overhaul for the central Hub and
-- its immediate surroundings. Preserves all gameplay layouts, roads, spawn,
-- sanctuary plots, shops, gates, portals, blue-hour lighting, and sightlines
-- to ascending zones while transforming flat snow and repetitive cone trees
-- into a handcrafted, layered enchanted winter village:
--   1. Terrain relief (walkable snow hills, snowbanks, rocky outcrops)
--   2. Monumental layered mountain silhouettes & cliffside pine forests
--   3. Natural curved village stream, glowing ice veins, arched footbridge,
--      and multi-tier cascading frozen waterfall behind the village
--   4. Continuous intentional plaza fencing, stone posts, holly/boulder borders
--   5. Multi-species evergreen diversification & layered foreground/mid groves
--   6. Building-specific cozy vignettes & gentle chimney smoke
--   7. Restrained cyan/lavender enchanted crystals & local warm/cool accents

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GridConfig = require(ReplicatedStorage.Shared.Config.GridConfig)

local HubOverhaul = {}

local H = GridConfig.Hub
local Y = H.surface -- 7 studs
local TAU = math.pi * 2

local rng = Random.new(121826)
local layer: Folder = nil :: any
local hillsFolder: Folder = nil :: any
local mapRef: Instance = nil :: any

local stats = {
	hills = 0,
	cliffs = 0,
	streamTiles = 0,
	treesAdded = 0,
	treesSwapped = 0,
	props = 0,
	crystals = 0,
	lights = 0,
}

---------------------------------------------------------------------------
-- Palette & Asset Library helpers
---------------------------------------------------------------------------
local SNOW_COLOR = Color3.fromRGB(239, 243, 252)
local STONE_DARK = Color3.fromRGB(132, 128, 174)
local STONE_MID = Color3.fromRGB(164, 160, 204)
local WOOD_DARK = Color3.fromRGB(108, 74, 52)
local WATER_DEEP = Color3.fromRGB(18, 98, 184)
local WATER_BED = Color3.fromRGB(10, 44, 102)
local WATER_GLOW = Color3.fromRGB(104, 236, 255)
local WATER_ICE = Color3.fromRGB(184, 240, 255)
local WARM_LIGHT = Color3.fromRGB(255, 174, 88)
local CYAN_LIGHT = Color3.fromRGB(110, 226, 255)
local VIOLET_CRYSTAL = Color3.fromRGB(178, 126, 255)

-- Fullest, thickest-crowned low-poly winter conifers for lush, cohesive cartoon silhouettes
local TALL_TREES = {
	"HERO_01_AncientSnowyPine",
	"TREE_06_PineDense",
	"SM_Pine_Snowy_Large",
	"HERO_01_AncientSnowyPine",
	"TREE_05_PineWide",
	"SM_Pine_Snowy_Large",
}
local MID_TREES = {
	"TREE_06_PineDense",
	"TREE_05_PineWide",
	"SM_Pine_Snowy_Medium",
	"TREE_02_PineMediumSnowy",
	"SM_Pine_Snowy_Large",
}
local SMALL_TREES = {
	"SM_Pine_Snowy_Small",
	"TREE_03_PineSmallSnowy",
	"TREE_11_FirSmallSnowy",
}
local CLIFF_MODELS = {
	"ROCK_12_CliffLarge",
	"ROCK_15_IcyCliffFormation",
	"ROCK_11_CliffMedium",
	"ROCK_13_CliffCorner",
}
local BOULDERS = {
	"ROCK_03_LargeBoulder",
	"ROCK_02_MediumSnowy",
	"ROCK_06_FrostedBoulder",
	"ROCK_08_ClusterLarge",
	"ROCK_09_SnowyFormation",
	"SM_Rock_Snowy_Large",
}

local assetCache: { [string]: Model } = {}

local function findAsset(name: string): Model?
	if assetCache[name] then
		return assetCache[name]
	end
	local lib = ServerStorage:FindFirstChild("AssetLibrary")
	if not lib then
		return nil
	end
	for _, folder in ipairs(lib:GetChildren()) do
		if folder:IsA("Folder") then
			local m = folder:FindFirstChild(name)
			if m and m:IsA("Model") then
				assetCache[name] = m
				return m
			end
		end
	end
	return nil
end

local function nativeHeight(src: Model): number
	return (src:GetAttribute("NativeHeight") :: number?) or src:GetExtentsSize().Y
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Place an imported AssetLibrary model standing cleanly on `pos` (bottom at pos.Y).
local function put(name: string, pos: Vector3, facing: number, height: number, label: string?, parent: Instance?): Model?
	local src = findAsset(name)
	if not src then
		return nil
	end
	local m = src:Clone()
	m.Name = label or name
	local nh = nativeHeight(src)
	if nh > 0.01 then
		m:ScaleTo(src:GetScale() * (height / nh))
	end
	m:PivotTo(CFrame.new(pos) * CFrame.Angles(0, facing + math.pi, 0))
	local cf, sz = m:GetBoundingBox()
	m:PivotTo(m:GetPivot() + Vector3.new(0, pos.Y - (cf.Position.Y - sz.Y / 2), 0))
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			d.CastShadow = height > 3.5
		end
	end
	m.Parent = parent or layer
	return m
end

local function partBox(cf: CFrame, size: Vector3, color: Color3, name: string, mat: Enum.Material?, collide: boolean?, parent: Instance?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = collide == true
	p.CanQuery = collide == true
	p.CanTouch = false
	p.CastShadow = (mat ~= Enum.Material.Neon)
	p.Material = mat or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.Size = size
	p.CFrame = cf
	p.Parent = parent or layer
	return p
end

local function addLight(target: Instance?, color: Color3, range: number, brightness: number)
	if not target then
		return
	end
	local host: Instance? = target
	if target:IsA("Model") then
		host = nil
		for _, d in ipairs(target:GetDescendants()) do
			if d:IsA("BasePart") and d.Material == Enum.Material.Neon then
				host = d
				break
			end
		end
		if not host then
			host = target.PrimaryPart or target:FindFirstChildWhichIsA("BasePart", true)
		end
	end
	if not host then
		return
	end
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l:SetAttribute("KeepColour", true)
	l.Parent = host
	stats.lights += 1
end

---------------------------------------------------------------------------
-- Spatial safety & sightline checks
---------------------------------------------------------------------------
local function segDist(p: Vector3, a: Vector3, b: Vector3): number
	local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local len2 = ab:Dot(ab)
	if len2 < 1e-4 then
		return Vector3.new(p.X - a.X, 0, p.Z - a.Z).Magnitude
	end
	local ap = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
	local t = math.clamp(ap:Dot(ab) / len2, 0, 1)
	return (ap - ab * t).Magnitude
end

-- Village stream centreline: cascades from NW waterfall alcove (-116, -172),
-- curves gracefully past EquipmentShop & Lodge, sweeps right outside the NW
-- Plaza rim (-42, -53 -> arched footbridge!), crosses under PortalRoad at z=-56,
-- and winds gently northward well clear of ArenaPath and ArenaFloor.
local STREAM_CTRL: { Vector3 } = {
	Vector3.new(-116, 0, -172),
	Vector3.new(-106, 0, -142),
	Vector3.new(-92, 0, -112),
	Vector3.new(-80, 0, -80),
	Vector3.new(-62, 0, -61),
	Vector3.new(-42, 0, -54), -- Footbridge crossing (connects Plaza NW -> Lodge)
	Vector3.new(-22, 0, -52),
	Vector3.new(-6, 0, -56),  -- Culvert under PortalRoad
	Vector3.new(16, 0, -64),
	Vector3.new(28, 0, -96),
	Vector3.new(34, 0, -138),
	Vector3.new(44, 0, -178),
}

local function streamDist(p: Vector3): number
	return GridConfig.polylineDistance(p, STREAM_CTRL)
end

local function onRoadOrPlaza(p: Vector3, pad: number): boolean
	if Vector3.new(p.X, 0, p.Z).Magnitude < H.plaza.radius + pad then
		return true
	end
	for _, r in ipairs(H.roads) do
		if segDist(p, r.from, r.to) < r.width / 2 + pad then
			return true
		end
	end
	if (Vector3.new(p.X, 0, p.Z) - H.arena.center).Magnitude < H.arena.radius + pad + 4 then
		return true
	end
	-- Keep Spawn area clear
	if Vector3.new(p.X - H.spawn.X, 0, p.Z - H.spawn.Z).Magnitude < 12 + pad then
		return true
	end
	return false
end

local function inBuildingOrPlot(p: Vector3, pad: number): boolean
	-- EquipmentShop (-84,-40), TokenShop (-136,-40), SellStation (-84,38)
	local boxes = {
		{ c = Vector3.new(-84, 0, -39), hx = 18, hz = 17 },
		{ c = Vector3.new(-136, 0, -39), hx = 17, hz = 16 },
		{ c = Vector3.new(-84, 0, 36), hx = 18, hz = 17 },
		{ c = Vector3.new(-42, 0, -92), hx = 30, hz = 26 }, -- Lodge + LodgeTerrace
	}
	for _, b in ipairs(boxes) do
		if math.abs(p.X - b.c.X) < b.hx + pad and math.abs(p.Z - b.c.Z) < b.hz + pad then
			return true
		end
	end
	-- Sanctuary neighbourhood south of z = 54
	if p.Z > 52 - pad and math.abs(p.X) < 164 + pad and p.Z < 194 + pad then
		return true
	end
	-- Market stalls along MeadowRoad
	for _, st in ipairs({
		Vector3.new(-52, 0, -26), Vector3.new(-52, 0, 30),
		Vector3.new(-111, 0, -21), Vector3.new(-112, 0, 21),
		Vector3.new(-142, 0, 21), Vector3.new(-160, 0, -21),
	}) do
		if flat(p - st).Magnitude < 9 + pad then
			return true
		end
	end
	return false
end

local function isSafeForProp(p: Vector3, pad: number, allowStream: boolean?): boolean
	if math.abs(p.X) > 214 or p.Z < -210 or p.Z > 206 then
		return false
	end
	if onRoadOrPlaza(p, pad) or inBuildingOrPlot(p, pad) then
		return false
	end
	if not allowStream and streamDist(p) < 10 + pad then
		return false
	end
	return true
end

-- Check whether a background cliff/peak blocks sightlines from the Hub Plaza
-- to Frosty's Den Gate, Frozen Lake, Golem's Hall, or PortalPoint.
local function blocksProgressionSightline(pos: Vector3, halfWidth: number): boolean
	if GridConfig.ascentBlocked(pos, halfWidth + 14) then
		return true
	end
	-- Keep PortalPoint bridge (x=0, z=-196..-500) clear
	if math.abs(pos.X) < 42 + halfWidth and pos.Z < -180 then
		return true
	end
	-- Sightline rays from Plaza (0, 0) toward Frosty's Gate (-470, -206) and Golem's Gate (-392, -495)
	local plaza = Vector3.new(0, 0, 0)
	local targets = {
		Vector3.new(-470, 0, -206),
		Vector3.new(-392, 0, -495),
		Vector3.new(-250, 0, -330),
		Vector3.new(-334, 0, 0),
	}
	for _, tgt in ipairs(targets) do
		if segDist(pos, plaza, tgt) < halfWidth + 24 then
			return true
		end
	end
	return false
end

local function surfaceY(x: number, z: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local list: { Instance } = {}
	local islands = mapRef:FindFirstChild("Islands")
	if islands then
		table.insert(list, islands)
	end
	if hillsFolder then
		table.insert(list, hillsFolder)
	end
	params.FilterDescendantsInstances = list
	local hit = workspace:Raycast(Vector3.new(x, Y + 40, z), Vector3.new(0, -60, 0), params)
	return if hit then hit.Position.Y else Y
end

local function spline(pts: { Vector3 }, step: number): { Vector3 }
	local out = {}
	for i = 1, #pts - 1 do
		local p0 = pts[math.max(1, i - 1)]
		local p1 = pts[i]
		local p2 = pts[i + 1]
		local p3 = pts[math.min(#pts, i + 2)]
		local n = math.max(2, math.floor((p2 - p1).Magnitude / step))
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

---------------------------------------------------------------------------
-- 1. Terrain Relief (walkable hills & snowbanks) + Mountain Silhouettes
---------------------------------------------------------------------------
local BURY = 0.72 -- Only the gentle walkable dome top of SNOW_16_HillMedium emerges

local function addWalkableHill(x: number, z: number, w: number, h: number, d: number, yaw: number)
	local src = findAsset("SNOW_16_HillMedium")
	if not src then
		return
	end
	local m = src:Clone()
	m.Name = "HubHill"
	local mp = m:FindFirstChildWhichIsA("MeshPart", true) :: MeshPart?
	if not mp then
		m:Destroy()
		return
	end
	local full = h / (1 - BURY)
	mp.Size = Vector3.new(w, full, d)
	mp.CFrame = CFrame.new(x, Y - BURY * full + full / 2, z) * CFrame.Angles(0, yaw, 0)
	mp.Anchored = true
	mp.CanCollide = true
	mp.CanQuery = true
	mp.CanTouch = false
	mp.CastShadow = true
	mp.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
	m.Parent = hillsFolder
	stats.hills += 1
end

local function buildTerrainAndMountains()
	-- Gentle walkable snow hills breaking up flat Hub lawns (strictly outside
	-- roads, plaza, buildings, sanctuary loop, arena, and stream channel)
	local hillSpecs = {
		-- Behind EquipmentShop & TokenShop (grounds the pine forest & cliffs)
		{ -108, -78, 36, 3.8, 28, 0.3 },
		{ -146, -86, 44, 4.8, 36, -0.4 },
		{ -168, -138, 52, 6.0, 42, 0.7 },
		{ -76, -158, 48, 5.4, 36, 0.2 },
		{ -144, -172, 54, 6.4, 44, -0.6 },
		-- West-South-West (framing left foreground behind SellStation & MeadowRoad)
		{ -154, 42, 34, 3.4, 24, 0.5 },
		{ -182, 46, 42, 4.4, 32, -0.3 },
		{ -184, -44, 38, 4.2, 30, 0.9 },
		{ -186, -98, 46, 5.2, 36, 0.1 },
		-- East of Plaza (framing Spawn & LakeRoad on both north and south)
		{ 64, 34, 32, 2.8, 22, 0.2 },
		{ 118, 34, 40, 3.4, 24, -0.25 },
		{ 170, 34, 44, 4.2, 28, 0.4 },
		{ 94, -30, 34, 3.0, 22, -0.5 },
		{ 146, -34, 42, 3.8, 28, 0.35 },
		{ 184, -42, 44, 4.8, 32, -0.2 },
		-- North-East meadow (between PortalRoad, stream, and Arena/rim)
		{ 72, -166, 48, 5.2, 36, 0.4 },
		{ 148, -154, 54, 6.2, 44, -0.4 },
		{ 178, -94, 44, 4.8, 34, 0.8 },
		-- Outer south-east & south-west corners behind sanctuary loop
		{ -186, 178, 46, 5.0, 38, 0.6 },
		{ 186, 178, 46, 5.0, 38, -0.6 },
	}
	for _, s in ipairs(hillSpecs) do
		addWalkableHill(s[1], s[2], s[3], s[4], s[5], s[6])
	end

	-- Monumental layered background mountain peaks & cliff buttresses (100-185 studs)
	-- framing the village skyline without obstructing ANY progression sightline.
	local mountainRing = {
		-- Behind North-West waterfall & Lodge (frames Frosty/Golem on the right/left!)
		{ -122, -214, 108, 0.2, "ROCK_15_IcyCliffFormation" },
		{ -84, -222, 126, 0.1, "ROCK_12_CliffLarge" },
		{ -154, -228, 134, 0.35, "ROCK_12_CliffLarge" },
		{ -62, -264, 158, 0.15, "ROCK_12_CliffLarge" },
		{ -114, -276, 168, -0.1, "ROCK_15_IcyCliffFormation" },
		-- North-East towering mountain wall (east of PortalPoint bridge)
		{ 78, -242, 124, -0.15, "ROCK_12_CliffLarge" },
		{ 138, -248, 142, -0.3, "ROCK_15_IcyCliffFormation" },
		{ 198, -234, 136, -0.5, "ROCK_13_CliffCorner" },
		{ 108, -294, 176, -0.1, "ROCK_12_CliffLarge" },
		{ 178, -296, 184, -0.25, "ROCK_12_CliffLarge" },
		-- East horizon behind Spawn (monumental backdrop when looking back)
		{ 252, -138, 132, -1.4, "ROCK_12_CliffLarge" },
		{ 258, -58, 118, -1.55, "ROCK_11_CliffMedium" },
		{ 258, 56, 122, -1.6, "ROCK_15_IcyCliffFormation" },
		{ 252, 140, 136, -1.75, "ROCK_12_CliffLarge" },
		{ 306, -98, 172, -1.5, "ROCK_12_CliffLarge" },
		{ 308, 96, 176, -1.65, "ROCK_12_CliffLarge" },
		-- South-West flanking cliffs (frames left side of concept view cleanly!)
		{ -238, 86, 114, 1.45, "ROCK_12_CliffLarge" },
		{ -236, 152, 128, 1.3, "ROCK_15_IcyCliffFormation" },
		{ -288, 118, 164, 1.4, "ROCK_12_CliffLarge" },
		{ -198, 248, 138, 2.7, "ROCK_12_CliffLarge" },
		{ -116, 256, 146, 3.0, "ROCK_15_IcyCliffFormation" },
		{ 118, 256, 144, 3.2, "ROCK_12_CliffLarge" },
		{ 202, 246, 136, -2.7, "ROCK_13_CliffCorner" },
	}
	for _, m in ipairs(mountainRing) do
		local p = Vector3.new(m[1], 0, m[2])
		if not blocksProgressionSightline(p, m[3] * 0.42) then
			put(m[5], Vector3.new(m[1], -8, m[2]), m[4], m[3], "MountainCliff")
			stats.cliffs += 1
		end
	end

	-- Cliff-crown pine silhouettes on the upper slopes & behind the village rim
	local ridgePines = {
		-- NW waterfall cliff flanks (framing the cascade just like concept!)
		{ -154, -182, 48 }, { -142, -172, 38 }, { -134, -190, 56 },
		{ -96, -186, 52 }, { -84, -176, 42 }, { -74, -194, 60 },
		{ -62, -182, 46 }, { -168, -158, 54 }, { -180, -142, 44 },
		-- NE rim forest
		{ 62, -196, 56 }, { 82, -192, 48 }, { 104, -198, 62 },
		{ 126, -190, 52 }, { 150, -194, 60 }, { 174, -184, 54 },
		{ 192, -162, 58 }, { 196, -124, 48 }, { 196, -78, 52 },
		-- SW rim forest (framing left side of MeadowRoad & concept view)
		{ -196, 36, 54 }, { -188, 58, 46 }, { -202, 74, 62 },
		{ -198, 108, 56 }, { -196, 148, 58 }, { -172, 196, 54 },
		-- East rim forest
		{ 196, 36, 52 }, { 198, 66, 58 }, { 196, 108, 54 },
		{ 194, 152, 60 }, { 188, -22, 48 },
	}
	for i, rp in ipairs(ridgePines) do
		local x, z, h = rp[1], rp[2], rp[3]
		local y = surfaceY(x, z)
		local modelName = TALL_TREES[(i % #TALL_TREES) + 1]
		put(modelName, Vector3.new(x, y - 0.6, z), rng:NextNumber() * TAU, h, "Pine")
		stats.treesAdded += 1
	end
end

---------------------------------------------------------------------------
-- 2. Curved Village Stream, Cascading Waterfall & Arched Wooden Footbridge
---------------------------------------------------------------------------
local function streamWidthAt(t: number): number
	-- Wider at the plunge pool (t near 0) and scenic Plaza bend (t ~ 0.45),
	-- narrowing gently under the PortalRoad culvert (t ~ 0.66)
	local base = 11.5 + 3.2 * math.sin(t * 7.5 + 0.4)
	if t < 0.12 then
		base += (0.12 - t) * 40
	elseif math.abs(t - 0.66) < 0.08 then
		base = math.min(base, 9.5)
	end
	return base
end

local function buildStreamAndWaterfall()
	local streamFolder = Instance.new("Folder")
	streamFolder.Name = "VillageStream"
	streamFolder.Parent = layer

	-- 2A. Cascading Multi-Tier Frozen Waterfall at (-116, -176) facing SE toward Plaza!
	local wfPos = Vector3.new(-116, Y, -176)
	local wfFace = math.atan2(0.55, 0.83) -- faces SE right toward the Plaza & concept view!
	-- Rocky cliff backdrop hugging the waterfall
	put("ROCK_15_IcyCliffFormation", Vector3.new(-126, -4, -196), wfFace + 0.15, 86, "WaterfallCliff", streamFolder)
	put("ROCK_12_CliffLarge", Vector3.new(-100, -4, -198), wfFace - 0.2, 82, "WaterfallCliff", streamFolder)
	put("ROCK_11_CliffMedium", Vector3.new(-136, -2, -182), wfFace + 0.45, 58, "WaterfallCliff", streamFolder)
	put("ROCK_11_CliffMedium", Vector3.new(-92, -2, -182), wfFace - 0.45, 54, "WaterfallCliff", streamFolder)
	-- Two stacked waterfall hero meshes for multi-tier drop + glowing cyan water sheets
	put("HERO_02_FrozenWaterfall", Vector3.new(-116, Y - 1, -180), wfFace, 44, "WaterfallLower", streamFolder)
	put("HERO_02_FrozenWaterfall", Vector3.new(-118, Y + 28, -188), wfFace + 0.08, 42, "WaterfallUpper", streamFolder)
	-- Luminous cyan cascade ribbons (enchanted flowing ice water look)
	local wfCf = CFrame.new(-115, Y + 24, -179) * CFrame.Angles(0, wfFace, 0)
	local sheet1 = partBox(wfCf * CFrame.Angles(math.rad(-14), 0, 0), Vector3.new(11, 46, 1.4), WATER_GLOW, "WaterfallGlow", Enum.Material.Neon, false, streamFolder)
	sheet1.Transparency = 0.42
	local sheet2 = partBox(wfCf * CFrame.new(3.5, -5, 1.6) * CFrame.Angles(math.rad(-12), 0.1, 0), Vector3.new(5.5, 36, 1.0), WATER_ICE, "WaterfallFoam", Enum.Material.Neon, false, streamFolder)
	sheet2.Transparency = 0.35
	-- Plunge pool at waterfall foot with glowing cyan light & gentle mist emitter
	local pool = partBox(CFrame.new(-114, Y + 0.08, -169) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.28, 30, 30), WATER_DEEP, "PlungePool", Enum.Material.Glass, false, streamFolder)
	pool.Shape = Enum.PartType.Cylinder
	pool.Transparency = 0.18
	local poolGlow = partBox(CFrame.new(-114, Y + 0.02, -169) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.18, 22, 22), WATER_GLOW, "PlungeGlow", Enum.Material.Neon, false, streamFolder)
	poolGlow.Shape = Enum.PartType.Cylinder
	poolGlow.Transparency = 0.55
	addLight(poolGlow, CYAN_LIGHT, 38, 1.5)

	-- Soft waterfall mist (low particle rate, mobile-friendly)
	local mistEmitter = Instance.new("ParticleEmitter")
	mistEmitter.Name = "WaterfallMist"
	mistEmitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	mistEmitter.Color = ColorSequence.new(Color3.fromRGB(180, 236, 255), Color3.fromRGB(235, 248, 255))
	mistEmitter.LightEmission = 0.45
	mistEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 4),
		NumberSequenceKeypoint.new(0.5, 9),
		NumberSequenceKeypoint.new(1, 13),
	})
	mistEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.72),
		NumberSequenceKeypoint.new(1, 1),
	})
	mistEmitter.Lifetime = NumberRange.new(2.2, 3.6)
	mistEmitter.Rate = 10
	mistEmitter.Speed = NumberRange.new(2.5, 5.5)
	mistEmitter.SpreadAngle = Vector2.new(45, 45)
	mistEmitter.EmissionDirection = Enum.NormalId.Top
	mistEmitter.Parent = poolGlow

	-- Boulders & crystal clusters framing the plunge pool
	for _, b in ipairs({
		{ -129, -168, 9.5, "ROCK_03_LargeBoulder" },
		{ -100, -166, 8.5, "ROCK_09_SnowyFormation" },
		{ -124, -158, 6.2, "ROCK_08_ClusterLarge" },
		{ -104, -156, 5.8, "ROCK_06_FrostedBoulder" },
	}) do
		put(b[4], Vector3.new(b[1], Y - 0.5, b[2]), rng:NextNumber() * TAU, b[3], "Boulder", streamFolder)
		stats.props += 1
	end
	for _, cr in ipairs({
		{ -125, -165, 9.5 }, { -103, -164, 8.2 }, { -112, -174, 7.0 },
	}) do
		local c = put("SM_Ice_Crystal", Vector3.new(cr[1], Y - 0.2, cr[2]), rng:NextNumber() * TAU, cr[3], "WaterfallCrystal", streamFolder)
		if c then
			c:PivotTo(c:GetPivot() * CFrame.Angles(math.rad(rng:NextNumber(8, 18)), 0, 0))
			stats.crystals += 1
		end
	end

	-- 2B. Meandering Stream Water Surface, Glowing Cyan Veins & Rocky Snowy Banks
	local pts = spline(STREAM_CTRL, 2.5)
	local total = #pts
	for i = 1, total - 1 do
		local t = (i - 1) / (total - 1)
		local p1, p2 = pts[i], pts[i + 1]
		local mid = (p1 + p2) / 2
		local span = flat(p2 - p1)
		local len = span.Magnitude
		if len < 0.1 then
			continue
		end
		local dir = span.Unit
		local perp = Vector3.new(-dir.Z, 0, dir.X)
		local w = streamWidthAt(t)
		local yawCf = CFrame.lookAt(Vector3.new(mid.X, Y, mid.Z), Vector3.new(mid.X + dir.X, Y, mid.Z + dir.Z))

		-- Keep stream surface slightly depressed beneath PortalRoad paving (x in [-9, 9])
		local underRoad = math.abs(mid.X) < 9.5 and math.abs(mid.Z + 56) < 12
		local waterY = if underRoad then Y - 0.18 else Y + 0.08

		-- Deep sapphire riverbed beneath the translucent water for visual depth
		if not underRoad then
			partBox(
				CFrame.new(mid.X, waterY - 0.12, mid.Z) * yawCf.Rotation,
				Vector3.new(w + 0.8, 0.16, len + 2.0),
				WATER_BED, "StreamBed", Enum.Material.SmoothPlastic, false, streamFolder
			)
		end

		-- Translucent icy-blue water surface
		local water = partBox(
			CFrame.new(mid.X, waterY + 0.02, mid.Z) * yawCf.Rotation,
			Vector3.new(w, 0.18, len + 1.8),
			WATER_DEEP, "StreamWater", Enum.Material.Glass, false, streamFolder
		)
		water.Transparency = 0.28

		-- Crisp glowing cyan enchanted current veins winding inside the water
		if not underRoad then
			local veinOff = math.sin(t * 32) * (w * 0.22)
			local vein = partBox(
				CFrame.new(mid.X + perp.X * veinOff, waterY + 0.07, mid.Z + perp.Z * veinOff) * yawCf.Rotation,
				Vector3.new(math.max(0.9, w * 0.11), 0.06, len + 1.5),
				WATER_GLOW, "StreamVein", Enum.Material.Neon, false, streamFolder
			)
			vein.Transparency = 0.26
			if i % 2 == 0 then
				local veinOff2 = -math.sin(t * 24 + 1.2) * (w * 0.28)
				local vein2 = partBox(
					CFrame.new(mid.X + perp.X * veinOff2, waterY + 0.06, mid.Z + perp.Z * veinOff2) * yawCf.Rotation,
					Vector3.new(0.65, 0.05, len + 1.2),
					WATER_ICE, "StreamVeinFine", Enum.Material.Neon, false, streamFolder
				)
				vein2.Transparency = 0.42
			end
		end

		-- Every few steps: partially frozen ice edge tiles & broken ice floes
		if not underRoad and i % 3 == 0 then
			local icy = (t > 0.18 and t < 0.30) or (t > 0.78 and t < 0.90)
			if icy then
				put("ICE_12_BrokenIceCluster", Vector3.new(mid.X + perp.X * rng:NextNumber(-w * 0.25, w * 0.25), Y + 0.05, mid.Z + perp.Z * rng:NextNumber(-w * 0.25, w * 0.25)),
					rng:NextNumber() * TAU, rng:NextNumber(0.45, 0.75), "StreamIce", streamFolder)
			end
			-- Stepping-stone snowy boulders tucked in the stream (never at footbridge!)
			if i % 6 == 0 and flat(mid - Vector3.new(-42, 0, -54)).Magnitude > 11 and flat(mid - Vector3.new(0, 0, -56)).Magnitude > 12 then
				local side = if (i % 12 == 0) then 1 else -1
				local rockP = mid + perp * side * rng:NextNumber(w * 0.1, w * 0.32)
				put("ROCK_05_FlatBoulder", Vector3.new(rockP.X, Y - 0.15, rockP.Z), rng:NextNumber() * TAU, rng:NextNumber(1.6, 2.6), "StreamRock", streamFolder)
			end
		end

		-- Rocky snowy banks + reeds + holly along BOTH sides (clear of bridge & PortalRoad)
		if i % 2 == 0 and not underRoad then
			local nearBridge = flat(mid - Vector3.new(-42, 0, -54)).Magnitude < 9.5
			local nearPortal = math.abs(mid.X) < 13.5
			if not nearBridge and not nearPortal then
				for _, side in ipairs({ -1, 1 }) do
					local bankP = mid + perp * side * (w / 2 + rng:NextNumber(1.2, 2.8))
					if not onRoadOrPlaza(bankP, 1.5) and not inBuildingOrPlot(bankP, 1.5) then
						local bankYaw = math.atan2(dir.X, dir.Z) + math.pi / 2 + rng:NextNumber(-0.25, 0.25)
						local roll = rng:NextNumber()
						if roll < 0.36 then
							put(if roll < 0.18 then "SNOW_11_SnowbankMedium" else "SNOW_10_SnowbankSmall",
								Vector3.new(bankP.X, Y - 0.25, bankP.Z), bankYaw, rng:NextNumber(1.4, 2.4), "StreamBank", streamFolder)
						elseif roll < 0.72 then
							local rockKind = if roll < 0.5 then "ROCK_02_MediumSnowy" elseif roll < 0.62 then "ROCK_07_ClusterSmall" else "ROCK_03_LargeBoulder"
							put(rockKind, Vector3.new(bankP.X, Y - 0.3, bankP.Z), rng:NextNumber() * TAU, rng:NextNumber(2.4, 4.4), "ShoreRock", streamFolder)
						elseif roll < 0.88 then
							put("PLANT_09_WinterReeds", Vector3.new(bankP.X, Y - 0.1, bankP.Z), rng:NextNumber() * TAU, rng:NextNumber(2.8, 4.2), "StreamReeds", streamFolder)
						else
							put("SM_Holly_Bush", Vector3.new(bankP.X, Y - 0.1, bankP.Z), rng:NextNumber() * TAU, rng:NextNumber(2.0, 2.8), "StreamHolly", streamFolder)
						end
					end
				end
			end
		end
		stats.streamTiles += 1
	end

	-- Soft cyan glow accents along the scenic Plaza curve of the stream
	for _, gp in ipairs({
		Vector3.new(-66, Y + 1.5, -64),
		Vector3.new(-42, Y + 1.5, -54),
		Vector3.new(-22, Y + 1.5, -52),
		Vector3.new(22, Y + 1.5, -80),
	}) do
		local anchor = partBox(CFrame.new(gp), Vector3.new(0.5, 0.5, 0.5), WATER_GLOW, "StreamGlowAnchor", Enum.Material.SmoothPlastic, false, streamFolder)
		anchor.Transparency = 1
		addLight(anchor, CYAN_LIGHT, 20, 0.65)
	end

	-- 2C. Arched Snowy Wooden Footbridge at (-42, Y, -54) spanning the stream
	-- Connects the NW Plaza rim straight to the Lodge Terrace!
	local brPos = Vector3.new(-42, Y - 0.2, -54)
	-- Stream runs mostly East-West here, so bridge spans North-South (length along Z)
	local brSrc = findAsset("PROP_06_WoodFootbridgeSnowy")
	if brSrc then
		local br = brSrc:Clone()
		br.Name = "VillageFootbridge"
		local nativeSz = brSrc:GetExtentsSize()
		-- Scale so bridge length (native X = 7.4) spans ~21 studs across the stream cleanly
		local scale = 21 / nativeSz.X
		br:ScaleTo(brSrc:GetScale() * scale)
		-- Native bridge length is along X -> rotate 90 deg around Y to span North-South!
		br:PivotTo(CFrame.new(brPos) * CFrame.Angles(0, math.pi / 2 + 0.12, 0))
		local bcf, bsz = br:GetBoundingBox()
		br:PivotTo(br:GetPivot() + Vector3.new(0, (Y - 0.15) - (bcf.Position.Y - bsz.Y / 2), 0))
		for _, d in ipairs(br:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.Massless = true
				d.CastShadow = true
			end
		end
		br.Parent = streamFolder

		-- Smooth walkable deck + side rail colliders so players cross smoothly
		local brRot = CFrame.Angles(0, 0.12, 0)
		local deck = partBox(CFrame.new(-42, Y + 1.0, -54) * brRot, Vector3.new(6.8, 0.6, 20.5), WOOD_DARK, "BridgeDeckCollider", Enum.Material.SmoothPlastic, true, streamFolder)
		deck.Transparency = 1
		deck.CanQuery = false
		for _, sx in ipairs({ -3.6, 3.6 }) do
			local rail = partBox(CFrame.new(-42, Y + 2.6, -54) * brRot * CFrame.new(sx, 0, 0), Vector3.new(0.7, 3.0, 20.0), WOOD_DARK, "BridgeRailCollider", Enum.Material.SmoothPlastic, true, streamFolder)
			rail.Transparency = 1
			rail.CanQuery = false
		end

		-- 4 proportional warm lantern posts at the four corners of the arched footbridge!
		for _, sx in ipairs({ -4.1, 4.1 }) do
			for _, sz in ipairs({ -10.2, 10.2 }) do
				local lp = (CFrame.new(-42, Y, -54) * brRot * CFrame.new(sx, 0, sz)).Position
				local lpModel = put("PROP_10_LanternPost", Vector3.new(lp.X, Y, lp.Z), if sz > 0 then 0 else math.pi, 7.2, "BridgeLantern", streamFolder)
				addLight(lpModel, WARM_LIGHT, 15, 0.9)
				-- Cozy rocky abutment & holly beside bridge ends
				put("ROCK_02_MediumSnowy", Vector3.new(lp.X + math.sign(sx) * 2.2, Y - 0.4, lp.Z), rng:NextNumber() * TAU, 2.6, "ShoreRock", streamFolder)
				put("SM_Holly_Bush", Vector3.new(lp.X + math.sign(sx) * 3.4, Y - 0.15, lp.Z + math.sign(sz) * 1.2), rng:NextNumber() * TAU, 2.0, "BridgeHolly", streamFolder)
			end
		end

		-- Stepping-stone connecting path from Plaza rim (-36, -34) to Bridge south end (-42, -43)
		-- and Bridge north end (-42, -65) to Lodge steps (-42, -70)
		for _, p in ipairs({
			Vector3.new(-39, Y + 0.12, -40), Vector3.new(-40.5, Y + 0.12, -43),
			Vector3.new(-42, Y + 0.12, -66), Vector3.new(-42, Y + 0.12, -69),
		}) do
			local st = partBox(CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(-0.15, 0.15), 0), Vector3.new(5.6, 0.28, 2.8), STONE_MID, "BridgeStepStone", Enum.Material.SmoothPlastic, false, streamFolder)
			st.CastShadow = false
		end
	end

	-- 2D. PortalRoad stone bridge parapets where the stream passes under PortalRoad (x = 0, z = -56)
	for _, side in ipairs({ -1, 1 }) do
		local px = side * 9.0
		partBox(CFrame.new(px, Y + 1.3, -56), Vector3.new(1.5, 2.6, 13.5), STONE_DARK, "CulvertParapet", Enum.Material.SmoothPlastic, true, streamFolder)
		partBox(CFrame.new(px, Y + 2.75, -56), Vector3.new(1.8, 0.35, 13.8), SNOW_COLOR, "CulvertSnow", Enum.Material.SmoothPlastic, false, streamFolder)
		for _, sz in ipairs({ -6.8, 6.8 }) do
			partBox(CFrame.new(px, Y + 1.8, -56 + sz), Vector3.new(2.2, 3.6, 2.2), STONE_MID, "CulvertPost", Enum.Material.SmoothPlastic, true, streamFolder)
			partBox(CFrame.new(px, Y + 3.7, -56 + sz), Vector3.new(2.5, 0.35, 2.5), SNOW_COLOR, "CulvertPostSnow", Enum.Material.SmoothPlastic, false, streamFolder)
			if sz == 6.8 then
				local lm = put("SM_Lantern", Vector3.new(px, Y + 3.88, -56 + sz), 0, 2.0, "CulvertLantern", streamFolder)
				addLight(lm, WARM_LIGHT, 14, 0.85)
			end
		end
	end
end

---------------------------------------------------------------------------
-- 3. Plaza Borders, Continuous Curved Wooden Fencing & Foreground Framing
---------------------------------------------------------------------------
local function isNearRoadMouth(angle: number, radius: number): boolean
	for _, r in ipairs(H.roads) do
		local near, far
		if flat(r.from).Magnitude < H.plaza.radius + 4 then
			near, far = r.from, r.to
		elseif flat(r.to).Magnitude < H.plaza.radius + 4 then
			near, far = r.to, r.from
		end
		if near and far then
			local ra = math.atan2(far.Z, far.X)
			local d = math.abs((angle - ra + math.pi) % TAU - math.pi)
			if d < (r.width / 2 + 5.5) / radius then
				return true
			end
		end
	end
	-- Also leave a clean walkway opening at the NW footbridge approach!
	local bridgeAngle = math.atan2(-46, -38)
	local bd = math.abs((angle - bridgeAngle + math.pi) % TAU - math.pi)
	if bd < 6.5 / radius then
		return true
	end
	return false
end

local function buildPlazaAndPaths(village: Instance)
	-- Remove the old sparse disconnected PlazaFence segments so we can build
	-- clean, continuous, concept-style curved fencing around the plaza rim.
	local hd = village:FindFirstChild("HubDetail")
	if hd then
		for _, ch in ipairs(hd:GetChildren()) do
			if ch.Name == "PlazaFence" or ch.Name == "PlazaLantern" then
				ch:Destroy()
			end
		end
	end

	local borderFolder = Instance.new("Folder")
	borderFolder.Name = "PlazaBorders"
	borderFolder.Parent = layer

	local R = H.plaza.radius + 1.8
	local SEG = 6.2 -- fence panel width at height ~3.1
	local count = math.floor((TAU * R) / SEG)
	local prevOpen = true

	for i = 0, count - 1 do
		local a = (i / count) * TAU
		local blocked = isNearRoadMouth(a, R)
		local p = Vector3.new(math.cos(a) * R, Y, math.sin(a) * R)
		if not blocked then
			-- Continuous wooden rail fence curving smoothly along the plaza curb
			local f = put("PROP_01_FenceStraightSnowy", p, -a, 3.0, "PlazaFence", borderFolder)
			if f then
				stats.props += 1
			end
			-- Chunky stone end-post with lantern wherever a fence arc starts!
			if prevOpen then
				partBox(CFrame.new(p.X, Y + 1.5, p.Z), Vector3.new(1.8, 3.0, 1.8), STONE_DARK, "PlazaPost", Enum.Material.SmoothPlastic, true, borderFolder)
				partBox(CFrame.new(p.X, Y + 3.15, p.Z), Vector3.new(2.1, 0.35, 2.1), SNOW_COLOR, "PlazaPostSnow", Enum.Material.SmoothPlastic, false, borderFolder)
				local lan = put("SM_Lantern", Vector3.new(p.X, Y + 3.32, p.Z), a, 2.0, "PlazaLantern", borderFolder)
				addLight(lan, WARM_LIGHT, 13, 0.75)
			end
			-- Foreground landscaping hugged right outside the fence: alternating
			-- snowbanks, holly bushes, and faceted snowy boulders!
			local outDir = Vector3.new(math.cos(a), 0, math.sin(a))
			local outer = p + outDir * rng:NextNumber(2.8, 5.2)
			if i % 3 == 0 then
				put("SNOW_10_SnowbankSmall", Vector3.new(outer.X, Y - 0.45, outer.Z), -a, rng:NextNumber(1.3, 2.0), "PlazaDrift", borderFolder)
			elseif i % 3 == 1 then
				put("SM_Holly_Bush", Vector3.new(outer.X, Y - 0.15, outer.Z), rng:NextNumber() * TAU, rng:NextNumber(2.1, 3.0), "PlazaHolly", borderFolder)
			else
				put("ROCK_02_MediumSnowy", Vector3.new(outer.X, Y - 0.4, outer.Z), rng:NextNumber() * TAU, rng:NextNumber(2.2, 3.4), "Boulder", borderFolder)
			end
		else
			-- End stone post if previous segment was fenced
			if not prevOpen then
				local prevA = ((i - 1) / count) * TAU
				local pp = Vector3.new(math.cos(prevA) * R, Y, math.sin(prevA) * R)
				partBox(CFrame.new(pp.X, Y + 1.5, pp.Z), Vector3.new(1.8, 3.0, 1.8), STONE_DARK, "PlazaPost", Enum.Material.SmoothPlastic, true, borderFolder)
				partBox(CFrame.new(pp.X, Y + 3.15, pp.Z), Vector3.new(2.1, 0.35, 2.1), SNOW_COLOR, "PlazaPostSnow", Enum.Material.SmoothPlastic, false, borderFolder)
			end
		end
		prevOpen = blocked
	end

	-- Foreground framing along Spawn / LakeRoad approach (welcomes players on spawn!
	-- MeadowRoad already has lamps and hanging signs, so we don't crowd it.)
	for _, lx in ipairs({ 58, 92, 126 }) do
		for _, side in ipairs({ -1, 1 }) do
			local lz = side * 12.2
			local lp = Vector3.new(lx, Y, lz)
			local post = put("PROP_10_LanternPost", lp, if side == 1 then math.pi else 0, 8.6, "RoadLantern", borderFolder)
			addLight(post, WARM_LIGHT, 15, 0.8)
			put("SNOW_10_SnowbankSmall", Vector3.new(lx + 2.6, Y - 0.45, lz + side * 2.2), math.pi / 2, 1.5, "RoadDrift", borderFolder)
			put("SM_Holly_Bush", Vector3.new(lx - 2.2, Y - 0.15, lz + side * 1.4), rng:NextNumber() * TAU, 1.9, "RoadHolly", borderFolder)
		end
	end
end

---------------------------------------------------------------------------
-- 4. Multi-Species Tree Diversification & Layered Hero Clusters
---------------------------------------------------------------------------
local function diversifyExistingTrees(village: Instance)
	local treeNames = { Pine = true, MidTree = true, FrameFir = true }
	local targets: { Model } = {}
	for _, fname in ipairs({ "HubDressing2", "HubDetail", "HubDressing" }) do
		local f = village:FindFirstChild(fname)
		if f then
			for _, ch in ipairs(f:GetChildren()) do
				if ch:IsA("Model") and treeNames[ch.Name] then
					table.insert(targets, ch)
				end
			end
		end
	end

	local idx = 0
	for _, m in ipairs(targets) do
		local cf, sz = m:GetBoundingBox()
		local p = Vector3.new(cf.X, 0, cf.Z)
		-- Only touch trees on the Hub island itself
		if math.abs(p.X) <= 215 and math.abs(p.Z) <= 215 then
			idx += 1
			-- Clear any old tree that now sits in the village stream, bridge, or clips a market stall!
			if streamDist(p) < 11.5
				or flat(p - Vector3.new(-42, 0, -54)).Magnitude < 14
				or flat(p - Vector3.new(-52, 0, -26)).Magnitude < 9.5
				or flat(p - Vector3.new(-52, 0, 30)).Magnitude < 9.5
			then
				m:Destroy()
				continue
			end
			-- Re-seat onto our new walkable hills AND swap 60% into full-crowned conifers
			local baseY = surfaceY(p.X, p.Z) - 0.4
			if idx % 5 ~= 0 and idx % 5 ~= 2 then
				local targetH = sz.Y * rng:NextNumber(0.95, 1.2)
				local pool = if targetH >= 36 then TALL_TREES elseif targetH >= 18 then MID_TREES else SMALL_TREES
				local pick = pool[(idx % #pool) + 1]
				local label = m.Name
				local parent = m.Parent
				m:Destroy()
				put(pick, Vector3.new(p.X, baseY, p.Z), rng:NextNumber() * TAU, targetH, label, parent)
				stats.treesSwapped += 1
			else
				-- Still re-seat kept SM_Pine onto new hill surface so none float or bury
				m:PivotTo(m:GetPivot() + Vector3.new(0, baseY - (cf.Position.Y - sz.Y / 2), 0))
			end
		end
	end
end

local function addTreeCluster(cx: number, cz: number, trees: { { dx: number, dz: number, h: number, tier: string } }, addRocks: boolean?)
	for i, t in ipairs(trees) do
		local x, z = cx + t.dx, cz + t.dz
		local p = Vector3.new(x, 0, z)
		if isSafeForProp(p, 2.5) then
			local y = surfaceY(x, z) - 0.5
			local pool = if t.tier == "tall" then TALL_TREES elseif t.tier == "mid" then MID_TREES else SMALL_TREES
			local name = pool[rng:NextInteger(1, #pool)]
			put(name, Vector3.new(x, y, z), rng:NextNumber() * TAU, t.h, if t.tier == "tall" then "Pine" else "MidTree")
			stats.treesAdded += 1
		end
	end
	if addRocks ~= false then
		for k = 1, 3 do
			local a = (k / 3) * TAU + rng:NextNumber(-0.5, 0.5)
			local d = rng:NextNumber(5.5, 11)
			local rx, rz = cx + math.cos(a) * d, cz + math.sin(a) * d
			local rp = Vector3.new(rx, 0, rz)
			if isSafeForProp(rp, 1.5) then
				local y = surfaceY(rx, rz) - 0.25
				if k == 1 then
					put(BOULDERS[rng:NextInteger(1, #BOULDERS)], Vector3.new(rx, y, rz), rng:NextNumber() * TAU, rng:NextNumber(3.5, 6.2), "Boulder")
				elseif k == 2 then
					put("SM_Holly_Bush", Vector3.new(rx, y + 0.1, rz), rng:NextNumber() * TAU, rng:NextNumber(2.2, 3.2), "ClusterBush")
				else
					put(if rng:NextNumber() < 0.5 then "LOG_01_SnowyStump" else "LOG_02_FallenLogSnowy", Vector3.new(rx, y + 0.1, rz), rng:NextNumber() * TAU, rng:NextNumber(1.6, 2.4), "ClusterWood")
				end
				stats.props += 1
			end
		end
	end
end

local function buildForestsAndClusters()
	-- Hero foreground/midground compositions matching the 3-layer visual hierarchy!
	-- 1. Left-foreground framing (SW Plaza rim & south of MeadowRoad — left side of concept view!)
	addTreeCluster(-42, 36, {
		{ dx = 0, dz = 0, h = 42, tier = "tall" },
		{ dx = -8, dz = 10, h = 28, tier = "mid" },
	})
	addTreeCluster(-56, 42, {
		{ dx = 0, dz = 0, h = 46, tier = "tall" },
		{ dx = -10, dz = 6, h = 32, tier = "mid" },
		{ dx = 8, dz = 8, h = 22, tier = "small" },
	})
	addTreeCluster(-118, 42, {
		{ dx = 0, dz = 0, h = 48, tier = "tall" },
		{ dx = -11, dz = 4, h = 34, tier = "mid" },
		{ dx = 10, dz = -4, h = 24, tier = "small" },
	})
	addTreeCluster(-160, 42, {
		{ dx = 0, dz = 0, h = 56, tier = "tall" },
		{ dx = -12, dz = 8, h = 42, tier = "tall" },
		{ dx = 11, dz = 5, h = 30, tier = "mid" },
	})

	-- 2. Right-midground framing behind EquipmentShop, flanking stream & waterfall!
	addTreeCluster(-108, -74, {
		{ dx = 0, dz = 0, h = 50, tier = "tall" },
		{ dx = -12, dz = -6, h = 38, tier = "mid" },
		{ dx = 8, dz = -10, h = 28, tier = "mid" },
	})
	addTreeCluster(-152, -76, {
		{ dx = 0, dz = 0, h = 58, tier = "tall" },
		{ dx = -12, dz = 10, h = 44, tier = "tall" },
		{ dx = 10, dz = -8, h = 32, tier = "mid" },
	})
	addTreeCluster(-148, -124, {
		{ dx = 0, dz = 0, h = 64, tier = "tall" },
		{ dx = 14, dz = -8, h = 48, tier = "tall" },
		{ dx = -10, dz = 12, h = 36, tier = "mid" },
	})
	addTreeCluster(-72, -138, {
		{ dx = 0, dz = 0, h = 56, tier = "tall" },
		{ dx = -10, dz = -10, h = 42, tier = "tall" },
		{ dx = 12, dz = 6, h = 30, tier = "mid" },
	})
	-- Framing beside the Lodge & footbridge (right side of concept view!)
	addTreeCluster(-18, -82, {
		{ dx = 0, dz = 0, h = 42, tier = "tall" },
		{ dx = 4, dz = -12, h = 30, tier = "mid" },
	})

	-- 3. Spawn & East approach framing (lush first impression at Spawn!)
	addTreeCluster(66, 36, {
		{ dx = 0, dz = 0, h = 46, tier = "tall" },
		{ dx = 12, dz = 5, h = 34, tier = "mid" },
		{ dx = -9, dz = 6, h = 24, tier = "small" },
	})
	addTreeCluster(118, 36, {
		{ dx = 0, dz = 0, h = 54, tier = "tall" },
		{ dx = 13, dz = -3, h = 40, tier = "tall" },
		{ dx = -10, dz = 5, h = 28, tier = "mid" },
	})
	addTreeCluster(96, -32, {
		{ dx = 0, dz = 0, h = 48, tier = "tall" },
		{ dx = 12, dz = -4, h = 34, tier = "mid" },
	})
	addTreeCluster(148, -36, {
		{ dx = 0, dz = 0, h = 58, tier = "tall" },
		{ dx = 14, dz = 6, h = 44, tier = "tall" },
		{ dx = -10, dz = -6, h = 30, tier = "mid" },
	})

	-- 4. North-East stream & Arena framing
	addTreeCluster(56, -138, {
		{ dx = 0, dz = 0, h = 58, tier = "tall" },
		{ dx = 12, dz = -10, h = 44, tier = "tall" },
		{ dx = -8, dz = 12, h = 32, tier = "mid" },
	})
	addTreeCluster(154, -148, {
		{ dx = 0, dz = 0, h = 64, tier = "tall" },
		{ dx = -14, dz = -6, h = 48, tier = "tall" },
		{ dx = 10, dz = 12, h = 36, tier = "mid" },
	})
end

---------------------------------------------------------------------------
-- 5. Building Grounding, Handcrafted Vignettes & Gentle Chimney Smoke
---------------------------------------------------------------------------
local function attachChimneySmoke(hut: Model?)
	if not hut then
		return
	end
	local cf, sz = hut:GetBoundingBox()
	-- Place a subtle rising smoke emitter near the roof peak/chimney
	local anchor = partBox(
		CFrame.new(cf.X + sz.X * 0.16, cf.Y + sz.Y * 0.48, cf.Z - sz.Z * 0.12),
		Vector3.new(1, 1, 1), SNOW_COLOR, hut.Name .. "_Smoke", Enum.Material.SmoothPlastic, false
	)
	anchor.Transparency = 1
	local em = Instance.new("ParticleEmitter")
	em.Name = "ChimneySmoke"
	em.Texture = "rbxasset://textures/particles/smoke_main.dds"
	em.Color = ColorSequence.new(Color3.fromRGB(224, 232, 250), Color3.fromRGB(190, 204, 236))
	em.LightEmission = 0.25
	em.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.0),
		NumberSequenceKeypoint.new(0.5, 2.8),
		NumberSequenceKeypoint.new(1, 4.6),
	})
	em.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(0.2, 0.62),
		NumberSequenceKeypoint.new(1, 1),
	})
	em.Lifetime = NumberRange.new(3.2, 4.8)
	em.Rate = 4.5
	em.Speed = NumberRange.new(2.2, 3.6)
	em.SpreadAngle = Vector2.new(14, 14)
	em.Acceleration = Vector3.new(1.0, 0.5, -0.4)
	em.EmissionDirection = Enum.NormalId.Top
	em.Parent = anchor
end

local function buildBuildingDetails(village: Instance)
	-- Gentle cozy chimney smoke rising from all 4 village buildings (just like concept!)
	for _, bname in ipairs({ "EquipmentShop", "SellStation", "TokenShop", "Lodge" }) do
		attachChimneySmoke(village:FindFirstChild(bname) :: Model?)
	end

	-- Snowbanks & unique per-building exterior clusters (never identical!)
	-- EquipmentShop (-84, -40): wood stack, leaning sled, holly + boulders flanking east/north
	put("SNOW_12_SnowbankLarge", Vector3.new(-69, Y - 0.3, -44), math.pi / 2, 2.2, "ShopDrift")
	put("SNOW_11_SnowbankMedium", Vector3.new(-98, Y - 0.3, -44), math.pi / 2, 1.8, "ShopDrift")
	put("SM_Sled", Vector3.new(-68, Y, -31), 0.7, 1.8, "ShopSled")
	put("ROCK_02_MediumSnowy", Vector3.new(-67, Y - 0.25, -48), 1.1, 3.2, "Boulder")
	put("SM_Holly_Bush", Vector3.new(-68, Y - 0.1, -36), 0.3, 2.5, "ShopHolly")
	put("PROP_11_FirewoodStackSnowy", Vector3.new(-100, Y, -36), math.pi / 2, 3.6, "ShopWood")

	-- TokenShop (-136, -40): enchanted crystals on snowy boulder, snowdrifts, frosted shrubs
	put("SNOW_12_SnowbankLarge", Vector3.new(-151, Y - 0.3, -40), math.pi / 2, 2.2, "TokenDrift")
	put("ROCK_06_FrostedBoulder", Vector3.new(-121, Y - 0.3, -44), 0.5, 4.2, "Boulder")
	put("SM_Ice_Crystal", Vector3.new(-120, Y + 0.5, -43), 0.8, 6.4, "TokenAccentCrystal")
	put("PLANT_08_FrostedShrub", Vector3.new(-122, Y - 0.1, -34), 1.4, 2.6, "TokenShrub")

	-- SellStation (-84, +38): skis, cozy snowbank, firewood, holly bushes
	put("SNOW_12_SnowbankLarge", Vector3.new(-68, Y - 0.3, 42), math.pi / 2, 2.0, "SellDrift")
	put("SM_Skis", Vector3.new(-70, Y, 28), -0.4, 2.6, "SellSkis")
	put("SM_Holly_Bush", Vector3.new(-99, Y - 0.1, 29), 2.1, 2.8, "SellHolly")
	put("ROCK_03_LargeBoulder", Vector3.new(-101, Y - 0.3, 45), 2.4, 4.4, "Boulder")

	-- Lodge (-42, -96): firewood shelter, scenic bench overlooking the stream & footbridge,
	-- snowbanks grounding the raised terrace edges so there are zero exposed box seams!
	put("PROP_12_WoodShelterSnowy", Vector3.new(-12, Y, -96), -math.pi / 2, 8.5, "LodgeWoodShelter")
	put("PROP_08_WinterBench", Vector3.new(-30, Y + 2.8, -71), 0, 2.6, "LodgeViewBench")
	for _, drift in ipairs({
		{ -69, -80, math.pi / 2, 2.8 }, { -69, -102, math.pi / 2, 2.8 },
		{ -15, -80, math.pi / 2, 2.6 }, { -15, -104, math.pi / 2, 2.6 },
		{ -56, -70, 0, 2.4 }, { -28, -70, 0, 2.4 },
	}) do
		put("SNOW_12_SnowbankLarge", Vector3.new(drift[1], Y - 0.2, drift[2]), drift[3], drift[4], "TerraceDrift")
	end
	stats.props += 18
end

---------------------------------------------------------------------------
-- 6. Restrained Enchanted Magical Accents (Cyan & Lavender Crystal Clusters)
---------------------------------------------------------------------------
local function placeCrystalCluster(x: number, z: number, scale: number, purpleAccent: boolean?)
	local y = surfaceY(x, z) - 0.2
	local main = put("SM_Ice_Crystal", Vector3.new(x, y, z), rng:NextNumber() * TAU, scale, "EnchantedCrystal")
	if main then
		main:PivotTo(main:GetPivot() * CFrame.Angles(math.rad(rng:NextNumber(-10, 10)), 0, math.rad(rng:NextNumber(-10, 10))))
		if purpleAccent then
			for _, p in ipairs(main:GetDescendants()) do
				if p:IsA("BasePart") then
					p.Color = p.Color:Lerp(VIOLET_CRYSTAL, 0.55)
				end
			end
		end
		addLight(main, if purpleAccent then Color3.fromRGB(186, 152, 255) else CYAN_LIGHT, 18, 0.85)
		stats.crystals += 1
	end
	-- Secondary flanking crystal & rock bed so it feels embedded in nature, not floating
	put("ROCK_07_ClusterSmall", Vector3.new(x + 1.6, y - 0.1, z + 1.2), rng:NextNumber() * TAU, 2.4, "CrystalBed")
	local sub = put("SM_Ice_Crystal", Vector3.new(x - 1.5, y - 0.1, z + 1.4), rng:NextNumber() * TAU, scale * 0.58, "EnchantedCrystal")
	if sub then
		sub:PivotTo(sub:GetPivot() * CFrame.Angles(math.rad(16), 0, math.rad(-14)))
		stats.crystals += 1
	end
end

local function buildMagicalAccents()
	local clusters = {
		-- Embedded into rocks along the village stream & waterfall bends
		{ -86, -96, 6.8, false },
		{ -62, -68, 5.4, true },
		{ -24, -59, 5.2, false },
		{ 22, -74, 6.0, false },
		{ 38, -124, 7.2, true },
		-- Framing the MeadowGate cliff base & Spawn approach
		{ -172, -26, 7.8, false },
		{ -172, 26, 7.4, true },
		{ 62, -26, 5.8, false },
		{ 62, 26, 5.6, false },
	}
	for _, cl in ipairs(clusters) do
		if isSafeForProp(Vector3.new(cl[1], 0, cl[2]), 1.5, true) then
			placeCrystalCluster(cl[1], cl[2], cl[3], cl[4])
		end
	end

	-- Delicate frost shimmer around the central crystal fountain (low-rate particle)
	local fAnchor = partBox(CFrame.new(0, Y + 4.5, 0), Vector3.new(12, 2, 12), WATER_GLOW, "FountainShimmer", Enum.Material.SmoothPlastic, false)
	fAnchor.Transparency = 1
	local shimmer = Instance.new("ParticleEmitter")
	shimmer.Name = "FrostShimmer"
	shimmer.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	shimmer.Color = ColorSequence.new(Color3.fromRGB(140, 232, 255), Color3.fromRGB(220, 200, 255))
	shimmer.LightEmission = 0.8
	shimmer.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.5, 0.55),
		NumberSequenceKeypoint.new(1, 0),
	})
	shimmer.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	shimmer.Lifetime = NumberRange.new(2.0, 3.4)
	shimmer.Rate = 12
	shimmer.Speed = NumberRange.new(1.2, 2.8)
	shimmer.SpreadAngle = Vector2.new(25, 25)
	shimmer.EmissionDirection = Enum.NormalId.Top
	shimmer.Parent = fAnchor
end

---------------------------------------------------------------------------
-- Entry point
---------------------------------------------------------------------------
function HubOverhaul.build(parent: Instance)
	mapRef = parent
	local village = parent:FindFirstChild("Village")
	if not village then
		warn("HubOverhaul: Map.Village not found")
		return stats
	end

	local old = village:FindFirstChild("HubOverhaul")
	if old then
		old:Destroy()
	end

	rng = Random.new(121826)
	table.clear(assetCache)
	stats = { hills = 0, cliffs = 0, streamTiles = 0, treesAdded = 0, treesSwapped = 0, props = 0, crystals = 0, lights = 0 }

	layer = Instance.new("Folder")
	layer.Name = "HubOverhaul"
	layer.Parent = village

	hillsFolder = Instance.new("Folder")
	hillsFolder.Name = "Hills"
	hillsFolder.Parent = layer

	buildTerrainAndMountains()
	task.wait()
	buildStreamAndWaterfall()
	task.wait()
	buildPlazaAndPaths(village)
	task.wait()
	diversifyExistingTrees(village)
	task.wait()
	buildForestsAndClusters()
	task.wait()
	buildBuildingDetails(village)
	buildMagicalAccents()

	layer:SetAttribute("Stats", string.format(
		"hills=%d cliffs=%d stream=%d treesAdded=%d treesSwapped=%d props=%d crystals=%d lights=%d",
		stats.hills, stats.cliffs, stats.streamTiles, stats.treesAdded, stats.treesSwapped, stats.props, stats.crystals, stats.lights
	))
	return stats
end

return HubOverhaul
