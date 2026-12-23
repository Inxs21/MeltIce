--!strict
-- ZoneService
-- Buying zones at their gates, and travelling through the portal.
--
-- Both are driven by ProximityPrompts rather than by a remote the client can
-- call from anywhere: the server checks the player actually triggered the
-- prompt on the real gate, so range cannot be faked.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local ZoneConfig = require(Shared.Config.ZoneConfig)
local GuardianConfig = require(Shared.Config.GuardianConfig)
local GridConfig = require(Shared.Config.GridConfig)
local EconomyConfig = require(Shared.Config.EconomyConfig)
local Format = require(Shared.Util.Format)

local PlayerDataService = require(script.Parent.PlayerDataService)
local EconomyService = require(script.Parent.EconomyService)
local InventoryService = require(script.Parent.InventoryService)
local RemoteManager = require(script.Parent.Parent.RemoteManager)

local ZoneService = {}

local function notify(player: Player, message: string, kind: string)
	RemoteManager.event("Notify"):FireClient(player, message, kind)
end

function ZoneService.unlockDen(player: Player, guardianId: string): boolean
	local profile = PlayerDataService.get(player)
	local guardian = GuardianConfig.get(guardianId)
	if not profile or not guardian then
		return false
	end
	if profile.unlockedDens[guardianId] then
		return false
	end
	if guardian.requiresZone and not profile.unlockedZones[guardian.requiresZone] then
		local needed = ZoneConfig.get(guardian.requiresZone)
		notify(player, `Unlock {needed and needed.name or guardian.requiresZone} first.`, "warn")
		return false
	end
	if not EconomyService.spendCoins(player, guardian.denGatePrice, "unlockDen:" .. guardianId) then
		notify(player, `Need {Format.coins(guardian.denGatePrice)} coins to open {guardian.denName}.`, "warn")
		return false
	end

	profile.unlockedDens[guardianId] = true
	PlayerDataService.replicate(player)
	RemoteManager.event("Purchased"):FireClient(player, guardian.denName, `Step inside to face {guardian.name}!`, guardian.denGatePrice)
	return true
end

-- Called by GuardianService when a player defeats a zone's Guardian.
function ZoneService.grantGuardianZone(player: Player, zoneId: string): boolean
	local profile = PlayerDataService.get(player)
	local zone = ZoneConfig.get(zoneId)
	if not profile or not zone then
		return false
	end
	if profile.unlockedZones[zoneId] then
		return false
	end
	profile.unlockedZones[zoneId] = true
	PlayerDataService.replicate(player)
	return true
end

function ZoneService.unlock(player: Player, zoneId: string): boolean
	local profile = PlayerDataService.get(player)
	local zone = ZoneConfig.get(zoneId)
	if not profile or not zone then
		return false
	end
	if profile.unlockedZones[zoneId] then
		return false
	end

	-- Zones guarded by a Guardian cannot be bought directly at the exit barrier.
	if zone.guardianId then
		local guardian = GuardianConfig.get(zone.guardianId)
		local gName = if guardian then guardian.name else "the Guardian"
		local denName = if guardian then guardian.denName else "the Den"
		notify(player, `Defeat {gName} in {denName} to unlock {zone.name}!`, "warn")
		return false
	end

	-- Zones open in order, so the deep map cannot be bought on day one by a
	-- player who has never seen a glacier.
	if zone.requires and not profile.unlockedZones[zone.requires] then
		local needed = ZoneConfig.get(zone.requires)
		notify(player, `Unlock {needed and needed.name or zone.requires} first.`, "warn")
		return false
	end

	if not EconomyService.spendCoins(player, zone.unlockPrice, "unlockZone:" .. zoneId) then
		notify(player, `Need {Format.coins(zone.unlockPrice)} coins to open {zone.name}.`, "warn")
		return false
	end

	profile.unlockedZones[zoneId] = true
	PlayerDataService.replicate(player)
	RemoteManager.event("Purchased"):FireClient(player, zone.name, "Unlocked for good", zone.unlockPrice)
	return true
end

local function teleport(player: Player, to: Vector3): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	root.CFrame = CFrame.new(to + Vector3.new(0, 5, 0))
	return true
end

local function usePortal(player: Player, side: string)
	local profile = PlayerDataService.get(player)
	if not profile then
		return
	end

	if side == "deep" then
		-- Coming home. This is the moment the trip pays off.
		local thawed = InventoryService.thaw(player)
		teleport(player, GridConfig.Portal.home + Vector3.new(0, 0, 26))
		if thawed > 0 then
			local full = thawed >= EconomyConfig.Expedition.satchelSize
			notify(player,
				if full
					then `Banked {thawed} - full satchel bonus applied.`
					else `Banked {thawed}. They are yours to keep.`,
				"good")
		else
			notify(player, "Back at the village.", "info")
		end
		return
	end

	-- Going out.
	if not profile.unlockedZones.DeepHollow then
		if not ZoneService.unlock(player, "DeepHollow") then
			return
		end
	end

	teleport(player, GridConfig.Portal.deep + Vector3.new(0, 0, -26))
	notify(player,
		`Satchel holds {EconomyConfig.Expedition.satchelSize}. Nothing counts until you carry it home.`,
		"warn")
