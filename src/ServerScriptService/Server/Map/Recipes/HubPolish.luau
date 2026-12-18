--!strict
-- Recipes.HubPolish: the art-direction pass over the hub, after HubDetail.
--   lighting   blue-hour sky and ambient, warm local lanterns, restrained bloom
--   plaza      heavier fountain, snowflake emblems, banners, lit seating corners
--   shops      hanging signs, awnings, planters, shop identities, stalls, lights
--   gates      monumental entrances with names; the barrier keeps lock state
--   valley     pines grounded on cliff tops, ice in the faces, lookouts, far peaks
--   cleanup    one light per spot, no light shadows, every light warm
-- Built from the HubDetail box kit into its own layer, so it rebuilds with the map.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local GridConfig = require(ReplicatedStorage.Shared.Config.GridConfig)
local HubDetail = require(script.Parent.HubDetail)

local HubPolish = {}
local H = GridConfig.Hub
local TAU = math.pi * 2

local place: any
local free: any
local K: any
local layer: Folder

local SNOW = Color3.fromRGB(239, 243, 252)
local WOOD = Color3.fromRGB(178, 132, 88)
local WOOD_DARK = Color3.fromRGB(110, 76, 54)
local STONE = Color3.fromRGB(176, 174, 208)
local STONE_DARK = Color3.fromRGB(144, 140, 182)
local STONE_LIGHT = Color3.fromRGB(208, 207, 232)
local PLUM = Color3.fromRGB(96, 62, 138)
local GOLD = Color3.fromRGB(232, 182, 92)
local EMBLEM = Color3.fromRGB(228, 233, 251)
local WARM = Color3.fromRGB(255, 164, 82)
local ICE_LIGHT = Color3.fromRGB(140, 205, 255)
local BULBS = { Color3.fromRGB(255, 176, 84), Color3.fromRGB(255, 150, 70), Color3.fromRGB(255, 196, 110) }

local function box(cf: CFrame, size: Vector3, color: Color3, name: string, collide: boolean?): Part
	return K.box(cf, size, color, name, collide)
end
local function put(name: string, x: number, z: number, facing: number, h: number, label: string?): Model?
	return K.put(name, x, z, facing, h, label or "Polish")
end
local function ground(x: number, z: number): number
	return K.groundY(x, z)
end
local function lamp(parent: Instance?, range: number, bright: number, color: Color3?)
	if not parent then
		return
	end
	local target = parent
	if parent:IsA("Model") then
		for _, p in ipairs(parent:GetDescendants()) do
			if p:IsA("BasePart") and p.Material == Enum.Material.Neon then
				target = p
				break
			end
		end
		if target == parent then
			target = parent.PrimaryPart or parent:FindFirstChildWhichIsA("BasePart", true) :: Instance
		end
	end
	local l = Instance.new("PointLight")
	l.Range = range
	l.Brightness = bright
	l.Color = color or WARM
	l.Shadows = false
	if color then
		l:SetAttribute("KeepColour", true)
	end
	l.Parent = target
end
local function neon(cf: CFrame, size: Vector3, color: Color3, name: string): Part
	local p = box(cf, size, color, name)
	p.Material = Enum.Material.Neon
	return p
end

---------------------------------------------------------------------------
-- Drawing kit: snowflake emblem, rings, banners, light strings
---------------------------------------------------------------------------
-- A six-armed snowflake in the cf's XZ plane (local Y is its normal): the
-- one Melt Ice symbol, used on the paving, the banners and the gates.
local function snowflake(cf: CFrame, r: number, w: number, color: Color3, t: number, name: string)
	for i = 0, 2 do
		local a = cf * CFrame.Angles(0, i * math.pi / 3, 0)
		box(a, Vector3.new(w, t, r * 2), color, name)
		for _, s in ipairs({ -1, 1 }) do
			local tip = a * CFrame.new(0, 0, s * r * 0.55)
			for _, d in ipairs({ -1, 1 }) do
				box(tip * CFrame.new(d * r * 0.14, 0, s * r * 0.14) * CFrame.Angles(0, d * s * math.rad(45), 0), Vector3.new(w * 0.8, t, r * 0.42), color, name)
			end
		end
	end
	box(cf, Vector3.new(r * 0.42, t * 1.05, r * 0.42) , color, name).Shape = Enum.PartType.Block
end

local function ring(centre: CFrame, r: number, w: number, t: number, color: Color3, n: number, name: string, every: number?)
	for i = 1, n do
		if every and i % every ~= 0 then
			continue
		end
		local a = i / n * TAU
		box(centre * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, r), Vector3.new(TAU * r / n + 0.06, t, w), color, name)
	end
end

-- cf: top centre of the cloth; its look vector is the cloth's normal
local function banner(cf: CFrame, w: number, h: number)
	box(cf * CFrame.new(0, 0.2, 0), Vector3.new(w + 0.8, 0.32, 0.32), WOOD_DARK, "BannerRod")
	box(cf * CFrame.new(0, -h / 2, 0), Vector3.new(w, h, 0.14), PLUM, "Banner")
	box(cf * CFrame.new(0, -0.3, 0), Vector3.new(w + 0.04, 0.3, 0.2), GOLD, "BannerTrim")
	box(cf * CFrame.new(0, -h + 0.15, 0), Vector3.new(w + 0.04, 0.3, 0.2), GOLD, "BannerTrim")
	for _, s in ipairs({ -1, 1 }) do
		snowflake(cf * CFrame.new(0, -h * 0.5, s * 0.1) * CFrame.Angles(math.pi / 2, 0, 0), w * 0.34, 0.2, EMBLEM, 0.04, "BannerEmblem")
	end
end

