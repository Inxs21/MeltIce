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
local SanctuaryBorderConfig = require(Shared.Config.SanctuaryBorderConfig)
local SanctuaryBorderService = require(script.Parent.SanctuaryBorderService)

local SanctuaryService = {}

local equippedCallbacks: { (Player, string) -> () } = {}
local placedCallbacks: { (Player, string, number) -> () } = {}
local incomeCallbacks: { (Player, number) -> () } = {}

function SanctuaryService.onEquipped(fn: (Player, string) -> ())
	table.insert(equippedCallbacks, fn)
end
function SanctuaryService.onPlaced(fn: (Player, string, number) -> ())
	table.insert(placedCallbacks, fn)
end
function SanctuaryService.onIncomePaid(fn: (Player, number) -> ())
	table.insert(incomeCallbacks, fn)
end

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
-- Size and life
---------------------------------------------------------------------------
-- Sanctuary animals are shown small and cute, not at field scale: at full
-- size a Mammoth stood 9 studs tall in a 21-stud yard and a Polar Bear
-- towered over its owner. Heights are squeezed into a 1.5 to 3.8 stud band
-- (a player is about 5), keeping the order -- a Mammoth is still the biggest
-- thing in the yard -- with the record's weight scale kept as a gentle
-- +-15%.
--
-- The server only places them. Running, hopping and playing is done by each
-- client (SanctuaryLife), at frame rate and with no network cost: moving
-- every part of every pet from the server, 15 times a second, was both
-- choppy and the busiest thing on the wire.

local CUTE_MIN = 1.55
local CUTE_SLOPE = 0.25

local function cuteHeight(naturalHeight: number, weightScale: number): number
	local base = CUTE_MIN + math.max(0, naturalHeight - 1.8) * CUTE_SLOPE
	return base * math.clamp(math.sqrt(weightScale), 0.85, 1.15)
end

SanctuaryService.cuteHeight = cuteHeight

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

