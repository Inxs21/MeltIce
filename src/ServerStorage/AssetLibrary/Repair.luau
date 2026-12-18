--!strict
-- AssetLibrary.Repair
-- Studio's 3D importer brings the winter models in grey, one MeshPart per
-- glTF material, at 1 metre = 1 stud. This puts back each part's own flat
-- colour from ImportColours, keeps everything matte, and anchors it.
--
-- Parts are matched to the file's primitives by size first (the importer
-- keeps sizes exactly), then by position measured from the largest part, so
-- an animated piece such as chimney smoke cannot shift the whole match.
-- Assignment is one-to-one, cheapest pairs first.

local Repair = {}

export type Prim = { c: { number }, s: { number }, hex: string, e: boolean, m: string }

local function v3(t: { number }): Vector3
	return Vector3.new(t[1], t[2], t[3])
end

local FLIPS = { Vector3.new(1, 1, 1), Vector3.new(-1, 1, -1), Vector3.new(-1, 1, 1), Vector3.new(1, 1, -1) }

function Repair.match(model: Model, prims: { Prim }): ({ [MeshPart]: Prim }, number)
	local parts: { MeshPart } = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("MeshPart") then
			table.insert(parts, d)
		end
	end
	if #parts == 0 then
		return {}, 0
	end
	local cf = model:GetBoundingBox()

	-- Anchors: the biggest part and the biggest primitive.
	table.sort(parts, function(a, b) return a.Size.Magnitude > b.Size.Magnitude end)
	local bigPrim = prims[1]
	for _, p in ipairs(prims) do
		if v3(p.s).Magnitude > v3(bigPrim.s).Magnitude then bigPrim = p end
	end
	local rAnchor = cf:PointToObjectSpace(parts[1].Position)
	local gAnchor = v3(bigPrim.c)

	local bestMap, bestTotal = nil, math.huge
	for _, flip in ipairs(FLIPS) do
		local pairsList = {}
		for _, part in ipairs(parts) do
			local rel = cf:PointToObjectSpace(part.Position) - rAnchor
			for i, p in ipairs(prims) do
				local g = (v3(p.c) - gAnchor) * flip
				local cost = (part.Size - v3(p.s)).Magnitude * 3 + (rel - g).Magnitude
				table.insert(pairsList, { part = part, i = i, cost = cost })
			end
		end
		table.sort(pairsList, function(a, b) return a.cost < b.cost end)
		local map: { [MeshPart]: Prim } = {}
		local usedPart, usedPrim = {}, {}
		local total, n = 0, 0
		for _, pr in ipairs(pairsList) do
			if not usedPart[pr.part] and not usedPrim[pr.i] then
				usedPart[pr.part] = true
				usedPrim[pr.i] = true
				map[pr.part] = prims[pr.i]
				total += pr.cost
				n += 1
			end
		end
		if total < bestTotal then
			bestTotal, bestMap = total, map
		end
	end
	return bestMap :: { [MeshPart]: Prim }, bestTotal / #parts
end

-- Paint, matte, anchor. Glowing materials (windows, lamps) use Neon so they
-- read as lit at dusk; everything else is SmoothPlastic, never shiny.
function Repair.paint(model: Model, prims: { Prim }): (number, number)
	local map, avg = Repair.match(model, prims)
	local painted = 0
	for part, prim in pairs(map) do
		part.Color = Color3.fromHex(prim.hex)
		part.Material = if prim.e then Enum.Material.Neon else Enum.Material.SmoothPlastic
		part.Reflectance = 0
		part.Anchored = true
		part:SetAttribute("SourceMaterial", prim.m)
		painted += 1
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	return painted, avg
end

return Repair