local function stringLights(a: Vector3, b: Vector3, sag: number, spacing: number)
	local n = math.max(2, math.floor((b - a).Magnitude / spacing))
	local prev = a
	for i = 1, n do
		local t = i / n
		local p = a:Lerp(b, t) - Vector3.new(0, sag * 4 * t * (1 - t), 0)
		box(CFrame.lookAt((prev + p) / 2, p), Vector3.new(0.08, 0.08, (p - prev).Magnitude), Color3.fromRGB(64, 52, 62), "LightWire")
		if i < n then
			neon(CFrame.new(p - Vector3.new(0, 0.26, 0)), Vector3.new(0.34, 0.34, 0.34), BULBS[i % #BULBS + 1], "Bulb").Shape = Enum.PartType.Ball
		end
		prev = p
	end
end

local function textBoard(part: BasePart, title: string, sub: string?, color: Color3?)
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0.4
		gui.Parent = part
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(0.92, if sub then 0.62 else 0.86)
		t.Position = UDim2.fromScale(0.04, if sub then 0.04 else 0.07)
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.Text = title
		t.TextColor3 = color or Color3.fromRGB(255, 240, 214)
		t.TextStrokeTransparency = 0.35
		t.TextStrokeColor3 = Color3.fromRGB(52, 34, 30)
		t.Parent = gui
		if sub then
			local s = t:Clone()
			s.Size = UDim2.fromScale(0.8, 0.26)
			s.Position = UDim2.fromScale(0.1, 0.68)
			s.Text = sub
			s.TextColor3 = GOLD
			s.Parent = gui
		end
	end
end

---------------------------------------------------------------------------
-- Lighting: blue hour, warm lanterns
---------------------------------------------------------------------------
local function lighting()
	Lighting.ClockTime = 18.25
	Lighting.GeographicLatitude = 30
	Lighting.Brightness = 1.9
	Lighting.ExposureCompensation = 0.1
	Lighting.Ambient = Color3.fromRGB(118, 120, 164)
	Lighting.OutdoorAmbient = Color3.fromRGB(128, 134, 184)
	Lighting.ColorShift_Top = Color3.fromRGB(196, 200, 236)
	Lighting.ColorShift_Bottom = Color3.fromRGB(80, 82, 160)
	Lighting.EnvironmentDiffuseScale = 0.35
	Lighting.EnvironmentSpecularScale = 0.05
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.6
	local atm = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere", Lighting)
	atm.Density = 0.3
	atm.Offset = 0.3
	atm.Color = Color3.fromRGB(150, 156, 218)
	atm.Decay = Color3.fromRGB(86, 78, 162)
	atm.Glare = 0.15
	atm.Haze = 1.5
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect") or Instance.new("ColorCorrectionEffect", Lighting)
	cc.Saturation = 0.08
	cc.Contrast = 0.1
	cc.Brightness = 0.02
	cc.TintColor = Color3.fromRGB(255, 246, 238)
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect") or Instance.new("BloomEffect", Lighting)
	bloom.Intensity = 0.45
	bloom.Size = 26
	bloom.Threshold = 1.25
	local rays = Lighting:FindFirstChildOfClass("SunRaysEffect")
	if rays then
		rays.Intensity = 0.02
	end
	local dof = Lighting:FindFirstChildOfClass("DepthOfFieldEffect")
	if dof then
		dof.Enabled = false
	end
end

---------------------------------------------------------------------------
-- Plaza
---------------------------------------------------------------------------
local function roadMouths(): { { d: Vector3, side: Vector3, w: number } }
	local out = {}
	for _, r in ipairs(H.roads) do
		local near, far
		if Vector3.new(r.from.X, 0, r.from.Z).Magnitude < H.plaza.radius + 2 then
			near, far = r.from, r.to
		elseif Vector3.new(r.to.X, 0, r.to.Z).Magnitude < H.plaza.radius + 2 then
			near, far = r.to, r.from
		end
		if near then
			local d = Vector3.new(far.X, 0, far.Z).Unit
			table.insert(out, { d = d, side = Vector3.new(-d.Z, 0, d.X), w = r.width })
		end
	end
	return out
end

local function plaza(rng: Random)
	local g = ground(0, 0)
	-- a heavier fountain: stepped plinth, capstones with snow, a raised water
	-- surface, small crystals around the big one and lanterns on the rim
	ring(CFrame.new(0, g + 0.45, 0), 12.5, 3, 0.9, STONE_DARK, 28, "FountainPlinth")
	ring(CFrame.new(0, g + 0.95, 0), 13.3, 1.4, 0.16, SNOW, 28, "FountainPlinthSnow", 2)
	ring(CFrame.new(0, 10.05, 0), 10, 2.9, 0.5, STONE_LIGHT, 24, "FountainCap")
	ring(CFrame.new(0, 10.38, 0), 10.2, 2.1, 0.2, SNOW, 24, "FountainCapSnow", 3)
	local water = box(CFrame.new(0, 9.15, 0) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.3, 18.4, 18.4), Color3.fromRGB(128, 198, 240), "FountainSurface")
	water.Shape = Enum.PartType.Cylinder
	water.Transparency = 0.08
	local glowDisc = neon(CFrame.new(0, 9.02, 0) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.1, 12, 12), Color3.fromRGB(150, 220, 255), "FountainGlow")
	glowDisc.Shape = Enum.PartType.Cylinder
	glowDisc.Transparency = 0.55
	for i = 1, 7 do
		local a = i / 7 * TAU + 0.3
		local rr = rng:NextNumber(5, 7)
		local m = place(layer, "SM_Ice_Crystal", Vector3.new(math.cos(a) * rr, 8.7, math.sin(a) * rr), math.atan2(math.cos(a), math.sin(a)), rng:NextNumber(3.5, 6.5), "FountainCrystal2")
		if m then
			m:PivotTo(m:GetPivot() * CFrame.Angles(math.rad(rng:NextNumber(10, 22)), 0, 0))
		end
	end
	for i = 1, 8 do
		local a = (i + 0.5) / 8 * TAU
		local m = place(layer, "SM_Lantern", Vector3.new(math.cos(a) * 10, 10.3, math.sin(a) * 10), a, 1.6, "RimLantern")
		if i % 2 == 0 then
			lamp(m, 9, 0.8)
		end
	end
	-- the centre crystal keeps a cool, soft light so it glows without burning out
	local dressing = layer.Parent and layer.Parent:FindFirstChild("HubDressing2")
	local centre = dressing and dressing:FindFirstChild("FountainCrystal")
	if centre then
		for _, l in ipairs(centre:GetDescendants()) do
			if l:IsA("PointLight") then
				l.Color = ICE_LIGHT
				l.Brightness = 0.6
				l.Range = 18
				l:SetAttribute("KeepColour", true)
			end
		end
		for _, p in ipairs(centre:GetDescendants()) do
			if p:IsA("BasePart") then
				p.Color = p.Color:Lerp(Color3.fromRGB(150, 200, 240), 0.35)
			end
		end
	end
	-- seating corners: a lantern post behind each pair of benches, berry
	-- bushes either side, snow banked against them
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local d = Vector3.new(sx, 0, sz).Unit
			local t = Vector3.new(-d.Z, 0, d.X)
			local p = d * 31.5
			local gy = ground(p.X, p.Z)
			box(CFrame.new(p.X, gy + 0.9, p.Z), Vector3.new(1.4, 1.8, 1.4), STONE_DARK, "SeatPost", true)
			box(CFrame.new(p.X, gy + 1.9, p.Z), Vector3.new(1.6, 0.25, 1.6), SNOW, "SeatPostSnow")
			lamp(place(layer, "SM_Lantern", Vector3.new(p.X, gy + 2.02, p.Z), 0, 1.7, "SeatLantern"), 11, 0.9)
			for _, s in ipairs({ -1, 1 }) do
				local q = p + t * s * 3.2 + d * 0.6
				put("SM_Holly_Bush", q.X, q.Z, rng:NextNumber() * TAU, rng:NextNumber(1.8, 2.3), "SeatBerries")
				local q2 = p + t * s * 5.2 + d * 1.4
				put("SM_Snow_Pile", q2.X, q2.Z, rng:NextNumber() * TAU, 1.2, "SeatSnow")
			end
		end
	end
	-- road mouths: a snowflake set into the paving, banner poles either side
	-- with warm lights strung between them
	for _, m in ipairs(roadMouths()) do
		local e = m.d * 33.5
		local ey = ground(e.X, e.Z) + 0.3
		local ecf = CFrame.lookAt(Vector3.new(e.X, ey, e.Z), Vector3.new(e.X, ey, e.Z) + m.d)
		ring(ecf, 5.4, 0.5, 0.06, STONE_DARK, 30, "EmblemRing")
		snowflake(ecf, 4.4, 0.55, EMBLEM, 0.07, "Emblem")
		local tops = {}
		for _, s in ipairs({ -1, 1 }) do
			local p = m.d * 50 + m.side * s * (m.w / 2 + 2.4)
			local gy = ground(p.X, p.Z)
			box(CFrame.new(p.X, gy + 0.5, p.Z), Vector3.new(1.8, 1, 1.8), STONE_DARK, "PoleFoot", true)
			box(CFrame.new(p.X, gy + 7, p.Z), Vector3.new(0.6, 13, 0.6), WOOD_DARK, "BannerPole", true)
			local ball = box(CFrame.new(p.X, gy + 13.7, p.Z), Vector3.new(0.9, 0.9, 0.9), GOLD, "PoleFinial")
			ball.Shape = Enum.PartType.Ball
			local armEnd = p - m.side * s * 2.6
			box(CFrame.lookAt(Vector3.new((p.X + armEnd.X) / 2, gy + 12.4, (p.Z + armEnd.Z) / 2), Vector3.new(armEnd.X, gy + 12.4, armEnd.Z)), Vector3.new(0.3, 0.3, 2.9), WOOD_DARK, "BannerArm")
			local bpos = Vector3.new(armEnd.X - m.side.X * s * -0.2, gy + 12.1, armEnd.Z)
			banner(CFrame.lookAt(bpos, bpos + m.d), 2.6, 5.4)
			table.insert(tops, Vector3.new(p.X, gy + 12.9, p.Z))
		end
		stringLights(tops[1], tops[2], 1.6, 1.4)
	end
