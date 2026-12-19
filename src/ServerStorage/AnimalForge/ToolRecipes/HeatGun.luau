-- Heat Gun: a red workshop heat gun with a long metal nozzle, rear vents,
-- hazard-yellow trim and a trigger. Studs; forward +Z, up +Y.
local rgb = Color3.fromRGB

local R = {
	id = "HeatGun",
	version = 1,
	palette = {
		red = rgb(226, 92, 86),
		dark = rgb(64, 54, 78),
		metal = rgb(196, 198, 224),
		yellow = rgb(255, 206, 84),
		glow = rgb(255, 140, 60),
		markGrip = rgb(255, 0, 255),
		markMuzzle = rgb(255, 0, 255),
	},
}

R.pieces = {
	-- body
	{ size = Vector3.new(0.76, 0.86, 1.5), at = Vector3.new(0, 1.0, 0.2), bevel = 0.22, paint = "Body", color = "red" },
	-- rear vent cap with a grille plate
	{ size = Vector3.new(0.86, 0.92, 0.3), at = Vector3.new(0, 1.0, -0.6), bevel = 0.2, paint = "Accent", color = "dark" },
	{ size = Vector3.new(0.56, 0.6, 0.06), at = Vector3.new(0, 1.0, -0.77), bevel = 0.08, paint = "Feature", color = "metal",
		stripes = { axis = "Y", count = 5, colors = { "metal", "dark" } } },
	-- long metal nozzle, dark tip ring, hot mouth
	{ size = Vector3.new(0.46, 0.46, 0.9), at = Vector3.new(0, 1.0, 1.3), bevel = 0.1, paint = "Accent", color = "metal" },
	{ size = Vector3.new(0.56, 0.56, 0.16), at = Vector3.new(0, 1.0, 1.78), bevel = 0.1, paint = "Accent", color = "dark" },
	{ size = Vector3.new(0.3, 0.3, 0.05), at = Vector3.new(0, 1.0, 1.87), bevel = 0.05, paint = "Glow", color = "glow", material = "Neon" },
	-- hazard trim: top rail and side plates
	{ size = Vector3.new(0.22, 0.08, 1.2), at = Vector3.new(0, 1.46, 0.2), bevel = 0.03, paint = "Feature", color = "yellow" },
	{ size = Vector3.new(0.05, 0.3, 0.6), at = Vector3.new(0.39, 1.0, 0.3), bevel = 0.03, paint = "Feature", color = "yellow", mirror = true },
	-- grip and trigger
	{ size = Vector3.new(0.5, 1.1, 0.6), at = Vector3.new(0, 0.25, -0.2), rot = Vector3.new(-18, 0, 0), bevel = 0.15, paint = "Accent", color = "dark" },
	{ size = Vector3.new(0.16, 0.32, 0.16), at = Vector3.new(0, 0.5, 0.25), rot = Vector3.new(-10, 0, 0), bevel = 0.04, paint = "Feature", color = "metal" },
	-- markers
	{ size = Vector3.new(0.1, 0.1, 0.1), at = Vector3.new(0, 0.25, -0.2), bevel = 0, paint = "Marker", color = "markGrip", bands = "flat" },
	{ size = Vector3.new(0.1, 0.1, 0.1), at = Vector3.new(0, 1.0, 1.92), bevel = 0, paint = "Marker", color = "markMuzzle", bands = "flat" },
}

return R
