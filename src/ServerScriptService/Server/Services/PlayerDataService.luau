--!strict
-- PlayerDataService
-- Owns every player's profile: load, session lock, validate, autosave, and save
-- on leave and on shutdown.
--
-- The rule that matters most: a profile that FAILED to load is never saved.
-- A player whose data store read errored plays on a throwaway profile and is
-- told so, rather than having their real save overwritten with defaults.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared.Types)
local EconomyConfig = require(Shared.Config.EconomyConfig)
local ToolConfig = require(Shared.Config.ToolConfig)
local ZoneConfig = require(Shared.Config.ZoneConfig)
local AnimalConfig = require(Shared.Config.AnimalConfig)
local TutorialConfig = require(Shared.Config.TutorialConfig)
local GuardianConfig = require(Shared.Config.GuardianConfig)

local AnimalService = require(script.Parent.AnimalService)
local RemoteManager = require(script.Parent.Parent.RemoteManager)

local PlayerDataService = {}

local SCHEMA = 1
local STORE_NAME = "MeltIce_Profiles_v1"
-- User id in the key, in a fixed pattern, so right-to-be-forgotten deletion can
-- be automated from the Creator Hub with the template User_{UserId}.
local function keyFor(userId: number): string
	return `User_{userId}`
end

local AUTOSAVE_INTERVAL = 100
-- A lock older than this belonged to a server that died without releasing it.
-- A live session refreshes it on every autosave, so the window only has to be
-- comfortably longer than AUTOSAVE_INTERVAL. Twenty minutes meant a player
-- whose server crashed was locked out of their own save for twenty minutes.
local LOCK_STALE_AFTER = 300
local LOAD_ATTEMPTS = 4

local store = DataStoreService:GetDataStore(STORE_NAME)
-- In Studio game.JobId is empty. Using a timestamp here gave every playtest a
-- new identity, so each run was locked out by the previous run's lock for the
-- full stale window -- a silent 30 second stall and then a temporary profile.
-- Studio only ever runs one server for a place, so keying it to the place makes
-- a restart reclaim its own lock, while live servers keep real JobIds.
local jobId = if game.JobId ~= "" then game.JobId else `studio-{game.PlaceId}`

type Session = {
	profile: Types.Profile,
	loaded: boolean,        -- false = read failed, do not save
	dirty: boolean,
	joinedAt: number,
	saving: boolean,
}

local sessions: { [Player]: Session } = {}
local shuttingDown = false

-- A brand new profile. Also the shape every loaded profile is reconciled to.
local function defaultProfile(): Types.Profile
	local zones: { [string]: boolean } = {}
	for _, zoneId in ipairs(ZoneConfig.DEFAULT_UNLOCKED) do
		zones[zoneId] = true
	end
	return {
		schema = SCHEMA,
		coins = EconomyConfig.STARTING_COINS,
		tokens = EconomyConfig.STARTING_TOKENS,
		ownedTools = { [ToolConfig.STARTER_TOOL] = true },
		equippedTool = ToolConfig.STARTER_TOOL,
		inventory = {},
		sanctuary = {},
		sanctuarySlots = EconomyConfig.SANCTUARY_START_SLOTS,
		plotIndex = 0,
		unlockedZones = zones,
		unlockedDens = {},
		defeatedGuardians = {},
		index = {},
		indexRecords = {},
		claimedIndexMilestones = {},
		stats = {
			iceMelted = 0,
			animalsFound = 0,
			coinsEarned = 0,
			coinsSpent = 0,
			playtime = 0,
			firstJoin = os.time(),
		},
		settings = { music = true, sfx = true, lowEffects = false },
		tutorial = {
			step = "Welcome",
			completed = false,
			firstAnimalClaimed = false,
			completionRewardClaimed = false,
		},
	}
end

