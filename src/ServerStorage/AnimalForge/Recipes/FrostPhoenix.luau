-- Frost Phoenix (Glacier Caves, Celestial). Target: Enchanted Creatures sheet,
-- top centre. Design units; feet at y = 0, facing +Z. Forge scales to `height`.
local Kit = require(script.Parent.Parent.Kit)
local rgb = Color3.fromRGB
local rad = math.rad

local R = {
	id = "FrostPhoenix",
	version = 3,
	height = 4.8,
	palette = {
		white = rgb(236, 234, 254),
		lavender = rgb(204, 200, 242),
		wingBlue = rgb(147, 172, 242),
		cyan = rgb(160, 232, 252),
		beak = rgb(170, 166, 228),
		feet = rgb(124, 124, 208),
		eye = rgb(30, 28, 46),
		shine = rgb(255, 255, 255),
	},
}

local pieces = {
	-- chunky body: white chest over a soft lavender belly
	{ size = Vector3.new(3.6, 3.4, 3.0), at = Vector3.new(0, 3.7, 0), bevel = 1.0, taper = { x = 0.85, z = 0.9 },
		paint = "Body", color = "white", split = { y = -0.9, paint = "Belly", color = "lavender" } },
	-- chest ruff: two V plates of white feathers
	{ size = Vector3.new(2.6, 1.8, 0.5), at = Vector3.new(0, 4.1, 1.45), bevel = 0.2, vtip = { len = 1.0 },
		paint = "Body", color = "white" },
	{ size = Vector3.new(2.0, 1.2, 0.4), at = Vector3.new(0, 3.05, 1.45), bevel = 0.15, vtip = { len = 0.7 },
		paint = "Body", color = "white" },
	-- short feathered thighs tucked under the body, shanks and toes
	{ size = Vector3.new(1.4, 1.2, 1.5), at = Vector3.new(0.85, 1.85, 0.1), bevel = 0.4,
		paint = "Belly", color = "lavender", mirror = true },
	{ size = Vector3.new(0.6, 0.9, 0.6), at = Vector3.new(0.85, 0.75, 0.2), bevel = 0.15,
		paint = "Feature", color = "feet", bands = "tone", mirror = true },
	{ size = Vector3.new(0.42, 0.36, 1.3), at = Vector3.new(0.85, 0.18, 0.7), bevel = 0.1,
		paint = "Feature", color = "feet", bands = "flat", mirror = true },
	{ size = Vector3.new(0.38, 0.34, 1.0), at = Vector3.new(1.3, 0.17, 0.5), rot = Vector3.new(0, 35, 0), bevel = 0.1,
		paint = "Feature", color = "feet", bands = "flat", mirror = true },
	{ size = Vector3.new(0.38, 0.34, 1.0), at = Vector3.new(0.4, 0.17, 0.5), rot = Vector3.new(0, -35, 0), bevel = 0.1,
		paint = "Feature", color = "feet", bands = "flat", mirror = true },
	-- big head and beak
	{ size = Vector3.new(3.4, 2.9, 3.0), at = Vector3.new(0, 6.7, 0.5), bevel = 0.85, paint = "Body", color = "white" },
	{ size = Vector3.new(1.1, 1.0, 1.5), at = Vector3.new(0, 6.25, 2.45), rot = Vector3.new(22, 0, 0), bevel = 0.2,
		tip = { len = 0.7, axis = "Z" }, paint = "Feature", color = "beak", bands = "tone" },
	-- eyes
	{ size = Vector3.new(0.9, 1.15, 0.14), at = Vector3.new(0.95, 7.0, 2.02), bevel = 0.13,
		paint = "Eye", color = "eye", mirror = true },
	{ size = Vector3.new(0.32, 0.32, 0.07), at = Vector3.new(1.1, 7.27, 2.1), bevel = 0.02,
		paint = "Feature", color = "shine", mirror = true },
}

local function add(spec)
	table.insert(pieces, spec)
end

local FEATHER = { "lavender", "wingBlue", "cyan" }

-- crest: ice blades sweeping up and back from the crown
for i, a in ipairs({ -28, -12, 6 }) do
	for _, side in ipairs({ -1, 1 }) do
		local base = CFrame.new(side * 0.45, 7.95, 0.4 - i * 0.25)
			* CFrame.Angles(rad(-35 - i * 8), 0, rad(side * (a + 18)))
		add(Kit.blade(base, 2.1 + i * 0.25, 0.75, 0.3, {
			paint = "Crystal", color = "cyan", stripes = { axis = "Y", count = 2, colors = { "white", "cyan" } } }))
	end
end

-- wings: a broad fan of primaries (lavender root, blue, cyan tips) with
-- white coverts layered over the roots
local primaries = { { 12, 6.0 }, { 27, 7.2 }, { 42, 7.6 }, { 57, 7.0 }, { 72, 5.8 } }
for i, p in ipairs(primaries) do
	local theta, len = p[1], p[2]
	local base = CFrame.new(1.7, 4.8, -0.5 - i * 0.06) * CFrame.Angles(rad(-18), 0, rad(-theta))
	add(Kit.blade(base * CFrame.new(0, 0.8, 0), len, 1.9, 0.4, {
		tip = { len = len * 0.22 }, taper = { x = 0.75 }, paint = "Crystal", color = "wingBlue", mirror = true, stripes = { axis = "Y", count = 3, colors = FEATHER } }))
end
for i, theta in ipairs({ 20, 38, 58 }) do
	local base = CFrame.new(1.7, 4.8, -0.1) * CFrame.Angles(rad(-18), 0, rad(-theta))
	add(Kit.blade(base * CFrame.new(0, 0.5, 0), 3.2 + i * 0.2, 1.8, 0.46, {
		tip = { len = 0.7 }, paint = "Body", color = "white", mirror = true }))
end

-- tail: a long fan streaming back and down
for _, yaw in ipairs({ -24, -12, 0, 12, 24 }) do
	local base = CFrame.new(0, 2.9, -1.2) * CFrame.Angles(0, rad(yaw), 0) * CFrame.Angles(rad(-112 + math.abs(yaw) * 0.3), 0, 0)
	add(Kit.blade(base, 4.6 - math.abs(yaw) * 0.03, 1.1, 0.3, {
		paint = "Crystal", color = "wingBlue", stripes = { axis = "Y", count = 3, colors = FEATHER } }))
end

R.pieces = pieces
return R
