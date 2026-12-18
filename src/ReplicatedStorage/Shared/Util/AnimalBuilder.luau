--!strict
-- AnimalBuilder
-- Builds an animal out of boxes from its AnimalConfig shape. There are no
-- animal assets in this game. Three archetypes cover all twenty species; a
-- species is distinguished by proportion, ears, tail, horns and colour family.
--
-- It lives in Shared because the reveal card builds the same model client-side
-- for its viewport, and both sides must agree on what a Mammoth looks like.

local AnimalConfig = require(script.Parent.Parent.Config.AnimalConfig)
local Palette = require(script.Parent.Parent.Config.Palette)

local AnimalBuilder = {}

local function piece(model: Model, family: string, cf: CFrame, size: Vector3, shade: number?, name: string?): Part
	local part = Instance.new("Part")
	part.Name = name or "Piece"
	part.Size = size
	part.CFrame = cf
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Palette.material(family)
	part.Color = Palette.shade(family, shade or 0)
	part:SetAttribute("Family", family)
	part.Parent = model
	return part
end

-- A face: two eye dots and nothing else. Cheap, and it reads at any size.
local function face(model: Model, headCf: CFrame, headSize: Vector3, scale: number)
	for _, side in ipairs({ -1, 1 }) do
		local eye = piece(model, "FurDark",
			headCf * CFrame.new(side * headSize.X * 0.26, headSize.Y * 0.12, headSize.Z * 0.5),
			Vector3.new(0.22, 0.3, 0.12) * scale, -2, "Eye")
		eye.Material = Enum.Material.SmoothPlastic
	end
end

local function addEars(model: Model, headCf: CFrame, headSize: Vector3, style: string, family: string, scale: number)
	for _, side in ipairs({ -1, 1 }) do
		local at = headCf * CFrame.new(side * headSize.X * 0.3, headSize.Y * 0.5, 0)
		if style == "long" then
			piece(model, family, at * CFrame.new(0, headSize.Y * 0.5, 0) * CFrame.Angles(0, 0, side * 0.18),
				Vector3.new(0.26, 1.5, 0.4) * scale, 1, "Ear")
		elseif style == "round" then
			piece(model, family, at * CFrame.new(0, headSize.Y * 0.14, 0),
				Vector3.new(0.45, 0.45, 0.22) * scale, 1, "Ear")
		elseif style == "tuft" then
			piece(model, family, at * CFrame.new(0, headSize.Y * 0.2, 0) * CFrame.Angles(0, 0, side * 0.3),
				Vector3.new(0.3, 0.7, 0.3) * scale, 1, "Ear")
		end
	end
end

local function addTail(model: Model, bodyCf: CFrame, bodySize: Vector3, style: string, family: string, scale: number)
	local root = bodyCf * CFrame.new(0, bodySize.Y * 0.2, -bodySize.Z * 0.5)
	if style == "bushy" then
		piece(model, family, root * CFrame.new(0, 0.2, -0.5) * CFrame.Angles(0.5, 0, 0),
			Vector3.new(0.7, 0.7, 1.8) * scale, 1, "Tail")
	elseif style == "long" then
		piece(model, family, root * CFrame.new(0, 0.3, -0.8) * CFrame.Angles(0.35, 0, 0),
			Vector3.new(0.3, 0.3, 2.4) * scale, 0, "Tail")
	elseif style == "stub" then
		piece(model, family, root * CFrame.new(0, 0.1, -0.2),
			Vector3.new(0.45, 0.45, 0.5) * scale, 1, "Tail")
	end
end

local function addHorns(model: Model, headCf: CFrame, headSize: Vector3, style: string, scale: number)
	if style == "antlers" then
		for _, side in ipairs({ -1, 1 }) do
			local base = headCf * CFrame.new(side * headSize.X * 0.3, headSize.Y * 0.55, 0)
			piece(model, "Canvas", base * CFrame.new(side * 0.2, 0.7, 0) * CFrame.Angles(0, 0, -side * 0.35),
				Vector3.new(0.2, 1.5, 0.2) * scale, -1, "Antler")
			piece(model, "Canvas", base * CFrame.new(side * 0.6, 1.2, 0),
				Vector3.new(0.9, 0.18, 0.18) * scale, -1, "AntlerBranch")
			piece(model, "Canvas", base * CFrame.new(side * 0.55, 1.5, 0.3),
				Vector3.new(0.18, 0.7, 0.18) * scale, -1, "AntlerTine")
		end
	elseif style == "tusks" then
		for _, side in ipairs({ -1, 1 }) do
			piece(model, "Canvas",
				headCf * CFrame.new(side * headSize.X * 0.3, -headSize.Y * 0.25, headSize.Z * 0.45)
					* CFrame.Angles(0.9, 0, side * 0.2),
				Vector3.new(0.26, 1.8, 0.26) * scale, 1, "Tusk")
		end
	elseif style == "fangs" then
		for _, side in ipairs({ -1, 1 }) do
			piece(model, "Snow",
				headCf * CFrame.new(side * headSize.X * 0.16, -headSize.Y * 0.3, headSize.Z * 0.42),
				Vector3.new(0.16, 0.55, 0.16) * scale, 1, "Fang")
		end
	end