end

---------------------------------------------------------------------------
-- Shop district
---------------------------------------------------------------------------
type Front = { c: Vector3, f: Vector3, r: Vector3, depth: number, width: number, g: number, yaw: number }

local function frontOf(m: Model): Front?
	local sign: Instance? = nil
	for _, c in ipairs(m:GetChildren()) do
		if c.Name:sub(1, 5) == "Sign_" then
			sign = c
		end
	end
	if not sign then
		return nil
	end
	local cf, size = m:GetBoundingBox()
	local sp = (sign :: Model):GetPivot().Position - cf.Position
	local f = if math.abs(sp.X) > math.abs(sp.Z) then Vector3.new(math.sign(sp.X), 0, 0) else Vector3.new(0, 0, math.sign(sp.Z))
	local r = Vector3.new(-f.Z, 0, f.X)
	local depth = math.abs(f.X) * size.X + math.abs(f.Z) * size.Z
	local width = math.abs(r.X) * size.X + math.abs(r.Z) * size.Z
	local c = Vector3.new(cf.Position.X, 0, cf.Position.Z)
	local face = c + f * depth / 2
	return { c = c, f = f, r = r, depth = depth, width = width, g = ground(face.X, face.Z), yaw = math.atan2(f.X, f.Z) }
end

local function signText(m: Model): string
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("TextLabel") and d.Text ~= "" then
			return d.Text
		end
	end
	return m.Name
end

-- a sign hanging from an iron arm at the front corner, read from the street
local function hangingSign(fr: Front, side: number, icon: string, title: string, tint: Color3): Vector3
	local wall = fr.c + fr.f * (fr.depth / 2 - 0.4) + fr.r * side * (fr.width / 2 - 3)
	local y = fr.g + 12.8
	local tip = wall + fr.f * 7.6
	box(CFrame.lookAt(Vector3.new((wall.X + tip.X) / 2, y, (wall.Z + tip.Z) / 2), Vector3.new(tip.X, y, tip.Z)), Vector3.new(0.3, 0.3, 7.6), Color3.fromRGB(58, 50, 62), "SignArm")
	box(CFrame.lookAt(Vector3.new(wall.X, y - 1, wall.Z) + fr.f * 1.2, Vector3.new(wall.X, y - 1, wall.Z) + fr.f * 2.4) * CFrame.Angles(math.rad(45), 0, 0), Vector3.new(0.22, 0.22, 3.2), Color3.fromRGB(58, 50, 62), "SignBrace")
	local mid = wall + fr.f * 4.2
	local cf = CFrame.lookAt(Vector3.new(mid.X, y - 2.75, mid.Z), Vector3.new(mid.X, y - 2.75, mid.Z) + fr.r)
	local frame = box(cf, Vector3.new(7.2, 4.1, 0.3), tint, "HangingSignFrame")
	local board = box(cf, Vector3.new(6.8, 3.7, 0.42), WOOD_DARK, "HangingSign")
	textBoard(board, icon .. "\n" .. title)
	box(cf * CFrame.new(0, 2.15, 0), Vector3.new(7.1, 0.28, 0.5), SNOW, "HangingSignSnow")
	for _, s in ipairs({ -1, 1 }) do
		box(cf * CFrame.new(s * 2.8, 2.1 + 0.4, 0), Vector3.new(0.1, 0.9, 0.1), Color3.fromRGB(58, 50, 62), "SignChain")
	end
	_ = frame
	return Vector3.new(tip.X, y, tip.Z)
