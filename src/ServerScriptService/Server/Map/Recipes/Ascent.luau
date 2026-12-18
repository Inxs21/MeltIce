--!strict
-- Recipes.Ascent
-- The graybox of the ascending world: everything between the terraces that
-- Recipes.Zones lifts to their heights. Plain boxes, one colour family per
-- job, so the layout can be judged before anything is decorated.
--   paths      gently climbing causeways on stone piers, kerbed both sides
--   landmarks  Frosty's entrance, the Golem's hall, the cave mouth
--   guardians  stand-in figures at true scale, for sightlines only
--   lake       the ice sheet, islands, a dock, cracks
--   caves      the glacier's walls, roof and pillars over the top terrace
--   mountain   massifs that join the terraces and the falls down their faces
--   gate wings walls either side of each barrier so it cannot be skirted

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Build = require(Shared.Util.Build)
local GridConfig = require(Shared.Config.GridConfig)

local Ascent = {}
local A = GridConfig.Ascent

local function box(parent: Instance, family: string, cf: CFrame, size: Vector3, name: string, shade: number?, collide: boolean?): Part
	return Build.box({ parent = parent, family = family, cf = cf, size = size, name = name, shade = shade, collide = collide })
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

---------------------------------------------------------------------------
-- Paths: a slab whose top runs through the path's points, kerbs, and piers
---------------------------------------------------------------------------
-- Where the terraces really are. A terrace's coast breathes with its seed, so
-- a ramp drawn between planned points would stop short of it or bury itself.
-- Each path is fitted to the built land instead: the slope starts where the
-- lower ground ends and finishes where the upper ground begins, with a flat
-- approach laid on the ground at each end.
local function landAt(map: Instance, x: number, z: number, y: number): boolean
	local islands = map:FindFirstChild("Islands")
	if not islands then return false end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { islands }
	local hit = workspace:Raycast(Vector3.new(x, y + 6, z), Vector3.new(0, -12, 0), params)
	return hit ~= nil and math.abs(hit.Position.Y - y) < 0.7
end

local function fit(map: Instance, a: Vector3, b: Vector3, fromStart: boolean): Vector3
	local len = flat(b - a).Magnitude
	local steps = math.max(1, math.floor(len / 2))
	local anchor = if fromStart then a else b
	local found = anchor
	for k = 0, steps do
		local t = if fromStart then k / steps else 1 - k / steps
		local q = a:Lerp(b, t)
		if landAt(map, q.X, q.Z, anchor.Y) then
			found = Vector3.new(q.X, anchor.Y, q.Z)
		else
			break
		end
	end
	return found
end

Ascent.fitted = {} :: { [string]: { Vector3 } }

local function segment(folder: Instance, p: any, a: Vector3, b: Vector3, onGround: boolean, turnA: boolean?, turnB: boolean?)
	local len = (b - a).Magnitude
	if len < 1 then return end
	local cf = CFrame.lookAt((a + b) / 2, b)
	if onGround then
		box(folder, "Cobble", cf * CFrame.new(0, -0.45, 0), Vector3.new(p.width, 1, len + 2), "Approach")
		return
	end
	box(folder, "Cobble", cf * CFrame.new(0, -1, 0), Vector3.new(p.width, 2, len + 3), "Ramp")
	-- Kerbs stop short of a turn, so the walkway leaving a landing is not
	-- crossed by the kerb of the one arriving.
	local cutA = if turnA then 5 else -1.5
	local cutB = if turnB then 5 else -1.5
	local kl = len - cutA - cutB
	if kl > 2 then
		for _, s in ipairs({ -1, 1 }) do
			box(folder, "Stone", cf * CFrame.new(s * (p.width / 2 + 0.7), 0.4, (cutB - cutA) / 2), Vector3.new(1.4, 2.4, kl), "Kerb", 1)
		end
	end
	-- piers down to the valley floor every 18 studs, so it reads as a viaduct
	local steps = math.max(1, math.floor(len / 18))
	for k = 0, steps do
		local q = a:Lerp(b, k / steps)
		local h = q.Y + 12
		local c = Vector3.new(q.X, q.Y - 2 - h / 2, q.Z)
		box(folder, "Stone", CFrame.lookAt(c, c + flat(b - a)), Vector3.new(p.width - 6, h, 7), "Pier", -1)
	end