-- The expand pad: a glowing plate just inside the gate, beside the path, with
-- a sign over it. It used to be a prompt on the plot's centre, which put a
-- floating panel in the middle of the yard and hid the animals behind it.
local function buildExpandPad(plot: Model): Model?
	local ground = plot.PrimaryPart
	local door = plot:GetAttribute("DoorPoint")
	if not ground or typeof(door) ~= "Vector3" then
		return nil
	end
	local centre = ground.Position
	local outward = Vector3.new(door.X - centre.X, 0, door.Z - centre.Z)
	if outward.Magnitude < 0.1 then
		return nil
	end
	outward = outward.Unit
	local side = outward:Cross(Vector3.yAxis).Unit
	local top = ground.Position.Y + ground.Size.Y / 2
	-- 3.5 studs in from the fence, 8 to one side of the gate: on the paved
	-- ring between fence and yard, where you pass it walking in. Whichever
	-- side is free of the plot's decorations (a sled, a bench) wins.
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { ground }
	for _, name in ipairs({ "Yard", "Display", "Slots" }) do
		local child = plot:FindFirstChild(name)
		if child then
			table.insert(ignore, child)
		end
	end
	overlap.FilterDescendantsInstances = ignore
	-- Decorations are mostly CanQuery-off meshes, which a spatial query never
	-- sees (the sled and snowball pile by Plot_2's gate were missed that
	-- way), so their bounding boxes are checked directly as well.
	local props: { { c: Vector3, h: Vector3 } } = {}
	local dressing = plot:FindFirstChild("Dressing")
	if dressing then
		for _, d in ipairs(dressing:GetChildren()) do
			local cf: CFrame?, size: Vector3? = nil, nil
			if d:IsA("Model") then
				cf, size = d:GetBoundingBox()
			elseif d:IsA("BasePart") then
				cf, size = d.CFrame, d.Size
			end
			if cf and size then
				-- Axis-aligned extent of a possibly turned box, on the ground.
				local r, l = cf.RightVector, cf.LookVector
				local hx = math.abs(r.X) * size.X / 2 + math.abs(l.X) * size.Z / 2
				local hz = math.abs(r.Z) * size.X / 2 + math.abs(l.Z) * size.Z / 2
				table.insert(props, { c = cf.Position, h = Vector3.new(hx, 0, hz) })
			end
		end
	end
	local PAD_HALF = 2.0 -- the plate, with a little room round it
	local function blocked(at: Vector3): boolean
		for _, prop in ipairs(props) do
			if math.abs(prop.c.X - at.X) < prop.h.X + PAD_HALF and math.abs(prop.c.Z - at.Z) < prop.h.Z + PAD_HALF then
				return true
			end
		end
		local hits = Workspace:GetPartBoundsInBox(CFrame.new(at + Vector3.new(0, 1.6, 0)), Vector3.new(3.6, 3, 4.6), overlap)
		for _, hit in ipairs(hits) do
			if hit:IsDescendantOf(plot) or hit.CanCollide then
				return true
			end
		end
		return false
	end
	local entry = Vector3.new(door.X, top, door.Z) - outward * 3.5
	local spot = entry + side * 8
	local candidates = {}
	for _, offset in ipairs({ 8, 6.5, 9.5, 11 }) do
		table.insert(candidates, entry + side * offset)
		table.insert(candidates, entry - side * offset)
	end
	for _, candidate in ipairs(candidates) do
		if not blocked(candidate) then
			spot = candidate
			break
		end
	end
	local facing = CFrame.lookAt(spot, spot + outward)

	local model = Instance.new("Model")
	model.Name = "ExpandPad"

	local function part(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = material
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	-- An octagonal plate: two squares turned 45 degrees, rim and glowing face.
	local base = part("Base", Vector3.new(3.2, 0.3, 3.2), facing * CFrame.new(0, 0.15, 0), Palette.shade("Stone", -1), Enum.Material.SmoothPlastic)
	part("Base2", Vector3.new(3.2, 0.3, 3.2), facing * CFrame.new(0, 0.15, 0) * CFrame.Angles(0, math.rad(45), 0), Palette.shade("Stone", -1), Enum.Material.SmoothPlastic)
	local glow = part("Glow", Vector3.new(2.5, 0.06, 2.5), facing * CFrame.new(0, 0.32, 0), Palette.shade("Gold", 1), Enum.Material.Neon)
	part("Glow2", Vector3.new(2.5, 0.06, 2.5), facing * CFrame.new(0, 0.32, 0) * CFrame.Angles(0, math.rad(45), 0), Palette.shade("Gold", 1), Enum.Material.Neon)
	glow:SetAttribute("Pulse", true)

	-- A small floating label instead of a signpost: the plot's own name
	-- sign stands just outside the fence on this side and already lists the
	-- slots, so a second board only cluttered the gate.
	local gui = Instance.new("BillboardGui")
	gui.Name = "Board"
	gui.Size = UDim2.fromOffset(110, 44)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 2.2, 0)
	gui.MaxDistance = 45
	gui.LightInfluence = 0
	gui.Parent = base
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 232, 150)
	label.TextStrokeTransparency = 0.2
	label.Text = "+1 SLOT"
	label.Parent = gui

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "SlotPrompt"
	prompt.ActionText = "Expand Sanctuary"
	prompt.ObjectText = "Your Sanctuary"
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.UIOffset = Vector2.new(0, 40)
	prompt.Parent = base

	model.PrimaryPart = base
	model.Parent = plot
	return model
end