end

local function awning(fr: Front, height: number, width: number, colour: Color3)
	local base = fr.c + fr.f * (fr.depth / 2 + 1.5)
	local cf = CFrame.lookAt(Vector3.new(base.X, fr.g + height, base.Z), Vector3.new(base.X, fr.g + height, base.Z) + fr.f) * CFrame.Angles(math.rad(-16), 0, 0)
	box(cf, Vector3.new(width, 0.35, 3.6), colour, "Awning")
	box(cf * CFrame.new(0, 0.3, 0), Vector3.new(width - 0.2, 0.3, 3.4), SNOW, "AwningSnow")
	box(cf * CFrame.new(0, -0.3, -1.85), Vector3.new(width, 0.5, 0.2), WOOD_DARK, "AwningEdge")
	for _, s in ipairs({ -1, 1 }) do
		local p = fr.c + fr.f * (fr.depth / 2 + 0.6) + fr.r * s * (width / 2 - 0.6)
		box(CFrame.lookAt(Vector3.new(p.X, fr.g + height - 1, p.Z), Vector3.new(p.X, fr.g + height - 1, p.Z) + fr.f) * CFrame.Angles(math.rad(-40), 0, 0), Vector3.new(0.3, 0.3, 2.6), WOOD_DARK, "AwningBracket")
	end
	-- icicles along the drip edge
	for i = -3, 3 do
		local ic = cf * CFrame.new(i * width / 7.5, -0.6, -1.9)
		box(ic, Vector3.new(0.22, 0.5 + (i % 2) * 0.4, 0.22), Color3.fromRGB(206, 236, 252), "Icicle")
	end
end

local function planter(at: Vector3, yaw: number, rng: Random)
	local cf = CFrame.new(at) * CFrame.Angles(0, yaw, 0)
	box(cf * CFrame.new(0, 0.55, 0), Vector3.new(3.4, 1.1, 1.3), WOOD, "Planter", true)
	box(cf * CFrame.new(0, 1.12, 0), Vector3.new(3.5, 0.14, 1.4), WOOD_DARK, "PlanterRim")
	for _, s in ipairs({ -1, 1 }) do
		local p = (cf * CFrame.new(s * 0.8, 1.05, 0)).Position
		place(layer, if rng:NextNumber() < 0.5 then "SM_Holly_Bush" else "SM_Bush_Snowy", p, rng:NextNumber() * TAU, 1.2, "PlanterBush")
	end
end

local function basket(at: Vector3, colour: Color3)
	local b = box(CFrame.new(at + Vector3.new(0, 0.45, 0)) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.9, 1.4, 1.4), Color3.fromRGB(176, 126, 74), "Basket")
	b.Shape = Enum.PartType.Cylinder
	for i = 1, 3 do
		local a = i / 3 * TAU
		local f = box(CFrame.new(at + Vector3.new(math.cos(a) * 0.32, 1.0, math.sin(a) * 0.32)), Vector3.new(0.5, 0.5, 0.5), colour, "BasketFruit")
		f.Shape = Enum.PartType.Ball
	end
end

local function hayBale(cf: CFrame)
	box(cf * CFrame.new(0, 0.75, 0), Vector3.new(2.6, 1.5, 1.6), Color3.fromRGB(226, 194, 110), "HayBale", true)
	for _, s in ipairs({ -0.7, 0.7 }) do
		box(cf * CFrame.new(s, 0.75, 0), Vector3.new(0.12, 1.56, 1.66), Color3.fromRGB(150, 112, 64), "HayBand")
	end
	box(cf * CFrame.new(0, 1.55, 0), Vector3.new(2.3, 0.14, 1.3), SNOW, "HaySnow")
end

local function recolour(m: Instance, map: { [string]: Color3 })
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") then
			local c = map[p.Color:ToHex()]
			if c then
				p.Color = c
			end
		end
	end
end

local function houseNear(c: Vector3): Model?
	for _, m in ipairs(layer.Parent:GetDescendants()) do
		if m:IsA("Model") and m:GetAttribute("NativeHeight") and m.Name:find("House", 1, true) then
			local p = m:GetPivot().Position
			if Vector3.new(p.X - c.X, 0, p.Z - c.Z).Magnitude < 16 then
				return m
			end
		end
	end
	return nil
end

