--!strict
-- IceConfig
-- Ice types, their health, how often they appear, and how they are built.
-- Rare ice is told apart by shape and by the shard crown on top as much as by
-- colour, so it still reads for a colour-blind player.

local IceConfig = {}

export type IceType = {
	id: string,
	name: string,
	health: number,
	spawnWeight: number,
	size: Vector3,            -- base block size in studs, before per-block jitter
	family: string,           -- Palette family
	shards: number,           -- shards in the crown: silhouette, not colour
	rarityBoost: number,      -- added to the rarity roll's tier pressure, 0..1
	-- Two numbers guarantee that bigger ice pays better. rarityFloor stops a
	-- Golden block ever producing a Common, and valueMultiplier lifts whatever
	-- it does produce. Together they make "bigger ice, better pet" a rule of
	-- the game rather than something the dice usually get right.
	rarityFloor: string?,
	valueMultiplier: number,
	-- Silhouette, not colour. A player has to be able to tell an Ancient from
	-- a Medium across a field, and colour alone does not survive a colour
	-- vision difference or a dark screen.
	shape: string,
	respawnMin: number,
	respawnMax: number,
	emissive: boolean,
}

local Types: { [string]: IceType } = {
	Small = {
		id = "Small", name = "Small Ice", health = 30, spawnWeight = 50,
		size = Vector3.new(4, 4, 4), family = "Ice", shards = 0, rarityBoost = 0,
		rarityFloor = nil, valueMultiplier = 1, shape = "pebble",
		respawnMin = 8, respawnMax = 16, emissive = false,
	},
	Medium = {
		id = "Medium", name = "Medium Ice", health = 80, spawnWeight = 30,
		size = Vector3.new(6, 6, 6), family = "Ice", shards = 2, rarityBoost = 0.06,
		rarityFloor = nil, valueMultiplier = 1.7, shape = "chipped",
		respawnMin = 12, respawnMax = 24, emissive = false,
	},
	Large = {
		id = "Large", name = "Large Ice", health = 200, spawnWeight = 15,
		size = Vector3.new(9, 9, 9), family = "DeepIce", shards = 4, rarityBoost = 0.16,
		rarityFloor = "Uncommon", valueMultiplier = 3.1, shape = "boulder",
		respawnMin = 20, respawnMax = 40, emissive = false,
	},
	Ancient = {
		id = "Ancient", name = "Ancient Ice", health = 500, spawnWeight = 4.5,
		size = Vector3.new(12, 13, 12), family = "Crystal", shards = 6, rarityBoost = 0.38,
		rarityFloor = "Rare", valueMultiplier = 6.5, shape = "cluster",
		respawnMin = 45, respawnMax = 90, emissive = true,
	},
	Golden = {
		id = "Golden", name = "Golden Ice", health = 1000, spawnWeight = 0.5,
		size = Vector3.new(13, 15, 13), family = "Gold", shards = 8, rarityBoost = 0.70,
		rarityFloor = "Epic", valueMultiplier = 15, shape = "spire",
		respawnMin = 90, respawnMax = 180, emissive = true,
	},
}
IceConfig.Types = Types

IceConfig.Order = { "Small", "Medium", "Large", "Ancient", "Golden" }

-- Melting rules shared by server and client.
IceConfig.TICK_RATE = 10             -- server heat ticks per second
IceConfig.RANGE_SLACK = 4            -- studs of forgiveness on tool range, for latency
IceConfig.CLAIM_TIMEOUT = 3          -- seconds without a tick before ownership is released
IceConfig.CLAIM_BREAK_DISTANCE = 1.6 -- multiple of tool range at which a claim is dropped
IceConfig.SHATTER_PIECES = 10        -- debris boxes on the final break

-- How far through the melt each visual stage kicks in, as fraction melted.
IceConfig.Stages = {
	firstCrack  = 0.20,
	deepCrack   = 0.45,
	silhouette  = 0.55,   -- animal first becomes visible inside
	collapse    = 0.85,
}

function IceConfig.get(iceTypeId: string): IceType?
	return Types[iceTypeId]
end

function IceConfig.valueMultiplier(iceTypeId: string?): number
	if not iceTypeId then
		return 1
	end
	local iceType = Types[iceTypeId]
	return if iceType then iceType.valueMultiplier else 1
end

return IceConfig
