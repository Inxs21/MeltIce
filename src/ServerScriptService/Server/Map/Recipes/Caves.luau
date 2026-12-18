--!nonstrict
-- Recipes.Caves
-- The Glacier Caves, the Glacier Golem's entrance and the climbs between
-- them, built to the Glacier Golem / Glacier Caves concept. Paint over the box
-- map: the terraces, ramps, the Caves gate barrier, the ice spawn points and
-- the Golem's arena are untouched. Box-map pieces that read as boxes are hidden
-- (collision kept wherever a player could touch them) and painted over.
--
--   mountain   lavender cliffs behind and beside the caves, the summit above
--   roof       an overhanging rock roof over the back of the caves, resting on
--              the great ice arch, icicles along its lip
--   cave       ice columns, both arches tied into rock, the mouth and its sign
--   crystals   giant cyan and violet formations, carved runes, frost motes
--   falls      frozen waterfalls down the east cliff and off the terrace front
--   golem      a stone-and-ice gate set into the cliff, emblem, mounted sign
--   paths      paving, fences and lanterns on the Golem and Caves climbs
--
-- Every decoration is paint only (no collision, no queries) except the roof,
-- which answers camera queries so the camera stays under it, and the gate's
-- invisible pillar colliders.

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GridConfig = require(ReplicatedStorage:WaitForChild("Shared").Config.GridConfig)

local Caves = {}

local TAU = math.pi * 2
local FLOOR = GridConfig.surface("GlacierCaves")
local ARENA = GridConfig.surface("GolemArena")

Caves.Config = {
	-- the roof over the back of the caves: extents, and the underside's height
	-- at its front (north, on the great arch) and back edges
	roof = { x0 = -397, x1 = -186, z0 = -724, z1 = -617, front = FLOOR + 66, back = FLOOR + 74 },
	-- a lower step of the roof, forward over the second arch
	roof2 = { x0 = -262, x1 = -158, z0 = -628, z1 = -572, front = FLOOR + 46, back = FLOOR + 60 },
	-- where the Caves climb arrives, on the west side
	mouth = Vector3.new(-394, FLOOR, -667),
	-- the Golem's gate: ground centre, look into the arena, overall height
	gate = { centre = Vector3.new(-406, ARENA, -494), look = Vector3.new(-1, 0, 0), H = 64 },
}

local ROCK = { Color3.fromRGB(150, 140, 204), Color3.fromRGB(136, 126, 192), Color3.fromRGB(162, 152, 214), Color3.fromRGB(124, 114, 182) }
local ROCK_UNDER = { Color3.fromRGB(104, 96, 164), Color3.fromRGB(116, 106, 176), Color3.fromRGB(96, 88, 152), Color3.fromRGB(124, 112, 184) }
local PAVE = { Color3.fromRGB(178, 172, 208), Color3.fromRGB(162, 156, 196), Color3.fromRGB(192, 186, 218), Color3.fromRGB(150, 144, 186) }
local FALL = { Color3.fromRGB(150, 222, 255), Color3.fromRGB(184, 236, 255), Color3.fromRGB(124, 202, 250), Color3.fromRGB(206, 244, 255) }
local MORTAR = Color3.fromRGB(78, 70, 116)
local STONE_DARK = Color3.fromRGB(124, 116, 168)
local SNOW = Color3.fromRGB(241, 245, 255)
local SNOW_SHADE = Color3.fromRGB(222, 228, 248)
local ICE = Color3.fromRGB(168, 230, 255)
local ICE_TIP = Color3.fromRGB(210, 246, 255)
local ICE_DEEP = Color3.fromRGB(118, 192, 248)
local ICE_GATE = Color3.fromRGB(186, 220, 250)
local CYAN = Color3.fromRGB(120, 220, 255)
local VIOLET = Color3.fromRGB(190, 146, 255)
local DEEP_BLUE = Color3.fromRGB(40, 64, 150)
local WOOD = Color3.fromRGB(112, 74, 52)
local WOOD_DARK = Color3.fromRGB(78, 52, 40)
local IRON = Color3.fromRGB(56, 54, 72)
local LANTERN = Color3.fromRGB(255, 184, 100)
local GOLD = Color3.fromRGB(242, 192, 86)

local layer: Folder = nil
local map: Instance = nil
local rng = Random.new(9127)
local stats = { parts = 0, models = 0, lights = 0, skipped = 0 }
local spawns: { Vector3 } = {}
local lanes: { BasePart } = {}

---------------------------------------------------------------------------
-- kit
---------------------------------------------------------------------------
local function find(name: string): Model?
	local lib = ServerStorage:FindFirstChild("AssetLibrary")
	if not lib then return nil end
	for _, f in ipairs(lib:GetChildren()) do
		local m = f:FindFirstChild(name)
		if m and m:IsA("Model") then return m end
	end
	return nil
end

local function paintOnly(m: Instance, shadow: boolean)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = shadow
		end
	end
end

-- A library model standing on `at`, front toward `facing` (0 = +Z), `height`
-- tall, optionally tipped by `tilt` about its own base.
local function put(name: string, at: Vector3, facing: number, height: number, label: string?, tilt: CFrame?): Model?
	local source = find(name)
	if not source then
		warn(`Caves: '{name}' is not in the AssetLibrary`)
		return nil
	end
	local m = source:Clone()
	m.Name = label or name
	local native = source:GetAttribute("NativeHeight") or source:GetExtentsSize().Y
	m:ScaleTo(source:GetScale() * (height / native))
	local cf = CFrame.new(at) * CFrame.Angles(0, facing + math.pi, 0)
	if tilt then cf *= tilt end
	m:PivotTo(cf)
	paintOnly(m, height > 3)
	m.Parent = layer
	stats.models += 1
	return m
end

-- a library model placed exactly on a frame (pivot = base centre)
local function place(name: string, cf: CFrame, height: number, label: string?): Model?
	local source = find(name)
	if not source then return nil end
	local m = source:Clone()
	m.Name = label or name
	local native = source:GetAttribute("NativeHeight") or source:GetExtentsSize().Y
	m:ScaleTo(source:GetScale() * (height / native))
	m:PivotTo(cf)
	paintOnly(m, true)
	m.Parent = layer
	stats.models += 1
	return m
end

local function sizeOf(name: string, height: number): Vector3
	local source = find(name)
	if not source then return Vector3.new(height, height, height) end
	local e = source:GetExtentsSize()
	return e * (height / e.Y)
end

