--!strict
-- SanctuaryService
-- Hands every player a plot, puts their animals on it, and pays them for it.
--
-- This is the answer to "a pet should not be a fixed lump of coins": selling is
-- the quick exit, placing is the slow one, and a good pet is worth more left
-- standing on your plot than cashed in. Income is computed from the same
-- record the sell price comes from, so the two always rank the same way.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared.Types)
local EconomyConfig = require(Shared.Config.EconomyConfig)
local Palette = require(Shared.Config.Palette)
local Format = require(Shared.Util.Format)
local AnimalBuilder = require(Shared.Util.AnimalBuilder)
local AnimalConfig = require(Shared.Config.AnimalConfig)

local PlayerDataService = require(script.Parent.PlayerDataService)
local EconomyService = require(script.Parent.EconomyService)
local RemoteManager = require(script.Parent.Parent.RemoteManager)

local SanctuaryService = {}

local plotsFolder: Folder
local plotOf: { [Player]: Model } = {}

-- Income is paid in whole coins once a second, with the fraction carried over,
-- so a pet worth 0.4 coins/sec still pays rather than rounding to nothing.
local carry: { [Player]: number } = {}

-- The one pet each player is carrying home, by uid. Session state only: a
-- carried pet is still just a record in the inventory, so leaving or dying
-- loses nothing and nothing is ever copied. The uid is mirrored to the
-- player's "CarriedPet" attribute, which only the server can set.
local carried: { [Player]: string } = {}
-- Where a pet was just set down, so it appears on the pad the player chose.
local justPlaced: { [Player]: { uid: string, slot: number } } = {}

-- How close to a slot the player must stand to set a pet down on it.
local PLACE_RANGE = 30

---------------------------------------------------------------------------
-- Wandering
---------------------------------------------------------------------------
-- The animals walk the yard instead of standing on tiles.
--
-- No Humanoid and no pathfinding: these are anchored display models on a flat
-- fenced square with nothing in it, so the whole behaviour is a point to walk
-- to, a speed, and a pause when it arrives. A Humanoid each would mean 240
-- physics-simulated characters on a full server for an animation nobody
-- interacts with.

type Walker = {
	model: Model,
	origin: Vector3,  -- yard centre, at standing height
	range: number,
	target: Vector3,
	speed: number,
	waitUntil: number,
	phase: number,    -- offset so the bobbing does not move in lockstep
}

local walkers: { [Model]: { Walker } } = {}
local WANDER_HZ = 15

local function pickTarget(walker: Walker, rng: Random): Vector3
	local angle = rng:NextNumber() * math.pi * 2
	local reach = walker.range * math.sqrt(rng:NextNumber())
	return walker.origin + Vector3.new(math.cos(angle) * reach, 0, math.sin(angle) * reach)
end

local function findRecord(profile: Types.Profile, uid: string): Types.AnimalRecord?
	for _, record in ipairs(profile.inventory) do
		if record.uid == uid then
			return record
		end
	end
	return nil
end

local function placedIndex(profile: Types.Profile, uid: string): number?
	for i, placed in ipairs(profile.sanctuary) do
		if placed == uid then
			return i
		end
	end
	return nil
end

---------------------------------------------------------------------------
-- Plot rendering
---------------------------------------------------------------------------

local function slotPad(plot: Model, slotIndex: number): BasePart?
	local slots = plot:FindFirstChild("Slots")
	if not slots then
		return nil
	end
	return slots:FindFirstChild(`Slot_{slotIndex}`) :: BasePart?
end

-- What the next slot costs, written the same way everywhere it is shown.
local function nextSlotLine(profile: Types.Profile): string
	if profile.sanctuarySlots >= EconomyConfig.SANCTUARY_MAX_SLOTS then
		return `{profile.sanctuarySlots}/{EconomyConfig.SANCTUARY_MAX_SLOTS} slots - full size`
	end
	local price = EconomyConfig.slotPrice(profile.sanctuarySlots)
	return `{#profile.sanctuary}/{profile.sanctuarySlots} slots - next {Format.coins(price)}`
end

SanctuaryService.nextSlotLine = nextSlotLine

