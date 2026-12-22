--!strict
-- GridConfig
-- The map is planned on a grid before anything is built. Every recipe snaps to
-- CELL, so pieces line up, paths stay walkable, and a rebuild lands in the same
-- place every time. Changing a number here moves the world; nothing hardcodes
-- a stud coordinate anywhere else.

local GridConfig = {}

GridConfig.CELL = 4            -- studs per grid cell
GridConfig.SEA_LEVEL = 0       -- y of the water plane
GridConfig.GROUND_Y = 6        -- y of walkable island surface
-- The wall sits just outside the furthest island. Pushing it further only adds
-- empty water, which reads as a small map rather than a big one.
GridConfig.WALL_RADIUS = 960

-- Island footprints, in studs, centred on their origin.
export type Area = {
	origin: Vector3,
	size: Vector2,
	label: string,
	y: number?,   -- walkable surface height; nil = the village's surface
}

local Areas: { [string]: Area } = {
	Village      = { origin = Vector3.new(   0, 0,    0), size = Vector2.new(440, 440), label = "Village" },
	-- The ascent. Progression climbs one mountain north-west of the village:
	-- each stop stands higher than the last, and the path between them winds
	-- back and forth across the slope, so from any terrace the next one is in
	-- view above you. Heights are the walkable surface (the village is 7).
	-- The arenas are big rooms, so a crowd can move around a guardian.
	SnowyMeadow  = { origin = Vector3.new(-470, 0,    0), size = Vector2.new(320, 280), label = "Snowy Meadow",  y = 27 },
	FrostyArena  = { origin = Vector3.new(-490, 0, -285), size = Vector2.new(200, 170), label = "Frosty's Den",  y = 42 },
	FrozenLake   = { origin = Vector3.new(-250, 0, -330), size = Vector2.new(220, 180), label = "Frozen Lake",   y = 67 },
	GolemArena   = { origin = Vector3.new(-490, 0, -540), size = Vector2.new(200, 180), label = "Golem's Hall",  y = 87 },
	GlacierCaves = { origin = Vector3.new(-270, 0, -630), size = Vector2.new(240, 180), label = "Glacier Caves", y = 117 },
	-- The fourth arm of the island has no ice field. It holds the portal out
	-- to the deep map, so every direction from the plaza leads somewhere.
	PortalPoint  = { origin = Vector3.new(   0, 0, -500), size = Vector2.new(260, 220), label = "Portal Point" },
	-- The deep map sits far enough away that it is never in view from home.
	-- Players only ever arrive here through the portal.
	DeepHollow   = { origin = Vector3.new(6000, 0,    0), size = Vector2.new(420, 380), label = "The Deep Hollow" },
}
GridConfig.Areas = Areas

-- The starting hub.
--
-- Laid out along ONE main road, running west from the spawn, through the
-- plaza, between the shops and out through a gate to Snowy Meadow. Progression
-- is meant to read as a line you walk along -- village, meadow, lake, caves --
-- so the hub's job is to point down that line. The other three bridges are
-- still served by smaller side roads until their zones are rebuilt.
--
-- Everything is relative to the Village origin, on the island's surface.
GridConfig.Hub = {
	-- Top of the island's land slabs. Paving sits on this, not on GROUND_Y: the
	-- old plaza was built at GROUND_Y and spent its whole life buried.
	surface = GridConfig.GROUND_Y + 1,

	plaza = { center = Vector3.new(0, 0, 0), radius = 46 },

	-- East of the plaza, looking west down the main road, so the first thing
	-- a new player sees is the fountain, the shops, and the gate beyond them.
	spawn = Vector3.new(74, 0, 0),
	spawnLook = Vector3.new(-1, 0, 0),

	roads = {
		{ name = "MeadowRoad",  from = Vector3.new( -40, 0,   0), to = Vector3.new(-198, 0,   0), width = 26 },
		{ name = "LakeRoad",    from = Vector3.new(  40, 0,   0), to = Vector3.new( 198, 0,   0), width = 16 },
		{ name = "PortalRoad",  from = Vector3.new(   0, 0, -40), to = Vector3.new(   0, 0, -198), width = 16 },
		{ name = "GlacierLane", from = Vector3.new(   0, 0,  40), to = Vector3.new(   0, 0,  76), width = 26 },
		{ name = "ArenaPath",   from = Vector3.new(  30, 0, -30), to = Vector3.new(  82, 0, -76), width = 14 },
	},

	-- Shops line the main road on both sides, doors to the street.
	-- facing: radians, 0 faces +Z (south), pi faces -Z (north).
	equipmentShop = { position = Vector3.new( -84, 0, -40), facing = 0 },
	sellStation   = { position = Vector3.new( -84, 0,  38), facing = math.pi },
	tokenShop     = { position = Vector3.new(-136, 0, -40), facing = 0 },
	-- The hub hall: the big landmark north of the plaza, on a raised terrace.
	-- West of the portal road, terrace and all.
	lodge         = { position = Vector3.new( -42, 0, -96), facing = 0 },

	arena = { center = Vector3.new(100, 0, -92), radius = 28 },

	-- The gate out to Snowy Meadow, at the west end of the main road.
	meadowGate = Vector3.new(-184, 0, 0),
}

