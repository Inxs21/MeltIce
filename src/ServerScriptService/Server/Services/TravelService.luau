--!strict
-- TravelService
-- The short way back to the places you always have to return to.
--
-- The map grew by roughly a third in every direction, which is good for the
-- zones and bad for the errands: finding your own plot among twenty, walking
-- to the sell counter, walking back. Rather than make the world smaller again,
-- the three destinations a player returns to over and over are one button each.
--
-- Deliberately not a general teleport: the destination is a name from a fixed
-- list, resolved on the server, and none of them is an ice field. Getting to
-- the ice is the game; getting back from it is admin.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GridConfig = require(Shared.Config.GridConfig)
local ZoneConfig = require(Shared.Config.ZoneConfig)

local SanctuaryService = require(script.Parent.SanctuaryService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local RemoteManager = require(script.Parent.Parent.RemoteManager)

local TravelService = {}

-- A player may not hop every frame: a teleport is a convenience, not a dodge.
local COOLDOWN = 3
local lastUse: { [Player]: number } = {}

-- Zone travel (the Zones menu) is the one exception to "none of them is an
-- ice field": it only goes to zones the player has already opened, and lands
-- them just inside that zone's entrance, past its gate. Opening a zone still
-- happens at the gate, with coins. The Deep Hollow's entrance is the village
-- portal, so travelling "there" stops in front of the portal.
--
-- Anything that must not be escaped by teleport (a guardian fight, a
-- competitive server event) sets the player attribute TravelBlocked to a
-- short reason; travel refuses while it is set.
local function blockedReason(player: Player, root: BasePart): string?
	local reason = player:GetAttribute("TravelBlocked")
	if type(reason) == "string" and reason ~= "" then
		return reason
	end
	-- Inside the Deep Hollow the only way home is the portal: it is where the
	-- satchel is banked, and skipping it would strand (or dodge) that rule.
	local deep = GridConfig.Areas.DeepHollow
	if deep then
		local d = root.Position - deep.origin
		if math.abs(d.X) <= deep.size.X / 2 + 40 and math.abs(d.Z) <= deep.size.Y / 2 + 40 then
			return "Take the portal home first: it banks your satchel."
		end
	end
	return nil
end

-- A spot near `at` with ground under it and nobody, no ice and no wall in it.
local function safeSpot(player: Player, at: Vector3): Vector3?
	local down = RaycastParams.new()
	down.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}
	for _, other in ipairs(Players:GetPlayers()) do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	down.FilterDescendantsInstances = ignore

	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = if player.Character then { player.Character } else {}

	local offsets = { Vector3.zero }
	for ring = 1, 3 do
		for k = 0, 7 do
			local a = k * math.pi / 4 + ring * 0.4
			table.insert(offsets, Vector3.new(math.cos(a), 0, math.sin(a)) * ring * 6)
		end
	end
	local ice = Workspace:FindFirstChild("ActiveIce")
	for _, offset in ipairs(offsets) do
		local p = at + offset
		local hit = Workspace:Raycast(p + Vector3.new(0, 12, 0), Vector3.new(0, -30, 0), down)
		if hit and hit.Instance.CanCollide then
			local ground = hit.Position
			local clear = true
			for _, part in ipairs(Workspace:GetPartBoundsInBox(CFrame.new(ground + Vector3.new(0, 3.6, 0)), Vector3.new(5, 6, 5), overlap)) do
				local model = part:FindFirstAncestorOfClass("Model")
				local isIce = ice ~= nil and part:IsDescendantOf(ice)
				local isPerson = model ~= nil and model:FindFirstChildOfClass("Humanoid") ~= nil
				-- Walls, ice, people, and visible decoration (crystals, lamps):
				-- nobody should arrive standing inside a prop either.
				if part.CanCollide or isIce or isPerson or part.Transparency < 0.95 then
					clear = false
					break
				end
			end
			if clear then
				return ground
			end
		end
	end
	return nil
end

local function zoneArrival(zoneId: string): BasePart?
	local map = Workspace:FindFirstChild("Map")
	local folder = map and map:FindFirstChild("ZoneArrivals")
	local part = folder and folder:FindFirstChild("Arrival_" .. zoneId)
	return if part and part:IsA("BasePart") then part else nil
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function arriveAt(root: BasePart, at: Vector3, lookAt: Vector3)
	-- Land just above the ground and face something worth facing, so the
	-- player is not dropped staring at a fence.
	local flat = Vector3.new(lookAt.X, at.Y, lookAt.Z)
	if (flat - at).Magnitude < 1 then
		flat = at + Vector3.new(0, 0, 1)
	end
	root.CFrame = CFrame.lookAt(at + Vector3.new(0, 3.5, 0), flat + Vector3.new(0, 3.5, 0))
	root.AssemblyLinearVelocity = Vector3.zero
end

