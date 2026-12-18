--!nonstrict
-- Recipes.Den
-- Frosty's Den, built to the four-angle reference sheet. Runs after Meadow and
-- replaces its first-pass Den pieces; everything here is paint over the box
-- map, apart from the gate pillars and the arena fence, which block.
--
--   gate       a monumental masonry arch: stone courses, voussoirs, an ice
--              lining with icicles, banners, lanterns, snow caps, crystals
--              and Frosty's bust over the name board
--   arena      a round snow floor inside a lantern-lit wooden fence, with
--              snow-capped rocks round the rim and openings to the gate and
--              the Lake stairs
--   enclosure  cliffs and oversized pines round the north and west, layered
--              frozen waterfalls off the Lake and Golem terraces
--   stairs     stone steps paved over the climbs, with the Frozen Lake gate
--              at the top of the Lake stairs
--
-- Gameplay geometry is untouched: the climbs keep their smooth ramps (good for
-- phones), Frosty's stand-in and the Lake barrier stay where they are.

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GridConfig = require(ReplicatedStorage:WaitForChild("Shared").Config.GridConfig)

local Den = {}

local TAU = math.pi * 2
local Y = GridConfig.surface("FrostyArena")

-- The arena: the fighting floor sits round Frosty.
Den.Config = {
	centre = Vector3.new(-483, Y, -298),
	ring = 58,                       -- fence radius
	gate = { at = Vector3.new(-510, Y, -221), look = Vector3.new(0, 0, -1) },
	-- openings in the fence, toward the Den gate and the Lake stairs
	openings = {
		{ toward = Vector3.new(-510, Y, -247), half = 0.33 },
		{ toward = Vector3.new(-420.6, Y, -262.7), half = 0.27 },
	},
}

local STONE = {
	Color3.fromRGB(170, 162, 208), Color3.fromRGB(156, 148, 198),
	Color3.fromRGB(184, 176, 218), Color3.fromRGB(146, 138, 190),
	Color3.fromRGB(162, 158, 204),
}
local STONE_DARK = Color3.fromRGB(124, 116, 168)
local MORTAR = Color3.fromRGB(78, 70, 116)
local PAVE = { Color3.fromRGB(178, 172, 208), Color3.fromRGB(162, 156, 196), Color3.fromRGB(192, 186, 218), Color3.fromRGB(150, 144, 186) }
local SNOW = Color3.fromRGB(241, 245, 255)
local SNOW_SHADE = Color3.fromRGB(222, 228, 248)
local WOOD = Color3.fromRGB(112, 74, 52)
local WOOD_DARK = Color3.fromRGB(78, 52, 40)
local PLUM = Color3.fromRGB(86, 46, 152)
local GOLD = Color3.fromRGB(242, 192, 86)
local LANTERN = Color3.fromRGB(255, 184, 100)
local CYAN = Color3.fromRGB(120, 220, 255)
local ICE = Color3.fromRGB(150, 222, 255)
local COAL = Color3.fromRGB(38, 34, 46)

local layer: Folder = nil
local map: Instance = nil
local rng = Random.new(7311)
local stats = { parts = 0, models = 0, lights = 0 }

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

-- A library model standing on `at`, front toward `facing` (0 = +Z), `height` tall.
local function put(name: string, at: Vector3, facing: number, height: number, label: string?): Model?
	local source = find(name)
	if not source then
		warn(`Den: '{name}' is not in the AssetLibrary`)
		return nil
	end
	local m = source:Clone()
	m.Name = label or name
	local native = source:GetAttribute("NativeHeight") or source:GetExtentsSize().Y
	m:ScaleTo(source:GetScale() * (height / native))
	m:PivotTo(CFrame.new(at) * CFrame.Angles(0, facing + math.pi, 0))
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = height > 3
		end
	end
	m.Parent = layer
	stats.models += 1
	return m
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
	local target: BasePart? = nil
	if host:IsA("BasePart") then
		target = host
	else
		for _, d in ipairs(host:GetDescendants()) do
			if d:IsA("BasePart") and d.Material == Enum.Material.Neon then target = d break end
		end
		if not target then target = host:FindFirstChildWhichIsA("BasePart", true) end
	end
	if not target then return end
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = target
	stats.lights += 1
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
	local hit = workspace:Raycast(Vector3.new(x, (from or 200) + 2, z), Vector3.new(0, -400, 0), params)
	return if hit then hit.Position.Y else nil
end

local function onArena(p: Vector3, pad: number): boolean
	for _, o in ipairs({ Vector3.zero, Vector3.new(pad, 0, 0), Vector3.new(-pad, 0, 0), Vector3.new(0, 0, pad), Vector3.new(0, 0, -pad) }) do
		local g = ground(p.X + o.X, p.Z + o.Z, Y + 5)
		if not g or math.abs(g - Y) > 1.5 then return false end
	end
	return true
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
		t.Size = UDim2.fromScale(0.9, if sub then 0.62 else 0.8)
		t.Position = UDim2.fromScale(0.05, if sub then 0.06 else 0.1)
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.Text = title
		t.TextColor3 = Color3.fromRGB(255, 240, 214)
		t.TextStrokeColor3 = Color3.fromRGB(60, 36, 26)
		t.TextStrokeTransparency = 0.4
		t.Parent = gui
		if sub then
			local s = Instance.new("TextLabel")
			s.BackgroundTransparency = 1
			s.Size = UDim2.fromScale(0.76, 0.24)
			s.Position = UDim2.fromScale(0.12, 0.7)
			s.Font = Enum.Font.FredokaOne
			s.TextScaled = true
			s.Text = sub
			s.TextColor3 = GOLD
			s.Parent = gui
		end
	end
end

