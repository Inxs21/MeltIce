--!strict
-- GuardianConfig
-- Guardian boss encounters guarding progression between zones.
--
-- Strategic Gate Pricing Design:
--   Each Den entrance gate is priced BELOW the heater tier required to melt
--   through the guardian's Ice Shield phase. Players can comfortably afford to
--   buy open the Den gate, experience the guardian awakening cutscene, and
--   battle the boss (even chipping its HP down to the first Ice Shield), only
--   to discover they need to upgrade their heater at the Shop to break the
--   shield and claim the next zone!
--
--   1) Frosty's Den (Snowy Meadow -> Frozen Lake)
--        Den Gate Price : 650 coins  (affordable with Portable Heater, 250 / 25 DPS)
--        Ice Shield     : 420 HP, 12s window, 12 HP/s regen -> needs >= 47 DPS
--        Portable Heater (25 DPS): deals ~156/420 shield damage -> cannot break
--        Heat Gun (1,500 coins, 60 DPS): breaks shield in ~8.75s -> defeats Frosty!
--
--   2) Golem's Hall (Frozen Lake -> Glacier Caves)
--        Den Gate Price : 8,500 coins (affordable around Thermal Blower, 7,500 / 140 DPS)
--        Crystal Shield : 2,200 HP, 12s window, 80 HP/s regen -> needs >= 264 DPS
--        Thermal Blower (140 DPS): deals ~720/2,200 shield damage -> cannot break
--        Heat Blaster (30,000 coins, 350 DPS): breaks shield in ~8.15s -> defeats Golem!

local GuardianConfig = {}

export type Guardian = {
	id: string,
	name: string,
	title: string,
	denName: string,
	behavior: string, -- "Frosty" | "Golem"
	requiresZone: string,
	unlocksZone: string,
	denGatePrice: number,
	recommendedToolId: string,
	-- Spatial layout (matches live map geometry in Recipes.Den & Recipes.Caves)
	arenaCenter: Vector3,
	arenaRadius: number,
	arenaY: number,
	entryMinY: number,
	bossPos: Vector3,
	bossLook: Vector3,
	hitRadius: number,
	standinName: string,
	artFolderName: string,
	artPrefix: string,
	artExclude: { [string]: boolean },
	denGate: {
		at: Vector3,
		look: Vector3,
		width: number,
		height: number,
	},
	retreatPos: Vector3,
	retreatLook: Vector3,
	-- Combat stats
	maxHealth: number,
	shieldHp: number,
	shieldDuration: number,
	shieldRegen: number,
	shieldThresholds: { number },
	exposedDuration: number,
	exposedDamageMult: number,
	attackInterval: number,
	projectileRadius: number,
	projectileTelegraph: number,
	projectileDamage: number,
	beamCount: number,
	beamSpeed: number,
	beamLength: number,
	beamDamage: number,
	novaDamage: number,
	novaHealFraction: number,
	-- Rewards (idempotent first clear; replay grants small token bonus)
	firstClearCoins: number,
	firstClearTokens: number,
	replayTokens: number,
	-- Visual theme
	primaryColor: Color3,
	accentColor: Color3,
}

