--!strict
-- UITheme
-- The chunky cartoon kit: every panel, button and card in the game is made of
-- these, so the HUD, the bag and the reveal card are visibly one thing.
--
-- The look is a hard dark outline around a flat bright fill, with a header bar
-- a step darker than the body. Same rule as the world geometry: one colour
-- family per surface, flat fill, and depth from a step on the ladder rather
-- than from a gradient or a drop shadow.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Palette = require(Shared.Config.Palette)

local UITheme = {}

UITheme.OUTLINE = Color3.fromRGB(26, 22, 44)
UITheme.INK = Color3.fromRGB(34, 28, 54)
UITheme.PAPER = Color3.fromRGB(246, 248, 253)
UITheme.FONT = Enum.Font.FredokaOne

function UITheme.corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
	return c
end

function UITheme.outline(parent: Instance, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Color = UITheme.OUTLINE
	s.Thickness = thickness or 3
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

function UITheme.pad(parent: Instance, px: number)
	local p = Instance.new("UIPadding")
	p.PaddingLeft = UDim.new(0, px)
	p.PaddingRight = UDim.new(0, px)
	p.PaddingTop = UDim.new(0, px)
	p.PaddingBottom = UDim.new(0, px)
	p.Parent = parent
	return p
end

function UITheme.panel(parent: Instance, name: string, color: Color3?): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundColor3 = color or UITheme.PAPER
	frame.BorderSizePixel = 0
	frame.Parent = parent
	UITheme.corner(frame, 14)
	UITheme.outline(frame, 3)
	return frame
end

function UITheme.text(parent: Instance, name: string, content: string, size: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Font = UITheme.FONT
	label.Text = content
	label.TextSize = size
	label.TextColor3 = UITheme.INK
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = parent
	return label
end

-- A heading, light on a dark outline, the way the reference screens read.
function UITheme.heading(parent: Instance, name: string, content: string, size: number): TextLabel
	local label = UITheme.text(parent, name, content, size)
	label.TextColor3 = UITheme.PAPER
	label.TextStrokeColor3 = UITheme.OUTLINE
	label.TextStrokeTransparency = 0
	label.TextXAlignment = Enum.TextXAlignment.Center
	return label
end

function UITheme.button(parent: Instance, name: string, content: string, family: string): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.BackgroundColor3 = Palette.shade(family, 0)
	b.BorderSizePixel = 0
	b.AutoButtonColor = true
	b.Font = UITheme.FONT
	b.Text = content
	b.TextSize = 20
	b.TextColor3 = UITheme.PAPER
	b.TextStrokeColor3 = UITheme.OUTLINE
	b.TextStrokeTransparency = 0
	b.Parent = parent
	UITheme.corner(b, 12)
	UITheme.outline(b, 3)

	-- The lip: a lighter band across the top of the fill. Flat colour, one
	-- ladder step, no gradient.
	local lip = Instance.new("Frame")
	lip.Name = "Lip"
	lip.Size = UDim2.new(1, 0, 0, 7)
	lip.BackgroundColor3 = Palette.shade(family, 2)
	lip.BorderSizePixel = 0
	lip.ZIndex = b.ZIndex
	lip.Parent = b
	UITheme.corner(lip, 12)

	return b
end

-- A titled window: dark outlined shell, coloured header bar, close button.
-- Returns the shell, the body to fill, and the close button.
function UITheme.window(parent: Instance, name: string, title: string, family: string, size: UDim2): (Frame, Frame, TextButton)
	local shell = UITheme.panel(parent, name, Palette.shade(family, -2))
	shell.AnchorPoint = Vector2.new(0.5, 0.5)
	shell.Position = UDim2.fromScale(0.5, 0.5)
	shell.Size = size

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 52)
	header.BackgroundColor3 = Palette.shade(family, 0)
	header.BorderSizePixel = 0
	header.Parent = shell
	UITheme.corner(header, 14)

	local titleLabel = UITheme.heading(header, "Title", title, 28)
	titleLabel.Size = UDim2.new(1, -120, 1, 0)
	titleLabel.Position = UDim2.new(0, 60, 0, 0)

	local close = UITheme.button(header, "Close", "X", "Awning")
	close.AnchorPoint = Vector2.new(1, 0.5)
	close.Position = UDim2.new(1, -10, 0.5, 0)
	close.Size = UDim2.new(0, 40, 0, 36)

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.new(0, 10, 0, 60)
	body.Size = UDim2.new(1, -20, 1, -70)
	body.BackgroundColor3 = Color3.fromRGB(44, 38, 66)
	body.BorderSizePixel = 0
	body.Parent = shell
	UITheme.corner(body, 10)
	UITheme.outline(body, 3)

	return shell, body, close
end

---------------------------------------------------------------------------
-- The ice kit
--
-- Every frame, button, card and pill is a nine-slice PNG: faceted glacier
-- glass around a deep navy pane, gem buttons with bevelled facets, frosted
-- cards, snow caps, icicles and crystal clusters. The images were painted for
-- Melt Ice from the UI concept and only carry decoration: every word and
-- number on top of them is live text.
---------------------------------------------------------------------------

local TweenService = game:GetService("TweenService")

UITheme.NAVY = Color3.fromRGB(4, 18, 52)
UITheme.BODY_TOP = Color3.fromRGB(8, 36, 92)
UITheme.BODY_BOTTOM = Color3.fromRGB(3, 18, 54)
UITheme.WELL = Color3.fromRGB(4, 22, 62)
UITheme.WHITE = Color3.fromRGB(255, 255, 255)
UITheme.INCOME = Color3.fromRGB(68, 255, 86)
UITheme.CYAN = Color3.fromRGB(72, 236, 255)

local IMG = {
	Window = "rbxassetid://81334612226656",
	Panel = "rbxassetid://83023331002703",
	Well = "rbxassetid://114403039042237",
	Pill = "rbxassetid://113428798344861",
	Card = "rbxassetid://104303501047912",
	CardGlow = "rbxassetid://92599914822709",
	Plaque = "rbxassetid://76260181021445",
	Snow = "rbxassetid://99310816937209",
	Drift = "rbxassetid://77670042154275",
	Icicles = "rbxassetid://120832726573753",
	CrystalsCorner = "rbxassetid://97972626010958",
	CrystalsCrown = "rbxassetid://89016478387048",
	NavTile = "rbxassetid://99394428115287",
	Pedestal = "rbxassetid://77535926043608",
	Close = "rbxassetid://123894205865103",
	Dna = "rbxassetid://124590173712479",
	Kettlebell = "rbxassetid://119376003479594",
	Income = "rbxassetid://71339729498354",
	Padlock = "rbxassetid://103523288591165",
	-- v112 design system: bevelled ice frames with no snow on them.
	NavFrame = "rbxassetid://72453851851152",   -- 400x124, chamfer 30
	NavGlow = "rbxassetid://130867312708807",    -- 428x152, the frame's shape blurred
	ZoneCard = "rbxassetid://71501814335664",    -- 600x170, chamfer 30
	Thumb = {
		SnowyMeadow = "rbxassetid://136363158580602",
		FrozenLake = "rbxassetid://121603014632428",
		GlacierCaves = "rbxassetid://71379473418831",
		DeepHollow = "rbxassetid://104945330231021",
	},
	Gem = {
		Blue = "rbxassetid://72046696265256",
		Gold = "rbxassetid://91449136350307",
		Purple = "rbxassetid://137706734394425",
		Green = "rbxassetid://132133326698492",
		Red = "rbxassetid://85649501958477",
		Grey = "rbxassetid://135648543406952",
		Pink = "rbxassetid://121184815854471",
		Ice = "rbxassetid://124440136703694",
		White = "rbxassetid://121654279734860",
	},
}
UITheme.IMG = IMG

-- The HUD's footprint, in its own design units, shared so windows can keep
-- clear of it. The column is scaled as a group by UITheme.fit.
UITheme.HUD = {
	x = 12, y = 8,
	width = 236, height = 470,
	pillRight = 232,   -- right edge of the currency pills
	pillBottom = 102,  -- bottom of the token pill
	navTop = 114,      -- first nav button
	tile = 74, gap = 10, -- nav button height and spacing
	navWidth = 224,    -- nav button width
	navRight = 232,    -- right edge of the nav column
	minScale = 0.56, maxScale = 1.15,
}
UITheme.HUD.width = 240
UITheme.HUD.height = UITheme.HUD.navTop + 4 * (UITheme.HUD.tile + UITheme.HUD.gap)

-- The HUD's scale for a screen size, the same sum UITheme.fit makes.
function UITheme.hudScale(size: Vector2): number
	return math.clamp(math.min(size.X / 1040, size.Y / 630), UITheme.HUD.minScale, UITheme.HUD.maxScale)
end

-- Nine-slice centres, in image pixels.
local SLICE = {
	Window = { Rect.new(82, 82, 238, 238), 320 },
	Panel = { Rect.new(42, 42, 158, 158), 200 },
	Well = { Rect.new(30, 30, 130, 130), 160 },
	Pill = { Rect.new(44, 38, 256, 46), 84 },
	Card = { Rect.new(26, 26, 118, 158), 184 },
	CardGlow = { Rect.new(34, 34, 130, 170), 204 },
	Gem = { Rect.new(42, 40, 214, 56), 96 },
	Plaque = { Rect.new(54, 44, 306, 56), 100 },
}
UITheme.SLICE = SLICE

-- Old gradient names map onto gem colours.
local GEM_FOR = {
	Blue = "Blue", Sky = "Blue", Ice = "DarkBlue", DarkBlue = "DarkBlue", Card = "Blue", Pill = "Blue",
	Purple = "Purple", Green = "Green", Gold = "Gold", Red = "Red", Pink = "Pink", Grey = "Grey",
}

-- Vibrant 3-stop gradients multiplied onto IMG.Gem.White so every button, tab,
-- and pill keeps its faceted ice bevels while staying saturated and punchy.
local GEM_SEQ: { [string]: ColorSequence } = {
	Blue = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(96, 240, 255)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(16, 168, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(0, 92, 224)),
	}),
	DarkBlue = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(68, 134, 214)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(30, 78, 152)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(14, 42, 98)),
	}),
	Green = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(108, 255, 84)),
		ColorSequenceKeypoint.new(0.48, Color3.fromRGB(10, 218, 52)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(0, 146, 32)),
	}),
	Gold = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 238, 82)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 178, 0)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(224, 108, 0)),
	}),
	Purple = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(224, 128, 255)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(162, 56, 246)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(98, 20, 192)),
	}),
	Red = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 96, 104)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(238, 28, 46)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(164, 8, 26)),
	}),
	Pink = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 148, 216)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(238, 58, 162)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(168, 18, 108)),
	}),
	Grey = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(166, 184, 212)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(102, 118, 148)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(64, 76, 104)),
	}),
}

