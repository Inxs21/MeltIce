--!strict
-- ZoneConfig
-- Three ice fields. A zone decides which ice can appear there, how many blocks
-- are live at once, and which species the roll can land on. Rarity weights are
-- multiplied, not replaced, so one zone never silently deletes a tier.

local ZoneConfig = {}

export type Zone = {
	id: string,
	name: string,
	area: string,                            -- GridConfig area name
	unlockPrice: number,
	order: number,
	deep: boolean?,                          -- reached by portal, not by bridge
	requires: string?,                       -- zone that must be unlocked first
	guardianId: string?,                     -- guardian defeated in its Den to unlock this zone
	iceWeights: { [string]: number },        -- ice type -> relative weight in this zone
	rarityMultipliers: { [string]: number }, -- rarity -> multiplier on the base weight
	speciesPool: { string }?,                -- nil = every species of the rolled rarity
	concurrentIce: number,                   -- live blocks at once
	groundFamily: string,
	edgeFamily: string,
}

local Zones: { [string]: Zone } = {
	SnowyMeadow = {
		id = "SnowyMeadow", name = "Snowy Meadow", area = "SnowyMeadow",
		unlockPrice = 0, order = 1,
		iceWeights = { Small = 70, Medium = 30 },
		rarityMultipliers = { Common = 1.3, Uncommon = 1.0, Rare = 0.6, Epic = 0.25, Legendary = 0.1, Mythical = 0.05 },
		speciesPool = {
			"Penguin", "Rabbit", "Mouse", "Duck", "Squirrel",
			"ArcticFox", "SnowyOwl", "Raccoon",
			"ArcticWolf", "Reindeer",
			"SnowLeopard", "Mammoth", "GiantPenguin",
		},
		concurrentIce = 32,
		groundFamily = "Snow", edgeFamily = "Meadow",
	},
	FrozenLake = {
		id = "FrozenLake", name = "Frozen Lake", area = "FrozenLake",
		unlockPrice = 650, order = 2, guardianId = "Frosty",
		iceWeights = { Medium = 55, Large = 38, Ancient = 7 },
		rarityMultipliers = { Common = 0.7, Uncommon = 1.3, Rare = 1.2, Epic = 0.7, Legendary = 0.35, Mythical = 0.2 },
		speciesPool = {
			"Penguin", "Duck", "Mouse",
			"Seal", "ArcticFox", "SnowyOwl", "Raccoon",
			"ArcticWolf", "PolarBear", "Reindeer", "Moose",
			"Walrus", "SnowLeopard", "WhiteTiger",
			"Mammoth", "SaberToothedTiger",
			"GiantPenguin", "AncientPolarBear",
		},
		concurrentIce = 26,
		groundFamily = "DeepIce", edgeFamily = "SnowShade",
	},
	GlacierCaves = {
		id = "GlacierCaves", name = "Glacier Caves", area = "GlacierCaves",
		unlockPrice = 5500, order = 3, requires = "FrozenLake", guardianId = "Golem",
		iceWeights = { Large = 55, Ancient = 38, Golden = 7 },
		rarityMultipliers = { Common = 0.25, Uncommon = 0.6, Rare = 1.4, Epic = 1.8, Legendary = 1.6, Mythical = 1.2 },
		speciesPool = {
			"Penguin", "Mouse",
			"Seal", "Raccoon",
			"ArcticWolf", "PolarBear", "Moose",
			"SnowLeopard", "WhiteTiger", "Walrus",
			"Mammoth", "SaberToothedTiger",
			"GiantPenguin", "AncientPolarBear",
		},
		concurrentIce = 20,
		groundFamily = "Crystal", edgeFamily = "Stone",
	},

	-- The deep map. Reached only through the portal, and deliberately hostile
	-- to settling in: see EconomyConfig.Expedition for why you come home.
	DeepHollow = {
		id = "DeepHollow", name = "The Deep Hollow", area = "DeepHollow",
		unlockPrice = 150000, order = 4, deep = true, requires = "GlacierCaves",
		iceWeights = { Ancient = 54, Golden = 32, Large = 14 },
		rarityMultipliers = { Common = 0.05, Uncommon = 0.2, Rare = 0.9, Epic = 2.2, Legendary = 3.0, Mythical = 3.4 },
		speciesPool = nil, -- every species can appear down here
		concurrentIce = 16,
		groundFamily = "Void", edgeFamily = "Aurora",
	},
}
ZoneConfig.Zones = Zones

ZoneConfig.Order = { "SnowyMeadow", "FrozenLake", "GlacierCaves", "DeepHollow" }
-- Zones you walk to across a bridge, which are the ones that get a gate.
ZoneConfig.BridgeZones = { "SnowyMeadow", "FrozenLake", "GlacierCaves" }
ZoneConfig.DEFAULT_UNLOCKED = { "SnowyMeadow" }

function ZoneConfig.get(zoneId: string): Zone?
	return Zones[zoneId]
end

return ZoneConfig
