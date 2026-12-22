--!strict
-- Toasts
-- One reusable "something good just happened" card, top right, one at a time.
--
-- Used for new animals (after the reveal card closes) and for purchases (only
-- when the server's Purchased event arrives, so a refused purchase never shows
-- one). Plain one-line messages still go through UIController.notify.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimalConfig = require(Shared.Config.AnimalConfig)
local Format = require(Shared.Util.Format)
local Types = require(Shared.Types)

local UITheme = require(script.Parent.UITheme)
local PetCard = require(script.Parent.PetCard)

local Toasts = {}

export type Spec = {
	title: string,       -- small coloured heading
	line1: string,       -- the main line
	line2: string?,      -- the confirmation line
	line2Color: Color3?,
	accent: Color3,      -- border and heading colour
	icon: string?,       -- an image, or
	record: Types.AnimalRecord?, -- an animal to show in a small preview
	hold: number,
	sparkle: boolean?,   -- rare finds get a slow shimmer
}

local W, H = 380, 104
local gui: ScreenGui? = nil
local queue: { Spec } = {}
local running = false

local function ensureGui(): ScreenGui
	if gui and gui.Parent then
		return gui
	end
	local g = Instance.new("ScreenGui")
	g.Name = "Toasts"
	g.ResetOnSpawn = false
	g.DisplayOrder = 12
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = g
	return g
end

local function show(spec: Spec)
	local g = ensureGui()
	local scale = Instance.new("UIScale")
	-- Same size rule as the HUD, so it is readable on a phone and not huge on a monitor.
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1366, 768)
	scale.Scale = math.clamp(math.min(vp.X / 1150, vp.Y / 680), 0.55, 1.1)

	local holder = Instance.new("Frame")
	holder.Name = "Toast"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(1, 0)
	holder.Size = UDim2.fromOffset(W, H)
	holder.Position = UDim2.new(1, W + 40, 0, 70)
	holder.Parent = g
	scale.Parent = holder

	local card = UITheme.panel9(holder, "Card", 120)
	card.Size = UDim2.fromScale(1, 1)
	local stroke = Instance.new("UIStroke")
	stroke.Color = spec.accent
	stroke.Thickness = 3
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = card
	UITheme.corner(card, 18)

	-- Picture on the left.
	local pic = Instance.new("Frame")
	pic.Name = "Picture"
	pic.BackgroundColor3 = Color3.fromRGB(20, 40, 90)
	pic.BackgroundTransparency = 0.35
	pic.Position = UDim2.fromOffset(12, 12)
	pic.Size = UDim2.fromOffset(H - 24, H - 24)
	pic.Parent = card
	UITheme.corner(pic, 14)
	local picStroke = Instance.new("UIStroke")
	picStroke.Color = spec.accent
	picStroke.Thickness = 2
	picStroke.Parent = pic
	local stop: () -> () = function() end
	if spec.record then
		local ok, _, s = pcall(PetCard.preview, pic, spec.record, true)
		if ok and s then
			stop = s
		end
	elseif spec.icon then
		UITheme.icon(pic, "Icon", spec.icon, UDim2.new(1, -8, 1, -8), UDim2.fromOffset(4, 4))
	end

	local x = H + 2
	local title = UITheme.label(card, "Title", spec.title, 18, spec.accent, 2)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Position = UDim2.fromOffset(x, 10)
	title.Size = UDim2.new(1, -x - 12, 0, 22)
	local l1 = UITheme.label(card, "Line1", spec.line1, 24, UITheme.WHITE, 2.4)
	l1.TextXAlignment = Enum.TextXAlignment.Left
	l1.Position = UDim2.fromOffset(x, 34)
	l1.Size = UDim2.new(1, -x - 12, 0, 30)
	l1.TextScaled = true
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = 24
	cap.Parent = l1
	if spec.line2 then
		local l2 = UITheme.label(card, "Line2", spec.line2, 18, spec.line2Color or UITheme.INCOME, 2)
		l2.TextXAlignment = Enum.TextXAlignment.Left
		l2.Position = UDim2.fromOffset(x, 66)
		l2.Size = UDim2.new(1, -x - 12, 0, 24)
		l2.TextScaled = true
		local cap2 = Instance.new("UITextSizeConstraint")
		cap2.MaxTextSize = 18
		cap2.Parent = l2
	end

	-- Rare finds: the border breathes and a light sweeps across, once a second.
	local loops: { Tween } = {}
	if spec.sparkle then
		local t = TweenService:Create(stroke, TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Thickness = 6 })
		t:Play()
		table.insert(loops, t)
		local sheen = Instance.new("Frame")
		sheen.Name = "Sheen"
		sheen.BackgroundColor3 = Color3.new(1, 1, 1)
		sheen.BackgroundTransparency = 0.82
		sheen.BorderSizePixel = 0
		sheen.Size = UDim2.new(0, 40, 1, 0)
		sheen.Position = UDim2.new(0, -60, 0, 0)
		sheen.Rotation = 12
		sheen.ZIndex = 6
		sheen.Parent = card
		card.ClipsDescendants = true
		local sweep = TweenService:Create(sheen, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, -1, false, 0.5), { Position = UDim2.new(1, 20, 0, 0) })
		sweep:Play()
		table.insert(loops, sweep)
	end

	-- In from the right, hold, out to the right.
	local inTween = TweenService:Create(holder, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.new(1, -16, 0, 70) })
	inTween:Play()
	task.wait(spec.hold)
	local outTween = TweenService:Create(holder, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.new(1, W + 40, 0, 70) })
	outTween:Play()
	outTween.Completed:Wait()
	for _, t in ipairs(loops) do
		t:Cancel()
	end
	stop()
	holder:Destroy()
