--!strict
-- EggBuilder
-- The egg every animal hatches from. Built from parts like everything else:
-- an ellipsoid shell, raised spots, and hidden crack lines the hatch reveals.
--
-- The server puts a plain egg inside each ice block; the client builds its
-- own copy for the hatch and repaints it up the rarity ladder. The look of an
-- egg is a function of a rarity and nothing else, so the egg a player ends
-- on is always the honest rarity of what is inside.

local EggBuilder = {}

local ASPECT = 1.3 -- height / width

export type Look = {
	shell: Color3,
	spots: Color3,
	spotsNeon: boolean,
	glow: number,      -- PointLight brightness, 0 for none
	material: Enum.Material,
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- One look per rarity. Each step up is more saturated, then glossier, then
-- glowing, so the ladder reads even without colour.
EggBuilder.LOOKS = {
	Plain     = { shell = rgb(246, 238, 222), spots = rgb(214, 196, 170), spotsNeon = false, glow = 0,   material = Enum.Material.SmoothPlastic },
	Common    = { shell = rgb(240, 242, 248), spots = rgb(184, 192, 214), spotsNeon = false, glow = 0,   material = Enum.Material.SmoothPlastic },
	Uncommon  = { shell = rgb(170, 232, 180), spots = rgb( 72, 178, 104), spotsNeon = false, glow = 0,   material = Enum.Material.SmoothPlastic },
	Rare      = { shell = rgb(150, 200, 255), spots = rgb( 50, 120, 230), spotsNeon = false, glow = 1,   material = Enum.Material.Glass },
	Epic      = { shell = rgb(200, 160, 255), spots = rgb(150,  80, 240), spotsNeon = true,  glow = 2,   material = Enum.Material.Glass },
	Legendary = { shell = rgb(255, 214, 110), spots = rgb(255, 150,  30), spotsNeon = true,  glow = 3.5, material = Enum.Material.Glass },
	Mythical  = { shell = rgb(255, 160, 200), spots = rgb(255,  60, 140), spotsNeon = true,  glow = 5,   material = Enum.Material.Glass },
} :: { [string]: Look }

EggBuilder.LADDER = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical" }

local function part(model: Model, name: string, size: Vector3, cf: CFrame, sphere: Vector3?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = cf
	if sphere then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Scale = sphere
		mesh.Parent = p
	end
	p.Parent = model
	return p
end

-- An egg `height` studs tall, centred on `at` (upright).
function EggBuilder.build(height: number, at: CFrame?): Model
	local model = Instance.new("Model")
	model.Name = "Egg"
	local origin = at or CFrame.new()
	local width = height / ASPECT

	local shell = part(model, "Shell", Vector3.new(width, width, width), origin, Vector3.new(1, ASPECT, 1))
	model.PrimaryPart = shell

	-- Spots on the surface of the ellipsoid, a fixed pattern so every egg of
	-- a rarity is recognisably the same egg.
	local spots = {
		{ 0.6, 0.3 }, { 2.2, 0.55 }, { 3.9, 0.2 }, { 5.2, 0.6 },
		{ 1.3, -0.25 }, { 3.0, -0.4 }, { 4.6, -0.15 }, { 0.2, 0.85 },
	}
	for i, s in ipairs(spots) do
		local theta, lat = s[1], s[2]
		local r = width / 2
		local pos = Vector3.new(math.cos(theta) * math.cos(lat) * r, math.sin(lat) * r * ASPECT, math.sin(theta) * math.cos(lat) * r) * 0.93
		local d = width * (if i % 3 == 0 then 0.26 else 0.19)
		part(model, "Spot", Vector3.new(d, d, d), origin * CFrame.lookAt(pos, pos * 2), Vector3.new(1, 1, 0.35))
	end

	-- Crack lines: a zig-zag belt round the middle, hidden until the hatch.
	local cracks = Instance.new("Folder")
	cracks.Name = "Cracks"
	cracks.Parent = model
	local segments = 10
	for i = 1, segments do
		local a0 = (i - 1) / segments * math.pi * 2
		local a1 = i / segments * math.pi * 2
		local y0 = (if i % 2 == 0 then 0.12 else -0.1) * height
		local y1 = (if i % 2 == 0 then -0.1 else 0.12) * height
		local r = width / 2 * 1.01
		local p0 = Vector3.new(math.cos(a0) * r, y0, math.sin(a0) * r)
		local p1 = Vector3.new(math.cos(a1) * r, y1, math.sin(a1) * r)
		local crack = part(model, `Crack{i}`, Vector3.new(width * 0.05, width * 0.05, (p1 - p0).Magnitude), origin * CFrame.lookAt((p0 + p1) / 2, p1))
		crack.Material = Enum.Material.Neon
		crack.Transparency = 1
		crack.Parent = cracks
	end

	local light = Instance.new("PointLight")
	light.Name = "Glow"
	light.Range = height * 3
	light.Brightness = 0
	light.Shadows = false
	light.Parent = shell

	EggBuilder.paint(model, "Plain")
	return model
end

-- Repaint an egg to a rarity's look (or "Plain").
function EggBuilder.paint(model: Model, lookName: string)
	local look = EggBuilder.LOOKS[lookName] or EggBuilder.LOOKS.Plain
	for _, child in ipairs(model:GetChildren()) do
		if child:IsA("BasePart") then
			if child.Name == "Shell" then
				child.Color = look.shell
				child.Material = look.material
				child.Reflectance = if look.material == Enum.Material.Glass then 0.15 else 0
			elseif child.Name == "Spot" then
				child.Color = look.spots
				child.Material = if look.spotsNeon then Enum.Material.Neon else Enum.Material.SmoothPlastic
			end
		end
	end
	local cracks = model:FindFirstChild("Cracks")
	if cracks then
		for _, c in ipairs(cracks:GetChildren()) do
			if c:IsA("BasePart") then
				c.Color = look.spots:Lerp(Color3.new(1, 1, 1), 0.5)
			end
		end
	end
	local shell = model.PrimaryPart
	local light = shell and shell:FindFirstChild("Glow") :: PointLight?
	if light then
		light.Color = look.spots
		light.Brightness = look.glow
	end
end

-- Show the first `n` crack segments (0 hides them all).
function EggBuilder.crack(model: Model, n: number)
	local cracks = model:FindFirstChild("Cracks")
	if not cracks then
		return
	end
	for _, c in ipairs(cracks:GetChildren()) do
		if c:IsA("BasePart") then
			local index = tonumber(c.Name:match("%d+")) or 0
			c.Transparency = if index <= n then 0 else 1
		end
	end
end

return EggBuilder
