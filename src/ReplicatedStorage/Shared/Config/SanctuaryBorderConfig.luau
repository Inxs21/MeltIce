--!strict
-- SanctuaryBorderConfig
-- Configuration-driven definitions for all 4 modular Sanctuary Border themes.
-- No prices, unlock requirements, or economy hooks are defined here until approved.

export type LightSpec = {
	color: Color3,
	range: number,
	brightness: number,
	offset: Vector3,
}

export type SparkleSpec = {
	colorStart: Color3,
	colorEnd: Color3,
	rate: number,
	size: number,
	speedMin: number,
	speedMax: number,
	lifetimeMin: number,
	lifetimeMax: number,
}

export type PulseSpec = {
	target: string,          -- "RailGlow" | "PostGem" | "SignGem" | "CrystalFinial"
	baseStrength: number,
	amplitude: number,
	speed: number,           -- radians/sec
}

export type ThemeSpec = {
	id: string,
	level: number,
	displayName: string,
	templateFolder: string,
	layoutStyle: "WoodlandCorner" | "GlacierBracket" | "GateLantern",
	hasPostGems: boolean,
	hasRailGlow: boolean,
	hasSignGem: boolean,
	hasCornerFinials: boolean,
	lanternLight: LightSpec,
	cornerLight: LightSpec?,
	sparkles: SparkleSpec?,
	signTextColor: Color3,
	signStrokeColor: Color3,
	signBoardOffset: Vector3, -- local offset from OwnerSign ground origin (in unscaled 30-stud coords)
	signBoardSize: Vector3,
	pulses: { PulseSpec },
}

local SanctuaryBorderConfig = {}

-- Master geometry alignment (1 stud = 0.28 m; fitted 0.94333x so 30x30 pads with 30.2-stud
-- horseshoe spacing never overlap corner posts between neighboring sanctuaries).
SanctuaryBorderConfig.FIT_SCALE = 28.30 / 30.00
SanctuaryBorderConfig.HALF_SPAN = 15.0 * SanctuaryBorderConfig.FIT_SCALE          -- 14.15 studs
SanctuaryBorderConfig.GATE_HALF = (1.82 / 0.28) * SanctuaryBorderConfig.FIT_SCALE -- ~6.13 studs
SanctuaryBorderConfig.STD_RAIL_SPAN = 7.5 * SanctuaryBorderConfig.FIT_SCALE       -- 7.075 studs
SanctuaryBorderConfig.FRONT_RAIL_SPAN = (2.38 / 0.28) * SanctuaryBorderConfig.FIT_SCALE -- ~8.018 studs
SanctuaryBorderConfig.SIGN_X = (-3.01 / 0.28) * SanctuaryBorderConfig.FIT_SCALE   -- ~-10.14 studs
SanctuaryBorderConfig.SIGN_Z = (-4.56 / 0.28) * SanctuaryBorderConfig.FIT_SCALE   -- ~-15.36 studs

SanctuaryBorderConfig.DEFAULT_THEME = "Woodland"
SanctuaryBorderConfig.ORDER = { "Woodland", "GlacierIce", "EnchantedIce", "BlackIce" }