end

local function drain()
	if running then
		return
	end
	running = true
	task.spawn(function()
		while #queue > 0 do
			local spec = table.remove(queue, 1) :: Spec
			-- A long backlog plays faster rather than making the player wait.
			if #queue >= 2 then
				spec.hold = math.min(spec.hold, 1.4)
			end
			local ok, err = pcall(show, spec)
			if not ok then
				warn(`[Toasts] {err}`)
			end
		end
		running = false
	end)
end

function Toasts.push(spec: Spec)
	if #queue >= 6 then
		-- Drop the oldest waiting one rather than growing without end.
		table.remove(queue, 1)
	end
	table.insert(queue, spec)
	drain()
end

local function rarityRank(rarity: string): number
	for i, name in ipairs(AnimalConfig.RarityOrder) do
		if name == rarity then
			return i
		end
	end
	return 1
end

-- Accurate discovery toast: only displays "New Animal Discovered!" when the
-- species is genuinely discovered for the first time in the Animal Index.
function Toasts.animal(record: Types.AnimalRecord, discovery: Types.DiscoverySummary?)
	local rank = rarityRank(record.rarity)
	local top = #AnimalConfig.RarityOrder
	local name = PetCard.speciesName(record)
	local mutation = if record.mutation and record.mutation ~= "Normal" then `{record.mutation} ` else ""

	local title = "Animal Collected"
	local accent = UITheme.rarityColor(record.rarity)
	local sparkle = rank >= 4

	if discovery and discovery.isNewSpecies then
		title = "New Animal Discovered!"
		sparkle = true
	elseif discovery and discovery.isNewMutation then
		title = "NEW MUTATION DISCOVERED!"
		sparkle = true
	elseif discovery and discovery.isWeightRecord then
		title = "NEW WEIGHT RECORD!"
		sparkle = true
	elseif rank >= top - 1 then
		title = "INCREDIBLE FIND!"
	elseif rank >= 4 then
		title = "RARE FIND!"
	end

	Toasts.push({
		title = title,
		line1 = `{mutation}{name}  -  {record.rarity}`,
		line2 = if record.unstable then "In your satchel - carry it home" else "Safe in your Bag",
		line2Color = if record.unstable then Color3.fromRGB(190, 170, 255) else UITheme.INCOME,
		accent = accent,
		record = record,
		hold = math.clamp(2.4 + (rank - 1) * 0.45, 2.4, 4.8),
		sparkle = sparkle,
	})
end

function Toasts.milestoneUnlocked(title: string, rewardTokens: number)
	Toasts.push({
		title = "COLLECTION MILESTONE!",
		line1 = title,
		line2 = `Claim +{rewardTokens} Frost Tokens in Animal Index`,
		line2Color = Color3.fromRGB(140, 240, 255),
		accent = Color3.fromRGB(255, 214, 72),
		icon = UITheme.ICONS.Gem,
		hold = 4.2,
		sparkle = true,
	})
end

-- "Purchase successful!  Heat Gun  -1,500 coins"
function Toasts.purchase(item: string, detail: string, cost: number)
	Toasts.push({
		title = "Purchase successful!",
		line1 = item,
		-- The cost is the line that matters; a long detail would shrink it to
		-- unreadable, so the detail only rides along when it is short.
		line2 = if cost > 0
			then (if #detail <= 18 then `-{Format.commas(cost)} coins  -  {detail}` else `-{Format.commas(cost)} coins`)
			else detail,
		line2Color = Color3.fromRGB(255, 214, 90),
		accent = Color3.fromRGB(110, 230, 140),
		icon = UITheme.ICONS.Coin,
		hold = 2.8,
	})
end

return Toasts