-- Reconcile fills in anything a newer build added, and drops nothing. Loaded
-- data is treated as hostile: every field is type-checked before it is kept.
local function reconcile(raw: any): Types.Profile
	local base = defaultProfile()
	if type(raw) ~= "table" then
		return base
	end

	local function num(value: any, fallback: number, min: number?): number
		if type(value) ~= "number" or value ~= value or value == math.huge then
			return fallback
		end
		return math.max(min or 0, value)
	end

	base.coins = num(raw.coins, base.coins)
	base.tokens = num(raw.tokens, base.tokens)
	base.sanctuarySlots = math.clamp(
		num(raw.sanctuarySlots, base.sanctuarySlots),
		EconomyConfig.SANCTUARY_START_SLOTS,
		EconomyConfig.SANCTUARY_MAX_SLOTS
	)

	if type(raw.ownedTools) == "table" then
		for toolId, owned in pairs(raw.ownedTools) do
			if owned == true and ToolConfig.get(toolId) then
				base.ownedTools[toolId] = true
			end
		end
	end

	if type(raw.equippedTool) == "string" and base.ownedTools[raw.equippedTool] then
		base.equippedTool = raw.equippedTool
	end

	if type(raw.inventory) == "table" then
		for _, record in ipairs(raw.inventory) do
			if type(record) == "table"
				and type(record.uid) == "string"
				and type(record.species) == "string"
				and type(record.weight) == "number"
			then
				-- Migration, and the reason it is done here rather than
				-- trusted from the save: derived numbers are recomputed from
				-- today's config every load. An animal saved before `income`
				-- existed would otherwise sit on a plot earning nothing
				-- forever, and a balance change would never reach the
				-- animals players already own.
				local mutation = if type(record.mutation) == "string" then record.mutation else "Normal"
				record.mutation = mutation
				record.locked = record.locked == true
				local bonus = if type(record.bonus) == "number" then record.bonus else 1
				record.value = math.floor(
					EconomyConfig.sellValue(record.species, record.weight, mutation, record.iceType) * bonus
				)
				record.income =
					EconomyConfig.passiveRate(record.species, record.weight, mutation, record.iceType) * bonus

				-- Odds, recomputed the same way. They depend only on the species
				-- and the mutation, both of which every saved record already
				-- has, so an animal caught before this field existed gets its
				-- number back rather than showing nothing.
				local species = AnimalConfig.get(record.species)
				if species then
					record.rarity = species.rarity
					record.oneIn = AnimalService.oneInFor(species.rarity, mutation)
				end

				table.insert(base.inventory, record)
			end
		end
	end

	-- plotIndex is a seat in this server's ring, not a saved possession: it is
	-- handed out fresh on every join, so it is deliberately not reconciled.

	if type(raw.sanctuary) == "table" then
		-- A placement is only meaningful if the animal is still owned and is
		-- placed once. A stale uid would hold a slot that nothing stands in.
		local owned: { [string]: boolean } = {}
		for _, record in ipairs(base.inventory) do
			owned[record.uid] = true
		end
		local seen: { [string]: boolean } = {}
		for _, uid in ipairs(raw.sanctuary) do
			if type(uid) == "string" and owned[uid] and not seen[uid]
				and #base.sanctuary < base.sanctuarySlots
			then
				seen[uid] = true
				table.insert(base.sanctuary, uid)
			end
		end
	end

	if type(raw.unlockedZones) == "table" then
		for zoneId, unlocked in pairs(raw.unlockedZones) do
			if unlocked == true and ZoneConfig.get(zoneId) then
				base.unlockedZones[zoneId] = true
			end
		end
	end

	if type(raw.unlockedDens) == "table" then
		for guardianId, unlocked in pairs(raw.unlockedDens) do
			if unlocked == true and GuardianConfig.get(guardianId) then
				base.unlockedDens[guardianId] = true
			end
		end
	else
		-- Returning players who unlocked a zone before guardian dens existed keep
		-- access to that guardian's den without paying twice.
		for _, g in pairs(GuardianConfig.Guardians) do
			if base.unlockedZones[g.unlocksZone] then
				base.unlockedDens[g.id] = true
			end
		end
	end

	if type(raw.defeatedGuardians) == "table" then
		for guardianId, defeated in pairs(raw.defeatedGuardians) do
			if defeated == true and GuardianConfig.get(guardianId) then
				base.defeatedGuardians[guardianId] = true
			end
		end
	end

	if type(raw.index) == "table" then
		for speciesId, count in pairs(raw.index) do
			if type(speciesId) == "string" and type(count) == "number" and AnimalConfig.get(speciesId) then
				base.index[speciesId] = math.max(0, math.floor(count))
			end
		end
	end

	-- Reconcile persisted rich Animal Index records
	if type(raw.indexRecords) == "table" then
		for speciesId, entry in pairs(raw.indexRecords) do
			if type(speciesId) == "string" and type(entry) == "table" and AnimalConfig.get(speciesId) then
				local mutations: { [string]: boolean } = {}
				if type(entry.mutations) == "table" then
					for mutId, has in pairs(entry.mutations) do
						if type(mutId) == "string" and has == true and AnimalConfig.mutation(mutId) then
							mutations[mutId] = true
						end
					end
				end
				local cnt = math.max(0, math.floor(num(entry.count, 0)))
				if cnt > 0 then
					base.indexRecords[speciesId] = {
						count = cnt,
						maxWeight = num(entry.maxWeight, 0),
						mutations = mutations,
						firstDiscoveredAt = num(entry.firstDiscoveredAt, os.time()),
					}
					base.index[speciesId] = math.max(base.index[speciesId] or 0, cnt)
				end
			end
		end
	end

	-- Backfill verified discoveries for returning players from existing profile.index & owned inventory
	-- (Never fabricates unverified history: only records species/weights/mutations actually present.)
	for speciesId, count in pairs(base.index) do
		if count > 0 and AnimalConfig.get(speciesId) and not base.indexRecords[speciesId] then
			base.indexRecords[speciesId] = {
				count = count,
				maxWeight = 0,
				mutations = { Normal = true },
				firstDiscoveredAt = base.stats.firstJoin or os.time(),
			}
		end
	end
	for _, record in ipairs(base.inventory) do
		if AnimalConfig.get(record.species) then
			local entry = base.indexRecords[record.species]
			if not entry then
				entry = {
					count = 1,
					maxWeight = record.weight,
					mutations = { [record.mutation or "Normal"] = true },
					firstDiscoveredAt = record.caughtAt or os.time(),
				}
				base.indexRecords[record.species] = entry
			else
				if record.weight > entry.maxWeight then
					entry.maxWeight = record.weight
				end
				entry.mutations[record.mutation or "Normal"] = true
			end
			base.index[record.species] = math.max(base.index[record.species] or 0, entry.count)
		end
	end

	if type(raw.claimedIndexMilestones) == "table" then
		for milestoneId, claimed in pairs(raw.claimedIndexMilestones) do
			if type(milestoneId) == "string" and claimed == true then
				base.claimedIndexMilestones[milestoneId] = true
			end
		end
	end

	if type(raw.stats) == "table" then
		for key, fallback in pairs(base.stats) do
			base.stats[key] = num((raw.stats :: any)[key], fallback)
		end
	end

	if type(raw.settings) == "table" then
		for key, fallback in pairs(base.settings) do
			local value = (raw.settings :: any)[key]
			base.settings[key] = if type(value) == "boolean" then value else fallback
		end
	end

	if type(raw.tutorial) == "table" then
		local t = raw.tutorial
		local step = if type(t.step) == "string" and TutorialConfig.STEP_INDEX[t.step] then t.step else "Welcome"
		base.tutorial = {
			step = step,
			completed = t.completed == true or step == "Completed",
			firstAnimalClaimed = t.firstAnimalClaimed == true,
			completionRewardClaimed = t.completionRewardClaimed == true,
		}
	elseif base.stats.iceMelted > 0 or #base.inventory > 0 or #base.sanctuary > 0 then
		-- Existing returning player from before the tutorial existed: never force onboarding.
		base.tutorial = {
			step = "Completed",
			completed = true,
			firstAnimalClaimed = true,
			completionRewardClaimed = true,
		}
	end

	return base