local Guardians: { [string]: Guardian } = {
	Frosty = {
		id = "Frosty",
		name = "FROSTY",
		title = "Guardian of the Glacier",
		denName = "Frosty's Den",
		behavior = "Frosty",
		requiresZone = "SnowyMeadow",
		unlocksZone = "FrozenLake",
		denGatePrice = 650,
		recommendedToolId = "HeatGun",
		arenaCenter = Vector3.new(-483, 42, -298),
		arenaRadius = 55,
		arenaY = 42,
		entryMinY = 36,
		bossPos = Vector3.new(-480, 42, -305),
		bossLook = Vector3.new(0, 0, 1),
		hitRadius = 11,
		standinName = "Frosty_Standin",
		artFolderName = "MeadowArt",
		artPrefix = "Frosty",
		artExclude = { FrostyDrift = true },
		denGate = {
			at = Vector3.new(-510, 42, -221),
			look = Vector3.new(0, 0, -1),
			width = 44,
			height = 40,
		},
		retreatPos = Vector3.new(-510, 42, -198),
		retreatLook = Vector3.new(-510, 42, -240),
		-- Tuned so Portable Heater (25 DPS) hits the Ice Shield wall while
		-- Heat Gun (1,500 coins, 60 DPS) beats Frosty comfortably in ~30-40s!
		maxHealth = 1150,
		shieldHp = 340,
		shieldDuration = 12,
		shieldRegen = 12,
		shieldThresholds = { 0.70, 0.35 },
		exposedDuration = 7.5,
		exposedDamageMult = 2.0,
		attackInterval = 2.85,
		projectileRadius = 8.0,
		projectileTelegraph = 1.25,
		projectileDamage = 16,
		beamCount = 6,
		beamSpeed = 0.38,
		beamLength = 52,
		beamDamage = 10,
		novaDamage = 22,
		novaHealFraction = 0.14,
		firstClearCoins = 350,
		firstClearTokens = 15,
		replayTokens = 4,
		primaryColor = Color3.fromRGB(90, 215, 255),
		accentColor = Color3.fromRGB(140, 86, 240),
	},
	Golem = {
		id = "Golem",
		name = "GLACIER GOLEM",
		title = "Sentinel of the Frozen Peaks",
		denName = "Golem's Hall",
		behavior = "Golem",
		requiresZone = "FrozenLake",
		unlocksZone = "GlacierCaves",
		denGatePrice = 5500,
		recommendedToolId = "ThermalBlower",
		arenaCenter = Vector3.new(-490, 87, -540),
		arenaRadius = 70,
		arenaY = 87,
		entryMinY = 80,
		bossPos = Vector3.new(-508, 87, -540),
		bossLook = Vector3.new(1, 0, 0),
		hitRadius = 14,
		standinName = "GolemRig",
		artFolderName = "GolemDenArt",
		artPrefix = "__NONE__",
		artExclude = {},
		denGate = {
			at = Vector3.new(-406, 87, -494),
			look = Vector3.new(-1, 0, 0),
			width = 42,
			height = 40,
		},
		retreatPos = Vector3.new(-382, 87, -494),
		retreatLook = Vector3.new(-440, 87, -494),
		-- Balanced around skill (dodging 5 unique attacks + targeting exposed
		-- Magic Core) AND heater upgrades (Thermal Blower 140 DPS ideal; skilled
		-- Heat Gun 60 DPS possible; Heat Blaster 350 DPS melts cleanly).
		maxHealth = 4200,
		shieldHp = 0,
		shieldDuration = 0,
		shieldRegen = 0,
		shieldThresholds = { 0.80, 0.60, 0.40, 0.20 }, -- 4 breakable armor sections
		exposedDuration = 2.6, -- stagger / overheated core bonus window
		exposedDamageMult = 1.9,
		attackInterval = 2.7,
		projectileRadius = 9.0,
		projectileTelegraph = 1.15,
		projectileDamage = 18,
		beamCount = 0,
		beamSpeed = 0,
		beamLength = 0,
		beamDamage = 0,
		novaDamage = 20,
		novaHealFraction = 0,
		firstClearCoins = 2500,
		firstClearTokens = 35,
		replayTokens = 10,
		primaryColor = Color3.fromRGB(92, 224, 255),
		accentColor = Color3.fromRGB(130, 178, 255),
	},
}

GuardianConfig.Guardians = Guardians
GuardianConfig.Order = { "Frosty", "Golem" }

-- Shared combat tuning constants
GuardianConfig.PLAYER_MAX_HP = 100
GuardianConfig.COMBAT_TICK_RATE = 10
GuardianConfig.RANGE_BONUS = 12
GuardianConfig.CUTSCENE_MAX_WAIT = 6.0
GuardianConfig.RESPAWN_COOLDOWN = 8.0
GuardianConfig.HIT_IFRAMES = 0.65

function GuardianConfig.get(guardianId: string): Guardian?
	return Guardians[guardianId]
end

function GuardianConfig.forZone(zoneId: string): Guardian?
	for _, g in pairs(Guardians) do
		if g.unlocksZone == zoneId then
			return g
		end
	end
	return nil
end

return GuardianConfig
