--!strict
-- ShopController
-- The Shop window: heating equipment on the left, upgrades on the right.
--
-- Prices and stats are read from ToolConfig and EconomyConfig, the same tables
-- the server charges from. A purchase is two presses (the price, then BUY?),
-- and the server checks ownership and coins again before taking any.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared.Util.Format)
local ToolConfig = require(Shared.Config.ToolConfig)
local EconomyConfig = require(Shared.Config.EconomyConfig)
local Types = require(Shared.Types)

local UITheme = require(script.Parent.UITheme)
local Windows = require(script.Parent.Windows)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local ShopController = {}

local W, H = 880, 560
local holder: Frame
local equipmentArea: ScrollingFrame
local upgradeArea: Frame
local view: Types.ProfileView? = nil

local function remote(name: string): RemoteEvent
	return ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(name) :: RemoteEvent
end

-- Price button that asks "BUY?" before it fires, and goes back after 3 s.
local function buyButton(parent: Instance, price: number, affordable: boolean, size: UDim2, textSize: number, buy: () -> ()): TextButton
	local b, l = UITheme.priceButton(parent, "Buy", Format.coins(price), size, textSize)
	if not affordable then
		l.TextColor3 = Color3.fromRGB(255, 220, 220)
	end
	local armed = false
	b.Activated:Connect(function()
		if armed then
			armed = false
			buy()
			return
		end
		armed = true
		l.Text = "BUY?"
		UITheme.gradient(b, "Green")
		task.delay(3, function()
			if armed and b.Parent then
				armed = false
				l.Text = Format.coins(price)
				UITheme.gradient(b, "Gold")
			end
		end)
	end)
	return b
end

local function toolCard(tool: ToolConfig.Tool, order: number)
	local owned = view ~= nil and view.ownedTools[tool.id] == true
	local equipped = view ~= nil and view.equippedTool == tool.id
	local coins = if view then view.coins else 0

	local card = UITheme.frost(equipmentArea, tool.id, 150, equipped)
	card.LayoutOrder = order
	if equipped then
		card.ImageColor3 = Color3.fromRGB(200, 255, 220)
	end

	UITheme.icon(card, "Icon", UITheme.ICONS[tool.id] or UITheme.ICONS.Coin, UDim2.fromOffset(84, 64), UDim2.new(0.5, -42, 0, 8))

	local name = UITheme.label(card, "Name", tool.name, 18, UITheme.WHITE, 2)
	name.Position = UDim2.fromOffset(4, 74)
	name.Size = UDim2.new(1, -8, 0, 22)
	name.TextScaled = true
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = 18
	cap.Parent = name

	local heat = UITheme.label(card, "Heat", `{tool.meltPerSecond} heat/s`, 15, Color3.fromRGB(255, 226, 120), 1.6)
	heat.Position = UDim2.fromOffset(4, 96)
	heat.Size = UDim2.new(1, -8, 0, 18)
	local reach = UITheme.label(card, "Reach", `{tool.range} stud reach`, 15, Color3.fromRGB(170, 236, 255), 1.6)
	reach.Position = UDim2.fromOffset(4, 113)
	reach.Size = UDim2.new(1, -8, 0, 18)

	local size = UDim2.new(1, -20, 0, 40)
	local b: TextButton
	if equipped then
		b = UITheme.glossy(card, "State", "✓ Equipped", "Green", size, 17)
		UITheme.setGlossy(b, "Green", false)
	elseif owned then
		b = UITheme.glossy(card, "Equip", "Equip", "Green", size, 19)
		b.Activated:Connect(function()
			remote("EquipTool"):FireServer(tool.id)
		end)
	else
		b = buyButton(card, tool.price, coins >= tool.price, size, 19, function()
			remote("BuyTool"):FireServer(tool.id)
		end)
	end
	b.AnchorPoint = Vector2.new(0.5, 1)
	b.Position = UDim2.new(0.5, 0, 1, -10)
end