end

-- Take the session lock and read the profile in one UpdateAsync, so two servers
-- cannot both believe they own the same player.
local function acquire(userId: number): (Types.Profile?, boolean)
	local key = keyFor(userId)

	for attempt = 1, LOAD_ATTEMPTS do
		-- Set by the transform when another server holds the lock, so a blocked
		-- load is distinguishable from a store error. Without this the retry
		-- loop was completely silent and the fallback looked unexplained.
		local heldBy: string? = nil

		local ok, result = pcall(function()
			return store:UpdateAsync(key, function(saved)
				local now = os.time()
				if type(saved) == "table" and type(saved.lock) == "table" then
					local lock = saved.lock
					local held = type(lock.at) == "number" and (now - lock.at) < LOCK_STALE_AFTER
					if held and lock.jobId ~= jobId then
						-- Someone else owns it. Abort the write and retry.
						heldBy = tostring(lock.jobId)
						return nil
					end
				end

				local data = if type(saved) == "table" then saved.data else nil
				return {
					data = data,
					lock = { jobId = jobId, at = now },
				}, { userId }
			end)
		end)

		if ok and type(result) == "table" then
			-- reconcile used to run outside this pcall, so one unreadable record
			-- threw straight past the retry loop and cost the player their save
			-- with nothing in the log.
			local clean, profile = pcall(reconcile, result.data)
			if clean then
				return profile, true
			end
			warn(`[PlayerDataService] profile for {userId} could not be read: {tostring(profile)}`)
			return nil, false
		end

		if heldBy then
			warn(`[PlayerDataService] profile for {userId} is locked by server {heldBy}; `
				.. `attempt {attempt} of {LOAD_ATTEMPTS}`)
		end

		if not ok then
			local message = tostring(result)
			-- Studio with API access switched off is a configuration state, not a
			-- transient fault: retrying it just stalls the join for 30 seconds.
			if message:find("API access") or message:find("StudioAccessToApisNotAllowed") then
				warn("[PlayerDataService] Studio API access is off, so saving is disabled. "
					.. "Turn on Game Settings > Security > Enable Studio Access to API Services to test persistence.")
				return nil, false
			end
			warn(`[PlayerDataService] load attempt {attempt} for {userId} failed: {message}`)
		end
		task.wait(2 ^ attempt)
	end

	return nil, false
