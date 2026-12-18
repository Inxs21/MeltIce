--!strict
-- PetCard
-- The animal card the Bag and the Sell window share: a rarity header in the
-- rarity's colour, the animal itself on an ice tile, its name and what it earns.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimalBuilder = require(Shared.Util.AnimalBuilder)
local AnimalConfig = require(Shared.Config.AnimalConfig)
local Format = require(Shared.Util.Format)
local Types = require(Shared.Types)

local UITheme = require(script.Parent.UITheme)

local PetCard = {}

function PetCard.speciesName(record: Types.AnimalRecord): string
	local species = AnimalConfig.get(record.species)
	return if species then species.name else record.species
end

-- Which way a built model faces, as a yaw in radians from +Z.
--
-- Not assumed: it is read off the model itself, from the body's centre to its
-- eyes, so a species built facing some other way still turns to the camera.
-- FACING_OVERRIDE is for a species whose eyes do not mark its front.
PetCard.FACING_OVERRIDE = {} :: { [string]: number }

local function facingYaw(model: Model, speciesId: string): number
	local override = PetCard.FACING_OVERRIDE[speciesId]
	if override then
		return override
	end
	local body = model.PrimaryPart
	local sum, n = Vector3.zero, 0
	for _, part in ipairs(model:GetChildren()) do
		if part:IsA("BasePart") and part.Name == "Eye" then
			sum += part.Position
			n += 1
		end
	end
	if not body or n == 0 then
		return 0
	end
	local dir = (sum / n) - body.Position
	dir = Vector3.new(dir.X, 0, dir.Z)
	if dir.Magnitude < 1e-3 then
		return 0
	end
	return math.atan2(dir.X, dir.Z)
end

-- How long one full turn of the Bag preview takes, in seconds.
PetCard.SPIN_SECONDS = 9

-- The animal in a viewport, centred and facing the camera. With spin = true
-- it turns a full circle on the spot, over and over, at a steady speed; the
-- returned function stops it. The camera stays put, framed so the animal's
-- widest turn still fits, whatever its size.
function PetCard.preview(parent: Instance, record: Types.AnimalRecord, spin: boolean?): (ViewportFrame, () -> ())
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "Preview"
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(196, 204, 230)
	viewport.LightColor = Color3.fromRGB(255, 250, 244)
	viewport.LightDirection = Vector3.new(-0.4, -1, -0.6)
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.Parent = parent

	local camera = Instance.new("Camera")
	camera.FieldOfView = 32
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	local model = AnimalBuilder.build({ species = record.species, mutation = record.mutation, scale = 1 })
	if not model then
		return viewport, function() end
	end

	-- Stand it at the origin, feet on y = 0, turned to face -Z (the camera).
	local yaw = facingYaw(model, record.species)
	local box, size = model:GetBoundingBox()
	local base = CFrame.new(0, 0, 0)
	local offset = box:ToObjectSpace(model:GetPivot())
	local centred = CFrame.new(0, size.Y / 2, 0) * offset
	model:PivotTo(centred)
	model.Parent = viewport

	-- Turning about the vertical axis through the middle of its footprint.
	local spinCentre = Vector3.new(0, size.Y / 2, 0)
	local function pose(angle: number)
		-- yaw turns the model's own front onto +Z; pi turns +Z to face the camera at -Z.
		local turn = CFrame.Angles(0, math.pi - yaw + angle, 0)
		model:PivotTo(CFrame.new(spinCentre) * turn * CFrame.new(-spinCentre) * centred)
	end
	local _ = base

	-- Frame the whole turn: the footprint's diagonal is the widest it gets.
	local radius = math.sqrt(size.X * size.X + size.Z * size.Z) / 2
	local halfHeight = size.Y / 2
	local fov = math.rad(camera.FieldOfView)
	local aspect = 1
	local absolute = viewport.AbsoluteSize
	if absolute.X > 1 and absolute.Y > 1 then
		aspect = absolute.X / absolute.Y
	end
	local hFov = 2 * math.atan(math.tan(fov / 2) * math.min(aspect, 1))
	local fitH = (radius * 1.08) / math.tan(hFov / 2) + radius
	local fitV = (halfHeight * 1.12) / math.tan(fov / 2) + radius
	local distance = math.max(fitH, fitV, 3)
	local lift = distance * 0.18
	camera.CFrame = CFrame.lookAt(spinCentre + Vector3.new(0, lift, -distance), spinCentre + Vector3.new(0, -halfHeight * 0.08, 0))

	-- Still cards get a three-quarter view of the face; the spinning preview
	-- starts square on and turns from there.
	pose(if spin then 0 else math.rad(-35))
	if not spin then
		return viewport, function() end
	end
	local angle = 0
	local speed = (2 * math.pi) / PetCard.SPIN_SECONDS
	local conn = RunService.RenderStepped:Connect(function(dt)
		angle = (angle + dt * speed) % (2 * math.pi)
		pose(angle)
	end)
	return viewport, function() conn:Disconnect() end