local function shops(village: Instance, rng: Random)
	local fronts: { [string]: Front } = {}
	local plazaward = function(fr: Front): number
		return if fr.r:Dot(-fr.c) > 0 then 1 else -1
	end
	local kinds = {
		{ "EquipmentShop", "🔥", Color3.fromRGB(214, 98, 54) },
		{ "SellStation", "🐾", Color3.fromRGB(96, 150, 84) },
		{ "TokenShop", "❄", Color3.fromRGB(96, 150, 226) },
	}
	for _, k in ipairs(kinds) do
		local m = village:FindFirstChild(k[1]) :: Model?
		local fr = m and frontOf(m)
		if not m or not fr then
			continue
		end
		fronts[k[1]] = fr
		local title = signText(m)
		hangingSign(fr, plazaward(fr), k[2], title, k[3])
		-- existing street signs: text that fills the board
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("TextLabel") then
				d.TextScaled = true
				d.TextStrokeTransparency = 0.45
			end
		end
		awning(fr, 9.6, 9.5, if k[1] == "TokenShop" then Color3.fromRGB(120, 160, 214) else WOOD)
		for _, s in ipairs({ -1, 1 }) do
			local p = fr.c + fr.f * (fr.depth / 2 + 1.3) + fr.r * s * (fr.width / 2 - 4.2)
			planter(Vector3.new(p.X, ground(p.X, p.Z), p.Z), fr.yaw, rng)
		end
	end
	-- the equipment shop sells heat: a glowing brazier, an anvil, heater crates
	local eq = fronts.EquipmentShop
	if eq then
		local s = -plazaward(eq)
		local b = eq.c + eq.f * (eq.depth / 2 + 5) + eq.r * s * (eq.width / 2 - 2)
		local gy = ground(b.X, b.Z)
		K.barrel(Vector3.new(b.X, gy, b.Z), 2.4)
		local fire = neon(CFrame.new(b.X, gy + 2.75, b.Z), Vector3.new(1.3, 0.6, 1.3), Color3.fromRGB(255, 132, 52), "BrazierFire")
		lamp(fire, 14, 1.4, Color3.fromRGB(255, 130, 60))
		neon(CFrame.new(b.X, gy + 3.2, b.Z), Vector3.new(0.7, 0.6, 0.7), Color3.fromRGB(255, 196, 90), "BrazierFlame")
		local a = b + eq.r * s * -3.2
		local ay = ground(a.X, a.Z)
		put("LOG_01_SnowyStump", a.X, a.Z, 0, 1.3, "AnvilStump")
		local acf = CFrame.new(a.X, ay + 1.55, a.Z) * CFrame.Angles(0, eq.yaw, 0)
		box(acf, Vector3.new(1.9, 0.55, 0.8), Color3.fromRGB(84, 82, 104), "Anvil", true)
		box(acf * CFrame.new(0, -0.45, 0), Vector3.new(0.8, 0.45, 0.6), Color3.fromRGB(70, 68, 90), "AnvilFoot")
		for i = 0, 1 do
			local c = b + eq.r * s * 2.6 + eq.f * (i * 1.9 - 1)
			K.crate(CFrame.new(c.X, ground(c.X, c.Z), c.Z) * CFrame.Angles(0, eq.yaw + i * 0.3, 0), 1.7)
			neon(CFrame.new(c.X, ground(c.X, c.Z) + 0.85, c.Z) * CFrame.Angles(0, eq.yaw + i * 0.3, 0) * CFrame.new(0, 0, 0.9), Vector3.new(1.1, 0.18, 0.06), Color3.fromRGB(255, 120, 50), "HeaterCoil")
		end
	end
	-- the sell station deals in animals: hay, a feed trough, a reindeer
	local se = fronts.SellStation
	if se then
		local s = -plazaward(se)
		local b = se.c + se.f * (se.depth / 2 + 4.5) + se.r * s * (se.width / 2 - 2.5)
		local gy = ground(b.X, b.Z)
		hayBale(CFrame.new(b.X, gy, b.Z) * CFrame.Angles(0, se.yaw, 0))
		hayBale(CFrame.new(b.X, gy, b.Z) * CFrame.Angles(0, se.yaw + 0.25, 0) * CFrame.new(0.4, 1.6, 0))
		local t = b + se.r * s * -3.4
		local tcf = CFrame.new(t.X, ground(t.X, t.Z), t.Z) * CFrame.Angles(0, se.yaw + math.pi / 2, 0)
		box(tcf * CFrame.new(0, 0.6, 0), Vector3.new(3, 0.9, 1.3), WOOD, "Trough", true)
		box(tcf * CFrame.new(0, 1.0, 0), Vector3.new(2.7, 0.2, 1.0), Color3.fromRGB(214, 180, 96), "TroughFeed")
		local r = b + se.f * 2.4
		place(layer, "SM_Char_Reindeer", Vector3.new(r.X, ground(r.X, r.Z), r.Z), se.yaw + math.pi / 2, 3.4, "Reindeer")
	end
	-- the token shop is the frost one: ice-blue walls, crystals, cold light
	local tk = fronts.TokenShop
	if tk then
		local house = houseNear(tk.c)
		if house then
			recolour(house, {
				b3453f = Color3.fromRGB(94, 132, 204), ["4ba65d"] = Color3.fromRGB(214, 236, 252),
				["2c7645"] = Color3.fromRGB(62, 92, 160), ["3f8165"] = Color3.fromRGB(62, 92, 160),
			})
		end
		for _, s in ipairs({ -1, 1 }) do
			local p = tk.c + tk.f * (tk.depth / 2 + 2.2) + tk.r * s * 6.6
			put("FROST_03_ClusterLarge", p.X, p.Z, rng:NextNumber() * TAU, 3.6, "TokenFrost")
			local q = p + tk.f * 1.4 + tk.r * s * 1.6
			lamp(put("SM_Ice_Crystal", q.X, q.Z, rng:NextNumber() * TAU, 5.5, "TokenCrystal"), 12, 1, ICE_LIGHT)
		end
		local ig = tk.c + tk.f * (tk.depth / 2 + 6) + tk.r * -plazaward(tk) * (tk.width / 2 + 1)
		if free(Vector3.new(ig.X, 0, ig.Z), 3, true) then
			put("SM_Igloo", ig.X, ig.Z, tk.yaw, 4.5, "TokenIgloo")
		end
	end
	-- lights strung across the street between the facing shops
	if eq and se then
		for _, s in ipairs({ -1, 1 }) do
			local a = eq.c + eq.f * (eq.depth / 2) + Vector3.new(s * (eq.width / 2 - 1.5), 0, 0)
			local b = se.c + se.f * (se.depth / 2) + Vector3.new(s * (se.width / 2 - 1.5), 0, 0)
			stringLights(Vector3.new(a.X, eq.g + 13.6, a.Z), Vector3.new(b.X, se.g + 13.6, b.Z), 3, 1.6)
		end
		local a = eq.c + eq.f * (eq.depth / 2)
		local b = se.c + se.f * (se.depth / 2)
		stringLights(Vector3.new(a.X, eq.g + 14.2, a.Z), Vector3.new(b.X, se.g + 14.2, b.Z), 3.4, 1.6)
	end
	-- market stalls in the gaps along the street, each with its own goods
	local stalls = {
		{ "SM_Market_Stall_Sweets", -111, -21, 0 }, { "SM_Cocoa_Stand", -112, 21, math.pi },
		{ "SM_Market_Stall_Sweets", -142, 21, math.pi }, { "SM_Cocoa_Stand", -160, -21, 0 },
	}
	for i, st in ipairs(stalls) do
		local p = Vector3.new(st[2], 0, st[3])
		if not free(p, 3.5, true) then
			continue
		end
		local m = put(st[1], st[2], st[3], st[4], 7, "Stall")
		lamp(m, 11, 0.8)
		local f = Vector3.new(math.sin(st[4]), 0, math.cos(st[4]))
		local r = Vector3.new(-f.Z, 0, f.X)
		local c = p + r * 4.4 - f * 0.5
		K.crate(CFrame.new(c.X, ground(c.X, c.Z), c.Z) * CFrame.Angles(0, st[4] + 0.2, 0), 1.6)
		local bp = p - r * 4.2 + f * 0.4
		if i % 2 == 0 then
			K.barrel(Vector3.new(bp.X, ground(bp.X, bp.Z), bp.Z), 2)
		else
			basket(Vector3.new(bp.X, ground(bp.X, bp.Z), bp.Z), Color3.fromRGB(214, 78, 62))
		end
		local bk = p - r * 5.4 - f * 1.2
		basket(Vector3.new(bk.X, ground(bk.X, bk.Z), bk.Z), Color3.fromRGB(240, 170, 70))
	end
