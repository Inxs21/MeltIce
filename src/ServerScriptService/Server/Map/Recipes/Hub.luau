--!strict
-- Recipes.Hub: dresses the central hub with the pack models in ServerStorage.AssetLibrary.
-- The graybox stays underneath as collision; every model placed here is paint only.
-- Rerun with the rest of the map (MapBuilder). Only the hub island and the
-- backdrop around it are touched; the zones are left as they are.
--
-- Scale (player ~5.5 studs): pines 25-40 / 45-60 / 60-75, cabins 18-25,
-- shops 25-35, lamps 10, fences 2.6, rocks 3-12, arches 36-44, cliffs 60-120.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")

local GridConfig = require(ReplicatedStorage.Shared.Config.GridConfig)

local Hub = {}

local H = GridConfig.Hub
local Y = H.surface
local TAU = math.pi * 2

type Place = (parent: Instance, name: string, at: Vector3, facing: number, height: number, label: string?) -> Model?

local place: Place
local layer: Folder

local function at(x: number, z: number, dy: number?): Vector3
	return Vector3.new(x, Y + (dy or 0), z)
end

-- Invisible box so painted pieces can still be bumped into.
local function collider(cf: CFrame, size: Vector3, name: string)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Transparency = 1
	p.CanQuery = false
	p.CFrame = cf
	p.Size = size
	p.Parent = layer
end

---------------------------------------------------------------------------
-- Keep-clear map: roads, plaza, buildings, plots and the arena are lanes and
-- rooms; scattered dressing is refused inside them.
---------------------------------------------------------------------------
local blocked: { (Vector3) -> boolean } = {}
local roadBlocked: { (Vector3) -> boolean } = {}

local function segDist(p: Vector3, a: Vector3, b: Vector3): number
	local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local ap = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
	local t = math.clamp(ap:Dot(ab) / ab:Dot(ab), 0, 1)
	return (ap - ab * t).Magnitude
end

local function buildBlocked(village: Instance, plots: Instance)
	table.clear(blocked)
	table.clear(roadBlocked)
	for _, r in ipairs(H.roads) do
		local a, b, w = r.from, r.to, r.width
		table.insert(roadBlocked, function(p)
			return segDist(p, a, b) < w / 2 + 3
		end)
	end
	table.insert(blocked, function(p)
		return Vector3.new(p.X, 0, p.Z).Magnitude < H.plaza.radius + 4
	end)
	table.insert(blocked, function(p)
		return (Vector3.new(p.X, 0, p.Z) - H.arena.center).Magnitude < H.arena.radius + 6
	end)
	local function rect(m: Instance?, pad: number)
		if m and m:IsA("Model") then
			local cf, s = m:GetBoundingBox()
			table.insert(blocked, function(p)
				local l = cf:PointToObjectSpace(Vector3.new(p.X, cf.Y, p.Z))
				return math.abs(l.X) < s.X / 2 + pad and math.abs(l.Z) < s.Z / 2 + pad
			end)
		end
	end
	for _, n in ipairs({ "EquipmentShop", "SellStation", "TokenShop", "Lodge" }) do
		rect(village:FindFirstChild(n), 5)
	end
	for _, plot in ipairs(plots:GetChildren()) do
		rect(plot, 4)
	end
	local terrace = village:FindFirstChild("LodgeTerrace")
	if terrace and terrace:IsA("BasePart") then
		table.insert(blocked, function(p)
			local l = terrace.CFrame:PointToObjectSpace(Vector3.new(p.X, terrace.Position.Y, p.Z))
			return math.abs(l.X) < terrace.Size.X / 2 + 3 and math.abs(l.Z) < terrace.Size.Z / 2 + 3
		end)
	end
end

local function free(p: Vector3, radius: number, ignoreRoads: boolean?): boolean
	if math.abs(p.X) > 212 or p.Z < -212 or p.Z > 205 then
		return false
	end
	for _, dx in ipairs({ 0, radius, -radius }) do
		for _, dz in ipairs({ 0, radius, -radius }) do
			local q = p + Vector3.new(dx, 0, dz)
			for _, f in ipairs(blocked) do
				if f(q) then
					return false
				end
			end
			if not ignoreRoads then
				for _, f in ipairs(roadBlocked) do
					if f(q) then
						return false
					end
				end
			end
		end
	end
	return true
end

