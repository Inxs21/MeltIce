-- Hair Dryer (starter melter). Faceted like the animals: bevelled blocks,
-- tone bands, no spheres. Studs; forward is +Z, up is +Y, no scaling.
-- markGrip / markMuzzle are build markers, turned into attachments and removed.
local rgb = Color3.fromRGB

local R = {
	id = "HairDryer",
	version = 1,
	palette = {
		shell = rgb(244, 168, 196),
		cream = rgb(250, 238, 226),
		plum = rgb(110, 74, 120),
		mint = rgb(140, 230, 200),
		glow = rgb(255, 170, 80),
		markGrip = rgb(255, 0, 255),
		markMuzzle = rgb(255, 0, 255),
	},
}

R.pieces = {
	-- barrel
	{ size = Vector3.new(0.86, 0.86, 1.9), at = Vector3.new(0, 0.95, 0.35), bevel = 0.24, paint = "Body", color = "shell" },
	-- cream rear cap and plum vent grille
	{ size = Vector3.new(0.96, 0.96, 0.34), at = Vector3.new(0, 0.95, -0.7), bevel = 0.22, paint = "Accent", color = "cream" },
	{ size = Vector3.new(0.62, 0.62, 0.06), at = Vector3.new(0, 0.95, -0.88), bevel = 0.12, paint = "Feature", color = "plum" },
	-- tapered nozzle (local Y turned to point forward) and its hot mouth
	{ size = Vector3.new(0.78, 0.5, 0.78), at = Vector3.new(0, 0.95, 1.52), rot = Vector3.new(90, 0, 0),
		taper = { x = 0.82, z = 0.62 }, bevel = 0.08, paint = "Accent", color = "plum" },
	{ size = Vector3.new(0.5, 0.3, 0.05), at = Vector3.new(0, 0.95, 1.79), bevel = 0.06, paint = "Glow", color = "glow", material = "Neon" },
	-- cream stripe along the top
	{ size = Vector3.new(0.3, 0.06, 1.3), at = Vector3.new(0, 1.39, 0.35), bevel = 0.02, paint = "Feature", color = "cream" },
	-- handle, raked back, with a cream grip band and a mint button
	{ size = Vector3.new(0.56, 1.15, 0.6), at = Vector3.new(0, 0.2, -0.05), rot = Vector3.new(-15, 0, 0), bevel = 0.16, paint = "Body", color = "shell" },
	{ size = Vector3.new(0.62, 0.34, 0.66), at = Vector3.new(0, -0.16, -0.15), rot = Vector3.new(-15, 0, 0), bevel = 0.14, paint = "Accent", color = "cream" },
	{ size = Vector3.new(0.22, 0.22, 0.12), at = Vector3.new(0, 0.55, 0.31), rot = Vector3.new(-15, 0, 0), bevel = 0.05, paint = "Feature", color = "mint" },
	-- cord stub
	{ size = Vector3.new(0.18, 0.32, 0.18), at = Vector3.new(0, -0.48, -0.28), bevel = 0.05, paint = "Feature", color = "plum" },
	-- markers
	{ size = Vector3.new(0.1, 0.1, 0.1), at = Vector3.new(0, 0.2, -0.05), bevel = 0, paint = "Marker", color = "markGrip", bands = "flat" },
	{ size = Vector3.new(0.1, 0.1, 0.1), at = Vector3.new(0, 0.95, 1.86), bevel = 0, paint = "Marker", color = "markMuzzle", bands = "flat" },
}

return R