local function applySeq(obj: GuiObject, seq: ColorSequence, rotation: number?)
	local g = obj:FindFirstChild("Tint") :: UIGradient?
	if not g then
		g = Instance.new("UIGradient")
		g.Name = "Tint"
		g.Parent = obj
	end
	local grad = g :: UIGradient
	grad.Color = seq
	grad.Rotation = rotation or 90
	return grad
end

local function tintSeq(c: Color3): ColorSequence
	local h, s, v = c:ToHSV()
	local top = Color3.fromHSV(h, math.clamp(s * 0.78, 0, 1), math.min(1, v * 1.25 + 0.15))
	local mid = Color3.fromHSV(h, math.clamp(s * 1.08, 0, 1), math.min(1, v * 1.05))
	local bot = Color3.fromHSV(h, math.clamp(s * 1.18, 0, 1), math.max(0.22, v * 0.68))
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, top),
		ColorSequenceKeypoint.new(0.48, mid),
		ColorSequenceKeypoint.new(1, bot),
	})
end

UITheme.ICE_FRAME_SEQ = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(120, 244, 255)),
	ColorSequenceKeypoint.new(0.45, Color3.fromRGB(48, 186, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(18, 126, 255)),
})

UITheme.CARD_SEQ = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(116, 232, 255)),
	ColorSequenceKeypoint.new(0.52, Color3.fromRGB(42, 160, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(14, 96, 220)),
})

