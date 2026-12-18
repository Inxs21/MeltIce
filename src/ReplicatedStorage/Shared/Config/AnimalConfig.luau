--!strict
-- AnimalConfig
-- Twenty species, their rarity, and the numbers a body is built from. There are
-- no model assets: `build` in AnimalBuilder reads `shape` here and paints the
-- animal out of boxes, so a species is edited by changing numbers in this file.

local AnimalConfig = {}

export type Rarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary" | "Mythical"

export type Shape = {
	archetype: string,        -- "bird" | "quadruped" | "pinniped"
	scale: number,            -- overall body scale, 1 = rabbit-sized
	body: string,             -- Palette family
	belly: string,
	accent: string,
	ears: string?,            -- "long" | "round" | "tuft" | nil
	tail: string?,            -- "bushy" | "stub" | "long" | nil
	horns: string?,           -- "antlers" | "tusks" | "fangs" | nil
	beak: boolean?,
}

export type Species = {
	id: string,
	name: string,
	rarity: Rarity,
	baseValue: number,        -- coins at 1.00x weight, Normal mutation
	weightMin: number,        -- kg
	weightMax: number,
	shape: Shape,
}

-- Rarity weights. These are relative, not percentages -- the roller normalises.
AnimalConfig.RarityWeights = {
	Common    = 50.0,
	Uncommon  = 28.0,
	Rare      = 15.0,
	Epic      = 5.5,
	Legendary = 1.4,
	Mythical  = 0.1,
}

AnimalConfig.RarityOrder = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical" }

-- Mutations are rolled independently of species.
export type Mutation = { id: string, name: string, weight: number, multiplier: number }

AnimalConfig.Mutations = {
	{ id = "Normal",  name = "Normal",  weight = 94.0, multiplier = 1 },
	{ id = "Golden",  name = "Golden",  weight = 4.0,  multiplier = 3 },
	{ id = "Crystal", name = "Crystal", weight = 1.5,  multiplier = 5 },
	{ id = "Rainbow", name = "Rainbow", weight = 0.5,  multiplier = 10 },
} :: { Mutation }