-- Kept for the event code, which reads the arena from here.
GridConfig.Plaza = {
	arenaRadius = GridConfig.Hub.arena.radius,
	arenaCenter = GridConfig.Hub.arena.center,
}

-- Twenty sanctuary plots in a single-level inward-facing horseshoe south of
-- the hub plaza (7 West + 6 South + 7 East = 20). Every plot faces inward
-- toward the shared public viewing courtyard with zero stacked rows, so every
-- collection is visible from the plaza entrance and courtyard.
--
-- front = the direction the plot's open courtyard side faces.
local sanctuaryPlotsList = {}
do
	local PITCH = 30.2
	local WING_X = 105.8 -- inner front edge at ±90.8 (courtyard width ~181.6)
	local START_Z = 70.1 -- north edge at 55.1, cleanly south of the plaza (z=46)
	local SOUTH_Z = 281.6 -- inner front edge at 266.6, back edge at 296.6
	-- Pair West and East wings from north (nearest hub) to south so early
	-- players on a server are immediately visible from the plaza.
	for i = 0, 6 do
		local z = START_Z + i * PITCH
		table.insert(sanctuaryPlotsList, { center = Vector3.new(-WING_X, 0, z), front = Vector3.new( 1, 0, 0), wing = "West" })
		table.insert(sanctuaryPlotsList, { center = Vector3.new( WING_X, 0, z), front = Vector3.new(-1, 0, 0), wing = "East" })
	end
	-- South exhibition row (6 plots, center-outward) facing north toward the hub.
	for _, x in ipairs({ -15.1, 15.1, -45.3, 45.3, -75.5, 75.5 }) do
		table.insert(sanctuaryPlotsList, { center = Vector3.new(x, 0, SOUTH_Z), front = Vector3.new(0, 0, -1), wing = "South" })
	end
end

GridConfig.Sanctuary = {
	count = 20,
	plotSize = Vector2.new(30, 30),
	plots = sanctuaryPlotsList,
	courtyard = {
		minX = -90.8,
		maxX = 90.8,
		minZ = 55.0,
		maxZ = 266.6,
		center = Vector3.new(0, 0, 160.8),
	},
}

-- Bridges: from the plaza edge out to each zone.
-- Bridges run from the village coast out to each island. They are wide enough
-- for several players to pass, because every player funnels through them.
GridConfig.Bridges = {
	{ zone = "PortalPoint",  from = Vector3.new( 0, 0, -196), to = Vector3.new( 0, 0, -396), width = 26 },
}

-- Where the portal stands, and where it drops you on the far side.
GridConfig.Portal = {
	home = Vector3.new(0, GridConfig.GROUND_Y, -500),
	-- Kept well inside the Deep Hollow's coast: arrivals step out 26 studs in
	-- front of the arch, and the island's edge wobbles with its blob seed.
	deep = Vector3.new(6000, GridConfig.GROUND_Y, -90),
}

