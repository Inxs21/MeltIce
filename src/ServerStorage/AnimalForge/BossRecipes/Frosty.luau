-- Frosty, guardian of the Snowy Meadow. Faceted like the animals: stacked
-- bevelled snow masses with tone bands, never spheres. Keeps his identity
-- (top hat, scarf, carrot, cross brows) and gains a guardian's kit: ice
-- crystal shoulder clusters, mitten fists, a glowing frost rune on the belly.
--
-- Rig space: feet at y = 0, FRONT IS -Z (GuardianService builds the rig with
-- CFrame.lookAt(bossPos, bossPos + bossLook)). Studs, no scaling. Every part
-- moves as one body (applyRigTransform); Eye parts light up when awake.
local rgb = Color3.fromRGB

local R = {
	id = "Frosty",
	version = 1,
	palette = {
		snow = rgb(238, 244, 255),
		hat = rgb(44, 38, 92),
		band = rgb(138, 96, 230),
		scarf = rgb(126, 82, 214),
		stripe = rgb(255, 214, 92),
		carrot = rgb(255, 146, 52),
		coal = rgb(40, 34, 60),
		cheek = rgb(255, 168, 196),
		shine = rgb(255, 255, 255),
		eye = rgb(34, 30, 64),
		branch = rgb(120, 82, 62),
		mitten = rgb(126, 82, 214),
		crystal = rgb(132, 232, 255),
		rune = rgb(120, 240, 255),
	},
}