-- a purple banner with gold trim and a white snowflake, hung on a rod;
-- cf is the cloth's centre, facing its local +Z
local function banner(cf: CFrame, w: number, h: number)
	part(cf, Vector3.new(w, h, 0.4), PLUM, "DenBanner")
	part(cf * CFrame.new(0, h / 2 - 0.5, 0.05), Vector3.new(w + 0.3, 1, 0.5), GOLD, "DenBannerTrim")
	part(cf * CFrame.new(0, -h / 2 + 0.5, 0.05), Vector3.new(w + 0.3, 1, 0.5), GOLD, "DenBannerTrim")
	for _, sx in ipairs({ -1, 1 }) do
		part(cf * CFrame.new(sx * (w / 2 - 0.35), 0, 0.05), Vector3.new(0.35, h - 1, 0.46), GOLD, "DenBannerTrim")
	end
	part(cf * CFrame.new(0, h / 2 + 0.3, 0.3), Vector3.new(w + 2.4, 0.7, 0.7), WOOD_DARK, "DenBannerRod", Enum.PartType.Cylinder)
	-- tail: a notch cut into the hem, two gold points
	for _, sx in ipairs({ -1, 1 }) do
		part(cf * CFrame.new(sx * w / 4, -h / 2 - 0.9, 0) * CFrame.Angles(0, 0, sx * 0.5), Vector3.new(w / 2 + 0.4, 1.6, 0.4), PLUM, "DenBanner")
	end
	local flake = cf * CFrame.new(0, h * 0.06, 0.3)
	local arm = w * 0.58
	for k = 0, 2 do
		local r = flake * CFrame.Angles(0, 0, k * math.pi / 3)
		part(r, Vector3.new(arm, w * 0.09, 0.2), SNOW, "DenBannerFlake")
		for _, e in ipairs({ -1, 1 }) do
			for _, t in ipairs({ -1, 1 }) do
				part(r * CFrame.new(e * arm * 0.32, 0, 0) * CFrame.Angles(0, 0, e * t * 0.8), Vector3.new(arm * 0.22, w * 0.07, 0.2), SNOW, "DenBannerFlake")
			end
		end
	end
end

-- stone paving over a walking surface. cf: centre of the surface, up = its
-- normal, look = uphill. Rows of stones with a step lip, so a ramp reads as
-- shallow stairs from any angle while staying a smooth slope underfoot.
local function pave(cf: CFrame, width: number, length: number, rowLen: number, steps: boolean)
	local rows = math.max(1, math.floor(length / rowLen))
	local rl = length / rows
	part(cf * CFrame.new(0, 0.06, 0), Vector3.new(width, 0.12, length), MORTAR, "DenPaveBed")
	for r = 0, rows - 1 do
		local z = length / 2 - (r + 0.5) * rl     -- local -Z is uphill (look)
		local x = -width / 2
		local first = true
		while x < width / 2 - 0.5 do
			local w = if first and r % 2 == 1 then rng:NextNumber(1.6, 2.6) else rng:NextNumber(3.2, 5)
			first = false
			if width / 2 - (x + w) < 1.4 then w = width / 2 - x end
			part(cf * CFrame.new(x + w / 2, 0.24, z), Vector3.new(w - 0.28, 0.36, rl - 0.32), pick(PAVE), "DenPave")
			x += w
		end
		if steps then
			part(cf * CFrame.new(0, 0.3, z + rl / 2 - 0.25), Vector3.new(width - 0.2, 0.5, 0.5), STONE_DARK, "DenStepLip")
		end
	end
end

-- paving laid on a box map part's top face, along its length (its look)
local function paveOn(p: BasePart, rowLen: number, steps: boolean, trimEnds: number?)
	local cf = p.CFrame * CFrame.new(0, p.Size.Y / 2, 0)
	pave(cf, p.Size.X - 0.6, p.Size.Z - (trimEnds or 0), rowLen, steps)
end

