--!strict
-- Recipes.Zones
-- The four islands' land, their dressing, and the ice spawn points.
--
-- Dressing follows the room's job: an ice field is dressed at its rim and in
-- clumps, never across the middle, so the lane a player melts along stays clear.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Build = require(Shared.Util.Build)
local GridConfig = require(Shared.Config.GridConfig)
local ZoneConfig = require(Shared.Config.ZoneConfig)
local Terrain = require(script.Parent.Terrain)

local Zones = {}

local GROUND = GridConfig.GROUND_Y

-- Each island's mask, and the seed that shapes its coastline.
local ISLANDS = {
	{ area = "Village",      seed = 1.4, family = "Snow",    rim = "SnowShade" },
	{ area = "SnowyMeadow",  seed = 2.9, family = "Meadow",  rim = "SnowShade" },
	{ area = "FrozenLake",   seed = 5.1, family = "Snow",    rim = "SnowShade" },
	{ area = "GlacierCaves", seed = 3.7, family = "Crystal", rim = "Stone" },
	{ area = "PortalPoint",  seed = 4.3, family = "SnowShade", rim = "Stone" },
	-- The guardians' rooms on the ascent: no ice, just floor.
	{ area = "FrostyArena",  seed = 7.3, family = "Snow",      rim = "Stone" },
	{ area = "GolemArena",   seed = 8.6, family = "SnowShade", rim = "Stone" },
	{ area = "DeepHollow",   seed = 6.8, family = "Void",    rim = "Aurora" },
}

local masks: { [string]: Terrain.Mask } = {}

function Zones.maskFor(areaName: string): Terrain.Mask
	local cached = masks[areaName]
	if cached then
		return cached
	end
	for _, island in ipairs(ISLANDS) do
		if island.area == areaName then
			local area = GridConfig.area(areaName)
			local mask = Terrain.blob(area.size.X / 2, area.size.Y / 2, island.seed, 0.1)
			masks[areaName] = mask
			return mask
		end
	end
	error(`Zones: no island defined for area '{areaName}'`)
end

-- One island: a land slab, a darker rim under it, and an ice skirt at the water.
local function island(parent: Instance, spec: { area: string, seed: number, family: string, rim: string })
	local area = GridConfig.area(spec.area)
	local mask = Zones.maskFor(spec.area)
	local folder = Instance.new("Folder")
	folder.Name = `Island_{spec.area}`

	-- Walkable top, at the area's own height on the ascent.
	local top = GridConfig.surface(spec.area)
	Terrain.rasterise(folder, area.origin, area.size, mask, spec.family, top, 3, "Land")
	-- The body below, one step darker, slightly inset, down to the sea bed:
	-- a raised terrace reads as a mountain step, not a floating plate.
	local innerMask = Terrain.blob(area.size.X / 2 - 6, area.size.Y / 2 - 6, spec.seed, 0.1)
	for _, part in ipairs(Terrain.rasterise(folder, area.origin, area.size, innerMask, spec.rim, top - 3, top + 7, "Body")) do
		part.CanQuery = false
	end

	folder.Parent = parent
	return folder
end