SanctuaryBorderConfig.THEMES = {
	Woodland = {
		id = "Woodland",
		level = 1,
		displayName = "Woodland Sanctuary",
		templateFolder = "Woodland",
		layoutStyle = "WoodlandCorner",
		hasPostGems = false,
		hasRailGlow = false,
		hasSignGem = false,
		hasCornerFinials = false,
		lanternLight = {
			color = Color3.fromRGB(255, 186, 98),
			range = 13,
			brightness = 0.65,
			offset = Vector3.new(0, 0.85, 0),
		},
		cornerLight = nil,
		sparkles = nil,
		signTextColor = Color3.fromRGB(255, 244, 218),
		signStrokeColor = Color3.fromRGB(58, 34, 18),
		signBoardOffset = Vector3.new(0, 2.02, -0.48),
		signBoardSize = Vector3.new(4.8, 1.55, 0.08),
		pulses = {},
	},

	GlacierIce = {
		id = "GlacierIce",
		level = 2,
		displayName = "Glacier Ice Sanctuary",
		templateFolder = "GlacierIce",
		layoutStyle = "GlacierBracket",
		hasPostGems = false,
		hasRailGlow = false,
		hasSignGem = false,
		hasCornerFinials = true,
		lanternLight = {
			color = Color3.fromRGB(255, 174, 82),
			range = 12,
			brightness = 0.60,
			offset = Vector3.new(0, 0.55, 0),
		},
		cornerLight = {
			color = Color3.fromRGB(115, 224, 255),
			range = 12,
			brightness = 0.55,
			offset = Vector3.new(0, 0.9, 0),
		},
		sparkles = nil,
		signTextColor = Color3.fromRGB(238, 252, 255),
		signStrokeColor = Color3.fromRGB(12, 46, 86),
		signBoardOffset = Vector3.new(0, 2.22, -0.28),
		signBoardSize = Vector3.new(4.65, 1.50, 0.08),
		pulses = {},
	},

	EnchantedIce = {
		id = "EnchantedIce",
		level = 3,
		displayName = "Enchanted Ice Sanctuary",
		templateFolder = "EnchantedIce",
		layoutStyle = "GateLantern",
		hasPostGems = true,
		hasRailGlow = true,
		hasSignGem = true,
		hasCornerFinials = true,
		lanternLight = {
			color = Color3.fromRGB(255, 182, 86),
			range = 12,
			brightness = 0.60,
			offset = Vector3.new(0, 0.65, 0),
		},
		cornerLight = {
			color = Color3.fromRGB(145, 198, 255),
			range = 11,
			brightness = 0.52,
			offset = Vector3.new(0, 0.95, 0),
		},
		sparkles = {
			colorStart = Color3.fromRGB(140, 238, 255),
			colorEnd = Color3.fromRGB(205, 148, 255),
			rate = 2.2,
			size = 0.28,
			speedMin = 0.45,
			speedMax = 0.95,
			lifetimeMin = 1.1,
			lifetimeMax = 1.8,
		},
		signTextColor = Color3.fromRGB(242, 246, 255),
		signStrokeColor = Color3.fromRGB(30, 20, 88),
		signBoardOffset = Vector3.new(0, 2.28, -0.28),
		signBoardSize = Vector3.new(4.55, 1.48, 0.08),
		pulses = {
			{ target = "RailGlow",      baseStrength = 2.05, amplitude = 0.42, speed = 1.7 },
			{ target = "CrystalFinial", baseStrength = 1.95, amplitude = 0.35, speed = 1.4 },
			{ target = "PostGem",       baseStrength = 1.85, amplitude = 0.30, speed = 1.5 },
			{ target = "SignGem",       baseStrength = 1.85, amplitude = 0.30, speed = 1.5 },
		},
	},

	BlackIce = {
		id = "BlackIce",
		level = 4,
		displayName = "Black Ice Sanctuary",
		templateFolder = "BlackIce",
		layoutStyle = "GateLantern",
		hasPostGems = true,
		hasRailGlow = true,
		hasSignGem = true,
		hasCornerFinials = true,
		lanternLight = {
			color = Color3.fromRGB(255, 166, 66),
			range = 13,
			brightness = 0.65,
			offset = Vector3.new(0, 0.65, 0),
		},
		cornerLight = {
			color = Color3.fromRGB(162, 68, 255),
			range = 13,
			brightness = 0.68,
			offset = Vector3.new(0, 0.95, 0),
		},
		sparkles = {
			colorStart = Color3.fromRGB(190, 96, 255),
			colorEnd = Color3.fromRGB(92, 212, 255),
			rate = 1.6,
			size = 0.26,
			speedMin = 0.35,
			speedMax = 0.80,
			lifetimeMin = 1.2,
			lifetimeMax = 2.0,
		},
		signTextColor = Color3.fromRGB(244, 240, 255),
		signStrokeColor = Color3.fromRGB(28, 12, 62),
		signBoardOffset = Vector3.new(0, 2.28, -0.26),
		signBoardSize = Vector3.new(4.45, 1.44, 0.08),
		pulses = {
			{ target = "RailGlow",      baseStrength = 2.85, amplitude = 0.72, speed = 1.25 },
			{ target = "CrystalFinial", baseStrength = 2.05, amplitude = 0.42, speed = 1.10 },
			{ target = "PostGem",       baseStrength = 1.95, amplitude = 0.35, speed = 1.20 },
			{ target = "SignGem",       baseStrength = 1.95, amplitude = 0.35, speed = 1.20 },
		},
	},
} :: { [string]: ThemeSpec }

function SanctuaryBorderConfig.get(themeId: string): ThemeSpec?
	return SanctuaryBorderConfig.THEMES[themeId]
end

-- Slot milestone -> Border theme progression (tied directly to EconomyConfig's 4..12 slot upgrades):
--   4..5  slots -> Level 1: Woodland (starter default)
--   6..8  slots -> Level 2: GlacierIce
--   9..11 slots -> Level 3: EnchantedIce
--   12    slots -> Level 4: BlackIce (max-size prestige sanctuary)
SanctuaryBorderConfig.SLOT_TIERS = {
	{ minSlots = 12, themeId = "BlackIce",     accent = Color3.fromRGB(178, 68, 255), secondary = Color3.fromRGB(72, 224, 255) },
	{ minSlots =  9, themeId = "EnchantedIce", accent = Color3.fromRGB(110, 228, 255), secondary = Color3.fromRGB(192, 108, 255) },
	{ minSlots =  6, themeId = "GlacierIce",   accent = Color3.fromRGB(122, 232, 255), secondary = Color3.fromRGB(255, 198, 96) },
	{ minSlots =  1, themeId = "Woodland",     accent = Color3.fromRGB(255, 198, 92),  secondary = Color3.fromRGB(240, 246, 255) },
}

function SanctuaryBorderConfig.themeForSlots(slots: number): string
	for _, tier in ipairs(SanctuaryBorderConfig.SLOT_TIERS) do
		if slots >= tier.minSlots then
			return tier.themeId
		end
	end
	return SanctuaryBorderConfig.DEFAULT_THEME
end

function SanctuaryBorderConfig.tierAccent(themeId: string): (Color3, Color3)
	for _, tier in ipairs(SanctuaryBorderConfig.SLOT_TIERS) do
		if tier.themeId == themeId then
			return tier.accent, tier.secondary
		end
	end
	return Color3.fromRGB(255, 200, 96), Color3.fromRGB(140, 230, 255)
end

return SanctuaryBorderConfig