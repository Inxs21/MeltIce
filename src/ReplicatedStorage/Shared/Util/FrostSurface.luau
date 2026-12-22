--!strict
-- Shared.Util.FrostSurface
-- Single source of truth for the Enchanted Frost Courtyard geometry and
-- surface classification ("Normal" | "IceRink" | "FrostPath").
-- Used by both the map builder (Recipes.SanctuaryHorseshoe) and the movement
-- system (FrostSkateService + FrostSkateController) so visual lanes and speed
-- boosts match 1:1 with zero raycast cost and zero leakage into other zones.

export type SurfaceKind = "Normal" | "IceRink" | "FrostPath"

local FrostSurface = {}

-- Speed targets (base TravelService.WALK_SPEED = 26):
--   Normal  = 26  (1.0x)
--   IceRink = 38  (~1.46x, smooth controllable skating boost)
FrostSurface.BASE_SPEED = 26
FrostSurface.ICE_SPEED = 38
FrostSurface.PATH_SPEED = 38

-- Courtyard & Rink bounds (matches GridConfig.Sanctuary.courtyard)
FrostSurface.Y = 7.0
FrostSurface.OUTER = { minX = -89.5, maxX = 89.5, minZ = 56.0, maxZ = 265.0, radius = 24.0 }
FrostSurface.RINK  = { minX = -72.0, maxX = 72.0, minZ = 73.5, maxZ = 247.5, radius = 17.0 }
FrostSurface.CENTER_Z = 160.5
FrostSurface.SNOWFLAKE_R = 23.5

-- Cubic Bezier helper in XZ plane
local function bezier2D(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: number): Vector2
	local u = 1 - t
	return p0 * (u * u * u)
		+ p1 * (3 * u * u * t)
		+ p2 * (3 * u * t * t)
		+ p3 * (t * t * t)
end

-- Sample the sweeping express curves (side = -1 for West, +1 for East)
-- Tangent to the West/East inner rail at P0->P1 and tangent straight North into the Plaza at P2->P3.
function FrostSurface.sampleExpressCurve(side: number, steps: number): { Vector2 }
	local p0 = Vector2.new(side * 72.0, 194.0)
	local p1 = Vector2.new(side * 72.0, 146.0)
	local p2 = Vector2.new(side * 12.0,  96.0)
	local p3 = Vector2.new(side * 5.2,   52.0)
	local pts = table.create(steps + 1)
	for i = 0, steps do
		pts[i + 1] = bezier2D(p0, p1, p2, p3, i / steps)
	end
	return pts
end

-- Pre-sampled curves for ultra-fast O(1) distance queries during gameplay
local westCurve = FrostSurface.sampleExpressCurve(-1, 20)
local eastCurve = FrostSurface.sampleExpressCurve( 1, 20)

-- Signed distance to an axis-aligned rounded rectangle in XZ (<= 0 means inside)
local function sdRoundedRect(px: number, pz: number, r: { minX: number, maxX: number, minZ: number, maxZ: number, radius: number }): number
	local cx = (r.minX + r.maxX) * 0.5
	local cz = (r.minZ + r.maxZ) * 0.5
	local hx = (r.maxX - r.minX) * 0.5 - r.radius
	local hz = (r.maxZ - r.minZ) * 0.5 - r.radius
	local qx = math.abs(px - cx) - hx
	local qz = math.abs(pz - cz) - hz
	local ox = math.max(qx, 0)
	local oz = math.max(qz, 0)
	return math.sqrt(ox * ox + oz * oz) + math.min(math.max(qx, qz), 0) - r.radius
end

local function distToPolyline(px: number, pz: number, pts: { Vector2 }): number
	local best = math.huge
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local abx, abz = b.X - a.X, b.Y - a.Y
		local len2 = abx * abx + abz * abz
		local t = if len2 > 1e-6 then math.clamp(((px - a.X) * abx + (pz - a.Y) * abz) / len2, 0, 1) else 0
		local dx = px - (a.X + abx * t)
		local dz = pz - (a.Y + abz * t)
		local d2 = dx * dx + dz * dz
		if d2 < best then
			best = d2
		end
	end
	return math.sqrt(best)
end

-- Strict world-space classification: returns "IceRink" only inside the
-- rounded-rectangle frozen skating rink, and "Normal" everywhere else
-- (including the snow rim, all 20 sanctuaries, Hub Plaza, and all combat zones).
function FrostSurface.classify(pos: Vector3): SurfaceKind
	-- Strict height & outer bounding envelope check
	if pos.Y < 4.0 or pos.Y > 16.0 then
		return "Normal"
	end
	if pos.X < -73.0 or pos.X > 73.0 or pos.Z < 72.5 or pos.Z > 248.5 then
		return "Normal"
	end

	-- Inside the rounded-rectangle ice rink -> IceRink
	if sdRoundedRect(pos.X, pos.Z, FrostSurface.RINK) <= 0.5 then
		return "IceRink"
	end

	return "Normal"
end

function FrostSurface.speedFor(kind: SurfaceKind): number
	if kind == "FrostPath" then
		return FrostSurface.PATH_SPEED
	elseif kind == "IceRink" then
		return FrostSurface.ICE_SPEED
	end
	return FrostSurface.BASE_SPEED
end

return FrostSurface