end

local function path(parent: Instance, p: any)
	local folder = Instance.new("Folder")
	folder.Name = p.name
	local map = parent.Parent :: Instance
	local pts = table.clone(p.points)
	local n = #pts
	-- ground ends: the planned end points sit on terraces; slope between fits
	local s = fit(map, pts[1], pts[2], true)
	local e = fit(map, pts[n - 1], pts[n], false)
	-- Each turn is a round landing, flat at the turn's height: the ramps meet
	-- it at its rim, not its centre, so there is no lip to step up.
	local r = p.width / 2 + 4
	local route = { pts[1], s }
	local kinds = { "ground" }          -- kind of the segment that starts at route[i]
	for k = 2, n - 1 do
		local P = pts[k]
		local dIn = flat(P - pts[k - 1]).Unit
		local dOut = flat(pts[k + 1] - P).Unit
		table.insert(kinds, "rampToTurn")
		table.insert(route, P - dIn * r)
		table.insert(kinds, "landing")
		table.insert(route, P)
		table.insert(kinds, "landing")
		table.insert(route, P + dOut * r)
	end
	table.insert(kinds, if n > 2 then "rampFromTurn" else "ramp")
	table.insert(route, e)
	table.insert(kinds, "ground")
	table.insert(route, pts[n])
	Ascent.fitted[p.name] = route
	A.fitted = Ascent.fitted
	for k = 1, #route - 1 do
		local kind = kinds[k]
		if kind ~= "landing" then
			-- a ramp that leaves one turn and reaches the next is both
			local fromTurn = k > 2 and kinds[k - 1] == "landing"
			local toTurn = kinds[k + 1] == "landing"
			segment(folder, p, route[k], route[k + 1], kind == "ground", fromTurn, toTurn)
		end
	end
	-- a round landing where a path turns
	for k = 2, n - 1 do
		local a = pts[k]
		local land = box(folder, "Cobble", CFrame.new(a - Vector3.new(0, 1, 0)) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(2, p.width + 8, p.width + 8), "Landing")
		land.Shape = Enum.PartType.Cylinder
		box(folder, "Stone", CFrame.new(a.X, (a.Y - 2) / 2 - 6, a.Z), Vector3.new(p.width, a.Y + 10, p.width), "LandingPier", -1)
	end
	folder.Parent = parent
end

---------------------------------------------------------------------------
-- Landmarks: two pillars, a lintel, a name board; scaled per milestone
---------------------------------------------------------------------------
Ascent.landmarks = {} :: { [string]: CFrame }