---------------------------------------------------------------------------
-- the masonry gate
---------------------------------------------------------------------------
-- o: ground centre of the opening, LookVector through the gate (local -Z);
-- the approach side is local +Z.
local function stoneGate(o: CFrame, g)
	local W, P, Hs, T, D, ch = g.W, g.P, g.Hs, g.T, g.D, g.course
	local r1, r2 = W / 2, W / 2 + T
	local rM = (r1 + r2) / 2
	local Htop = Hs + r2 + 1
	local X = W / 2 + P
	local function opening(yc: number): number
		if yc < Hs or yc >= Htop then return W / 2 end
		local dy = yc - Hs
		return if dy < r2 then math.sqrt(r2 * r2 - dy * dy) else 0
	end
	local function core(yc: number): number
		if yc < Hs or yc >= Htop then return W / 2 + 0.6 end
		local dy = yc - Hs
		return if dy < rM then math.sqrt(rM * rM - dy * dy) else 0
	end
	-- plinths, sunk into the ground
	for _, sx in ipairs({ -1, 1 }) do
		part(o * CFrame.new(sx * (W / 2 + P / 2), -2, 0), Vector3.new(P + 2.4, 9, D + 2.4), STONE_DARK, "GatePlinth")
		part(o * CFrame.new(sx * (W / 2 + P / 2), 2.75, 0), Vector3.new(P + 2.8, 0.5, D + 2.8), SNOW_SHADE, "GateSnow")
	end
	-- the courses
	local y0 = 2.5
	local i = 0
	local topY = y0
	while y0 < g.towerTop do
		local yc = y0 + ch / 2
		local xi = opening(yc)
		local ci = core(yc)
		local runs, cores
		if yc >= Htop then
			runs = { { -X, -W / 2 }, { W / 2, X } }
			cores = runs
		elseif xi <= 0 then
			runs = { { -X, X } }
			cores = if ci <= 0 then runs else { { -X, -ci }, { ci, X } }
		else
			runs = { { -X, -xi }, { xi, X } }
			cores = { { -X, -ci }, { ci, X } }
		end
		for _, c in ipairs(cores) do
			if c[2] - c[1] > 0.2 then
				part(o * CFrame.new((c[1] + c[2]) / 2, yc, 0), Vector3.new(c[2] - c[1] - 0.1, ch, D - 0.9), MORTAR, "GateCore")
			end
		end
		for _, run in ipairs(runs) do
			local a, b = run[1], run[2]
			local x = a
			local w = if i % 2 == 0 then rng:NextNumber(4.2, 6) else rng:NextNumber(2.2, 3.4)
			while x < b - 0.3 do
				if b - (x + w) < 1.6 then w = b - x end
				part(o * CFrame.new(x + w / 2, yc, rng:NextNumber(-0.1, 0.25)), Vector3.new(w - 0.34, ch - 0.34, D + rng:NextNumber(-0.1, 0.5)), pick(STONE), "GateStone")
				x += w
				w = rng:NextNumber(4.4, 6.8)
			end
		end
		topY = y0 + ch
		y0 += ch
		i += 1
	end
	-- the arch ring: voussoirs and a proud keystone
	local N = math.floor(math.pi * rM / 5.4)
	if N % 2 == 0 then N += 1 end
	for k = 0, N - 1 do
		local a = (k + 0.5) / N * math.pi
		local key = k == (N - 1) / 2
		local len = math.pi * rM / N - 0.34
		local cf = o * CFrame.new(math.cos(a) * rM, Hs + math.sin(a) * rM, 0) * CFrame.Angles(0, 0, a - math.pi / 2)
		if key then
			part(cf * CFrame.new(0, 0.8, 0), Vector3.new(len + 1.4, T + 1.8, D + 1.6), Color3.fromRGB(196, 190, 228), "GateKeystone")
		else
			part(cf, Vector3.new(len, T - 0.34, D + 0.6), pick(STONE), "GateVoussoir")
		end
	end
	-- the ice lining inside the arch and the pillars
	local NI = 18
	local ri = r1 - 0.9
	for k = 0, NI - 1 do
		local a = (k + 0.5) / NI * math.pi
		local cf = o * CFrame.new(math.cos(a) * ri, Hs + math.sin(a) * ri, 0) * CFrame.Angles(0, 0, a - math.pi / 2)
		local p = part(cf, Vector3.new(math.pi * r1 / NI + 0.5, 1.8, D - 0.4), ICE, "GateIce", nil, Enum.Material.Glass)
		p.Transparency = 0.15
		for _, e in ipairs({ -1, 1 }) do
			part(o * CFrame.new(math.cos(a) * (r1 - 1.9), Hs + math.sin(a) * (r1 - 1.9), e * (D / 2 - 0.3)) * CFrame.Angles(0, 0, a - math.pi / 2),
				Vector3.new(math.pi * r1 / NI + 0.3, 0.45, 0.45), CYAN, "GateIceRim", nil, Enum.Material.Neon)
		end
	end
	for _, sx in ipairs({ -1, 1 }) do
		local p = part(o * CFrame.new(sx * (W / 2 - 0.9), Hs / 2 + 1.5, 0), Vector3.new(1.8, Hs - 1, D - 0.4), ICE, "GateIce", nil, Enum.Material.Glass)
		p.Transparency = 0.15
		for _, e in ipairs({ -1, 1 }) do
			part(o * CFrame.new(sx * (W / 2 - 1.9), Hs / 2 + 1.5, e * (D / 2 - 0.3)), Vector3.new(0.45, Hs - 1, 0.45), CYAN, "GateIceRim", nil, Enum.Material.Neon)
		end
		-- crystal shards growing from the lining's feet
		local foot = (o * CFrame.new(sx * (W / 2 - 1.4), 0, rng:NextNumber(-2, 2))).Position
		local c = put("SM_Ice_Crystal", foot - Vector3.new(0, 0.5, 0), sx, g.shard, "GateShard")
		if c then c:PivotTo(c:GetPivot() * CFrame.Angles(0, 0, math.rad(sx * 14))) end
		put("SM_Ice_Crystal", foot + o.LookVector * (D * 0.3) - Vector3.new(0, 0.5, 0), sx * 2, g.shard * 0.6, "GateShard")
		put("FROST_02_ClusterMedium", foot - o.LookVector * (D * 0.3), sx, g.shard * 0.35, "GateFrost")
	end
	local heart = part(o * CFrame.new(0, Hs + r1 - 2, 0), Vector3.new(1, 1, 1), ICE, "GateIceGlow")
	heart.Transparency = 1
	glow(heart, CYAN, g.W * 0.9, 1.6)
	-- icicles under the arch, front and back
	for _, e in ipairs({ -1, 1 }) do
		for k = 0, g.icicles - 1 do
			local a = math.pi * (0.2 + 0.6 * (k + 0.5) / g.icicles)
			local r = r1 - 1.4
			local h = g.icicle * (0.7 + 0.5 * math.sin(a)) * rng:NextNumber(0.8, 1.15)
			local p = (o * CFrame.new(math.cos(a) * r, Hs + math.sin(a) * r, e * (D / 2 - 1))).Position
			put("SM_Icicles", p - Vector3.new(0, h, 0), math.atan2(o.LookVector.X, o.LookVector.Z), h, "GateIcicles")
		end
	end
	-- cornice over the crown, the snow lying on it, icicles along its lip
	part(o * CFrame.new(0, Htop + 1.1, 0), Vector3.new(2 * X + 2.4, 2.2, D + 2.4), STONE_DARK, "GateCornice")
	part(o * CFrame.new(0, Htop + 2.8, 0), Vector3.new(W + 0.6, 1.4, D + 2.8), SNOW, "GateSnow")
	for k = -2, 2 do
		part(o * CFrame.new(k * W / 5.5 + rng:NextNumber(-1, 1), Htop + 3.4, rng:NextNumber(-1.5, 1.5)), Vector3.new(W / 4, 2.4, D * 0.6), SNOW, "GateSnow", Enum.PartType.Ball)
	end
	for k = 0, 5 do
		local x = -X + 1.5 + k * (2 * X - 3) / 5
		put("SM_Icicles", (o * CFrame.new(x, Htop - 2.4, D / 2 + 1.1)).Position, math.atan2(-o.LookVector.X, -o.LookVector.Z), 2.4, "GateIcicles")
	end
	-- tower caps: a slab, deep snow and a crown of glowing crystals
	for _, sx in ipairs({ -1, 1 }) do
		local cx = sx * (W / 2 + P / 2)
		part(o * CFrame.new(cx, topY + 1, 0), Vector3.new(P + 2.4, 2, D + 2.4), STONE_DARK, "GateCap")
		part(o * CFrame.new(cx, topY + 2.6, 0), Vector3.new(P + 2.8, 1.4, D + 2.8), SNOW, "GateSnow")
		part(o * CFrame.new(cx + rng:NextNumber(-1, 1), topY + 3.4, 0), Vector3.new(P * 0.9, 3.2, D * 0.8), SNOW, "GateSnow", Enum.PartType.Ball)
		part(o * CFrame.new(cx - sx * P * 0.2, topY + 4.2, D * 0.12), Vector3.new(P * 0.5, 2.6, D * 0.5), SNOW_SHADE, "GateSnow", Enum.PartType.Ball)
		local base = (o * CFrame.new(cx, topY + 3, 0)).Position
		local c = put("SM_Ice_Crystal", base, sx, g.crystal, "GateCrystal")
		if c then c:PivotTo(c:GetPivot() * CFrame.Angles(0, 0, math.rad(-sx * 8))) end
		put("SM_Ice_Crystal", base + o.RightVector * sx * P * 0.28, sx * 2, g.crystal * 0.62, "GateCrystal")
		put("SM_Ice_Crystal", base - o.RightVector * sx * P * 0.3 + o.LookVector * 1.5, sx * 3, g.crystal * 0.5, "GateCrystal")
		glow(c, CYAN, 20, 1.2)
	end
	-- the pillars block like stone
	for _, sx in ipairs({ -1, 1 }) do
		wall(o * CFrame.new(sx * (W / 2 + P / 2), topY / 2, 0), Vector3.new(P, topY + 4, D), "GateCollision")
	end
	wall(o * CFrame.new(0, (Hs + r1 + Htop) / 2 + 1, 0), Vector3.new(W, Htop - Hs - r1 + 4, D), "GateCollision")
	-- name board over the keystone
	local by = Hs + r2 - g.boardH * 0.3
	local boardCF = o * CFrame.new(0, by, D / 2 + 1.4)
	local board = part(boardCF, Vector3.new(g.boardW, g.boardH, 1.2), Color3.fromRGB(92, 58, 42), "GateBoard")
	textBoard(board, g.title, g.sub)
	part(boardCF * CFrame.new(0, 0, -0.35), Vector3.new(g.boardW + 1.4, g.boardH + 1.4, 0.8), GOLD, "GateBoardFrame")
	part(boardCF * CFrame.new(0, g.boardH / 2 + 0.9, 0), Vector3.new(g.boardW + 1.8, 0.9, 2), SNOW, "GateSnow")
	for _, sx in ipairs({ -1, 1 }) do
		part(boardCF * CFrame.new(sx * (g.boardW / 2 + 0.1), 0, -0.2), Vector3.new(1.4, 1.4, 1.6), GOLD, "GateBoardStud", Enum.PartType.Ball)
	end
	-- banners on the pillars' faces
	for _, sx in ipairs({ -1, 1 }) do
		banner(o * CFrame.new(sx * (W / 2 + P / 2), Hs * 0.56, D / 2 + 0.75), P * 0.62, Hs * 0.5)
	end
	-- lanterns on iron brackets at the pillars' outer corners
	for _, sx in ipairs({ -1, 1 }) do
		local ly = Hs * 0.3
		local lx = sx * (X - 1.6)
		part(o * CFrame.new(lx, ly + g.lantern * 0.15, D / 2 + 1.2), Vector3.new(0.5, 0.5, 2.6), WOOD_DARK, "GateBracket")
		part(o * CFrame.new(lx, ly - g.lantern * 0.35, D / 2 + 0.5), Vector3.new(0.5, g.lantern, 1), WOOD_DARK, "GateBracket")
		local l = put("SM_Lantern", (o * CFrame.new(lx, ly - g.lantern * 0.85, D / 2 + 2.4)).Position, math.atan2(-o.LookVector.X, -o.LookVector.Z), g.lantern, "GateLantern")
		glow(l, LANTERN, 22, 1.8)
	end
	return { top = Htop + 3.6, X = X, topY = topY }
