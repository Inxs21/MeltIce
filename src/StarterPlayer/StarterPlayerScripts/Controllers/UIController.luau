--!strict
-- UIController
-- Builds the HUD, the melt readout, the notification stack and the animal
-- reveal card, all in code from the same palette as the world.
--
-- Layout branches on UserInputService.PreferredInput, not on TouchEnabled, so
-- a laptop with a touchscreen and a phone each get the right thing, and it
-- re-runs when the player picks up a controller mid-session.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Palette = require(Shared.Config.Palette)
local Format = require(Shared.Util.Format)
local AnimalBuilder = require(Shared.Util.AnimalBuilder)
local AnimalConfig = require(Shared.Config.AnimalConfig)
local IceConfig = require(Shared.Config.IceConfig)
local Types = require(Shared.Types)

local UITheme = require(script.Parent.UITheme)
local BagController = require(script.Parent.BagController)
local ShopController = require(script.Parent.ShopController)
local ZonesController = require(script.Parent.ZonesController)
local Toasts = require(script.Parent.Toasts)
local SatchelController = require(script.Parent.SatchelController)
local Windows = require(script.Parent.Windows)
local RevealDrumroll = require(script.Parent.RevealDrumroll)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local UIController = {}

local profile: Types.ProfileView? = nil
local coinsLabel: TextLabel
local tokensLabel: TextLabel
local incomeLabel: TextLabel
local coinsPill: Frame
-- Set once the HUD exists; a no-op before then, so a payout that lands during
-- the first frames is dropped rather than erroring.
local throwGain: (number) -> () = function(_) end
local meltPanel: Frame
local meltName: TextLabel
local meltFill: Frame
local meltHint: TextLabel
local notifyStack: Frame
local meltButton: TextButton
local revealGui: ScreenGui

---------------------------------------------------------------------------
-- Small builders
---------------------------------------------------------------------------

-- The HUD is built from the same kit as the bag and the reveal card, so there
-- is one place to change how a panel or a button looks.
local corner = UITheme.corner
local text = UITheme.text

local function panel(parent: Instance, name: string, family: string): Frame
	return UITheme.panel(parent, name, if family == "Snow" then UITheme.PAPER else Palette.shade(family, 0))
end

local button = UITheme.button

---------------------------------------------------------------------------
-- HUD
---------------------------------------------------------------------------