local function landmark(parent: Instance, spec: any, title: string, family: string, accent: string)
	local folder = Instance.new("Folder")
	folder.Name = title:gsub("%W", "")
	local at, look, w, h = spec.at, flat(spec.look).Unit, spec.width, spec.height
	local route = spec.path and Ascent.fitted[spec.path]
	if route and #route >= 3 then
		-- the top of the last ramp, a few studs onto the terrace
		local e, before = route[#route - 1], route[#route - 2]
		look = flat(e - before).Unit
		at = e + look * 6
	end
	local cf = CFrame.lookAt(at, at + look)
	Ascent.landmarks[title] = cf
	local pw = math.max(6, w * 0.16)
	for _, s in ipairs({ -1, 1 }) do
		local p = cf * CFrame.new(s * (w / 2 + pw / 2), 0, 0)
		box(folder, "Stone", p * CFrame.new(0, 2, 0), Vector3.new(pw + 4, 4, pw + 4), "LandmarkBase", -1)
		box(folder, family, p * CFrame.new(0, h / 2, 0), Vector3.new(pw, h, pw), "LandmarkPillar")
		box(folder, "Snow", p * CFrame.new(0, h + 0.6, 0), Vector3.new(pw + 1, 1.2, pw + 1), "LandmarkSnow")
		-- crystals at the foot, stand-ins for the ice clusters
		box(folder, accent, p * CFrame.new(-s * (pw / 2 + 2), 5, -5) * CFrame.Angles(0, 0, s * 0.25), Vector3.new(3, 10, 3), "LandmarkCrystal")
	end
	box(folder, family, cf * CFrame.new(0, h + 2.5, 0), Vector3.new(w + pw * 2 + 4, 5, pw), "LandmarkLintel", 1)
	box(folder, "Snow", cf * CFrame.new(0, h + 5.4, 0), Vector3.new(w + pw * 2 + 5, 0.9, pw + 1), "LandmarkSnow")
	local board = box(folder, "WoodDark", cf * CFrame.new(0, h + 6 + w * 0.09, 0), Vector3.new(w * 0.8, w * 0.18, 1.2), "LandmarkBoard")
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 20
		gui.Parent = board
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(0.94, 0.86)
		t.Position = UDim2.fromScale(0.03, 0.07)
		t.BackgroundTransparency = 1
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.Text = title
		t.TextColor3 = Color3.fromRGB(255, 240, 214)
		t.TextStrokeTransparency = 0.4
		t.Parent = gui
	end
	folder.Parent = parent
end

---------------------------------------------------------------------------
-- Guardian stand-ins at true scale
---------------------------------------------------------------------------
local function ball(parent: Instance, family: string, at: Vector3, d: number, name: string)
	local p = box(parent, family, CFrame.new(at), Vector3.new(d, d, d), name)
	p.Shape = Enum.PartType.Ball
	return p
end

local function frosty(parent: Instance, at: Vector3, facing: Vector3)
	local m = Instance.new("Model")
	m.Name = "Frosty_Standin"
	local cf = CFrame.lookAt(at, at + facing)
	ball(m, "Snow", (cf * CFrame.new(0, 9, 0)).Position, 19, "Body")
	ball(m, "Snow", (cf * CFrame.new(0, 22, 0)).Position, 14, "Chest")
	ball(m, "Snow", (cf * CFrame.new(0, 32.5, 0)).Position, 10, "Head")
	box(m, "Heat", cf * CFrame.new(0, 32.5, -6) * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(1.4, 4, 1.4), "Nose")
	box(m, "Void", cf * CFrame.new(0, 38.5, 0), Vector3.new(8, 1, 8), "HatBrim")
	box(m, "Void", cf * CFrame.new(0, 42, 0), Vector3.new(6, 6, 6), "HatTop")
	for _, s in ipairs({ -1, 1 }) do
		box(m, "WoodDark", cf * CFrame.new(s * 11, 25, 0) * CFrame.Angles(0, 0, s * 0.6), Vector3.new(10, 1.2, 1.2), "Arm")
	end
	-- a giant: about 70 studs to the hat, fourteen players tall
	m.WorldPivot = cf
	m:ScaleTo(1.6)
	m.Parent = parent
end

local function golem(parent: Instance, at: Vector3, facing: Vector3)
	local m = Instance.new("Model")
	m.Name = "Golem_Standin"
	local cf = CFrame.lookAt(at, at + facing)
	for _, s in ipairs({ -1, 1 }) do
		box(m, "DeepIce", cf * CFrame.new(s * 6, 8, 0), Vector3.new(7, 16, 8), "Leg")
		box(m, "DeepIce", cf * CFrame.new(s * 17, 26, 0) * CFrame.Angles(0, 0, s * 0.15), Vector3.new(8, 24, 8), "Arm")
		box(m, "Crystal", cf * CFrame.new(s * 13, 42, 1) * CFrame.Angles(0, 0, s * 0.4), Vector3.new(4, 10, 4), "ShoulderCrystal")
	end
	box(m, "Ice", cf * CFrame.new(0, 28, 0), Vector3.new(26, 22, 14), "Torso")
	box(m, "Ice", cf * CFrame.new(0, 44, 0), Vector3.new(12, 10, 11), "Head")
	box(m, "Crystal", cf * CFrame.new(0, 44, -5.6), Vector3.new(7, 1.6, 0.4), "Eyes")
	-- bigger again than Frosty: about 90 studs
	m.WorldPivot = cf
	m:ScaleTo(1.85)
	m.Parent = parent
end

---------------------------------------------------------------------------
-- Frozen Lake: an ice sheet with islands, cracks and a dock
---------------------------------------------------------------------------
local function lake(parent: Instance)
	local area = GridConfig.area("FrozenLake")
	local y = GridConfig.surface("FrozenLake")
	local c = area.origin
	local folder = Instance.new("Folder")
	folder.Name = "LakeGraybox"
	local sheet = box(folder, "Ice", CFrame.new(c.X + 10, y + 0.06, c.Z - 10) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.12, 150, 150), "LakeIce", 0, false)
	sheet.Shape = Enum.PartType.Cylinder
	sheet.Size = Vector3.new(0.12, 120, 150)
	sheet.CFrame = CFrame.new(c.X + 10, y + 0.06, c.Z - 10) * CFrame.Angles(0, math.pi / 2, math.pi / 2)
	for i, isl in ipairs({ { 30, -30, 16 }, { -18, 22, 11 }, { 44, 26, 8 } }) do
		local p = box(folder, "Snow", CFrame.new(c.X + isl[1], y + 0.8, c.Z + isl[2]) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(1.6, isl[3] * 2, isl[3] * 2), "Island" .. i)
		p.Shape = Enum.PartType.Cylinder
	end
	for i = 1, 6 do
		local a = i * 1.05
		box(folder, "DeepIce", CFrame.new(c.X + 10 + math.cos(a) * 25, y + 0.14, c.Z - 10 + math.sin(a) * 25) * CFrame.Angles(0, -a, 0), Vector3.new(30, 0.05, 0.6), "Crack", -1, false)
	end
	box(folder, "Wood", CFrame.new(c.X - 40, y + 0.5, c.Z - 54), Vector3.new(8, 1, 22), "Dock")
	folder.Parent = parent
