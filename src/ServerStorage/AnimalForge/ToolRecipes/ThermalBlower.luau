-- Thermal Blower: a leaf-blower shape. Pine-green fan housing with hex
-- intakes, a long banded copper tube and a flat hot mouth. Studs; +Z forward.
local rgb = Color3.fromRGB

local R = {
	id = "ThermalBlower",
	version = 1,
	palette = {
		green = rgb(74, 150, 118),
		copper = rgb(222, 140, 84),
		dark = rgb(58, 50, 72),
		glow = rgb(255, 150, 60),
		markGrip = rgb(255, 0, 255),
		markMuzzle = rgb(255, 0, 255),
	},
}

R.pieces = {
	-- fan housing
	{ size = Vector3.new(1.3, 1.3, 1.0), at = Vector3.new(0, 1.1, -0.3), bevel = 0.3, paint = "Body", color = "green" },
	-- hex intakes on both sides (prism turned to lie along X)
	{ size = Vector3.new(0.9, 0.12, 0.9), at = Vector3.new(0.68, 1.1, -0.3), rot = Vector3.new(0, 0, 90), hex = true,
		paint = "Accent", color = "dark", mirror = true },
	{ size = Vector3.new(0.5, 0.06, 0.5), at = Vector3.new(0.75, 1.1, -0.3), rot = Vector3.new(0, 0, 90), hex = true,
		paint = "Feature", color = "copper", mirror = true },
	-- banded copper tube
	{ size = Vector3.new(0.5, 0.5, 1.8), at = Vector3.new(0, 1.0, 1.15), bevel = 0.12, paint = "Accent", color = "copper",
		stripes = { axis = "Z", count = 5, colors = { "copper", "dark" } } },
	-- flat mouth and glow
	{ size = Vector3.new(0.74, 0.36, 0.26), at = Vector3.new(0, 1.0, 2.1), bevel = 0.1, paint = "Accent", color = "dark" },
	{ size = Vector3.new(0.56, 0.2, 0.05), at = Vector3.new(0, 1.0, 2.24), bevel = 0.04, paint = "Glow", color = "glow", material = "Neon" },
	-- carry loop on top, grip below
	{ size = Vector3.new(0.28, 0.24, 0.9), at = Vector3.new(0, 1.9, -0.3), bevel = 0.08, paint = "Accent", color = "dark" },
	{ size = Vector3.new(0.5, 1.0, 0.55), at = Vector3.new(0, 0.25, 0.15), rot = Vector3.new(-12, 0, 0), bevel = 0.15, paint = "Accent", color = "dark" },
	-- markers
	{ size = Vector3.new(0.1, 0.1, 0.1), at = Vector3.new(0, 0.25, 0.15), bevel = 0, paint = "Marker", color = "markGrip", bands = "flat" },
	{ size = Vector3.new(0.1, 0.1, 0.1), at = Vector3.new(0, 1.0, 2.29), bevel = 0, paint = "Marker", color = "markMuzzle", bands = "flat" },
}

return R