end

-- Frosty's bust on the crown: two snowballs, a top hat, a carrot, twig arms
local function frostyBust(o: CFrame, s: number)
	local b = function(x, y, z) return o * CFrame.new(x * s, y * s, z * s) end
	part(b(0, 4.6, 0), Vector3.new(11, 9.6, 10) * s, SNOW, "BustBody", Enum.PartType.Ball)
	part(b(0, 12.2, 0), Vector3.new(8.4, 8.2, 8.2) * s, SNOW, "BustHead", Enum.PartType.Ball)
	part(b(0, 8.8, 0), Vector3.new(8.6, 1.8, 8.6) * s, PLUM, "BustScarf", Enum.PartType.Cylinder).CFrame = b(0, 8.8, 0) * CFrame.Angles(0, 0, math.pi / 2)
	part(b(2.4, 6, 4.2) * CFrame.Angles(0, 0, -0.15), Vector3.new(1.8, 5, 0.6) * s, PLUM, "BustScarf")
	for _, sx in ipairs({ -1, 1 }) do
		part(b(sx * 1.5, 13.3, 3.6), Vector3.new(1.1, 1.3, 0.8) * s, COAL, "BustEye", Enum.PartType.Ball)
		part(b(sx * 1.6, 14.9, 3.5) * CFrame.Angles(0, 0, sx * -0.35), Vector3.new(1.6, 0.4, 0.5) * s, COAL, "BustBrow")
		part(b(sx * 2.4, 11.6, 3.1), Vector3.new(1.4, 0.9, 0.6) * s, Color3.fromRGB(255, 170, 190), "BustCheek", Enum.PartType.Ball)
	end
	part(b(0, 12.4, 5.2) * CFrame.Angles(0, math.pi / 2, 0), Vector3.new(3.2, 1.1, 1.1) * s, Color3.fromRGB(255, 140, 48), "BustNose", Enum.PartType.Cylinder)
	for k = -2, 2 do
		part(b(k * 0.85, 10.6 + math.abs(k) * 0.3, 3.7), Vector3.new(0.6, 0.6, 0.6) * s, COAL, "BustSmile", Enum.PartType.Ball)
	end
	for k = 0, 1 do
		part(b(0, 6.4 - k * 2.6, 5), Vector3.new(1, 1, 0.8) * s, COAL, "BustButton", Enum.PartType.Ball)
	end
	part(b(0, 16.1, 0) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.8, 9.6, 9.6) * s, COAL, "BustHatBrim", Enum.PartType.Cylinder)
	part(b(0, 19.6, 0) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(6.4, 6.2, 6.2) * s, COAL, "BustHat", Enum.PartType.Cylinder)
	part(b(0, 17.3, 0) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(1.3, 6.4, 6.4) * s, PLUM, "BustHatBand", Enum.PartType.Cylinder)
	part(b(0, 22.9, 0) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.5, 6.6, 6.6) * s, SNOW, "BustHatSnow", Enum.PartType.Cylinder)
	for _, sx in ipairs({ -1, 1 }) do
		local arm = b(sx * 8.2, 7.6, 0.6) * CFrame.Angles(0, 0, sx * 0.55)
		part(arm, Vector3.new(8, 0.7, 0.7) * s, WOOD, "BustArm", Enum.PartType.Cylinder)
		part(arm * CFrame.new(sx * 3.6 * s, 0, 0) * CFrame.Angles(0, 0, sx * 0.7), Vector3.new(2.6, 0.45, 0.45) * s, WOOD, "BustTwig", Enum.PartType.Cylinder)
		part(arm * CFrame.new(sx * 3.2 * s, 0, 0) * CFrame.Angles(0, 0, -sx * 0.6), Vector3.new(2.2, 0.45, 0.45) * s, WOOD, "BustTwig", Enum.PartType.Cylinder)
	end
