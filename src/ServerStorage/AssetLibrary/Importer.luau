--!strict
-- AssetLibrary.Importer
-- Rebuilds a pack model from the separate, grey mesh assets Studio's bulk
-- importer uploaded (one mesh per glTF primitive). Each mesh is matched to its
-- glTF primitive by size (the mesh's native size equals the primitive's
-- bounding box), then placed at the primitive's centre, X and Z flipped (the
-- importer's convention), and painted with the file's own flat colour.
--
-- Art direction, applied in one place:
--  * Cenji's grey-blue rock becomes lavender stone; its snow and ice take the
--    Holiday pack's whites and blues, so the two packs read as one world.
--  * The Christmas bulbs on the Holiday houses are left out.
--  * Every material is matte (SmoothPlastic); only light sources glow (Neon),
--    and clear ice is lightly see-through.

local AssetService = game:GetService("AssetService")

local Importer = {}

local REMAP: { [string]: string } = {
	["819097"] = "8f8cb6", ["97a4a8"] = "a9a6ce", ["61767e"] = "6c6896", ["4d7989"] = "5f6a9c",
	["e5eff2"] = "eff3fc", ["ecf3f7"] = "eff3fc", ["86bdcd"] = "9ed8f5", ["b1d4dd"] = "c2e6f8",
	["cae2ea"] = "d8effb", ["d8ebef"] = "e4f3fc",
	["b5b5b6"] = "bcb8d2", ["8b8e93"] = "8f8aa8", ["d4d3ce"] = "d6d3e2", ["69696f"] = "5d5873",
}
local SKIP: { [string]: boolean } = { ["ff4538"] = true, ["ffe759"] = true, ["59ff76"] = true, ["6ca0ff"] = true }
local CLEAR: { [string]: boolean } = { ["86bdcd"] = true, ["b1d4dd"] = true }

local function v(t: { number }): Vector3
	return Vector3.new(t[1], t[2], t[3])
end

function Importer.build(name: string, prims: { any }, ids: { number }): (Model, string)
	local parts: { MeshPart } = {}
	for _, id in ipairs(ids) do
		local ok, p = pcall(function()
			return AssetService:CreateMeshPartAsync(Content.fromUri("rbxassetid://" .. id))
		end)
		if ok and p then
			table.insert(parts, p :: MeshPart)
		end
	end
	-- All pair costs, cheapest assigned first.
	local pairs_ = {}
	for i, p in ipairs(parts) do
		for j, prim in ipairs(prims) do
			local d = p.Size - v(prim[3])
			table.insert(pairs_, { cost = math.abs(d.X) + math.abs(d.Y) + math.abs(d.Z), i = i, j = j })
		end
	end
	table.sort(pairs_, function(a, b)
		return a.cost < b.cost
	end)
	local usedP, usedPrim, worst, placed = {}, {}, 0, 0
	local model = Instance.new("Model")
	model.Name = name
	local lowest = math.huge
	for _, pr in ipairs(pairs_) do
		if not usedP[pr.i] and not usedPrim[pr.j] then
			usedP[pr.i] = true
			usedPrim[pr.j] = true
			worst = math.max(worst, pr.cost)
			local prim = prims[pr.j]
			local mp = parts[pr.i]
			local c, hex, emissive = prim[2], prim[4], prim[5]
			lowest = math.min(lowest, c[2] - prim[3][2] / 2)
			if SKIP[hex] then
				mp:Destroy()
				continue
			end
			mp.Name = prim[1]
			mp.Anchored = true
			mp.CFrame = CFrame.new(-c[1], c[2], -c[3])
			mp.Color = Color3.fromHex(REMAP[hex] or hex)
			mp.Material = if emissive then Enum.Material.Neon else Enum.Material.SmoothPlastic
			if CLEAR[hex] then
				mp.Transparency = 0.12
			end
			mp.Reflectance = 0
			mp.CastShadow = not emissive
			mp:SetAttribute("SourceColour", hex)
			mp.Parent = model
			placed += 1
		end
	end
	for i, p in ipairs(parts) do
		if not usedP[i] then
			p:Destroy()
		end
	end
	model.WorldPivot = CFrame.new(0, lowest, 0)
	return model, string.format("%s: %d meshes, %d/%d parts, worst size error %.3f", name, #parts, placed, #prims, worst)
end

return Importer
