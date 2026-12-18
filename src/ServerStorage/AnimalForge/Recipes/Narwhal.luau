-- Narwhal (Frozen Lake, Epic). Target: Frozen Lake sheet, bottom left.
-- Design units; lowest point at y = 0, facing +Z. Forge scales to `height`.
local Kit = require(script.Parent.Parent.Kit)
local rgb = Color3.fromRGB

local R = {
	id = "Narwhal",
	version = 2,
	height = 3.2,
	palette = {
		body = rgb(120, 136, 190),
		belly = rgb(222, 224, 246),
		spot = rgb(200, 212, 240),
		tuskA = rgb(236, 242, 252),
		tuskB = rgb(150, 196, 226),
		eye = rgb(30, 28, 44),
		shine = rgb(255, 255, 255),
		sparkle = rgb(150, 232, 246),
	},
}

local function spot(at: Vector3, size: Vector3, rot: Vector3)
	return { size = size, at = at, rot = rot, bevel = 0, paint = "Marking", color = "spot", bands = "flat" }
end

local pieces = {
	-- head mass, pale chin painted on the lower front
	{ size = Vector3.new(5.0, 4.8, 4.8), at = Vector3.new(0, 3.4, 1.6), bevel = 1.2,
		paint = "Body", color = "body",
		regions = { { n = Vector3.new(0, -0.6, 0.8).Unit, d = 1.2, paint = "Belly", color = "belly" } } },
	-- body tapering to the tail: three stepped masses, each a little higher
	{ size = Vector3.new(4.4, 4.0, 2.6), at = Vector3.new(0, 3.5, -1.6), bevel = 1.0, taper = { x = 0.85 },
		paint = "Body", color = "body",
		regions = { { n = Vector3.new(0, -1, 0), d = 1.3, paint = "Belly", color = "belly" } } },
	{ size = Vector3.new(3.2, 2.9, 2.4), at = Vector3.new(0, 3.9, -3.7), rot = Vector3.new(12, 0, 0), bevel = 0.8,
		taper = { x = 0.8 }, paint = "Body", color = "body" },
	{ size = Vector3.new(2.0, 1.6, 2.4), at = Vector3.new(0, 4.9, -5.4), rot = Vector3.new(30, 0, 0), bevel = 0.45,
		paint = "Body", color = "body" },
	-- broad flukes, a raised V
	{ size = Vector3.new(3.0, 0.6, 2.2), at = Vector3.new(1.35, 6.0, -6.6), rot = Vector3.new(45, 25, 0), bevel = 0.24,
		taper = { z = 0.55 }, paint = "Body", color = "body", mirror = true },
	-- flippers
	{ size = Vector3.new(0.6, 2.4, 1.7), at = Vector3.new(2.55, 1.6, 1.6), rot = Vector3.new(25, 0, 38), bevel = 0.22,
		taper = { z = 0.55 }, paint = "Body", color = "body", mirror = true },
	-- tusk: a thick spiral-banded cone from the brow
	{ size = Vector3.new(1.35, 6.0, 1.35), at = Vector3.new(-0.5, 6.2, 6.7), rot = Vector3.new(63, 0, 6), bevel = 0.25,
		taper = { x = 0.12, z = 0.12 }, paint = "Feature", color = "tuskA",
		stripes = { axis = "Y", count = 8, colors = { "tuskA", "tuskB" } } },
	-- eyes on the head sides, with highlights
	{ size = Vector3.new(0.16, 1.2, 1.1), at = Vector3.new(2.5, 4.0, 2.9), bevel = 0.14,
		paint = "Eye", color = "eye", mirror = true },
	{ size = Vector3.new(0.08, 0.4, 0.4), at = Vector3.new(2.57, 4.26, 3.15), bevel = 0.03,
		paint = "Feature", color = "shine", mirror = true },
	-- pale diamond spots on the back and flanks
	spot(Vector3.new(0.7, 5.82, 2.6), Vector3.new(0.75, 0.1, 0.75), Vector3.new(0, 45, 0)),
	spot(Vector3.new(-0.9, 5.82, 0.8), Vector3.new(0.6, 0.1, 0.6), Vector3.new(0, 45, 0)),
	spot(Vector3.new(0.5, 5.52, -1.6), Vector3.new(0.6, 0.1, 0.6), Vector3.new(0, 45, 0)),
	spot(Vector3.new(2.06, 4.4, -1.4), Vector3.new(0.1, 0.8, 0.55), Vector3.new(30, 0, 0)),
	spot(Vector3.new(-2.06, 4.1, -0.9), Vector3.new(0.1, 0.6, 0.45), Vector3.new(30, 0, 0)),
	spot(Vector3.new(1.42, 4.3, -3.6), Vector3.new(0.1, 0.6, 0.45), Vector3.new(30, 0, 0)),
	-- floating sparkle gems (client motion later)
	Kit.diamond(Vector3.new(3.6, 7.6, 0.4), 0.9, 1.4, { paint = "Crystal", color = "sparkle" }),
	Kit.diamond(Vector3.new(4.2, 6.6, -0.8), 0.55, 0.9, { paint = "Crystal", color = "sparkle" }),
	Kit.diamond(Vector3.new(-3.4, 4.6, 5.6), 0.9, 1.4, { paint = "Crystal", color = "sparkle" }),
	Kit.diamond(Vector3.new(-3.1, 3.0, 6.2), 0.55, 0.9, { paint = "Crystal", color = "sparkle" }),
}

R.pieces = pieces
return R