end

-- a snowflake medallion for the Lake gate's crown
local function flakeCrest(o: CFrame, s: number)
	local c = o * CFrame.new(0, 5 * s, 0)
	part(c * CFrame.Angles(0, math.pi / 2, 0), Vector3.new(1.4 * s, 9 * s, 9 * s), STONE_DARK, "CrestRim", Enum.PartType.Cylinder)
	part(c * CFrame.new(0, 0, 0.3 * s) * CFrame.Angles(0, math.pi / 2, 0), Vector3.new(1.2 * s, 7.6 * s, 7.6 * s), Color3.fromRGB(70, 120, 200), "CrestFace", Enum.PartType.Cylinder)
	for k = 0, 2 do
		part(c * CFrame.new(0, 0, 0.95 * s) * CFrame.Angles(0, 0, k * math.pi / 3), Vector3.new(6 * s, 0.6 * s, 0.3 * s), CYAN, "CrestFlake", nil, Enum.Material.Neon)
	end
	glow(part(c * CFrame.new(0, 0, 1.2 * s), Vector3.new(0.5, 0.5, 0.5), CYAN, "CrestGlow"), CYAN, 18, 1.2)
	local cr = put("SM_Ice_Crystal", (c * CFrame.new(0, 4 * s, 0)).Position, 0, 7 * s, "GateCrystal")
	glow(cr, CYAN, 14, 0.8)
end

---------------------------------------------------------------------------
-- the Den gate
---------------------------------------------------------------------------
local function denGate()
	local C = Den.Config.gate
	local o = CFrame.lookAt(C.at, C.at + C.look)
	local info = stoneGate(o, {
		W = 40, P = 16, Hs = 38, T = 9, D = 16, course = 5, towerTop = 84,
		title = "Frosty's Den", sub = "GUARDIAN OF THE MEADOW", boardW = 34, boardH = 9,
		shard = 11, crystal = 13, icicles = 7, icicle = 5, lantern = 4.6,
	})
	local crown = o * CFrame.new(0, info.top, 0)     -- local +Z faces the approach
	frostyBust(crown, 1.05)
	for _, sx in ipairs({ -1, 1 }) do
		local p = (o * CFrame.new(sx * 11, info.top - 0.4, 0)).Position
		local c = put("SM_Ice_Crystal", p, sx, 10, "GateCrystal")
		if c then c:PivotTo(c:GetPivot() * CFrame.Angles(0, 0, math.rad(sx * 16))) end
		put("SM_Ice_Crystal", p + o.RightVector * sx * 3, sx * 2, 6, "GateCrystal")
		glow(c, CYAN, 16, 1)
	end
	-- lantern posts flanking the path in front, and the paving through the gate
	for _, sx in ipairs({ -1, 1 }) do
		for _, dz in ipairs({ 13, 32 }) do
			local p = (o * CFrame.new(sx * 16.5, 0, dz)).Position
			local g = ground(p.X, p.Z, Y + 4)
			if g and math.abs(g - Y) < 6 then
				glow(put("PROP_10_LanternPost", Vector3.new(p.X, g, p.Z), math.atan2(o.RightVector.X, o.RightVector.Z) * -sx, 9, "DenLantern"), LANTERN, 18, 1.4)
			end
		end
	end
