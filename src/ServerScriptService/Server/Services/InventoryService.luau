--!strict
-- InventoryService
-- Holds rescued animals and sells them.
--
-- A sell price is always recomputed from the stored record. The `value` field
-- on a record is a display snapshot from the moment of capture; it is never
-- what gets paid, and a client-supplied price is never read at all.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared.Types)
local EconomyConfig = require(Shared.Config.EconomyConfig)

local PlayerDataService = require(script.Parent.PlayerDataService)
local EconomyService = require(script.Parent.EconomyService)
local IndexService = require(script.Parent.IndexService)
local RemoteManager = require(script.Parent.Parent.RemoteManager)

local InventoryService = {}

-- How many animals fit in the bag.
--
-- The cap is the point of the bag. At 250 a player never had to choose: every
-- animal they ever found simply accumulated, and selling was something you did
-- when you wanted coins rather than something the game ever asked of you. A
-- small bag turns every rescue into the same small question -- is this one
-- better than the worst thing I am carrying.
--
-- Placed animals count: a plot is where a keeper lives, not extra storage.
local MAX_INVENTORY = EconomyConfig.BAG_CAPACITY

function InventoryService.capacity(): number
	return MAX_INVENTORY
end

-- True when one more animal will not fit.
function InventoryService.isFull(player: Player): boolean
	local profile = PlayerDataService.get(player)
	return profile ~= nil and #profile.inventory >= MAX_INVENTORY
end

-- How many unstable animals the player is carrying out of the Deep Hollow.
function InventoryService.satchelCount(player: Player): number
	local profile = PlayerDataService.get(player)
	if not profile then
		return 0
	end
	local count = 0
	for _, record in ipairs(profile.inventory) do
		if record.unstable then
			count += 1
		end
	end
	return count
end

-- Walking home through the portal makes everything you carried real.
function InventoryService.thaw(player: Player): number
	local profile = PlayerDataService.get(player)
	if not profile then
		return 0
	end

	-- Collect this trip's catch first. Applying the bonus by scanning for
	-- DeepHollow records would also re-reward everything banked on earlier
	-- trips, which would compound every time the player walked through.
	local thawed = {}
	for _, record in ipairs(profile.inventory) do
		if record.unstable then
			record.unstable = nil
			table.insert(thawed, record)
		end
	end

	if #thawed == 0 then
		return 0
	end

	-- A full satchel is worth more than one trip per animal, so the risk of
	-- staying out longer has an upside to weigh against it.
	if #thawed >= EconomyConfig.Expedition.satchelSize then
		for _, record in ipairs(thawed) do
			-- Stored as a multiplier on the record, because the sell price is
			-- recomputed from species and weight at the counter. Editing the
			-- displayed `value` alone would be a bonus the player never gets.
			record.bonus = (record.bonus or 1) * EconomyConfig.Expedition.thawBonus
			record.value = math.floor(record.value * EconomyConfig.Expedition.thawBonus)
			record.income = (record.income or 0) * EconomyConfig.Expedition.thawBonus
		end
	end

	PlayerDataService.replicate(player)
	return #thawed
end

local function findIndex(profile: Types.Profile, uid: string): number?
	for i, record in ipairs(profile.inventory) do
		if record.uid == uid then
			return i
		end
	end
	return nil
end

local function isPlaced(profile: Types.Profile, uid: string): boolean
	for _, placed in ipairs(profile.sanctuary) do
		if placed == uid then
			return true
		end
	end
	return false
end

function InventoryService.add(player: Player, record: Types.AnimalRecord): (boolean, Types.DiscoverySummary?)
	local profile = PlayerDataService.get(player)
	if not profile then
		return false, nil
	end
	if #profile.inventory >= MAX_INVENTORY then
		-- IceService refuses to melt at this point, so reaching here means a
		-- reward arrived by some other route. Say so rather than drop it
		-- quietly.
		RemoteManager.event("Notify"):FireClient(player,
			`Bag full at {MAX_INVENTORY}. Sell or place something first.`, "warn")
		return false, nil
	end

	table.insert(profile.inventory, record)
	local discovery = IndexService.recordDiscovery(player, record)
	profile.stats.animalsFound += 1
	PlayerDataService.replicate(player)
	return true, discovery
end