-- Snow drifts: flat patches a step lighter or darker than the ground, scattered
-- over the interior. They are what stops a big white island reading as a blank
-- sheet -- surface variation made of boxes, not of a texture or a gradient.
local function drifts(parent: Instance, areaName: string, family: string, count: number, seed: number)
	local area = GridConfig.area(areaName)
	local mask = Zones.maskFor(areaName)
	local folder = Instance.new("Folder")
	folder.Name = `Drifts_{areaName}`

	local rng = Random.new(seed)
	local halfX, halfZ = area.size.X / 2, area.size.Y / 2
	local made = 0
	local attempts = 0

	while made < count and attempts < count * 12 do
		attempts += 1
		local lx = rng:NextNumber(-halfX, halfX) * 0.92
		local lz = rng:NextNumber(-halfZ, halfZ) * 0.92
		local w = rng:NextNumber(16, 38)
		local d = w * rng:NextNumber(0.55, 1)
		-- Check the corners, not just the middle: a wide patch centred near the
		-- coast hangs out over the water, which reads as a glitch rather than
		-- as snow.
		local hw, hd = w / 2, d / 2
		if mask(lx, lz)
			and mask(lx - hw, lz - hd) and mask(lx + hw, lz - hd)
			and mask(lx - hw, lz + hd) and mask(lx + hw, lz + hd)
		then
			made += 1
			local patch = Build.box({
				parent = folder, family = family,
				size = Vector3.new(w, 0.55, d),
				-- No rotation: a turned rectangle pokes past the island edge the
				-- corner test just cleared.
				cf = CFrame.new(area.origin.X + lx, GridConfig.surface(areaName) + 0.25, area.origin.Z + lz),
				-- Alternate above and below the ground's own step, so the field
				-- reads as rolling snow rather than as stains.
				shade = if made % 2 == 0 then 1 else -1,
				name = "Drift",
			})
			patch.CanCollide = false
			patch.CanQuery = false
		end
	end

	folder.Parent = parent
end

-- Props: trees and rocks pushed to the rim, clumped, never in the middle.
local function dress(parent: Instance, areaName: string, treeCount: number, rockCount: number, seed: number)
	local area = GridConfig.area(areaName)
	local mask = Zones.maskFor(areaName)
	local folder = Instance.new("Folder")
	folder.Name = `Props_{areaName}`

	local rng = Random.new(seed)
	local halfX, halfZ = area.size.X / 2, area.size.Y / 2

	-- Most props hug the rim, but once the islands grew, a rim-only band left
	-- a large blank field in the middle. A third of them now stand inland,
	-- while the walking lane through the centre stays clear.
	local LANE = 34

	local function rimPoint(): Vector3?
		for _ = 1, 24 do
			local angle = rng:NextNumber() * math.pi * 2
			local inland = rng:NextNumber() < 0.34
			local t = if inland then 0.24 + rng:NextNumber() * 0.34 else 0.62 + rng:NextNumber() * 0.33
			local lx, lz = math.cos(angle) * halfX * t, math.sin(angle) * halfZ * t
			if math.abs(lx) < LANE and math.abs(lz) < LANE then
				continue
			end
			local world = Vector3.new(area.origin.X + lx, 0, area.origin.Z + lz)
			if mask(lx, lz) and mask(lx * 1.06, lz * 1.06) and not GridConfig.nearAscentPath(world, 16) then
				return GridConfig.snap(Vector3.new(area.origin.X + lx, GridConfig.surface(areaName) - 1, area.origin.Z + lz))
			end
		end
		return nil
	end

	-- Trees come in small clumps, which reads as a wood rather than a scatter.
	local planted = 0
	while planted < treeCount do
		local anchor = rimPoint()
		if anchor then
			local clump = rng:NextInteger(2, 4)
			for _ = 1, clump do
				if planted >= treeCount then
					break
				end
				local at = anchor + Vector3.new(rng:NextNumber(-9, 9), 0, rng:NextNumber(-9, 9))
				Build.pine(folder, GridConfig.snap(at), rng:NextNumber(0.85, 1.45), planted * 13 + seed)
				planted += 1
			end
		else
			break
		end
	end

	for i = 1, rockCount do
		local at = rimPoint()
		if at then
			Build.rock(folder, at, rng:NextNumber(0.7, 1.6), i * 7 + seed)
		end
	end

	folder.Parent = parent
end

