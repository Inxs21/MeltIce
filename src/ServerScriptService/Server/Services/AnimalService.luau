--!strict
-- AnimalService
-- Every randomised discovery in the game is rolled here, on the server, from
-- config weights. Nothing a client sends influences a roll: the caller passes a
-- zone and an ice type, and gets back a finished record.

local HttpService = game:GetService("HttpService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimalConfig = require(Shared.Config.AnimalConfig)
local IceConfig = require(Shared.Config.IceConfig)
local ZoneConfig = require(Shared.Config.ZoneConfig)
local EconomyConfig = require(Shared.Config.EconomyConfig)
local Weighted = require(Shared.Util.Weighted)
local Types = require(Shared.Types)

local AnimalService = {}

-- One stream for rewards. Seeded from the clock so two servers do not share a
-- sequence, and kept in one place so the odds are auditable.
local rng = Random.new(os.clock() * 1e6 % 2 ^ 31)

-- Rarer ice pushes weight up the rarity ladder. A boost of 1 roughly doubles
-- the chance of each step above Common, rather than deleting the low tiers.
local function rarityWeightsFor(zone: ZoneConfig.Zone, ice: IceConfig.IceType): Weighted.WeightMap
	local weights = Weighted.scale(AnimalConfig.RarityWeights, zone.rarityMultipliers)

	-- A floor removes the tiers this ice can never produce, so a Golden block
	-- cannot hand back a Mouse no matter how the dice fall.
	local floorIndex = 1
	if ice.rarityFloor then
		for index, rarity in ipairs(AnimalConfig.RarityOrder) do
			if rarity == ice.rarityFloor then
				floorIndex = index
				break
			end
		end
	end

	for tierIndex, rarity in ipairs(AnimalConfig.RarityOrder) do
		if tierIndex < floorIndex then
			weights[rarity] = 0
		else
			weights[rarity] = weights[rarity] * (1 + ice.rarityBoost * (tierIndex - 1))
		end
	end

	-- If a zone's multipliers zeroed everything above the floor, fall back to
	-- the floor tier itself rather than returning no rarity at all.
	local total = 0
	for _, w in pairs(weights) do
		total += w
	end
	if total <= 0 then
		weights[AnimalConfig.RarityOrder[floorIndex]] = 1
	end

	return weights
end

-- Species of a rarity that this zone actually contains.
local function speciesFor(zone: ZoneConfig.Zone, rarity: string): { string }
	local all = AnimalConfig.SpeciesByRarity[rarity] or {}
	if not zone.speciesPool then
		return all
	end

	local allowed: { [string]: boolean } = {}
	for _, id in ipairs(zone.speciesPool) do
		allowed[id] = true
	end

	local filtered: { string } = {}
	for _, id in ipairs(all) do
		if allowed[id] then
			table.insert(filtered, id)
		end
	end
	-- A zone that lists no species of this rarity falls back to the full set,
	-- so a config gap can never produce a nil reward.
	return if #filtered > 0 then filtered else all
end

local function rollWeight(species: AnimalConfig.Species): number
	-- Biased low: a heavy specimen should feel like a find, not the average.
	local t = rng:NextNumber() ^ 1.85
	local weight = species.weightMin + (species.weightMax - species.weightMin) * t
	return math.floor(weight * 100 + 0.5) / 100
end

local function rollMutation(): string
	local weights: Weighted.WeightMap = {}
	for _, mutation in ipairs(AnimalConfig.Mutations) do
		weights[mutation.id] = mutation.weight
	end
	return Weighted.pick(weights, rng) or "Normal"
end

-- How rare this animal is, as a 1-in-N.
--
-- Computed from the BASE rarity table and the full species list, not from the
-- zone and ice the player happened to be standing in front of. That is a
-- deliberate choice and it is worth saying why, because the other reading is
-- the obvious one.
--
-- Per-ice odds -- "how likely was this, given that you melted a Golden
-- block" -- are mathematically the truer answer to "what were the chances",
-- and they are useless. Measured over four hundred rolls, Golden ice returned
-- results as likely as 1 in 1 and Ancient as likely as 1 in 3, because
-- expensive ice exists precisely to guarantee a good tier. The better the ice,
-- the smaller the number: the reveal would deflate exactly when the player had
-- spent the most to reach it.
--
-- So the number is a property of the ANIMAL: how rare a Snow Leopard is in
-- this game, full stop. It does not move with where you found it, two players
-- comparing the same species always see the same figure, and better ice makes
-- big numbers appear more often rather than making every number smaller.
-- It is still an honest count, derived from the same tables the roll uses.
local function oneInFor(rarity: string, mutation: string): number
	local total = 0
	for _, w in pairs(AnimalConfig.RarityWeights) do
		total += w
	end
	if total <= 0 then
		return 1
	end

	local chance = (AnimalConfig.RarityWeights[rarity] or 0) / total

	-- Species inside a tier are picked uniformly.
	local pool = AnimalConfig.SpeciesByRarity[rarity] or {}
	if #pool > 0 then
		chance *= 1 / #pool
	end

	-- The mutation counts. A Golden Penguin really is twenty-five times rarer
	-- than a plain one, and the number should say so.
	local mutationTotal, mutationWeight = 0, 0
	for _, m in ipairs(AnimalConfig.Mutations) do
		mutationTotal += m.weight
		if m.id == mutation then
			mutationWeight = m.weight
		end
	end
	if mutationTotal > 0 and mutationWeight > 0 then
		chance *= mutationWeight / mutationTotal
	end

	if chance <= 0 then
		return 1
	end
	return math.max(1, math.floor(1 / chance + 0.5))
end

AnimalService.oneInFor = oneInFor

-- The only way an animal comes into existence.
function AnimalService.roll(zoneId: string, iceTypeId: string, eventOrigin: string?): Types.AnimalRecord?
	local zone = ZoneConfig.get(zoneId)
	local ice = IceConfig.get(iceTypeId)
	if not zone or not ice then
		warn(`[AnimalService] roll with unknown zone '{zoneId}' or ice '{iceTypeId}'`)
		return nil
	end

	local rarity = Weighted.pick(rarityWeightsFor(zone, ice), rng)
	if not rarity then
		return nil
	end

	local speciesId = Weighted.pickList(speciesFor(zone, rarity), rng)
	if not speciesId then
		return nil
	end

	local species = AnimalConfig.get(speciesId)
	if not species then
		return nil
	end

	local weight = rollWeight(species)
	local mutation = rollMutation()
	local fraction = AnimalConfig.weightFraction(species, weight)

	return {
		uid = HttpService:GenerateGUID(false),
		species = speciesId,
		rarity = species.rarity,
		weight = weight,
		mutation = mutation,
		-- Visual scale tracks weight, so a 700 kg bear reads bigger than a cub.
		scale = 0.82 + fraction * 0.55,
		oneIn = oneInFor(species.rarity, mutation),
		value = EconomyConfig.sellValue(speciesId, weight, mutation, iceTypeId),
		income = EconomyConfig.passiveRate(speciesId, weight, mutation, iceTypeId),
		caughtAt = os.time(),
		zone = zoneId,
		iceType = iceTypeId,
		locked = false,
		-- Caught in the deep map: worth nothing until it is carried home.
		unstable = zone.deep == true,
		eventOrigin = eventOrigin,
	}
end

-- Build a specific server-authoritative animal (used by TutorialService for
-- the player's guaranteed first discovery, never callable by clients).
function AnimalService.createGuaranteed(
	speciesId: string,
	mutationId: string,
	weightFraction: number,
	zoneId: string,
	iceTypeId: string
): Types.AnimalRecord?
	local species = AnimalConfig.get(speciesId)
	if not species then
		return nil
	end
	local f = math.clamp(weightFraction, 0, 1)
	local weight = math.floor((species.weightMin + (species.weightMax - species.weightMin) * f) * 100 + 0.5) / 100
	local mutation = mutationId or "Normal"
	return {
		uid = HttpService:GenerateGUID(false),
		species = speciesId,
		rarity = species.rarity,
		weight = weight,
		mutation = mutation,
		scale = 0.82 + f * 0.55,
		oneIn = oneInFor(species.rarity, mutation),
		value = EconomyConfig.sellValue(speciesId, weight, mutation, iceTypeId),
		income = EconomyConfig.passiveRate(speciesId, weight, mutation, iceTypeId),
		caughtAt = os.time(),
		zone = zoneId,
		iceType = iceTypeId,
		locked = false,
		unstable = false,
	}
end

-- Peek at what a zone/ice pair can produce, for the UI and for balance tests.
function AnimalService.odds(zoneId: string, iceTypeId: string): Weighted.WeightMap
	local zone = ZoneConfig.get(zoneId)
	local ice = IceConfig.get(iceTypeId)
	if not zone or not ice then
		return {}
	end
	return Weighted.percentages(rarityWeightsFor(zone, ice))
end

return AnimalService