end

---------------------------------------------------------------------------
-- the arena
---------------------------------------------------------------------------
local function angleOf(p: Vector3): number
	local c = Den.Config.centre
	return math.atan2(p.Z - c.Z, p.X - c.X)
end

local function angDiff(a: number, b: number): number
	return math.abs((a - b + math.pi) % TAU - math.pi)
end

local function inOpening(a: number, pad: number): boolean
	for _, op in ipairs(Den.Config.openings) do
		if angDiff(a, angleOf(op.toward)) < op.half + pad then return true end
	end
	return false
end

local function ringPoint(a: number, r: number): Vector3
	local c = Den.Config.centre
	return Vector3.new(c.X + math.cos(a) * r, Y, c.Z + math.sin(a) * r)
end

local function arena()
	local C = Den.Config
	local R = C.ring
	local function disc(r: number, dy: number, color: Color3, name: string)
		part(CFrame.new(C.centre + Vector3.new(0, dy, 0)) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.1, r * 2, r * 2), color, name, Enum.PartType.Cylinder, Enum.Material.Snow)
	end
	-- fresh snow inside the fence, a trodden ring, a pale fighting floor
	disc(R - 1, 0.05, SNOW, "ArenaSnow")
	disc(R * 0.72, 0.09, Color3.fromRGB(214, 220, 244), "ArenaTrodden")
	disc(R * 0.62, 0.13, Color3.fromRGB(236, 240, 255), "ArenaFloor")
	-- the fence: snowy rails between lantern posts, closed except the openings
	local segLen = 8.2
	local n = math.floor(TAU * R / segLen)
	local step = TAU / n
	local lit = 0
	for k = 0, n - 1 do
		local a = (k + 0.5) * step
		if not inOpening(a, 0) then
			local p = ringPoint(a, R)
			put("PROP_01_FenceStraightSnowy", p, a - math.pi / 2, 4, "ArenaFence")
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			wall(CFrame.lookAt(p + Vector3.new(0, 2.5, 0), p + Vector3.new(0, 2.5, 0) + tangent), Vector3.new(1.2, 5, segLen + 0.4), "ArenaFenceCollision")
		end
		-- a lantern on every fifth post, and on the posts either side of each opening
		local b = k * step
		local edge = inOpening(b - step / 2, 0) ~= inOpening(b + step / 2, 0)
		if (k % 5 == 0 and not inOpening(b, 0.05)) or edge then
			local p = ringPoint(b, R + 0.6)
			local c = C.centre
			glow(put("PROP_10_LanternPost", p, math.atan2(c.X - p.X, c.Z - p.Z), if edge then 9 else 7.5, "ArenaLantern"), LANTERN, 17, 1.3)
			lit += 1
		end
	end
	-- snow-capped rocks round the rim, inside the fence
	local rocks = { "ROCK_05_FlatBoulder", "ROCK_06_FrostedBoulder", "ROCK_01_SmallSnowy", "ROCK_09_SnowyFormation", "ROCK_02_MediumSnowy" }
	for k = 0, 15 do
		local a = k / 16 * TAU + rng:NextNumber(-0.12, 0.12)
		if not inOpening(a, 0.2) then
			local p = ringPoint(a, R - rng:NextNumber(6, 11))
			put(pick(rocks), p - Vector3.new(0, 0.3, 0), rng:NextNumber(0, TAU), rng:NextNumber(2.2, 4.2), "ArenaRock")
			if k % 3 == 0 then
				put("SM_Snow_Pile", p + Vector3.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3)), rng:NextNumber(0, TAU), 1.2, "ArenaSnowPile")
			end
		end
	end
	-- the paths: through the gate to the fence, and from the fence to the Lake stairs
	local gate = C.gate.at
	pave(CFrame.lookAt(Vector3.new(gate.X, Y, -240), Vector3.new(gate.X, Y, -241)), 28, 24, 3.6, false)
	local from = ringPoint(angleOf(C.openings[2].toward), R - 8)
	local to = C.openings[2].toward
	local mid = (from + to) / 2
	pave(CFrame.lookAt(mid, mid + (to - from).Unit), 22, (to - from).Magnitude + 2, 3.6, false)
	return lit
end

