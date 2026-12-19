--!strict
-- BagController
-- The Bag window: the animals you own, the one you have picked, and your gear.
--
-- Nothing here decides a price or moves a coin. Every button sends a uid or a
-- tool id and the server recomputes everything from its own copy.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared.Util.Format)
local AnimalConfig = require(Shared.Config.AnimalConfig)
local ToolConfig = require(Shared.Config.ToolConfig)
local EconomyConfig = require(Shared.Config.EconomyConfig)
local Types = require(Shared.Types)

local UITheme = require(script.Parent.UITheme)
local PetCard = require(script.Parent.PetCard)
local Windows = require(script.Parent.Windows)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local BagController = {}

local W, H = 920, 580

local holder: Frame
local well: Frame
local countLabel: TextLabel
local sortButton: TextButton
local sortText: TextLabel
local dirButton: TextButton
local dirText: TextLabel
local sortMenu: Frame
local selectButton: TextButton
local selectText: TextLabel
local sellBar: Frame
local pickedText: TextLabel
local totalText: TextLabel
local sellPickedButton: TextButton
local modal: Frame
local modalTitle: TextLabel
local modalSub: TextLabel
local tabButtons: { [string]: TextButton } = {}

local view: Types.ProfileView? = nil
local selectedUid: string? = nil
local tab = "ANIMALS"
local stopSpin: () -> () = function() end

-- The grid and the gear list are built once and kept. A profile update (which
-- arrives every second while the plot pays out) only swaps the cards whose
-- pet actually changed, so the scroll position, the preview's spin and the
-- player's place in a long list all survive it.
local grid: ScrollingFrame
local gearList: ScrollingFrame
local emptyLabel: TextLabel
local cards: { [string]: { button: TextButton, key: string } } = {}
local detail: Instance? = nil
local detailKey = ""
local gearKey = ""

-- Grid geometry, in the window's own design units.
-- Spacious 2-column grid beside the permanent showcase detail panel.
local CELL = Vector2.new(150, 194)
local GAP = 12
local GRID_PAD = 10
local FULL_WIDTH = W - 52
local NARROW_WIDTH = 342

-- Every sort runs both ways. `first` is the direction a player usually wants
-- (newest, rarest, heaviest, A-Z); the toggle flips to `second`.
local SORTS = {
	{ id = "Date", label = "Date", first = "Newest", second = "Oldest" },
	{ id = "Rarity", label = "Rarity", first = "Rarest", second = "Commonest" },
	{ id = "Weight", label = "Weight", first = "Heaviest", second = "Lightest" },
	{ id = "Value", label = "Value", first = "Highest", second = "Lowest" },
	{ id = "Income", label = "Income", first = "Highest", second = "Lowest" },
	{ id = "Name", label = "Name", first = "A to Z", second = "Z to A" },
}
-- Kept for the whole session, so closing and reopening the Bag keeps them.
local sortIndex = 1
local sortFirst = true

-- Select mode: tick pets, see the total, sell them together.
local selectMode = false
local picked: { [string]: boolean } = {}

local function remote(name: string): RemoteEvent
	return ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(name) :: RemoteEvent
end

local function carriedUid(): string?
	local uid = player:GetAttribute("CarriedPet")
	return if type(uid) == "string" then uid else nil
end
BagController.carriedUid = carriedUid

local function isPlaced(uid: string): boolean
	if not view then
		return false
	end
	for _, placed in ipairs(view.sanctuary) do
		if placed == uid then
			return true
		end
	end
	return false
end
BagController.isPlaced = isPlaced

local function rarityRank(rarity: string): number
	for index, name in ipairs(AnimalConfig.RarityOrder) do
		if name == rarity then
			return index
		end
	end
	return 0
end

-- The value a sort compares. Bigger = comes first in the `first` direction
-- (except Name, where A comes first).
local function sortValue(record: Types.AnimalRecord, id: string): any
	if id == "Rarity" then
		return rarityRank(record.rarity)
	elseif id == "Value" then
		return record.value
	elseif id == "Income" then
		return record.income or 0
	elseif id == "Weight" then
		return record.weight
	elseif id == "Name" then
		return string.lower(PetCard.speciesName(record))
	end
	return record.caughtAt
end

local function sortedRecords(): { Types.AnimalRecord }
	if not view then
		return {}
	end
	local list = table.clone(view.inventory)
	local id = SORTS[sortIndex].id
	local keys: { [string]: any } = {}
	for _, r in ipairs(list) do
		keys[r.uid] = sortValue(r, id)
	end
	-- Name: A first means ascending; every other sort leads with the biggest.
	local ascending = if id == "Name" then sortFirst else not sortFirst
	table.sort(list, function(a, b)
		local ka, kb = keys[a.uid], keys[b.uid]
		if ka ~= kb then
			if ascending then return ka < kb else return ka > kb end
		end
		-- Ties always break the same way, whatever the direction: newest
		-- first, then by uid, so equal pets never swap places on a refresh.
		if id ~= "Date" and a.caughtAt ~= b.caughtAt then
			return a.caughtAt > b.caughtAt
		end
		return a.uid < b.uid
	end)
	return list