end

local function buildQuadruped(model: Model, shape: AnimalConfig.Shape, s: number)
	local bodySize = Vector3.new(1.7, 1.5, 3.0) * s
	local bodyCf = CFrame.new(0, 1.5 * s, 0)
	piece(model, shape.body, bodyCf, bodySize, 0, "Body")
	-- Belly: a stroke a step lighter on the underside, not a painted shadow.
	piece(model, shape.belly, bodyCf * CFrame.new(0, -bodySize.Y * 0.34, 0),
		Vector3.new(bodySize.X * 0.86, bodySize.Y * 0.38, bodySize.Z * 0.9), 1, "Belly")

	local headSize = Vector3.new(1.3, 1.2, 1.3) * s
	local headCf = bodyCf * CFrame.new(0, bodySize.Y * 0.45, bodySize.Z * 0.5)
	piece(model, shape.body, headCf, headSize, 1, "Head")
	piece(model, shape.accent, headCf * CFrame.new(0, -headSize.Y * 0.18, headSize.Z * 0.46),
		Vector3.new(headSize.X * 0.45, headSize.Y * 0.4, 0.4 * s), 0, "Snout")
	face(model, headCf, headSize, s)

	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			piece(model, shape.accent,
				bodyCf * CFrame.new(sx * bodySize.X * 0.33, -bodySize.Y * 0.5 - 0.5 * s, sz * bodySize.Z * 0.31),
				Vector3.new(0.5, 1.2, 0.5) * s, 0, "Leg")
		end
	end

	if shape.ears then
		addEars(model, headCf, headSize, shape.ears, shape.body, s)
	end
	if shape.tail then
		addTail(model, bodyCf, bodySize, shape.tail, shape.body, s)
	end
	if shape.horns then
		addHorns(model, headCf, headSize, shape.horns, s)
	end
end

local function buildBird(model: Model, shape: AnimalConfig.Shape, s: number)
	local bodySize = Vector3.new(1.5, 2.2, 1.4) * s
	local bodyCf = CFrame.new(0, 1.6 * s, 0)
	piece(model, shape.body, bodyCf, bodySize, 0, "Body")
	piece(model, shape.belly, bodyCf * CFrame.new(0, -bodySize.Y * 0.08, bodySize.Z * 0.34),
		Vector3.new(bodySize.X * 0.72, bodySize.Y * 0.72, 0.4 * s), 0, "Belly")

	local headSize = Vector3.new(1.1, 1.0, 1.1) * s
	local headCf = bodyCf * CFrame.new(0, bodySize.Y * 0.62, 0)
	piece(model, shape.body, headCf, headSize, 1, "Head")
	face(model, headCf, headSize, s)

	if shape.beak then
		piece(model, "Beak", headCf * CFrame.new(0, -headSize.Y * 0.1, headSize.Z * 0.52),
			Vector3.new(0.35, 0.3, 0.6) * s, 0, "Beak")
	end

	-- Wings: flat boxes down the sides.
	for _, side in ipairs({ -1, 1 }) do
		piece(model, shape.body, bodyCf * CFrame.new(side * bodySize.X * 0.54, 0, 0) * CFrame.Angles(0, 0, side * 0.1),
			Vector3.new(0.3, bodySize.Y * 0.8, bodySize.Z * 0.7) * 1, -1, "Wing")
		piece(model, "Beak", bodyCf * CFrame.new(side * bodySize.X * 0.26, -bodySize.Y * 0.56, 0.3 * s),
			Vector3.new(0.5, 0.25, 0.9) * s, 0, "Foot")
	end

	if shape.ears then
		addEars(model, headCf, headSize, shape.ears, shape.body, s)
	end
end