end

---------------------------------------------------------------------------
-- Glacier Caves: an open grotto cut into the glacier. The back and the far
-- side are towering ice; the front, which faces the village, is open, so the
-- crystals and the hanging ice can be seen from the plaza as a reason to climb.
---------------------------------------------------------------------------
local function caves(parent: Instance)
	local area = GridConfig.area("GlacierCaves")
	local y = GridConfig.surface("GlacierCaves")
	local c, hx, hz = area.origin, area.size.X / 2, area.size.Y / 2
	local folder = Instance.new("Folder")
	folder.Name = "CavesGraybox"
	local backZ = c.Z - hz - 6
	-- the glacier's face behind: ragged slabs, never one flat wall
	local x0 = c.X - hx - 10
	local i = 0
	while x0 < c.X + hx + 10 do
		i += 1
		local w = 26 + (i * 7) % 14
		local h = 95 + math.sin(i * 1.9) * 22 + (i % 3) * 8
		box(folder, "DeepIce", CFrame.new(x0 + w / 2, y + h / 2 - 4, backZ - (i % 2) * 6) * CFrame.Angles(0, 0, math.sin(i * 2.7) * 0.05), Vector3.new(w, h, 26), "GlacierFace", (i % 3) - 1)
		x0 += w - 2
	end
	-- the far (west) side steps down toward the front, leaving the mouth open
	local route = Ascent.fitted.CavesRise
	local mouthZ = if route then route[#route - 1].Z else c.Z
	for k = 0, 5 do
		local z = backZ + 16 + k * 30
		if math.abs(z - mouthZ) > 44 then
			local h = 90 - k * 13
			box(folder, "DeepIce", CFrame.new(c.X - hx - 8, y + h / 2 - 4, z), Vector3.new(22, h, 30), "GlacierSide", k % 2)
		end
	end
	-- a shelf of ice reaching out over the back third, the "roof" of the cave
	local shelfY = y + 72
	box(folder, "Ice", CFrame.new(c.X, shelfY, backZ + 40) * CFrame.Angles(math.rad(-6), 0, 0), Vector3.new(hx * 2 - 10, 10, 70), "IceShelf")
	box(folder, "Snow", CFrame.new(c.X, shelfY + 5.6, backZ + 38) * CFrame.Angles(math.rad(-6), 0, 0), Vector3.new(hx * 2 - 14, 1.5, 64), "ShelfSnow")
	-- icicles hanging from the shelf, long ones toward the lip
	for k = 1, 22 do
		local x = c.X - hx + 10 + ((k * 41) % math.floor(hx * 2 - 20))
		local z = backZ + 14 + ((k * 23) % 58)
		local len = 8 + ((k * 7) % 5) * 5 + (z - backZ) * 0.15
		box(folder, "Crystal", CFrame.new(x, shelfY - 5 - len / 2, z), Vector3.new(3, len, 3), "Icicle")
	end
	-- pillars holding the shelf up
	for k, p in ipairs({ { -70, 30 }, { 10, 24 }, { 80, 34 } }) do
		box(folder, "DeepIce", CFrame.new(c.X + p[1], y + (shelfY - y) / 2, backZ + p[2]), Vector3.new(11, shelfY - y, 11), "IcePillar" .. k)
	end
	-- two great ice arches over the open front: the silhouette seen from below
	local function arch(cx: number, cz: number, span: number, rise: number, name: string)
		local segs = 9
		for s = 0, segs - 1 do
			local t0, t1 = s / segs * math.pi, (s + 1) / segs * math.pi
			local p0 = Vector3.new(cx - math.cos(t0) * span / 2, y + math.sin(t0) * rise, cz)
			local p1 = Vector3.new(cx - math.cos(t1) * span / 2, y + math.sin(t1) * rise, cz)
			local mid = (p0 + p1) / 2
			box(folder, "Ice", CFrame.lookAt(mid, p1) , Vector3.new(9, 9, (p1 - p0).Magnitude + 3), name, s % 2)
		end
	end
	arch(c.X - 30, c.Z + 10, 120, 70, "IceArch")
	arch(c.X + 60, c.Z + 50, 80, 48, "IceArch")
	-- crystal clusters, cyan and violet, big enough to read from the plaza
	local CRYSTALS = {
		{ -90, -40, 30, "Crystal" }, { -60, -60, 22, "Aurora" }, { 40, -55, 34, "Crystal" },
		{ 95, -30, 26, "Aurora" }, { 105, 60, 18, "Crystal" }, { -100, 50, 16, "Aurora" },
		{ 0, 75, 14, "Crystal" },
	}
	for k, cr in ipairs(CRYSTALS) do
		local base = Vector3.new(c.X + cr[1], y, c.Z + cr[2])
		for s = 0, 2 do
			local h = cr[3] * (1 - s * 0.28)
			local tilt = (s - 1) * 0.35
			box(folder, cr[4], CFrame.new(base + Vector3.new((s - 1) * 4, 0, (s % 2) * 3)) * CFrame.Angles(tilt * 0.5, k, tilt) * CFrame.new(0, h / 2, 0), Vector3.new(h * 0.22, h, h * 0.22), "CaveCrystal")
		end
	end
	-- a frozen pool and a raised platform
	local pool = box(folder, "DeepIce", CFrame.new(c.X + 50, y + 0.08, c.Z + 5) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.14, 40, 40), "FrozenPool", 0, false)
	pool.Shape = Enum.PartType.Cylinder
	box(folder, "Wood", CFrame.new(c.X - 20, y + 4, backZ + 50), Vector3.new(30, 1, 20), "Platform")
	for _, d in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
		box(folder, "WoodDark", CFrame.new(c.X - 20 + d[1] * 13, y + 2, backZ + 50 + d[2] * 8), Vector3.new(1, 4, 1), "PlatformLeg")
	end
	box(folder, "Wood", CFrame.lookAt(Vector3.new(c.X - 20, y + 2, backZ + 66), Vector3.new(c.X - 20, y + 4, backZ + 60)), Vector3.new(8, 0.8, 12), "PlatformStair")
	folder.Parent = parent
