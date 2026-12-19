-- Portable Heater: a lavender space-heater box with glowing coils behind a
-- grille, a carry bar and a pistol grip. Studs; forward +Z, up +Y.
local rgb = Color3.fromRGB

local R = {
	id = "PortableHeater",
	version = 1,
	palette = {
		body = rgb(186, 176, 226),
		dark = rgb(72, 60, 96),
		accent = rgb(255, 150, 70),
		glow = rgb(255, 120, 50),
		markGrip = rgb(255, 0, 255),
		markMuzzle = rgb(255, 0, 255),
	},
}

R.pieces = {
	-- body box
	{ size = Vector3.new(1.3, 1.1, 1.1), at = Vector3.new(0, 1.05, 0.4), bevel = 0.24, paint = "Body", color = "body" },
	-- grille frame and three hot coils
	{ size = Vector3.new(1.12, 0.92, 0.1), at = Vector3.new(0, 1.05, 0.97), bevel = 0.14, paint = "Accent", color = "dark" },
	{ size = Vector3.new(0.86, 0.1, 0.06), at = Vector3.new(0, 0.8, 1.04), bevel = 0.03, paint = "Glow", color = "glow", material = "Neon" },
	{ size = Vector3.new(0.86, 0.1, 0.06), at = Vector3.new(0, 1.05, 1.04), bevel = 0.03, paint = "Glow", color = "glow", material = "Neon" },
	{ size = Vector3.new(0.86, 0.1, 0.06), at = Vector3.new(0, 1.3, 1.04), bevel = 0.03, paint = "Glow", color = "glow", material = "Neon" },
	-- carry bar on two posts
	{ size = Vector3.new(0.92, 0.15, 0.2), at = Vector3.new(0, 1.78, 0.4), bevel = 0.05, paint = "Accent", color = "dark" },
	{ size = Vector3.new(0.15, 0.3, 0.15), at = Vector3.new(0.38, 1.62, 0.4), bevel = 0.04, paint = "Accent", color = "dark", mirror = true },
	-- orange dial on the side
	{ size = Vector3.new(0.08, 0.32, 0.32), at = Vector3.new(0.68, 1.15, 0.2), bevel = 0.08, paint = "Feature", color = "accent" },
	-- feet
	{ size = Vector3.new(0.3, 0.12, 0.3), at = Vector3.new(0.45, 0.46, 0.75), bevel = 0.04, paint = "Accent", color = "dark", mirror = true },
	-- pistol grip
	{ size = Vector3.new(0.48, 1.0, 0.52), at = Vector3.new(0, 0.12, 0.1), rot = Vector3.new(-12, 0, 0), bevel = 0.14, paint = "Accent", color = "dark" },
	-- markers
	{ size = Vector3.new(0.1, 0.1, 0.1), at = Vector3.new(0, 0.12, 0.1), bevel = 0, paint = "Marker", color = "markGrip", bands = "flat" },
	{ size = Vector3.new(0.1, 0.1, 0.1), at = Vector3.new(0, 1.05, 1.1), bevel = 0, paint = "Marker", color = "markMuzzle", bands = "flat" },
}

return R