---------------------------------------------------------------------------
-- enclosure: cliffs, pines, crystals, waterfalls
---------------------------------------------------------------------------
local function enclosure()
	local C = Den.Config
	local R = C.ring
	local lake = angleOf(C.openings[2].toward)
	-- pines just outside the fence: oversized, in loose groups
	local placed = 0
	for k = 0, 40 do
		local a = k / 41 * TAU + rng:NextNumber(-0.05, 0.05)
		local open = angDiff(a, lake) < 0.75 or angDiff(a, -0.19) < 0.3 or angDiff(a, angleOf(Vector3.new(-503, Y, -449))) < 0.3 or inOpening(a, 0.25)
		if not open then
			local r = R + rng:NextNumber(8, 20)
			local p = ringPoint(a, r)
			if onArena(p, 3) and not GridConfig.nearAscentPath(p, 6) then
				local big = k % 3 == 0
				put(if big then "HERO_01_AncientSnowyPine" else pick({ "TREE_01_PineLargeSnowy", "TREE_09_FirLargeSnowy", "TREE_06_PineDense" }),
					p - Vector3.new(0, 0.6, 0), rng:NextNumber(0, TAU), if big then rng:NextNumber(38, 46) else rng:NextNumber(26, 34), "DenPine")
				placed += 1
			end
		end
	end
	-- crystals on the diagonals, outside the fence
	for _, a in ipairs({ -2.4, -0.8, 2.75 }) do
		local p = ringPoint(a, R + 6)
		if onArena(p, 2) then
			local c = put("SM_Ice_Crystal", p - Vector3.new(0, 0.4, 0), a, 15, "DenCrystal")
			put("SM_Ice_Crystal", p + Vector3.new(3, -0.4, 2), a + 1, 9, "DenCrystal")
			put("FROST_03_ClusterLarge", p + Vector3.new(-3, 0, -2), a, 4, "DenFrost")
			glow(c, CYAN, 18, 1)
		end
	end
	-- the valley below the north and west rims: cliffs that wall the den in,
	-- and giant pines whose crowns rise over the fence
	for _, c in ipairs({
		{ Vector3.new(-556, 0, -394), 0.25, 54 }, { Vector3.new(-430, 0, -392), -0.3, 50 },
		{ Vector3.new(-612, 0, -330), math.pi / 2 - 0.1, 48 }, { Vector3.new(-620, 0, -262), math.pi / 2 + 0.15, 46 },
	}) do
		local g = ground(c[1].X, c[1].Z, 30) or 7
		if g < 20 then
			put(if c[3] > 50 then "ROCK_15_IcyCliffFormation" else "ROCK_12_CliffLarge", Vector3.new(c[1].X, g - 3, c[1].Z), c[2], c[3], "DenCliff")
		end
	end
	local golemFall = angleOf(Vector3.new(-503, Y, -449))
	for k = 0, 22 do
		local a = -math.pi + k / 22 * 2.4 + rng:NextNumber(-0.06, 0.06)  -- west round to north-north-east
		local p = ringPoint(a, rng:NextNumber(96, 128))
		local g = ground(p.X, p.Z, 30)
		if g and g < 20 and angDiff(a, golemFall) > 0.2 then
			put(if k % 2 == 0 then "HERO_01_AncientSnowyPine" else "TREE_09_FirLargeSnowy", Vector3.new(p.X, g - 1, p.Z), rng:NextNumber(0, TAU), rng:NextNumber(54, 68), "DenValleyPine")
		end
	end
	return placed
end

-- A frozen waterfall in tiers down a cliff face. Each tier is a curtain of
-- pale-blue ice sheets with glowing streaks, under a snowy lip hung with
-- icicles; each tier steps out from the last and widens, so the fall reads
-- as layered from the ground. A glowing frozen pool waits at the foot.
local FALL = { Color3.fromRGB(150, 222, 255), Color3.fromRGB(184, 236, 255), Color3.fromRGB(124, 202, 250), Color3.fromRGB(206, 244, 255) }

local function cascade(top: Vector3, bottom: number, facing: number, tiers: number, width: number, poolR: number)
	local out = Vector3.new(math.sin(facing), 0, math.cos(facing))
	local h = (top.Y - bottom) / tiers
	local STEP = 3.4
	for t = 0, tiers - 1 do
		local w = width * (0.75 + t * 0.15)
		local at = Vector3.new(top.X, top.Y - t * h, top.Z) + out * (t * STEP)
		local F = CFrame.lookAt(at, at + out)          -- local -Z faces the viewer
		local n = math.max(4, math.floor(w / 3.2))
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
		-- the lip: snow over the edge, icicles off its front
		part(F * CFrame.new(0, 0.9, -0.8), Vector3.new(w + 3, 1.8, 5.4), SNOW, "FallLip")
		part(F * CFrame.new(rng:NextNumber(-2, 2), 1.7, -0.6), Vector3.new(w * 0.55, 2.4, 4.6), SNOW_SHADE, "FallLip", Enum.PartType.Ball)
		for k = 0, 3 do
			local x = -w / 2 + (k + 0.5) * w / 4
			put("SM_Icicles", (F * CFrame.new(x, -2.6, -3.7)).Position, facing, 2.6, "FallIcicles")
		end
		-- ice chunks and crystals where the tier lands
		for k = 1, 4 do
			local c = F * CFrame.new(rng:NextNumber(-w / 2, w / 2), -h + 0.8, -rng:NextNumber(3.5, 5.5))
			part(c * CFrame.Angles(rng:NextNumber(0, 1), rng:NextNumber(0, 3), 0), Vector3.one * rng:NextNumber(1.6, 3), pick(FALL), "FallChunk")
		end
		for _, sx in ipairs({ -1, 1 }) do
			local c = put("SM_Ice_Crystal", (F * CFrame.new(sx * (w / 2 + 1.5), -h, -2.5)).Position, facing + sx, 5 + t * 1.5, "FallCrystal")
			if sx == 1 then glow(c, CYAN, 12, 0.8) end
		end
		local lamp = part(F * CFrame.new(0, -h * 0.5, -7), Vector3.new(0.5, 0.5, 0.5), CYAN, "FallGlow")
		lamp.Transparency = 1
		glow(lamp, CYAN, h * 1.4 + 6, 0.65)
	end
	-- the pool at the foot
	local p = Vector3.new(top.X, bottom, top.Z) + out * (tiers * STEP + poolR * 0.55)
	part(CFrame.new(p + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.24, poolR * 2 + 2.4, poolR * 2 + 2.4), SNOW, "FallPoolRim", Enum.PartType.Cylinder)
	part(CFrame.new(p + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.24, poolR * 2, poolR * 2), Color3.fromRGB(170, 228, 255), "FallPool", Enum.PartType.Cylinder, Enum.Material.Ice)
end

