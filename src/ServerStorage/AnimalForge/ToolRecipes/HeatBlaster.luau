-- Heat Blaster: sci-fi. Void-violet body with fins, neon side strips, a
-- hex muzzle ring and a glowing energy cell on top. Studs; +Z forward.
local rgb = Color3.fromRGB

local R = {
	id = "HeatBlaster",
	version = 1,
	palette = {
		void = rgb(84, 62, 130),
		violet = rgb(160, 120, 230),
		dark = rgb(44, 36, 64),
		glow = rgb(255, 120, 90),
		cell = rgb(120, 230, 255),
		markGrip = rgb(255, 0, 255),
		markMuzzle = rgb(255, 0, 255),
	},
}

R.pieces = {
	-- body, narrowing toward the front
	{ size = Vector3.new(0.82, 0.9, 1.7), at = Vector3.new(0, 1.05, 0.25), bevel = 0.24, paint = "Body", color = "void" },
	-- top fin and side fins
	{ size = Vector3.new(0.12, 0.5, 1.0), at = Vector3.new(0, 1.66, -0.1), bevel = 0.04, tip = { len = 0.3, axis = "Y" }, paint = "Accent", color = "violet" },
	{ size = Vector3.new(0.5, 0.1, 0.8), at = Vector3.new(0.6, 1.1, -0.25), rot = Vector3.new(0, 0, -20), bevel = 0.04, paint = "Accent", color = "violet", mirror = true },
	-- neon strips along the flanks
	{ size = Vector3.new(0.05, 0.12, 1.4), at = Vector3.new(0.42, 1.15, 0.3), bevel = 0.02, paint = "Glow", color = "glow", material = "Neon", mirror = true },
	-- barrel, hex muzzle ring, glowing core
	{ size = Vector3.new(0.55, 0.55, 0.9), at = Vector3.new(0, 1.05, 1.45), bevel = 0.14, paint = "Accent", color = "dark" },
	{ size = Vector3.new(0.78, 0.2, 0.78), at = Vector3.new(0, 1.05, 1.95), rot = Vector3.new(90, 0, 0), hex = true, paint = "Accent", color = "violet" },
	{ size = Vector3.new(0.4, 0.4, 0.05), at = Vector3.new(0, 1.05, 2.06), bevel = 0.08, paint = "Glow", color = "glow", material = "Neon" },
	-- energy cell on top
	{ size = Vector3.new(0.34, 0.7, 0.34), at = Vector3.new(0, 1.62, 0.75), rot = Vector3.new(90, 0, 0), hex = true, paint = "Glow", color = "cell", material = "Neon" },
	-- grip
	{ size = Vector3.new(0.5, 1.1, 0.6), at = Vector3.new(0, 0.25, -0.15), rot = Vector3.new(-18, 0, 0), bevel = 0.15, paint = "Accent", color = "dark" },
	-- markers
	{ size = Vector3.new(0.1, 0.1, 0.1), at = Vector3.new(0, 0.25, -0.15), bevel = 0, paint = "Marker", color = "markGrip", bands = "flat" },
	{ size = Vector3.new(0.1, 0.1, 0.1), at = Vector3.new(0, 1.05, 2.12), bevel = 0, paint = "Marker", color = "markMuzzle", bands = "flat" },
}

return R
