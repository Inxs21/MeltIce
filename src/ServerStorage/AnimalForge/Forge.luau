--!strict
-- Forge
-- Turns a species recipe (pure data, in AnimalForge.Recipes) into a template
-- model in ReplicatedStorage.AnimalModels. Edit-time only. Run it from the
-- command bar or execute_luau on a fresh clone of this module:
--   local f = ServerStorage.AnimalForge.Forge:Clone(); f.Parent = ServerStorage.AnimalForge
--   require(f).build("SnowshoeHare"); f:Destroy()
--
-- Template contract (read by AnimalBuilder in Phase 2):
--   Model named after the species id, PrimaryPart "Root" (invisible, at the
--   feet, facing +Z). Every visible part carries Paint, Tone, ColorKey and
--   BaseColor attributes so mutations can repaint body plates only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Forge = {}

local function fresh(module: ModuleScript): any
	local c = module:Clone()
	c.Parent = module.Parent
	local ok, result = pcall(require, c)
	c:Destroy()
	if not ok then
		error(result)
	end
	return result
end

local function modelsFolder(): Folder
	local f = ReplicatedStorage:FindFirstChild("AnimalModels")
	if not f then
		f = Instance.new("Folder")
		f.Name = "AnimalModels"
		f.Parent = ReplicatedStorage
	end
	return f :: Folder
end

export type Stats = { id: string, pieces: number, solids: number, seconds: number, size: Vector3 }

-- `recipes` names the recipe folder under AnimalForge: "Recipes" (animals,
-- the default), "ToolRecipes" (held melters, built into ToolModels) or
-- "BossRecipes" (guardian rigs, built into ServerStorage.BossModels).
function Forge.build(id: string, parent: Instance?, recipes: string?): (Model, Stats)
	local forge = ServerStorage:WaitForChild("AnimalForge")
	local Facet = fresh(forge:WaitForChild("Facet") :: ModuleScript)
	local recipeModule = forge:WaitForChild(recipes or "Recipes"):FindFirstChild(id)
	assert(recipeModule, `no recipe '{id}'`)
	local recipe = fresh(recipeModule :: ModuleScript)

	local t0 = os.clock()
	local parts: { BasePart } = {}
	local solids = 0
	for _, spec in ipairs(recipe.pieces) do
		Facet.piece(spec, recipe.palette, parts)
		solids += 1
		if spec.mirror then
			Facet.piece(Facet.mirrored(spec), recipe.palette, parts)
			solids += 1
		end
		task.wait()
	end
	local merged = Facet.merge(parts, recipe.palette)

	local model = Instance.new("Model")
	model.Name = recipe.id
	for _, p in ipairs(merged) do
		p.Parent = model
	end

	-- Feet on the origin, centred in X/Z, then scaled to the target height.
	local bbCf, bbSize = model:GetBoundingBox()
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CFrame = CFrame.new(bbCf.Position.X, bbCf.Position.Y - bbSize.Y / 2, 0)
	root.Parent = model
	model.PrimaryPart = root
	model:PivotTo(CFrame.new())
	model:SetAttribute("DesignHeight", bbSize.Y)
	if recipe.height then
		model:ScaleTo(recipe.height / bbSize.Y)
	end

	model:SetAttribute("Species", recipe.id)
	model:SetAttribute("PieceCount", #merged)
	model:SetAttribute("Recipe", recipe.version or 1)

	local dest = parent or modelsFolder()
	local old = dest:FindFirstChild(recipe.id)
	if old then
		old:Destroy()
	end
	model.Parent = dest

	local _, size = model:GetBoundingBox()
	return model, { id = recipe.id, pieces = #merged, solids = solids, seconds = os.clock() - t0, size = size }
end

return Forge
