--!strict
-- IndexConfig
-- Defines zone species checklists, native zone origins, and Frost Token
-- collection milestones for the Animal Index. Rewards are balanced against
-- EconomyConfig.TOKEN_REWARDS (4..40 per event) and actual zone species counts.

local AnimalConfig = require(script.Parent.AnimalConfig)
local ZoneConfig = require(script.Parent.ZoneConfig)

local IndexConfig = {}

export type Milestone = {
	id: string,
	zoneId: string,       -- ZoneConfig id
	title: string,
	required: number,     -- distinct species discovered in this zone
	rewardTokens: number,
}

local rarityRank: { [string]: number } = {}
for i, r in ipairs(AnimalConfig.RarityOrder) do
	rarityRank[r] = i
end

-- Build ordered list of all species ids (sorted by rarity, then name)
local allSpecies: { string } = {}
for id in pairs(AnimalConfig.Species) do
	table.insert(allSpecies, id)
end
table.sort(allSpecies, function(a, b)
	local sa = AnimalConfig.Species[a]
	local sb = AnimalConfig.Species[b]
	local ra = rarityRank[sa.rarity] or 1
	local rb = rarityRank[sb.rarity] or 1
	if ra ~= rb then
		return ra < rb
	end
	return sa.name < sb.name
end)
IndexConfig.AllSpecies = allSpecies

-- Zone -> ordered species list, plus species -> native zone & all zones
local zoneSpecies: { [string]: { string } } = {}
local nativeZone: { [string]: string } = {}
local speciesZones: { [string]: { string } } = {}

for _, zoneId in ipairs(ZoneConfig.Order) do
	local zone = ZoneConfig.get(zoneId)
	if not zone then
		continue
	end
	local list: { string } = {}
	if zone.speciesPool then
		for _, sid in ipairs(zone.speciesPool) do
			if AnimalConfig.Species[sid] then
				table.insert(list, sid)
			end
		end
	else
		for _, sid in ipairs(allSpecies) do
			table.insert(list, sid)
		end
	end
	table.sort(list, function(a, b)
		local sa = AnimalConfig.Species[a]
		local sb = AnimalConfig.Species[b]
		local ra = rarityRank[sa.rarity] or 1
		local rb = rarityRank[sb.rarity] or 1
		if ra ~= rb then
			return ra < rb
		end
		return sa.name < sb.name
	end)
	zoneSpecies[zoneId] = list
	for _, sid in ipairs(list) do
		if not nativeZone[sid] then
			nativeZone[sid] = zoneId
		end
		speciesZones[sid] = speciesZones[sid] or {}
		table.insert(speciesZones[sid], zoneId)
	end
end

IndexConfig.ZoneSpecies = zoneSpecies
IndexConfig.NativeZone = nativeZone
IndexConfig.SpeciesZones = speciesZones

-- Balanced Frost Token milestones per zone (halfway + full zone completion)
local ZONE_REWARDS: { [string]: { half: number, full: number } } = {
	SnowyMeadow  = { half = 5,  full = 15 },
	FrozenLake   = { half = 8,  full = 25 },
	GlacierCaves = { half = 12, full = 35 },
	DeepHollow   = { half = 15, full = 60 },
}

local milestones: { Milestone } = {}
local milestonesById: { [string]: Milestone } = {}
local milestonesByZone: { [string]: { Milestone } } = {}

for _, zoneId in ipairs(ZoneConfig.Order) do
	local zone = ZoneConfig.get(zoneId)
	local pool = zoneSpecies[zoneId] or {}
	local rewards = ZONE_REWARDS[zoneId] or { half = 5, full = 15 }
	local total = #pool
	local halfCount = math.max(1, math.ceil(total * 0.5))
	local zName = if zone then zone.name else zoneId

	local list: { Milestone } = {}
	local halfM: Milestone = {
		id = `half_{zoneId}`,
		zoneId = zoneId,
		title = `Discover {halfCount} {zName} species`,
		required = halfCount,
		rewardTokens = rewards.half,
	}
	local fullM: Milestone = {
		id = `zone_{zoneId}`,
		zoneId = zoneId,
		title = `Discover every {zName} species`,
		required = total,
		rewardTokens = rewards.full,
	}
	table.insert(list, halfM)
	table.insert(list, fullM)
	milestonesByZone[zoneId] = list
	for _, m in ipairs(list) do
		table.insert(milestones, m)
		milestonesById[m.id] = m
	end
end

IndexConfig.Milestones = milestones
IndexConfig.MilestonesById = milestonesById
IndexConfig.MilestonesByZone = milestonesByZone

function IndexConfig.countDiscoveredInZone(zoneId: string, indexRecords: { [string]: any }?): (number, number)
	local pool = zoneSpecies[zoneId] or {}
	local found = 0
	if indexRecords then
		for _, sid in ipairs(pool) do
			local rec = indexRecords[sid]
			if rec and (rec.count or 0) > 0 then
				found += 1
			end
		end
	end
	return found, #pool
end

function IndexConfig.countTotalDiscovered(indexRecords: { [string]: any }?): (number, number)
	local found = 0
	if indexRecords then
		for _, sid in ipairs(allSpecies) do
			local rec = indexRecords[sid]
			if rec and (rec.count or 0) > 0 then
				found += 1
			end
		end
	end
	return found, #allSpecies
end

function IndexConfig.countClaimable(indexRecords: { [string]: any }?, claimed: { [string]: boolean }?): number
	local ready = 0
	for _, m in ipairs(milestones) do
		if not (claimed and claimed[m.id]) then
			local found = IndexConfig.countDiscoveredInZone(m.zoneId, indexRecords)
			if found >= m.required then
				ready += 1
			end
		end
	end
	return ready
end

return IndexConfig
