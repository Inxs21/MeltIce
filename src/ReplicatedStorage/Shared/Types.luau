--!strict
-- Types
-- The shapes that cross the server/client line, and the shape of a saved
-- profile. Anything persisted lives in `Profile`; anything sent to a client is
-- built from these, never a raw internal table.

local Types = {}

export type AnimalRecord = {
	uid: string,            -- unique inventory id
	species: string,
	rarity: string,
	weight: number,
	mutation: string,
	scale: number,          -- visual scale, derived from weight
	value: number,          -- sell value at the time it was caught, for display only
	income: number,         -- coins per second while placed on a plot
	-- The odds this exact result came in at: rarity x species x mutation, as
	-- a 1-in-N. Computed on the server at the moment of the roll and shown by
	-- the reveal; recomputed on load, so a balance change reaches old records.
	oneIn: number?,
	caughtAt: number,       -- os.time()
	zone: string,
	iceType: string,
	locked: boolean,        -- favourited: cannot be sold by accident
	-- Rescued in the Deep Hollow and not yet carried home. Cannot be sold,
	-- placed or earned from, and is lost if the player leaves still holding it.
	unstable: boolean?,
	bonus: number?,         -- multiplier earned after the fact, e.g. a full satchel
	eventOrigin: string?,
}

export type TutorialProgress = {
	step: string,
	completed: boolean,
	firstAnimalClaimed: boolean,
	completionRewardClaimed: boolean,
}

export type IndexEntry = {
	count: number,
	maxWeight: number,
	mutations: { [string]: boolean },
	firstDiscoveredAt: number,
}

export type DiscoverySummary = {
	isNewSpecies: boolean,
	isNewMutation: boolean,
	isWeightRecord: boolean,
	previousWeight: number?,
	unlockedMilestones: { { id: string, title: string, rewardTokens: number } }?,
}

export type Profile = {
	schema: number,
	coins: number,
	tokens: number,
	ownedTools: { [string]: boolean },
	equippedTool: string,
	inventory: { AnimalRecord },
	sanctuary: { string },          -- animal uids placed, in slot order
	sanctuarySlots: number,
	plotIndex: number,              -- which plot in the ring is theirs, 0 = none
	unlockedZones: { [string]: boolean },
	unlockedDens: { [string]: boolean },
	defeatedGuardians: { [string]: boolean },
	index: { [string]: number },    -- species id -> times discovered
	indexRecords: { [string]: IndexEntry },
	claimedIndexMilestones: { [string]: boolean },
	stats: {
		iceMelted: number,
		animalsFound: number,
		coinsEarned: number,
		coinsSpent: number,
		playtime: number,
		firstJoin: number,
	},
	settings: {
		music: boolean,
		sfx: boolean,
		lowEffects: boolean,
	},
	tutorial: TutorialProgress,
}

-- What the client is told about its own profile. A subset: no internal flags.
export type ProfileView = {
	coins: number,
	tokens: number,
	ownedTools: { [string]: boolean },
	equippedTool: string,
	inventory: { AnimalRecord },
	sanctuary: { string },
	sanctuarySlots: number,
	plotIndex: number,
	unlockedZones: { [string]: boolean },
	unlockedDens: { [string]: boolean },
	defeatedGuardians: { [string]: boolean },
	index: { [string]: number },
	indexRecords: { [string]: IndexEntry },
	claimedIndexMilestones: { [string]: boolean },
	incomePerSecond: number,
	tutorial: TutorialProgress,
}

export type MeltResult = {
	ok: boolean,
	reason: string?,
}

return Types