end

local function writeProfile(userId: number, profile: Types.Profile, releaseLock: boolean): boolean
	local key = keyFor(userId)
	local ok, err = pcall(function()
		store:UpdateAsync(key, function(saved)
			-- Only write if we still hold the lock, or nobody does.
			if type(saved) == "table" and type(saved.lock) == "table" then
				local lock = saved.lock
				local fresh = type(lock.at) == "number" and (os.time() - lock.at) < LOCK_STALE_AFTER
				if fresh and lock.jobId ~= jobId then
					return nil
				end
			end
			return {
				data = profile,
				lock = if releaseLock then nil else { jobId = jobId, at = os.time() },
			}, { userId }
		end)
	end)

	if not ok then
		warn(`[PlayerDataService] save for {userId} failed: {err}`)
	end
	return ok
end

-- What the client is allowed to see.
local function view(profile: Types.Profile): Types.ProfileView
	-- Income is derived, never stored: recomputing it here means the HUD can
	-- never disagree with what the plot actually pays.
	local income = 0
	for _, uid in ipairs(profile.sanctuary) do
		for _, record in ipairs(profile.inventory) do
			if record.uid == uid and not record.unstable then
				income += record.income or 0
				break
			end
		end
	end

	return {
		coins = profile.coins,
		tokens = profile.tokens,
		ownedTools = profile.ownedTools,
		equippedTool = profile.equippedTool,
		inventory = profile.inventory,
		sanctuary = profile.sanctuary,
		sanctuarySlots = profile.sanctuarySlots,
		plotIndex = profile.plotIndex,
		unlockedZones = profile.unlockedZones,
		unlockedDens = profile.unlockedDens,
		defeatedGuardians = profile.defeatedGuardians,
		index = profile.index,
		indexRecords = profile.indexRecords,
		claimedIndexMilestones = profile.claimedIndexMilestones,
		incomePerSecond = income,
		tutorial = profile.tutorial,
	}
end

PlayerDataService.view = view

