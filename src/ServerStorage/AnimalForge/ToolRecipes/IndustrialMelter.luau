-- Industrial Melter: the top tool. Heavy gold body, a glowing fuel tank on
-- top, hazard band, twin barrels and exhaust vents. Studs; +Z forward.
local rgb = Color3.fromRGB

local R = {
	id = "IndustrialMelter",
	version = 1,
	palette = {
		gold = rgb(244, 194, 88),
		dark = rgb(58, 48, 74),
		metal = rgb(206, 206, 228),
		yellow = rgb(255, 214, 70),
		glow = rgb(255, 130, 50),
		markGrip = rgb(255, 0, 255),
		markMuzzle = rgb(255, 0, 255),
	},
}

R.pieces = {
	-- body
	{ size = Vector3.new(1.0, 1.0, 2.0), at = Vector3.new(0, 1.1, 0.2), bevel = 0.26, paint = "Body", color = "gold" },
	-- hazard band
	{ size = Vector3.new(1.06, 1.06, 0.3), at = Vector3.new(0, 1.1, 0.95), bevel = 0.26, paint = "Marking", color = "dark",
		stripes = { axis = "Y", count = 5, colors = { "dark", "yellow" } } },
	-- glowing fuel tank with dark end caps
	{ size = Vector3.new(0.4, 1.1, 0.4), at = Vector3.new(0, 1.74, -0.1), rot = Vector3.new(90, 0, 0), hex = true, paint = "Glow", color = "glow", material = "Neon" },
	{ size = Vector3.new(0.5, 0.12, 0.5), at = Vector3.new(0, 1.74, 0.48), rot = Vector3.new(90, 0, 0), hex = true, paint = "Accent", color = "dark" },
	{ size = Vector3.new(0.5, 0.12, 0.5), at = Vector3.new(0, 1.74, -0.68), rot = Vector3.new(90, 0, 0), hex = true, paint = "Accent", color = "dark" },
	-- a saddle strap holding the tank down
	{ size = Vector3.new(0.6, 0.12, 0.16), at = Vector3.new(0, 1.62, -0.1), bevel = 0.04, paint = "Accent", color = "dark" },
	-- twin barrels, muzzle plate, two hot mouths
	{ size = Vector3.new(0.34, 0.34, 1.0), at = Vector3.new(0.22, 1.1, 1.6), bevel = 0.08, paint = "Accent", color = "metal", mirror = true },
	{ size = Vector3.new(0.96, 0.56, 0.16), at = Vector3.new(0, 1.1, 2.12), bevel = 0.12, paint = "Accent", color = "dark" },
	{ size = Vector3.new(0.24, 0.24, 0.05), at = Vector3.new(0.22, 1.1, 2.22), bevel = 0.05, paint = "Glow", color = "glow", material = "Neon", mirror = true },
	-- exhaust vents at the back
	{ size = Vector3.new(0.26, 0.5, 0.3), at = Vector3.new(0.38, 1.1, -0.92), bevel = 0.08, paint = "Accent", color = "dark", mirror = true },
	-- rear grip and front grip
	{ size = Vector3.new(0.55, 1.15, 0.6), at = Vector3.new(0, 0.25, -0.1), rot = Vector3.new(-18, 0, 0), bevel = 0.15, paint = "Accent", color = "dark" },
	{ size = Vector3.new(0.38, 0.75, 0.38), at = Vector3.new(0, 0.42, 0.95), rot = Vector3.new(10, 0, 0), bevel = 0.1, paint = "Accent", color = "dark" },
	-- markers
	{ size = Vector3.new(0.1, 0.1, 0.1), at = Vector3.new(0, 0.25, -0.1), bevel = 0, paint = "Marker", color = "markGrip", bands = "flat" },
	{ size = Vector3.new(0.1, 0.1, 0.1), at = Vector3.new(0, 1.1, 2.28), bevel = 0, paint = "Marker", color = "markMuzzle", bands = "flat" },
}

return R