---------------------------------------------------------------------------
-- Small groups
---------------------------------------------------------------------------
local function pine(x: number, z: number, h: number, rng: Random)
	local m = place(layer, "SM_Pine_Snowy_Large", at(x, z), rng:NextNumber() * TAU, h, "Pine")
	if m then
		collider(CFrame.new(at(x, z, h * 0.15)), Vector3.new(h * 0.05, h * 0.3, h * 0.05), "PineTrunk")
	end
end

local function footDressing(x: number, z: number, r: number, rng: Random)
	-- rocks, a stump, bushes around the foot of a group; never in a lane
	local kinds = { { "SM_Rock_Snowy_Small", 3, 5 }, { "SM_Stump_Snowy", 2.2, 3 }, { "SM_Bush_Snowy", 3, 4.5 }, { "SM_Bush_Snowy", 3, 4.5 }, { "ROCK_08_ClusterLarge", 4, 7 } }
	for i = 1, 4 do
		local k = kinds[rng:NextInteger(1, #kinds)]
		local a = rng:NextNumber() * TAU
		local d = r * rng:NextNumber(0.7, 1.2)
		local p = at(x + math.cos(a) * d, z + math.sin(a) * d)
		if free(p, 2) then
			place(layer, k[1], p, rng:NextNumber() * TAU, rng:NextNumber(k[2], k[3]), "Foot")
		end
	end
end

-- A grove: one tall pine, the rest stepping down, different turns, never a row.
local function grove(x: number, z: number, seed: number, tier: string, count: number)
	local rng = Random.new(seed)
	local hi, lo = 34, 40
	if tier == "large" then
		hi, lo = 50, 60
	elseif tier == "giant" then
		hi, lo = 66, 84
	end
	local placed = 0
	for i = 1, count * 3 do
		if placed >= count then
			break
		end
		local a = rng:NextNumber() * TAU
		local d = if placed == 0 then 0 else rng:NextNumber(9, 16) * (if tier == "regular" then 0.8 else 1.1)
		local px, pz = x + math.cos(a) * d, z + math.sin(a) * d
		local h = if placed == 0 then rng:NextNumber(hi, lo) else rng:NextNumber(25, math.max(30, hi - 6))
		if free(at(px, pz), h * 0.08 + 1) then
			pine(px, pz, h, rng)
			placed += 1
		end
	end
	footDressing(x, z, 14, rng)
end

---------------------------------------------------------------------------
-- Plaza: crystal fountain, stone ring, benches, crystals and snowbanks.
---------------------------------------------------------------------------
local function plaza(village: Instance)
	for _, c in ipairs(village:GetChildren()) do
		if c.Name == "FountainCrystal" or c.Name == "FountainShard" then
			(c :: BasePart).Transparency = 1
		end
	end
	local centre = place(layer, "SM_Ice_Crystal", at(0, 0, 0.6), 0.4, 17, "FountainCrystal")
	if centre then
		for _, p in ipairs(centre:GetDescendants()) do
			if p:IsA("BasePart") and p.Color.B > 0.95 then
				local l = Instance.new("PointLight")
				l.Color = Color3.fromRGB(170, 220, 255)
				l.Range = 22
				l.Brightness = 1.2
				l.Parent = p
				break
			end
		end
	end
	for i = 1, 5 do
		local a = i / 5 * TAU + 0.3
		place(layer, "SM_Ice_Crystal", at(math.cos(a) * 5.5, math.sin(a) * 5.5, 0.6), a, 6 + (i % 3) * 1.5, "FountainShard")
	end
	-- the four quarters between the roads: two benches facing the fountain,
	-- a crystal group and a snowbank against the kerb behind them
	for q = 0, 3 do
		local mid = q * TAU / 4 + TAU / 8
		for _, off in ipairs({ -0.16, 0.16 }) do
			local a = mid + off
			local p = at(math.cos(a) * 27, math.sin(a) * 27)
			place(layer, "SM_Bench", p, math.atan2(-p.X, -p.Z), 3.4, "Bench")
			collider(CFrame.lookAt(p + Vector3.new(0, 0.9, 0), Vector3.new(0, p.Y + 0.9, 0)), Vector3.new(5.4, 1.8, 1.8), "BenchBox")
		end
		local c = at(math.cos(mid) * 40, math.sin(mid) * 40)
		place(layer, "SM_Ice_Crystal", c, mid, 7, "PlazaCrystal")
		place(layer, "SM_Ice_Crystal", c + Vector3.new(math.cos(mid + 1.4) * 3, 0, math.sin(mid + 1.4) * 3), mid + 2, 4.5, "PlazaCrystal")
		place(layer, "SM_Bush_Snowy", c + Vector3.new(math.cos(mid - 1.3) * 4, 0, math.sin(mid - 1.3) * 4), mid, 3.5, "PlazaBush")
		place(layer, "SNOW_12_SnowbankLarge", at(math.cos(mid) * 50, math.sin(mid) * 50), mid + math.pi / 2, 4, "PlazaBank")
	end
end

---------------------------------------------------------------------------
-- Buildings: pack houses over the hut boxes, with props at the corners.
---------------------------------------------------------------------------
local function frameOf(hut: Model): (CFrame, Vector3)
	local cf, size = hut:GetBoundingBox()
	local door = hut:GetAttribute("DoorPoint")
	local base = Vector3.new(cf.X, Y, cf.Z)
	local look = if typeof(door) == "Vector3" then Vector3.new(door.X, Y, door.Z) - base else Vector3.zAxis
	if look.Magnitude < 0.1 then
		look = Vector3.zAxis
	end
	return CFrame.lookAt(base, base + look.Unit), size
end

local function porch(hut: Model?, seed: number)
	if not hut then
		return
	end
	local rng = Random.new(seed)
	local cf, size = frameOf(hut)
	local w, d = size.X / 2, size.Z / 2
	local function put(name: string, lx: number, lz: number, h: number, turn: number?)
		local p = cf:PointToWorldSpace(Vector3.new(lx, 0, -lz))
		place(layer, name, Vector3.new(p.X, Y, p.Z), math.atan2(cf.LookVector.X, cf.LookVector.Z) + (turn or 0), h, "Porch")
	end
	-- front corners: a lamp on one side of the door, bushes and firewood on the other
	put("SM_Lamp_Post", w + 2.5, d + 1.5, 10)
	put("SM_Bush_Snowy", -w - 2, d - 1, 4)
	put("SM_Firewood_Pile", -w - 2.5, d - 5, 3.4, math.pi / 2)
	put("SM_Bush_Snowy", w + 2.5, d - 4, 3.4)
	-- back and sides: rocks and stumps against the walls
	put("SM_Rock_Snowy_Small", -w - 2, -d + 2, rng:NextNumber(3, 4.5))
	put("SM_Stump_Snowy", w + 2, -d + 1, 2.4)
	put("ROCK_08_ClusterLarge", rng:NextNumber(-w, w) * 0.5, -d - 3, 5.5)
end

---------------------------------------------------------------------------
-- Lamps: the pack lamp post over every box lamp, the light moved into it.
---------------------------------------------------------------------------
local function lamps(village: Instance)
	for _, c in ipairs(village:GetChildren()) do
		if c.Name == "LampPost" and c:IsA("BasePart") then
			c.Transparency = 1
			local base = Vector3.new(c.Position.X, Y, c.Position.Z)
			local m = place(layer, "SM_Lamp_Post", base, math.atan2(-base.X, -base.Z), 10, "Lamp")
			if m then
				for _, p in ipairs(m:GetDescendants()) do
					if p:IsA("BasePart") and p.Material == Enum.Material.Neon then
						local l = Instance.new("PointLight")
						l.Color = Color3.fromRGB(255, 196, 120)
						l.Range = 13
						l.Brightness = 0.55
						l.Shadows = false
						l.Parent = p
						break
					end
				end
			end
		elseif c.Name == "LampHead" and c:IsA("BasePart") then
			c.Transparency = 1
			for _, l in ipairs(c:GetChildren()) do
				if l:IsA("Light") then
					l.Enabled = false
				end
			end
		end
	end
end

---------------------------------------------------------------------------
-- Gates: the ice arch frames the road to the portal and the meadow gate.
---------------------------------------------------------------------------
local function gates(village: Instance)
	place(layer, "HERO_04_LargeIceArch", at(0, -58), 0, 38, "PortalArch")
	for _, c in ipairs(village:GetChildren()) do
		if (c.Name == "GatePillar" or c.Name == "GateLintel") and c:IsA("BasePart") then
			c.Transparency = 1
		end
	end
	local g = H.meadowGate
	place(layer, "HERO_04_LargeIceArch", at(g.X, g.Z), math.pi / 2, 42, "MeadowArch")
	for _, s in ipairs({ -1, 1 }) do
		place(layer, "SM_Ice_Crystal", at(g.X + 6, g.Z + s * 22), 0.5 * s, 8, "GateCrystal")
		place(layer, "SM_Bush_Snowy", at(g.X + 10, g.Z + s * 19), s, 4, "GateBush")
	end
end

---------------------------------------------------------------------------
-- Cliffs: layered lavender cliffs around the island, gaps left at the four
-- bridges; frozen waterfalls and pines on the ledges. Out of reach.
---------------------------------------------------------------------------
local CLIFFS = { "ROCK_12_CliffLarge", "ROCK_11_CliffMedium", "ROCK_15_IcyCliffFormation", "ROCK_13_CliffCorner" }
local WIDTH = { ROCK_12_CliffLarge = 1.74, ROCK_11_CliffMedium = 1.74, ROCK_15_IcyCliffFormation = 1.33, ROCK_13_CliffCorner = 1.6 }

local function cliffs()
	local rng = Random.new(77)
	-- each side: inward normal, along-axis; the bridge gap is the middle 70 studs
	local sides = {
		{ n = Vector3.new(0, 0, 1), o = Vector3.new(0, 0, -232) },
		{ n = Vector3.new(0, 0, -1), o = Vector3.new(0, 0, 228) },
		{ n = Vector3.new(1, 0, 0), o = Vector3.new(-236, 0, 0) },
		{ n = Vector3.new(-1, 0, 0), o = Vector3.new(236, 0, 0) },
	}
	for si, s in ipairs(sides) do
		local along = Vector3.new(s.n.Z, 0, -s.n.X)
		for _, rowDef in ipairs({ { back = 0, lo = 58, hi = 80 }, { back = 42, lo = 90, hi = 120 } }) do
			for _, dir in ipairs({ -1, 1 }) do
				local t = 40 + rng:NextNumber(0, 8)
				while t < 300 do
					local name = CLIFFS[rng:NextInteger(1, #CLIFFS)]
					local h = rng:NextNumber(rowDef.lo, rowDef.hi)
					local w = h * WIDTH[name]
					local c = s.o + along * dir * (t + w * 0.4) - s.n * (rowDef.back + rng:NextNumber(0, 10))
					local facing = math.atan2(s.n.X, s.n.Z) + rng:NextNumber(-0.25, 0.25)
					local clear = not GridConfig.ascentBlocked(c, w * 0.45)
					if clear then
						place(layer, name, Vector3.new(c.X, -6, c.Z), facing, h + 13, "Cliff")
					end
					if rowDef.back == 0 and clear then
						if rng:NextNumber() < 0.35 then
							local f = c + s.n * 14
							place(layer, "HERO_02_FrozenWaterfall", Vector3.new(f.X, -4, f.Z), facing, h * 0.7, "FrozenFall")
						end
					end
					t += w * 0.72
				end
			end
		end
		task.wait()
	end
end

-- The old backdrop peaks were long boxes; each now carries a cliff and stays as its box.
local function peaks(world: Instance?)
	if not world then
		return
	end
	local rng = Random.new(5)
	local n = 0
	for _, p in ipairs(world:GetChildren()) do
		if p:IsA("BasePart") and p.Name:match("^Peak_") then
			local name = CLIFFS[rng:NextInteger(1, #CLIFFS)]
			local base = p.Position - Vector3.new(0, p.Size.Y / 2, 0)
			local look = p.CFrame.LookVector
			local m = place(layer, name, base, math.atan2(look.X, look.Z) + rng:NextNumber(-0.3, 0.3), p.Size.Y * 1.05, "Peak")
			if m then
				p.Transparency = 1
				n += 1
			end
			if n % 30 == 0 then
				task.wait()
			end
		end
	end
end

---------------------------------------------------------------------------
-- Light: blue hour, warm windows, soft fog and snowfall.
---------------------------------------------------------------------------
local function light()
	Lighting.ClockTime = 17.7
	Lighting.Brightness = 2.1
	Lighting.Ambient = Color3.fromRGB(150, 142, 196)
	Lighting.OutdoorAmbient = Color3.fromRGB(160, 156, 210)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 214, 170)
	Lighting.ColorShift_Bottom = Color3.fromRGB(120, 110, 190)
	Lighting.EnvironmentDiffuseScale = 0.4
	Lighting.EnvironmentSpecularScale = 0.1
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.6
	local atm = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	atm.Density = 0.32
	atm.Offset = 0.12
	atm.Color = Color3.fromRGB(206, 204, 240)
	atm.Decay = Color3.fromRGB(136, 120, 196)
	atm.Glare = 0.25
	atm.Haze = 1.4
	atm.Parent = Lighting
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom then
		bloom.Intensity = 0.6
		bloom.Size = 22
		bloom.Threshold = 1.6
	end
end

local function snowfall()
	local box = Instance.new("Part")
	box.Name = "HubSnowfall"
	box.Anchored = true
	box.CanCollide = false
	box.CanQuery = false
	box.CanTouch = false
	box.Transparency = 1
	box.Size = Vector3.new(420, 1, 420)
	box.Position = at(0, 0, 90)
	box.Parent = layer
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
	e.LightEmission = 0.2
	e.Size = NumberSequence.new(0.35)
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.1, 0.15), NumberSequenceKeypoint.new(0.9, 0.15), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(12, 16)
	e.Rate = 260
	e.Speed = NumberRange.new(5, 8)
	e.SpreadAngle = Vector2.new(12, 12)
	e.EmissionDirection = Enum.NormalId.Bottom
	e.Acceleration = Vector3.new(1.5, 0, 0.8)
	e.RotSpeed = NumberRange.new(-40, 40)
	e.Parent = box
end

---------------------------------------------------------------------------
function Hub.build(parent: Instance, placeFn: Place)
	place = placeFn
	local village = parent:FindFirstChild("Village")
	local plots = parent:FindFirstChild("SanctuaryPlots")
	if not village or not plots then
		return
	end
	while village:FindFirstChild("HubDressing2") do
		(village:FindFirstChild("HubDressing2") :: Instance):Destroy()
	end
	layer = Instance.new("Folder")
	layer.Name = "HubDressing2"
	layer.Parent = village
	buildBlocked(village, plots)

	plaza(village)
	lamps(village)
	gates(village)
	for i, n in ipairs({ "EquipmentShop", "SellStation", "TokenShop", "Lodge" }) do
		porch(village:FindFirstChild(n) :: Model?, 100 + i)
	end
	task.wait()

	-- Groves frame the hub from behind its rooms; regular near the shops,
	-- large behind them, giant at the island's corners and edges.
	local groves = {
		{ -112, -150, "large", 4 }, { -170, -110, "large", 3 }, { -196, -176, "giant", 4 }, { -60, -170, "regular", 3 },
		{ -170, -40, "regular", 3 }, { -196, 50, "large", 3 }, { -150, 36, "regular", 2 },
		{ 60, -160, "large", 4 }, { 150, -150, "giant", 4 }, { 170, -60, "large", 3 }, { 186, -190, "giant", 3 },
		{ 120, 36, "regular", 3 }, { 176, 34, "large", 3 },
		{ 74, 44, "regular", 3 }, { 140, -34, "regular", 3 }, { 196, -26, "large", 2 }, { 56, -110, "regular", 2 },
		{ -24, -64, "regular", 2 }, { -128, 46, "regular", 2 }, { -198, -80, "large", 2 },
		{ -196, 196, "giant", 3 }, { -120, 200, "large", 3 }, { 0, 202, "large", 2 }, { 120, 200, "large", 3 }, { 196, 196, "giant", 3 },
		{ -200, 120, "large", 2 }, { 200, 120, "large", 2 },
	}
	for i, g in ipairs(groves) do
		grove(g[1], g[2], 300 + i, g[3], g[4])
		if i % 5 == 0 then
			task.wait()
		end
	end
	-- soft rises in the open corners, not on any lane
	local rng = Random.new(9)
	for _, p in ipairs({ { -150, -190 }, { 100, -200 }, { 200, -120 }, { -205, 10 + 60 }, { 150, 60 }, { -60, 205 }, { 60, 205 } }) do
		local q = at(p[1], p[2], -1)
		if free(q, 8) then
			place(layer, "SNOW_16_HillMedium", q, rng:NextNumber() * TAU, rng:NextNumber(6, 10), "SnowHill")
		end
	end

	cliffs()
	peaks(parent:FindFirstChild("World"))
	light()
	snowfall()

	require(script.Parent.HubDetail).build(parent, { place = place, free = free })
	require(script.Parent.HubPolish).build(parent, { place = place, free = free })
end

return Hub