local function buildHud()
	local gui = Instance.new("ScreenGui")
	gui.Name = "HUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	-- Top left: the purse and the four navigation buttons, designed at one
	-- size and scaled as a group to the screen.
	local topLeft = Instance.new("Frame")
	topLeft.Name = "TopLeft"
	topLeft.BackgroundTransparency = 1
	local L = UITheme.HUD
	topLeft.Position = UDim2.fromOffset(L.x, L.y)
	topLeft.Size = UDim2.fromOffset(L.width, L.height)
	topLeft.Parent = gui
	UITheme.fit(gui, topLeft, 1150, 680, L.minScale, L.maxScale)

	-- Two compact ice pills, stacked. Every size is fixed: a balance or a
	-- coin hop changes what is drawn, never the pill.
	local PILL_W, PILL_H = L.pillRight - 20, 44
	local function pill(name: string, y: number, iconId: string, iconSize: number): (ImageLabel, TextLabel, ImageLabel)
		local p = UITheme.slice(topLeft, name, "Pill", PILL_H)
		p.Position = UDim2.fromOffset(20, y)
		p.Size = UDim2.fromOffset(PILL_W, PILL_H)
		local value = UITheme.label(p, "Value", "0", 25, UITheme.WHITE, 2.4)
		value.TextXAlignment = Enum.TextXAlignment.Left
		-- Starts clear of the icon's right edge (x 38 in the pill): at 36 the
		-- coin covered the first digit, so 4.06M read as "H.06M".
		value.Position = UDim2.fromOffset(42, 0)
		value.Size = UDim2.new(1, -50, 1, 0)
		value.TextTruncate = Enum.TextTruncate.AtEnd
		local ic = UITheme.icon(topLeft, name .. "Icon", iconId, UDim2.fromOffset(iconSize, iconSize),
			UDim2.fromOffset(22 - iconSize / 2 + 12, y + PILL_H / 2 - iconSize / 2))
		ic.ZIndex = 3
		-- Pops go through a UIScale, so the icon's frame never changes size.
		local pop = Instance.new("UIScale")
		pop.Name = "Pop"
		pop.Parent = ic
		return p, value, ic
	end

	local coinIcon: ImageLabel
	coinsPill, coinsLabel, coinIcon = pill("Coins", 0, UITheme.ICONS.Coin, 48)
	local tokensPill, tokensValue, gemIcon = pill("Tokens", 50, UITheme.ICONS.Gem, 54)
	tokensLabel = tokensValue
	local _ = tokensPill

	-- Plot income rides on the coins pill: it is the rate the coins go up,
	-- not a third balance.
	incomeLabel = UITheme.label(coinsPill, "Income", "", 17, UITheme.INCOME, 2)
	incomeLabel.AnchorPoint = Vector2.new(1, 0.5)
	incomeLabel.Position = UDim2.new(1, -12, 0.5, 0)
	incomeLabel.Size = UDim2.fromOffset(84, 22)
	incomeLabel.TextXAlignment = Enum.TextXAlignment.Right
	-- The balance gives way to the income on the right.
	coinsLabel.Size = UDim2.new(1, -134, 1, 0)
	coinsLabel.TextSize = 23

	-- The Frost Token gem breathes and twinkles; the coin stays still until
	-- money arrives.
	TweenService:Create(gemIcon, TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
		Rotation = 7,
	}):Play()
	for k, spot in ipairs({ Vector2.new(4, 48), Vector2.new(42, 80), Vector2.new(44, 50) }) do
		local star = UITheme.label(topLeft, "Sparkle", "✦", 11 + (k % 2) * 3, Color3.fromRGB(255, 246, 200), 0)
		star.Size = UDim2.fromOffset(18, 18)
		star.Position = UDim2.fromOffset(spot.X, spot.Y)
		star.ZIndex = 4
		star.TextTransparency = 1
		task.spawn(function()
			task.wait(k * 0.7)
			while star.Parent do
				TweenService:Create(star, TweenInfo.new(0.6), { TextTransparency = 0.05 }):Play()
				task.wait(0.8)
				TweenService:Create(star, TweenInfo.new(0.9), { TextTransparency = 1 }):Play()
				task.wait(2.4 + k * 0.5)
			end
		end)
	end

	-- Where the earned coins fly from.
	local gainLayer = Instance.new("Frame")
	gainLayer.Name = "Gains"
	gainLayer.BackgroundTransparency = 1
	gainLayer.ClipsDescendants = false
	gainLayer.Position = UDim2.fromOffset(20, 0)
	gainLayer.Size = UDim2.fromOffset(PILL_W, PILL_H)
	gainLayer.ZIndex = 6
	gainLayer.Parent = topLeft

	-- Navigation: Bag, Shop, Sell and Zones open their window; Sanctuary
	-- takes you straight home (no menu).
	local selectors: { [string]: (boolean) -> () } = {}
	local function navButton(id: string, label: string, iconId: string, k: number, onPress: () -> ())
		local b, setSel = UITheme.navButton(topLeft, id, label, iconId, L.navWidth, L.tile)
		b.Position = UDim2.fromOffset(4, L.navTop + (k - 1) * (L.tile + L.gap))
		b.Activated:Connect(onPress)
		selectors[id] = setSel
	end
	local function setSelected(id: string, on: boolean)
		local f = selectors[id]
		if f then
			f(on)
		end
	end

	navButton("Bag", "BAG", UITheme.ICONS.Bag, 1, function() Windows.toggle("Bag") end)
	navButton("Shop", "SHOP", UITheme.ICONS.Shop, 2, function() Windows.toggle("Shop") end)
	-- (v117) No Sell button: selling lives in the Bag (Select -> Sell Selected).
	navButton("Zones", "ZONES", UITheme.ICONS.Zones, 3, function() Windows.toggle("Zones") end)
	navButton("Sanctuary", "SANCTUARY", UITheme.ICONS.Sanctuary, 4, function()
		-- Straight home: no menu. The server picks the spot and rate-limits it.
		Windows.close()
		setSelected("Sanctuary", true)
		ZonesController.travel("plot")
		task.delay(0.6, function() setSelected("Sanctuary", false) end)
	end)
	Windows.Changed:Connect(function(open: string?)
		for _, id in ipairs({ "Bag", "Shop", "Zones" }) do
			setSelected(id, open == id)
		end
	end)

	-- A coin gain, thrown up off the purse, and the coin gives a little hop.
	local gainCount = 0
	throwGain = function(amount: number)
		if amount <= 0 or gainCount > 6 then
			return
		end
		gainCount += 1
		local label = UITheme.label(gainLayer, "Gain", `+{Format.coins(amount)}`, 19, Color3.fromRGB(255, 214, 72), 2)
		label.Position = UDim2.fromOffset(110, 6)
		label.Size = UDim2.fromOffset(90, 24)
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.ZIndex = 20

		local rise = TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(label, rise, {
			Position = UDim2.fromOffset(122, -24),
			TextTransparency = 1,
		}):Play()
		local stroke = label:FindFirstChildOfClass("UIStroke")
		if stroke then
			TweenService:Create(stroke, rise, { Transparency = 1 }):Play()
		end
		local hop = TweenService:Create(coinIcon:FindFirstChild("Pop") :: UIScale, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true), {
			Scale = 1.14,
		})
		hop:Play()
		task.delay(1.2, function()
			gainCount -= 1
			label:Destroy()
		end)
	end

	-- Melt readout, just under the middle of the screen.
	meltPanel = panel(gui, "MeltPanel", "Snow")
	meltPanel.AnchorPoint = Vector2.new(0.5, 0)
	meltPanel.Position = UDim2.new(0.5, 0, 0.58, 0)
	meltPanel.Size = UDim2.new(0, 300, 0, 64)
	meltPanel.Visible = false

	meltName = text(meltPanel, "IceName", "Small Ice", 18)
	meltName.Position = UDim2.new(0, 12, 0, 6)
	meltName.Size = UDim2.new(1, -24, 0, 20)

	local track = Instance.new("Frame")
	track.Name = "Track"
	track.Position = UDim2.new(0, 12, 0, 30)
	track.Size = UDim2.new(1, -24, 0, 14)
	track.BackgroundColor3 = Palette.shade("Stone", 0)
	track.BorderSizePixel = 0
	track.Parent = meltPanel
	corner(track, 7)

	meltFill = Instance.new("Frame")
	meltFill.Name = "Fill"
	meltFill.Size = UDim2.fromScale(1, 1)
	meltFill.BackgroundColor3 = Palette.shade("Ice", 0)
	meltFill.BorderSizePixel = 0
	meltFill.Parent = track
	corner(meltFill, 7)

	meltHint = text(meltPanel, "Hint", "", 14)
	meltHint.Position = UDim2.new(0, 12, 0, 44)
	meltHint.Size = UDim2.new(1, -24, 0, 16)
	meltHint.TextColor3 = Palette.shade("Void", 2)

	-- Notifications, top centre.
	notifyStack = Instance.new("Frame")
	notifyStack.Name = "Notifications"
	notifyStack.AnchorPoint = Vector2.new(0.5, 0)
	notifyStack.Position = UDim2.new(0.5, 0, 0, 16)
	notifyStack.Size = UDim2.new(0, 420, 0, 200)
	notifyStack.BackgroundTransparency = 1
	notifyStack.Parent = gui

	local notifyLayout = Instance.new("UIListLayout")
	notifyLayout.Padding = UDim.new(0, 6)
	notifyLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	notifyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	notifyLayout.Parent = notifyStack

	-- The touch melt button. It always exists, because the Melt InputAction's
	-- touch binding points at it; it is only shown when touch is in use.
	meltButton = button(gui, "MeltButton", "MELT", "Heat")
	meltButton.AnchorPoint = Vector2.new(1, 1)
	meltButton.Position = UDim2.new(1, -28, 1, -28)
	meltButton.Size = UDim2.new(0, 132, 0, 132)
	meltButton.TextSize = 26
	corner(meltButton, 66)
	meltButton.Visible = false

	return gui
