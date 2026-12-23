-- The Glacier Golem, guardian of Golem's Hall. Faceted stone with tone bands,
-- translucent ice armour in four breakable sections, a glowing crystal heart.
--
-- Rig space: feet at y = 0, FRONT IS -Z. Built to GuardianService's pivots
-- (applyGolemRig): shoulders at (+-10.2, 19.6, 0), hips at (+-4.4, 8.5, 0),
-- waist at (0, 10.5, 0). LeftArm/LeftLeg are on -X. Symmetric in X so Forge's
-- recentring leaves every pivot where the animator expects it.
--
-- Tags (read by GuardianService.collectRig):
--   group  Torso | Head | LeftArm | RightArm | LeftLeg | RightLeg | MagicCore | Dormant
--   armor  1 left arm, 2 right arm, 3 chest, 4 crown and back crystals
--   core   glow parts recoloured gold while the golem is Exposed
--   eye    lit while awake
local rgb = Color3.fromRGB

local R = {
	id = "GlacierGolem",
	version = 1,
	palette = {
		stone = rgb(108, 116, 176),
		stoneDark = rgb(72, 76, 128),
		ice = rgb(172, 230, 255),
		crystal = rgb(118, 236, 255),
		core = rgb(150, 255, 250),
		rune = rgb(110, 232, 255),
		eye = rgb(104, 244, 255),
		rock = rgb(94, 100, 144),
		snow = rgb(234, 242, 255),
	},
}

local P = {}
local function add(spec)
	table.insert(P, spec)
end

-- Legs: stubby and planted, hips at y 8.5.
for _, s in ipairs({ { -1, "LeftLeg" }, { 1, "RightLeg" } }) do
	local x, g = s[1], s[2]
	add({ size = Vector3.new(4.6, 5.4, 4.8), at = Vector3.new(4.6 * x, 6.0, 0.4), bevel = 1.0, paint = "Body", color = "stone", group = g })
	add({ size = Vector3.new(5.6, 3.0, 6.8), at = Vector3.new(4.8 * x, 1.5, -0.6), bevel = 0.9, paint = "Accent", color = "stoneDark", group = g })
end

-- Torso: pelvis, a broad faceted chest, heavy shoulder humps.
add({ size = Vector3.new(9.8, 3.8, 6.8), at = Vector3.new(0, 10.3, 0.4), bevel = 1.1, paint = "Accent", color = "stoneDark", group = "Torso" })
add({ size = Vector3.new(15.4, 9.8, 9.2), at = Vector3.new(0, 16.6, 0.6), bevel = 2.4, paint = "Body", color = "stone", group = "Torso" })
for _, x in ipairs({ -1, 1 }) do
	add({ size = Vector3.new(6.0, 5.2, 6.8), at = Vector3.new(8.7 * x, 20.4, 0.4), bevel = 1.5, paint = "Body", color = "stone", group = "Torso" })
	-- glowing chest runes, gold when exposed
	add({ size = Vector3.new(0.35, 3.4, 0.3), at = Vector3.new(6.4 * x, 16.4, -4.0), bevel = 0.05, paint = "Glow", color = "rune", material = "Neon", group = "Torso", core = true })
end
-- chest armour (section 3): two ice plates leaving the heart peeking through, and an ice belt
for _, x in ipairs({ -1, 1 }) do
	add({ size = Vector3.new(5.2, 7.2, 1.3), at = Vector3.new(3.3 * x, 16.8, -4.6), rot = Vector3.new(0, 10 * x, 0), bevel = 0.6,
		paint = "Accent", color = "ice", material = "Glass", group = "Torso", armor = 3 })
end
add({ size = Vector3.new(10.6, 1.8, 7.6), at = Vector3.new(0, 11.9, 0.4), bevel = 0.6, paint = "Accent", color = "ice", material = "Ice", group = "Torso", armor = 3 })
-- back crystals (section 4)
add({ size = Vector3.new(2.8, 8, 2.8), at = Vector3.new(0, 24.6, 4.6), rot = Vector3.new(-22, 0, 0), hex = true, hexTip = 1.6,
	paint = "Crystal", color = "crystal", material = "Glass", group = "Torso", armor = 4 })
for _, x in ipairs({ -1, 1 }) do
	add({ size = Vector3.new(2.2, 6.2, 2.2), at = Vector3.new(3.0 * x, 23.6, 4.2), rot = Vector3.new(-26, 0, -14 * x), hex = true, hexTip = 1.3,
		paint = "Crystal", color = "crystal", material = "Glass", group = "Torso", armor = 4 })
end

-- The heart (MagicCore spins about its own Z, around the waist pivot).
add({ size = Vector3.new(2.6, 3.4, 2.6), at = Vector3.new(0, 16.6, -4.9), rot = Vector3.new(90, 0, 0), hex = true,
	paint = "Glow", color = "core", material = "Neon", group = "MagicCore", core = true })
add({ size = Vector3.new(5.6, 0.32, 0.32), at = Vector3.new(0, 16.6, -5.3), rot = Vector3.new(0, 0, 45), bevel = 0.05,
	paint = "Glow", color = "crystal", material = "Neon", group = "MagicCore", core = true })
add({ size = Vector3.new(5.6, 0.32, 0.32), at = Vector3.new(0, 16.6, -5.3), rot = Vector3.new(0, 0, -45), bevel = 0.05,
	paint = "Glow", color = "crystal", material = "Neon", group = "MagicCore", core = true })