-- The ascent's paths: each a polyline of points at walking height, climbing
-- gently (under 15 degrees) so a phone player can just hold forward. A path
-- with a gate carries that zone's barrier at its first point, on the flat
-- arena floor, so the guardian's room is the only way on.
GridConfig.Ascent = {
	paths = {
		{ name = "MeadowRise", width = 30, points = { Vector3.new(-204, 7, 0), Vector3.new(-334, 27, 0) } },
		{ name = "FrostyRise", width = 30, points = { Vector3.new(-510, 27, -112), Vector3.new(-510, 42, -240) } },
		{ name = "LakeRise",   width = 26, gate = "FrozenLake", points = { Vector3.new(-420, 42, -262), Vector3.new(-340, 54, -168), Vector3.new(-315, 67, -300) } },
		{ name = "GolemRise",  width = 26, points = { Vector3.new(-280, 67, -380), Vector3.new(-330, 77, -490), Vector3.new(-440, 87, -495) } },
		{ name = "CavesRise",  width = 26, gate = "GlacierCaves", points = { Vector3.new(-490, 87, -560), Vector3.new(-490, 100, -700), Vector3.new(-345, 117, -660) } },
	},
	-- Landmarks: the guardian entrances and the cave mouth, facing the way
	-- the player arrives.
	-- Each stands where its path arrives (fitted at build time); at/look are
	-- only the fallback. Sized against a 5-stud player: you are small here.
	frostyEntrance = { path = "FrostyRise", at = Vector3.new(-470, 42, -206), look = Vector3.new(0, 0, -1), width = 56, height = 84 },
	golemEntrance  = { path = "GolemRise",  at = Vector3.new(-392, 87, -495), look = Vector3.new(-1, 0, 0), width = 70, height = 112 },
	caveMouth      = { path = "CavesRise",  at = Vector3.new(-392, 117, -662), look = Vector3.new(1, 0, 0), width = 64, height = 100 },
}

-- The surface a player stands on in an area.
function GridConfig.surface(areaName: string): number
	local area = Areas[areaName]
	return (area and area.y) or (GridConfig.GROUND_Y + 1)
end

-- The barrier route for a zone: the first segment of its gated ascent path,
-- or (for anything still on a bridge) the bridge.
function GridConfig.gateRoute(zoneId: string): { from: Vector3, to: Vector3, width: number, offset: number }?
	for _, path in ipairs(GridConfig.Ascent.paths) do
		if path.gate == zoneId then
			-- Once the ascent is built, the gate stands on the very edge of the
			-- guardian's floor, so there is no ground behind it to walk round to.
			local route = GridConfig.Ascent.fitted and GridConfig.Ascent.fitted[path.name]
			if route then
				local dir = Vector3.new(route[3].X - route[2].X, 0, route[3].Z - route[2].Z).Unit
				return { from = route[2] - dir * 3, to = route[3], width = path.width, offset = 0 }
			end
			return { from = path.points[1], to = path.points[2], width = path.width, offset = 0 }
		end
	end
	for _, bridge in ipairs(GridConfig.Bridges) do
		if bridge.zone == zoneId then
			local y = GridConfig.GROUND_Y
			return { from = Vector3.new(bridge.from.X, y, bridge.from.Z), to = Vector3.new(bridge.to.X, y, bridge.to.Z), width = bridge.width, offset = 14 }
		end
	end
	return nil
end

-- Snowy Meadow's own lines: the trail a player follows from the village ramp
-- to Frosty's, and the frozen stream it crosses on a footbridge. Ice never
-- spawns on them, and the meadow's art is laid along them.
GridConfig.Meadow = {
	trail = {
		Vector3.new(-312, 0, 0), Vector3.new(-345, 0, 7), Vector3.new(-380, 0, -4),
		Vector3.new(-410, 0, -30), Vector3.new(-440, 0, -62), Vector3.new(-476, 0, -84),
		Vector3.new(-503, 0, -104), Vector3.new(-510, 0, -124),
	},
	trailWidth = 14,
	pond = Vector3.new(-580, 0, 74),
	-- from the pond toward the north-east rim, where it spills off the terrace.
	-- v125: a meander, not a ruler line. Same ends, and it still meets the
	-- trail at the footbridge (-424, -46). Width varies along it (Recipes.
	-- MeadowNature); streamWidth is the widest it gets, for keep-out tests.
	stream = {
		Vector3.new(-566, 0, 62), Vector3.new(-556, 0, 40), Vector3.new(-532, 0, 30),
		Vector3.new(-514, 0, 10), Vector3.new(-498, 0, -6), Vector3.new(-474, 0, -6),
		Vector3.new(-454, 0, -22), Vector3.new(-438, 0, -40), Vector3.new(-424, 0, -46),
		Vector3.new(-408, 0, -52), Vector3.new(-398, 0, -70), Vector3.new(-382, 0, -78),
		Vector3.new(-372, 0, -84),
	},
	streamWidth = 18,
}