function PlayerDataService.get(player: Player): Types.Profile?
	local session = sessions[player]
	return if session then session.profile else nil
end

function PlayerDataService.isLoaded(player: Player): boolean
	local session = sessions[player]
	return session ~= nil and session.loaded
end

-- Mark a profile changed and push the new view to its owner.
function PlayerDataService.replicate(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	session.dirty = true
	RemoteManager.event("ProfileChanged"):FireClient(player, view(session.profile))
end

function PlayerDataService.save(player: Player, releaseLock: boolean): boolean
	local session = sessions[player]
	if not session or not session.loaded or session.saving then
		return false
	end
	session.saving = true
	session.profile.stats.playtime += os.clock() - session.joinedAt
	session.joinedAt = os.clock()
	local ok = writeProfile(player.UserId, session.profile, releaseLock)
	session.saving = false
	if ok then
		session.dirty = false
	end
	return ok
end

local function onPlayerAdded(player: Player)
	-- QA: in Studio only, a Workspace attribute QAScratchProfile = true plays
	-- the session on a brand-new profile that is never read from or written
	-- to the data store, so a first-time player can be tested without
	-- touching anyone's real save. Has no effect in a live server.
	if RunService:IsStudio() and workspace:GetAttribute("QAScratchProfile") == true then
		warn(`[PlayerDataService] QA scratch profile for {player.Name}: fresh start, never saved.`)
		local scratch = defaultProfile()
		local qaCoins = workspace:GetAttribute("QAScratchCoins")
		if type(qaCoins) == "number" and qaCoins > 0 then
			scratch.coins = qaCoins
		end
		sessions[player] = {
			profile = scratch,
			loaded = false,
			dirty = false,
			joinedAt = os.clock(),
			saving = false,
		}
		PlayerDataService.replicate(player)
		return
	end

	local profile, loaded = acquire(player.UserId)

	if not player.Parent then
		-- They left while we were reading. Release the lock we may have taken.
		if loaded and profile then
			writeProfile(player.UserId, profile, true)
		end
		return
	end

	if not loaded or not profile then
		-- Play on a scratch profile that is never written back.
		warn(`[PlayerDataService] {player.Name} is on a temporary profile; saving is off for them.`)
		sessions[player] = {
			profile = defaultProfile(),
			loaded = false,
			dirty = false,
			joinedAt = os.clock(),
			saving = false,
		}
		RemoteManager.event("Notify"):FireClient(player,
			"Could not reach your save. Progress this session will not be kept.", "error")
	else
		sessions[player] = {
			profile = profile,
			loaded = true,
			dirty = false,
			joinedAt = os.clock(),
			saving = false,
		}
	end

	PlayerDataService.replicate(player)
end

local function onPlayerRemoving(player: Player)
	local session = sessions[player]
	if not session then
		return
	end

	-- Anything still unstable was never carried home, so it does not survive
	-- the trip. This is the whole risk of staying out in the Deep Hollow.
	local profile = session.profile
	for i = #profile.inventory, 1, -1 do
		if profile.inventory[i].unstable then
			table.remove(profile.inventory, i)
		end
	end

	PlayerDataService.save(player, true)
	sessions[player] = nil
end

function PlayerDataService.start()
	RemoteManager.fn("RequestProfile").OnServerInvoke = function(player: Player)
		local session = sessions[player]
		return if session then view(session.profile) else nil
	end

	Players.PlayerAdded:Connect(function(player)
		task.spawn(onPlayerAdded, player)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(onPlayerRemoving)

	-- Autosave, staggered so twenty players do not all write at once.
	task.spawn(function()
		while not shuttingDown do
			task.wait(AUTOSAVE_INTERVAL)
			for player, session in pairs(sessions) do
				if session.loaded and session.dirty then
					task.spawn(PlayerDataService.save, player, false)
					task.wait(0.6)
				end
			end
		end
	end)

	game:BindToClose(function()
		shuttingDown = true
		if RunService:IsStudio() then
			return
		end
		local pending = 0
		for player in pairs(sessions) do
			pending += 1
			task.spawn(function()
				PlayerDataService.save(player, true)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.2)
		end
	end)
end

return PlayerDataService