local function upgradeRow(order: number, iconId: string, title: string, sub: string, price: number?, onBuy: (() -> ())?)
	local row = UITheme.frost(upgradeArea, title, 130)
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -12, 0, 120)

	UITheme.icon(row, "Icon", iconId, UDim2.fromOffset(64, 64), UDim2.fromOffset(6, 4))
	local t = UITheme.label(row, "Title", title, 20, UITheme.WHITE, 2)
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.Position = UDim2.fromOffset(74, 8)
	t.Size = UDim2.new(1, -80, 0, 22)
	local s = UITheme.label(row, "Sub", sub, 14, Color3.fromRGB(214, 240, 255), 1.4)
	s.TextXAlignment = Enum.TextXAlignment.Left
	s.TextWrapped = true
	s.Position = UDim2.fromOffset(74, 30)
	s.Size = UDim2.new(1, -80, 0, 34)

	local size = UDim2.new(1, -16, 0, 0)
	local b: TextButton
	if price and onBuy then
		local coins = if view then view.coins else 0
		b = buyButton(row, price, coins >= price, UDim2.fromOffset(140, 34), 17, onBuy)
	else
		b = UITheme.glossy(row, "Max", "MAX", "Grey", UDim2.fromOffset(140, 34), 17)
		UITheme.setGlossy(b, "Grey", false)
	end
	local _ = size
	b.AnchorPoint = Vector2.new(1, 1)
	b.Position = UDim2.new(1, -10, 1, -8)
end

function ShopController.refresh()
	if not holder or not holder.Visible then
		return
	end
	for _, c in ipairs(equipmentArea:GetChildren()) do
		if c:IsA("GuiObject") then c:Destroy() end
	end
	for _, c in ipairs(upgradeArea:GetChildren()) do
		if c:IsA("GuiObject") then c:Destroy() end
	end

	for order, id in ipairs(ToolConfig.Order) do
		local tool = ToolConfig.get(id)
		if tool then
			toolCard(tool, order)
		end
	end

	-- The upgrades the game has today. Plot slots are the only one; the
	-- server prices and caps them.
	local slots = if view then view.sanctuarySlots else EconomyConfig.SANCTUARY_START_SLOTS
	if slots >= EconomyConfig.SANCTUARY_MAX_SLOTS then
		upgradeRow(1, UITheme.ICONS.Plot, "Sanctuary Slot", `Your Sanctuary is full size: {slots} pets.`, nil, nil)
	else
		upgradeRow(1, UITheme.ICONS.Plot, "Sanctuary Slot", `Room for one more pet in your Sanctuary ({slots} → {slots + 1}).`,
			EconomyConfig.slotPrice(slots), function()
				remote("BuySlot"):FireServer()
			end)
	end
end

function ShopController.setProfile(next: Types.ProfileView)
	view = next
	ShopController.refresh()
end

local function show()
	holder.Visible = true
	UITheme.popIn(holder)
	ShopController.refresh()
end

local function hide()
	holder.Visible = false
end

function ShopController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Shop"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 8
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local body, close
	holder, body, close = UITheme.glossWindow(gui, "ShopWindow", "SHOP", W, H, UITheme.ICONS.Shop)
	holder.Visible = false
	close.Activated:Connect(function()
		Windows.close("Shop")
	end)

	local well = UITheme.well(body, "Well")
	well.Size = UDim2.fromScale(1, 1)

	local function sectionTitle(text: string, grad: string, x: number, width: number)
		local pill = UITheme.gem(well, text, grad, 40)
		pill.Position = UDim2.fromOffset(x, 10)
		pill.Size = UDim2.fromOffset(width, 40)
		local l = UITheme.label(pill, "Label", text, 22, UITheme.WHITE, 2.4)
		l.Size = UDim2.fromScale(1, 1)
		l.ZIndex = 2
	end
	sectionTitle("Equipment", "Blue", 144, 260)
	sectionTitle("Upgrades", "Purple", 572, 230)

	equipmentArea = Instance.new("ScrollingFrame")
	equipmentArea.Name = "Equipment"
	equipmentArea.BackgroundTransparency = 1
	equipmentArea.BorderSizePixel = 0
	equipmentArea.Position = UDim2.fromOffset(8, 56)
	equipmentArea.Size = UDim2.new(0, 548, 1, -64)
	equipmentArea.ScrollBarThickness = 8
	equipmentArea.ScrollBarImageColor3 = Color3.fromRGB(150, 200, 255)
	equipmentArea.AutomaticCanvasSize = Enum.AutomaticSize.Y
	equipmentArea.CanvasSize = UDim2.new()
	equipmentArea.Parent = well
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = equipmentArea
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(166, 184)
	grid.CellPadding = UDim2.fromOffset(10, 10)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = equipmentArea

	upgradeArea = Instance.new("Frame")
	upgradeArea.Name = "Upgrades"
	upgradeArea.BackgroundTransparency = 1
	upgradeArea.Position = UDim2.new(0, 562, 0, 62)
	upgradeArea.Size = UDim2.new(1, -570, 1, -70)
	upgradeArea.Parent = well
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 10)
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = upgradeArea

	Windows.register("Shop", show, hide)
end

return ShopController