end

---------------------------------------------------------------------------
-- Zone entrances
---------------------------------------------------------------------------
local function monument(cf: CFrame, half: number, title: string, sub: string, rng: Random)
	-- cf at ground on the path's centre line; its look vector points toward the hub
	for _, s in ipairs({ -1, 1 }) do
		local p = cf * CFrame.new(s * half, 0, 0)
		box(p * CFrame.new(0, 1.3, 0), Vector3.new(7.6, 2.6, 7.6), STONE_DARK, "GateBase", true)
		box(p * CFrame.new(0, 18.1, 0), Vector3.new(5.2, 31, 5.2), STONE, "GatePillar", true)
		box(p * CFrame.new(0, 11, 0), Vector3.new(5.8, 0.8, 5.8), STONE_DARK, "GateBand")
		box(p * CFrame.new(0, 24, 0), Vector3.new(5.8, 0.8, 5.8), STONE_DARK, "GateBand")
		box(p * CFrame.new(0, 34.4, 0), Vector3.new(6.6, 1.6, 6.6), STONE_LIGHT, "GateCap")
		box(p * CFrame.new(0, 35.55, 0), Vector3.new(6.9, 0.7, 6.9), SNOW, "GateCapSnow")
		box(p * CFrame.new(0, 3.3, 0), Vector3.new(7.9, 0.5, 7.9), SNOW, "GateBaseSnow")
		-- lantern on an iron bracket, hub side
		local br = p * CFrame.new(0, 14.5, -3.6)
		box(br * CFrame.new(0, 0, 0.5), Vector3.new(0.3, 0.3, 1.6), Color3.fromRGB(58, 50, 62), "GateBracket")
		lamp(place(layer, "SM_Lantern", (br * CFrame.new(0, -2.4, -0.1)).Position, 0, 2.4, "GateLantern"), 15, 1.1)
		-- ice growing at the foot of the pillar
		local cr = p * CFrame.new(-s * 1.5, 0, -4.6)
		put("FROST_03_ClusterLarge", cr.X, cr.Z, rng:NextNumber() * TAU, 5, "GateFrost")
		local ci = p * CFrame.new(s * 3.2, 0, -4)
		local m = put("SM_Ice_Crystal", ci.X, ci.Z, rng:NextNumber() * TAU, 9, "GateCrystal")
		if m then
			m:PivotTo(m:GetPivot() * CFrame.Angles(math.rad(12), 0, math.rad(s * 8)))
		end
		-- a banner hanging from the lintel
		banner(cf * CFrame.new(s * (half - 4.4), 35.1, -2.4) * CFrame.Angles(0, math.pi, 0), 3.4, 9)
	end
	box(cf * CFrame.new(0, 36.8, 0), Vector3.new(half * 2 + 8, 3.2, 3.8), WOOD_DARK, "GateLintel2", true)
	box(cf * CFrame.new(0, 38.7, 0), Vector3.new(half * 2 + 8.4, 0.7, 4.1), SNOW, "GateLintelSnow")
	local board = box(cf * CFrame.new(0, 42.4, 0), Vector3.new(half + 6, 6.6, 0.9), Color3.fromRGB(86, 58, 46), "GateNameBoard")
	textBoard(board, title, sub)
	box(cf * CFrame.new(0, 42.4, 0), Vector3.new(half + 6.8, 7.4, 0.6), GOLD, "GateNameFrame")
	box(cf * CFrame.new(0, 46.05, 0), Vector3.new(half + 7.2, 0.6, 1.4), SNOW, "GateNameSnow")
	snowflake(cf * CFrame.new(0, 49.6, 0) * CFrame.Angles(math.pi / 2, 0, 0), 2.6, 0.45, Color3.fromRGB(180, 226, 255), 0.5, "GateEmblem")
end