local function part(cf: CFrame, size: Vector3, color: Color3, name: string, shape: Enum.PartType?, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then p.Shape = shape end
	p.Parent = layer
	stats.parts += 1
	return p
end

local function wall(cf: CFrame, size: Vector3, name: string)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = true
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = size
	p.CFrame = cf
	p.Parent = layer
end

local function glow(host: Instance?, color: Color3, range: number, brightness: number)
	if not host then return end
	local target: BasePart? = if host:IsA("BasePart") then host else host:FindFirstChildWhichIsA("BasePart", true)
	if not target then return end
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = target
	stats.lights += 1
end

local function recolour(m: Instance?, color: Color3)
	if not m then return end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Color = color
			d.Material = Enum.Material.SmoothPlastic
		end
	end
end

local function pick(list: { any }): any
	return list[rng:NextInteger(1, #list)]
end

-- the walkable ground under a point (the box map), or nil
local function ground(x: number, z: number, from: number?): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local list = {}
	for _, n in ipairs({ "Islands", "Ascent", "World" }) do
		local f = map:FindFirstChild(n)
		if f then table.insert(list, f) end
	end
	params.FilterDescendantsInstances = list
	local hit = workspace:Raycast(Vector3.new(x, (from or 260) + 2, z), Vector3.new(0, -400, 0), params)
	return if hit then hit.Position.Y else nil
end

-- true when nothing a player uses is within r studs: ice spawn points and the
-- climbs' walking surfaces
local function clear(p: Vector3, r: number): boolean
	for _, s in ipairs(spawns) do
		if math.abs(s.Y - p.Y) < 30 and Vector2.new(s.X - p.X, s.Z - p.Z).Magnitude < r + 7 then
			return false
		end
	end
	for _, l in ipairs(lanes) do
		local q = l.CFrame:PointToObjectSpace(p)
		if l.Name == "Landing" then
			-- a cylinder stood on end: its axis is local X
			if math.abs(q.X) < 30 and Vector2.new(q.Y, q.Z).Magnitude < l.Size.Y / 2 + r + 3 then return false end
		elseif math.abs(q.X) < l.Size.X / 2 + r + 3 and math.abs(q.Z) < l.Size.Z / 2 + r + 3 and math.abs(q.Y) < 30 then
			return false
		end
	end
	return true
end

local function hide(p: Instance, keepCollision: boolean)
	if not p:IsA("BasePart") then return end
	p.Transparency = 1
	p.CastShadow = false
	if not keepCollision then
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
	end
	p:SetAttribute("PaintedOver", "Caves")
end

-- one hanging icicle: a tapering stack of three pieces
local function icicle(top: Vector3, len: number)
	local w = math.clamp(len * 0.2, 1, 4.6)
	local cf = CFrame.new(top) * CFrame.Angles(0, rng:NextNumber(0, TAU), 0)
	part(cf * CFrame.new(0, -len * 0.28, 0) * CFrame.Angles(0, math.pi / 4, 0), Vector3.new(w, len * 0.56, w), ICE, "Icicle")
	part(cf * CFrame.new(0, -len * 0.68, 0), Vector3.new(w * 0.58, len * 0.36, w * 0.58), ICE_TIP, "Icicle")
	part(cf * CFrame.new(0, -len * 0.92, 0) * CFrame.Angles(0, math.pi / 4, 0), Vector3.new(w * 0.26, len * 0.16, w * 0.26), ICE_TIP, "Icicle")
end

-- a glyph carved into stone, glowing faintly; cf faces out of the stone
local function rune(cf: CFrame, s: number, seed: number)
	local function stroke(x: number, y: number, len: number, ang: number)
		local p = part(cf * CFrame.new(x * s, y * s, -0.1) * CFrame.Angles(0, 0, ang), Vector3.new(0.16 * s, len * s, 0.22), CYAN, "Rune", nil, Enum.Material.Neon)
		p.Transparency = 0.25
	end
	stroke(0, 0, 1, 0)
	local k = seed % 4
	if k == 0 then
		stroke(0.2, 0.24, 0.5, 0.7)
		stroke(-0.2, -0.2, 0.5, 0.7)
	elseif k == 1 then
		stroke(0.18, 0.28, 0.52, -0.8)
		stroke(0.18, -0.28, 0.52, 0.8)
	elseif k == 2 then
		stroke(-0.18, 0.3, 0.48, 0.9)
		stroke(0.18, 0.3, 0.48, -0.9)
		stroke(0, -0.24, 0.42, math.pi / 2)
	else
		stroke(0.24, 0, 0.58, math.pi / 2)
		stroke(-0.17, 0.34, 0.4, 0.6)
	end
end

-- a stone slab with a rune on it, set against rock; cf faces out
local function runeStone(cf: CFrame, w: number, h: number, seed: number)
	part(cf * CFrame.new(0, 0, 0.8), Vector3.new(w, h, 1.6), pick(ROCK), "RuneSlab")
	rune(cf * CFrame.new(0, 0, -0.05), h * 0.55, seed)
end

-- a glacier crystal, recoloured; `light` gives it a soft glow
local function crystal(at: Vector3, h: number, color: Color3, facing: number, tilt: CFrame?, light: boolean?): Model?
	local m = put("SM_Ice_Crystal", at, facing, h, "CaveCrystal", tilt)
	if not m then return nil end
	recolour(m, color)
	if light then glow(m, color, h * 1.2 + 10, 0.9) end
	return m
end

-- three crystals of different sizes growing from one spot
local function cluster(at: Vector3, h: number, color: Color3, light: boolean, out: Vector3?)
	local lean = if out then CFrame.Angles(-0.25, 0, 0) else nil
	local facing = if out then math.atan2(out.X, out.Z) else rng:NextNumber(0, TAU)
	crystal(at, h, color, facing, lean, light)
	for k = 1, 2 do
		local a = rng:NextNumber(0, TAU)
		local p = at + Vector3.new(math.cos(a), 0, math.sin(a)) * h * 0.3
		local c = if k == 2 and rng:NextNumber() < 0.5 then (if color == CYAN then VIOLET else CYAN) else color
		crystal(p, h * rng:NextNumber(0.42, 0.62), c, a, CFrame.Angles(rng:NextNumber(-0.35, 0.35), 0, rng:NextNumber(-0.35, 0.35)), false)
	end
end

-- stone paving over a walking surface; cf: centre of its top, look = uphill
local function pave(cf: CFrame, width: number, length: number, rowLen: number, steps: boolean)
	local rows = math.max(1, math.floor(length / rowLen))
	local rl = length / rows
	part(cf * CFrame.new(0, 0.06, 0), Vector3.new(width, 0.12, length), MORTAR, "CavePaveBed")
	for r = 0, rows - 1 do
		local z = length / 2 - (r + 0.5) * rl
		local x = -width / 2
		local first = true
		while x < width / 2 - 0.5 do
			local w = if first and r % 2 == 1 then rng:NextNumber(2.4, 3.4) else rng:NextNumber(4.4, 6.4)
			first = false
			if width / 2 - (x + w) < 2 then w = width / 2 - x end
			part(cf * CFrame.new(x + w / 2, 0.24, z), Vector3.new(w - 0.3, 0.36, rl - 0.34), pick(PAVE), "CavePave")
			x += w
		end
		if steps then
			part(cf * CFrame.new(0, 0.3, z + rl / 2 - 0.25), Vector3.new(width - 0.2, 0.5, 0.5), STONE_DARK, "CaveStepLip")
		end
	end
end

local function paveOn(p: BasePart, rowLen: number, steps: boolean)
	pave(p.CFrame * CFrame.new(0, p.Size.Y / 2, 0), p.Size.X - 0.6, p.Size.Z, rowLen, steps)
end

-- a banner on a rod; cf is the cloth's centre, facing its local -Z
local function banner(cf: CFrame, w: number, h: number, cloth: Color3, trim: Color3)
	part(cf, Vector3.new(w, h, 0.4), cloth, "GolemBanner")
	for _, sy in ipairs({ -1, 1 }) do
		part(cf * CFrame.new(0, sy * (h / 2 - 0.5), -0.05), Vector3.new(w + 0.3, 0.9, 0.5), trim, "GolemBannerTrim")
	end
	part(cf * CFrame.new(0, h / 2 + 0.3, 0.1), Vector3.new(w + 2.4, 0.7, 0.7), IRON, "GolemBannerRod", Enum.PartType.Cylinder)
	for _, sx in ipairs({ -1, 1 }) do
		part(cf * CFrame.new(sx * w / 4, -h / 2 - 0.9, 0) * CFrame.Angles(0, 0, sx * 0.5), Vector3.new(w / 2 + 0.4, 1.6, 0.4), cloth, "GolemBanner")
	end
	local flake = cf * CFrame.new(0, h * 0.08, -0.3)
	local arm = w * 0.6
	for k = 0, 2 do
		local r = flake * CFrame.Angles(0, 0, k * math.pi / 3)
		part(r, Vector3.new(arm, w * 0.09, 0.2), SNOW, "GolemBannerFlake")
		for _, e in ipairs({ -1, 1 }) do
			for _, t in ipairs({ -1, 1 }) do
				part(r * CFrame.new(e * arm * 0.32, 0, 0) * CFrame.Angles(0, 0, e * t * 0.8), Vector3.new(arm * 0.22, w * 0.07, 0.2), SNOW, "GolemBannerFlake")
			end
		end
	end
end

local function textBoard(board: BasePart, title: string, sub: string?)
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 24
		gui.LightInfluence = 0.2
		gui.Parent = board
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(0.9, if sub then 0.6 else 0.8)
		t.Position = UDim2.fromScale(0.05, if sub then 0.06 else 0.1)
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.Text = title
		t.TextColor3 = Color3.fromRGB(240, 250, 255)
		t.TextStrokeColor3 = Color3.fromRGB(16, 28, 70)
		t.TextStrokeTransparency = 0.3
		t.Parent = gui
		if sub then
			local s = Instance.new("TextLabel")
			s.BackgroundTransparency = 1
			s.Size = UDim2.fromScale(0.76, 0.24)
			s.Position = UDim2.fromScale(0.12, 0.7)
			s.Font = Enum.Font.FredokaOne
			s.TextScaled = true
			s.Text = sub
			s.TextColor3 = CYAN
			s.Parent = gui
		end
	end
end

-- a framed name board facing `cf`'s look (local -Z), snow on its top edge
local function nameBoard(cf: CFrame, w: number, h: number, title: string, sub: string?)
	local board = part(cf, Vector3.new(w, h, 1.2), DEEP_BLUE, "CaveBoard")
	textBoard(board, title, sub)
	part(cf * CFrame.new(0, 0, 0.45), Vector3.new(w + 2, h + 2, 1), ICE_DEEP, "CaveBoardFrame")
	part(cf * CFrame.new(0, h / 2 + 1, 0.2), Vector3.new(w + 2.6, 1.2, 2.4), SNOW, "CaveBoardSnow")
	for _, sx in ipairs({ -1, 1 }) do
		part(cf * CFrame.new(sx * (w / 2 + 0.6), h / 2 + 0.6, 0.1), Vector3.new(2.4, 2.4, 1.6), CYAN, "CaveBoardGem", Enum.PartType.Ball, Enum.Material.Neon).Transparency = 0.2
	end
	return board
end

-- a lantern on a post, lit warm
local function lantern(at: Vector3, facing: number, h: number)
	glow(put("PROP_10_LanternPost", at, facing, h, "CaveLantern"), LANTERN, 16, 1.1)
end

-- a wooden fence from a to b (both on the walking surface)
local function fenceLine(a: Vector3, b: Vector3, h: number)
	local seg = sizeOf("PROP_01_FenceStraightSnowy", h).X
	local d = b - a
	local n = math.max(1, math.floor(d.Magnitude / seg + 0.5))
	for k = 0, n - 1 do
		local p0 = a + d * (k / n)
		local p1 = a + d * ((k + 1) / n)
		local mid = (p0 + p1) / 2
		local cf = CFrame.lookAt(mid, mid + (p1 - p0)) * CFrame.Angles(0, math.pi / 2, 0)
		-- stand the fence upright on the slope
		local up = CFrame.fromMatrix(cf.Position, cf.RightVector, Vector3.yAxis)
		local m = place("PROP_01_FenceStraightSnowy", up, h, "CaveFence")
		if m then
			local s = m:GetExtentsSize().X
			if s > 0 then m:ScaleTo(m:GetScale() * ((p1 - p0).Magnitude + 0.3) / s) end
		end
	end
end

local function roofY(z: number, R: any?): number
	R = R or Caves.Config.roof
	local t = math.clamp((R.z1 - z) / (R.z1 - R.z0), 0, 1)
	return R.front + (R.back - R.front) * t
end

---------------------------------------------------------------------------
-- the mountain
---------------------------------------------------------------------------
local function mountain()
	-- the back wall: a front rank of cliffs rising from the cave floor, and a
	-- second rank on their shoulders for the skyline
	local x = -425
	while x < -110 do
		local h = rng:NextNumber(96, 130)
		put(pick({ "ROCK_12_CliffLarge", "ROCK_15_IcyCliffFormation", "ROCK_12_CliffLarge" }),
			Vector3.new(x + rng:NextNumber(-8, 8), FLOOR - 8, -766 + rng:NextNumber(-5, 5)), rng:NextNumber(-0.25, 0.25), h, "CaveBackCliff")
		local h2 = rng:NextNumber(80, 120)
		put(pick({ "ROCK_12_CliffLarge", "ROCK_15_IcyCliffFormation" }),
			Vector3.new(x + 32 + rng:NextNumber(-10, 10), FLOOR + h * 0.6, -812 + rng:NextNumber(-10, 10)), rng:NextNumber(-0.4, 0.4), h2, "CaveSummit")
		x += rng:NextNumber(62, 76)
	end
	-- the east flank: one great cliff from the valley floor to above the roof
	for _, z in ipairs({ -728, -640, -556 }) do
		local h = rng:NextNumber(205, 235)
		put("ROCK_12_CliffLarge", Vector3.new(-56 + rng:NextNumber(-6, 6), -4, z),
			-math.pi / 2 + rng:NextNumber(-0.18, 0.18), h, "CaveEastCliff")
	end
	-- the west wall over the Golem's arena: the box walls become rock, with
	-- rock crowns for a ragged top; runes on their cave-side faces
	local A = map:FindFirstChild("Ascent")
	local gb = A and A:FindFirstChild("CavesGraybox")
	if gb then
		local k = 0
		for _, p in ipairs(gb:GetChildren()) do
			if p.Name == "GlacierSide" and p:IsA("BasePart") then
				k += 1
				p.Color = pick(ROCK)
				p.Material = Enum.Material.SmoothPlastic
				p.Transparency = 0
				local top = p.Position.Y + p.Size.Y / 2
				put(pick({ "ROCK_12_CliffLarge", "ROCK_15_IcyCliffFormation" }), Vector3.new(p.Position.X - 2, top - 7, p.Position.Z),
					-math.pi / 2 + rng:NextNumber(-0.3, 0.3), rng:NextNumber(26, 34), "CaveWestCrown")
				-- facets over the west face, seen from the arena
				for f = 1, 4 do
					local s = Vector3.new(rng:NextNumber(6, 10), rng:NextNumber(10, 18), rng:NextNumber(10, 16))
					part(CFrame.new(p.Position.X - p.Size.X / 2 - 1, p.Position.Y + rng:NextNumber(-p.Size.Y / 3, p.Size.Y / 3), p.Position.Z + rng:NextNumber(-11, 11))
						* CFrame.Angles(rng:NextNumber(-0.4, 0.4), rng:NextNumber(-0.5, 0.5), rng:NextNumber(-0.4, 0.4)), s, pick(ROCK), "CaveWestFacet")
				end
				local face = Vector3.new(p.Position.X + p.Size.X / 2 + 0.05, FLOOR + 14, p.Position.Z)
				if top > FLOOR + 22 then
					rune(CFrame.lookAt(face, face + Vector3.new(1, 0, 0)) * CFrame.Angles(0, math.pi, 0), 7, k)
				end
			end
		end
	end
	-- the south side of the mouth: a rock pillar the roof's west lip rests on
	put("ROCK_15_IcyCliffFormation", Vector3.new(-410, FLOOR - 14, -756), -math.pi / 2 + 0.15, 76, "CaveMouthRock")
	put("ROCK_12_CliffLarge", Vector3.new(-414, FLOOR + 48, -744), -math.pi / 2 - 0.2, 40, "CaveMouthRock")
	-- the terrace's front face: layered cliffs from the valley floor, under the
	-- floor's edge, leaving the two frozen falls clear
	local FALLS = { { x = -205, half = 13 }, { x = -332, half = 9 } }
	local function gap(x: number): number
		local g = math.huge
		for _, f in ipairs(FALLS) do g = math.min(g, math.abs(x - f.x) - f.half - 2) end
		return g
	end
	-- the widest rock that fits beside the falls, or nil
	local function rockFor(x: number, h: number): string?
		local room = gap(x)
		if room > sizeOf("ROCK_12_CliffLarge", h).X / 2 then return pick({ "ROCK_12_CliffLarge", "ROCK_15_IcyCliffFormation" }) end
		if room > sizeOf("ROCK_04_TallBoulder", h).X / 2 then return "ROCK_04_TallBoulder" end
		return nil
	end
	local x = -392
	while x < -140 do
		local h1 = rng:NextNumber(64, 78)
		local n1 = rockFor(x, h1)
		if n1 then
			put(n1, Vector3.new(x, -2, -522 + rng:NextNumber(-4, 4)), rng:NextNumber(-0.25, 0.25), h1, "TerraceCliff")
		end
		local x2 = x + rng:NextNumber(-8, 8)
		local h2 = FLOOR - 64 - rng:NextNumber(0, 6)
		local n2 = rockFor(x2, h2)
		if n2 then
			put(n2, Vector3.new(x2, 62, -532 + rng:NextNumber(-3, 3)), rng:NextNumber(-0.3, 0.3), h2, "TerraceCliff")
		end
		x += rng:NextNumber(24, 32)
	end
end

---------------------------------------------------------------------------
-- the roof
---------------------------------------------------------------------------
local function roofSection(R: any, main: boolean)
	-- the underside: overlapping slabs tipped at small random angles, which
	-- reads from below as faceted rock
	local nx = math.ceil((R.x1 - R.x0) / 22)
	local nz = math.ceil((R.z1 - R.z0) / 22)
	for i = 0, nx - 1 do
		for j = 0, nz - 1 do
			local x = R.x0 + (i + 0.5) * (R.x1 - R.x0) / nx + rng:NextNumber(-3, 3)
			local z = R.z0 + (j + 0.5) * (R.z1 - R.z0) / nz + rng:NextNumber(-3, 3)
			local y = roofY(z, R) + rng:NextNumber(-1, 4)
			local s = Vector3.new(rng:NextNumber(28, 36), rng:NextNumber(12, 18), rng:NextNumber(28, 36))
			local p = part(CFrame.new(x, y + s.Y / 2, z) * CFrame.Angles(rng:NextNumber(-0.22, 0.22), rng:NextNumber(0, TAU), rng:NextNumber(-0.22, 0.22)), s, pick(ROCK_UNDER), "RoofRock")
			p.CanQuery = true
			p.CastShadow = false
		end
	end
	-- the top: big snow-capped blocks, and pines, seen from the lake
	local tx = math.ceil((R.x1 - R.x0) / 42)
	local tz = math.ceil((R.z1 - R.z0) / 42)
	for i = 0, tx - 1 do
		for j = 0, tz - 1 do
			local x = R.x0 + (i + 0.5) * (R.x1 - R.x0) / tx + rng:NextNumber(-4, 4)
			local z = R.z0 + (j + 0.5) * (R.z1 - R.z0) / tz + rng:NextNumber(-4, 4)
			local s = Vector3.new(rng:NextNumber(46, 56), rng:NextNumber(16, 24), rng:NextNumber(46, 56))
			local cf = CFrame.new(x, roofY(z, R) + 14 + s.Y / 2, z) * CFrame.Angles(rng:NextNumber(-0.28, 0.28), rng:NextNumber(0, TAU), rng:NextNumber(-0.28, 0.28))
			part(cf, s, pick(ROCK), "RoofTop").CastShadow = false
			part(cf * CFrame.new(0, s.Y / 2 + 0.6, 0), Vector3.new(s.X * 0.9, 2.4, s.Z * 0.9), SNOW, "RoofSnow")
		end
	end
	if main then
		-- the mountain carries on over the roof: big rock rising toward the cliffs
		local xr = R.x0 + 14
		while xr < R.x1 do
			for _, z in ipairs({ -706, -668 }) do
				local h = if z < -690 then rng:NextNumber(44, 60) else rng:NextNumber(30, 42)
				put(pick({ "ROCK_12_CliffLarge", "ROCK_15_IcyCliffFormation", "ROCK_09_SnowyFormation" }),
					Vector3.new(xr + rng:NextNumber(-8, 8), roofY(z, R) + 22, z + rng:NextNumber(-6, 6)), rng:NextNumber(-0.4, 0.4), h, "RoofCrag")
			end
			xr += rng:NextNumber(36, 46)
		end
		for _, p in ipairs({ { -350, -640, 30 }, { -318, -646, 24 }, { -262, -638, 34 }, { -205, -644, 26 }, { -378, -652, 22 } }) do
			put(pick({ "TREE_01_PineLargeSnowy", "TREE_09_FirLargeSnowy" }), Vector3.new(p[1], roofY(p[2], R) + 33, p[2]), rng:NextNumber(0, TAU), p[3], "RoofPine")
		end
	end
	-- the brow: snow-capped rock along the lip, over the arch and the mouth
	local x = R.x0 + 12
	while x < R.x1 - 8 do
		put(pick({ "ROCK_12_CliffLarge", "ROCK_15_IcyCliffFormation", "ROCK_09_SnowyFormation" }),
			Vector3.new(x, R.front + 4, R.z1 - 4), rng:NextNumber(-0.3, 0.3), rng:NextNumber(34, 46) * (if main then 1 else 0.75), "RoofBrow")
		x += rng:NextNumber(24, 32)
	end
	for z = R.z0 + 14, R.z1 - 12, if main then 34 else 26 do
		if main then
			put(pick({ "ROCK_12_CliffLarge", "ROCK_15_IcyCliffFormation" }), Vector3.new(R.x0 + 6, roofY(z, R) + 6, z), -math.pi / 2 + rng:NextNumber(-0.3, 0.3), rng:NextNumber(26, 34), "RoofBrow")
		end
		put(pick({ "ROCK_12_CliffLarge", "ROCK_15_IcyCliffFormation" }), Vector3.new(R.x1 - 6, roofY(z, R) + 6, z), math.pi / 2 + rng:NextNumber(-0.3, 0.3), rng:NextNumber(22, 32), "RoofBrow")
	end
	-- icicles: long and short along the lips, scattered beneath
	local k = 0
	local xi = R.x0 + 4
	while xi < R.x1 do
		k += 1
		local long = k % 3 == 0
		icicle(Vector3.new(xi, R.front + 1.5, R.z1 - rng:NextNumber(0, 5)), (if long then rng:NextNumber(14, 26) else rng:NextNumber(4, 10)) * (if main then 1 else 0.7))
		xi += rng:NextNumber(5.5, 7.5)
	end
	local zi = R.z0 + 4
	while zi < R.z1 do
		k += 1
		if main then icicle(Vector3.new(R.x0 + rng:NextNumber(0, 4), roofY(zi, R) + 1.5, zi), if k % 3 == 0 then rng:NextNumber(10, 16) else rng:NextNumber(4, 9)) end
		icicle(Vector3.new(R.x1 - rng:NextNumber(0, 4), roofY(zi, R) + 1.5, zi), if k % 2 == 0 then rng:NextNumber(8, 14) else rng:NextNumber(4, 9))
		zi += rng:NextNumber(6, 8)
	end
	for _ = 1, if main then 30 else 10 do
		local p = Vector3.new(rng:NextNumber(R.x0 + 10, R.x1 - 10), 0, rng:NextNumber(R.z0 + 8, R.z1 - 10))
		icicle(Vector3.new(p.X, roofY(p.Z, R) + 1, p.Z), rng:NextNumber(6, if main then 20 else 12))
	end
end

local function roof()
	roofSection(Caves.Config.roof, true)
	roofSection(Caves.Config.roof2, false)
	-- soft fill under the roof: cyan and violet
	for _, l in ipairs({ { -350, -680, CYAN }, { -270, -690, VIOLET } }) do
		local p = part(CFrame.new(l[1], FLOOR + 46, l[2]), Vector3.one, l[3], "CaveFill")
		p.Transparency = 1
		glow(p, l[3], 60, 0.5)
	end
end

---------------------------------------------------------------------------
-- the cave: columns, arches, the mouth
---------------------------------------------------------------------------
local function iceColumn(at: Vector3, top: number, r: number)
	local h = top - at.Y
	for k = 0, 2 do
		local p = part(CFrame.new(at.X, at.Y + h / 2, at.Z) * CFrame.Angles(0, k * math.pi / 3 + 0.3, 0), Vector3.new(r * 1.732, h, r), pick(FALL), "IceColumn")
		p.Transparency = 0.08
	end
	for k = 0, 2 do
		part(CFrame.new(at.X, top - 5, at.Z) * CFrame.Angles(0, k * math.pi / 3, 0), Vector3.new(r * 2.6, 10, r * 1.5), ICE_DEEP, "IceColumnCap")
		part(CFrame.new(at.X, at.Y + 3, at.Z) * CFrame.Angles(0, k * math.pi / 3 + 0.5, 0), Vector3.new(r * 1.9, 6, r * 1.1), ICE_DEEP, "IceColumnBase")
	end
	part(CFrame.new(at.X, at.Y + 0.6, at.Z), Vector3.new(r * 2.3, 2.4, r * 2.3), SNOW, "IceColumnSnow", Enum.PartType.Ball)
	local core = part(CFrame.new(at.X, at.Y + h / 2, at.Z), Vector3.new(r * 0.5, h - 12, r * 0.5), CYAN, "IceColumnCore", nil, Enum.Material.Neon)
	core.Transparency = 0.55
end

local function cave()
	local A = map:FindFirstChild("Ascent")
	local gb = A and A:FindFirstChild("CavesGraybox")
	if not gb then return end
	local arches = {}
	for _, p in ipairs(gb:GetChildren()) do
		if not p:IsA("BasePart") then continue end
		if p.Name == "GlacierFace" then
			hide(p, true)
		elseif p.Name == "IceShelf" or p.Name == "ShelfSnow" or p.Name == "Icicle" or p.Name == "CaveCrystal" then
			hide(p, false)
		elseif p.Name:match("^IcePillar") then
			hide(p, true)
			-- an ice spawn point left inside the pillar's collision box can't be
			-- melted (the box blocks line of sight): step it out onto open floor
			local isp = map:FindFirstChild("IceSpawnPoints")
			for _, f in ipairs(if isp then isp:GetChildren() else {}) do
				for _, sp in ipairs(f:GetChildren()) do
					if sp:IsA("BasePart") then
						local q = p.CFrame:PointToObjectSpace(sp.Position)
						if math.abs(q.X) < p.Size.X / 2 + 1 and math.abs(q.Z) < p.Size.Z / 2 + 1 then
							local away = Vector3.new(sp.Position.X - p.Position.X, 0, sp.Position.Z - p.Position.Z)
							if away.Magnitude < 0.1 then away = Vector3.new(0, 0, 1) end
							local to = Vector3.new(p.Position.X, sp.Position.Y, p.Position.Z) + away.Unit * (p.Size.X / 2 + 12)
							sp.CFrame = sp.CFrame - sp.Position + to
							sp:SetAttribute("MovedBy", "Caves: out of " .. p.Name)
						end
					end
				end
			end
			local r = p.Size.X / 2 + 1
			iceColumn(Vector3.new(p.Position.X, FLOOR, p.Position.Z), roofY(p.Position.Z) + 6, r)
		elseif p.Name == "IceArch" then
			local key = math.floor(p.Position.Z / 10 + 0.5)
			arches[key] = arches[key] or {}
			table.insert(arches[key], p)
		end
	end
	-- the arches: glacier ice with snow on the crown and icicles beneath,
	-- their feet sunk in rock
	for _, segs in pairs(arches) do
		local lo1, lo2
		for _, p in ipairs(segs) do
			p.Color = pick(FALL)
			p.Material = Enum.Material.SmoothPlastic
			p.Transparency = 0.06
			if p.CFrame.UpVector.Y > 0.55 then
				part(p.CFrame * CFrame.new(0, p.Size.Y / 2 + 0.5, 0), Vector3.new(p.Size.X + 0.6, 1.6, p.Size.Z), SNOW, "ArchSnow")
				icicle((p.CFrame * CFrame.new(rng:NextNumber(-2, 2), -p.Size.Y / 2, 0)).Position, rng:NextNumber(4, 10))
			end
			if not lo1 or p.Position.Y < lo1.Position.Y then
				lo2 = lo1
				lo1 = p
			elseif not lo2 or p.Position.Y < lo2.Position.Y then
				lo2 = p
			end
		end
		local mid = Vector3.zero
		for _, p in ipairs(segs) do mid += p.Position end
		mid /= #segs
		for _, foot in ipairs({ lo1, lo2 }) do
			if foot then
				local f = Vector3.new(foot.Position.X, FLOOR, foot.Position.Z)
				local outward = Vector3.new(f.X - mid.X, 0, 0).Unit
				for _, r in ipairs({ 6, 4.5, 3 }) do
					local at = f + outward * 3
					if clear(at, r) then
						put("ROCK_04_TallBoulder", at - Vector3.new(0, 1, 0), rng:NextNumber(0, TAU), r * 2.6, "ArchFoot")
						if clear(at + outward * r, r * 0.7) then
							put("ROCK_09_SnowyFormation", at + outward * r, rng:NextNumber(0, TAU), r * 1.4, "ArchFoot")
						end
						break
					end
				end
			end
		end
	end
	-- the second arch's east foot runs into the east cliff
	if clear(Vector3.new(-160, FLOOR, -580), 8) then
		put("ROCK_15_IcyCliffFormation", Vector3.new(-150, FLOOR - 6, -580), -math.pi / 2, 52, "ArchFoot")
	end
	-- the old landmark posts at the mouth
	local lm = A:FindFirstChild("GlacierCaves")
	if lm then
		for _, p in ipairs(lm:GetDescendants()) do hide(p, false) end
	end
	-- the first-pass falls off the terrace front become cascades (falls())
	local mg = A:FindFirstChild("MountainGraybox")
	if mg then
		for _, n in ipairs({ "Fall4", "Fall5" }) do
			local f = mg:FindFirstChild(n)
			if f then hide(f, false) end
		end
	end
	-- the mouth: the sign hangs from the roof's west lip on two chains
	local R = Caves.Config.roof
	local m = Caves.Config.mouth
	local sy = FLOOR + 34
	local at = Vector3.new(R.x0 - 2, sy, m.Z)
	local cf = CFrame.lookAt(at, at + Vector3.new(-1, 0, 0))
	nameBoard(cf, 30, 8, "Glacier Caves", nil)
	for _, sx in ipairs({ -1, 1 }) do
		local top = cf * CFrame.new(sx * 11, 4, 0)
		local len = roofY(m.Z) + 2 - top.Position.Y
		for c = 0, math.floor(len / 1.6) - 1 do
			part(top * CFrame.new(0, c * 1.6 + 0.8, 0) * CFrame.Angles(0, (c % 2) * math.pi / 2, 0), Vector3.new(0.3, 1.6, 0.9), IRON, "CaveSignChain")
		end
	end
	-- lanterns inside, warm against the cyan
	for _, l in ipairs({ { -378, -650 }, { -376, -690 }, { -330, -712 }, { -236, -714 }, { -384, -575 }, { -168, -574 } }) do
		local p = Vector3.new(l[1], FLOOR, l[2])
		if clear(p, 2) then lantern(p, rng:NextNumber(0, TAU), 9) else stats.skipped += 1 end
	end
end

---------------------------------------------------------------------------
-- crystals, runes, frost
---------------------------------------------------------------------------
local function motes(cf: CFrame, size: Vector3, rate: number)
	local p = part(cf, size, CYAN, "FrostMotes")
	p.Transparency = 1
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Rate = rate
	e.Lifetime = NumberRange.new(6, 10)
	e.Speed = NumberRange.new(0.4, 1.2)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, -0.35, 0)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, 0.45), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new(0.25)
	e.Color = ColorSequence.new(Color3.fromRGB(222, 246, 255), Color3.fromRGB(206, 186, 255))
	e.LightEmission = 0.6
	e.LightInfluence = 0
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Parent = p
end

local function crystals()
	local R = Caves.Config.roof
	-- on the cave floor, round the edges only: {x, z, height, colour, light}
	for _, c in ipairs({
		{ -386, -712, 30, CYAN, true }, { -160, -556, 34, VIOLET, true }, { -384, -552, 24, CYAN, true },
		{ -300, -548, 15, VIOLET, false }, { -252, -716, 18, VIOLET, true }, { -302, -716, 13, CYAN, false },
		{ -210, -718, 15, CYAN, false }, { -165, -610, 16, CYAN, false }, { -345, -717, 14, VIOLET, false },
		{ -262, -549, 12, CYAN, false }, { -186, -548, 14, CYAN, false },
	}) do
		local p = Vector3.new(c[1], FLOOR - 0.5, c[2])
		if clear(p, c[3] * 0.32) then cluster(p, c[3], c[4], c[5]) else stats.skipped += 1 end
	end
	-- growing out of the rock above the mouth and from the mountain
	local function high(at: Vector3, h: number, color: Color3, out: Vector3, light: boolean)
		cluster(at, h, color, light, out)
	end
	high(Vector3.new(-404, FLOOR + 30, -640), 26, CYAN, Vector3.new(-1, 0, 0), true)
	high(Vector3.new(-410, FLOOR + 34, -700), 32, VIOLET, Vector3.new(-1, 0, 0), true)
	high(Vector3.new(-150, FLOOR + 70, -612), 28, CYAN, Vector3.new(-1, 0, 0), false)
	high(Vector3.new(-152, FLOOR + 96, -690), 22, VIOLET, Vector3.new(-1, 0, 0), false)
	-- on top of the roof's lip, seen from the lake and the Golem's climb
	high(Vector3.new(-300, R.front + 14, -624), 34, CYAN, Vector3.new(0, 0, 1), true)
	high(Vector3.new(-226, R.front + 12, -628), 24, VIOLET, Vector3.new(0, 0, 1), true)
	high(Vector3.new(-372, R.front + 12, -628), 20, VIOLET, Vector3.new(0, 0, 1), false)
	-- rune stones along the back wall
	for k, x in ipairs({ -360, -282, -232, -196 }) do
		local at = Vector3.new(x, FLOOR + 11, -721)
		if clear(Vector3.new(x, FLOOR, -716), 3) then
			part(CFrame.new(x, FLOOR + 2, -718), Vector3.new(12, 4, 6), pick(ROCK), "RuneStoneFoot")
			runeStone(CFrame.lookAt(at, at + Vector3.new(0, 0, 1)), 9, 16, k)
		end
	end
	-- frost motes under the roof and at the Golem's gate
	motes(CFrame.new(-290, FLOOR + 30, -668), Vector3.new(190, 40, 90), 7)
end

---------------------------------------------------------------------------
-- frozen waterfalls
---------------------------------------------------------------------------
local function cascade(top: Vector3, bottom: number, facing: number, tiers: number, width: number, poolR: number)
	local out = Vector3.new(math.sin(facing), 0, math.cos(facing))
	local h = (top.Y - bottom) / tiers
	local STEP = 3.4
	for t = 0, tiers - 1 do
		local w = width * (0.75 + t * 0.12)
		local at = Vector3.new(top.X, top.Y - t * h, top.Z) + out * (t * STEP)
		local F = CFrame.lookAt(at, at + out)
		local n = math.max(4, math.floor(w / 3.4))
		for j = 0, n - 1 do
			local x = -w / 2 + (j + 0.5) * w / n + rng:NextNumber(-0.4, 0.4)
			local hh = h * rng:NextNumber(0.94, 1.08)
			local d = rng:NextNumber(1.8, 3.4)
			local cf = F * CFrame.new(x, -hh / 2 + 0.4, -d / 2 - rng:NextNumber(0, 1.4)) * CFrame.Angles(0.07, 0, 0)
			part(cf, Vector3.new(w / n + 0.9, hh, d), pick(FALL), "FallSheet")
			if j % 2 == 0 then
				local s = part(cf * CFrame.new(rng:NextNumber(-0.6, 0.6), 0, -d / 2 - 0.06), Vector3.new(0.35, hh * 0.85, 0.2), Color3.fromRGB(215, 248, 255), "FallStreak", nil, Enum.Material.Neon)
				s.Transparency = 0.45
			end
		end
		if t == 0 then
			part(F * CFrame.new(0, 0.9, -0.8), Vector3.new(w + 3, 1.8, 5.4), SNOW, "FallLip")
			part(F * CFrame.new(rng:NextNumber(-2, 2), 1.7, -0.6), Vector3.new(w * 0.55, 2.4, 4.6), SNOW_SHADE, "FallLip", Enum.PartType.Ball)
			for k = 0, 3 do
				local x = -w / 2 + (k + 0.5) * w / 4
				put("SM_Icicles", (F * CFrame.new(x, -2.6, -3.7)).Position, facing, 2.6, "FallIcicles")
			end
		else
			-- the curtain bulges over each step instead of a ledge
			part(F * CFrame.new(rng:NextNumber(-1, 1), 0, -2.6) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(4, w * 0.9, 5), pick(FALL), "FallBulge", Enum.PartType.Cylinder)
		end
		for k = 1, if t == tiers - 1 then 3 else 0 do
			local c = F * CFrame.new(rng:NextNumber(-w / 2, w / 2), -h + 0.8, -rng:NextNumber(3.5, 5.5))
			part(c * CFrame.Angles(rng:NextNumber(0, 1), rng:NextNumber(0, 3), 0), Vector3.one * rng:NextNumber(1.6, 3), pick(FALL), "FallChunk")
		end
		if t % 2 == 0 then
			local lamp = part(F * CFrame.new(0, -h * 0.5, -7), Vector3.new(0.5, 0.5, 0.5), CYAN, "FallGlow")
			lamp.Transparency = 1
			glow(lamp, CYAN, h * 1.6 + 8, 0.5)
		end
	end
	local p = Vector3.new(top.X, bottom, top.Z) + out * (tiers * STEP + poolR * 0.55)
	part(CFrame.new(p + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.24, poolR * 2 + 2.4, poolR * 2 + 2.4), SNOW, "FallPoolRim", Enum.PartType.Cylinder)
	part(CFrame.new(p + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.24, poolR * 2, poolR * 2), Color3.fromRGB(170, 228, 255), "FallPool", Enum.PartType.Cylinder, Enum.Material.Ice)
	for _, sx in ipairs({ -1, 1 }) do
		local q = p + Vector3.new(out.Z, 0, -out.X) * sx * (poolR + 2)
		crystal(q, poolR * 1.1, if sx == 1 then CYAN else VIOLET, facing + sx, nil, false)
	end
end

local function falls()
	-- down the east cliff into the back corner of the cave
	cascade(Vector3.new(-160, FLOOR + 112, -706), FLOOR, -math.pi / 2, 5, 18, 8)
	-- off the terrace front into the valley, seen from the lake and the climb
	cascade(Vector3.new(-205, FLOOR, -538), 7, 0, 4, 22, 12)
	cascade(Vector3.new(-332, FLOOR, -538), 7, 0, 4, 14, 9)
end

---------------------------------------------------------------------------
-- the Glacier Golem's gate
---------------------------------------------------------------------------
local GOLEM_REPLACED = {
	GolemGate = true, ArchCollision = true, GateSnow = true, GateIcicles = true, Rune = true, RuneStone = true,
	GolemLamp = true, GolemLantern = true, Banner = true, BannerTrim = true, BannerRod = true, BannerEmblem = true,
	GolemBoard = true, GolemBoardFrame = true, GolemBoardSnow = true, MedallionRim = true, MedallionCrystal = true,
	GolemSpire = true, GolemShoulder = true, GolemButtress = true,
}

local function clearOld(): number
	local n = 0
	local art = map:FindFirstChild("LakeArt")
	if art then
		for _, c in ipairs(art:GetChildren()) do
			if GOLEM_REPLACED[c.Name] then
				local pos = if c:IsA("Model") then c:GetPivot().Position elseif c:IsA("BasePart") then c.Position else nil
				if pos and pos.X > -455 and pos.X < -335 and pos.Z > -640 and pos.Z < -400 then
					c:Destroy()
					n += 1
				end
			end
		end
	end
	-- the evenly scattered first-pass pines and rocks on the caves floor
	local props = map:FindFirstChild("Props")
	props = props and props:FindFirstChild("Props_GlacierCaves")
	if props then
		for _, c in ipairs(props:GetChildren()) do
			local pos = if c:IsA("Model") then c:GetPivot().Position elseif c:IsA("BasePart") then c.Position else nil
			if pos and pos.X > -400 and pos.X < -140 and pos.Z > -730 and pos.Z < -530 then
				c:Destroy()
				n += 1
			end
		end
	end
	return n
end

local function golem()
	local G = Caves.Config.gate
	local look = G.look.Unit
	local cf = CFrame.lookAt(G.centre, G.centre + look)       -- local +Z toward the approach
	local side = cf.RightVector
	local up = Vector3.yAxis
	local facing = math.atan2(look.X, look.Z)
	local toApproach = math.atan2(-look.X, -look.Z)
	local H = G.H
	local g = sizeOf("gate", H)
	local gX, gZ = g.X, g.Z
	local gate = put("gate", G.centre - Vector3.new(0, 0.4, 0), facing, H, "GolemGate")
	recolour(gate, ICE_GATE)
	for _, sx in ipairs({ -1, 1 }) do
		wall(cf * CFrame.new(sx * gX * 0.39, H / 2, 0), Vector3.new(gX * 0.22, H, gZ), "GateCollision")
	end
	local front = G.centre - look * (gZ / 2 + 0.4)
	-- the cliff the gate is set into: a stack of rock each side, and a brow
	for _, sx in ipairs({ -1, 1 }) do
		for _, o in ipairs({
			{ off = 70, along = 6, foot = -4, h = 62, name = "ROCK_15_IcyCliffFormation" },
			{ off = 60, along = 2, foot = 50, h = 44, name = "ROCK_12_CliffLarge" },
			{ off = 52, along = 6, foot = 86, h = 28, name = "ROCK_09_SnowyFormation" },
		}) do
			local p = G.centre + side * sx * o.off + look * o.along
			local footY = ARENA + o.foot
			if o.foot < 0 then
				local gy = ground(p.X, p.Z, ARENA + 4)
				if not gy or math.abs(gy - ARENA) > 3 then footY = ARENA - 20 end   -- perched on the terrace edge; the lake's cliffs cover below
			end
			put(o.name, Vector3.new(p.X, footY, p.Z), toApproach + sx * rng:NextNumber(0.05, 0.3), (ARENA + o.foot + o.h) - footY, "GolemCliff")
		end
		-- rune slabs low on the rock, either side of the opening
		local rs = front + side * sx * (gX / 2 + 7) + Vector3.new(0, 14, 0) - look * 0.5
		runeStone(CFrame.lookAt(rs, rs - look), 7, 12, sx + 2)
	end
	put("ROCK_12_CliffLarge", G.centre + look * 6 + up * (H - 12), toApproach, 40, "GolemBrow")
	-- snow on the crown, icicles under it
	for k = -3, 3 do
		part(CFrame.new(G.centre + side * (k * gX * 0.12) + up * (H + 0.6)) * CFrame.Angles(0, facing, 0), Vector3.new(11, 3.4, gZ * 0.9), SNOW, "GolemGateSnow", Enum.PartType.Ball)
	end
	for k = -3, 3 do
		local p = front + side * (k * gX * 0.075) + up * (H * 0.7 - math.abs(k) * 1.6) + look * 1.5
		local len = 8 - math.abs(k) * 0.9
		put("SM_Icicles", p - Vector3.new(0, len, 0), facing, len, "GolemGateIcicles")
	end
	-- the emblem: a deep-blue hexagon with a cyan rim and a crystal, set in
	-- the keystone
	local e = CFrame.lookAt(front + up * (H * 0.79), front + up * (H * 0.79) - look)
	for k = 0, 2 do
		part(e * CFrame.new(0, 0, 0.3) * CFrame.Angles(0, 0, k * math.pi / 3), Vector3.new(11.6, 6.7, 0.8), CYAN, "GolemEmblemRim", nil, Enum.Material.Neon).Transparency = 0.2
		part(e * CFrame.Angles(0, 0, k * math.pi / 3), Vector3.new(10, 5.8, 1), DEEP_BLUE, "GolemEmblem")
	end
	local ec = put("SM_Ice_Crystal", (e * CFrame.new(0, -3, -0.8)).Position, facing, 6.5, "GolemEmblemCrystal")
	recolour(ec, Color3.fromRGB(200, 244, 255))
	glow(ec, CYAN, 22, 1)
	-- the name board, mounted on the brow with iron brackets
	local b = CFrame.lookAt(front + up * (H + 7), front + up * (H + 7) - look)
	nameBoard(b, 34, 8, "Glacier Golem", "GUARDIAN OF THE LAKE")
	for _, sx in ipairs({ -1, 1 }) do
		part(b * CFrame.new(sx * 12, 0, 5), Vector3.new(1.2, 1.2, 9), IRON, "GolemBoardBracket")
		part(b * CFrame.new(sx * 12, -2.4, 4) * CFrame.Angles(math.rad(35), 0, 0), Vector3.new(1, 1, 7), IRON, "GolemBoardBracket")
		part(b * CFrame.new(sx * 14, -5.6, 2.4), Vector3.new(5, 3, 5), pick(ROCK), "GolemBoardCorbel")
	end
	-- banners on the pillars
	for _, sx in ipairs({ -1, 1 }) do
		local p = front + side * sx * gX * 0.39 + up * (H * 0.44) - look * 0.6
		banner(CFrame.lookAt(p, p - look), 8, 19, DEEP_BLUE, CYAN)
	end
	-- crystal spires against the rock, lanterns at the threshold
	for _, sx in ipairs({ -1, 1 }) do
		local p = front + side * sx * (gX / 2 + 5) - look * 3
		local gy = ground(p.X, p.Z, ARENA + 6)
		local base = if gy and math.abs(gy - ARENA) < 4 then gy - 0.5 else ARENA - 0.5
		cluster(Vector3.new(p.X, base, p.Z), if sx == 1 then 24 else 18, if sx == 1 then CYAN else VIOLET, true, -look)
		local l = front - look * 5 + side * sx * 15
		local ly = ground(l.X, l.Z, ARENA + 6)
		if ly and math.abs(ly - ARENA) < 4 then lantern(Vector3.new(l.X, ly, l.Z), toApproach, 10) end
	end
	motes(CFrame.new(front - look * 10 + up * 20), Vector3.new(40, 30, 30), 3)
end

---------------------------------------------------------------------------
-- the climbs
---------------------------------------------------------------------------
local function landingRing(p: BasePart)
	local top = p.Position + Vector3.new(0, p.Size.X / 2, 0)
	local r = p.Size.Y / 2
	part(CFrame.new(top + Vector3.new(0, 0.06, 0)) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.12, r * 2 - 0.4, r * 2 - 0.4), MORTAR, "CavePaveBed", Enum.PartType.Cylinder)
	for ringN, rr in ipairs({ r * 0.32, r * 0.64, r * 0.88 }) do
		local count = ringN * 6
		for k = 0, count - 1 do
			local a = (k + ringN * 0.3) / count * TAU
			local len = TAU * rr / count - 0.4
			part(CFrame.new(top + Vector3.new(math.cos(a) * rr, 0.24, math.sin(a) * rr)) * CFrame.Angles(0, -a, 0),
				Vector3.new(r * 0.3, 0.36, len), pick(PAVE), "CavePave")
		end
	end
	return top, r