end

-- Point the Melt action's touch binding at the on-screen button, and show the
-- button only when the player is actually on touch.
local toolReady = true
local applyHint: () -> () = function() end

-- Whether the melter is in hand; the melt hint changes to match.
function UIController.setToolReady(ready: boolean)
	if ready ~= toolReady then
		toolReady = ready
		applyHint()
	end
end

local function wireDeviceLayout()
	local inputs = ReplicatedStorage:WaitForChild("Inputs")
	local action = inputs:WaitForChild("PlayContext"):WaitForChild("Melt")
	local touchBinding = action:FindFirstChild("TouchBinding")
	if touchBinding and touchBinding:IsA("InputBinding") then
		touchBinding.UIButton = meltButton
	end

	local function apply()
		local preferred = UserInputService.PreferredInput
		meltButton.Visible = preferred == Enum.PreferredInput.Touch
		if not toolReady then
			-- The melter starts in the hotbar; say how to take it out.
			if preferred == Enum.PreferredInput.Touch then
				meltHint.Text = "Tap your melter in the hotbar first"
			elseif preferred == Enum.PreferredInput.Gamepad then
				meltHint.Text = "Take out your melter with RB first"
			else
				meltHint.Text = "Press 1 to take out your melter"
			end
		elseif preferred == Enum.PreferredInput.Touch then
			meltHint.Text = "Hold MELT while facing a block"
		elseif preferred == Enum.PreferredInput.Gamepad then
			meltHint.Text = "Hold RT to melt"
		else
			meltHint.Text = "Hold left mouse to melt"
		end
	end
	applyHint = apply

	apply()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(apply)
