--!strict
-- Recipes.Sightlines
-- The climb is the game's promise, so from the spawn, the plaza and the
-- Meadow gateway the player must be able to SEE it: Frosty's Den, the lake,
-- the Golem's hall and the glacier above. This last stage casts a fan of
-- sight rays from each of those eyes to each landmark and removes scenery
-- (trees, cliffs, peaks) standing in the way, then anything that was sitting
-- on a cliff it removed. Buildings, gates and arches are never touched.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GridConfig = require(Shared.Config.GridConfig)

local Sightlines = {}

local REMOVABLE = {
	Pine = true, MidTree = true, FrameFir = true, PocketTree = true,
	Cliff = true, Peak = true, FarPeak = true, LedgePine = true, FrozenFall = true,
}
-- things that sit on cliffs and must go with them
local PERCHED = { LedgePine = true, CliffCrystal = true, FrozenFall = true }

local function eyes(): { Vector3 }
	local H = GridConfig.Hub
	local y = (H.surface or 7) + 12
	return {
		Vector3.new(H.spawn.X, y, H.spawn.Z),
		Vector3.new(30, y, 0),
		Vector3.new(-150, y, 0),
	}
end

local function targets(landmarks: { [string]: CFrame }): { Vector3 }
	local list = {}
	for _, cf in pairs(landmarks) do
		table.insert(list, cf.Position + Vector3.new(0, 30, 0))
	end
	local lake = GridConfig.area("FrozenLake")
	table.insert(list, Vector3.new(lake.origin.X, GridConfig.surface("FrozenLake") + 6, lake.origin.Z))
	local caves = GridConfig.area("GlacierCaves")
	table.insert(list, Vector3.new(caves.origin.X, GridConfig.surface("GlacierCaves") + 40, caves.origin.Z))
	return list
end

-- the removable model a part belongs to, if any
local function ownerOf(part: Instance, map: Instance): Model?
	local node = part.Parent
	local found: Model? = nil
	while node and node ~= map do
		if node:IsA("Model") and REMOVABLE[node.Name] then
			found = node
		end
		node = node.Parent
	end
	return found
end

function Sightlines.build(map: Instance)
	local Ascent = require(script.Parent.Ascent)
	-- collect candidates and make them hittable for the duration
	local candidates: { Instance } = {}
	local restore: { [BasePart]: boolean } = {}
	for _, m in ipairs(map:GetDescendants()) do
		if m:IsA("Model") and REMOVABLE[m.Name] and not m:IsDescendantOf(map:FindFirstChild("Ascent") or map) then
			table.insert(candidates, m)
		end
	end
	for _, m in ipairs(candidates) do
		for _, p in ipairs(m:GetDescendants()) do
			if p:IsA("BasePart") then
				restore[p] = p.CanQuery
				p.CanQuery = true
			end
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = candidates

	local doomed: { [Model]: boolean } = {}
	for _, eye in ipairs(eyes()) do
		for _, target in ipairs(targets(Ascent.landmarks)) do
			local dir = target - eye
			local side = Vector3.new(-dir.Z, 0, dir.X).Unit
			for _, dx in ipairs({ -36, -18, 0, 18, 36 }) do
				for _, dy in ipairs({ -10, 10, 30 }) do
					local goal = target + side * dx + Vector3.new(0, dy, 0)
					local from = eye
					for _ = 1, 30 do
						local ray = goal - from
						local hit = workspace:Raycast(from, ray, params)
						if not hit then break end
						local owner = ownerOf(hit.Instance, map)
						if owner then doomed[owner] = true end
						from = hit.Position + ray.Unit * 0.5
					end
				end
			end
		end
	end

	-- remember the cliffs' footprints before they go
	local cliffBoxes = {}
	for m in pairs(doomed) do
		if m.Name == "Cliff" or m.Name == "Peak" then
			local cf, size = m:GetBoundingBox()
			table.insert(cliffBoxes, { cf = cf, size = size })
		end
	end
	for p, was in pairs(restore) do
		if p.Parent then p.CanQuery = was end
	end
	local removed = 0
	for m in pairs(doomed) do
		m:Destroy()
		removed += 1
	end
	-- anything perched on a removed cliff falls with it
	for _, m in ipairs(map:GetDescendants()) do
		if m:IsA("Model") and PERCHED[m.Name] and m.Parent then
			local pos = m:GetPivot().Position
			for _, b in ipairs(cliffBoxes) do
				local l = b.cf:PointToObjectSpace(pos)
				if math.abs(l.X) < b.size.X / 2 + 3 and math.abs(l.Z) < b.size.Z / 2 + 3 and pos.Y > 9 then
					m:Destroy()
					removed += 1
					break
				end
			end
		end
	end
	map:SetAttribute("SightlinesCleared", removed)
end

return Sightlines
