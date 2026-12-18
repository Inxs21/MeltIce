--!strict
-- EconomyService
-- The only code that moves currency. Everything else asks this service, so
-- there is one place to audit, one place to log, and one place to clamp.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared.Types)

local PlayerDataService = require(script.Parent.PlayerDataService)
local RemoteManager = require(script.Parent.Parent.RemoteManager)

local EconomyService = {}

local MAX_BALANCE = 1e15 -- keeps a balance inside exact float integer range

local function profileOf(player: Player): Types.Profile?
	return PlayerDataService.get(player)
end

function EconomyService.getCoins(player: Player): number
	local profile = profileOf(player)
	return if profile then profile.coins else 0
end

function EconomyService.getTokens(player: Player): number
	local profile = profileOf(player)
	return if profile then profile.tokens else 0
end

function EconomyService.addCoins(player: Player, amount: number, reason: string): boolean
	local profile = profileOf(player)
	if not profile or amount <= 0 then
		return false
	end
	local before = profile.coins
	profile.coins = math.min(MAX_BALANCE, profile.coins + amount)
	profile.stats.coinsEarned += amount
	PlayerDataService.replicate(player)

	-- Tell the HUD what just landed, and why. A balance that silently ticks
	-- up reads as nothing happening; the number flying off the purse is how
	-- a player learns their plot is paying them.
	local gained = profile.coins - before
	if gained > 0 then
		RemoteManager.event("CoinsEarned"):FireClient(player, gained, reason)
	end

	local _ = reason -- analytics hook lands here in Phase 9
	return true
end

-- Spend. Returns false and changes nothing if they cannot afford it, so a
-- caller can treat this as the purchase gate itself.
function EconomyService.spendCoins(player: Player, amount: number, reason: string): boolean
	local profile = profileOf(player)
	if not profile or amount < 0 then
		return false
	end
	if profile.coins < amount then
		return false
	end
	profile.coins -= amount
	profile.stats.coinsSpent += amount
	PlayerDataService.replicate(player)
	local _ = reason
	return true
end

function EconomyService.addTokens(player: Player, amount: number, reason: string): boolean
	local profile = profileOf(player)
	if not profile or amount <= 0 then
		return false
	end
	profile.tokens = math.min(MAX_BALANCE, profile.tokens + amount)
	PlayerDataService.replicate(player)
	local _ = reason
	return true
end

function EconomyService.spendTokens(player: Player, amount: number, reason: string): boolean
	local profile = profileOf(player)
	if not profile or amount < 0 or profile.tokens < amount then
		return false
	end
	profile.tokens -= amount
	PlayerDataService.replicate(player)
	local _ = reason
	return true
end

return EconomyService