-- Ice spawn points: a fixed grid of markers inside each zone, well clear of the
-- rim props. IceService owns what appears on them.
local function spawnPoints(parent: Instance, zoneId: string): Folder
	local zone = ZoneConfig.get(zoneId)
	assert(zone, `Zones: unknown zone '{zoneId}'`)
	local area = GridConfig.area(zone.area)
	local mask = Zones.maskFor(zone.area)

	local folder = Instance.new("Folder")
	folder.Name = zoneId

	-- Sample on a coarse grid, then keep only points away from the coast.
	local candidates = Terrain.sampleInterior(area.origin, area.size, mask, 20, 14)

	local rng = Random.new(#zoneId * 977)
	local index = 0
	local lift = GridConfig.surface(zone.area) - 1 - GROUND
	for _, point in ipairs(candidates) do
		point += Vector3.new(0, lift, 0)
		-- Keep a lane clear: skip anything within 14 studs of the island's
		-- centre line, which is the path a player walks in on.
		if (math.abs(point.Z - area.origin.Z) > 22 or math.abs(point.X - area.origin.X) > 40)
			and not GridConfig.nearAscentPath(point, 8)
			and not (zoneId == "SnowyMeadow" and GridConfig.onMeadowFeature(point, 6)) then
			index += 1
			local marker = Instance.new("Part")
			marker.Name = `Spawn_{index}`
			marker.Size = Vector3.new(2, 1, 2)
			marker.CFrame = CFrame.new(point + Vector3.new(rng:NextNumber(-3, 3), 1, rng:NextNumber(-3, 3)))
			marker.Anchored = true
			marker.CanCollide = false
			marker.CanQuery = false
			marker.CanTouch = false
			marker.Transparency = 1
			marker:SetAttribute("ZoneId", zoneId)
			marker:SetAttribute("Occupied", false)
			marker.Parent = folder
		end
	end

	return folder
end

function Zones.build(parent: Instance)
	local landFolder = Build.freshFolder(parent, "Islands")
	for _, spec in ipairs(ISLANDS) do
		island(landFolder, spec)
	end

	local driftFolder = Build.freshFolder(parent, "Drifts")
	-- The village is dressed by hand in Recipes.Village. Random drifts and
	-- trees would land on its roads and in its sanctuary yards.
	drifts(driftFolder, "GlacierCaves", "Crystal", 50, 44)
	drifts(driftFolder, "PortalPoint", "SnowShade", 30, 55)
	drifts(driftFolder, "DeepHollow", "Void", 46, 66)

	local propFolder = Build.freshFolder(parent, "Props")
	dress(propFolder, "GlacierCaves", 30, 64, 404)
	dress(propFolder, "PortalPoint", 18, 26, 505)
	dress(propFolder, "DeepHollow", 10, 70, 606)

	-- Zone signs at each bridge landing, as in the concept art.
	local signs = Build.freshFolder(parent, "ZoneSigns")
	for _, zoneId in ipairs(ZoneConfig.Order) do
		local zone = ZoneConfig.get(zoneId) :: ZoneConfig.Zone
		local area = GridConfig.area(zone.area)
		local toward = (Vector3.new(0, 0, 0) - area.origin)
		local facing = math.atan2(toward.X, toward.Z)
		local at = area.origin + toward.Unit * (math.min(area.size.X, area.size.Y) / 2 - 12)
		-- On the ascent, the sign greets you beside the top of the path that
		-- arrives here, never in the walkway.
		for _, path in ipairs(GridConfig.Ascent.paths) do
			local last, prev = path.points[#path.points], path.points[#path.points - 1]
			if math.abs(last.X - area.origin.X) < area.size.X / 2 and math.abs(last.Z - area.origin.Z) < area.size.Y / 2
				and math.abs(last.Y - GridConfig.surface(zone.area)) < 1 then
				local dir = Vector3.new(last.X - prev.X, 0, last.Z - prev.Z).Unit
				local side = Vector3.new(-dir.Z, 0, dir.X)
				at = last + dir * 10 + side * (path.width / 2 + 7)
				facing = math.atan2(-dir.X, -dir.Z)
				break
			end
		end
		Build.sign(signs, Vector3.new(at.X, GridConfig.surface(zone.area) - 1, at.Z), facing, zone.name, 1.1)
	end

	local spawnRoot = Build.freshFolder(parent, "IceSpawnPoints")
	for _, zoneId in ipairs(ZoneConfig.Order) do
		spawnPoints(spawnRoot, zoneId).Parent = spawnRoot
	end
end

return Zones