R.pieces = {
	-- snow drift base
	{ size = Vector3.new(21, 1.6, 21), at = Vector3.new(0, 0.8, 0), bevel = 0.8, paint = "Body", color = "snow" },
	-- three stacked snow masses, heavy corner bevels so they read round
	{ size = Vector3.new(16, 10, 16), at = Vector3.new(0, 6, 0), bevel = 4.2, paint = "Body", color = "snow" },
	{ size = Vector3.new(12.4, 8.2, 12.4), at = Vector3.new(0, 14.6, 0), bevel = 3.2, paint = "Body", color = "snow" },
	{ size = Vector3.new(10, 8.4, 10), at = Vector3.new(0, 22.4, 0), bevel = 2.6, paint = "Body", color = "snow" },

	-- face (front is -Z): big dark eyes with a square shine, cross brows
	{ size = Vector3.new(1.7, 2.2, 0.5), at = Vector3.new(-2, 23.1, -5.05), bevel = 0.3, paint = "Eye", color = "eye", eye = true },
	{ size = Vector3.new(1.7, 2.2, 0.5), at = Vector3.new(2, 23.1, -5.05), bevel = 0.3, paint = "Eye", color = "eye", eye = true },
	{ size = Vector3.new(0.55, 0.55, 0.2), at = Vector3.new(-2.4, 23.75, -5.35), bevel = 0.05, paint = "Feature", color = "shine" },
	{ size = Vector3.new(0.55, 0.55, 0.2), at = Vector3.new(1.6, 23.75, -5.35), bevel = 0.05, paint = "Feature", color = "shine" },
	{ size = Vector3.new(2.6, 0.6, 0.5), at = Vector3.new(-2, 24.8, -5.0), rot = Vector3.new(0, 0, -16), bevel = 0.1, paint = "Feature", color = "coal" },
	{ size = Vector3.new(2.6, 0.6, 0.5), at = Vector3.new(2, 24.8, -5.0), rot = Vector3.new(0, 0, 16), bevel = 0.1, paint = "Feature", color = "coal" },
	-- carrot nose pointing out of the face
	{ size = Vector3.new(1.3, 1.3, 3.4), at = Vector3.new(0, 21.8, -6.2), rot = Vector3.new(0, 180, 0), bevel = 0.2,
		tip = { len = 2.2, axis = "Z" }, paint = "Feature", color = "carrot" },
	-- rosy cheeks and a coal grin
	{ size = Vector3.new(1.4, 0.8, 0.2), at = Vector3.new(-3.3, 21.5, -4.85), bevel = 0.1, paint = "Feature", color = "cheek" },
	{ size = Vector3.new(1.4, 0.8, 0.2), at = Vector3.new(3.3, 21.5, -4.85), bevel = 0.1, paint = "Feature", color = "cheek" },
	{ size = Vector3.new(0.6, 0.6, 0.4), at = Vector3.new(-1.8, 20.0, -5.0), bevel = 0.1, paint = "Feature", color = "coal" },
	{ size = Vector3.new(0.6, 0.6, 0.4), at = Vector3.new(-0.6, 19.6, -5.05), bevel = 0.1, paint = "Feature", color = "coal" },
	{ size = Vector3.new(0.6, 0.6, 0.4), at = Vector3.new(0.6, 19.6, -5.05), bevel = 0.1, paint = "Feature", color = "coal" },
	{ size = Vector3.new(0.6, 0.6, 0.4), at = Vector3.new(1.8, 20.0, -5.0), bevel = 0.1, paint = "Feature", color = "coal" },

	-- top hat: brim, crown, band, and a crystal tucked in the band
	{ size = Vector3.new(11.6, 0.9, 11.6), at = Vector3.new(0, 26.9, 0), bevel = 0.4, paint = "Accent", color = "hat" },
	{ size = Vector3.new(7, 5.4, 7), at = Vector3.new(0, 30, 0), bevel = 0.7, paint = "Accent", color = "hat" },
	{ size = Vector3.new(7.3, 1.2, 7.3), at = Vector3.new(0, 28, 0), bevel = 0.5, paint = "Marking", color = "band" },
	{ size = Vector3.new(1.4, 2.6, 1.4), at = Vector3.new(2.2, 29.2, -3.6), rot = Vector3.new(0, 0, -14), hex = true, hexTip = 0.9,
		paint = "Crystal", color = "crystal", material = "Glass" },

	-- scarf ring and a striped tail falling over the chest
	{ size = Vector3.new(11.4, 2.2, 11.4), at = Vector3.new(0, 18.6, 0), bevel = 0.9, paint = "Accent", color = "scarf" },
	{ size = Vector3.new(2.8, 7.2, 1.1), at = Vector3.new(-2.8, 14.4, -6.0), rot = Vector3.new(-6, 0, 10), bevel = 0.4,
		paint = "Accent", color = "scarf", stripes = { axis = "Y", count = 5, colors = { "scarf", "stripe" } } },

	-- coal buttons
	{ size = Vector3.new(1, 1, 0.6), at = Vector3.new(0, 15.6, -6.15), bevel = 0.15, paint = "Feature", color = "coal" },
	{ size = Vector3.new(1, 1, 0.6), at = Vector3.new(0, 13.2, -6.15), bevel = 0.15, paint = "Feature", color = "coal" },

	-- glowing frost rune on the belly: a six-armed snowflake
	{ size = Vector3.new(0.4, 4.2, 0.25), at = Vector3.new(0, 6.6, -8.05), bevel = 0.05, paint = "Glow", color = "rune", material = "Neon" },
	{ size = Vector3.new(0.4, 4.2, 0.25), at = Vector3.new(0, 6.6, -8.05), rot = Vector3.new(0, 0, 60), bevel = 0.05, paint = "Glow", color = "rune", material = "Neon" },
	{ size = Vector3.new(0.4, 4.2, 0.25), at = Vector3.new(0, 6.6, -8.05), rot = Vector3.new(0, 0, -60), bevel = 0.05, paint = "Glow", color = "rune", material = "Neon" },

	-- chunky branch arms raised wide, with mitten fists
	{ size = Vector3.new(1.5, 9, 1.5), at = Vector3.new(-9.4, 18.4, 0), rot = Vector3.new(0, 0, 58), bevel = 0.3, paint = "Accent", color = "branch" },
	{ size = Vector3.new(1.5, 9, 1.5), at = Vector3.new(9.4, 18.4, 0), rot = Vector3.new(0, 0, -58), bevel = 0.3, paint = "Accent", color = "branch" },
	{ size = Vector3.new(0.9, 3, 0.9), at = Vector3.new(-10.6, 20.6, 0), rot = Vector3.new(0, 0, 20), bevel = 0.2, paint = "Accent", color = "branch" },
	{ size = Vector3.new(0.9, 3, 0.9), at = Vector3.new(10.6, 20.6, 0), rot = Vector3.new(0, 0, -20), bevel = 0.2, paint = "Accent", color = "branch" },
	{ size = Vector3.new(3, 3.2, 2.8), at = Vector3.new(-13.4, 20.9, 0), rot = Vector3.new(0, 0, 20), bevel = 0.8, paint = "Accent", color = "mitten" },
	{ size = Vector3.new(3, 3.2, 2.8), at = Vector3.new(13.4, 20.9, 0), rot = Vector3.new(0, 0, -20), bevel = 0.8, paint = "Accent", color = "mitten" },

	-- ice crystal clusters on the shoulders: the guardian's crown of frost
	{ size = Vector3.new(1.8, 5, 1.8), at = Vector3.new(-5.4, 20.6, 1.6), rot = Vector3.new(-10, 0, 28), hex = true, hexTip = 1.1, paint = "Crystal", color = "crystal", material = "Glass" },
	{ size = Vector3.new(1.3, 3.4, 1.3), at = Vector3.new(-6.6, 19.8, 0.2), rot = Vector3.new(8, 0, 48), hex = true, hexTip = 0.8, paint = "Crystal", color = "crystal", material = "Glass" },
	{ size = Vector3.new(1.8, 5, 1.8), at = Vector3.new(5.4, 20.6, 1.6), rot = Vector3.new(-10, 0, -28), hex = true, hexTip = 1.1, paint = "Crystal", color = "crystal", material = "Glass" },
	{ size = Vector3.new(1.3, 3.4, 1.3), at = Vector3.new(6.6, 19.8, 0.2), rot = Vector3.new(8, 0, -48), hex = true, hexTip = 0.8, paint = "Crystal", color = "crystal", material = "Glass" },
}

return R
