--!strict
-- Recipes.Terrain
-- Islands are planned on a grid, not sculpted. A mask function says which cells
-- are land; the rasteriser then walks each row and emits ONE box per run of
-- neighbouring land cells. A whole island costs tens of parts instead of
-- thousands, and the silhouette is still readable and editable as numbers.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Build = require(Shared.Util.Build)
local GridConfig = require(Shared.Config.GridConfig)

local Terrain = {}

Terrain.TILE = 10 -- terrain cells are coarser than the 4-stud build grid

export type Mask = (localX: number, localZ: number) -> boolean

-- A blobby disc: a circle whose radius breathes with angle. Deterministic, so
-- the same seed always produces the same coastline.
function Terrain.blob(radiusX: number, radiusZ: number, seed: number, wobble: number?): Mask
	local amount = wobble or 0.12
	return function(x: number, z: number): boolean
		local angle = math.atan2(z, x)
		local wave = math.sin(angle * 3 + seed) * 0.6
			+ math.sin(angle * 5 - seed * 1.7) * 0.3
			+ math.sin(angle * 2 + seed * 0.4) * 0.5
		local factor = 1 + wave * amount
		local nx = x / (radiusX * factor)
		local nz = z / (radiusZ * factor)
		return nx * nx + nz * nz <= 1
	end
end

-- Rasterise a mask over an area footprint and emit run-length boxes.
-- Returns the parts it made, so a caller can tag or recolour them.
function Terrain.rasterise(
	parent: Instance,
	origin: Vector3,
	footprint: Vector2,
	mask: Mask,
	family: string,
	topY: number,
	thickness: number,
	namePrefix: string
): { Part }
	local tile = Terrain.TILE
	local cols = math.floor(footprint.X / tile)
	local rows = math.floor(footprint.Y / tile)
	local parts: { Part } = {}

	for row = 0, rows - 1 do
		local localZ = (row - (rows - 1) / 2) * tile
		local runStart: number? = nil

		-- One extra step past the end so a run touching the edge still closes.
		for col = 0, cols do
			local inside = false
			if col < cols then
				local localX = (col - (cols - 1) / 2) * tile
				inside = mask(localX, localZ)
			end

			if inside and runStart == nil then
				runStart = col
			elseif not inside and runStart ~= nil then
				local startCol = runStart :: number
				local runCells = col - startCol
				local width = runCells * tile
				local centerCol = (startCol + col - 1) / 2
				local centerX = origin.X + (centerCol - (cols - 1) / 2) * tile
				local centerZ = origin.Z + localZ

				local part = Build.box({
					parent = parent,
					family = family,
					size = Vector3.new(width, thickness, tile),
					cf = CFrame.new(centerX, topY - thickness / 2, centerZ),
					jitterKey = row * 31 + startCol * 7,
					name = `{namePrefix}_R{row}C{startCol}`,
				})
				table.insert(parts, part)
				runStart = nil
			end
		end
	end

	return parts
end

-- Walkable land positions inside a mask, on the build grid, kept away from the
-- coast. Ice spawn points and props are placed from this list.
function Terrain.sampleInterior(
	origin: Vector3,
	footprint: Vector2,
	mask: Mask,
	spacing: number,
	inset: number
): { Vector3 }
	local points: { Vector3 } = {}
	local cols = math.floor(footprint.X / spacing)
	local rows = math.floor(footprint.Y / spacing)

	for row = 0, rows - 1 do
		for col = 0, cols - 1 do
			local localX = (col - (cols - 1) / 2) * spacing
			local localZ = (row - (rows - 1) / 2) * spacing
			-- Require the neighbourhood to be land too, so nothing sits on a ledge.
			if mask(localX, localZ)
				and mask(localX + inset, localZ) and mask(localX - inset, localZ)
				and mask(localX, localZ + inset) and mask(localX, localZ - inset)
			then
				table.insert(points, GridConfig.snap(Vector3.new(
					origin.X + localX,
					GridConfig.GROUND_Y,
					origin.Z + localZ
				)))
			end
		end
	end

	return points
end

return Terrain