-- Keep the pad's prompt and sign current, so the price is readable from the
-- path without opening anything.
local function refreshPrompt(plot: Model, profile: Types.Profile)
	local pad = plot:FindFirstChild("ExpandPad")
	if not pad then
		return
	end
	local prompt = pad:FindFirstChild("SlotPrompt", true) :: ProximityPrompt?
	local board = pad:FindFirstChild("Board", true)
	local label = board and board:FindFirstChild("Text", true) :: TextLabel?
	local full = profile.sanctuarySlots >= EconomyConfig.SANCTUARY_MAX_SLOTS
	if prompt then
		prompt.Enabled = not full
		if not full then
			local price = EconomyConfig.slotPrice(profile.sanctuarySlots)
			prompt.ActionText = `Expand to {profile.sanctuarySlots + 1} slots`
			prompt.ObjectText = `{Format.coins(price)} coins`
		end
	end
	if label then
		label.Text = if full
			then "FULL SIZE"
			else `+1 SLOT\n{Format.coins(EconomyConfig.slotPrice(profile.sanctuarySlots))}`
	end
	for _, name in ipairs({ "Glow", "Glow2" }) do
		local g = pad:FindFirstChild(name) :: BasePart?
		if g then
			g.Color = if full then Palette.shade("Stone", 1) else Palette.shade("Gold", 1)
		end
	end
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
				-- Shrink to the cute band before it is placed, so it stands
				-- on the ground at its new size.
				local natural = model:GetExtentsSize().Y
				local weight = record.scale or 1
				local target = cuteHeight(natural / math.max(weight, 0.01), weight)
				if natural > 0.01 then
					model:ScaleTo(model:GetScale() * target / natural)
				end
				AnimalBuilder.placeOnGround(model, pad.Position + Vector3.new(0, 0.3, 0), 0)
				model:SetAttribute("PetHeight", target)
				model:SetAttribute("Rarity", record.rarity)
				model.Parent = display

				-- A small tag over each animal, so a visitor can read a plot.
				local head = model.PrimaryPart
				if head then
					local billboard = Instance.new("BillboardGui")
					billboard.Name = "Tag"
					billboard.Size = UDim2.new(0, 120, 0, 26)
					billboard.StudsOffsetWorldSpace = Vector3.new(0, target * 0.75 + 0.8, 0)
					-- Close range only: at 90 studs a walk past full plots put dozens
					-- of earning tags on screen at once (2026-12-22 clutter pass).
					billboard.MaxDistance = 35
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
	for _, fn in ipairs(equippedCallbacks) do
		task.spawn(fn, player, uid)
	end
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
	for _, fn in ipairs(placedCallbacks) do
		task.spawn(fn, player, uid, slotIndex)
	end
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

	local plot = plotOf[player]
	local oldTheme = if plot then SanctuaryBorderService.getTheme(plot) else SanctuaryBorderConfig.themeForSlots(profile.sanctuarySlots)
	profile.sanctuarySlots += 1
	local newTheme = SanctuaryBorderConfig.themeForSlots(profile.sanctuarySlots)
	local tierChanged = (newTheme ~= oldTheme)

	if plot and tierChanged then
		SanctuaryBorderService.applyTheme(plot, newTheme)
	end

	PlayerDataService.replicate(player)
	render(player)

	local detail = if tierChanged
		then `Upgraded to {(SanctuaryBorderConfig.get(newTheme) or { displayName = newTheme }).displayName} ({profile.sanctuarySlots} pet slots)!`
		else `Your Sanctuary now holds {profile.sanctuarySlots} pets`
	RemoteManager.event("Purchased"):FireClient(player, if tierChanged then "Sanctuary Tier Up!" else "Sanctuary Slot", detail, price)

	if plot then
		local plotIndex = (plot:GetAttribute("PlotIndex") :: number?) or 0
		RemoteManager.event("SanctuaryUpgraded"):FireAllClients(plotIndex, profile.sanctuarySlots, oldTheme, newTheme, tierChanged, player.UserId)
	end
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
				local targetTheme = SanctuaryBorderConfig.themeForSlots(profile.sanctuarySlots)
				if SanctuaryBorderService.getTheme(plot) ~= targetTheme then
					SanctuaryBorderService.applyTheme(plot, targetTheme)
				end
				PlayerDataService.replicate(player)
			end

			-- Buying the next slot happens on the pad by the gate.
			if not plot:FindFirstChild("ExpandPad") then
				buildExpandPad(plot)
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
	local display = plot:FindFirstChild("Display")
	if display then
		display:Destroy()
	end
	local expand = plot:FindFirstChild("ExpandPad")
	if expand then
		expand:Destroy()
	end
	if SanctuaryBorderService.getTheme(plot) ~= SanctuaryBorderConfig.DEFAULT_THEME then
		SanctuaryBorderService.applyTheme(plot, SanctuaryBorderConfig.DEFAULT_THEME)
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

	-- The old prompt on each plot's centre pad, if a place file still has
	-- one from before the expand pad existed.
	for _, plot in ipairs(plotsFolder:GetChildren()) do
		local ground = plot:IsA("Model") and plot.PrimaryPart
		local stale = ground and ground:FindFirstChild("SlotPrompt")
		if stale then
			stale:Destroy()
		end
	end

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
							for _, fn in ipairs(incomeCallbacks) do
								task.spawn(fn, player, whole)
							end
						end
					end
				end
			end
		end
	end)
end

return SanctuaryService
