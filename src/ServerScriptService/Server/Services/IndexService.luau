--!strict
-- IndexService
-- Server-authoritative Animal Index tracking & Frost Token milestone rewards.
-- Persists species discoveries, discovered mutations, largest personal weight
-- records, and idempotent milestone reward claims even after animals are sold.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared.Types)
local AnimalConfig = require(Shared.Config.AnimalConfig)
local IndexConfig = require(Shared.Config.IndexConfig)

local PlayerDataService = require(script.Parent.PlayerDataService)
local RemoteManager = require(script.Parent.Parent.RemoteManager)

local IndexService = {}

-- Records a newly acquired animal into the player's persistent Animal Index
-- and returns an accurate DiscoverySummary (so the client only shows
-- "New Animal Discovered!" when the species is genuinely brand new).
function IndexService.recordDiscovery(player: Player, record: Types.AnimalRecord): Types.DiscoverySummary?
	local profile = PlayerDataService.get(player)
	if not profile or not AnimalConfig.get(record.species) then
		return nil
	end

	local records = profile.indexRecords
	local existing = records[record.species]
	local mutation = record.mutation or "Normal"

	-- Snapshot milestone eligibility before recording this catch
	local beforeReady: { [string]: boolean } = {}
	for _, m in ipairs(IndexConfig.Milestones) do
		if not profile.claimedIndexMilestones[m.id] then
			local found = IndexConfig.countDiscoveredInZone(m.zoneId, records)
			if found >= m.required then
				beforeReady[m.id] = true
			end
		end
	end

	local isNewSpecies = existing == nil or existing.count == 0
	local isNewMutation = false
	local isWeightRecord = false
	local previousWeight: number? = nil

	if not existing then
		records[record.species] = {
			count = 1,
			maxWeight = record.weight,
			mutations = { [mutation] = true },
			firstDiscoveredAt = record.caughtAt or os.time(),
		}
		if mutation ~= "Normal" then
			isNewMutation = true
		end
	else
		existing.count += 1
		if mutation ~= "Normal" and not existing.mutations[mutation] then
			isNewMutation = true
		end
		existing.mutations[mutation] = true

		if existing.maxWeight > 0 and record.weight > existing.maxWeight then
			isWeightRecord = true
			previousWeight = existing.maxWeight
			existing.maxWeight = record.weight
		elseif record.weight > existing.maxWeight then
			-- Returning player who had species count from legacy profile.index without weight recorded
			existing.maxWeight = record.weight
		end
	end

	-- Keep legacy profile.index in sync
	profile.index[record.species] = records[record.species].count

	-- Check if any milestone just became newly claimable
	local unlocked: { { id: string, title: string, rewardTokens: number } } = {}
	if isNewSpecies then
		for _, m in ipairs(IndexConfig.Milestones) do
			if not profile.claimedIndexMilestones[m.id] and not beforeReady[m.id] then
				local found = IndexConfig.countDiscoveredInZone(m.zoneId, records)
				if found >= m.required then
					table.insert(unlocked, {
						id = m.id,
						title = m.title,
						rewardTokens = m.rewardTokens,
					})
				end
			end
		end
	end

	return {
		isNewSpecies = isNewSpecies,
		isNewMutation = isNewMutation,
		isWeightRecord = isWeightRecord,
		previousWeight = previousWeight,
		unlockedMilestones = if #unlocked > 0 then unlocked else nil,
	}
end

-- Server-validated, idempotent Frost Token reward claim for a completed milestone.
function IndexService.claimMilestone(player: Player, milestoneId: any): boolean
	if type(milestoneId) ~= "string" then
		return false
	end
	local profile = PlayerDataService.get(player)
	if not profile then
		return false
	end
	local milestone = IndexConfig.MilestonesById[milestoneId]
	if not milestone then
		return false
	end
	if profile.claimedIndexMilestones[milestoneId] then
		RemoteManager.event("Notify"):FireClient(player, "Milestone reward already claimed.", "warn")
		return false
	end

	local found = IndexConfig.countDiscoveredInZone(milestone.zoneId, profile.indexRecords)
	if found < milestone.required then
		RemoteManager.event("Notify"):FireClient(player, `Discover {milestone.required - found} more species in this zone first.`, "warn")
		return false
	end

	-- Mark claimed before granting tokens (idempotent against any yield)
	profile.claimedIndexMilestones[milestoneId] = true
	profile.tokens += milestone.rewardTokens
	PlayerDataService.replicate(player)

	RemoteManager.event("IndexMilestoneClaimed"):FireClient(player, milestone.id, milestone.title, milestone.rewardTokens)
	RemoteManager.event("Notify"):FireClient(player, `+{milestone.rewardTokens} Frost Tokens — {milestone.title}!`, "good")
	return true
end

function IndexService.start()
	RemoteManager.event("ClaimIndexMilestone").OnServerEvent:Connect(function(player, milestoneId)
		IndexService.claimMilestone(player, milestoneId)
	end)
end

return IndexService