end

local function sellable(record: Types.AnimalRecord): boolean
	return not record.locked and not record.unstable and not isPlaced(record.uid) and carriedUid() ~= record.uid
end

-- The ticked pets that can still be sold, and their shown value. The server
-- re-prices every one itself; this number is only the preview.
local function selection(): ({ string }, number)
	local uids, total = {}, 0
	if not view then
		return uids, 0
	end
	for _, record in ipairs(view.inventory) do
		if picked[record.uid] and sellable(record) then
			table.insert(uids, record.uid)
			total += record.value
		end
	end
	return uids, total
end

local function checkbox(card: GuiObject, on: boolean)
	local box = UITheme.slice(card, "Check", "Gem", 34, UITheme.IMG.Gem[if on then "Green" else "Ice"])
	box.AnchorPoint = Vector2.new(1, 0)
	box.Position = UDim2.new(1, -4, 0, 30)
	box.Size = UDim2.fromOffset(34, 34)
	box.ZIndex = 8
	local tick = UITheme.label(box, "Tick", if on then "✓" else "", 24, UITheme.WHITE, 2)
	tick.Size = UDim2.fromScale(1, 1)
	tick.ZIndex = 9
end

local function selectedRecord(): Types.AnimalRecord?
	if not view or not selectedUid then
		return nil
	end
	for _, r in ipairs(view.inventory) do
		if r.uid == selectedUid then
			return r
		end
	end
	return nil
end

local function scroller(parent: Instance, name: string): ScrollingFrame
	local s = Instance.new("ScrollingFrame")
	s.Name = name
	s.BackgroundTransparency = 1
	s.BorderSizePixel = 0
	s.ScrollBarThickness = 8
	s.ScrollBarImageColor3 = Color3.fromRGB(150, 200, 255)
	s.AutomaticCanvasSize = Enum.AutomaticSize.Y
	s.CanvasSize = UDim2.new()
	s.ScrollingDirection = Enum.ScrollingDirection.Y
	s.Parent = parent
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = s
	return s
end

---------------------------------------------------------------------------
-- Selected pet
---------------------------------------------------------------------------

local function statRow(parent: Instance, y: number, iconId: string, text: string)
	local row = Instance.new("Frame")
	row.Name = "Stat"
	row.BackgroundTransparency = 1
	row.Position = UDim2.fromOffset(0, y)
	row.Size = UDim2.new(1, 0, 0, 34)
	row.Parent = parent
	UITheme.icon(row, "Glyph", iconId, UDim2.fromOffset(30, 30), UDim2.fromOffset(0, 2))
	local t = UITheme.label(row, "Text", text, 22, UITheme.WHITE, 2.4)
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.Position = UDim2.fromOffset(40, 0)
	t.Size = UDim2.new(1, -40, 1, 0)
	return t
end

-- A button that needs a second press within three seconds to act.
local function twoStep(b: TextButton, label: TextLabel, armedText: string, act: () -> ())
	local armed = false
	local normalText = label.Text
	b.Activated:Connect(function()
		if not b.Active then
			return
		end
		if armed then
			armed = false
			act()
			return
		end
		armed = true
		label.Text = armedText
		UITheme.setGlossy(b, "Green", true)
		task.delay(3, function()
			if armed and b.Parent then
				armed = false
				label.Text = normalText
				UITheme.setGlossy(b, "Gold", true)
			end
		end)
	end)
end