end

-- How close the player's character really is to a thing in the world.
-- The prompt already enforces this for the in-world affordance; the remotes
-- below need their own check, because a remote can be called from anywhere.
local function within(player: Player, at: Vector3, maxDistance: number): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	return (root.Position - at).Magnitude <= maxDistance
end

local function gateFor(zoneId: string): Model?
	local map = Workspace:FindFirstChild("Map")
	local gates = map and map:FindFirstChild("ZoneGates")
	local gate = gates and gates:FindFirstChild(`Gate_{zoneId}`)
	return if gate and gate:IsA("Model") then gate else nil
end

local function denGateFor(guardianId: string): Model?
	local map = Workspace:FindFirstChild("Map")
	local gates = map and map:FindFirstChild("ZoneGates")
	local gate = gates and gates:FindFirstChild(`DenGate_{guardianId}`)
	return if gate and gate:IsA("Model") then gate else nil
end

local function portalFor(side: string): Model?
	local map = Workspace:FindFirstChild("Map")
	local portals = map and map:FindFirstChild("Portals")
	if not portals then
		return nil
	end
	for _, model in ipairs(portals:GetChildren()) do
		if model:IsA("Model") and model:GetAttribute("Side") == side then
			return model
		end
	end
	return nil
end

function ZoneService.start()
	-- The same two actions as the prompts, reachable from the UI. Both check
	-- that the player is actually standing at the thing they are using.
	RemoteManager.event("UnlockZone").OnServerEvent:Connect(function(player, zoneId)
		if type(zoneId) ~= "string" then
			return
		end
		local gate = gateFor(zoneId)
		local barrier = gate and gate:FindFirstChild("Barrier") :: BasePart?
		if not barrier or not within(player, barrier.Position, 30) then
			notify(player, "Go to the gate to open that zone.", "warn")
			return
		end
		ZoneService.unlock(player, zoneId)
	end)

	RemoteManager.event("UnlockDen").OnServerEvent:Connect(function(player, guardianId)
		if type(guardianId) ~= "string" then
			return
		end
		local gate = denGateFor(guardianId)
		local barrier = gate and gate:FindFirstChild("Barrier") :: BasePart?
		if not barrier or not within(player, barrier.Position, 34) then
			notify(player, "Walk up to the Den gate to open it.", "warn")
			return
		end
		ZoneService.unlockDen(player, guardianId)
	end)

	RemoteManager.event("UsePortal").OnServerEvent:Connect(function(player)
		for _, side in ipairs({ "home", "deep" }) do
			local arch = portalFor(side)
			local sheet = arch and arch:FindFirstChild("Sheet") :: BasePart?
			if sheet and within(player, sheet.Position, 34) then
				usePortal(player, side)
				return
			end
		end
		notify(player, "Stand at a portal to use it.", "warn")
	end)

	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		if prompt.Name == "UnlockPrompt" then
			local gate = prompt:FindFirstAncestorWhichIsA("Model")
			local zoneId = gate and gate:GetAttribute("ZoneId")
			if type(zoneId) == "string" then
				ZoneService.unlock(player, zoneId)
			end
		elseif prompt.Name == "UnlockDenPrompt" then
			local gate = prompt:FindFirstAncestorWhichIsA("Model")
			local guardianId = gate and gate:GetAttribute("GuardianId")
			if type(guardianId) == "string" then
				ZoneService.unlockDen(player, guardianId)
			end
		elseif prompt.Name == "PortalPrompt" then
			local arch = prompt:FindFirstAncestorWhichIsA("Model")
			local side = arch and arch:GetAttribute("Side")
			if type(side) == "string" then
				usePortal(player, side)
			end
		end
	end)

	-- A player who dies in the Deep Hollow wakes up at the village, and their
	-- satchel does not survive the trip. Losing it on death is the same rule as
	-- losing it on disconnect, just visible.
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character)
			local humanoid = character:WaitForChild("Humanoid") :: Humanoid
			humanoid.Died:Connect(function()
				local profile = PlayerDataService.get(player)
				if not profile then
					return
				end
				local lost = 0
				for i = #profile.inventory, 1, -1 do
					if profile.inventory[i].unstable then
						table.remove(profile.inventory, i)
						lost += 1
					end
				end
				if lost > 0 then
					PlayerDataService.replicate(player)
					notify(player, `Lost {lost} frozen animals in the Hollow.`, "error")
				end
			end)
		end)
	end

	Players.PlayerAdded:Connect(watch)
	for _, player in ipairs(Players:GetPlayers()) do
		watch(player)
	end
end

return ZoneService
