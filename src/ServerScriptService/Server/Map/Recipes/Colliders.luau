--!strict
-- Colliders (v117)
-- Gives solid props one simple invisible collider each, instead of switching
-- collision on for every mesh piece.
--
-- Why: most imported props were CanCollide=false, so players walked through
-- trees, rocks, fences and lamp posts. Turning collision on for the meshes
-- themselves would add thousands of colliders, snag players on branches and
-- trim, and change melt line-of-sight. One box or cylinder per prop, matched
-- to the solid core (trunk, rock body, fence run, post), avoids all three.
--
-- Colliders are CanQuery=false and CanTouch=false: they block walking only,
-- never the melt beam, clicks or arrival checks. A prop that stands on a
-- path, or would box in ice, a gate or a spawn, is skipped and listed in the
-- returned report so a person decides whether to move it.

local Colliders = {}

local TREES = {
	Pine = true, MidTree = true, LedgePine = true, DenPine = true, DenValleyPine = true,
	FrameFir = true, IslandPine = true, PocketTree = true, RoofPine = true,
	SM_Pine_Snowy_Small_Node = true,
}
local ROCKS = {
	ArenaRock = true, BergRock = true, Boulder = true, CaveMouthRock = true, CliffBoulder = true,
	FrontRock = true, IslandRock = true, LandingRock = true, MassifRock = true, PathRock = true,
	SM_Rock_Snowy_Large_Node = true, ShoreRock = true, YardRocks = true,
}
local FENCES = {
	ArenaFence = true, CaveFence = true, PlazaFence = true, RampFence = true,
	SM_Fence_Node = true, TrailFence = true, YardFence = true,
}
-- Things that stand on the ground on a post. Hanging lanterns (arches,
-- doors, bridges, seats) are above head height and stay as they are.
local POSTS = {
	Lamp = true, PlazaLantern = true, RoadLantern = true, TrailLantern = true,
	RampLantern = true, ShoreLantern = true, RimLantern = true, GapLantern = true,
	ArenaLamp = true, ArenaLantern = true, DockLamp = true, MeadowLantern = true,
	IslandLantern = true, CaveLantern = true, GateLantern = true, GolemLamp = true,
	DenLantern = true, BridgeLantern = true, Sign = true,
}

local PATH_WORDS = { "road", "ramp", "bridge", "dock", "path", "stair" }

local function kindOf(model: Instance): string?
	local n = model.Name
	if TREES[n] then return "tree" end
	if ROCKS[n] then return "rock" end
	if FENCES[n] then return "fence" end
	if POSTS[n] then return "post" end
	return nil
end
Colliders.kindOf = kindOf

local function alreadySolid(model: Model): boolean
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and p.CanCollide and p.Transparency < 1 and p.Size.Magnitude > 2
			and not p:GetAttribute("AutoCollider") then
			return true
		end
	end
	return false
end