-- Distance in the ground plane from p to a polyline.
function GridConfig.polylineDistance(p: Vector3, pts: { Vector3 }): number
	local best = math.huge
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local ap = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
		local t = math.clamp(ap:Dot(ab) / ab:Dot(ab), 0, 1)
		best = math.min(best, (ap - ab * t).Magnitude)
	end
	return best
end

function GridConfig.onMeadowFeature(p: Vector3, pad: number): boolean
	local M = GridConfig.Meadow
	return GridConfig.polylineDistance(p, M.trail) < M.trailWidth / 2 + pad
		or GridConfig.polylineDistance(p, M.stream) < M.streamWidth / 2 + pad
		or Vector3.new(p.X - M.pond.X, 0, p.Z - M.pond.Z).Magnitude < 24 + pad
end

-- True if a point is within pad of an ascent path's walkway (its planned line,
-- extended 30 studs past each end onto the terraces it joins).
function GridConfig.nearAscentPath(p: Vector3, pad: number): boolean
	for _, path in ipairs(GridConfig.Ascent.paths) do
		local pts = path.points
		for i = 1, #pts - 1 do
			local a, b = pts[i], pts[i + 1]
			local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			local dir = ab.Unit
			if i == 1 then a -= dir * 30 end
			if i == #pts - 1 then b += dir * 30 end
			ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			local ap = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
			local t = math.clamp(ap:Dot(ab) / ab:Dot(ab), 0, 1)
			if (ap - ab * t).Magnitude < path.width / 2 + pad then
				return true
			end
		end
	end
	return false
end

-- True if a point is on, or within pad of, an ascent terrace or path: the
-- hub's backdrop cliffs keep out of the way of the climb.
function GridConfig.ascentBlocked(p: Vector3, pad: number): boolean
	for name, area in pairs(Areas) do
		if area.y and area.y > GridConfig.GROUND_Y + 1 then
			if math.abs(p.X - area.origin.X) < area.size.X / 2 + pad and math.abs(p.Z - area.origin.Z) < area.size.Y / 2 + pad then
				return true
			end
		end
	end
	for _, path in ipairs(GridConfig.Ascent.paths) do
		for i = 1, #path.points - 1 do
			local a, b = path.points[i], path.points[i + 1]
			local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			local ap = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
			local t = math.clamp(ap:Dot(ab) / ab:Dot(ab), 0, 1)
			if (ap - ab * t).Magnitude < path.width / 2 + pad then
				return true
			end
		end
	end
	return false
end

function GridConfig.bridgeFor(zoneId: string)
	for _, bridge in ipairs(GridConfig.Bridges) do
		if bridge.zone == zoneId then
			return bridge
		end
	end
	return nil
end

-- Snap a world position onto the grid.
function GridConfig.snap(position: Vector3): Vector3
	local c = GridConfig.CELL
	return Vector3.new(
		math.round(position.X / c) * c,
		position.Y,
		math.round(position.Z / c) * c
	)
end

-- Grid cell (gx, gz) inside an area -> world position on the ground plane.
function GridConfig.cellToWorld(areaName: string, gx: number, gz: number, y: number?): Vector3
	local area = Areas[areaName]
	assert(area, `GridConfig: unknown area '{areaName}'`)
	local c = GridConfig.CELL
	return Vector3.new(
		area.origin.X + gx * c,
		y or GridConfig.GROUND_Y,
		area.origin.Z + gz * c
	)
end

function GridConfig.area(areaName: string): Area
	local area = Areas[areaName]
	assert(area, `GridConfig: unknown area '{areaName}'`)
	return area
end

return GridConfig