local function buildDetail(parent: Instance, record: Types.AnimalRecord)
	local panel = UITheme.panel9(parent, "Detail", 140)
	panel.Position = UDim2.fromOffset(348, 6)
	panel.Size = UDim2.new(1, -354, 1, -12)
	panel.ImageColor3 = Color3.fromRGB(22, 108, 224)

	-- The animal, turning slowly above a glowing ice pedestal.
	local stage = UITheme.panel9(panel, "Stage", 110)
	stage.Position = UDim2.fromOffset(14, 14)
	stage.Size = UDim2.new(0, 232, 1, -108)
	stage.ImageColor3 = Color3.fromRGB(16, 134, 246)
	local pedestal = UITheme.icon(stage, "Pedestal", UITheme.IMG.Pedestal, UDim2.fromOffset(214, 100), UDim2.new(0.5, -107, 1, -106))
	pedestal.ImageColor3 = Color3.fromRGB(130, 242, 255)
	pedestal.ZIndex = 2
	TweenService:Create(pedestal, TweenInfo.new(1.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { ImageTransparency = 0.12 }):Play()
	for k, spot in ipairs({ Vector2.new(20, 22), Vector2.new(192, 44), Vector2.new(28, 120), Vector2.new(198, 132), Vector2.new(112, 16) }) do
		local star = UITheme.label(stage, "Sparkle", if k % 2 == 0 then "✦" else "✧", 15 + (k % 3) * 4, Color3.fromRGB(220, 248, 255), 0)
		star.Size = UDim2.fromOffset(20, 20)
		star.Position = UDim2.fromOffset(spot.X, spot.Y)
		star.ZIndex = 4
		TweenService:Create(star, TweenInfo.new(1 + k * 0.3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { TextTransparency = 0.85 }):Play()
	end
	local holderFrame = Instance.new("Frame")
	holderFrame.Name = "Animal"
	holderFrame.BackgroundTransparency = 1
	holderFrame.Position = UDim2.fromOffset(16, 14)
	holderFrame.Size = UDim2.new(1, -32, 1, -64)
	holderFrame.ZIndex = 3
	holderFrame.Parent = stage
	local vp, stop = PetCard.preview(holderFrame, record, true)
	vp.ZIndex = 3
	stopSpin = stop

	local info = Instance.new("Frame")
	info.Name = "Info"
	info.BackgroundTransparency = 1
	info.Position = UDim2.fromOffset(262, 16)
	info.Size = UDim2.new(1, -276, 0, 260)
	info.Parent = panel

	local name = UITheme.label(info, "Name", PetCard.speciesName(record), 38, UITheme.WHITE, 3.8)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Size = UDim2.new(1, 0, 0, 44)
	name.TextScaled = true
	local nameCap = Instance.new("UITextSizeConstraint")
	nameCap.MaxTextSize = 38
	nameCap.Parent = name

	local chip = UITheme.gem(info, "Rarity", "White", 34, UITheme.rarityColor(record.rarity))
	chip.Position = UDim2.fromOffset(0, 48)
	chip.Size = UDim2.fromOffset(164, 34)
	local cl = UITheme.label(chip, "Label", record.rarity:upper(), 19, UITheme.WHITE, 2.4)
	cl.Size = UDim2.new(1, 0, 1, -1)

	local mutation = AnimalConfig.mutation(record.mutation)
	local mutationName = if record.mutation == "Normal" or not mutation then "None" else (mutation :: any).name or record.mutation
	statRow(info, 94, UITheme.ICONS.Dna, `Mutation: {mutationName}`)
	statRow(info, 132, UITheme.ICONS.Kettlebell, `Weight: {Format.weight(record.weight)}`)
	statRow(info, 170, UITheme.ICONS.Coin, `Value: {Format.coins(record.value)}`)
	local inc = statRow(info, 208, UITheme.ICONS.Income, `Income: +{Format.rate(record.income or 0)}/s`)
	inc.TextColor3 = UITheme.INCOME

	-- Actions.
	local placed = isPlaced(record.uid)
	local usable = not record.unstable
	local bar = Instance.new("Frame")
	bar.Name = "Actions"
	bar.BackgroundTransparency = 1
	bar.AnchorPoint = Vector2.new(0, 1)
	bar.Position = UDim2.new(0, 14, 1, -14)
	bar.Size = UDim2.new(1, -28, 0, 56)
	bar.Parent = panel
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.Padding = UDim.new(0, 10)
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = bar

	-- Pets are placed at the plot, not from here: Equip puts the pet in the
	-- player's arms, and they set it down on one of their own empty spots.
	local held = carriedUid() == record.uid
	local primaryText = if placed then "Take Back" elseif held then "Put Away" else "Equip"
	local primaryColour = if not usable then "Grey" elseif placed then "Blue" elseif held then "Purple" else "Green"
	local primary = UITheme.glossy(bar, "Equip", primaryText, primaryColour, UDim2.fromOffset(166, 52), 22)
	primary.LayoutOrder = 1
	UITheme.setGlossy(primary, primaryColour, usable)
	primary.Activated:Connect(function()
		if not usable then return end
		if placed then
			remote("RemoveAnimal"):FireServer(record.uid)
		elseif held then
			remote("EquipAnimal"):FireServer(nil)
		else
			remote("EquipAnimal"):FireServer(record.uid)
		end
	end)

	local canSell = usable and not placed and not held and not record.locked
	local sellText = if record.unstable then "Frozen" elseif placed then "In Sanctuary" elseif held then "Held" elseif record.locked then "Locked" else "Sell"
	local sell, sellLabel = UITheme.priceButton(bar, "Sell", sellText, UDim2.fromOffset(152, 52), 22)
	sell.LayoutOrder = 2
	UITheme.setGlossy(sell, if canSell then "Gold" else "Grey", canSell)
	if canSell then
		twoStep(sell, sellLabel, `Sell {Format.coins(record.value)}?`, function()
			remote("SellAnimal"):FireServer(record.uid)
			selectedUid = nil
		end)
	end

	local lock, lockLabel = UITheme.glossy(bar, "Lock", if record.locked then "Unlock" else "Lock", "Purple", UDim2.fromOffset(152, 52), 22)
	lock.LayoutOrder = 3
	local pad = UITheme.icon(lock, "Padlock", UITheme.ICONS.Padlock, UDim2.fromOffset(32, 32), UDim2.fromOffset(14, 10))
	pad.ZIndex = lock.ZIndex + 1
	lockLabel.Position = UDim2.fromOffset(34, 0)
	lockLabel.Size = UDim2.new(1, -40, 1, -2)
	lock.Activated:Connect(function()
		remote("ToggleLock"):FireServer(record.uid)
	end)

	local note = UITheme.label(panel, "Note",
		if record.unstable then "Carry it home through the portal to thaw it."
		elseif held then "Go to your Sanctuary and click a glowing spot to set it down."
		elseif placed then "In your Sanctuary, earning coins every second."
		elseif record.locked then "Locked pets are never sold. Equip it to take it to your Sanctuary."
		else "Equip it, then place it in your Sanctuary to earn coins.", 15, Color3.fromRGB(186, 230, 255), 1.6)
	note.AnchorPoint = Vector2.new(0, 1)
	note.Position = UDim2.new(0, 14, 1, -76)
	note.Size = UDim2.new(1, -28, 0, 20)
end

---------------------------------------------------------------------------
-- Gear
---------------------------------------------------------------------------

local function buildGearRow(parent: Instance, tool: ToolConfig.Tool, order: number)
	local owned = view ~= nil and view.ownedTools[tool.id] == true
	local equipped = view ~= nil and view.equippedTool == tool.id

	local row = UITheme.frost(parent, tool.id, 120, equipped)
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -16, 0, 66)
	if equipped then
		row.ImageColor3 = Color3.fromRGB(200, 255, 220)
	end

	UITheme.icon(row, "Icon", UITheme.ICONS[tool.id] or UITheme.ICONS.Coin, UDim2.fromOffset(60, 52), UDim2.fromOffset(10, 6))

	local name = UITheme.label(row, "Name", tool.name, 22, UITheme.WHITE, 2.2)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Position = UDim2.fromOffset(84, 8)
	name.Size = UDim2.new(1, -280, 0, 26)

	local stats = UITheme.label(row, "Stats", `{tool.meltPerSecond} heat/s  -  {tool.range} stud reach`, 16, Color3.fromRGB(255, 226, 120), 1.6)
	stats.TextXAlignment = Enum.TextXAlignment.Left
	stats.Position = UDim2.fromOffset(84, 34)
	stats.Size = UDim2.new(1, -280, 0, 20)

	local size = UDim2.fromOffset(180, 46)
	local b: TextButton
	if equipped then
		b = UITheme.glossy(row, "State", "✓ Equipped", "Green", size, 19)
		UITheme.setGlossy(b, "Green", false)
	elseif owned then
		b = UITheme.glossy(row, "Equip", "Equip", "Green", size, 21)
		b.Activated:Connect(function()
			remote("EquipTool"):FireServer(tool.id)
		end)
	else
		b = UITheme.priceButton(row, "Buy", Format.coins(tool.price), size, 21)
		-- Buying happens in the Shop window, where the price is confirmed.
		b.Activated:Connect(function()
			Windows.open("Shop")
		end)
	end
	b.AnchorPoint = Vector2.new(1, 0.5)
	b.Position = UDim2.new(1, -12, 0.5, 0)
end

---------------------------------------------------------------------------
-- Screen
---------------------------------------------------------------------------

local function columns(width: number): number
	return math.max(1, math.floor((width - GRID_PAD * 2 + GAP) / (CELL.X + GAP)))
end

-- The canvas y of a card's row, for a given grid width.
local function rowTop(order: number, width: number): number
	return GRID_PAD + math.floor((order - 1) / columns(width)) * (CELL.Y + GAP)
end

local function recordKey(record: Types.AnimalRecord): string
	return table.concat({
		record.uid, record.species, record.mutation, tostring(record.value), tostring(record.income),
		tostring(record.weight), tostring(record.locked), tostring(record.unstable),
		tostring(isPlaced(record.uid)), tostring(carriedUid() == record.uid),
	}, "|")
end

local function select(uid: string?)
	-- Keep the clicked card where it was on screen while the grid narrows or
	-- widens around the detail panel. Measured in real pixels, after layout.
	local target = uid or selectedUid
	local button = target and cards[target] and cards[target].button
	local before = if button then button.AbsolutePosition.Y - grid.AbsolutePosition.Y else nil
	local widthChanges = (selectedUid == nil) ~= (uid == nil)

	selectedUid = uid
	BagController.refresh()

	if button and before and widthChanges then
		task.spawn(function()
			RunService.RenderStepped:Wait()
			if not button.Parent then
				button = target and cards[target] and cards[target].button
			end
			if not button then
				return
			end
			local now = button.AbsolutePosition.Y - grid.AbsolutePosition.Y
			local y = grid.CanvasPosition.Y + (now - before)
			local maxY = math.max(0, grid.AbsoluteCanvasSize.Y - grid.AbsoluteWindowSize.Y)
			grid.CanvasPosition = Vector2.new(0, math.clamp(y, 0, maxY))
		end)
	end
end

local function buildGear()
	local key = if view then `{view.equippedTool}|{table.concat((function()
		local owned = {}
		for id, yes in pairs(view.ownedTools) do if yes then table.insert(owned, id) end end
		table.sort(owned)
		return owned
	end)(), ",")}` else ""
	if key == gearKey then
		return
	end
	gearKey = key
	for _, child in ipairs(gearList:GetChildren()) do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
	for order, toolId in ipairs(ToolConfig.Order) do
		local tool = ToolConfig.get(toolId)
		if tool then
			buildGearRow(gearList, tool, order)
		end
	end
end

local function closeDetail()
	stopSpin()
	stopSpin = function() end
	if detail then
		detail:Destroy()
		detail = nil
	end
	detailKey = ""
end

-- resetScroll: only for things the player chose to reorder (tab, sort).
function BagController.refresh(resetScroll: boolean?)
	if not holder or not holder.Visible then
		return
	end

	for name, b in pairs(tabButtons) do
		UITheme.setGlossy(b, if name == tab then "Blue" else "DarkBlue", true)
	end
	local gearTab = tab == "GEAR"
	if gearTab then
		selectMode = false
	end
	sortButton.Visible = not gearTab
	dirButton.Visible = not gearTab
	selectButton.Visible = not gearTab
	grid.Visible = not gearTab
	gearList.Visible = gearTab
	sellBar.Visible = selectMode
	well.Size = if selectMode then UDim2.new(1, 0, 1, -56 - 70) else UDim2.new(1, 0, 1, -56)
	selectText.Text = if selectMode then "Done" else "Select"
	UITheme.setGlossy(selectButton, if selectMode then "Blue" else "Gold", true)
	local s = SORTS[sortIndex]
	sortText.Text = `Sort: {s.label}`
	-- In words, not arrows: the arrow glyphs render tiny in this font, and
	-- "Heaviest first" needs no explaining.
	dirText.Text = (if sortFirst then s.first else s.second) .. " first"

	if gearTab then
		closeDetail()
		emptyLabel.Visible = false
		buildGear()
		if resetScroll then
			gearList.CanvasPosition = Vector2.zero
		end
		local equipped = if view then ToolConfig.get(view.equippedTool) else nil
		countLabel.Text = if equipped then `Melter: {equipped.name}` else ""
		return
	end

	local records = sortedRecords()
	-- Forget ticks on pets that can no longer be sold (sold, locked, placed, held).
	local still: { [string]: boolean } = {}
	for _, record in ipairs(records) do
		if picked[record.uid] and sellable(record) then
			still[record.uid] = true
		end
	end
	picked = still

	-- Always show the clean 2-column grid + detail showcase when pets exist
	-- (matching the concept layout instead of a crowded 6-column wall).
	if not selectMode and not selectedRecord() and #records > 0 then
		selectedUid = records[1].uid
	end
	local chosen = if selectMode then nil else selectedRecord()
	grid.Size = if chosen then UDim2.new(0, NARROW_WIDTH, 1, 0) else UDim2.fromScale(1, 1)

	-- Swap only the cards that changed; reorder the rest in place.
	local alive: { [string]: boolean } = {}
	for index, record in ipairs(records) do
		local uid = record.uid
		alive[uid] = true
		local ok = sellable(record)
		local on = selectMode and picked[uid] == true
		local key = recordKey(record) .. "|" .. tostring(uid == selectedUid and not selectMode)
			.. "|" .. tostring(selectMode) .. "|" .. tostring(on)
		local entry = cards[uid]
		if not entry or entry.key ~= key then
			if entry then
				entry.button:Destroy()
			end
			local card = PetCard.card(grid, record, index, {
				placed = isPlaced(uid),
				carried = carriedUid() == uid,
				selected = if selectMode then on else uid == selectedUid,
				dim = selectMode and not ok,
			})
			if selectMode then
				if ok then
					checkbox(card, on)
				end
				card.Activated:Connect(function()
					if ok then
						picked[uid] = not picked[uid] or nil
						BagController.refresh()
					end
				end)
			else
				card.Activated:Connect(function()
					select(uid)
				end)
			end
			cards[uid] = { button = card, key = key }
		else
			entry.button.LayoutOrder = index
		end
	end
	for uid, entry in pairs(cards) do
		if not alive[uid] then
			entry.button:Destroy()
			cards[uid] = nil
		end
	end
	emptyLabel.Visible = #records == 0

	-- The detail panel is rebuilt only when its own pet changes.
	if chosen then
		local key = recordKey(chosen)
		if key ~= detailKey then
			closeDetail()
			buildDetail(well, chosen)
			detail = well:FindFirstChild("Detail")
			detailKey = key
		end
	else
		closeDetail()
	end

	if resetScroll then
		grid.CanvasPosition = Vector2.zero
	end

	local capacity = EconomyConfig.BAG_CAPACITY
	local slots = if view then view.sanctuarySlots else 0
	local onPlot = if view then #view.sanctuary else 0
	countLabel.Text = `{#records}/{capacity} pets\nSanctuary {onPlot}/{slots}`
	countLabel.TextColor3 = if #records >= capacity then Color3.fromRGB(255, 150, 150) else UITheme.WHITE

	local uids, total = selection()
	pickedText.Text = `{#uids} selected`
	totalText.Text = `Total: {Format.commas(total)} coins`
	UITheme.setGlossy(sellPickedButton, if #uids > 0 then "Green" else "Grey", #uids > 0)
end

function BagController.setProfile(next: Types.ProfileView)
	view = next
	if selectedUid and not selectedRecord() then
		selectedUid = nil
	end
	BagController.refresh()
end

function BagController.profile(): Types.ProfileView?
	return view
end

local function show()
	holder.Visible = true
	UITheme.popIn(holder)
	BagController.refresh()
end

local function hide()
	holder.Visible = false
	closeDetail()
	selectMode = false
	picked = {}
	modal.Visible = false
	sortMenu.Visible = false
end

function BagController.setOpen(open: boolean)
	if open then Windows.open("Bag") else Windows.close("Bag") end
end

function BagController.isOpen(): boolean
	return holder ~= nil and holder.Visible
end

function BagController.toggle()
	Windows.toggle("Bag")
end

function BagController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Bag"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 8
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local body, close
	holder, body, close = UITheme.glossWindow(gui, "BagWindow", "BAG", W, H)
	holder.Visible = false
	close.Activated:Connect(function()
		Windows.close("Bag")
	end)

	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.BackgroundTransparency = 1
	bar.Size = UDim2.new(1, 0, 0, 50)
	bar.Parent = body

	for index, name in ipairs({ "ANIMALS", "GEAR" }) do
		local b = UITheme.glossy(bar, name, name, if index == 1 then "Blue" else "DarkBlue",
			UDim2.fromOffset(if index == 1 then 154 else 118, 46), 22)
		b.Position = UDim2.fromOffset(if index == 1 then 0 else 162, 2)
		b.Activated:Connect(function()
			local changed = tab ~= name
			tab = name
			selectedUid = nil
			BagController.refresh(changed)
		end)
		tabButtons[name] = b
	end

	countLabel = UITheme.label(bar, "Count", "", 16, Color3.fromRGB(190, 234, 255), 1.8)
	countLabel.TextXAlignment = Enum.TextXAlignment.Left
	countLabel.Position = UDim2.fromOffset(292, 0)
	countLabel.Size = UDim2.new(1, -292 - 444, 1, 0)
	countLabel.TextSize = 16
	countLabel.LineHeight = 1.08

	-- Sorting: what to sort by (a short dropdown) and which way (a toggle
	-- that says the result in words: Newest / Oldest, Heaviest / Lightest).
	sortButton, sortText = UITheme.glossy(bar, "Sort", "Sort: Date", "DarkBlue", UDim2.fromOffset(152, 42), 18)
	sortButton.AnchorPoint = Vector2.new(1, 0)
	sortButton.Position = UDim2.new(1, -286, 0, 4)

	dirButton, dirText = UITheme.glossy(bar, "Direction", "Newest first", "DarkBlue", UDim2.fromOffset(142, 42), 16)
	dirText.TextScaled = false
	dirText.TextSize = 16
	dirButton.AnchorPoint = Vector2.new(1, 0)
	dirButton.Position = UDim2.new(1, -138, 0, 4)
	dirButton.Activated:Connect(function()
		sortFirst = not sortFirst
		BagController.refresh(true)
	end)

	selectButton, selectText = UITheme.glossy(bar, "Select", "Select", "Gold", UDim2.fromOffset(130, 42), 20)
	selectButton.AnchorPoint = Vector2.new(1, 0)
	selectButton.Position = UDim2.new(1, 0, 0, 4)
	selectButton.Activated:Connect(function()
		selectMode = not selectMode
		picked = {}
		selectedUid = nil
		sortMenu.Visible = false
		BagController.refresh()
	end)

	well = UITheme.well(body, "Well")
	well.Position = UDim2.fromOffset(0, 56)
	well.Size = UDim2.new(1, 0, 1, -56)

	grid = scroller(well, "Grid")
	grid.Size = UDim2.fromScale(1, 1)
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(CELL.X, CELL.Y)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.CellPadding = UDim2.fromOffset(GAP, GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid

	gearList = scroller(well, "Gear")
	gearList.Size = UDim2.fromScale(1, 1)
	gearList.Visible = false
	local gearLayout = Instance.new("UIListLayout")
	gearLayout.Padding = UDim.new(0, 10)
	gearLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	gearLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gearLayout.Parent = gearList

	-- The sort dropdown, over the grid.
	sortMenu = Instance.new("Frame")
	sortMenu.Name = "SortMenu"
	sortMenu.BackgroundTransparency = 1
	sortMenu.AnchorPoint = Vector2.new(1, 0)
	sortMenu.Position = UDim2.new(1, -286, 0, 50)
	sortMenu.Size = UDim2.fromOffset(152, #SORTS * 44)
	sortMenu.ZIndex = 30
	sortMenu.Visible = false
	sortMenu.Parent = body
	-- A dark backing so the choices don't blend into the cards behind.
	local menuBack = Instance.new("Frame")
	menuBack.Name = "Back"
	menuBack.BackgroundColor3 = UITheme.NAVY
	menuBack.BackgroundTransparency = 0.08
	menuBack.Position = UDim2.fromOffset(-8, -8)
	menuBack.Size = UDim2.new(1, 16, 1, 16)
	menuBack.ZIndex = 29
	menuBack.Parent = sortMenu
	UITheme.corner(menuBack, 14)
	UITheme.stroke(menuBack, 2.5, Color3.fromRGB(150, 236, 255))
	local menuItems = Instance.new("Frame")
	menuItems.Name = "Items"
	menuItems.BackgroundTransparency = 1
	menuItems.Size = UDim2.fromScale(1, 1)
	menuItems.ZIndex = 30
	menuItems.Parent = sortMenu
	local menuList = Instance.new("UIListLayout")
	menuList.Padding = UDim.new(0, 4)
	menuList.SortOrder = Enum.SortOrder.LayoutOrder
	menuList.Parent = menuItems
	local optionButtons: { [number]: TextButton } = {}
	for i, s in ipairs(SORTS) do
		local o = UITheme.glossy(menuItems, s.id, s.label, "Ice", UDim2.fromOffset(164, 40), 19)
		o.LayoutOrder = i
		for _, d in ipairs(o:GetDescendants()) do
			if d:IsA("GuiObject") then d.ZIndex = d.ZIndex + 30 end
		end
		o.ZIndex = o.ZIndex + 30
		o.Activated:Connect(function()
			if sortIndex ~= i then
				sortIndex = i
				sortFirst = true
			end
			sortMenu.Visible = false
			BagController.refresh(true)
		end)
		optionButtons[i] = o
	end
	sortButton.Activated:Connect(function()
		sortMenu.Visible = not sortMenu.Visible
		for i, o in pairs(optionButtons) do
			UITheme.setGlossy(o, if i == sortIndex then "Blue" else "Ice", true)
		end
	end)

	-- Select mode's bar along the bottom: count, total, and the actions.
	sellBar = Instance.new("Frame")
	sellBar.Name = "SellBar"
	sellBar.BackgroundTransparency = 1
	sellBar.AnchorPoint = Vector2.new(0, 1)
	sellBar.Position = UDim2.new(0, 0, 1, 0)
	sellBar.Size = UDim2.new(1, 0, 0, 60)
	sellBar.Visible = false
	sellBar.Parent = body

	pickedText = UITheme.label(sellBar, "Picked", "0 selected", 22, UITheme.WHITE, 2.2)
	pickedText.TextXAlignment = Enum.TextXAlignment.Left
	pickedText.Position = UDim2.fromOffset(6, 2)
	pickedText.Size = UDim2.new(1, -560, 0, 28)
	totalText = UITheme.label(sellBar, "Total", "Total: 0 coins", 19, Color3.fromRGB(255, 222, 110), 2)
	totalText.TextXAlignment = Enum.TextXAlignment.Left
	totalText.Position = UDim2.fromOffset(6, 30)
	totalText.Size = UDim2.new(1, -560, 0, 26)
	totalText.TextScaled = true
	local totalCap = Instance.new("UITextSizeConstraint")
	totalCap.MaxTextSize = 19
	totalCap.Parent = totalText

	local allButton = UITheme.glossy(sellBar, "SelectAll", "All Unlocked", "Blue", UDim2.fromOffset(170, 52), 19)
	allButton.AnchorPoint = Vector2.new(1, 0.5)
	allButton.Position = UDim2.new(1, -378, 0.5, 0)
	allButton.Activated:Connect(function()
		if not view then return end
		for _, record in ipairs(view.inventory) do
			if sellable(record) then
				picked[record.uid] = true
			end
		end
		BagController.refresh()
	end)
	local noneButton = UITheme.glossy(sellBar, "Deselect", "Deselect All", "Purple", UDim2.fromOffset(160, 52), 19)
	noneButton.AnchorPoint = Vector2.new(1, 0.5)
	noneButton.Position = UDim2.new(1, -210, 0.5, 0)
	noneButton.Activated:Connect(function()
		picked = {}
		BagController.refresh()
	end)
	sellPickedButton = UITheme.glossy(sellBar, "SellSelected", "Sell Selected", "Green", UDim2.fromOffset(200, 56), 22)
	sellPickedButton.AnchorPoint = Vector2.new(1, 0.5)
	sellPickedButton.Position = UDim2.new(1, 0, 0.5, 0)

	-- Confirmation: nothing is sold until this second step.
	modal = Instance.new("Frame")
	modal.Name = "Confirm"
	modal.Size = UDim2.fromScale(1, 1)
	modal.BackgroundColor3 = UITheme.NAVY
	modal.BackgroundTransparency = 0.45
	modal.ZIndex = 40
	modal.Visible = false
	modal.Active = true
	modal.Parent = holder:FindFirstChild("Shell") or body
	UITheme.corner(modal, 26)
	local mcard = UITheme.slice(modal, "Card", "Window", 220)
	mcard.AnchorPoint = Vector2.new(0.5, 0.5)
	mcard.Position = UDim2.fromScale(0.5, 0.5)
	mcard.Size = UDim2.fromOffset(480, 250)
	modalTitle = UITheme.label(mcard, "Title", "", 32, UITheme.WHITE, 3)
	modalTitle.Position = UDim2.fromOffset(10, 20)
	modalTitle.Size = UDim2.new(1, -20, 0, 40)
	modalSub = UITheme.label(mcard, "Sub", "", 22, Color3.fromRGB(255, 222, 110), 2)
	modalSub.Position = UDim2.fromOffset(10, 70)
	modalSub.Size = UDim2.new(1, -20, 0, 54)
	modalSub.TextWrapped = true
	local cancel = UITheme.glossy(mcard, "Cancel", "Cancel", "Purple", UDim2.fromOffset(180, 54), 24)
	cancel.Position = UDim2.new(0, 34, 1, -80)
	local yes = UITheme.glossy(mcard, "Sell", "Sell", "Green", UDim2.fromOffset(180, 54), 26)
	yes.AnchorPoint = Vector2.new(1, 0)
	yes.Position = UDim2.new(1, -34, 1, -80)
	mcard.ZIndex = 41
	for _, d in ipairs(mcard:GetDescendants()) do
		if d:IsA("GuiObject") then d.ZIndex = math.max(d.ZIndex, 42) end
	end

	sellPickedButton.Activated:Connect(function()
		local uids, total = selection()
		if #uids == 0 then return end
		modalTitle.Text = `Sell {#uids} pet{if #uids == 1 then "" else "s"}?`
		modalSub.Text = `for {Format.commas(total)} coins. Locked pets and pets in your Sanctuary are never sold.`
		modal.Visible = true
	end)
	cancel.Activated:Connect(function()
		modal.Visible = false
	end)
	yes.Activated:Connect(function()
		local uids = selection()
		modal.Visible = false
		if #uids > 0 then
			remote("SellMany"):FireServer(uids)
		end
		picked = {}
		BagController.refresh()
	end)

	emptyLabel = UITheme.label(well, "Empty", "No pets yet. Melt some ice to rescue one!", 22, Color3.fromRGB(214, 230, 255), 1.6)
	emptyLabel.Size = UDim2.fromScale(1, 1)
	emptyLabel.Visible = false

	-- Picking a pet up or putting it down changes two cards and the panel.
	player:GetAttributeChangedSignal("CarriedPet"):Connect(function()
		BagController.refresh()
	end)

	Windows.register("Bag", show, hide)
end

return BagController