-- Keep the prompt's own text current, so the price is readable from the plot
-- without opening anything.
local function refreshPrompt(plot: Model, profile: Types.Profile)
	local pad = plot.PrimaryPart
	local prompt = pad and pad:FindFirstChild("SlotPrompt") :: ProximityPrompt?
	if not prompt then
		return
	end
	if profile.sanctuarySlots >= EconomyConfig.SANCTUARY_MAX_SLOTS then
		prompt.Enabled = false
		return
	end
	prompt.Enabled = true
	local price = EconomyConfig.slotPrice(profile.sanctuarySlots)
	prompt.ActionText = `Expand to {profile.sanctuarySlots + 1} slots`
	prompt.ObjectText = `{Format.coins(price)} coins`
end

local function setSign(plot: Model, line1: string, line2: string)
	local sign = plot:FindFirstChild("NameSign")
	if not sign then
		return
	end
	local board = sign:FindFirstChild("Board")
	if not board then
		return
	end
	for _, gui in ipairs(board:GetChildren()) do
		if gui:IsA("SurfaceGui") then
			local label = gui:FindFirstChildWhichIsA("TextLabel")
			if label then
				label.Text = `{line1}\n{line2}`
			end
		end
	end
end

-- Rebuild everything standing on a plot from the profile. Cheap enough to run
-- on every change, and it means there is only one way a plot can look.
local function render(player: Player)
	local plot = plotOf[player]
	local profile = PlayerDataService.get(player)
	if not plot or not profile then
		return
	end

	local display = plot:FindFirstChild("Display")
	if display then
		display:Destroy()
	end
	display = Instance.new("Folder")
	;(display :: Folder).Name = "Display"
	;(display :: Folder).Parent = plot

	local income = 0

	-- Rebuilding the display invalidates every walker on this plot.
	local list: { Walker } = {}
	walkers[plot] = list

	local yard = plot:FindFirstChild("Yard") :: BasePart?
	local rng = Random.new()

	for slot, uid in ipairs(profile.sanctuary) do
		local record = findRecord(profile, uid)
		local fresh = justPlaced[player]
		local pad = slotPad(plot, if fresh and fresh.uid == uid then fresh.slot else slot)
		if record and pad and not record.unstable then
			local model = AnimalBuilder.build({
				species = record.species,
				mutation = record.mutation,
				scale = record.scale,
			})
			if model then
				model.Name = uid
				AnimalBuilder.placeOnGround(model, pad.Position + Vector3.new(0, 0.3, 0), 0)
				model.Parent = display

				if yard then
					-- Start where the slot marker is, then roam the yard. The
					-- range is the yard's own half-width less a margin, so a
					-- big animal never clips the fence.
					local standing = model:GetPivot().Position
					local origin = Vector3.new(yard.Position.X, standing.Y, yard.Position.Z)
					local walker: Walker = {
						model = model,
						origin = origin,
						range = math.max(2, math.min(yard.Size.X, yard.Size.Z) / 2 - 2.5),
						target = standing,
						speed = rng:NextNumber(1.6, 3.2),
						waitUntil = os.clock() + rng:NextNumber(0, 3),
						phase = rng:NextNumber() * math.pi * 2,
					}
					walker.target = pickTarget(walker, rng)
					table.insert(list, walker)
				end

				-- A small tag over each animal, so a visitor can read a plot.
				local head = model.PrimaryPart
				if head then
					local billboard = Instance.new("BillboardGui")
					billboard.Name = "Tag"
					billboard.Size = UDim2.new(0, 150, 0, 34)
					billboard.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
					billboard.MaxDistance = 90
					billboard.Parent = head

					local label = Instance.new("TextLabel")
					label.Size = UDim2.fromScale(1, 1)
					label.BackgroundTransparency = 1
					label.Font = Enum.Font.FredokaOne
					label.Text = `{Format.coins(math.max(1, math.floor((record.income or 0) * 60)))}/min`
					label.TextScaled = true
					label.TextColor3 = Palette.shade("Gold", 1)
					label.TextStrokeTransparency = 0.2
					label.Parent = billboard
				end

				income += record.income or 0
			end
		end
	end

	justPlaced[player] = nil
	plot:SetAttribute("Placed", #profile.sanctuary)
	plot:SetAttribute("Slots", profile.sanctuarySlots)
	setSign(plot, `{player.DisplayName}  +{Format.rate(income)}/s`, nextSlotLine(profile))
	refreshPrompt(plot, profile)
end

SanctuaryService.render = render

---------------------------------------------------------------------------
-- Placement
---------------------------------------------------------------------------

-- The pet in the player's arms: a small copy of the plot model, welded in
-- front of the chest. Everyone sees it, so visitors can tell who is carrying
-- what home.
local function clearHeld(player: Player)
	local character = player.Character
	local old = character and character:FindFirstChild("HeldPet")
	if old then
		old:Destroy()
	end
end

local function showHeld(player: Player, record: Types.AnimalRecord)
	clearHeld(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not root then
		return
	end
	local model = AnimalBuilder.build({ species = record.species, mutation = record.mutation, scale = 1 })
	if not model then
		return
	end
	-- Fit the largest side to about 2.6 studs, whatever the species.
	local extent = model:GetExtentsSize()
	local fit = 2.6 / math.max(extent.X, extent.Y, extent.Z)
	model:ScaleTo(fit)
	model.Name = "HeldPet"
	local size = model:GetExtentsSize()
	-- Models face +Z; the character faces -Z. Turn it to look where the
	-- player is going, held at chest height just in front.
	model:PivotTo(root.CFrame * CFrame.new(0, 0.3 - size.Y * 0.1, -1.2 - size.Z * 0.35) * CFrame.Angles(0, math.pi, 0))
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = root
			weld.Part1 = part
			weld.Parent = part
		end
	end
	model.Parent = character
end

local function setCarried(player: Player, uid: string?)
	if uid then
		carried[player] = uid
	else
		carried[player] = nil
	end
	player:SetAttribute("CarriedPet", uid)
	if not uid then
		clearHeld(player)
	end
end

function SanctuaryService.carried(player: Player): string?
	return carried[player]
end

-- Pick a pet up from the Bag, swap to another, or (uid = nil) put it away.
function SanctuaryService.equip(player: Player, uid: string?): boolean
	local profile = PlayerDataService.get(player)
	if not profile then
		return false
	end
	if uid == nil or carried[player] == uid then
		setCarried(player, nil)
		return true
	end
	if type(uid) ~= "string" then
		return false
	end
	local record = findRecord(profile, uid)
	if not record then
		return false
	end
	if record.unstable then
		RemoteManager.event("Notify"):FireClient(player, "Still frozen. Carry it home first.", "warn")
		return false
	end
	if placedIndex(profile, uid) then
		RemoteManager.event("Notify"):FireClient(player, "That one is already in your Sanctuary.", "warn")
		return false
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	-- Both hands for the pet: put the melter back in the hotbar.
	humanoid:UnequipTools()
	setCarried(player, uid)
	showHeld(player, record)
	return true
end

-- Set the carried pet down on one of the player's own empty slots.
--
-- Everything is checked here: the client only names a slot number. The plot
-- is always the caller's own (plotOf), the slot must exist and be empty, the
-- player must be standing at it, and the pet must still be theirs, thawed
-- and not already placed.
function SanctuaryService.place(player: Player, slotIndex: any): boolean
	local profile = PlayerDataService.get(player)
	local plot = plotOf[player]
	if not profile or not plot then
		return false
	end
	if type(slotIndex) ~= "number" or slotIndex ~= slotIndex or slotIndex % 1 ~= 0 then
		return false
	end
	local uid = carried[player]
	if not uid then
		RemoteManager.event("Notify"):FireClient(player, "Equip a pet from your Bag first.", "warn")
		return false
	end

	local record = findRecord(profile, uid)
	if not record then
		setCarried(player, nil)
		return false
	end
	if record.unstable or placedIndex(profile, uid) then
		setCarried(player, nil)
		return false
	end
	if #profile.sanctuary >= profile.sanctuarySlots then
		RemoteManager.event("Notify"):FireClient(player, "No free slots. Buy another at your Sanctuary.", "warn")
		return false
	end
	-- Slots fill in order, so a slot is free exactly when it is past the
	-- placed count and inside the plot's size.
	if slotIndex <= #profile.sanctuary or slotIndex > profile.sanctuarySlots then
		RemoteManager.event("Notify"):FireClient(player, "That spot is taken.", "warn")
		return false
	end
	local pad = slotPad(plot, slotIndex)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not pad or not root then
		return false
	end
	local flat = Vector3.new(root.Position.X - pad.Position.X, 0, root.Position.Z - pad.Position.Z)
	if flat.Magnitude > PLACE_RANGE then
		RemoteManager.event("Notify"):FireClient(player, "Walk into your Sanctuary to set it down.", "warn")
		return false
	end

	table.insert(profile.sanctuary, uid)
	justPlaced[player] = { uid = uid, slot = slotIndex }
	setCarried(player, nil)
	PlayerDataService.replicate(player)
	render(player)
	RemoteManager.event("Notify"):FireClient(player,
		`{(AnimalConfig.get(record.species) or { name = record.species }).name} is home, earning +{Format.rate(record.income or 0)}/s.`, "good")
	return true
end

function SanctuaryService.remove(player: Player, uid: string): boolean
	local profile = PlayerDataService.get(player)
	if not profile or type(uid) ~= "string" then
		return false
	end
	local index = placedIndex(profile, uid)
	if not index then
		return false
	end
	table.remove(profile.sanctuary, index)
	PlayerDataService.replicate(player)
	render(player)
	return true
end

function SanctuaryService.buySlot(player: Player): boolean
	local profile = PlayerDataService.get(player)
	if not profile then
		return false
	end
	if profile.sanctuarySlots >= EconomyConfig.SANCTUARY_MAX_SLOTS then
		RemoteManager.event("Notify"):FireClient(player, "Your Sanctuary is already full size.", "warn")
		return false
	end

	local price = EconomyConfig.slotPrice(profile.sanctuarySlots)
	if not EconomyService.spendCoins(player, price, "buySlot") then
		RemoteManager.event("Notify"):FireClient(player, `Need {Format.coins(price)} coins for the next slot.`, "warn")
		return false
	end

	profile.sanctuarySlots += 1
	PlayerDataService.replicate(player)
	render(player)
	RemoteManager.event("Purchased"):FireClient(player, "Sanctuary Slot", `Your Sanctuary now holds {profile.sanctuarySlots} pets`, price)
	return true
end

---------------------------------------------------------------------------
-- Plot assignment
---------------------------------------------------------------------------

local function claimPlot(player: Player)
	for _, plot in ipairs(plotsFolder:GetChildren()) do
		if plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == 0 then
			plot:SetAttribute("OwnerUserId", player.UserId)
			plotOf[player] = plot

			local profile = PlayerDataService.get(player)
			if profile then
				profile.plotIndex = plot:GetAttribute("PlotIndex") :: number
				PlayerDataService.replicate(player)
			end

			-- Buying the next slot happens at your own plot sign.
			local pad = plot.PrimaryPart
			if pad and not pad:FindFirstChild("SlotPrompt") then
				local prompt = Instance.new("ProximityPrompt")
				prompt.Name = "SlotPrompt"
				prompt.ActionText = "Expand Sanctuary"
				prompt.ObjectText = "Your Sanctuary"
				prompt.HoldDuration = 0.4
				prompt.MaxActivationDistance = 22
				prompt.RequiresLineOfSight = false
				prompt.Parent = pad
			end

			render(player)
			return
		end
	end
	RemoteManager.event("Notify"):FireClient(player, "Every Sanctuary is taken on this server.", "warn")
end

local function releasePlot(player: Player)
	local plot = plotOf[player]
	if not plot then
		return
	end
	plot:SetAttribute("OwnerUserId", 0)
	walkers[plot] = nil
	local display = plot:FindFirstChild("Display")
	if display then
		display:Destroy()
	end
	local pad = plot.PrimaryPart
	local prompt = pad and pad:FindFirstChild("SlotPrompt")
	if prompt then
		prompt:Destroy()
	end
	setSign(plot, "Empty Sanctuary", "")
	plotOf[player] = nil
end

function SanctuaryService.plotOf(player: Player): Model?
	return plotOf[player]
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

function SanctuaryService.start()
	plotsFolder = Workspace:WaitForChild("Map"):WaitForChild("SanctuaryPlots") :: Folder

	RemoteManager.event("EquipAnimal").OnServerEvent:Connect(function(player, uid)
		SanctuaryService.equip(player, uid :: any)
	end)
	RemoteManager.event("PlaceAnimal").OnServerEvent:Connect(function(player, slotIndex)
		SanctuaryService.place(player, slotIndex)
	end)
	RemoteManager.event("RemoveAnimal").OnServerEvent:Connect(function(player, uid)
		SanctuaryService.remove(player, uid :: any)
	end)
	RemoteManager.event("BuySlot").OnServerEvent:Connect(function(player)
		SanctuaryService.buySlot(player)
	end)

	local function onAdded(player: Player)
		-- A new body drops what the old one was carrying; taking out the
		-- melter puts the pet away too.
		player.CharacterAdded:Connect(function(character)
			setCarried(player, nil)
			character.ChildAdded:Connect(function(child)
				if child:IsA("Tool") and carried[player] then
					setCarried(player, nil)
				end
			end)
		end)
		-- Wait for the profile, then take a plot.
		task.spawn(function()
			for _ = 1, 100 do
				if PlayerDataService.get(player) then
					break
				end
				task.wait(0.1)
			end
			if player.Parent then
				claimPlot(player)
			end
		end)
	end

	Players.PlayerAdded:Connect(onAdded)
	for _, player in ipairs(Players:GetPlayers()) do
		onAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		releasePlot(player)
		carry[player] = nil
		carried[player] = nil
		justPlaced[player] = nil
	end)

	-- Expanding a plot is a prompt on the plot itself, not a remote the client
	-- can call for someone else's plot.
	game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt, player)
		if prompt.Name ~= "SlotPrompt" then
			return
		end
		local plot = plotOf[player]
		if plot and prompt:IsDescendantOf(plot) then
			SanctuaryService.buySlot(player)
		end
	end)

	-- Walk the animals. One loop for the whole server, at a rate well under
	-- the frame rate: this is idle scenery, and a plot full of pets must not
	-- cost more than the ice fields do.
	task.spawn(function()
		local rng = Random.new()
		local last = os.clock()
		while true do
			task.wait(1 / WANDER_HZ)
			local now = os.clock()
			local dt = math.min(now - last, 0.5)
			last = now

			for plot, list in pairs(walkers) do
				if not plot.Parent then
					walkers[plot] = nil
					continue
				end
				for _, walker in ipairs(list) do
					local model = walker.model
					if not model.Parent then
						continue
					end
					local at = model:GetPivot().Position
					local flat = Vector3.new(at.X, walker.origin.Y, at.Z)
					local toTarget = walker.target - flat
					local distance = toTarget.Magnitude

					if now < walker.waitUntil then
						continue
					end
					if distance < 0.6 then
						-- Arrived: stand still a moment, then choose again.
						walker.waitUntil = now + rng:NextNumber(1.5, 6)
						walker.target = pickTarget(walker, rng)
						walker.speed = rng:NextNumber(1.6, 3.2)
						continue
					end

					local step = math.min(walker.speed * dt, distance)
					local direction = toTarget / distance
					local next = flat + direction * step
					-- A small bob tied to distance travelled, so the stride reads
					-- as walking rather than sliding.
					local bob = math.abs(math.sin(now * walker.speed * 2.4 + walker.phase)) * 0.22
					-- Models are built facing +Z and lookAt points -Z, so turn
					-- them round to walk head first.
					model:PivotTo(CFrame.lookAt(
						next + Vector3.new(0, bob, 0),
						next - direction + Vector3.new(0, bob, 0)
					))
				end
			end
		end
	end)

	-- Income.
	task.spawn(function()
		while true do
			task.wait(1)
			for _, player in ipairs(Players:GetPlayers()) do
				local profile = PlayerDataService.get(player)
				if profile then
					local rate = 0
					for _, uid in ipairs(profile.sanctuary) do
						local record = findRecord(profile, uid)
						if record and not record.unstable then
							rate += record.income or 0
						end
					end
					if rate > 0 then
						local pending = (carry[player] or 0) + rate
						local whole = math.floor(pending)
						carry[player] = pending - whole
						if whole > 0 then
							EconomyService.addCoins(player, whole, "plotIncome")
						end
					end
				end
			end
		end
	end)
end

return SanctuaryService