UITheme.NAV_SEQ = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(108, 236, 255)),
	ColorSequenceKeypoint.new(0.48, Color3.fromRGB(24, 158, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(6, 94, 228)),
})

UITheme.GRADS = {
	Blue = { Color3.fromRGB(84, 236, 255), Color3.fromRGB(0, 96, 232) },
	Sky = { Color3.fromRGB(108, 240, 255), Color3.fromRGB(18, 138, 248) },
	Purple = { Color3.fromRGB(218, 124, 255), Color3.fromRGB(106, 24, 204) },
	Green = { Color3.fromRGB(98, 255, 84), Color3.fromRGB(0, 152, 34) },
	Gold = { Color3.fromRGB(255, 236, 78), Color3.fromRGB(232, 114, 0) },
	Red = { Color3.fromRGB(255, 92, 102), Color3.fromRGB(178, 12, 30) },
	Pink = { Color3.fromRGB(255, 146, 214), Color3.fromRGB(184, 24, 118) },
	Grey = { Color3.fromRGB(164, 182, 210), Color3.fromRGB(68, 80, 110) },
	Card = { Color3.fromRGB(116, 232, 255), Color3.fromRGB(14, 96, 220) },
	Ice = { Color3.fromRGB(74, 148, 224), Color3.fromRGB(16, 48, 110) },
	Pill = { Color3.fromRGB(96, 234, 255), Color3.fromRGB(8, 104, 232) },
}

