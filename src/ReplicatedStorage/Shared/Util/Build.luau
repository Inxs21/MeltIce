--!strict
-- Build
-- The brush. Every piece of world geometry in this game is a plain box placed
-- and painted through these functions, from numbers written in a recipe. No
-- imported meshes, no generated textures, no gradients, no painted shadows:
-- depth comes from stroke boxes a step lighter or darker than the surface.

local Palette = require(script.Parent.Parent.Config.Palette)
local GridConfig = require(script.Parent.Parent.Config.GridConfig)

local Build = {}

export type BoxSpec = {
	size: Vector3,
	cf: CFrame,
	family: string,
	shade: number?,           -- ladder steps from the family base
	name: string?,
	parent: Instance?,
	collide: boolean?,
	transparency: number?,
	jitterKey: number?,       -- deterministic per-piece shade wobble
}

-- One box. Anchored, matte, and massless so a hundred of them cost nothing.
function Build.box(spec: BoxSpec): Part
	local part = Instance.new("Part")
	part.Name = spec.name or "Box"
	part.Size = spec.size
	part.CFrame = spec.cf
	part.Anchored = true
	part.CanCollide = if spec.collide == nil then true else spec.collide
	part.CanTouch = false
	part.CanQuery = true
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Palette.material(spec.family)
	part.Reflectance = 0

	if spec.jitterKey then
		part.Color = Palette.jitter(spec.family, spec.jitterKey, 0.8)
	else
		part.Color = Palette.shade(spec.family, spec.shade or 0)
	end

	if spec.transparency then
		part.Transparency = spec.transparency
	end

	part.Parent = spec.parent
	return part
end

-- A box placed by its centre, in studs, with no rotation. The common case.
function Build.at(parent: Instance, family: string, position: Vector3, size: Vector3, shade: number?, name: string?): Part
	return Build.box({
		parent = parent, family = family, size = size,
		cf = CFrame.new(position), shade = shade, name = name,
	})
end

-- A box sitting on the ground: you give the top-left footprint and a height.
function Build.slab(parent: Instance, family: string, center: Vector3, footprint: Vector2, height: number, shade: number?, name: string?): Part
	return Build.at(
		parent, family,
		Vector3.new(center.X, center.Y + height / 2, center.Z),
		Vector3.new(footprint.X, height, footprint.Y),
		shade, name
	)
end

-- A rotated box, for roofs, ramps and bridges.
function Build.angled(parent: Instance, family: string, cf: CFrame, size: Vector3, shade: number?, name: string?): Part
	return Build.box({ parent = parent, family = family, size = size, cf = cf, shade = shade, name = name })
end

-- A stroke: a thin box laid on a face, one ladder step from the surface under it.
-- This is the only shading tool. There are no painted shadows.
function Build.stroke(parent: Instance, family: string, center: Vector3, size: Vector3, steps: number, name: string?): Part
	local part = Build.at(parent, family, center, size, steps, name or "Stroke")
	part.CanCollide = false
	part.CanQuery = false
	return part
end

-- A ring of boxes, used for plaza kerbs, fences and arena walls.
function Build.ring(parent: Instance, family: string, center: Vector3, radius: number, count: number, size: Vector3, shade: number?, name: string?)
	for i = 0, count - 1 do
		local angle = (i / count) * math.pi * 2
		local position = center + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		local cf = CFrame.new(position) * CFrame.Angles(0, -angle, 0)
		Build.box({
			parent = parent, family = family, size = size, cf = cf,
			shade = shade, name = `{name or "RingPiece"}_{i + 1}`,
		})
	end
end

