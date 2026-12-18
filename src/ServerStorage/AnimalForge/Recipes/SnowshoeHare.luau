-- Snowshoe Hare (Snowy Meadow, Common). Target: Snowy Meadow sheet, top left.
-- Design units; feet at y = 0, facing +Z. Forge scales it to `height` studs.
local rgb = Color3.fromRGB

local R = {
	id = "SnowshoeHare",
	version = 2,
	height = 2.9,
	palette = {
		white = rgb(236, 231, 242),
		brown = rgb(178, 160, 170),
		innerEar = rgb(246, 232, 238),
		eye = rgb(36, 30, 46),
		shine = rgb(255, 255, 255),
		nose = rgb(238, 150, 160),
	},
}

R.pieces = {
	-- compact body, brown saddle painted over the rump
	{ size = Vector3.new(3.8, 3.0, 4.4), at = Vector3.new(0, 2.5, -0.6), bevel = 0.9,
		paint = "Body", color = "white",
		regions = { { n = Vector3.new(0, 0.6, -1).Unit, d = 1.2, paint = "Marking", color = "brown" } } },
	-- brown haunches standing proud of the flanks
	{ size = Vector3.new(1.1, 2.7, 2.6), at = Vector3.new(1.55, 2.3, -1.3), bevel = 0.5,
		paint = "Marking", color = "brown", mirror = true },
	-- chest
	{ size = Vector3.new(3.0, 2.6, 1.4), at = Vector3.new(0, 2.5, 1.4), bevel = 0.6, paint = "Body", color = "white" },
	-- big head, brown patches wrapping the upper sides round to the eyes
	{ size = Vector3.new(4.6, 4.0, 3.6), at = Vector3.new(0, 5.3, 1.6), bevel = 0.9,
		paint = "Body", color = "white",
		regions = {
			{ n = Vector3.new(0.94, 0.34, 0), d = 1.05, paint = "Marking", color = "brown" },
			{ n = Vector3.new(-0.94, 0.34, 0), d = 1.05, paint = "Marking", color = "brown" },
		} },
	-- muzzle and nose
	{ size = Vector3.new(2.0, 1.1, 0.8), at = Vector3.new(0, 4.4, 3.55), bevel = 0.35, paint = "Body", color = "white" },
	{ size = Vector3.new(0.6, 0.42, 0.3), at = Vector3.new(0, 4.95, 3.9), bevel = 0.1, taper = { x = 0.55 },
		rot = Vector3.new(0, 0, 180), paint = "Feature", color = "nose" },
	-- eyes with a square highlight high and outside
	{ size = Vector3.new(0.85, 1.1, 0.16), at = Vector3.new(1.15, 5.55, 3.42), rot = Vector3.new(0, 12, 0),
		bevel = 0.12, paint = "Eye", color = "eye", mirror = true },
	{ size = Vector3.new(0.3, 0.3, 0.08), at = Vector3.new(1.32, 5.8, 3.54), rot = Vector3.new(0, 12, 0),
		bevel = 0.02, paint = "Feature", color = "shine", mirror = true },
	-- ears: brown backs and tips, pale inner faces
	{ size = Vector3.new(1.4, 4.0, 0.8), at = Vector3.new(1.05, 8.8, 1.2), rot = Vector3.new(-8, 0, -10),
		bevel = 0.4, taper = { x = 0.8 }, paint = "Marking", color = "brown", mirror = true,
		regions = {
			{ n = Vector3.new(0, 1, 0), d = 1.0, color = "brown" },
			{ n = Vector3.new(0, 0, 1), d = 0.2, paint = "Body", color = "innerEar" },
		} },
	-- front legs and paws, long hind feet
	{ size = Vector3.new(0.9, 1.6, 0.9), at = Vector3.new(0.9, 0.9, 1.55), bevel = 0.3, paint = "Body", color = "white", mirror = true },
	{ size = Vector3.new(1.0, 0.5, 1.3), at = Vector3.new(0.9, 0.25, 1.9), bevel = 0.2, paint = "Body", color = "white", mirror = true },
	{ size = Vector3.new(1.2, 0.6, 2.4), at = Vector3.new(1.5, 0.3, -0.7), bevel = 0.25, paint = "Body", color = "white", mirror = true },
	-- tail
	{ size = Vector3.new(1.8, 1.8, 1.4), at = Vector3.new(0, 3.2, -3.2), bevel = 0.6, paint = "Body", color = "white" },
}

return R
