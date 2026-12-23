--!strict
-- TutorialConfig
-- Single source of truth for the Melt Ice first-time player experience:
-- game title, ordered state definitions, guaranteed beginner animal,
-- completion reward, accessible hub-to-meadow waypoints, and analytics funnel.

local TutorialConfig = {}

-- Configured game title: changing this automatically updates the welcome UI.
TutorialConfig.GAME_TITLE = "Melt Ice"

-- Guaranteed beginner animal for the player's very first tutorial ice block.
-- Uncommon Arctic Fox: charming, memorable, meaningful passive income (~0.6-1/s),
-- without disrupting the progression ladder.
TutorialConfig.FIRST_ANIMAL = {
	species = "ArcticFox",
	mutation = "Normal",
	weightFraction = 0.55, -- slightly above average specimen
	zone = "SnowyMeadow",
	iceType = "Small",
}

-- Dedicated beginner ice block stats (melts in ~2 seconds with starter HairDryer).
TutorialConfig.TUTORIAL_ICE = {
	health = 20,
	basePosition = Vector3.new(-342, 27, 4), -- right at Snowy Meadow entry, ~12s from spawn
	ringRadius = 11,                         -- per-player offset ring for concurrent new players
	approachDistance = 22,                   -- studs to auto-advance NavigateToIce -> MeltFirstIce
}

-- Modest one-time completion reward (server-authoritative, granted at most once).
TutorialConfig.COMPLETION_REWARD_COINS = 50

-- Ordered tutorial states (event-driven state machine).
TutorialConfig.STEPS = {
	"Welcome",
	"NavigateToIce",
	"MeltFirstIce",
	"DiscoverFirstAnimal",
	"EquipAnimal",
	"VisitSanctuary",
	"PlaceAnimal",
	"GenerateFirstIncome",
	"IntroduceProgression",
	"Completed",
}

TutorialConfig.STEP_INDEX = {} :: { [string]: number }
for i, step in ipairs(TutorialConfig.STEPS) do
	TutorialConfig.STEP_INDEX[step] = i
end

-- Display metadata for each interactive step shown in the Objective HUD.
export type StepMeta = {
	index: number,
	total: number,
	title: string,
	instruction: string,
	icon: string,
}

TutorialConfig.TOTAL_VISIBLE_STEPS = 7

TutorialConfig.META = {
	NavigateToIce = {
		index = 1, total = 7,
		title = "Your First Animal",
		instruction = "Find your first frozen animal!",
		icon = "Zones",
	},
	MeltFirstIce = {
		index = 2, total = 7,
		title = "Melt the Ice",
		instruction = "Equip your melter and melt the ice!",
		icon = "HairDryer",
	},
	DiscoverFirstAnimal = {
		index = 3, total = 7,
		title = "First Discovery!",
		instruction = "Animals earn coins when placed in your Sanctuary!",
		icon = "Bag",
	},
	EquipAnimal = {
		index = 4, total = 7,
		title = "Equip Your Animal",
		instruction = "Open your Bag and equip your new animal!",
		icon = "Bag",
	},
	VisitSanctuary = {
		index = 5, total = 7,
		title = "Visit Your Sanctuary",
		instruction = "Let's give your animal a home! Tap Sanctuary.",
		icon = "Sanctuary",
	},
	PlaceAnimal = {
		index = 5, total = 7,
		title = "Place Your Animal",
		instruction = "Place your animal on a glowing spot in your Sanctuary!",
		icon = "Sanctuary",
	},
	GenerateFirstIncome = {
		index = 6, total = 7,
		title = "Earning Coins!",
		instruction = "Your animals now earn coins for you automatically!",
		icon = "Coin",
	},
	IntroduceProgression = {
		index = 7, total = 7,
		title = "Your Next Goal",
		-- Matches the guardian flow (GuardianService): a stronger melter breaks
		-- a guardian's Ice Shield, and beating the guardian opens the next zone.
		instruction = "Buy a stronger melter at the Shop, then defeat the guardian to unlock the next zone!",
		icon = "Shop",
	},
} :: { [string]: StepMeta }

-- Clean accessible spine waypoints from Hub Spawn -> Plaza -> MeadowRoad ->
-- MeadowGate -> MeadowRise -> Snowy Meadow entry so the guidance trail
-- naturally curves around the central fountain and follows the main road.
TutorialConfig.MEADOW_ROUTE = {
	Vector3.new(56, 7, 0),
	Vector3.new(26, 7, 16),   -- gracefully skirts south side of central crystal fountain
	Vector3.new(-26, 7, 14),
	Vector3.new(-62, 7, 0),   -- down MeadowRoad past EquipmentShop & SellStation
	Vector3.new(-126, 7, 0),
	Vector3.new(-184, 7, 0),  -- through MeadowGate
	Vector3.new(-240, 14, 0), -- up MeadowRise ramp
	Vector3.new(-300, 23, 0),
	Vector3.new(-334, 27, 0), -- Snowy Meadow arrival
}

-- Analytics funnel step numbers (1-indexed for Roblox AnalyticsService).
TutorialConfig.FUNNEL_STEP = {
	TutorialStarted = 1,
	FirstIceMelted = 2,
	FirstAnimalAcquired = 3,
	FirstAnimalEquipped = 4,
	SanctuaryVisited = 5,
	FirstAnimalPlaced = 6,
	FirstIncomeReceived = 7,
	TutorialCompleted = 8,
	TutorialSkipped = 9,
}

return TutorialConfig