local function gates(parent: Instance, rng: Random)
	local zg = parent:FindFirstChild("ZoneGates")
	local names = { FrozenLake = { "Frozen Lake", "ZONE 2" }, GlacierCaves = { "Glacier Caves", "ZONE 3" } }
	if zg then
		for _, gate in ipairs(zg:GetChildren()) do
			local barrier = gate:FindFirstChild("Barrier") :: BasePart?
			local id = gate:GetAttribute("ZoneId")
			if not barrier or not id then
				continue
			end
			local pos = barrier.Position
			if Vector3.new(pos.X, 0, pos.Z).Magnitude > 240 then
				continue
			end
			local n = barrier.CFrame.LookVector
			if n:Dot(-Vector3.new(pos.X, 0, pos.Z)) < 0 then
				n = -n
			end
			n = Vector3.new(n.X, 0, n.Z).Unit
			local g = ground(pos.X - n.X * 4, pos.Z - n.Z * 4)
			for _, c in ipairs(gate:GetChildren()) do
				if c:IsA("BasePart") and (c.Name == "GatePost" or c.Name == "GateLintel") then
					c.Transparency = 1
				end
			end
			local label = names[id] or { id, "NEXT ZONE" }
			monument(CFrame.lookAt(Vector3.new(pos.X, g, pos.Z), Vector3.new(pos.X, g, pos.Z) + n), barrier.Size.X / 2 + 4, label[1], label[2], rng)
		end
	end
	-- the first zone: a timber gateway inside the ice arch, named and lit
	local mg = H.meadowGate
	if mg then
		local x = mg.X + 7
		local g = ground(x, mg.Z)
		local cf = CFrame.lookAt(Vector3.new(x, g, mg.Z), Vector3.new(x + 1, g, mg.Z))
		for _, s in ipairs({ -1, 1 }) do
			local p = cf * CFrame.new(s * 16.5, 0, 0)
			box(p * CFrame.new(0, 0.8, 0), Vector3.new(3.2, 1.6, 3.2), STONE_DARK, "MeadowFoot", true)
			box(p * CFrame.new(0, 11, 0), Vector3.new(1.8, 20, 1.8), WOOD_DARK, "MeadowPost", true)
			box(p * CFrame.new(-s * 1.6, 18.2, 0) * CFrame.Angles(0, 0, s * math.rad(45)), Vector3.new(3.6, 0.6, 0.6), WOOD, "MeadowBrace")
			lamp(place(layer, "SM_Lantern", (p * CFrame.new(0, 13, -1.4)).Position, 0, 2.2, "MeadowLantern"), 14, 1)
			banner(cf * CFrame.new(s * 10.5, 19.6, -1.3) * CFrame.Angles(0, math.pi, 0), 3, 7.5)
			local cr = p * CFrame.new(s * 2.2, 0, -2.4)
			put("FROST_02_ClusterMedium", cr.X, cr.Z, rng:NextNumber() * TAU, 3.4, "MeadowFrost")
		end
		box(cf * CFrame.new(0, 20.6, 0), Vector3.new(37, 1.6, 2), WOOD_DARK, "MeadowBeam", true)
		box(cf * CFrame.new(0, 21.6, 0), Vector3.new(37.4, 0.5, 2.3), SNOW, "MeadowBeamSnow")
		local board = box(cf * CFrame.new(0, 24.8, 0), Vector3.new(22, 5.6, 0.8), Color3.fromRGB(86, 58, 46), "MeadowBoard")
		textBoard(board, "Snowy Meadow", "ZONE 1  ·  START HERE")
		box(cf * CFrame.new(0, 24.8, 0), Vector3.new(22.8, 6.4, 0.5), GOLD, "MeadowBoardFrame")
		box(cf * CFrame.new(0, 27.9, 0), Vector3.new(23, 0.5, 1.3), SNOW, "MeadowBoardSnow")
	end
end

---------------------------------------------------------------------------
-- Valley: grounded pines and ice on the cliffs, lookouts, far peaks
---------------------------------------------------------------------------
local function lookout(cf: CFrame)
	for _, x in ipairs({ -2.6, 2.6 }) do
		for _, z in ipairs({ -2.6, 2.6 }) do
			box(cf * CFrame.new(x, 4.5, z), Vector3.new(0.7, 9, 0.7), WOOD_DARK, "LookoutLeg")
		end
	end
	box(cf * CFrame.new(0, 9.2, 0), Vector3.new(7, 0.5, 7), WOOD, "LookoutDeck")
	for _, s in ipairs({ -1, 1 }) do
		box(cf * CFrame.new(0, 10.4, s * 3.3), Vector3.new(6.8, 0.25, 0.25), WOOD_DARK, "LookoutRail")
		box(cf * CFrame.new(s * 3.3, 10.4, 0), Vector3.new(0.25, 0.25, 6.8), WOOD_DARK, "LookoutRail")
		local roof = cf * CFrame.new(s * 1.9, 14.3, 0) * CFrame.Angles(0, 0, -s * math.rad(32))
		box(roof, Vector3.new(4.6, 0.35, 7.6), Color3.fromRGB(140, 80, 62), "LookoutRoof")
		box(roof * CFrame.new(0, 0.3, 0), Vector3.new(4.5, 0.3, 7.5), SNOW, "LookoutSnow")
	end
	for _, x in ipairs({ -2.6, 2.6 }) do
		for _, z in ipairs({ -2.6, 2.6 }) do
			box(cf * CFrame.new(x, 11.4, z), Vector3.new(0.5, 3.8, 0.5), WOOD_DARK, "LookoutPost")
		end
	end
	local glow = neon(cf * CFrame.new(0, 10.6, 0), Vector3.new(1, 1.2, 1), Color3.fromRGB(255, 186, 96), "LookoutLamp")
	lamp(glow, 16, 1.2)
end