end

---------------------------------------------------------------------------
-- Notifications
---------------------------------------------------------------------------

local notifyOrder = 0

function UIController.notify(message: string, kind: string?)
	notifyOrder += 1
	local gem = if kind == "error" then "Red"
		elseif kind == "warn" then "Gold"
		elseif kind == "good" then "Green"
		else "Blue"

	local card = UITheme.gem(notifyStack, "Notice", gem, 46)
	card.Size = UDim2.fromOffset(0, 46)
	card.AutomaticSize = Enum.AutomaticSize.X
	card.LayoutOrder = notifyOrder

	local label = UITheme.label(card, "Text", message, 20, UITheme.WHITE, 2.2)
	label.Size = UDim2.new(0, 0, 1, -2)
	label.AutomaticSize = Enum.AutomaticSize.X

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 26)
	padding.PaddingRight = UDim.new(0, 26)
	padding.Parent = card

	local pop = Instance.new("UIScale")
	pop.Scale = 0.7
	pop.Parent = card
	TweenService:Create(pop, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

	task.delay(3.2, function()
		if not card.Parent then
			return
		end
		local fade = TweenService:Create(card, TweenInfo.new(0.35), { ImageTransparency = 1 })
		fade:Play()
		TweenService:Create(label, TweenInfo.new(0.35), { TextTransparency = 1 }):Play()
		local stroke = label:FindFirstChildOfClass("UIStroke")
		if stroke then
			TweenService:Create(stroke, TweenInfo.new(0.35), { Transparency = 1 }):Play()
		end
		fade.Completed:Wait()
		card:Destroy()
	end)
end

---------------------------------------------------------------------------
-- Melt readout
---------------------------------------------------------------------------

function UIController.setTarget(model: Model?)
	if not model then
		meltPanel.Visible = false
		return
	end

	local iceTypeId = model:GetAttribute("IceType")
	local config = if type(iceTypeId) == "string" then IceConfig.get(iceTypeId) else nil
	meltPanel.Visible = true
	meltName.Text = if config then config.name else "Ice"
	if config then
		meltFill.BackgroundColor3 = Palette.shade(config.family, 0)
	end
end

function UIController.setProgress(fraction: number)
	meltFill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
end

---------------------------------------------------------------------------
-- Animal reveal
---------------------------------------------------------------------------

local revealQueue: { { record: Types.AnimalRecord, iceType: string } } = {}
local revealing = false

local function showReveal(record: Types.AnimalRecord)
	local species = AnimalConfig.get(record.species)
	local rarityColor = Palette.Rarity[record.rarity] or Palette.shade("Stone", 0)

	local card = UITheme.slice(revealGui, "Card", "Window", 230)
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.new(0.5, 0, 0.5, 0)
	card.Size = UDim2.new(0, 340, 0, 452)

	-- Rarity banner across the top: colour AND the word, so it reads either way.
	local _ = rarityColor
	local banner = UITheme.gem(card, "Banner", "White", 50, UITheme.rarityColor(record.rarity))
	banner.Position = UDim2.fromOffset(20, -14)
	banner.Size = UDim2.new(1, -40, 0, 50)
	banner.ZIndex = 3

	local oddsSuffix = if record.oneIn and record.oneIn > 1
		then `   -   1 IN {record.oneIn}`
		else ""
	local rarityText = UITheme.label(banner, "Rarity", record.rarity:upper() .. oddsSuffix, 22, UITheme.WHITE, 2.4)
	rarityText.Size = UDim2.new(1, 0, 1, -2)
	rarityText.ZIndex = 4

	-- The animal itself, built client-side from the same recipe the server used.
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "Preview"
	viewport.Position = UDim2.new(0, 24, 0, 46)
	viewport.Size = UDim2.new(1, -48, 0, 170)
	viewport.BackgroundTransparency = 1
	viewport.ZIndex = 3
	viewport.BorderSizePixel = 0
	local stand = UITheme.icon(card, "Pedestal", UITheme.IMG.Pedestal, UDim2.fromOffset(230, 100), UDim2.new(0.5, -115, 0, 152))
	stand.ZIndex = 2
	viewport.Ambient = Palette.shade("Snow", 0)
	viewport.LightColor = Palette.shade("Snow", 1)
	viewport.Parent = card

	local model = AnimalBuilder.build({
		species = record.species,
		mutation = record.mutation,
		scale = 1,
	})
	local viewCamera = Instance.new("Camera")
	viewCamera.Parent = viewport
	viewport.CurrentCamera = viewCamera

	local spin: RBXScriptConnection? = nil
	if model then
		model.Parent = viewport
		local extents = model:GetExtentsSize()
		local reach = math.max(extents.X, extents.Y, extents.Z) * 2.1 + 2
		local focus = model:GetPivot().Position
		local angle = 0
		spin = RunService.RenderStepped:Connect(function(dt)
			angle += dt * 0.7
			viewCamera.CFrame = CFrame.new(
				focus + Vector3.new(math.sin(angle) * reach, reach * 0.42, math.cos(angle) * reach),
				focus
			)
		end)
	end

	local nameLabel = UITheme.label(card, "Species", if species then species.name else record.species, 30, UITheme.WHITE, 3)
	nameLabel.Position = UDim2.new(0, 16, 0, 252)
	nameLabel.Size = UDim2.new(1, -32, 0, 32)

	local mutationSuffix = if record.mutation ~= "Normal" then `  -  {record.mutation}` else ""
	local details = UITheme.label(card, "Details",
		`{Format.weight(record.weight)}{mutationSuffix}`, 18, UITheme.WHITE, 1.8)
	details.Position = UDim2.new(0, 16, 0, 282)
	details.Size = UDim2.new(1, -32, 0, 22)
	details.TextXAlignment = Enum.TextXAlignment.Center
	details.TextColor3 = if record.mutation ~= "Normal"
		then Palette.Mutation[record.mutation] or Palette.shade("Void", 2)
		else Color3.fromRGB(214, 236, 255)

	local valueLabel = UITheme.label(card, "Value", `Worth {Format.coins(record.value)} coins`, 20, Color3.fromRGB(255, 222, 110), 2)
	valueLabel.Position = UDim2.new(0, 16, 0, 306)
	valueLabel.Size = UDim2.new(1, -32, 0, 24)
	valueLabel.TextXAlignment = Enum.TextXAlignment.Center

	-- The case for keeping it, stated next to the case for selling it.
	local incomeLine = UITheme.label(card, "Income",
		`or +{Format.rate(record.income or 0)}/s in your Sanctuary`, 17, UITheme.INCOME, 1.8)
	incomeLine.Position = UDim2.new(0, 16, 0, 330)
	incomeLine.Size = UDim2.new(1, -32, 0, 20)
	incomeLine.TextXAlignment = Enum.TextXAlignment.Center

	local keep = UITheme.glossy(card, "Keep", "Keep", "Green", UDim2.fromOffset(140, 54), 24)
	keep.Position = UDim2.new(0, 22, 1, -86)

	local sell = UITheme.priceButton(card, "Sell", Format.coins(record.value), UDim2.fromOffset(140, 54), 22)
	sell.AnchorPoint = Vector2.new(1, 0)
	sell.Position = UDim2.new(1, -22, 1, -86)

	-- Entrance: scale up from nothing. One tween, no bounce library.
	card.Size = UDim2.new(0, 0, 0, 0)
	TweenService:Create(card, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = UDim2.new(0, 340, 0, 452),
	}):Play()

	-- The card used to wait on a click forever, so a player who ignored one
	-- stopped seeing every reveal after it. It now keeps itself by default and
	-- shows the time it has left, because the animal is already in the bag:
	-- the card is an offer to sell, not a decision that has to be made.
	local HOLD = 7
	local timerTrack = Instance.new("Frame")
	timerTrack.Name = "Timer"
	timerTrack.AnchorPoint = Vector2.new(0.5, 1)
	timerTrack.Position = UDim2.new(0.5, 0, 1, -18)
	timerTrack.Size = UDim2.new(1, -56, 0, 6)
	timerTrack.BackgroundColor3 = Palette.shade("Stone", 1)
	timerTrack.BorderSizePixel = 0
	timerTrack.Parent = card
	corner(timerTrack, 3)

	local timerFill = Instance.new("Frame")
	timerFill.Name = "Fill"
	timerFill.Size = UDim2.fromScale(1, 1)
	timerFill.BackgroundColor3 = Palette.shade("Crystal", 0)
	timerFill.BorderSizePixel = 0
	timerFill.Parent = timerTrack
	corner(timerFill, 3)
	TweenService:Create(timerFill, TweenInfo.new(HOLD, Enum.EasingStyle.Linear), {
		Size = UDim2.fromScale(0, 1),
	}):Play()

	local done = Instance.new("BindableEvent")
	local closed = false
	local function close(sold: boolean?)
		-- Both buttons and the timer can reach this; firing twice would unblock
		-- the queue twice and skip the next reveal.
		if closed then
			return
		end
		closed = true
		if spin then
			spin:Disconnect()
		end
		card:Destroy()
		-- The card going away used to be the end of it; now the player is
		-- told where the animal went. A sold one gets the server's sale notice.
		if not sold then
			Toasts.animal(record)
		end
		done:Fire()
	end

	keep.Activated:Connect(function() close(false) end)
	sell.Activated:Connect(function()
		local remotes = ReplicatedStorage:WaitForChild("Remotes")
		;(remotes:WaitForChild("SellAnimal") :: RemoteEvent):FireServer(record.uid)
		close(true)
	end)
	task.delay(HOLD, function() close(false) end)

	done.Event:Wait()
	done:Destroy()