UITheme.ICONS = {
	Coin = "rbxassetid://89421851065700",
	Gem = "rbxassetid://137288433026927",
	Bag = "rbxassetid://95625863435577",
	Shop = "rbxassetid://99931119341452",
	Sell = "rbxassetid://140314968347339",
	Zones = "rbxassetid://131750873554955",
	Sanctuary = "rbxassetid://121299023521694",
	Plot = "rbxassetid://121299023521694",
	HairDryer = "rbxassetid://76547236732654",
	PortableHeater = "rbxassetid://80160895381273",
	HeatGun = "rbxassetid://139293608747293",
	ThermalBlower = "rbxassetid://107465827499741",
	HeatBlaster = "rbxassetid://104243528124710",
	IndustrialMelter = "rbxassetid://95142576526492",
	Dna = IMG.Dna,
	Kettlebell = IMG.Kettlebell,
	Income = IMG.Income,
	Padlock = IMG.Padlock,
}

function UITheme.rarityColor(rarity: string): Color3
	local base = Palette.Rarity[rarity] or Color3.fromRGB(150, 160, 190)
	local h, s, v = base:ToHSV()
	return Color3.fromHSV(h, math.min(1, s * 1.25), math.min(1, v * 1.08))
end

function UITheme.rarityGrad(rarity: string): { Color3 }
	local base = UITheme.rarityColor(rarity)
	return { base, base }
end

-- Still used for small chips and fills; the big pieces are images now.
function UITheme.gradient(obj: GuiObject, key: any, rotation: number?): UIGradient
	local colors = if type(key) == "table" then key else UITheme.GRADS[key]
	local g = obj:FindFirstChild("Fill") :: UIGradient?
	if not g then
		g = Instance.new("UIGradient")
		g.Name = "Fill"
		g.Parent = obj
	end
	local grad = g :: UIGradient
	grad.Color = ColorSequence.new(colors[1], colors[2])
	grad.Rotation = rotation or 90
	obj.BackgroundColor3 = UITheme.WHITE
	return grad
end

function UITheme.stroke(obj: GuiObject, thickness: number?, color: Color3?): UIStroke
	local s = Instance.new("UIStroke")
	s.Name = "Edge"
	s.Color = color or UITheme.NAVY
	s.Thickness = thickness or 3
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = obj
	return s
end

-- Chunky white lettering with a dark blue outline.
function UITheme.label(parent: Instance, name: string, content: string, size: number, color: Color3?, outline: number?): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Font = UITheme.FONT
	l.Text = content
	l.TextSize = size
	l.TextColor3 = color or UITheme.WHITE
	l.TextXAlignment = Enum.TextXAlignment.Center
	l.TextYAlignment = Enum.TextYAlignment.Center
	l.Parent = parent
	if outline ~= 0 then
		local s = Instance.new("UIStroke")
		s.Color = UITheme.NAVY
		s.Thickness = outline or math.max(1.5, size / 10)
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		s.LineJoinMode = Enum.LineJoinMode.Round
		s.Parent = l
	end
	return l
end

function UITheme.icon(parent: Instance, name: string, image: string, size: UDim2, position: UDim2?): ImageLabel
	local i = Instance.new("ImageLabel")
	i.Name = name
	i.BackgroundTransparency = 1
	i.Image = image
	i.ScaleType = Enum.ScaleType.Fit
	i.Size = size
	i.Position = position or UDim2.new()
	i.Parent = parent
	return i
end