local function valley(village: Instance, rng: Random)
	local dressing = village:FindFirstChild("HubDressing2")
	if not dressing then
		return
	end
	local cliffs: { Model } = {}
	for _, m in ipairs(dressing:GetChildren()) do
		if m:IsA("Model") and m.Name:find("Cliff", 1, true) and not m.Name:find("Pine", 1, true) and not m.Name:find("Crystal", 1, true) then
			table.insert(cliffs, m)
		end
	end
	-- the cliffs are paint only; let rays find them while this pass dresses them
	local queried: { BasePart } = {}
	for _, c in ipairs(cliffs) do
		for _, p in ipairs(c:GetDescendants()) do
			if p:IsA("BasePart") and not p.CanQuery then
				p.CanQuery = true
				table.insert(queried, p)
			end
		end
	end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = cliffs
	local ledges = {}
	for _, m in ipairs(cliffs) do
		local cf, size = m:GetBoundingBox()
		local tall = size.Y > 85
		for _ = 1, if tall then 4 else 3 do
			local o = cf.Position + Vector3.new(rng:NextNumber(-0.35, 0.35) * size.X, size.Y / 2 + 10, rng:NextNumber(-0.35, 0.35) * size.Z)
			local hit = workspace:Raycast(o, Vector3.new(0, -size.Y - 20, 0), rp)
			if hit and hit.Normal.Y > 0.72 and hit.Position.Y > 25 then
				place(layer, if rng:NextNumber() < 0.6 then "SM_Pine_Snowy_Large" else "SM_Pine_Snowy_Medium", hit.Position - Vector3.new(0, 0.8, 0), rng:NextNumber() * TAU, if tall then rng:NextNumber(42, 64) else rng:NextNumber(26, 44), "LedgePine")
				if hit.Normal.Y > 0.88 then
					table.insert(ledges, hit.Position)
				end
			end
		end
	end
	-- three lookouts on high ledges, spread around the valley
	local used: { Vector3 } = {}
	for _, p in ipairs(ledges) do
		if #used >= 3 then
			break
		end
		local ok = p.Y > 45
		for _, u in ipairs(used) do
			if (u - p).Magnitude < 180 then
				ok = false
			end
		end
		if ok then
			table.insert(used, p)
			lookout(CFrame.lookAt(p - Vector3.new(0, 0.4, 0), Vector3.new(0, p.Y - 0.4, 0)))
		end
	end
	-- ice crystals set into the cliff faces, seen from the village
	for i = 1, 22 do
		local a = i / 22 * TAU + rng:NextNumber(-0.08, 0.08)
		local o = Vector3.new(math.cos(a) * 140, 7 + rng:NextNumber(10, 34), math.sin(a) * 140)
		local hit = workspace:Raycast(o, Vector3.new(math.cos(a), 0, math.sin(a)) * 160, rp)
		if hit then
			local up = (hit.Normal * 0.65 + Vector3.yAxis * 0.6).Unit
			local m = place(layer, "SM_Ice_Crystal", hit.Position - hit.Normal * 0.6, 0, rng:NextNumber(6, 12), "CliffCrystal")
			if m then
				local right = up:Cross(Vector3.zAxis)
				if right.Magnitude < 0.1 then
					right = Vector3.xAxis
				end
				m:PivotTo(CFrame.fromMatrix(hit.Position - hit.Normal * 0.6, right.Unit, up))
			end
		end
	end
	for _, p in ipairs(queried) do
		p.CanQuery = false
	end
	-- far peaks beyond the cliffs, outside every zone island and bridge
	local islands: { { Vector3 } } = {}
	local isl = workspace:FindFirstChild("Map") and (workspace :: any).Map:FindFirstChild("Islands")
	if isl then
		for _, i in ipairs(isl:GetChildren()) do
			if i.Name ~= "Island_Village" then
				local lo, hi = Vector3.one * 1e9, -Vector3.one * 1e9
				for _, q in ipairs(i:GetDescendants()) do
					if q:IsA("BasePart") then
						lo = lo:Min(q.Position - q.Size / 2)
						hi = hi:Max(q.Position + q.Size / 2)
					end
				end
				table.insert(islands, { lo, hi })
			end
		end
	end
	local PEAKS = { "ROCK_12_CliffLarge", "ROCK_15_IcyCliffFormation", "ROCK_11_CliffMedium", "ROCK_13_CliffCorner" }
	for _, rr in ipairs({ 340, 430 }) do
		for i = 0, 19 do
			local a = i / 20 * TAU + (if rr > 400 then 0.15 else 0) + rng:NextNumber(-0.05, 0.05)
			local p = Vector3.new(math.cos(a) * rr, 0, math.sin(a) * rr)
			local ok = not ((math.abs(p.X) < 110 and math.abs(p.Z) > 200) or (math.abs(p.Z) < 110 and math.abs(p.X) > 200))
			for _, b in ipairs(islands) do
				if p.X > b[1].X - 80 and p.X < b[2].X + 80 and p.Z > b[1].Z - 80 and p.Z < b[2].Z + 80 then
					ok = false
				end
			end
			if ok then
				place(layer, PEAKS[rng:NextInteger(1, #PEAKS)], Vector3.new(p.X, -12, p.Z), math.atan2(-p.X, -p.Z) + rng:NextNumber(-0.4, 0.4), rng:NextNumber(150, 250) * (rr / 380), "FarPeak")
			end
		end
	end
end

---------------------------------------------------------------------------
-- Light cleanup: one warm light per spot in the hub, none casting shadows
---------------------------------------------------------------------------
local function tuneLights(map: Instance): number
	local kept: { Vector3 } = {}
	for _, l in ipairs(map:GetDescendants()) do
		if not l:IsA("PointLight") then
			continue
		end
		local p = l.Parent
		if not p or not p:IsA("BasePart") then
			continue
		end
		local pos = p.Position
		if math.abs(pos.X) > 300 or math.abs(pos.Z) > 300 then
			continue
		end
		local dup = false
		for _, k in ipairs(kept) do
			if (k - pos).Magnitude < 7 then
				dup = true
				break
			end
		end
		if dup then
			l:Destroy()
			continue
		end
		table.insert(kept, pos)
		l.Shadows = false
		if not l:GetAttribute("KeepColour") then
			l.Color = WARM
			l.Brightness = math.clamp(l.Brightness * 1.3, 1, 1.6)
			l.Range = math.clamp(l.Range * 1.15, 12, 16)
		end
	end
	return #kept
end

function HubPolish.build(parent: Instance, kit: any)
	place = kit.place
	free = kit.free
	K = HubDetail.kit
	local village = parent:FindFirstChild("Village") :: Instance
	if not K or not village then
		return
	end
	while village:FindFirstChild("HubPolish") do
		(village:FindFirstChild("HubPolish") :: Instance):Destroy()
	end
	layer = Instance.new("Folder")
	layer.Name = "HubPolish"
	layer.Parent = village
	K.setLayer(layer)
	local rng = Random.new(1217)
	lighting()
	plaza(rng)
	task.wait()
	shops(village, rng)
	task.wait()
	gates(parent, rng)
	task.wait()
	valley(village, rng)
	task.wait()
	-- every older board in the hub: text that fills it and reads from a distance
	for _, holder in ipairs({ parent:FindFirstChild("ZoneSigns"), village }) do
		if holder then
			for _, c in ipairs(holder:GetChildren()) do
				if holder == village and c.Name:sub(1, 5) ~= "Sign_" then
					continue
				end
				for _, t in ipairs(c:GetDescendants()) do
					if t:IsA("TextLabel") then
						t.TextScaled = true
						t.TextStrokeTransparency = 0.45
					end
				end
			end
		end
	end
	layer:SetAttribute("Lights", tuneLights(parent))
end

return HubPolish