-- The collider for one prop, or nil for "leave it passable".
local function shapeFor(kind: string, cf: CFrame, size: Vector3): (CFrame?, Vector3?, Enum.PartType?)
	local bottom = cf.Position.Y - size.Y / 2
	if kind == "tree" then
		if size.Y < 7 then
			return nil
		end
		-- The trunk: a column in the middle of the footprint, about an eighth
		-- of the crown's width, up through the lower half of the tree.
		local d = math.clamp(math.min(size.X, size.Z) * 0.13, 1.4, 4.5)
		local h = math.max(8, size.Y * 0.5)
		local c = CFrame.new(cf.Position.X, bottom + h / 2, cf.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
		return c, Vector3.new(h, d, d), Enum.PartType.Cylinder
	elseif kind == "rock" then
		-- Pebbles stay passable; anything a player would walk round is solid.
		if math.min(size.X, size.Z) < 2.5 or size.Y < 2 then
			return nil
		end
		return cf, Vector3.new(size.X * 0.78, size.Y * 0.85, size.Z * 0.78), Enum.PartType.Block
	elseif kind == "fence" then
		local s = Vector3.new(math.max(size.X, 0.8), math.max(size.Y, 3), math.max(size.Z, 0.8))
		return cf * CFrame.new(0, (s.Y - size.Y) / 2, 0), s, Enum.PartType.Block
	elseif kind == "post" then
		if size.Y < 5 or math.max(size.X, size.Z) > 6 then
			return nil
		end
		return CFrame.new(cf.Position.X, bottom + size.Y / 2, cf.Position.Z), Vector3.new(1.2, size.Y, 1.2), Enum.PartType.Block
	end
	return nil
end

local function onPath(cf: CFrame, size: Vector3, ignore: { Instance }): BasePart?
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = false
	local probe = CFrame.new(cf.Position.X, cf.Position.Y - size.Y / 2 - 1, cf.Position.Z)
	for _, p in ipairs(workspace:GetPartBoundsInBox(probe, Vector3.new(size.X * 0.6, 3, size.Z * 0.6), params)) do
		local n = p.Name:lower()
		for _, w in ipairs(PATH_WORDS) do
			if n:find(w) and not n:find("rail") then
				return p
			end
		end
	end
	return nil
end

local icePoints: { Vector3 } = {}

local function blocksSomethingImportant(cf: CFrame, size: Vector3): string?
	-- Ice blocks are about 9 studs and only exist at runtime, so keep every
	-- collider clear of the spawn points themselves.
	local reach = math.max(size.X, size.Z) / 2 + 7
	for _, at in ipairs(icePoints) do
		local d = at - cf.Position
		if math.abs(d.Y) < size.Y / 2 + 10 and Vector2.new(d.X, d.Z).Magnitude < reach then
			return "ice spawn"
		end
	end
	local params = OverlapParams.new()
	params.RespectCanCollide = false
	local map = workspace:FindFirstChild("Map")
	local active = workspace:FindFirstChild("ActiveIce")
	local gates = map and map:FindFirstChild("ZoneGates")
	local arrivals = map and map:FindFirstChild("ZoneArrivals")
	local portals = map and map:FindFirstChild("Portals")
	for _, p in ipairs(workspace:GetPartBoundsInBox(cf, size + Vector3.new(4, 0, 4), params)) do
		if p:IsA("SpawnLocation") then return "spawn" end
		if active and p:IsDescendantOf(active) then return "ice" end
		if gates and p:IsDescendantOf(gates) then return "gate" end
		if arrivals and p:IsDescendantOf(arrivals) then return "arrival" end
		if portals and p:IsDescendantOf(portals) then return "portal" end
		local plots = map and map:FindFirstChild("SanctuaryPlots")
		if plots and p:IsDescendantOf(plots) and p.CanCollide == false and p.Transparency < 1 then return "sanctuary spot" end
		if p.Name:find("^Spawn") or p.Name:find("IceSpot") then return "spawn point" end
	end
	return nil
end

export type Report = { made: { [string]: number }, skipped: { string }, onPaths: { string } }

function Colliders.build(map: Instance): Report
	local report: Report = { made = {}, skipped = {}, onPaths = {} }
	for _, d in ipairs(map:GetDescendants()) do
		if d:IsA("BasePart") and d:GetAttribute("AutoCollider") then
			d:Destroy()
		end
	end

	icePoints = {}
	local spawnRoot = map:FindFirstChild("IceSpawnPoints")
	if spawnRoot then
		for _, d in ipairs(spawnRoot:GetDescendants()) do
			if d:IsA("BasePart") then
				table.insert(icePoints, d.Position)
			elseif d:IsA("Attachment") then
				table.insert(icePoints, d.WorldPosition)
			end
		end
	end

	local todo: { Model } = {}
	for _, m in ipairs(map:GetDescendants()) do
		if m:IsA("Model") and kindOf(m) then
			table.insert(todo, m)
		end
	end

	for i, model in ipairs(todo) do
		local kind = kindOf(model) :: string
		if not alreadySolid(model) then
			local ok, cf, size = pcall(function()
				return model:GetBoundingBox()
			end)
			if ok and cf and size then
				local ccf, csize, shape = shapeFor(kind, cf, size)
				if ccf and csize and shape then
					local where = `{model.Name} at {math.floor(cf.Position.X)},{math.floor(cf.Position.Y)},{math.floor(cf.Position.Z)}`
					local path = if kind ~= "fence" then onPath(cf, size, { model }) else nil
					local important = blocksSomethingImportant(ccf, if shape == Enum.PartType.Cylinder then Vector3.new(csize.Y, csize.X, csize.Z) else csize)
					if path then
						table.insert(report.onPaths, `{where} on {path.Name}`)
					elseif important then
						table.insert(report.skipped, `{where} (would block {important})`)
					else
						local c = Instance.new("Part")
						c.Name = "Collider"
						c.Shape = shape
						c.Size = csize
						c.CFrame = ccf
						c.Anchored = true
						c.CanCollide = true
						c.CanQuery = false
						c.CanTouch = false
						c.CastShadow = false
						c.Transparency = 1
						c.Massless = true
						c:SetAttribute("AutoCollider", kind)
						c.Parent = model
						report.made[kind] = (report.made[kind] or 0) + 1
					end
				end
			end
		end
		if i % 150 == 0 then
			task.wait()
		end
	end
	return report
end

return Colliders