-- A nine-slice image. `px` is how many screen pixels the image's own height
-- should map to, so the facets keep their proportions at any size.
function UITheme.slice(parent: Instance, name: string, kind: string, px: number?, image: string?): ImageLabel
	local spec = SLICE[kind]
	local i = Instance.new("ImageLabel")
	i.Name = name
	i.BackgroundTransparency = 1
	i.Image = image or (IMG :: any)[kind]
	i.ScaleType = Enum.ScaleType.Slice
	i.SliceCenter = spec[1]
	i.SliceScale = if px then px / spec[2] else 1
	i.Size = UDim2.fromScale(1, 1)
	i.Parent = parent
	return i
end

-- Kept so older callers still work; the gloss is painted into the images now.
function UITheme.shine(obj: GuiObject, radius: number?)
	local _ = radius
	return obj
end

-- Hover grows, press squashes, release springs back. Touch gets the press too.
function UITheme.bounce(button: GuiButton)
	local scale = button:FindFirstChild("Bounce") :: UIScale?
	if not scale then
		scale = Instance.new("UIScale")
		scale.Name = "Bounce"
		scale.Parent = button
	end
	local s = scale :: UIScale
	local hovering = false
	local function to(v: number, t: number)
		TweenService:Create(s, TweenInfo.new(t, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = v }):Play()
	end
	button.MouseEnter:Connect(function() hovering = true to(1.06, 0.16) end)
	button.MouseLeave:Connect(function() hovering = false to(1, 0.16) end)
	button.MouseButton1Down:Connect(function() to(0.92, 0.08) end)
	button.MouseButton1Up:Connect(function() to(if hovering then 1.06 else 1, 0.22) end)
	button.SelectionGained:Connect(function() to(1.06, 0.16) end)
	button.SelectionLost:Connect(function() to(1, 0.16) end)
end

-- A main navigation button: bevelled ice frame, big icon standing over its
-- left end, the name in chunky outlined capitals. Hover brightens, press
-- squashes (UITheme.bounce), selected lights a cyan halo. Returns the button
-- and a setter for the selected state.
function UITheme.navButton(parent: Instance, id: string, label: string, iconId: string, w: number, h: number): (TextButton, (boolean) -> ())
	local b = Instance.new("TextButton")
	b.Name = id .. "Button"
	b.Text = ""
	b.AutoButtonColor = false
	b.BackgroundTransparency = 1
	b.Size = UDim2.fromOffset(w, h)
	b.Parent = parent
	UITheme.bounce(b)

	local k = h / 124
	local glow = Instance.new("ImageLabel")
	glow.Name = "Glow"
	glow.BackgroundTransparency = 1
	glow.Image = IMG.NavGlow
	glow.ScaleType = Enum.ScaleType.Slice
	glow.SliceCenter = Rect.new(50, 50, 378, 102)
	glow.SliceScale = k
	glow.Position = UDim2.fromOffset(-14 * k, -14 * k)
	glow.Size = UDim2.new(1, 28 * k, 1, 28 * k)
	glow.ImageTransparency = 1
	glow.ZIndex = 1
	glow.Parent = b

	local frame = Instance.new("ImageLabel")
	frame.Name = "Frame"
	frame.BackgroundTransparency = 1
	frame.Image = IMG.NavFrame
	frame.ScaleType = Enum.ScaleType.Slice
	frame.SliceCenter = Rect.new(36, 36, 364, 88)
	frame.SliceScale = k
	frame.Size = UDim2.fromScale(1, 1)
	frame.ZIndex = 2
	frame.Parent = b
	applySeq(frame, UITheme.NAV_SEQ, 90)

	local art = UITheme.icon(b, "Icon", iconId, UDim2.fromOffset(h * 1.14, h * 1.14), UDim2.fromOffset(h * 0.02, -h * 0.14))
	art.ZIndex = 4

	local size = if #label > 7 then h * 0.34 else h * 0.44
	local text = UITheme.label(b, "Label", label, size, UITheme.WHITE, math.max(3, size / 8))
	text.Position = UDim2.fromOffset(h * 1.06, 0)
	text.Size = UDim2.new(1, -h * 1.06 - 10, 1, -2)
	text.TextXAlignment = Enum.TextXAlignment.Center
	text.ZIndex = 5

	local selected = false
	local hovering = false
	local function paint()
		frame.ImageColor3 = if selected then Color3.fromRGB(255, 255, 255)
			elseif hovering then Color3.fromRGB(245, 252, 255)
			else Color3.fromRGB(232, 244, 255)
		glow.ImageColor3 = Color3.fromRGB(80, 236, 255)
		TweenService:Create(glow, TweenInfo.new(0.18), { ImageTransparency = if selected then 0 elseif hovering then 0.5 else 1 }):Play()
	end
	b.MouseEnter:Connect(function() hovering = true paint() end)
	b.MouseLeave:Connect(function() hovering = false paint() end)
	paint()
	return b, function(on: boolean)
		selected = on
		paint()
	end