local function buildPinniped(model: Model, shape: AnimalConfig.Shape, s: number)
	local bodySize = Vector3.new(1.6, 1.3, 3.6) * s
	local bodyCf = CFrame.new(0, 0.9 * s, 0)
	piece(model, shape.body, bodyCf, bodySize, 0, "Body")
	piece(model, shape.belly, bodyCf * CFrame.new(0, -bodySize.Y * 0.3, 0),
		Vector3.new(bodySize.X * 0.84, bodySize.Y * 0.4, bodySize.Z * 0.86), 1, "Belly")

	local headSize = Vector3.new(1.2, 1.1, 1.2) * s
	local headCf = bodyCf * CFrame.new(0, bodySize.Y * 0.5, bodySize.Z * 0.42)
	piece(model, shape.body, headCf, headSize, 1, "Head")
	piece(model, shape.accent, headCf * CFrame.new(0, -headSize.Y * 0.2, headSize.Z * 0.45),
		Vector3.new(headSize.X * 0.5, headSize.Y * 0.35, 0.35 * s), 0, "Snout")
	face(model, headCf, headSize, s)

	for _, side in ipairs({ -1, 1 }) do
		piece(model, shape.accent,
			bodyCf * CFrame.new(side * bodySize.X * 0.5, -bodySize.Y * 0.3, bodySize.Z * 0.18)
				* CFrame.Angles(0, side * 0.4, 0),
			Vector3.new(1.3, 0.3, 0.9) * s, 0, "Flipper")
	end
	piece(model, shape.accent, bodyCf * CFrame.new(0, 0, -bodySize.Z * 0.55),
		Vector3.new(1.7, 0.3, 0.8) * s, 0, "TailFin")

	if shape.horns then
		addHorns(model, headCf, headSize, shape.horns, s)
	end
end

-- Mutations repaint the finished model. Shape never changes, so a Rainbow
-- Mammoth is still unmistakably a Mammoth.
local function applyMutation(model: Model, mutationId: string)
	if mutationId == "Normal" then
		return
	end

	local index = 0
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") and part.Name ~= "Eye" then
			index += 1
			if mutationId == "Golden" then
				part.Color = Palette.shade("Gold", (index % 3) - 1)
				part.Material = Enum.Material.SmoothPlastic
				part.Reflectance = 0.12
			elseif mutationId == "Crystal" then
				part.Color = Palette.shade("Crystal", (index % 3) - 1)
				part.Material = Enum.Material.Glass
				part.Transparency = 0.25
				part.Reflectance = 0.2
			elseif mutationId == "Rainbow" then
				-- Hue walks around the wheel per part: no gradient, just steps.
				part.Color = Color3.fromHSV((index * 0.11) % 1, 0.62, 0.97)
				part.Material = Enum.Material.SmoothPlastic
			end
		end
	end
end

export type BuildSpec = {
	species: string,
	mutation: string?,
	scale: number?,
}

-- Build a species. The model's PrimaryPart is its Body, and the model is
-- positioned so its feet sit at the origin.
function AnimalBuilder.build(spec: BuildSpec): Model?
	local species = AnimalConfig.get(spec.species)
	if not species then
		warn(`[AnimalBuilder] unknown species '{spec.species}'`)
		return nil
	end

	local shape = species.shape
	local s = shape.scale * (spec.scale or 1)

	local model = Instance.new("Model")
	model.Name = species.id

	if shape.archetype == "bird" then
		buildBird(model, shape, s)
	elseif shape.archetype == "pinniped" then
		buildPinniped(model, shape, s)
	else
		buildQuadruped(model, shape, s)
	end

	applyMutation(model, spec.mutation or "Normal")

	model.PrimaryPart = model:FindFirstChild("Body") :: BasePart?
	model:SetAttribute("Species", species.id)
	model:SetAttribute("Rarity", species.rarity)
	model:SetAttribute("Mutation", spec.mutation or "Normal")
	return model
end

-- Drop a built model so it stands on a given point, facing a direction.
function AnimalBuilder.placeOnGround(model: Model, footPosition: Vector3, facing: number?)
	local bounds = model:GetExtentsSize()
	local pivot = model:GetPivot()
	local lowest = pivot.Y - bounds.Y / 2
	local lift = footPosition.Y - lowest
	model:PivotTo(
		CFrame.new(footPosition.X, pivot.Y + lift, footPosition.Z)
			* CFrame.Angles(0, facing or 0, 0)
	)
end

return AnimalBuilder