end

-- A badge in the card corner: what stops it being sold or moved.
local function chip(card: Instance, text: string, color: Color3, index: number)
	local c = UITheme.gem(card, "Chip", "White", 22, color)
	c.AnchorPoint = Vector2.new(1, 0)
	c.Position = UDim2.new(1, -2, 0, 34 + (index - 1) * 22)
	c.Size = UDim2.fromOffset(66, 22)
	c.ZIndex = 8
	local l = UITheme.label(c, "Label", text, 11, UITheme.WHITE, 1.6)
	l.Size = UDim2.fromScale(1, 1)
	l.ZIndex = 9
end

export type CardOptions = {
	placed: boolean?,
	carried: boolean?,
	selected: boolean?,
	dim: boolean?,
	compact: boolean?,
}

-- A frosted card button, sized by its parent's grid layout.
function PetCard.card(parent: Instance, record: Types.AnimalRecord, order: number, opts: CardOptions?): TextButton
	local o: CardOptions = opts or {}
	local card = Instance.new("TextButton")
	card.Name = record.uid
	card.LayoutOrder = order
	card.Text = ""
	card.AutoButtonColor = false
	card.BackgroundTransparency = 1
	card.BorderSizePixel = 0
	card.Parent = parent
	UITheme.bounce(card)

	local frost = UITheme.frost(card, "Frost", 150, o.selected)
	frost.ZIndex = 1

	-- Rarity: a gem tag in the rarity's colour, with the word on it.
	local tag = UITheme.gem(card, "Rarity", "White", 28, UITheme.rarityColor(record.rarity))
	tag.Position = UDim2.fromOffset(4, 4)
	tag.Size = UDim2.new(1, -8, 0, 28)
	tag.ZIndex = 3
	local rl = UITheme.label(tag, "Label", record.rarity:upper(), 16, UITheme.WHITE, 2)
	rl.Size = UDim2.new(1, 0, 1, -1)
	rl.ZIndex = 4

	local tile = Instance.new("Frame")
	tile.Name = "Tile"
	tile.BackgroundTransparency = 1
	tile.Position = UDim2.fromOffset(8, 34)
	tile.Size = UDim2.new(1, -16, 1, if o.compact then -40 else -78)
	tile.ZIndex = 2
	tile.Parent = card
	PetCard.preview(tile, record, false)

	if not o.compact then
		local name = UITheme.label(card, "Species", PetCard.speciesName(record), 19, UITheme.WHITE, 2.2)
		name.AnchorPoint = Vector2.new(0.5, 1)
		name.Position = UDim2.new(0.5, 0, 1, -27)
		name.Size = UDim2.new(1, -10, 0, 23)
		name.TextTruncate = Enum.TextTruncate.AtEnd
		-- Long names shrink to fit rather than lose their ending.
		name.TextScaled = true
		local cap = Instance.new("UITextSizeConstraint")
		cap.MaxTextSize = 19
		cap.MinTextSize = 12
		cap.Parent = name
		name.ZIndex = 3
		local inc = UITheme.label(card, "Income", `+{Format.rate(record.income or 0)}/s`, 17, UITheme.INCOME, 2)
		inc.AnchorPoint = Vector2.new(0.5, 1)
		inc.Position = UDim2.new(0.5, 0, 1, -7)
		inc.Size = UDim2.new(1, -10, 0, 20)
		inc.ZIndex = 3
	end

	local n = 0
	if record.unstable then n += 1 chip(card, "FROZEN", Color3.fromRGB(90, 190, 255), n) end
	if o.placed then n += 1 chip(card, "IN SANCTUARY", Color3.fromRGB(60, 210, 130), n) end
	if o.carried then n += 1 chip(card, "HELD", Color3.fromRGB(255, 176, 40), n) end
	if record.locked then n += 1 chip(card, "LOCKED", Color3.fromRGB(160, 110, 255), n) end

	if o.dim then
		local shade = Instance.new("ImageLabel")
		shade.Name = "Dim"
		shade.BackgroundTransparency = 1
		shade.Image = UITheme.IMG.Card
		shade.ScaleType = Enum.ScaleType.Slice
		shade.SliceCenter = UITheme.SLICE.Card[1]
		shade.SliceScale = 150 / 184
		shade.ImageColor3 = UITheme.NAVY
		shade.ImageTransparency = 0.4
		shade.Size = UDim2.fromScale(1, 1)
		shade.ZIndex = 6
		shade.Parent = card
	end
	return card
end

return PetCard
