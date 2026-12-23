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
local GuiService = game:GetService("GuiService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Palette = require(Shared.Config.Palette)
local Format = require(Shared.Util.Format)
local AnimalBuilder = require(Shared.Util.AnimalBuilder)
local AnimalConfig = require(Shared.Config.AnimalConfig)
local IceConfig = require(Shared.Config.IceConfig)
local IndexConfig = require(Shared.Config.IndexConfig)
local Types = require(Shared.Types)

local UITheme = require(script.Parent.UITheme)
local BagController = require(script.Parent.BagController)
local ShopController = require(script.Parent.ShopController)
local ZonesController = require(script.Parent.ZonesController)
local IndexController = require(script.Parent.IndexController)
local Toasts = require(script.Parent.Toasts)
local SatchelController = require(script.Parent.SatchelController)
local Windows = require(script.Parent.Windows)
local Hatch = require(script.Parent.Hatch)
local Juice = require(script.Parent.Juice)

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
local meltGhost: Frame
local meltPercent: TextLabel
local meltScale: UIScale
local meltShown = 1         -- 1..0 remaining ice health drawn by the bar
local meltGhostShown = 1    -- white trail lagging behind as chunks melt off
local meltTargetValue = 1
local meltModel: Model? = nil
local meltRateText = ""
local indexBadge: Frame? = nil
local indexBadgeLabel: TextLabel? = nil
local notifyStack: Frame
local meltButton: TextButton
-- Lays the nav buttons out for the current input (column, or a phone grid).
local layoutNav: () -> () = function() end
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
	UITheme.fit(gui, topLeft, 1040, 630, L.minScale, L.maxScale)

	-- Two compact ice pills, stacked. Every size is fixed: a balance or a
	-- coin hop changes what is drawn, never the pill.
	local PILL_W, PILL_H = L.pillRight - 16, 46
	local function pill(name: string, y: number, iconId: string, iconSize: number): (ImageLabel, TextLabel, ImageLabel)
		local p = UITheme.slice(topLeft, name, "Pill", PILL_H)
		p.Position = UDim2.fromOffset(18, y)
		p.Size = UDim2.fromOffset(PILL_W, PILL_H)
		local grad = Instance.new("UIGradient")
		grad.Name = "Tint"
		grad.Color = UITheme.NAV_SEQ
		grad.Rotation = 90
		grad.Parent = p
		local value = UITheme.label(p, "Value", "0", 26, UITheme.WHITE, 2.8)
		value.TextXAlignment = Enum.TextXAlignment.Left
		-- Starts clear of the icon's right edge so the coin never covers the first digit.
		value.Position = UDim2.fromOffset(42, 0)
		value.Size = UDim2.new(1, -50, 1, 0)
		value.TextTruncate = Enum.TextTruncate.AtEnd
		local ic = UITheme.icon(topLeft, name .. "Icon", iconId, UDim2.fromOffset(iconSize, iconSize),
			UDim2.fromOffset(20 - iconSize / 2 + 12, y + PILL_H / 2 - iconSize / 2))
		ic.ZIndex = 3
		-- Pops go through a UIScale, so the icon's frame never changes size.
		local pop = Instance.new("UIScale")
		pop.Name = "Pop"
		pop.Parent = ic
		return p, value, ic
	end

	local coinIcon: ImageLabel
	coinsPill, coinsLabel, coinIcon = pill("Coins", 0, UITheme.ICONS.Coin, 52)
	local tokensPill, tokensValue, gemIcon = pill("Tokens", 54, UITheme.ICONS.Gem, 56)
	tokensLabel = tokensValue
	local _ = tokensPill

	-- Plot income rides on the coins pill: it is the rate the coins go up,
	-- not a third balance.
	incomeLabel = UITheme.label(coinsPill, "Income", "", 18, UITheme.INCOME, 2.2)
	incomeLabel.AnchorPoint = Vector2.new(1, 0.5)
	incomeLabel.Position = UDim2.new(1, -12, 0.5, 0)
	incomeLabel.Size = UDim2.fromOffset(88, 24)
	incomeLabel.TextXAlignment = Enum.TextXAlignment.Right
	-- The balance gives way to the income on the right.
	coinsLabel.Size = UDim2.new(1, -138, 1, 0)
	coinsLabel.TextSize = 24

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
	local navButtons: { [string]: GuiObject } = {}
	local function navButton(id: string, label: string, iconId: string, k: number, onPress: () -> ())
		local b, setSel = UITheme.navButton(topLeft, id, label, iconId, L.navWidth, L.tile)
		b.Position = UDim2.fromOffset(4, L.navTop + (k - 1) * (L.tile + L.gap))
		b.Activated:Connect(onPress)
		selectors[id] = setSel
		navButtons[id] = b
	end
	local function setSelected(id: string, on: boolean)
		local f = selectors[id]
		if f then
			f(on)
		end
	end

	-- Phones fold the column into a three-wide grid of tiles (two rows), so
	-- the whole menu ends well above the thumbstick. A five-high column at phone scale
	-- ran off the bottom of a 360-pixel screen (SANCTUARY was cut off) and
	-- sat under the movement stick.
	local NAV_ORDER = { "Bag", "Shop", "Zones", "Index", "Sanctuary" }
	layoutNav = function()
		-- Compact tiles on every device now, not just phones: the five wide
		-- labelled buttons filled most of the left edge of the screen top to
		-- bottom and were the main source of HUD clutter (2026-12-22). The
		-- wide column is kept below in case it is wanted back.
		local touch = true
		local h = L.tile
		for k, id in ipairs(NAV_ORDER) do
			local b = navButtons[id]
			if b then
				local icon = b:FindFirstChild("Icon") :: ImageLabel?
				local label = b:FindFirstChild("Label") :: TextLabel?
				if label and not label:GetAttribute("WideSize") then
					label:SetAttribute("WideSize", label.TextSize)
				end
				if touch then
					local w = h * 1.2
					local col, row = (k - 1) % 3, math.floor((k - 1) / 3)
					b.Size = UDim2.fromOffset(w, h)
					b.Position = UDim2.fromOffset(4 + col * (w + L.gap), L.navTop + row * (h + L.gap))
					if icon then
						icon.Size = UDim2.fromOffset(h * 0.78, h * 0.78)
						icon.Position = UDim2.new(0.5, -h * 0.39, 0, -h * 0.06)
					end
					if label then
						label.Position = UDim2.new(0, 2, 1, -h * 0.36)
						label.Size = UDim2.new(1, -4, 0, h * 0.32)
						label.TextSize = h * (if #label.Text > 7 then 0.2 else 0.26)
					end
				else
					b.Size = UDim2.fromOffset(L.navWidth, h)
					b.Position = UDim2.fromOffset(4, L.navTop + (k - 1) * (h + L.gap))
					if icon then
						icon.Size = UDim2.fromOffset(h * 1.14, h * 1.14)
						icon.Position = UDim2.fromOffset(h * 0.02, -h * 0.14)
					end
					if label then
						label.Position = UDim2.fromOffset(h * 1.06, 0)
						label.Size = UDim2.new(1, -h * 1.06 - 10, 1, -2)
						label.TextSize = label:GetAttribute("WideSize") :: number
					end
				end
			end
		end
		local rows = if touch then math.ceil(#NAV_ORDER / 3) else #NAV_ORDER
		local wide = if touch then 4 + 3 * (h * 1.2 + L.gap) else L.width
		topLeft.Size = UDim2.fromOffset(math.max(L.width, wide), L.navTop + rows * (h + L.gap))
	end

	navButton("Bag", "BAG", UITheme.ICONS.Bag, 1, function() Windows.toggle("Bag") end)
	navButton("Shop", "SHOP", UITheme.ICONS.Shop, 2, function() Windows.toggle("Shop") end)
	navButton("Zones", "ZONES", UITheme.ICONS.Zones, 3, function() Windows.toggle("Zones") end)
	navButton("Index", "INDEX", UITheme.ICONS.Gem, 4, function() Windows.toggle("Index") end)
	navButton("Sanctuary", "SANCTUARY", UITheme.ICONS.Sanctuary, 5, function()
		-- Straight home: no menu. The server picks the spot and rate-limits it.
		Windows.close()
		setSelected("Sanctuary", true)
		ZonesController.travel("plot")
		task.delay(0.6, function() setSelected("Sanctuary", false) end)
	end)

	-- Gold notification badge on INDEX button when Frost Token milestones are ready to claim
	local idxBtn = navButtons["Index"]
	if idxBtn then
		local badge = Instance.new("Frame")
		badge.Name = "ClaimBadge"
		badge.AnchorPoint = Vector2.new(1, 0)
		badge.Position = UDim2.new(1, -6, 0, -4)
		badge.Size = UDim2.fromOffset(26, 26)
		badge.BackgroundColor3 = Color3.fromRGB(255, 206, 54)
		badge.BorderSizePixel = 0
		badge.Visible = false
		badge.ZIndex = 10
		badge.Parent = idxBtn
		corner(badge, 13)
		local bs = Instance.new("UIStroke")
		bs.Color = Color3.fromRGB(100, 48, 0)
		bs.Thickness = 2.4
		bs.Parent = badge
		local bl = UITheme.label(badge, "Count", "1", 15, Color3.fromRGB(64, 28, 0), 0)
		bl.Size = UDim2.fromScale(1, 1)
		indexBadge = badge
		indexBadgeLabel = bl
	end

	Windows.Changed:Connect(function(open: string?)
		for _, id in ipairs({ "Bag", "Shop", "Zones", "Index" }) do
			setSelected(id, open == id)
		end
	end)

	-- A coin gain, thrown up beside the purse (never over the /s rate), and the coin hops.
	local gainCount = 0
	throwGain = function(amount: number)
		if amount <= 0 or gainCount > 6 then
			return
		end
		gainCount += 1
		local label = UITheme.label(gainLayer, "Gain", `+{Format.coins(amount)}`, 20, Color3.fromRGB(255, 226, 72), 2.4)
		label.Position = UDim2.fromOffset(PILL_W + 8, 8)
		label.Size = UDim2.fromOffset(100, 26)
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.ZIndex = 20

		local rise = TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(label, rise, {
			Position = UDim2.fromOffset(PILL_W + 18, -22),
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

	-- The ghost: a white trail that lags behind the real fill, so every
	-- hit visibly takes a chunk out.
	meltGhost = Instance.new("Frame")
	meltGhost.Name = "Ghost"
	meltGhost.Size = UDim2.fromScale(0, 1)
	meltGhost.BackgroundColor3 = Color3.fromRGB(255, 250, 230)
	meltGhost.BorderSizePixel = 0
	meltGhost.Parent = track
	corner(meltGhost, 7)

	meltFill = Instance.new("Frame")
	meltFill.Name = "Fill"
	meltFill.Size = UDim2.fromScale(0, 1)
	meltFill.BackgroundColor3 = Palette.shade("Ice", 0)
	meltFill.BorderSizePixel = 0
	meltFill.ZIndex = 2
	meltFill.Parent = track
	corner(meltFill, 7)
	local fillShine = Instance.new("UIGradient")
	fillShine.Rotation = 90
	fillShine.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(235, 235, 235)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(180, 180, 180)),
	})
	fillShine.Parent = meltFill

	meltPercent = UITheme.label(meltPanel, "Percent", "100%", 18, UITheme.WHITE, 2)
	meltPercent.AnchorPoint = Vector2.new(1, 0)
	meltPercent.Position = UDim2.new(1, -12, 0, 5)
	meltPercent.Size = UDim2.fromOffset(76, 22)
	meltPercent.TextXAlignment = Enum.TextXAlignment.Right
	meltPercent.ZIndex = 3

	meltScale = Instance.new("UIScale")
	meltScale.Parent = meltPanel

	-- Remaining ice health bar: starts at 100% and smoothly drains to 0%.
	-- The white ghost trails behind as each heat tick melts a chunk away.
	RunService.RenderStepped:Connect(function(dt)
		if not meltPanel.Visible then
			return
		end
		meltShown += (meltTargetValue - meltShown) * math.min(1, dt * 14)
		if meltGhostShown > meltShown then
			meltGhostShown += (meltShown - meltGhostShown) * math.min(1, dt * 3.5)
		else
			meltGhostShown = meltShown
		end
		local clamped = math.clamp(meltShown, 0, 1)
		local ghostClamped = math.clamp(meltGhostShown, 0, 1)
		meltFill.Size = UDim2.fromScale(clamped, 1)
		meltGhost.Size = UDim2.fromScale(ghostClamped, 1)
		local pct = math.clamp(math.ceil(clamped * 100), 0, 100)
		meltPercent.Text = `{pct}%`
		if clamped <= 0.20 then
			local p = 0.5 + 0.5 * math.sin(os.clock() * 18)
			meltPanel.Rotation = math.sin(os.clock() * 40) * 1.1
			meltPercent.TextColor3 = UITheme.WHITE:Lerp(Color3.fromRGB(255, 214, 72), p)
			meltFill.BackgroundColor3 = Color3.fromRGB(255, 168, 56)
		elseif clamped <= 0.50 then
			meltPanel.Rotation = 0
			meltPercent.TextColor3 = UITheme.WHITE
			meltFill.BackgroundColor3 = Color3.fromRGB(115, 220, 255):Lerp(Color3.fromRGB(255, 198, 78), (0.50 - clamped) / 0.30)
		else
			meltPanel.Rotation = 0
			meltPercent.TextColor3 = UITheme.WHITE
		end
	end)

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
	meltButton.AnchorPoint = Vector2.new(0.5, 0.5)
	meltButton.Position = UDim2.new(1, -170, 1, -90)
	meltButton.Size = UDim2.new(0, 96, 0, 96)
	meltButton.TextSize = 24
	meltButton.AutoButtonColor = false
	-- A round, glowing heat button, not a flat orange square: the shared
	-- button kit adds a 12 px corner and a lip, which read as a tile.
	for _, c in ipairs(meltButton:GetChildren()) do
		if c:IsA("UICorner") then
			c.CornerRadius = UDim.new(0.5, 0)
		elseif c.Name == "Lip" then
			c:Destroy()
		end
	end
	-- The heat colours live on a disc behind the text: a UIGradient on the
	-- button itself tints its text too, which left orange-on-orange words.
	meltButton.BackgroundTransparency = 1
	meltButton.TextColor3 = Color3.new(1, 1, 1)
	meltButton.TextStrokeColor3 = Color3.fromRGB(120, 30, 10)
	meltButton.TextStrokeTransparency = 0
	meltButton.ZIndex = 3
	local disc = Instance.new("Frame")
	disc.Name = "Disc"
	disc.Size = UDim2.fromScale(1, 1)
	disc.BackgroundColor3 = Color3.new(1, 1, 1)
	disc.BorderSizePixel = 0
	disc.ZIndex = 2
	disc.Parent = meltButton
	local discCorner = Instance.new("UICorner")
	discCorner.CornerRadius = UDim.new(0.5, 0)
	discCorner.Parent = disc
	local heat = Instance.new("UIGradient")
	heat.Rotation = 90
	heat.Color = ColorSequence.new(Color3.fromRGB(255, 214, 90), Color3.fromRGB(240, 84, 40))
	heat.Parent = disc
	-- The word sits in its own label above the disc (children draw over
	-- their parent in this HUD, so the button's own text would be hidden).
	meltButton.Text = ""
	local caption = Instance.new("TextLabel")
	caption.Name = "Caption"
	caption.BackgroundTransparency = 1
	caption.Size = UDim2.fromScale(1, 1)
	caption.Font = UITheme.FONT
	caption.Text = "MELT"
	caption.TextSize = 24
	caption.TextColor3 = Color3.new(1, 1, 1)
	caption.TextStrokeColor3 = Color3.fromRGB(120, 30, 10)
	caption.TextStrokeTransparency = 0
	caption.ZIndex = 4
	caption.Parent = meltButton
	local ring = Instance.new("UIStroke")
	ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ring.Color = Color3.fromRGB(255, 248, 225)
	ring.Thickness = 4
	ring.Parent = meltButton
	local meltPulse = Instance.new("UIScale")
	meltPulse.Name = "Pulse"
	meltPulse.Parent = meltButton
	-- Breathes while a block is in reach, so a thumb knows it will work.
	RunService.RenderStepped:Connect(function()
		if meltButton.Visible and meltPanel.Visible then
			meltPulse.Scale = 1 + 0.06 * (0.5 + 0.5 * math.sin(os.clock() * 6))
			ring.Color = Color3.fromRGB(255, 248, 225):Lerp(Color3.fromRGB(255, 190, 80), 0.5 + 0.5 * math.sin(os.clock() * 6))
		else
			meltPulse.Scale = 1
			ring.Color = Color3.fromRGB(255, 248, 225)
		end
	end)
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

-- Put the touch melt button just up and to the left of Roblox's jump button,
-- sized to match it, so the two never overlap. The jump button's spot and
-- size depend on the screen, so it is read, not guessed.
local function placeMeltButton()
	local touchGui = playerGui:FindFirstChild("TouchGui")
	local jump = touchGui and touchGui:FindFirstChild("JumpButton", true) :: GuiObject?
	local hud = meltButton:FindFirstAncestorOfClass("ScreenGui")
	if not jump or not hud or jump.AbsoluteSize.X < 4 then
		meltButton.Position = UDim2.new(1, -170, 1, -90)
		meltButton.Size = UDim2.fromOffset(96, 96)
		return
	end
	local inset = GuiService:GetGuiInset()
	local function origin(g: ScreenGui): Vector2
		return if g.IgnoreGuiInset then Vector2.zero else inset
	end
	local js = jump.AbsoluteSize
	local jumpCentre = jump.AbsolutePosition + js / 2 + origin(touchGui :: ScreenGui) - origin(hud)
	local size = math.clamp(js.X * 1.2, 64, 120)
	local centre = jumpCentre + Vector2.new(-(js.X / 2 + size / 2 + 14), -js.Y * 0.55)
	meltButton.Size = UDim2.fromOffset(size, size)
	meltButton.Position = UDim2.fromOffset(centre.X, centre.Y)
	local caption = meltButton:FindFirstChild("Caption") :: TextLabel?
	if caption then
		caption.TextSize = math.floor(size * 0.25)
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
		meltButton.Visible = (preferred == Enum.PreferredInput.Touch) and not Windows.isBlocked()
		layoutNav()
		if preferred == Enum.PreferredInput.Touch then
			placeMeltButton()
		end
		if not toolReady then
			-- The melter starts in the hotbar; say how to take it out.
			if preferred == Enum.PreferredInput.Touch then
				meltHint.Text = "Tap your melter in the hotbar first"
			elseif preferred == Enum.PreferredInput.Gamepad then
				meltHint.Text = "Take out your melter with RB first"
			else
				meltHint.Text = "Press 1 to take out your melter"
			end
		elseif meltRateText ~= "" then
			meltHint.Text = meltRateText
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
	-- Roblox builds the touch controls after the HUD, and rebuilds them when
	-- the screen turns, so the melt button re-reads the jump button now and
	-- then. Cheap: a few property reads once a second, on touch only.
	task.spawn(function()
		while true do
			task.wait(1)
			if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
				pcall(placeMeltButton)
			end
		end
	end)
	Windows.BlockedChanged:Connect(apply)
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
		meltModel = nil
		meltRateText = ""
		return
	end

	local iceTypeId = model:GetAttribute("IceType")
	local config = if type(iceTypeId) == "string" then IceConfig.get(iceTypeId) else nil
	if model ~= meltModel then
		-- New block under the cursor: pop the panel in and jump straight to its remaining %
		meltModel = model
		local m = model:GetAttribute("MaxHealth")
		local c = model:GetAttribute("CurrentHealth")
		local rem = if type(m) == "number" and type(c) == "number" and m > 0 then math.clamp(c / m, 0, 1) else 1
		meltShown, meltGhostShown, meltTargetValue = rem, rem, rem
		meltScale.Scale = 0.75
		TweenService:Create(meltScale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	meltPanel.Visible = true
	meltName.Text = if config then config.name else "Ice"
	if config and meltShown > 0.50 then
		meltFill.BackgroundColor3 = Palette.shade(config.family, 0)
	end
end

-- Takes fraction REMAINING (health / max), from 1.0 (100%) down to 0.0 (0%).
function UIController.setProgress(fraction: number)
	meltTargetValue = math.clamp(fraction, 0, 1)
end

-- Communicates melter effectiveness as %/sec instead of unexplained raw damage numbers.
function UIController.setMeltRate(toolName: string, pctPerSecond: number)
	local rateStr = if pctPerSecond >= 10
		then string.format("%.0f%%/s", pctPerSecond)
		else string.format("%.1f%%/s", pctPerSecond)
	local nextText = `{toolName}  •  -{rateStr}`
	if nextText ~= meltRateText then
		meltRateText = nextText
		applyHint()
	end
end

-- A little kick on every heat tick.
function UIController.hitBar()
	if meltScale.Scale < 1.04 then
		meltScale.Scale = 1.06
		TweenService:Create(meltScale, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end

-- A big kick and a flash at 25 / 50 / 75%.
function UIController.milestoneBar(index: number)
	meltScale.Scale = 1.2 + index * 0.05
	TweenService:Create(meltScale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	Juice.twinkle(meltPanel, Color3.fromRGB(255, 240, 160), 4 + index * 2, 0.4)
end

---------------------------------------------------------------------------
-- Animal reveal
---------------------------------------------------------------------------

type RevealEntry = { record: Types.AnimalRecord, iceType: string, at: Vector3?, hatched: boolean, discovery: Types.DiscoverySummary? }
local revealQueue: { RevealEntry } = {}
local revealing = false

local function showReveal(record: Types.AnimalRecord, discovery: Types.DiscoverySummary?)
	Windows.setModal("AnimalReveal", true)
	local species = AnimalConfig.get(record.species)
	local rarityColor = Palette.Rarity[record.rarity] or Palette.shade("Stone", 0)
	local tier = Juice.tier(record.rarity)

	-- Behind the card: a soft dim for rare finds, and god-rays in the
	-- rarity colour that spin faster and wider the rarer it is.
	local backdrop: Frame? = nil
	if tier >= 3 then
		local b = Instance.new("Frame")
		b.Name = "Backdrop"
		b.Size = UDim2.new(1, 0, 1, 60)
		b.Position = UDim2.fromOffset(0, -60)
		b.BackgroundColor3 = Color3.fromRGB(8, 6, 18)
		b.BackgroundTransparency = 1
		b.BorderSizePixel = 0
		b.Parent = revealGui
		TweenService:Create(b, TweenInfo.new(0.2), { BackgroundTransparency = 0.55 - tier * 0.04 }):Play()
		backdrop = b
	end
	local raysHolder = Instance.new("Frame")
	raysHolder.Name = "Rays"
	raysHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	raysHolder.Position = UDim2.fromScale(0.5, 0.5)
	raysHolder.Size = UDim2.fromOffset(10, 10)
	raysHolder.BackgroundTransparency = 1
	raysHolder.Parent = revealGui
	local rays = Juice.sunburst(raysHolder, rarityColor, 520 + tier * 70, 8 + tier * 2, 25 + tier * 12)
	local raysScale = Instance.new("UIScale")
	raysScale.Scale = 0
	raysScale.Parent = rays
	TweenService:Create(raysScale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

	local card = UITheme.slice(revealGui, "Card", "Window", 230)
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.new(0.5, 0, 0.5, 0)
	card.Size = UDim2.new(0, 356, 0, 486)

	-- Accurate discovery accomplishment badges (only shown when genuinely earned!)
	if discovery then
		local badges: { { text: string, color: Color3 } } = {}
		if discovery.isNewSpecies then
			table.insert(badges, { text = "NEW ANIMAL DISCOVERED!", color = Color3.fromRGB(56, 214, 255) })
		end
		if discovery.isNewMutation then
			table.insert(badges, { text = `NEW {record.mutation:upper()} MUTATION!`, color = Palette.Mutation[record.mutation] or Color3.fromRGB(220, 140, 255) })
		end
		if discovery.isWeightRecord then
			table.insert(badges, { text = "NEW WEIGHT RECORD!", color = Color3.fromRGB(110, 238, 140) })
		end
		if #badges > 0 then
			local row = Instance.new("Frame")
			row.Name = "DiscoveryBadges"
			row.BackgroundTransparency = 1
			row.AnchorPoint = Vector2.new(0.5, 0)
			row.Position = UDim2.new(0.5, 0, 0, 40)
			row.Size = UDim2.new(1, -24, 0, 24)
			row.ZIndex = 6
			row.Parent = card
			local rl = Instance.new("UIListLayout")
			rl.FillDirection = Enum.FillDirection.Horizontal
			rl.HorizontalAlignment = Enum.HorizontalAlignment.Center
			rl.Padding = UDim.new(0, 6)
			rl.Parent = row
			for _, b in ipairs(badges) do
				local pill = Instance.new("Frame")
				pill.Size = UDim2.fromOffset(0, 22)
				pill.AutomaticSize = Enum.AutomaticSize.X
				pill.BackgroundColor3 = b.color
				pill.BorderSizePixel = 0
				pill.ZIndex = 6
				pill.Parent = row
				corner(pill, 8)
				local pad = Instance.new("UIPadding")
				pad.PaddingLeft = UDim.new(0, 10)
				pad.PaddingRight = UDim.new(0, 10)
				pad.Parent = pill
				local bl = UITheme.label(pill, "Text", b.text, 12, Color3.fromRGB(14, 24, 52), 0)
				bl.Size = UDim2.fromOffset(0, 22)
				bl.AutomaticSize = Enum.AutomaticSize.X
				bl.ZIndex = 7
			end
		end
	end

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
		-- Framed close so the animal fills the card (at 2.1x it was a speck on
		-- a big pedestal), and it hops happily while the camera circles.
		local reach = math.max(extents.X, extents.Y, extents.Z) * 1.3 + 0.8
		local basePivot = model:GetPivot()
		local focus = basePivot.Position + Vector3.new(0, extents.Y * 0.1, 0)
		local angle = 0
		local born = os.clock()
		spin = RunService.RenderStepped:Connect(function(dt)
			angle += dt * 0.7
			local t = os.clock() - born
			local hop = math.abs(math.sin(t * 3.2)) * extents.Y * 0.12
			model:PivotTo(basePivot + Vector3.new(0, hop, 0))
			viewCamera.CFrame = CFrame.new(
				focus + Vector3.new(math.sin(angle) * reach, reach * 0.36, math.cos(angle) * reach),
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

	-- Entrance: the card slams in from small with a spin and an overshoot
	-- (through a UIScale, so the contents scale with it), then the banner
	-- stamps down on top a beat later.
	local cardScale = Instance.new("UIScale")
	cardScale.Scale = 0.1
	cardScale.Parent = card
	card.Rotation = -14
	TweenService:Create(cardScale, TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(card, TweenInfo.new(0.6, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), { Rotation = 0 }):Play()

	Juice.sound(if tier >= 5 then "Tada" elseif tier >= 3 then "RevealBig" else "Reveal")
	if tier >= 3 then
		Juice.confetti(30 + tier * 20)
	end
	if tier >= 5 then
		task.delay(0.35, function() Juice.confetti(60, Vector2.new(0.15, 0.6)) Juice.confetti(60, Vector2.new(0.85, 0.6)) end)
	end

	local bannerScale = Instance.new("UIScale")
	bannerScale.Scale = 0
	bannerScale.Parent = banner
	task.delay(0.22, function()
		bannerScale.Scale = 2.4
		TweenService:Create(bannerScale, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 1 }):Play()
		task.delay(0.22, function()
			Juice.sound("Pop", { speed = 0.8, volume = 1.2 })
			Juice.shake(0.15 + tier * 0.05)
			Juice.punch(card, 1.05, 0.2)
			Juice.twinkle(banner, Color3.new(1, 1, 1):Lerp(rarityColor, 0.3), 4 + tier * 2, 0.6)
		end)
	end)

	-- The shine sweeps across once the card has settled; rare+ sweep twice.
	Juice.shine(card, 0.5)
	if tier >= 3 then
		Juice.shine(card, 1.4)
	end

	-- The name pops in, and the worth counts up from zero.
	nameLabel.TextTransparency = 1
	task.delay(0.35, function()
		nameLabel.TextTransparency = 0
		Juice.punch(nameLabel, 1.6, 0.3)
	end)
	valueLabel.Text = "Worth 0 coins"
	task.delay(0.55, function()
		Juice.countUp(valueLabel, record.value, 0.6 + tier * 0.12, function(v)
			return `Worth {Format.coins(math.floor(v))} coins`
		end, true)
	end)

	-- Mutations shimmer through their colour so they never look ordinary.
	if record.mutation ~= "Normal" then
		local base = details.TextColor3
		task.spawn(function()
			while details.Parent do
				local t = os.clock()
				details.TextColor3 = if record.mutation == "Rainbow"
					then Color3.fromHSV((t * 0.5) % 1, 0.6, 1)
					else base:Lerp(Color3.new(1, 1, 1), 0.5 + 0.5 * math.sin(t * 6))
				task.wait()
			end
		end)
	end

	-- Idle life: the card bobs gently while it waits, and the rarer the find
	-- the more stars keep popping off it.
	local bobStart = os.clock()
	local bob = RunService.RenderStepped:Connect(function()
		local t = os.clock() - bobStart
		if t > 0.6 then
			card.Position = UDim2.new(0.5, 0, 0.5, math.sin(t * 2.2) * 5)
		end
	end)
	if tier >= 2 then
		Juice.twinkle(card, Color3.new(1, 1, 1):Lerp(rarityColor, 0.4), 6 + tier * 4, 3 + tier * 0.4)
	end

	-- 20-second inspection window with a clear, safe default (animal is already
	-- safely in your Bag; expiring auto-keeps it and never sells or loses it).
	local HOLD = 20
	local countdownLabel = UITheme.label(card, "AutoKeepHint", `Auto-keeping in {HOLD}s (Safe in Bag)`, 13, Color3.fromRGB(182, 228, 255), 1.4)
	countdownLabel.AnchorPoint = Vector2.new(0.5, 1)
	countdownLabel.Position = UDim2.new(0.5, 0, 1, -24)
	countdownLabel.Size = UDim2.new(1, -40, 0, 18)
	countdownLabel.ZIndex = 4

	local timerTrack = Instance.new("Frame")
	timerTrack.Name = "Timer"
	timerTrack.AnchorPoint = Vector2.new(0.5, 1)
	timerTrack.Position = UDim2.new(0.5, 0, 1, -14)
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
	task.spawn(function()
		local openedAt = os.clock()
		while not closed and countdownLabel.Parent do
			local rem = math.max(0, math.ceil(HOLD - (os.clock() - openedAt)))
			countdownLabel.Text = `Auto-keeping in {rem}s (Safe in Bag)`
			task.wait(0.25)
		end
	end)

	local function close(sold: boolean?)
		-- Both buttons and the timer can reach this; firing twice would unblock
		-- the queue twice and skip the next reveal.
		if closed then
			return
		end
		closed = true
		Windows.setModal("AnimalReveal", false)
		bob:Disconnect()
		-- Exit: kept animals shrink off toward the Bag on the left; sold ones
		-- spin away in a burst of coin colour.
		Juice.sound("Pop", { speed = if sold then 1.4 else 1.0 })
		TweenService:Create(raysScale, TweenInfo.new(0.2), { Scale = 0 }):Play()
		if backdrop then
			TweenService:Create(backdrop, TweenInfo.new(0.2), { BackgroundTransparency = 1 }):Play()
		end
		local exitInfo = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		TweenService:Create(cardScale, exitInfo, { Scale = 0.05 }):Play()
		TweenService:Create(card, exitInfo, {
			Position = if sold then UDim2.fromScale(0.5, 0.15) else UDim2.fromScale(0.06, 0.38),
			Rotation = if sold then 200 else -25,
		}):Play()
		if sold then
			Juice.confetti(24, Vector2.new(0.5, 0.45), { Color3.fromRGB(255, 214, 72), Color3.fromRGB(255, 236, 150), Color3.fromRGB(240, 170, 40) })
		end
		task.wait(0.32)
		if spin then
			spin:Disconnect()
		end
		card:Destroy()
		raysHolder:Destroy()
		if backdrop then
			backdrop:Destroy()
		end
		-- Accurate post-reveal toast (never labels duplicates "New Animal Discovered!")
		if not sold then
			Toasts.animal(record, discovery)
		end
		if discovery and discovery.unlockedMilestones then
			for _, m in ipairs(discovery.unlockedMilestones) do
				Toasts.milestoneUnlocked(m.title, m.rewardTokens)
			end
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
				-- Cinematic hatches run here, in turn, so the camera never
				-- zooms while another card is open. If one fails it must not
				-- swallow the reveal: the animal is already in the bag.
				if not entry.hatched and entry.at then
					local hatched, hatchErr = pcall(Hatch.play, entry.record, entry.iceType, entry.at)
					if not hatched then
						warn(`[UIController] hatch failed: {hatchErr}`)
						Hatch.recover()
					end
				end
				local ok, err = pcall(showReveal, entry.record, entry.discovery)
				if not ok then
					warn(`[UIController] reveal failed: {err}`)
					Windows.setModal("AnimalReveal", false)
				end
			end
		end
		revealing = false
	end)
end

function UIController.reveal(record: Types.AnimalRecord, iceType: string, at: Vector3?, discovery: Types.DiscoverySummary?)
	-- Queue, so melting two blocks at once never stacks two cards.
	if #revealQueue > 8 then
		return
	end
	if at and not Hatch.isCinematic(record) then
		-- Quick hatches play the moment the ice breaks, right where it
		-- broke, even while an earlier card is still up; only the card
		-- waits its turn.
		task.spawn(function()
			local ok, err = pcall(Hatch.play, record, iceType, at)
			if not ok then
				warn(`[UIController] hatch failed: {err}`)
			end
			table.insert(revealQueue, { record = record, iceType = iceType, at = at, hatched = true, discovery = discovery })
			drainRevealQueue()
		end)
		return
	end
	table.insert(revealQueue, { record = record, iceType = iceType, at = at, hatched = false, discovery = discovery })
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
	IndexController.setProfile(view)
	SatchelController.setProfile(view)

	-- Update INDEX nav button notification badge with count of claimable milestones
	if indexBadge and indexBadgeLabel then
		local ready = IndexConfig.countClaimable(view.indexRecords, view.claimedIndexMilestones)
		indexBadge.Visible = ready > 0
		indexBadgeLabel.Text = tostring(ready)
	end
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
	IndexController.start()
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