-- A pine tree: three stacked boxes and a trunk. Built, never imported.
function Build.pine(parent: Instance, base: Vector3, scale: number, key: number): Model
	local model = Instance.new("Model")
	model.Name = "Pine"

	local trunkHeight = 3 * scale
	Build.at(model, "WoodDark", base + Vector3.new(0, trunkHeight / 2, 0),
		Vector3.new(1.2 * scale, trunkHeight, 1.2 * scale), 0, "Trunk")

	local tiers = 3
	local y = base.Y + trunkHeight
	for tier = 1, tiers do
		local width = (6.5 - tier * 1.6) * scale
		local height = 3.2 * scale
		local family = if tier == tiers then "Pine" else "PineDark"
		Build.box({
			parent = model, family = family,
			size = Vector3.new(width, height, width),
			cf = CFrame.new(base.X, y + height / 2, base.Z),
			jitterKey = key + tier, name = `Tier{tier}`,
		})
		-- Snow cap stroke, one step lighter than snow, on top of each tier.
		Build.stroke(model, "Snow",
			Vector3.new(base.X, y + height - 0.1, base.Z),
			Vector3.new(width * 0.92, 0.5, width * 0.92), 1, `Cap{tier}`)
		y += height * 0.72
	end

	model.Parent = parent
	return model
end

-- A snow-capped rock, the other filler prop.
function Build.rock(parent: Instance, base: Vector3, scale: number, key: number): Model
	local model = Instance.new("Model")
	model.Name = "Rock"
	local h = 2.4 * scale
	local w = 3.6 * scale
	Build.box({
		parent = model, family = "Stone", size = Vector3.new(w, h, w * 0.86),
		cf = CFrame.new(base + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, key % 3, 0),
		jitterKey = key, name = "Mass",
	})
	Build.stroke(model, "Snow", base + Vector3.new(0, h - 0.2, 0),
		Vector3.new(w * 0.9, 0.6, w * 0.78), 0, "Cap")
	model.Parent = parent
	return model
end

-- A readable wooden sign, the way the concept art labels each zone.
function Build.sign(parent: Instance, position: Vector3, facing: number, text: string, scale: number?): Model
	local s = scale or 1
	local model = Instance.new("Model")
	model.Name = `Sign_{text}`

	local postHeight = 6 * s
	local postSpread = math.max(3.4, #text * 0.24) * s
	for _, side in ipairs({ -1, 1 }) do
		Build.box({
			parent = model, family = "WoodDark",
			size = Vector3.new(0.8 * s, postHeight, 0.8 * s),
			cf = CFrame.new(position + Vector3.new(0, postHeight / 2, 0))
				* CFrame.Angles(0, facing, 0)
				* CFrame.new(side * postSpread, 0, 0),
			name = "Post",
		})
	end

	local boardCf = CFrame.new(position + Vector3.new(0, postHeight * 0.82, 0)) * CFrame.Angles(0, facing, 0)
	-- The board grows with the label, so "Frost Token Shop" is not clipped the
	-- way a fixed width clips it.
	local boardWidth = math.max(9, #text * 0.62) * s
	local board = Build.box({
		parent = model, family = "Wood",
		size = Vector3.new(boardWidth, 3 * s, 0.6 * s),
		cf = boardCf, name = "Board",
	})
	Build.box({
		parent = model, family = "WoodDark",
		size = Vector3.new(boardWidth + 0.6 * s, 0.5 * s, 0.7 * s),
		cf = boardCf * CFrame.new(0, 1.5 * s, 0), name = "BoardTop",
	})

	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 50
		gui.AlwaysOnTop = false
		gui.Parent = board

		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.FredokaOne
		label.Text = text
		label.TextScaled = true
		label.TextWrapped = false

		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0, 10)
		padding.PaddingRight = UDim.new(0, 10)
		padding.PaddingTop = UDim.new(0, 6)
		padding.PaddingBottom = UDim.new(0, 6)
		padding.Parent = label
		label.TextColor3 = Palette.shade("Snow", 0)
		label.TextStrokeTransparency = 0.2
		label.TextStrokeColor3 = Palette.shade("WoodDark", -1)
		label.Parent = gui
	end

	model.Parent = parent
	return model
end

-- Clear and recreate a named child folder, so a recipe can be run again.
function Build.freshFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

function Build.ground(): number
	return GridConfig.GROUND_Y
end

return Build