local function waterfalls()
	-- off the cliff between the arena and the Lake terrace, beside the stairs
	-- (the reference's right side): it lands just outside the fence
	local lake = Vector3.new(-410, 66, -313)
	local c = Den.Config.centre
	cascade(lake, Y, math.atan2(c.X - lake.X, c.Z - lake.Z), 2, 20, 7)
	-- off the Golem terrace's front, seen over the north rim
	local golem = Vector3.new(-503, 89, -449)
	cascade(golem, 5, math.atan2(c.X - golem.X, c.Z - golem.Z), 3, 30, 14)
end

---------------------------------------------------------------------------
-- the stairs: paving on the climbs, the landing, and the Frozen Lake gate
---------------------------------------------------------------------------
local function stairs()
	local A = map:FindFirstChild("Ascent")
	if not A then return end
	for _, name in ipairs({ "FrostyRise", "LakeRise" }) do
		local f = A:FindFirstChild(name)
		if f then
			for _, p in ipairs(f:GetChildren()) do
				if p:IsA("BasePart") and p.Transparency < 1 then
					if p.Name == "Ramp" then
						paveOn(p, 3.4, true)
					elseif p.Name == "Approach" then
						paveOn(p, 3.6, false)
					elseif p.Name == "Landing" then
						-- the round landing at the hairpin: a ring of stones
						local top = p.Position + Vector3.new(0, p.Size.X / 2, 0)
						local r = p.Size.Y / 2
						part(CFrame.new(top + Vector3.new(0, 0.06, 0)) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.12, r * 2 - 0.4, r * 2 - 0.4), MORTAR, "DenPaveBed", Enum.PartType.Cylinder)
						for ringN, rr in ipairs({ r * 0.3, r * 0.62, r * 0.88 }) do
							local count = ringN * 7
							for k = 0, count - 1 do
								local a = (k + ringN * 0.3) / count * TAU
								local len = TAU * rr / count - 0.4
								part(CFrame.new(top + Vector3.new(math.cos(a) * rr, 0.24, math.sin(a) * rr)) * CFrame.Angles(0, -a, 0),
									Vector3.new(r * 0.28, 0.36, len), pick(PAVE), "DenPave")
							end
						end
						part(CFrame.new(top + Vector3.new(0, 0.26, 0)) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.4, r * 0.4, r * 0.4), pick(PAVE), "DenPave", Enum.PartType.Cylinder)
					end
				end
			end
		end
	end
	-- the Frozen Lake gate stands where the stairs reach the lake
	local lr = A:FindFirstChild("LakeRise")
	if not lr then return end
	local top: BasePart? = nil
	for _, p in ipairs(lr:GetChildren()) do
		if p.Name == "Approach" and p:IsA("BasePart") and (not top or p.Position.Y > top.Position.Y) then top = p end
	end
	if not top then return end
	local look = top.CFrame.LookVector
	local at = top.Position + Vector3.new(0, top.Size.Y / 2, 0) + look * (top.Size.Z / 2 - 8)
	local o = CFrame.lookAt(at, at + look)
	local info = stoneGate(o, {
		W = 30, P = 9, Hs = 24, T = 6, D = 10, course = 4, towerTop = 50,
		title = "Frozen Lake", sub = nil, boardW = 22, boardH = 5.5,
		shard = 6, crystal = 9, icicles = 5, icicle = 3.4, lantern = 3.4,
	})
	flakeCrest(o * CFrame.new(0, info.top - 0.6, 0), 1)
	-- pink lake crystals glimpsed through the opening
	for _, sx in ipairs({ -1, 1 }) do
		local p = (o * CFrame.new(sx * 9, 0, -12)).Position
		local g = ground(p.X, p.Z, at.Y + 4)
		if g and math.abs(g - at.Y) < 3 then
			local c = put("SM_Ice_Crystal", Vector3.new(p.X, g - 0.4, p.Z), sx, 8, "LakeGateCrystal")
			if c then
				for _, d in ipairs(c:GetDescendants()) do
					if d:IsA("BasePart") then d.Color = Color3.fromRGB(255, 170, 230) end
				end
				glow(c, Color3.fromRGB(255, 150, 220), 14, 0.9)
			end
		end
	end
end

---------------------------------------------------------------------------
-- clean-up of the first pass, then build
---------------------------------------------------------------------------
local REPLACED = {
	FrostyGate = true, ArchCollision = true, GateSnow = true, GateIcicles = true,
	DenBoard = true, DenBoardChain = true, DenBoardFrame = true, DenBoardSnow = true,
	MedallionEye = true, MedallionFace = true, MedallionNose = true, MedallionRim = true, MedallionSmile = true,
	Banner = true, BannerEmblem = true, BannerTrim = true, BannerRod = true, BannerPole = true, BannerPoleCap = true,
	DenLantern = true, DenCrystal = true, DenFrost = true,
	ArenaRing = true, ArenaLantern = true, ArenaCrystal = true, ArenaFrost = true,
	LakeGateBoard = true, LakeGateFrame = true,
}

local function clearFirstPass()
	local art = map:FindFirstChild("MeadowArt")
	if not art then return 0 end
	local n = 0
	for _, c in ipairs(art:GetChildren()) do
		if REPLACED[c.Name] then
			local pos = if c:IsA("Model") then c:GetPivot().Position elseif c:IsA("BasePart") then c.Position else nil
			if pos and pos.X > -620 and pos.X < -300 and pos.Z > -400 and pos.Z < -190 then
				c:Destroy()
				n += 1
			end
		end
	end
	return n
end

function Den.build(parent: Instance)
	map = parent
	local old = parent:FindFirstChild("DenArt")
	if old then old:Destroy() end
	stats = { parts = 0, models = 0, lights = 0 }
	rng = Random.new(7311)
	local cleared = clearFirstPass()
	layer = Instance.new("Folder")
	layer.Name = "DenArt"
	local steps = {
		{ "gate", denGate }, { "arena", arena }, { "enclosure", enclosure },
		{ "waterfalls", waterfalls }, { "stairs", stairs },
	}
	layer.Parent = parent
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
	return { cleared = cleared, parts = stats.parts, models = stats.models, lights = stats.lights }
end

return Den
