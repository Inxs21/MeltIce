--!strict
-- RemoteManager
-- Creates every remote once, at boot, so the client can WaitForChild on a known
-- name and no service invents remotes at runtime. The list below is the whole
-- surface the client can reach: if it is not here, the client cannot call it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteManager = {}

local EVENTS = {
	-- client -> server
	"MeltStart",        -- (iceModel: Model)
	"MeltStop",         -- ()
	"SellAnimal",       -- (uid: string)
	"SellAll",          -- (rarityFilter: string?)
	"SellMany",         -- (uids: { string })  the Sell window's confirmed selection
	"ToggleLock",       -- (uid: string)
	"BuyTool",          -- (toolId: string)
	"EquipTool",        -- (toolId: string)
	"EquipAnimal",      -- (uid: string?)  carry one pet from the Bag; nil puts it away
	"PlaceAnimal",      -- (slotIndex: number)  set the carried pet down on your own plot
	"RemoveAnimal",     -- (uid: string)
	"BuySlot",          -- ()
	"UnlockZone",       -- (zoneId: string)
	"UnlockDen",        -- (guardianId: string)
	"GuardianMeltStart",-- (guardianId: string)
	"GuardianMeltStop", -- ()
	"GuardianRetreat",  -- ()
	"GuardianCutsceneDone", -- (guardianId: string)
	"UsePortal",        -- ()
	"TravelTo",         -- (destination: string)  "plot" | "shop" | "sell" | "zone:<ZoneId>"
	"TutorialAction",   -- (action: string, arg: any?)  "start" | "advance" | "skip" | "replay" | "complete"
	"ClaimIndexMilestone", -- (milestoneId: string)

	-- server -> client
	"ProfileChanged",   -- (view: ProfileView)
	"AnimalRevealed",   -- (record: AnimalRecord, iceType: string, at: Vector3?, discovery: DiscoverySummary?)
	"IndexMilestoneClaimed", -- (milestoneId: string, title: string, rewardTokens: number)
	"MeltFeedback",     -- (ok: boolean, reason: string?)
	"Notify",           -- (text: string, kind: string)
	"CoinsEarned",      -- (amount: number, reason: string)
	"TravelResult",     -- (ok: boolean, destination: string)  answers every TravelTo
	"Purchased",
	"SanctuaryUpgraded", -- (plotIndex: number, newSlots: number, oldTheme: string, newTheme: string, tierChanged: boolean, ownerUserId: number)        -- (item: string, detail: string, cost: number)  sent only after a purchase has gone through
	"TutorialState",    -- (state: { step: string, completed: boolean, replay: boolean, iceUid: string?, icePos: Vector3?, animalUid: string? })
	"TutorialMilestone",-- (name: string, payload: any?)
	"GuardianEvent",    -- (kind: string, guardianId: string, payload: any?)
	"RareHatch",        -- (userId, displayName, species, rarity, mutation, oneIn, at: Vector3?)  to everyone, Epic and up
}

local FUNCTIONS = {
	"RequestProfile",   -- () -> ProfileView
}

function RemoteManager.build(): Folder
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	if not folder then
		folder = Instance.new("Folder")
		;(folder :: Folder).Name = "Remotes"
		;(folder :: Folder).Parent = ReplicatedStorage
	end
	local remotes = folder :: Folder

	for _, name in ipairs(EVENTS) do
		if not remotes:FindFirstChild(name) then
			local event = Instance.new("RemoteEvent")
			event.Name = name
			event.Parent = remotes
		end
	end

	for _, name in ipairs(FUNCTIONS) do
		if not remotes:FindFirstChild(name) then
			local fn = Instance.new("RemoteFunction")
			fn.Name = name
			fn.Parent = remotes
		end
	end

	return remotes
end

function RemoteManager.event(name: string): RemoteEvent
	local remotes = ReplicatedStorage:FindFirstChild("Remotes") :: Folder
	local remote = remotes and remotes:FindFirstChild(name)
	assert(remote and remote:IsA("RemoteEvent"), `RemoteManager: no RemoteEvent '{name}'`)
	return remote
end

function RemoteManager.fn(name: string): RemoteFunction
	local remotes = ReplicatedStorage:FindFirstChild("Remotes") :: Folder
	local remote = remotes and remotes:FindFirstChild(name)
	assert(remote and remote:IsA("RemoteFunction"), `RemoteManager: no RemoteFunction '{name}'`)
	return remote
end

return RemoteManager