function TravelService.travel(player: Player, destination: string): boolean
	if type(destination) ~= "string" then
		return false
	end
	local notify = RemoteManager.event("Notify")
	local now = os.clock()
	if now - (lastUse[player] or 0) < COOLDOWN then
		notify:FireClient(player, "Wait a moment before travelling again.", "warn")
		return false
	end

	local root = rootOf(player)
	if not root then
		return false
	end

	local blocked = blockedReason(player, root)
	if blocked then
		notify:FireClient(player, blocked, "warn")
		return false
	end

	local zoneId = destination:match("^zone:(%w+)$")
	if zoneId then
		local zone = ZoneConfig.get(zoneId)
		local profile = PlayerDataService.get(player)
		if not zone or not profile then
			return false
		end
		-- The saved unlock is the only key. A locked zone is opened at its
		-- gate, never from the menu.
		if not profile.unlockedZones[zoneId] then
			notify:FireClient(player, `{zone.name} is locked. Open it at its gate first.`, "warn")
			return false
		end
		local marker = zoneArrival(zoneId)
		if not marker then
			notify:FireClient(player, "That zone has no arrival point yet.", "warn")
			return false
		end
		local spot = safeSpot(player, marker.Position)
		if not spot then
			notify:FireClient(player, "That spot is crowded. Try again in a moment.", "warn")
			return false
		end
		local look = marker:GetAttribute("LookAt")
		arriveAt(root, spot, if typeof(look) == "Vector3" then look else spot + marker.CFrame.LookVector * 10)
		lastUse[player] = now
		return true
	end

	if destination == "plot" then
		local plot = SanctuaryService.plotOf(player)
		local pad = plot and plot.PrimaryPart
		if not plot or not pad then
			notify:FireClient(player, "You have no Sanctuary on this server yet.", "warn")
			return false
		end
		-- Arrive at the gate end of the plot, looking in across the yard. The
		-- plot says where its gate is; plots no longer all face the plaza.
		local centre = pad.Position
		local arrival = plot:GetAttribute("ArrivalPoint")
		if typeof(arrival) == "Vector3" then
			arriveAt(root, arrival, centre)
			lastUse[player] = now
			return true
		end
		local inward = (Vector3.new(0, centre.Y, 0) - centre)
		local step = if inward.Magnitude > 1 then inward.Unit else Vector3.new(0, 0, 1)
		arriveAt(root, centre + step * (pad.Size.X / 2 + 4), centre)
		lastUse[player] = now
		return true
	end

	local BUILDINGS = {
		shop = "EquipmentShop",
		sell = "SellStation",
		tokens = "TokenShop",
	}
	local buildingName = BUILDINGS[destination]
	if not buildingName then
		return false
	end

	-- Each building knows its own doorstep. Using the building's centre would
	-- put the player inside the walls with their back to the counter.
	local village = Workspace:FindFirstChild("Map")
	village = village and village:FindFirstChild("Village")
	local building = village and village:FindFirstChild(buildingName)
	local arrival = building and building:GetAttribute("ArrivalPoint")
	local door = building and building:GetAttribute("DoorPoint")

	if typeof(arrival) == "Vector3" and typeof(door) == "Vector3" then
		arriveAt(root, Vector3.new(arrival.X, GridConfig.GROUND_Y, arrival.Z), door)
		lastUse[player] = now
		return true
	end

	-- The map was built before buildings carried arrival points. Stand well
	-- clear of the footprint and face the middle of the plaza.
	local H = GridConfig.Hub
	local PLAZA = {
		shop = H.equipmentShop.position,
		sell = H.sellStation.position,
		tokens = H.tokenShop.position,
	}
	local spot = PLAZA[destination]
	if not spot then
		return false
	end
	local centre = Vector3.new(spot.X, GridConfig.GROUND_Y, spot.Z)
	local outward = centre - Vector3.new(0, GridConfig.GROUND_Y, 0)
	local step = if outward.Magnitude > 1 then outward.Unit else Vector3.new(0, 0, 1)
	arriveAt(root, centre + step * 16, centre)
	lastUse[player] = now
	return true
end

-- Base pace. 16 is Roblox's default and was tuned for a map a third smaller
-- than this one. At 20 the islands still felt like a walk, so this is 26:
-- brisk enough that crossing a zone is not the bulk of a trip, and still slow
-- enough that the bridge lanes are worth stepping onto. Set on the server, so
-- the figure is not something a client can raise for itself.
local WALK_SPEED = 26

function TravelService.start()
	local _ = Workspace

	local function onCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
		if humanoid then
			humanoid.WalkSpeed = WALK_SPEED
		end
	end
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(onCharacter)
		if player.Character then
			onCharacter(player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		onPlayer(player)
	end

	local result = RemoteManager.event("TravelResult")
	RemoteManager.event("TravelTo").OnServerEvent:Connect(function(player, destination)
		local ok = TravelService.travel(player, destination :: any)
		-- Every request gets an answer, so the client's frost cover always lifts.
		result:FireClient(player, ok, if type(destination) == "string" then destination else "")
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastUse[player] = nil
	end)

	-- Sea-fall safety net: if a player ever falls onto the solid World.Sea
	-- floor (Y < 2.5) outside Deep Hollow, gently rescue them to Village Plaza.
	task.spawn(function()
		local lastRescue: { [Player]: number } = {}
		while true do
			task.wait(0.5)
			local now = os.clock()
			for _, player in ipairs(Players:GetPlayers()) do
				local root = rootOf(player)
				if root and root.Position.Y < 2.5 and (now - (lastRescue[player] or 0)) > 2.0 then
					lastRescue[player] = now
					local H = GridConfig.Hub
					arriveAt(root, Vector3.new(H.spawn.X, H.surface, H.spawn.Z), Vector3.new(0, H.surface, 0))
					RemoteManager.event("Notify"):FireClient(player, "Rescued from the icy sea!", "info")
				end
			end
		end
	end)
end

return TravelService