end

-- A full-screen frost flash that covers a teleport: cover() frosts the
-- screen over, reveal() thaws it. Kept short so travel never feels slow.
local frostGui: ScreenGui? = nil
local frostPane: Frame? = nil
local function frost(): Frame
	if frostPane and frostPane.Parent then
		return frostPane
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "FrostTransition"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.Parent = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
	local pane = Instance.new("Frame")
	pane.Name = "Frost"
	pane.Size = UDim2.fromScale(1, 1)
	pane.BackgroundColor3 = UITheme.WHITE
	pane.BackgroundTransparency = 1
	pane.BorderSizePixel = 0
	pane.Parent = gui
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(150, 220, 255)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(235, 248, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(170, 200, 255)),
	})
	g.Rotation = 35
	g.Parent = pane
	frostGui = gui
	frostPane = pane
	return pane
end
function UITheme.frostCover(): number
	local pane = frost()
	local t = 0.18
	TweenService:Create(pane, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0.05 }):Play()
	return t
end
function UITheme.frostReveal()
	local pane = frost()
	TweenService:Create(pane, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { BackgroundTransparency = 1 }):Play()
end

-- A gem plate (not pressable): headers, chips, rarity tags.
function UITheme.gem(parent: Instance, name: string, color: string, height: number, tint: Color3?): ImageLabel
	local g = UITheme.slice(parent, name, "Gem", height, IMG.Gem.White)
	g.ImageColor3 = UITheme.WHITE
	if tint then
		applySeq(g, tintSeq(tint), 90)
	else
		local key = GEM_FOR[color] or color
		applySeq(g, GEM_SEQ[key] or GEM_SEQ.Blue, 90)
	end
	return g
end

local function heightOf(size: UDim2?, fallback: number): number
	return if size and size.Y.Offset > 0 then size.Y.Offset else fallback
end

-- The gem button: bevelled facets, highlight sparkle, outlined text.
-- Returns the button and its text label.
function UITheme.glossy(parent: Instance, name: string, content: string, grad: string, size: UDim2?, textSize: number?): (TextButton, TextLabel)
	local b = Instance.new("TextButton")
	b.Name = name
	b.Text = ""
	b.AutoButtonColor = false
	b.BackgroundTransparency = 1
	b.BorderSizePixel = 0
	b.Size = size or UDim2.fromOffset(140, 44)
	b.Parent = parent
	local face = UITheme.gem(b, "Gem", grad, heightOf(size, 44))
	face.ZIndex = b.ZIndex
	local l = UITheme.label(b, "Label", content, textSize or 20)
	l.Size = UDim2.new(1, -8, 1, -2)
	l.Position = UDim2.fromOffset(4, 0)
	l.ZIndex = b.ZIndex + 1
	UITheme.bounce(b)
	return b, l
end

-- Recolour a gem button and say whether it can be pressed.
function UITheme.setGlossy(b: GuiButton, grad: string, enabled: boolean?)
	local face = b:FindFirstChild("Gem") :: ImageLabel?
	if face then
		face.Image = IMG.Gem.White
		face.ImageColor3 = UITheme.WHITE
		local key = GEM_FOR[grad] or grad
		applySeq(face, GEM_SEQ[key] or GEM_SEQ.Blue, 90)
	end
	b.Active = enabled ~= false
	b.Interactable = enabled ~= false
end

-- A price button: coin, then the amount.
function UITheme.priceButton(parent: Instance, name: string, amount: string, size: UDim2?, textSize: number?): (TextButton, TextLabel)
	local b, l = UITheme.glossy(parent, name, amount, "Gold", size, textSize)
	local h = heightOf(size, 44)
	local coin = UITheme.icon(b, "Coin", UITheme.ICONS.Coin, UDim2.fromOffset(h * 0.74, h * 0.74), UDim2.new(0, h * 0.28, 0.13, 0))
	coin.ZIndex = b.ZIndex + 1
	l.Position = UDim2.new(0, h * 0.6, 0, 0)
	l.Size = UDim2.new(1, -h * 0.8, 1, -2)
	return b, l
