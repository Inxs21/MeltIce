--!strict
-- Recipes.HubDetail: the richness pass over the hub, after Recipes.Hub.
--   1 paving: staggered stone courses on every road, a kerb row, rings on the plaza
--   2 plaza: raised basin, planters, fence arcs, firs framing the quarters
--   3 buildings: crates, barrels, firewood, lanterns, signs, steps, small fences
--   4 sanctuary: stone corner pillars, gate lanterns, yard corners, lantern posts
--      between plots, pockets with a campfire and firs beside the rows
--   5 interior groves of mixed firs and pines with bushes, logs and rocks
--   6 shoreline boulders, ancient pines and ice on the cliffs
--   7 micro detail: tufts, cones, pebbles, frost, snow clumps on free snow
-- Every stone and crate is a flat colour with a step lighter or darker; matte.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GridConfig = require(ReplicatedStorage.Shared.Config.GridConfig)

local HubDetail = {}
local H = GridConfig.Hub
local Y = H.surface
local TAU = math.pi * 2

local place: any
local free: (Vector3, number, boolean?) -> boolean
local layer: Folder
local rayParams = RaycastParams.new()

local STONE = { Color3.fromRGB(196, 194, 224), Color3.fromRGB(184, 181, 214), Color3.fromRGB(207, 205, 232), Color3.fromRGB(190, 184, 216) }
local KERB = Color3.fromRGB(150, 145, 186)
local SNOW = Color3.fromRGB(239, 243, 252)
local WOOD = Color3.fromRGB(178, 132, 88)
local WOOD_DARK = Color3.fromRGB(140, 99, 66)
local BAND = Color3.fromRGB(98, 92, 122)

local function groundY(x: number, z: number): number
	local hit = workspace:Raycast(Vector3.new(x, Y + 40, z), Vector3.new(0, -80, 0), rayParams)
	return if hit then hit.Position.Y else Y
end