-- Sell one animal. Returns the coins paid, or 0 if nothing was sold.
function InventoryService.sell(player: Player, uid: string): number
	local profile = PlayerDataService.get(player)
	if not profile or type(uid) ~= "string" then
		return 0
	end

	local index = findIndex(profile, uid)
	if not index then
		return 0
	end

	local record = profile.inventory[index]
	if record.locked then
		RemoteManager.event("Notify"):FireClient(player, "That one is locked.", "warn")
		return 0
	end
	if isPlaced(profile, uid) then
		RemoteManager.event("Notify"):FireClient(player, "Take it out of your Sanctuary first.", "warn")
		return 0
	end
	if player:GetAttribute("CarriedPet") == uid then
		RemoteManager.event("Notify"):FireClient(player, "Put it down before selling it.", "warn")
		return 0
	end
	if record.unstable then
		RemoteManager.event("Notify"):FireClient(player, "Still frozen. Carry it home through the portal first.", "warn")
		return 0
	end

	-- Recomputed here, from the stored record, every time.
	local price = math.floor(
		EconomyConfig.sellValue(record.species, record.weight, record.mutation, record.iceType)
		* (record.bonus or 1)
	)

	-- Remove before paying, so a yield could not sell the same animal twice.
	table.remove(profile.inventory, index)
	EconomyService.addCoins(player, price, "sell:" .. record.species)
	return price
end

-- Sell everything unlocked, optionally only one rarity.
function InventoryService.sellAll(player: Player, rarityFilter: string?): (number, number)
	local profile = PlayerDataService.get(player)
	if not profile then
		return 0, 0
	end
	if rarityFilter ~= nil and type(rarityFilter) ~= "string" then
		return 0, 0
	end

	local total, count = 0, 0
	for i = #profile.inventory, 1, -1 do
		local record = profile.inventory[i]
		local matches = rarityFilter == nil or record.rarity == rarityFilter
		if matches and not record.locked and not record.unstable and not isPlaced(profile, record.uid)
			and player:GetAttribute("CarriedPet") ~= record.uid then
			total += math.floor(
				EconomyConfig.sellValue(record.species, record.weight, record.mutation, record.iceType)
				* (record.bonus or 1)
			)
			count += 1
			table.remove(profile.inventory, i)
		end
	end

	if total > 0 then
		EconomyService.addCoins(player, total, "sellAll")
	end
	return total, count
end

-- Sell the animals a player ticked in the Sell window and confirmed.
--
-- The list is only a set of uids to consider. Each one is looked up in the
-- server's own inventory and checked exactly as a single sale is: locked,
-- placed and still-frozen animals are skipped, unknown uids are ignored, and a
-- uid listed twice can only be found once because it is removed before payment.
function InventoryService.sellMany(player: Player, uids: any): (number, number)
	local profile = PlayerDataService.get(player)
	if not profile or type(uids) ~= "table" then
		return 0, 0
	end

	local wanted: { [string]: boolean } = {}
	local seen = 0
	for _, uid in ipairs(uids) do
		seen += 1
		if seen > MAX_INVENTORY then
			break
		end
		if type(uid) == "string" and #uid <= 64 then
			wanted[uid] = true
		end
	end

	local total, count = 0, 0
	for i = #profile.inventory, 1, -1 do
		local record = profile.inventory[i]
		if wanted[record.uid] and not record.locked and not record.unstable and not isPlaced(profile, record.uid)
			and player:GetAttribute("CarriedPet") ~= record.uid then
			total += math.floor(
				EconomyConfig.sellValue(record.species, record.weight, record.mutation, record.iceType)
				* (record.bonus or 1)
			)
			count += 1
			table.remove(profile.inventory, i)
		end
	end

	if total > 0 then
		EconomyService.addCoins(player, total, "sellMany")
	end
	return total, count
end

function InventoryService.toggleLock(player: Player, uid: string): boolean
	local profile = PlayerDataService.get(player)
	if not profile or type(uid) ~= "string" then
		return false
	end
	local index = findIndex(profile, uid)
	if not index then
		return false
	end
	profile.inventory[index].locked = not profile.inventory[index].locked
	PlayerDataService.replicate(player)
	return true
end

function InventoryService.start()
	RemoteManager.event("SellAnimal").OnServerEvent:Connect(function(player, uid)
		local paid = InventoryService.sell(player, uid :: any)
		if paid > 0 then
			RemoteManager.event("Notify"):FireClient(player, `Sold for {paid} coins.`, "good")
		end
	end)

	RemoteManager.event("SellAll").OnServerEvent:Connect(function(player, rarityFilter)
		local total, count = InventoryService.sellAll(player, rarityFilter :: any)
		if count > 0 then
			RemoteManager.event("Notify"):FireClient(player, `Sold {count} for {total} coins.`, "good")
		end
	end)

	RemoteManager.event("SellMany").OnServerEvent:Connect(function(player, uids)
		local total, count = InventoryService.sellMany(player, uids)
		if count > 0 then
			RemoteManager.event("Notify"):FireClient(player,
				`Sold {count} pet{if count == 1 then "" else "s"} for {total} coins.`, "good")
		end
	end)

	RemoteManager.event("ToggleLock").OnServerEvent:Connect(function(player, uid)
		InventoryService.toggleLock(player, uid :: any)
	end)
end

return InventoryService