local Species: { [string]: Species } = {
	-- Common -------------------------------------------------------------
	Penguin = {
		id = "Penguin", name = "Penguin", rarity = "Common", baseValue = 12,
		weightMin = 4, weightMax = 18,
		shape = { archetype = "bird", scale = 1.0, body = "FurDark", belly = "Fur", accent = "Beak", beak = true },
	},
	Rabbit = {
		id = "Rabbit", name = "Rabbit", rarity = "Common", baseValue = 10,
		weightMin = 1, weightMax = 5,
		shape = { archetype = "quadruped", scale = 0.8, body = "Fur", belly = "Snow", accent = "Awning", ears = "long", tail = "stub" },
	},
	Mouse = {
		id = "Mouse", name = "Mouse", rarity = "Common", baseValue = 8,
		weightMin = 0.1, weightMax = 0.6,
		shape = { archetype = "quadruped", scale = 0.5, body = "Stone", belly = "Snow", accent = "Awning", ears = "round", tail = "long" },
	},
	Duck = {
		id = "Duck", name = "Duck", rarity = "Common", baseValue = 11,
		weightMin = 0.8, weightMax = 3.5,
		shape = { archetype = "bird", scale = 0.7, body = "Canvas", belly = "Snow", accent = "Beak", beak = true },
	},
	Squirrel = {
		id = "Squirrel", name = "Squirrel", rarity = "Common", baseValue = 9,
		weightMin = 0.3, weightMax = 1.2,
		shape = { archetype = "quadruped", scale = 0.6, body = "Wood", belly = "Snow", accent = "WoodDark", ears = "tuft", tail = "bushy" },
	},

	-- Uncommon -----------------------------------------------------------
	Seal = {
		id = "Seal", name = "Seal", rarity = "Uncommon", baseValue = 34,
		weightMin = 40, weightMax = 160,
		shape = { archetype = "pinniped", scale = 1.3, body = "Stone", belly = "Snow", accent = "FurDark" },
	},
	ArcticFox = {
		id = "ArcticFox", name = "Arctic Fox", rarity = "Uncommon", baseValue = 42,
		weightMin = 2.5, weightMax = 9,
		shape = { archetype = "quadruped", scale = 0.9, body = "Fur", belly = "Snow", accent = "Stone", ears = "tuft", tail = "bushy" },
	},
	SnowyOwl = {
		id = "SnowyOwl", name = "Snowy Owl", rarity = "Uncommon", baseValue = 46,
		weightMin = 1.5, weightMax = 3,
		shape = { archetype = "bird", scale = 0.85, body = "Fur", belly = "Snow", accent = "Beak", ears = "tuft", beak = true },
	},
	Raccoon = {
		id = "Raccoon", name = "Raccoon", rarity = "Uncommon", baseValue = 38,
		weightMin = 4, weightMax = 12,
		shape = { archetype = "quadruped", scale = 0.85, body = "Stone", belly = "Snow", accent = "FurDark", ears = "round", tail = "bushy" },
	},

	-- Rare ---------------------------------------------------------------
	ArcticWolf = {
		id = "ArcticWolf", name = "Arctic Wolf", rarity = "Rare", baseValue = 120,
		weightMin = 25, weightMax = 70,
		shape = { archetype = "quadruped", scale = 1.3, body = "Fur", belly = "Snow", accent = "Stone", ears = "tuft", tail = "bushy", horns = "fangs" },
	},
	PolarBear = {
		id = "PolarBear", name = "Polar Bear", rarity = "Rare", baseValue = 165,
		weightMin = 200, weightMax = 700,
		shape = { archetype = "quadruped", scale = 1.9, body = "Snow", belly = "Fur", accent = "FurDark", ears = "round", tail = "stub" },
	},
	Reindeer = {
		id = "Reindeer", name = "Reindeer", rarity = "Rare", baseValue = 135,
		weightMin = 60, weightMax = 210,
		shape = { archetype = "quadruped", scale = 1.5, body = "Wood", belly = "Canvas", accent = "WoodDark", ears = "round", tail = "stub", horns = "antlers" },
	},
	Moose = {
		id = "Moose", name = "Moose", rarity = "Rare", baseValue = 150,
		weightMin = 200, weightMax = 600,
		shape = { archetype = "quadruped", scale = 1.8, body = "WoodDark", belly = "Wood", accent = "Stone", ears = "round", tail = "stub", horns = "antlers" },
	},

	-- Epic ---------------------------------------------------------------
	SnowLeopard = {
		id = "SnowLeopard", name = "Snow Leopard", rarity = "Epic", baseValue = 520,
		weightMin = 25, weightMax = 75,
		shape = { archetype = "quadruped", scale = 1.4, body = "SnowShade", belly = "Snow", accent = "FurDark", ears = "round", tail = "long", horns = "fangs" },
	},
	WhiteTiger = {
		id = "WhiteTiger", name = "White Tiger", rarity = "Epic", baseValue = 620,
		weightMin = 90, weightMax = 320,
		shape = { archetype = "quadruped", scale = 1.7, body = "Snow", belly = "Fur", accent = "FurDark", ears = "round", tail = "long", horns = "fangs" },
	},
	Walrus = {
		id = "Walrus", name = "Walrus", rarity = "Epic", baseValue = 480,
		weightMin = 400, weightMax = 1500,
		shape = { archetype = "pinniped", scale = 1.9, body = "Awning", belly = "Stone", accent = "Canvas", horns = "tusks" },
	},

	-- Legendary ----------------------------------------------------------
	Mammoth = {
		id = "Mammoth", name = "Mammoth", rarity = "Legendary", baseValue = 2600,
		weightMin = 3000, weightMax = 8000,
		shape = { archetype = "quadruped", scale = 2.6, body = "WoodDark", belly = "Wood", accent = "Canvas", ears = "round", tail = "stub", horns = "tusks" },
	},
	SaberToothedTiger = {
		id = "SaberToothedTiger", name = "Saber-toothed Tiger", rarity = "Legendary", baseValue = 2900,
		weightMin = 160, weightMax = 480,
		shape = { archetype = "quadruped", scale = 1.9, body = "Beak", belly = "Canvas", accent = "WoodDark", ears = "round", tail = "stub", horns = "fangs" },
	},

	-- Mythical -----------------------------------------------------------
	GiantPenguin = {
		id = "GiantPenguin", name = "Giant Penguin", rarity = "Mythical", baseValue = 14000,
		weightMin = 300, weightMax = 900,
		shape = { archetype = "bird", scale = 2.4, body = "DeepWater", belly = "Crystal", accent = "Gold", beak = true },
	},
	AncientPolarBear = {
		id = "AncientPolarBear", name = "Ancient Polar Bear", rarity = "Mythical", baseValue = 16000,
		weightMin = 900, weightMax = 2400,
		shape = { archetype = "quadruped", scale = 3.0, body = "Crystal", belly = "Snow", accent = "Gold", ears = "round", tail = "stub", horns = "fangs" },
	},
}
AnimalConfig.Species = Species

-- Species grouped by rarity, built once so rolling is a table index, not a scan.
local byRarity: { [string]: { string } } = {}
for _, rarity in ipairs(AnimalConfig.RarityOrder) do
	byRarity[rarity] = {}
end
for id, species in pairs(Species) do
	table.insert(byRarity[species.rarity], id)
end
for _, list in pairs(byRarity) do
	table.sort(list) -- stable order, so a seeded roll is reproducible
end
AnimalConfig.SpeciesByRarity = byRarity

function AnimalConfig.get(speciesId: string): Species?
	return Species[speciesId]
end

function AnimalConfig.mutation(mutationId: string): Mutation?
	for _, m in ipairs(AnimalConfig.Mutations) do
		if m.id == mutationId then
			return m
		end
	end
	return nil
end

-- Where a given weight sits in the species range, 0..1. Drives the size of the
-- built model and the weight multiplier on value.
function AnimalConfig.weightFraction(species: Species, weight: number): number
	local span = species.weightMax - species.weightMin
	if span <= 0 then
		return 0.5
	end
	return math.clamp((weight - species.weightMin) / span, 0, 1)
end

return AnimalConfig