-- Head: small, sunk between the shoulders, brow ridge and glowing slit eyes.
add({ size = Vector3.new(6.8, 5.6, 6.2), at = Vector3.new(0, 24.4, -0.4), bevel = 1.4, paint = "Body", color = "stone", group = "Head" })
add({ size = Vector3.new(7.4, 1.5, 2.2), at = Vector3.new(0, 25.9, -3.3), bevel = 0.5, paint = "Accent", color = "stoneDark", group = "Head" })
add({ size = Vector3.new(5.2, 1.9, 4.4), at = Vector3.new(0, 22.2, -1.6), bevel = 0.6, paint = "Accent", color = "stoneDark", group = "Head" })
for _, x in ipairs({ -1, 1 }) do
	add({ size = Vector3.new(1.7, 0.95, 0.4), at = Vector3.new(1.65 * x, 24.8, -3.6), bevel = 0.15, paint = "Eye", color = "eye", material = "Neon", group = "Head", eye = true })
	-- ice crown horns (section 4)
	add({ size = Vector3.new(1.5, 4.4, 1.5), at = Vector3.new(2.7 * x, 28.4, 0), rot = Vector3.new(-8, 0, -22 * x), hex = true, hexTip = 1.0,
		paint = "Crystal", color = "crystal", material = "Glass", group = "Head", armor = 4 })
end
add({ size = Vector3.new(1.9, 5.2, 1.9), at = Vector3.new(0, 29.0, 0.9), rot = Vector3.new(-16, 0, 0), hex = true, hexTip = 1.2,
	paint = "Crystal", color = "crystal", material = "Glass", group = "Head", armor = 4 })

-- Arms: long and heavy, knuckles near the floor. Shoulder pivot (+-10.2, 19.6).
for _, s in ipairs({ { -1, "LeftArm", 1 }, { 1, "RightArm", 2 } }) do
	local x, g, a = s[1], s[2], s[3]
	add({ size = Vector3.new(4.8, 7.6, 5.0), at = Vector3.new(11.6 * x, 16.2, 0.2), bevel = 1.1, paint = "Body", color = "stone", group = g })
	add({ size = Vector3.new(6.2, 6.6, 6.4), at = Vector3.new(12.2 * x, 9.6, -0.4), bevel = 1.4, paint = "Body", color = "stone", group = g })
	add({ size = Vector3.new(7.0, 4.8, 7.0), at = Vector3.new(12.4 * x, 4.6, -0.8), bevel = 1.5, paint = "Accent", color = "stoneDark", group = g })
	add({ size = Vector3.new(0.4, 3.6, 0.3), at = Vector3.new(12.2 * x, 9.6, -3.65), bevel = 0.05, paint = "Glow", color = "rune", material = "Neon", group = g, core = true })
	-- arm armour (section 1 left, 2 right): pauldron, spikes, gauntlet, knuckle claws
	add({ size = Vector3.new(6.8, 2.6, 7.2), at = Vector3.new(11.2 * x, 21.6, 0.2), rot = Vector3.new(0, 0, -14 * x), bevel = 0.8,
		paint = "Accent", color = "ice", material = "Glass", group = g, armor = a })
	add({ size = Vector3.new(1.5, 4.6, 1.5), at = Vector3.new(12.8 * x, 24.0, 1.0), rot = Vector3.new(-10, 0, -26 * x), hex = true, hexTip = 1.0,
		paint = "Crystal", color = "crystal", material = "Glass", group = g, armor = a })
	add({ size = Vector3.new(1.1, 3.2, 1.1), at = Vector3.new(10.6 * x, 23.6, 2.6), rot = Vector3.new(-24, 0, -12 * x), hex = true, hexTip = 0.7,
		paint = "Crystal", color = "crystal", material = "Glass", group = g, armor = a })
	add({ size = Vector3.new(7.0, 3.4, 7.2), at = Vector3.new(12.2 * x, 10.6, -0.4), bevel = 0.8,
		paint = "Accent", color = "ice", material = "Glass", group = g, armor = a })
	for k = -1, 1 do
		add({ size = Vector3.new(1.1, 2.4, 1.1), at = Vector3.new(12.4 * x + 1.9 * k, 3.4, -4.4), rot = Vector3.new(-70, 0, 0), hex = true, hexTip = 0.7,
			paint = "Crystal", color = "ice", material = "Ice", group = g, armor = a })
	end
end

-- Dormant: a frozen boulder mound the sleeping golem hides under.
local rocks = {
	{ Vector3.new(9.6, 7.4, 8.4), Vector3.new(-6.0, 5.6, -1.6), Vector3.new(0, 20, 8) },
	{ Vector3.new(10.4, 8.2, 9.0), Vector3.new(5.6, 6.0, -1.0), Vector3.new(0, -15, -6) },
	{ Vector3.new(8.4, 6.4, 7.4), Vector3.new(0, 11.2, -2.6), Vector3.new(10, 5, 0) },
	{ Vector3.new(6.4, 5.2, 6.2), Vector3.new(-9.4, 3.6, 2.2), Vector3.new(0, 35, 0) },
	{ Vector3.new(6.4, 5.2, 6.2), Vector3.new(9.4, 3.6, 2.2), Vector3.new(0, -35, 0) },
}
for _, r in ipairs(rocks) do
	add({ size = r[1], at = r[2], rot = r[3], bevel = math.min(r[1].X, r[1].Y, r[1].Z) * 0.22,
		paint = "Body", color = "rock", group = "Dormant",
		regions = { { n = Vector3.new(0, 1, 0), d = r[1].Y * 0.28, paint = "Marking", color = "snow" } } })
end

R.pieces = P

return R