end

---------------------------------------------------------------------------
-- The mountain: massifs that join the terraces, falls down their faces
---------------------------------------------------------------------------
local MASSIFS = {
	-- the west flank behind the guardians' rooms
	{ x = -705, z = -380, sx = 80, sz = 360, top = 150 },
	{ x = -700, z = -660, sx = 90, sz = 170, top = 195 },
	-- the glacier's back wall behind the caves
	{ x = -300, z = -800, sx = 430, sz = 60, top = 245 },
	-- the summit above everything, for the skyline
	{ x = -470, z = -850, sx = 260, sz = 110, top = 335 },
}

local FALLS = {
	-- the lake terrace over its south face, toward the village
	{ x = -300, z = -237, top = 67, bottom = 7, w = 14 },
	{ x = -200, z = -237, top = 67, bottom = 7, w = 18 },
	-- the Golem's terrace into the valley
	{ x = -540, z = -448, top = 87, bottom = 7, w = 14 },
	-- the glacier over the front of the caves
	{ x = -205, z = -538, top = 117, bottom = 7, w = 20 },
	{ x = -330, z = -538, top = 117, bottom = 7, w = 12 },
	-- the flank down to the meadow
	{ x = -663, z = -300, top = 150, bottom = 7, w = 14 },
}

local function mountain(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "MountainGraybox"
	for i, m in ipairs(MASSIFS) do
		box(folder, "SnowShade", CFrame.new(m.x, (m.top - 10) / 2, m.z), Vector3.new(m.sx, m.top + 10, m.sz), "Massif" .. i, -1)
		box(folder, "Snow", CFrame.new(m.x, m.top + 1, m.z), Vector3.new(m.sx - 4, 2, m.sz - 4), "MassifSnow")
	end
	for i, f in ipairs(FALLS) do
		local h = f.top - f.bottom
		local p = box(folder, "Ice", CFrame.new(f.x, f.bottom + h / 2, f.z), Vector3.new(f.w, h, 3), "Fall" .. i, 1, false)
		p.Transparency = 0.15
	end
	folder.Parent = parent
end

---------------------------------------------------------------------------
-- Gate wings: tall walls either side of each barrier, out over the drop
---------------------------------------------------------------------------
-- The valley floor: one snow plain at the village's height that every terrace
-- rises out of, so the world reads as a single mountain valley and not as
-- islands on the sea. Kept west of the portal road and inside the wall ring.
local function valleyFloor(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "ValleyFloor"
	local Terrain = require(script.Parent.Terrain)
	local origin = Vector3.new(-470, 0, -360)
	local size = Vector2.new(760, 1100)
	local mask = function(lx: number, lz: number): boolean
		local x, z = origin.X + lx, origin.Z + lz
		if x > -140 or z > 170 then return false end
		if x > -232 and z > -232 then return false end   -- the village island
		return x * x + z * z < 900 * 900
	end
	local top = GridConfig.GROUND_Y + 1
	Terrain.rasterise(folder, origin, size, mask, "Snow", top - 0.2, 4, "Floor")
	Terrain.rasterise(folder, origin, size, mask, "SnowShade", top - 4.2, 10, "FloorBody")
	folder.Parent = parent
end

local function gateWings(parent: Instance)
	for _, p in ipairs(A.paths) do
		local route = Ascent.fitted[p.name]
		if p.gate and route then
			local dir = flat(route[3] - route[2]).Unit
			local at = route[2] - dir * 3
			local cf = CFrame.lookAt(at, at + dir)
			local half = (p.width + 6) / 2
			-- 40 studs each way along the terrace edge, out over the drop, and
			-- taller than any jump: the barrier is the only way through.
			for _, s in ipairs({ -1, 1 }) do
				box(parent, "Stone", cf * CFrame.new(s * (half + 20), 26, 0), Vector3.new(40, 52, 4), "GateWing")
			end
		end
	end
end

function Ascent.build(parent: Instance)
	local folder = Build.freshFolder(parent, "Ascent")
	for _, p in ipairs(A.paths) do
		path(folder, p)
	end
	task.wait()
	landmark(folder, A.frostyEntrance, "Frosty's Den", "Stone", "Crystal")
	landmark(folder, A.golemEntrance, "Glacier Golem", "DeepIce", "Crystal")
	landmark(folder, A.caveMouth, "Glacier Caves", "DeepIce", "Aurora")
	local fa = GridConfig.area("FrostyArena")
	frosty(folder, Vector3.new(fa.origin.X + 10, GridConfig.surface("FrostyArena"), fa.origin.Z - 20), Vector3.new(0, 0, 1))
	local ga = GridConfig.area("GolemArena")
	golem(folder, Vector3.new(ga.origin.X - 20, GridConfig.surface("GolemArena"), ga.origin.Z), Vector3.new(1, 0, 0))
	lake(folder)
	caves(folder)
	mountain(folder)
	gateWings(folder)
	valleyFloor(folder)
end

return Ascent
