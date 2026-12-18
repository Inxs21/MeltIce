--!strict
-- Palette
-- One colour family per material. Each family is a single flat colour plus a
-- ladder of steps, each one step lighter or darker. Strokes are picked from the
-- ladder, never painted as shadow. No gray anywhere: lavender stands in for it.
-- Everything is matte -- the material table below never returns a glossy one.

export type Family = {
	base: Color3,
	material: Enum.Material,
	step: number, -- how far one ladder step moves, 0..1
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local Palette = {}

-- Every surface in the game belongs to exactly one of these families.
local Families: { [string]: Family } = {
	-- The design brief names five anchor colours: Snow #EAF6FC, Ice #79CCF2,
	-- Pine #36795C, Heat #FFA43C, Black ice #30204D. Ice, Pine, Heat and Void
	-- are set to them exactly.
	--
	-- Snow is the one deliberate departure. At the brief's #EAF6FC it blew out
	-- under the scene lighting and the ground read as one flat sheet, so the
	-- base sits a few steps down the same ladder and #EAF6FC is what the top
	-- of that ladder reaches on a lit face.
	Snow      = { base = rgb(210, 226, 245), material = Enum.Material.Snow,          step = 0.065 },
	SnowShade = { base = rgb(176, 199, 228), material = Enum.Material.Snow,          step = 0.07 },
	Ice       = { base = rgb(121, 204, 242), material = Enum.Material.Glass,         step = 0.070 },
	DeepIce   = { base = rgb( 96, 170, 221), material = Enum.Material.Glass,         step = 0.070 },
	Water     = { base = rgb( 54, 140, 206), material = Enum.Material.SmoothPlastic, step = 0.060 },
	DeepWater = { base = rgb( 26,  94, 162), material = Enum.Material.SmoothPlastic, step = 0.060 },
	Wood      = { base = rgb(196, 146,  94), material = Enum.Material.WoodPlanks,    step = 0.070 },
	WoodDark  = { base = rgb(132,  88,  56), material = Enum.Material.Wood,          step = 0.070 },
	Stone     = { base = rgb(176, 170, 204), material = Enum.Material.Slate,         step = 0.060 }, -- lavender, not gray
	Path      = { base = rgb(236, 220, 198), material = Enum.Material.Sand,          step = 0.050 },
	-- Village streets and plaza: swept stone, lavender like the cliffs, so a
	-- road through snow reads as a street and not as a beach.
	Cobble    = { base = rgb(196, 194, 224), material = Enum.Material.SmoothPlastic, step = 0.050 },
	Pine      = { base = rgb( 54, 121,  92), material = Enum.Material.Grass,         step = 0.080 },
	PineDark  = { base = rgb( 40,  99,  66), material = Enum.Material.Grass,         step = 0.080 },
	Meadow    = { base = rgb(142, 198, 134), material = Enum.Material.Grass,         step = 0.060 },
	Roof      = { base = rgb(206, 132, 112), material = Enum.Material.SmoothPlastic, step = 0.070 },
	Canvas    = { base = rgb(240, 238, 232), material = Enum.Material.Fabric,        step = 0.050 },
	Awning    = { base = rgb(214,  96,  96), material = Enum.Material.Fabric,        step = 0.060 },
	Gold      = { base = rgb(242, 192,  86), material = Enum.Material.SmoothPlastic, step = 0.070 },
	Heat      = { base = rgb(255, 164,  60), material = Enum.Material.Neon,          step = 0.070 },
	Crystal   = { base = rgb(160, 206, 244), material = Enum.Material.Glass,         step = 0.080 },
	Void      = { base = rgb( 48,  32,  77), material = Enum.Material.SmoothPlastic, step = 0.080 },
	Aurora    = { base = rgb(150, 110, 220), material = Enum.Material.Neon,          step = 0.080 },
	Fur       = { base = rgb(236, 232, 226), material = Enum.Material.SmoothPlastic, step = 0.060 },
	FurDark   = { base = rgb( 92,  84, 100), material = Enum.Material.SmoothPlastic, step = 0.060 },
	Beak      = { base = rgb(246, 176,  72), material = Enum.Material.SmoothPlastic, step = 0.060 },
}
Palette.Families = Families

-- Rarity colours live in the same system so UI and world agree.
Palette.Rarity = {
	Common    = rgb(196, 206, 222),
	Uncommon  = rgb(120, 200, 148),
	Rare      = rgb( 96, 164, 240),
	Epic      = rgb(176, 120, 236),
	Legendary = rgb(246, 176,  72),
	Mythical  = rgb(244, 112, 152),
}

Palette.Mutation = {
	Normal  = rgb(236, 240, 246),
	Golden  = rgb(242, 192,  86),
	Crystal = rgb(160, 226, 244),
	Rainbow = rgb(226, 132, 236),
}

-- Move a colour `steps` rungs up (lighter) or down (darker) its own ladder.
-- Lightness only: the hue never drifts, so a family always reads as one material.
function Palette.shade(familyName: string, steps: number): Color3
	local family = Families[familyName]
	assert(family, `Palette: unknown family '{familyName}'`)
	if steps == 0 then
		return family.base
	end
	local h, s, v = family.base:ToHSV()
	local moved = math.clamp(v + family.step * steps, 0.06, 1)
	-- Pale colours lose their identity when pushed up, so ease saturation with value.
	local sat = math.clamp(s - family.step * steps * 0.35, 0, 1)
	return Color3.fromHSV(h, sat, moved)
end

function Palette.color(familyName: string): Color3
	return Palette.shade(familyName, 0)
end

function Palette.material(familyName: string): Enum.Material
	local family = Families[familyName]
	assert(family, `Palette: unknown family '{familyName}'`)
	return family.material
end

-- Deterministic per-instance variation: the same key always gets the same step,
-- so a rebuild paints the map identically. Keeps large snow fields from reading flat
-- without anyone painting a shadow.
function Palette.jitter(familyName: string, key: number, spread: number?): Color3
	local range = spread or 1
	local n = (math.sin(key * 12.9898) * 43758.5453) % 1
	local steps = (n * 2 - 1) * range
	return Palette.shade(familyName, steps)
end

return Palette