end

-- Keep a frame at a sensible size on any screen.
function UITheme.fit(gui: ScreenGui, target: GuiObject, refW: number, refH: number, minScale: number?, maxScale: number?): UIScale
	local s = Instance.new("UIScale")
	s.Name = "Fit"
	s.Parent = target
	local function apply()
		local size = gui.AbsoluteSize
		if size.X < 2 then
			return
		end
		s.Scale = math.clamp(math.min(size.X / refW, size.Y / refH), minScale or 0.5, maxScale or 1.3)
	end
	apply()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(apply)
	return s
end

-- Snow along a top edge: the strip tiles, so it is seamless at any width.
function UITheme.snowCap(parent: Instance, name: string, height: number): ImageLabel
	local s = Instance.new("ImageLabel")
	s.Name = name
	s.BackgroundTransparency = 1
	s.Image = IMG.Snow
	s.ScaleType = Enum.ScaleType.Tile
	s.TileSize = UDim2.fromOffset(math.floor(height * 128 / 60), height)
	s.Size = UDim2.new(1, 0, 0, height)
	s.Parent = parent
	return s
end

-- A titled window: faceted ice frame, snow and icicles on the top edge,
-- crystal clusters in the bottom corners, the title on an ice plaque crowned
-- with crystals, and a red gem close button. Returns holder, body, close.
function UITheme.glossWindow(gui: ScreenGui, name: string, title: string, width: number, height: number, badge: string?): (Frame, Frame, TextButton)
	local holder = Instance.new("Frame")
	holder.Name = name
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromOffset(width, height)
	holder.BackgroundTransparency = 1
	holder.Parent = gui
	-- Centred on the screen (AnchorPoint 0.5, Position 0.5), and scaled so
	-- that, centred, it keeps clear of the HUD: never over the nav column,
	-- and never over the currency pills either (it clears them sideways or
	-- from below, whichever leaves it bigger). The frame's crystals and the
	-- title plaque stick out past the window, so they are counted in.
	local fitScale = Instance.new("UIScale")
	fitScale.Name = "Fit"
	fitScale.Parent = holder
	-- How far the plaque, close button and frame glow reach past the frame.
	local OUT_X, OUT_TOP, OUT_BOTTOM = 18, 44, 12
	-- Desktop target: fill the space beside the left HUD cleanly without overlapping it.
	local TARGET_W, TARGET_H = 0.78, 0.86
	local function place()
		local size = gui.AbsoluteSize
		if size.X < 2 then
			return
		end
		local L = UITheme.HUD
		local hs = UITheme.hudScale(size)
		local fullW = width + OUT_X * 2
		local fullH = height + OUT_TOP + OUT_BOTTOM
		local M = 14
		-- The usable area is everything right of the nav column (which sits
		-- under the currency pills), so the window never covers either.
		local usableLeft = L.x + math.max(L.navRight, L.pillRight) * hs + M
		local usableW = size.X - usableLeft - M
		local usableH = size.Y - M * 2
		local cap = math.min(size.X * TARGET_W / fullW, size.Y * TARGET_H / fullH)
		local inUsable = math.min(usableW / fullW, usableH / fullH, cap)
		-- Only cover the HUD on genuinely narrow screens (phones); on desktop
		-- and Studio viewports, keep the HUD column cleanly visible beside it.
		local whole = math.min((size.X - M * 2) / fullW, usableH / fullH)
		local centreX: number
		local scale: number
		if inUsable < 0.42 and whole > inUsable * 1.25 then
			scale = whole
			centreX = size.X / 2
		else
			scale = inUsable
			centreX = usableLeft + usableW / 2
		end
		scale = math.clamp(scale, 0.35, 2.2)
		fitScale.Scale = scale
		-- Centre of the window's full footprint, not just its frame.
		holder.Position = UDim2.new(0, centreX, 0.5, (OUT_TOP - OUT_BOTTOM) / 2 * scale)
	end
	place()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)

	local shell = Instance.new("Frame")
	shell.Name = "Shell"
	shell.Size = UDim2.fromScale(1, 1)
	shell.BackgroundTransparency = 1
	shell.Parent = holder
	local pop = Instance.new("UIScale")
	pop.Name = "Pop"
	pop.Parent = shell

	-- The frame image carries an 8 px glow outside the window edge.
	local frameScale = 0.8
	local glowPad = 8 * frameScale
	local frameImage = UITheme.slice(shell, "Frame", "Window", 320 * frameScale)
	frameImage.Position = UDim2.fromOffset(-glowPad, -glowPad)
	frameImage.Size = UDim2.new(1, glowPad * 2, 1, glowPad * 2)
	frameImage.ZIndex = 1
	applySeq(frameImage, UITheme.ICE_FRAME_SEQ, 90)

	-- No snow, icicles or crystal clusters on the frame (v112): the ice reads
	-- from the faceted glass itself. The title sits on a hexagonal ice plaque
	-- over the top edge.
	local plaque = UITheme.slice(shell, "Plaque", "Plaque", 96, IMG.Plaque)
	plaque.AnchorPoint = Vector2.new(0.5, 0)
	plaque.Position = UDim2.new(0.5, 0, 0, -44)
	plaque.Size = UDim2.fromOffset(math.max(264, #title * 44 + 148), 96)
	plaque.ZIndex = 5
	applySeq(plaque, UITheme.ICE_FRAME_SEQ, 90)
	local titleLabel = UITheme.label(plaque, "Title", title, 60, UITheme.WHITE, 4.8)
	titleLabel.Size = UDim2.new(1, 0, 1, -6)
	titleLabel.ZIndex = 6
	-- The header strip stays for older code that looks it up by name.
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.BackgroundTransparency = 1
	header.Size = UDim2.new(1, 0, 0, 62)
	header.ZIndex = 8
	header.Parent = shell

	if badge then
		local b = UITheme.icon(shell, "Badge", badge, UDim2.fromOffset(96, 96), UDim2.fromOffset(-20, -40))
		b.ZIndex = 8
	end

	local close = Instance.new("ImageButton")
	close.Name = "Close"
	close.BackgroundTransparency = 1
	close.Image = IMG.Close
	close.ImageColor3 = Color3.fromRGB(255, 86, 98)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, 14, 0, -16)
	close.Size = UDim2.fromOffset(66, 66)
	close.ZIndex = 9
	close.Parent = header
	local x = UITheme.label(close, "X", "X", 34, UITheme.WHITE, 3.5)
	x.Size = UDim2.fromScale(1, 1)
	x.ZIndex = 10
	UITheme.bounce(close)

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(26, 62)
	body.Size = UDim2.new(1, -52, 1, -84)
	body.ZIndex = 2
	body.Parent = shell

	return holder, body, close :: any
end

-- The dark faceted inset the content sits in.
function UITheme.well(parent: Instance, name: string): ImageLabel
	local w = UITheme.slice(parent, name, "Well", 110)
	return w
end

-- A lighter faceted panel (detail pane, summary).
function UITheme.panel9(parent: Instance, name: string, px: number?): ImageLabel
	return UITheme.slice(parent, name, "Panel", px or 150)
end

-- A frosted card, with an optional gold selection glow.
function UITheme.frost(parent: Instance, name: string, px: number?, selected: boolean?): ImageLabel
	local c = UITheme.slice(parent, name, "Card", px or 150)
	applySeq(c, UITheme.CARD_SEQ, 90)
	if selected then
		local s = (px or 150) / 184
		local pad = 10 * s * 1.15
		-- On the card itself, so a grid or list never gives the glow a cell.
		local glow = UITheme.slice(c, "Glow", "CardGlow", (px or 150) * 204 / 184, IMG.CardGlow)
		glow.ImageColor3 = Color3.fromRGB(255, 212, 48)
		glow.Position = UDim2.fromOffset(-pad, -pad)
		glow.Size = UDim2.new(1, pad * 2, 1, pad * 2)
		glow.ZIndex = c.ZIndex + 4
	end
	return c
end

-- Pop a window in from small.
function UITheme.popIn(holder: GuiObject)
	local shell = holder:FindFirstChild("Shell")
	local s = shell and shell:FindFirstChild("Pop") :: UIScale?
	if not s then
		return
	end
	s.Scale = 0.85
	TweenService:Create(s, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

return UITheme