local function box(cf: CFrame, size: Vector3, color: Color3, name: string, collide: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = collide == true
	p.CanQuery = collide == true
	p.CanTouch = false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.CFrame = cf
	p.Size = size
	p.Parent = layer
	return p
end

local function put(name: string, x: number, z: number, facing: number, h: number, label: string?): Model?
	return place(layer, name, Vector3.new(x, groundY(x, z), z), facing, h, label or "Detail")
end

local function light(m: Model?, range: number, bright: number)
	if not m then
		return
	end
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") and p.Material == Enum.Material.Neon then
			local l = Instance.new("PointLight")
			l.Color = Color3.fromRGB(255, 190, 115)
			l.Range = range
			l.Brightness = bright
			l.Parent = p
			return
		end
	end
end

local function onRoad(p: Vector3, pad: number): boolean
	for _, r in ipairs(H.roads) do
		local a, b = r.from, r.to
		local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local ap = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
		local t = math.clamp(ap:Dot(ab) / ab:Dot(ab), 0, 1)
		if (ap - ab * t).Magnitude < r.width / 2 + pad then
			return true
		end
	end
	return Vector3.new(p.X, 0, p.Z).Magnitude < H.plaza.radius + pad
end

---------------------------------------------------------------------------
-- Kit pieces built from boxes
---------------------------------------------------------------------------
local function crate(cf: CFrame, s: number)
	local c = box(cf * CFrame.new(0, s / 2, 0), Vector3.new(s, s, s), WOOD, "Crate", true)
	for _, ax in ipairs({ CFrame.new(0, 0, s / 2 + 0.03), CFrame.new(0, 0, -s / 2 - 0.03) }) do
		box(c.CFrame * ax * CFrame.Angles(0, 0, math.rad(45)), Vector3.new(s * 1.25, s * 0.16, 0.08), WOOD_DARK, "CratePlank")
	end
	box(c.CFrame * CFrame.new(0, s / 2 + 0.12, 0), Vector3.new(s * 0.86, 0.25, s * 0.8), SNOW, "CrateSnow")
end

local function barrel(pos: Vector3, h: number)
	local r = h * 0.36
	local c = box(CFrame.new(pos + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(h, r * 2, r * 2), Color3.fromRGB(160, 112, 72), "Barrel", true)
	c.Shape = Enum.PartType.Cylinder
	for _, dy in ipairs({ -h * 0.3, h * 0.3 }) do
		local b = box(c.CFrame * CFrame.new(dy, 0, 0), Vector3.new(0.18, r * 2 + 0.12, r * 2 + 0.12), BAND, "BarrelBand")
		b.Shape = Enum.PartType.Cylinder
	end
	local s = box(CFrame.new(pos + Vector3.new(0, h + 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.3, r * 1.7, r * 1.7), SNOW, "BarrelSnow")
	s.Shape = Enum.PartType.Cylinder
end

local function pillar(pos: Vector3, h: number)
	box(CFrame.new(pos + Vector3.new(0, h / 2, 0)), Vector3.new(1.6, h, 1.6), KERB, "Pillar", true)
	box(CFrame.new(pos + Vector3.new(0, h + 0.25, 0)), Vector3.new(1.9, 0.5, 1.9), SNOW, "PillarSnow")
end

---------------------------------------------------------------------------
-- 1. Paving
---------------------------------------------------------------------------
local paved: { { a: Vector3, b: Vector3, w: number } } = {}

local function inPaved(p: Vector3): boolean
	for _, s in ipairs(paved) do
		local ab = Vector3.new(s.b.X - s.a.X, 0, s.b.Z - s.a.Z)
		local ap = Vector3.new(p.X - s.a.X, 0, p.Z - s.a.Z)
		local t = math.clamp(ap:Dot(ab) / ab:Dot(ab), 0, 1)
		if (ap - ab * t).Magnitude < s.w / 2 - 0.5 then
			return true
		end
	end
	return false
end

local function paveRoad(r: any, rng: Random)
	local a, b, w = r.from, r.to, r.width
	local dir = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local L = dir.Magnitude
	dir = dir.Unit
	local perp = Vector3.new(-dir.Z, 0, dir.X)
	local top = groundY((a.X + b.X) / 2, (a.Z + b.Z) / 2)
	local inner = w - 2.8
	local lanes = math.max(2, math.floor(inner / 3.4))
	local lw = inner / lanes
	local yaw = CFrame.lookAt(Vector3.zero, dir)
	local function stone(t: number, off: number, len: number, wid: number, color: Color3, hgt: number, name: string)
		local p = Vector3.new(a.X, 0, a.Z) + dir * t + perp * off
		if Vector3.new(p.X, 0, p.Z).Magnitude < H.plaza.radius - 1 or inPaved(p) then
			return
		end
		box(CFrame.new(p.X, top + hgt / 2 - 0.05, p.Z) * yaw.Rotation * CFrame.Angles(0, rng:NextNumber(-0.02, 0.02), 0), Vector3.new(wid, hgt, len), color, name)
	end
	for lane = 0, lanes - 1 do
		local off = -inner / 2 + lw * (lane + 0.5)
		local t = if lane % 2 == 0 then 0 else -2.1
		while t < L do
			local len = rng:NextNumber(3.6, 4.6)
			stone(t + len / 2, off, len - 0.2, lw - 0.2, STONE[rng:NextInteger(1, #STONE)], 0.26, "Paving")
			t += len
		end
	end
	for _, side in ipairs({ -1, 1 }) do
		local t = 0
		while t < L do
			local len = rng:NextNumber(2.6, 3.4)
			stone(t + len / 2, side * (w / 2 - 0.7), len - 0.25, 1.25, KERB, 0.5, "KerbStone")
			t += len
		end
	end
	table.insert(paved, { a = a, b = b, w = w })
	-- shoulders: snow lips, pebbles, tufts and the odd lantern, never on another lane
	local t = rng:NextNumber(2, 6)
	local n = 0
	while t < L do
		for _, side in ipairs({ -1, 1 }) do
			local off = side * (w / 2 + rng:NextNumber(1.2, 2.6))
			local p = Vector3.new(a.X, 0, a.Z) + dir * t + perp * off
			if not onRoad(p, 0.3) and free(p, 1, true) then
				local roll = rng:NextNumber()
				local face = math.atan2(dir.X, dir.Z) + rng:NextNumber(-0.4, 0.4)
				if roll < 0.45 then
					put(if rng:NextNumber() < 0.5 then "SM_Snowdrift" else "SNOW_13_SnowDrift", p.X, p.Z, face, rng:NextNumber(1.1, 1.8), "Shoulder")
				elseif roll < 0.62 then
					put("ROCK_01_SmallSnowy", p.X, p.Z, rng:NextNumber() * TAU, rng:NextNumber(1.2, 2.2), "Shoulder")
				elseif roll < 0.78 then
					put("PLANT_01_GrassSnowy", p.X, p.Z, rng:NextNumber() * TAU, rng:NextNumber(1.2, 1.8), "Shoulder")
				elseif roll < 0.88 then
					put("SM_Holly_Bush", p.X, p.Z, face, rng:NextNumber(1.8, 2.4), "Shoulder")
				elseif n % 2 == 0 then
					light(put("PROP_10_LanternPost", p.X, p.Z, face, 6.5, "RoadLantern"), 9, 0.45)
				end
			end
		end
		n += 1
		t += rng:NextNumber(5, 8.5)
	end
end

local function pavePlaza(rng: Random)
	local top = groundY(30, 0)
	local r = 13.4
	while r < H.plaza.radius - 1 do
		local ringW = rng:NextNumber(2.8, 3.4)
		local circ = TAU * (r + ringW / 2)
		local n = math.floor(circ / 4.4)
		local start = rng:NextNumber() * TAU
		local tone = if math.floor(r / 3) % 4 == 3 then 2 else 0
		for i = 0, n - 1 do
			local ang = start + i / n * TAU
			local rr = r + ringW / 2
			local p = Vector3.new(math.cos(ang) * rr, 0, math.sin(ang) * rr)
			local len = circ / n - 0.2
			local c = if tone == 2 then STONE[2] else STONE[rng:NextInteger(1, #STONE)]
			box(CFrame.new(p.X, top + 0.12, p.Z) * CFrame.Angles(0, -ang, 0), Vector3.new(ringW - 0.2, 0.26, len + 0.15), c, "PlazaStone")
		end
		r += ringW
	end
	-- a darker band to mark the edge, broken where the roads come in
	local edge = H.plaza.radius - 1.2
	local n = math.floor(TAU * edge / 3)
	for i = 0, n - 1 do
		local ang = i / n * TAU
		local p = Vector3.new(math.cos(ang) * edge, 0, math.sin(ang) * edge)
		box(CFrame.new(p.X, top + 0.25, p.Z) * CFrame.Angles(0, -ang, 0), Vector3.new(1.4, 0.5, TAU * edge / n - 0.3), KERB, "PlazaEdge")
	end
end

---------------------------------------------------------------------------
-- 2. Plaza centrepiece and framing
---------------------------------------------------------------------------
local function plaza(rng: Random)
	-- each quarter: a planter (snow bed, small fir, holly, crystal), a fence arc
	-- along the edge with lanterns, and firs framing the plaza from outside
	for q = 0, 3 do
		local mid = q * TAU / 4 + TAU / 8
		local c = Vector3.new(math.cos(mid) * 34, 0, math.sin(mid) * 34)
		local bed = box(CFrame.new(c.X, groundY(c.X, c.Z) + 0.45, c.Z) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.9, 9, 9), KERB, "PlanterRim")
		bed.Shape = Enum.PartType.Cylinder
		local soil = box(bed.CFrame * CFrame.new(0.15, 0, 0), Vector3.new(0.9, 8, 8), SNOW, "PlanterSnow")
		soil.Shape = Enum.PartType.Cylinder
		put("TREE_11_FirSmallSnowy", c.X, c.Z, mid, 9, "PlanterFir")
		put("SM_Holly_Bush", c.X + math.cos(mid + 1.6) * 2.6, c.Z + math.sin(mid + 1.6) * 2.6, mid, 2.2, "PlanterHolly")
		put("SM_Ice_Crystal", c.X + math.cos(mid - 1.7) * 2.6, c.Z + math.sin(mid - 1.7) * 2.6, mid, 3.4, "PlanterCrystal")
		put("PLANT_05_BushSmall", c.X + math.cos(mid + math.pi) * 2.8, c.Z + math.sin(mid + math.pi) * 2.8, mid, 1.8, "PlanterBush")
		-- fence arc just outside the plaza edge, between the road mouths
		for k = -3, 3 do
			local a = mid + k * 0.085
			local rr = H.plaza.radius + 1.6
			local p = Vector3.new(math.cos(a) * rr, 0, math.sin(a) * rr)
			if not onRoad(p * 1.0, -H.plaza.radius) then
				local isRoadMouth = false
				for _, r in ipairs(H.roads) do
					local f = r.from
					if Vector3.new(f.X, 0, f.Z).Magnitude < H.plaza.radius + 2 then
						local ra = math.atan2(f.Z, f.X)
						local d = math.abs((a - ra + math.pi) % TAU - math.pi)
						if d < (r.width / 2 + 4) / rr then
							isRoadMouth = true
						end
					end
				end
				if not isRoadMouth then
					put("PROP_01_FenceStraightSnowy", p.X, p.Z, -a, 2.6, "PlazaFence")
					if k == -3 or k == 3 then
						light(put("SM_Lantern", p.X, p.Z, a, 2.2, "PlazaLantern"), 8, 0.5)
					end
				end
			end
		end
		for k = 1, 3 do
			local a = mid + rng:NextNumber(-0.35, 0.35)
			local rr = H.plaza.radius + rng:NextNumber(7, 14)
			local p = Vector3.new(math.cos(a) * rr, 0, math.sin(a) * rr)
			if free(p, 2, true) and not onRoad(p, 2) then
				put(if k == 1 then "TREE_09_FirLargeSnowy" else "TREE_10_FirMediumSnowy", p.X, p.Z, rng:NextNumber() * TAU, rng:NextNumber(14, 22), "FrameFir")
				put("PLANT_06_BushMedium", p.X + 3, p.Z + 2, 0, 2.4, "FrameBush")
			end
		end
	end
end

---------------------------------------------------------------------------
-- 3. Buildings staged as lived-in places
---------------------------------------------------------------------------
local function stage(hut: Model?, rng: Random, kind: string)
	if not hut then
		return
	end
	local cf, size = hut:GetBoundingBox()
	local door = hut:GetAttribute("DoorPoint")
	local base = Vector3.new(cf.X, 0, cf.Z)
	local look = if typeof(door) == "Vector3" then (Vector3.new(door.X, 0, door.Z) - base).Unit else Vector3.zAxis
	local frame = CFrame.lookAt(base, base + look)
	local w, d = size.X / 2, size.Z / 2
	if math.abs(look.X) > 0.7 then
		w, d = size.Z / 2, size.X / 2
	end
	local function L(lx: number, lz: number): Vector3
		return frame:PointToWorldSpace(Vector3.new(lx, 0, -lz))
	end
	local yaw = math.atan2(look.X, look.Z)
	-- steps up to the door
	for i = 0, 1 do
		local p = L(0, d + 0.8 + i * 1.3)
		box(CFrame.new(p.X, groundY(p.X, p.Z) + 0.35 - i * 0.18, p.Z) * CFrame.Angles(0, yaw, 0), Vector3.new(7 - i, 0.7 - i * 0.35, 1.3), KERB, "Step", true)
	end
	-- crates and a barrel stacked by one front corner
	local cpos = L(w - 1.5, d + 2.5)
	crate(CFrame.new(cpos.X, groundY(cpos.X, cpos.Z), cpos.Z) * CFrame.Angles(0, yaw + 0.2, 0), 2.6)
	crate(CFrame.new(cpos.X, groundY(cpos.X, cpos.Z) + 2.6, cpos.Z) * CFrame.Angles(0, yaw - 0.15, 0), 2)
	local c2 = L(w - 4.3, d + 2.2)
	crate(CFrame.new(c2.X, groundY(c2.X, c2.Z), c2.Z) * CFrame.Angles(0, yaw - 0.3, 0), 2.1)
	local bp = L(w + 1.6, d + 0.4)
	barrel(Vector3.new(bp.X, groundY(bp.X, bp.Z), bp.Z), 3)
	local bp2 = L(-w - 1.8, -d + 3)
	barrel(Vector3.new(bp2.X, groundY(bp2.X, bp2.Z), bp2.Z), 2.6)
	-- lanterns either side of the door, a bench under the window
	for _, s in ipairs({ -1, 1 }) do
		local lp = L(s * 4.6, d + 1.2)
		light(put("SM_Lantern", lp.X, lp.Z, yaw, 2.2, "DoorLantern"), 10, 0.6)
	end
	local bench = L(-w + 4.5, d + 2.4)
	put("PROP_08_WinterBench", bench.X, bench.Z, yaw, 2.4, "PorchBench")
	-- side yard: firewood stack, log, snow pile, small fence run, a sign
	local s1 = L(-w - 3, d - 4)
	put("PROP_11_FirewoodStackSnowy", s1.X, s1.Z, yaw + math.pi / 2, 3.2, "Woodstack")
	local s2 = L(-w - 3.5, -2)
	put("LOG_02_FallenLogSnowy", s2.X, s2.Z, yaw + 1.3, 1.6, "Log")
	local s3 = L(w + 3, -d + 1)
	put("SM_Snow_Pile", s3.X, s3.Z, rng:NextNumber() * TAU, 2.2, "SnowPile")
	for k = 0, 2 do
		local f = L(w + 2.2, -d + 4.5 + k * 3.3)
		put("PROP_01_FenceStraightSnowy", f.X, f.Z, yaw + math.pi / 2, 2.4, "YardFence")
	end
	local sp = L(w + 5, d + 5)
	put("PROP_05_DirectionSignSnowy", sp.X, sp.Z, yaw + 0.4, 4.2, "Sign")
	-- icicles along the front eave
	for _, s in ipairs({ -0.55, 0, 0.55 }) do
		local ip = L(s * w, d + 0.3)
		local top = groundY(ip.X, ip.Z)
		place(layer, "SM_Icicles", Vector3.new(ip.X, top + size.Y * 0.42, ip.Z), yaw, 1.4, "Icicles")
	end
	if kind == "sell" then
		local sl = L(w + 6, d - 4)
		put("SM_Sleigh", sl.X, sl.Z, yaw + 2.2, 3.4, "Sleigh")
	elseif kind == "token" then
		local gp = L(-w + 2, d + 3)
		put("SM_Gift_Pile", gp.X, gp.Z, yaw, 2, "Gifts")
	elseif kind == "shop" then
		local mb = L(-w - 2, d + 2.5)
		put("SM_Mailbox", mb.X, mb.Z, yaw, 3.6, "Mailbox")
	end
end

---------------------------------------------------------------------------
-- 4. Sanctuary neighbourhood
---------------------------------------------------------------------------
local function sanctuary(plots: Instance, rng: Random)
	for _, plot in ipairs(plots:GetChildren()) do
		if not plot:IsA("Model") or not plot.PrimaryPart then
			continue
		end
		local pad = plot.PrimaryPart :: BasePart
		local arrival = plot:GetAttribute("ArrivalPoint")
		local c = Vector3.new(pad.Position.X, 0, pad.Position.Z)
		local front = if typeof(arrival) == "Vector3" then (Vector3.new(arrival.X, 0, arrival.Z) - c).Unit else Vector3.zAxis
		local right = Vector3.new(-front.Z, 0, front.X)
		local half = pad.Size.X / 2
		local yaw = math.atan2(front.X, front.Z)
		local function P(f: number, r: number): Vector3
			return c + front * f + right * r
		end
		-- stone pillars at the four corners, lantern posts at the gate
		for _, fr in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
			local p = P(fr[1] * half, fr[2] * half)
			pillar(Vector3.new(p.X, groundY(p.X, p.Z), p.Z), 3.2)
		end
		-- yard corners at the back: a small fir and bush on one side, rocks,
		-- holly and a snow pile on the other; the slots stay clear
		-- a small kennel in the back corner strip, door toward the yard; the
		-- strip between the yard and the fence is outside every slot
		do
			local k = P(-half + 2.6, half - 2.8)
			local g = groundY(k.X, k.Z)
			local cf = CFrame.lookAt(Vector3.new(k.X, g, k.Z), Vector3.new(c.X, g, c.Z))
			box(cf * CFrame.new(0, 1.15, 0), Vector3.new(2.8, 2.3, 2.6), WOOD, "Kennel", true)
			box(cf * CFrame.new(0, 0.75, -1.31), Vector3.new(1.1, 1.4, 0.08), WOOD_DARK, "KennelDoor")
			for _, sd in ipairs({ -1, 1 }) do
				local roof = cf * CFrame.new(sd * 0.75, 2.75, 0) * CFrame.Angles(0, 0, -sd * math.rad(34))
				box(roof, Vector3.new(1.9, 0.22, 3), Color3.fromRGB(150, 86, 66), "KennelRoof")
				box(roof * CFrame.new(0, 0.18, 0), Vector3.new(1.8, 0.16, 2.9), SNOW, "KennelSnow")
			end
		end
		-- a wooden arch over the gate with a lantern hanging from it
		do
			local gp = P(half, 0)
			local g = groundY(gp.X, gp.Z)
			local cf = CFrame.lookAt(Vector3.new(gp.X, g, gp.Z), Vector3.new(gp.X, g, gp.Z) + front)
			for _, sd in ipairs({ -1, 1 }) do
				box(cf * CFrame.new(sd * 5.6, 3.7, 0), Vector3.new(0.8, 7.4, 0.8), WOOD_DARK, "ArchPost", true)
				box(cf * CFrame.new(sd * 5.6, 0.4, 0), Vector3.new(1.4, 0.8, 1.4), KERB, "ArchFoot")
				box(cf * CFrame.new(sd * 4.5, 6.8, 0) * CFrame.Angles(0, 0, sd * math.rad(45)), Vector3.new(2, 0.4, 0.4), WOOD, "ArchBrace")
			end
			box(cf * CFrame.new(0, 7.6, 0), Vector3.new(13.4, 0.9, 1), WOOD, "ArchBeam")
			box(cf * CFrame.new(0, 8.2, 0), Vector3.new(13.8, 0.35, 1.5), WOOD_DARK, "ArchTop")
			box(cf * CFrame.new(0, 8.5, 0), Vector3.new(13.6, 0.3, 1.4), SNOW, "ArchSnow")
			box(cf * CFrame.new(0, 7.0, 0), Vector3.new(0.12, 0.4, 0.12), WOOD_DARK, "ArchChain")
			light(place(layer, "SM_Lantern", (cf * CFrame.new(0, 5.3, 0)).Position, yaw, 1.5, "ArchLantern"), 10, 0.9)
		end
		-- owner signs: text fills the board, a snow cap on top
		local ns = plot:FindFirstChild("NameSign")
		if ns then
			for _, t in ipairs(ns:GetDescendants()) do
				if t:IsA("TextLabel") then
					t.TextScaled = true
					t.TextStrokeTransparency = 0.55
				end
			end
			local top = ns:FindFirstChild("BoardTop") :: BasePart?
			if top then
				box(top.CFrame * CFrame.new(0, top.Size.Y / 2 + 0.12, 0), Vector3.new(top.Size.X - 0.1, 0.26, top.Size.Z + 0.12), SNOW, "SignSnow")
			end
		end
		-- snow drifted against the corner pillars, and a small group in each side strip
		for _, fr in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
			local p = P(fr[1] * (half + 0.9), fr[2] * (half + 0.9))
			if not onRoad(p, 0) then
				put("SM_Snow_Pile", p.X, p.Z, rng:NextNumber() * TAU, 1.1, "CornerSnow")
			end
		end
		for _, sd in ipairs({ -1, 1 }) do
			local p = P(rng:NextNumber(-8, 3), sd * (half - 2.4))
			put(({ "LOG_01_SnowyStump", "SM_Bush_Snowy", "ROCK_02_MediumSnowy" })[rng:NextInteger(1, 3)], p.X, p.Z, rng:NextNumber() * TAU, rng:NextNumber(1.2, 1.8), "StripGroup")
			local q = p + front * 1.8
			put(({ "SM_Holly_Bush", "PLANT_11_PineConeCluster", "SM_Snow_Pile" })[rng:NextInteger(1, 3)], q.X, q.Z, rng:NextNumber() * TAU, 1.1, "StripGroup")
		end
		local a2 = P(-half + 2.5, half - 7)
		put("PLANT_05_BushSmall", a2.X, a2.Z, 0, 1.8, "YardBush")
		local b = P(-half + 3, -half + 3.5)
		put("ROCK_07_ClusterSmall", b.X, b.Z, rng:NextNumber() * TAU, 1.6, "YardRocks")
		local b2 = P(-half + 2.5, -half + 7)
		put("SM_Holly_Bush", b2.X, b2.Z, yaw, 2, "YardHolly")
		local b3 = P(-half + 6.5, -half + 2.5)
		put("SM_Snow_Pile", b3.X, b3.Z, rng:NextNumber() * TAU, 1.6, "YardSnow")
		-- outside the gate, along the street: a snow lip and grass either side
		for _, s in ipairs({ -1, 1 }) do
			local p = P(half + 2.4, s * 11)
			put(if rng:NextNumber() < 0.5 then "SNOW_10_SnowbankSmall" else "SM_Snowdrift", p.X, p.Z, yaw + math.pi / 2, 1.3, "StreetSnow")
			local g = P(half + 2, s * 14)
			put("PLANT_01_GrassSnowy", g.X, g.Z, rng:NextNumber() * TAU, 1.4, "StreetGrass")
		end
		-- a lantern post in the gap to the right of each plot
		local gap = P(half + 1, half + 2)
		light(put("PROP_10_LanternPost", gap.X, gap.Z, yaw, 6, "GapLantern"), 10, 0.45)
		local gb = P(half - 6, half + 2)
		put("PLANT_08_FrostedShrub", gb.X, gb.Z, rng:NextNumber() * TAU, 1.6, "GapShrub")
	end
	-- two pockets beside the third row: campfire, logs, a bench, firs around
	for _, sx in ipairs({ -1, 1 }) do
		local cx, cz = sx * 112, 176
		put("PROP_09_CampfireRingSnowy", cx, cz, 0, 1.4, "Campfire")
		local fire = box(CFrame.new(cx, groundY(cx, cz) + 0.8, cz), Vector3.new(0.6, 0.6, 0.6), Color3.fromRGB(255, 170, 90), "CampfireGlow")
		fire.Material = Enum.Material.Neon
		fire.Transparency = 0.4
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(255, 160, 90)
		l.Range = 14
		l.Brightness = 0.9
		l.Parent = fire
		for i = 1, 3 do
			local a = i / 3 * TAU + 0.4
			put(if i == 2 then "PROP_08_WinterBench" else "LOG_02_FallenLogSnowy", cx + math.cos(a) * 6, cz + math.sin(a) * 6, a + math.pi / 2, if i == 2 then 2.4 else 1.5, "CampSeat")
		end
		for i = 1, 5 do
			local a = rng:NextNumber() * TAU
			local rr = rng:NextNumber(11, 17)
			local p = Vector3.new(cx + math.cos(a) * rr, 0, cz + math.sin(a) * rr)
			if free(p, 2) then
				put(({ "TREE_10_FirMediumSnowy", "TREE_02_PineMediumSnowy", "TREE_06_PineDense" })[rng:NextInteger(1, 3)], p.X, p.Z, rng:NextNumber() * TAU, rng:NextNumber(13, 20), "PocketTree")
			end
		end
		put("PROP_12_WoodShelterSnowy", cx + sx * 16, cz + 10, if sx > 0 then -math.pi / 2 else math.pi / 2, 7, "Shelter")
		put("PROP_11_FirewoodStackSnowy", cx + sx * 9, cz - 8, 0, 2.6, "CampWood")
	end
end

---------------------------------------------------------------------------
-- 5. Interior groves: mixed firs and pines, medium scale, with ground cover
---------------------------------------------------------------------------
local MID = { "TREE_10_FirMediumSnowy", "TREE_02_PineMediumSnowy", "TREE_06_PineDense", "TREE_05_PineWide", "TREE_09_FirLargeSnowy", "SM_Pine_Snowy_Large" }
local COVER = { { "PLANT_05_BushSmall", 1.6, 2.4 }, { "PLANT_06_BushMedium", 2, 3 }, { "SM_Holly_Bush", 1.8, 2.4 }, { "ROCK_02_MediumSnowy", 1.6, 2.8 },
	{ "ROCK_04_TallBoulder", 2.5, 4 }, { "LOG_02_FallenLogSnowy", 1.2, 1.6 }, { "PLANT_01_GrassSnowy", 1.2, 1.8 }, { "LOG_01_SnowyStump", 1, 1.4 }, { "SNOW_11_SnowbankMedium", 1.6, 2.4 } }

local function pocket(x: number, z: number, seed: number, n: number)
	local rng = Random.new(seed)
	local placed = 0
	for _ = 1, n * 4 do
		if placed >= n then
			break
		end
		local a = rng:NextNumber() * TAU
		local rr = if placed == 0 then 0 else rng:NextNumber(5, 12)
		local p = Vector3.new(x + math.cos(a) * rr, 0, z + math.sin(a) * rr)
		if free(p, 2.5) then
			put(MID[rng:NextInteger(1, #MID)], p.X, p.Z, rng:NextNumber() * TAU, if placed == 0 then rng:NextNumber(20, 28) else rng:NextNumber(11, 19), "MidTree")
			placed += 1
		end
	end
	for _ = 1, 6 do
		local k = COVER[rng:NextInteger(1, #COVER)]
		local a = rng:NextNumber() * TAU
		local rr = rng:NextNumber(3, 14)
		local p = Vector3.new(x + math.cos(a) * rr, 0, z + math.sin(a) * rr)
		if free(p, 1.5) then
			put(k[1], p.X, p.Z, rng:NextNumber() * TAU, rng:NextNumber(k[2], k[3]), "Cover")
		end
	end
end

---------------------------------------------------------------------------
-- 6. Cliffs and shore
---------------------------------------------------------------------------
local function shore(rng: Random)
	local edges = {
		{ o = Vector3.new(0, 0, -214), along = Vector3.xAxis, n = Vector3.zAxis },
		{ o = Vector3.new(0, 0, 208), along = Vector3.xAxis, n = -Vector3.zAxis },
		{ o = Vector3.new(-216, 0, 0), along = Vector3.zAxis, n = Vector3.xAxis },
		{ o = Vector3.new(216, 0, 0), along = Vector3.zAxis, n = -Vector3.xAxis },
	}
	for _, e in ipairs(edges) do
		local t = -210
		while t < 210 do
			if math.abs(t) > 30 then
				local p = e.o + e.along * t + e.n * rng:NextNumber(-2, 4)
				local roll = rng:NextNumber()
				local face = math.atan2(e.n.X, e.n.Z) + rng:NextNumber(-0.6, 0.6)
				if roll < 0.35 then
					put("ROCK_09_SnowyFormation", p.X, p.Z, face, rng:NextNumber(5, 9), "ShoreRock")
				elseif roll < 0.6 then
					put("SNOW_14_WindSweptDrift", p.X, p.Z, face + math.pi / 2, rng:NextNumber(2.2, 3.4), "ShoreDrift")
				elseif roll < 0.75 then
					put("ROCK_06_FrostedBoulder", p.X, p.Z, face, rng:NextNumber(3.5, 6), "ShoreRock")
				elseif roll < 0.85 then
					put("SM_Ice_Crystal", p.X, p.Z, face, rng:NextNumber(5, 9), "ShoreCrystal")
				end
			end
			t += rng:NextNumber(9, 15)
		end
	end
end

local function cliffDress(rng: Random)
	local hub = layer.Parent and layer.Parent:FindFirstChild("HubDressing2")
	if not hub then
		return
	end
	for _, m in ipairs(hub:GetChildren()) do
		if m.Name == "Cliff" and m:IsA("Model") then
			local cf, s = m:GetBoundingBox()
			local topY = cf.Y + s.Y / 2
			local roll = rng:NextNumber()
			if roll < 0.22 then
				place(layer, "HERO_01_AncientSnowyPine", Vector3.new(cf.X + rng:NextNumber(-6, 6), topY - 6, cf.Z + rng:NextNumber(-6, 6)), rng:NextNumber() * TAU, rng:NextNumber(40, 60), "AncientPine")
			elseif roll < 0.5 then
				place(layer, "TREE_04_PineTallThin", Vector3.new(cf.X + rng:NextNumber(-10, 10), topY - 5, cf.Z + rng:NextNumber(-6, 6)), rng:NextNumber() * TAU, rng:NextNumber(26, 38), "CliffPine")
				place(layer, "TREE_01_PineLargeSnowy", Vector3.new(cf.X + rng:NextNumber(-14, 14), topY - 8, cf.Z + rng:NextNumber(-6, 6)), rng:NextNumber() * TAU, rng:NextNumber(22, 32), "CliffPine")
			elseif roll < 0.7 then
				place(layer, "SM_Ice_Crystal", Vector3.new(cf.X + rng:NextNumber(-8, 8), topY - 3, cf.Z), rng:NextNumber() * TAU, rng:NextNumber(10, 18), "CliffCrystal")
			end
			if rng:NextNumber() < 0.5 then
				place(layer, "ROCK_10_CliffSmall", Vector3.new(cf.X + rng:NextNumber(-12, 12), -4, cf.Z + rng:NextNumber(-12, 12)), rng:NextNumber() * TAU, rng:NextNumber(22, 34), "CliffFoot")
			end
		end
	end
end

---------------------------------------------------------------------------
-- 7. Micro detail on free snow: jittered grid, weighted kinds, never in a lane
---------------------------------------------------------------------------
local MICRO = { { "PLANT_01_GrassSnowy", 1.1, 1.8, 5 }, { "ROCK_01_SmallSnowy", 0.9, 1.8, 4 }, { "PLANT_11_PineConeCluster", 0.6, 0.9, 2 }, { "SM_Snow_Pile", 1.2, 2.2, 3 },
	{ "FROST_01_ClusterSmall", 0.9, 1.6, 2 }, { "PLANT_08_FrostedShrub", 1.2, 1.8, 3 }, { "ROCK_07_ClusterSmall", 1.2, 2, 2 }, { "SNOW_10_SnowbankSmall", 1, 1.6, 3 }, { "LOG_01_SnowyStump", 1, 1.4, 1 }, { "SM_Ice_Crystal", 2, 3.2, 1 } }

-- A vignette: the picked piece with one or two companions, close together,
-- the way things gather in snow (a rock with a stump and a bush, a crystal
-- beside a snow pile), never a single object alone in a patch.
local COMPANIONS = { { "ROCK_02_MediumSnowy", 1.4, 2.4 }, { "SM_Bush_Snowy", 1.8, 2.8 }, { "LOG_01_SnowyStump", 1, 1.4 }, { "SM_Snow_Pile", 1.2, 2 }, { "SM_Holly_Bush", 1.6, 2.2 }, { "SM_Ice_Crystal", 2, 3.4 } }
local function vignette(p: Vector3, k: any, rng: Random)
	put(k[1], p.X, p.Z, rng:NextNumber() * TAU, rng:NextNumber(k[2], k[3]), "Vignette")
	for _ = 1, rng:NextInteger(1, 2) do
		local c = COMPANIONS[rng:NextInteger(1, #COMPANIONS)]
		local a = rng:NextNumber() * TAU
		local d = rng:NextNumber(1.6, 2.8)
		put(c[1], p.X + math.cos(a) * d, p.Z + math.sin(a) * d, rng:NextNumber() * TAU, rng:NextNumber(c[2], c[3]), "Vignette")
	end
end

local function micro(rng: Random)
	local total = 0
	for _, k in ipairs(MICRO) do
		total += k[4]
	end
	local step = 17
	local count = 0
	for gx = -210, 210, step do
		for gz = -210, 205, step do
			if rng:NextNumber() < 0.6 then
				local p = Vector3.new(gx + rng:NextNumber(-4, 4), 0, gz + rng:NextNumber(-4, 4))
				if free(p, 3.2) then
					local pick = rng:NextNumber() * total
					for _, k in ipairs(MICRO) do
						pick -= k[4]
						if pick <= 0 then
							vignette(p, k, rng)
							count += 1
							break
						end
					end
				end
			end
		end
		task.wait()
	end
	return count
end

---------------------------------------------------------------------------
function HubDetail.build(parent: Instance, kit: any)
	place = kit.place
	free = kit.free
	local village = parent:FindFirstChild("Village") :: Instance
	local plots = parent:FindFirstChild("SanctuaryPlots") :: Instance
	while village:FindFirstChild("HubDetail") do
		(village:FindFirstChild("HubDetail") :: Instance):Destroy()
	end
	layer = Instance.new("Folder")
	layer.Name = "HubDetail"
	layer.Parent = village
	-- Ground is what a player stands on and can see: the islands, the roads,
	-- the plaza, the terrace and the plot pads. The invisible hut and fence
	-- boxes are not ground, or props would sit on their roofs.
	local include: { Instance } = {}
	local islands = parent:FindFirstChild("Islands")
	if islands then
		table.insert(include, islands)
	end
	for _, c in ipairs(village:GetChildren()) do
		if c:IsA("BasePart") and c.Transparency < 1 and c.CanCollide then
			table.insert(include, c)
		end
	end
	for _, plot in ipairs(plots:GetChildren()) do
		if plot:IsA("Model") and plot.PrimaryPart then
			table.insert(include, plot.PrimaryPart)
		end
	end
	rayParams.FilterType = Enum.RaycastFilterType.Include
	rayParams.FilterDescendantsInstances = include
	table.clear(paved)
	local rng = Random.new(2026)

	pavePlaza(rng)
	for _, r in ipairs(H.roads) do
		paveRoad(r, rng)
		task.wait()
	end
	plaza(rng)
	stage(village:FindFirstChild("EquipmentShop") :: Model?, rng, "shop")
	stage(village:FindFirstChild("SellStation") :: Model?, rng, "sell")
	stage(village:FindFirstChild("TokenShop") :: Model?, rng, "token")
	stage(village:FindFirstChild("Lodge") :: Model?, rng, "lodge")
	task.wait()
	sanctuary(plots, rng)
	task.wait()
	local pockets = { { -60, -58 }, { 58, 48 }, { -56, 50 }, { -110, -26 }, { -112, 24 }, { 32, -122 }, { 110, -26 }, { -24, -182 }, { 44, -186 },
		{ -180, 96 }, { 180, 96 }, { -186, 170 }, { 186, 170 }, { -160, -18 }, { 150, 18 }, { -20, 190 }, { 84, -150 }, { -96, -122 } }
	for i, p in ipairs(pockets) do
		pocket(p[1], p[2], 700 + i, 3)
	end
	task.wait()
	shore(rng)
	local n = micro(rng)
	layer:SetAttribute("MicroCount", n)
	-- the box kit, for the polish pass to build with into its own layer
	HubDetail.kit = {
		groundY = groundY, box = box, put = put, light = light, onRoad = onRoad,
		crate = crate, barrel = barrel, pillar = pillar,
		setLayer = function(f: Folder) layer = f end,
	}
end

return HubDetail