end

local function drainRevealQueue()
	if revealing then
		return
	end
	revealing = true
	task.spawn(function()
		while #revealQueue > 0 do
			local entry = table.remove(revealQueue, 1)
			if entry then
				-- The drumroll runs before the card, and only when the find
				-- earns one. If it fails it must not swallow the reveal: the
				-- animal is already in the bag either way.
				if RevealDrumroll.shouldPlay(entry.record, entry.iceType) then
					local rolled, rollErr = pcall(RevealDrumroll.play, entry.record, entry.iceType)
					if not rolled then
						warn(`[UIController] drumroll failed: {rollErr}`)
					end
				end
				local ok, err = pcall(showReveal, entry.record)
				if not ok then
					warn(`[UIController] reveal failed: {err}`)
				end
			end
		end
		revealing = false
	end)
end

function UIController.reveal(record: Types.AnimalRecord, iceType: string)
	-- Queue, so melting two blocks at once never stacks two cards.
	if #revealQueue > 8 then
		return
	end
	table.insert(revealQueue, { record = record, iceType = iceType })
	drainRevealQueue()
end

---------------------------------------------------------------------------
-- Profile
---------------------------------------------------------------------------

function UIController.applyProfile(view: Types.ProfileView)
	profile = view
	coinsLabel.Text = Format.coins(view.coins)
	tokensLabel.Text = Format.coins(view.tokens)
	local perSecond = view.incomePerSecond or 0
	incomeLabel.Text = if perSecond > 0 then `+{Format.rate(perSecond)}/s` else ""
	BagController.setProfile(view)
	ShopController.setProfile(view)
	ZonesController.setProfile(view)
	SatchelController.setProfile(view)
end

function UIController.profile(): Types.ProfileView?
	return profile
end

function UIController.showGain(amount: number)
	throwGain(amount)
end

function UIController.start()
	buildHud()
	wireDeviceLayout()
	BagController.start()
	ShopController.start()
	ZonesController.start(UIController.notify)
	SatchelController.start()

	-- Purchase feedback comes only from the server, after the coins have
	-- actually moved; a refused purchase sends its reason through Notify.
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	;(remotes:WaitForChild("Purchased") :: RemoteEvent).OnClientEvent:Connect(function(item, detail, cost)
		if type(item) == "string" and type(detail) == "string" and type(cost) == "number" then
			Toasts.purchase(item, detail, cost)
		end
	end)

	revealGui = Instance.new("ScreenGui")
	revealGui.Name = "AnimalReveal"
	revealGui.ResetOnSpawn = false
	revealGui.DisplayOrder = 10
	revealGui.Parent = playerGui
end

return UIController