end

local function paths()
	local A = map:FindFirstChild("Ascent")
	if not A then return end
	for _, name in ipairs({ "GolemRise", "CavesRise" }) do
		local f = A:FindFirstChild(name)
		if f then
			for _, p in ipairs(f:GetChildren()) do
				if p:IsA("BasePart") and p.Transparency < 1 then
					if p.Name == "Ramp" then
						paveOn(p, 4.2, true)
					elseif p.Name == "Approach" then
						paveOn(p, 4.4, false)
					elseif p.Name == "Landing" then
						local top, r = landingRing(p)
						if name == "CavesRise" then
							-- a fence round the open side of the hairpin, lanterns on it
							local pts = {}
							for a = 125, 345, 22 do
								local t = math.rad(a)
								table.insert(pts, top + Vector3.new(math.cos(t) * (r - 1), 0, math.sin(t) * (r - 1)))
							end
							for k = 1, #pts - 1 do fenceLine(pts[k], pts[k + 1], 3.6) end
							lantern(pts[1], 0, 9)
							lantern(pts[#pts], 0, 9)
							lantern(pts[math.floor(#pts / 2) + 1], 0, 9)
						end
					end
				end
			end
			-- the Caves climb gets fences on its kerbs, a lantern every 26 studs
			if name == "CavesRise" then
				local side = 0
				for _, k in ipairs(f:GetChildren()) do
					if k.Name == "Kerb" and k:IsA("BasePart") then
						side += 1
						local a = (k.CFrame * CFrame.new(0, k.Size.Y / 2, k.Size.Z / 2 - 1)).Position
						local b = (k.CFrame * CFrame.new(0, k.Size.Y / 2, -k.Size.Z / 2 + 1)).Position
						fenceLine(a, b, 3.6)
						local n = math.floor((b - a).Magnitude / 26)
						for j = 0, n do
							if (j + side) % 2 == 0 then
								lantern(a + (b - a) * (j / math.max(n, 1)), 0, 9)
							end
						end
					end
				end
			end
		end
	end
	-- the trestle: wooden braces under the Caves climb's bridge decks
	local cr = A:FindFirstChild("CavesRise")
	if cr then
		for _, p in ipairs(cr:GetChildren()) do
			if p.Name == "Pier" and p:IsA("BasePart") then
				local top = p.CFrame * CFrame.new(0, p.Size.Y / 2, 0)
				for _, sz in ipairs({ -1, 1 }) do
					part(top * CFrame.new(0, -2.2, sz * (p.Size.Z / 2 + 0.6)), Vector3.new(p.Size.X + 3, 2.4, 1.2), WOOD_DARK, "TrestleBeam")
					for _, sx in ipairs({ -1, 1 }) do
						part(top * CFrame.new(sx * p.Size.X * 0.26, -10, sz * (p.Size.Z / 2 + 0.7)) * CFrame.Angles(0, 0, sx * 0.62), Vector3.new(1.1, 19, 1.1), WOOD, "TrestleBrace")
					end
				end
			end
		end
	end
	-- crystals and snowy rocks where the climbs meet the ground
	for _, c in ipairs({
		{ -268, 67, -392, 12, CYAN }, { -300, 67, -384, 9, VIOLET },
		{ -388, FLOOR, -646, 10, VIOLET }, { -470, ARENA, -560, 14, CYAN }, { -512, ARENA, -560, 10, VIOLET },
	}) do
		local p = Vector3.new(c[1], c[2], c[3])
		local gy = ground(p.X, p.Z, p.Y + 4)
		if gy and math.abs(gy - p.Y) < 3 and clear(p, c[4] * 0.3) then
			cluster(Vector3.new(p.X, gy - 0.4, p.Z), c[4], c[5], false)
			put(pick({ "ROCK_06_FrostedBoulder", "ROCK_08_ClusterLarge", "ROCK_02_MediumSnowy" }), Vector3.new(p.X + 4, gy - 0.3, p.Z + 3), rng:NextNumber(0, TAU), rng:NextNumber(3, 5), "PathRock")
		else
			stats.skipped += 1
		end
	end
	-- snowy boulders and frosted shrubs along the caves' open front
	for x = -376, -150, 19 do
		local p = Vector3.new(x + rng:NextNumber(-4, 4), FLOOR, -546 + rng:NextNumber(-2, 2))
		local gy = ground(p.X, p.Z, FLOOR + 4)
		if gy and math.abs(gy - FLOOR) < 2 and clear(p, 3) then
			put(pick({ "ROCK_06_FrostedBoulder", "ROCK_02_MediumSnowy", "ROCK_08_ClusterLarge", "SNOW_15_HillSmall" }), Vector3.new(p.X, gy - 0.4, p.Z), rng:NextNumber(0, TAU), rng:NextNumber(3, 6), "FrontRock")
			put(pick({ "PLANT_08_FrostedShrub", "SM_Bush_Snowy", "PLANT_09_WinterReeds" }), Vector3.new(p.X + 4, gy - 0.2, p.Z + 1), rng:NextNumber(0, TAU), rng:NextNumber(2, 3.4), "FrontShrub")
		end
	end
end

---------------------------------------------------------------------------
-- build
---------------------------------------------------------------------------
local function collect()
	spawns, lanes = {}, {}
	local isp = map:FindFirstChild("IceSpawnPoints")
	if isp then
		for _, f in ipairs(isp:GetChildren()) do
			for _, s in ipairs(f:GetChildren()) do
				if s:IsA("BasePart") then table.insert(spawns, s.Position) end
			end
		end
	end
	local A = map:FindFirstChild("Ascent")
	for _, n in ipairs({ "GolemRise", "CavesRise" }) do
		local f = A and A:FindFirstChild(n)
		if f then
			for _, p in ipairs(f:GetChildren()) do
				if p:IsA("BasePart") and (p.Name == "Ramp" or p.Name == "Approach" or p.Name == "Landing") then
					table.insert(lanes, p)
				end
			end
		end
	end
end

function Caves.build(parent: Instance)
	map = parent
	local old = parent:FindFirstChild("CavesArt")
	if old then old:Destroy() end
	stats = { parts = 0, models = 0, lights = 0, skipped = 0 }
	rng = Random.new(9127)
	collect()
	local cleared = clearOld()
	layer = Instance.new("Folder")
	layer.Name = "CavesArt"
	layer.Parent = parent
	local steps = {
		{ "mountain", mountain }, { "roof", roof }, { "cave", cave }, { "crystals", crystals },
		{ "falls", falls }, { "golem", golem }, { "paths", paths },
	}
	for _, s in ipairs(steps) do
		local sub = Instance.new("Folder")
		sub.Name = s[1]
		local into = layer
		layer = sub
		s[2]()
		layer = into
		sub.Parent = into
		task.wait()
	end
	return { cleared = cleared, parts = stats.parts, models = stats.models, lights = stats.lights, skipped = stats.skipped }
end

return Caves
