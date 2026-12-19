--!strict
-- EquipmentService
-- Owns which heating tools a player has, which one is equipped, and the visible
-- tool model in their hand. Price comes from ToolConfig, never from the client.

local Players = game:GetService("Players")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local ToolConfig = require(Shared.Config.ToolConfig)
local Palette = require(Shared.Config.Palette)

local PlayerDataService = require(script.Parent.PlayerDataService)
local EconomyService = require(script.Parent.EconomyService)
local RemoteManager = require(script.Parent.Parent.RemoteManager)

local EquipmentService = {}

-- The held tool, built from boxes: a barrel, a grip, and a glowing nozzle.
-- Kept as the fallback for any tool without a faceted template.
local function buildBoxModel(tool: ToolConfig.Tool): Model
	local model = Instance.new("Model")
	model.Name = tool.id

	local function part(name: string, family: string, size: Vector3, offset: CFrame, shade: number?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = offset
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Material = Palette.material(family)
		p.Color = Palette.shade(family, shade or 0)
		p.Parent = model
		return p
	end

	local handle = part("Handle", tool.bodyFamily, Vector3.new(0.8, 1.6, 0.8), CFrame.new(0, 0, 0), -1)
	local barrel = part("Barrel", tool.bodyFamily, Vector3.new(0.9, 0.9, 2.6), CFrame.new(0, 1.1, 0.6))
	local nozzle = part("Nozzle", tool.accentFamily, Vector3.new(0.7, 0.7, 0.5), CFrame.new(0, 1.1, 2.1))
	nozzle.Material = Enum.Material.Neon

	-- Weld everything to the handle so the whole thing follows the grip.
	for _, p in ipairs({ barrel, nozzle }) do
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = p
		weld.Parent = handle
	end

	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = Vector3.new(0, 0, 0.4)
	muzzle.Parent = nozzle

	model.PrimaryPart = handle
	return model
end

-- The faceted model from ReplicatedStorage.ToolModels (built at edit time by
-- AnimalForge from ToolRecipes). Its Root carries two attachments: Grip,
-- where the hand goes, and Muzzle, where the heat comes out. Both face the
-- model's front (+Z).
--
-- Turned into a held tool: an invisible Handle at the grip, an invisible
-- Nozzle at the muzzle whose LookVector is the firing direction (what
-- MeltController aims the beam from), and every visible part welded to the
-- Handle.
local function buildTemplateModel(tool: ToolConfig.Tool): Model?
	local folder = ReplicatedStorage:FindFirstChild("ToolModels")
	local template = folder and folder:FindFirstChild(tool.id)
	if not template or not template:IsA("Model") or not template.PrimaryPart then
		return nil
	end
	local source = template :: Model
	local root = source.PrimaryPart :: BasePart
	local grip = root:FindFirstChild("Grip") :: Attachment?
	local muzzle = root:FindFirstChild("Muzzle") :: Attachment?
	if not grip or not muzzle then
		return nil
	end

	local model = source:Clone()
	model.Name = tool.id
	local cloneRoot = model.PrimaryPart :: BasePart
	local gripCf = cloneRoot.CFrame * grip.CFrame
	local muzzleCf = cloneRoot.CFrame * muzzle.CFrame

	local function invisible(name: string, cf: CFrame): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = Vector3.new(0.4, 0.4, 0.4)
		p.CFrame = cf
		p.Transparency = 1
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.Parent = model
		return p
	end

	local handle = invisible("Handle", gripCf)
	-- LookVector is -Z; the model's front is +Z, so turn the nozzle round.
	local nozzle = invisible("Nozzle", muzzleCf * CFrame.Angles(0, math.pi, 0))
	nozzle.Size = Vector3.new(0.2, 0.2, 0.2)
	local attach = Instance.new("Attachment")
	attach.Name = "Muzzle"
	attach.Parent = nozzle

	cloneRoot:Destroy()
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			if part ~= handle then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = handle
				weld.Part1 = part
				weld.Parent = handle
			end
		end
	end
	model.PrimaryPart = handle
	-- How far the muzzle sits above the grip; the hold lowers the model by
	-- about this so the barrel is at chest height, not in front of the face.
	model:SetAttribute("MuzzleRise", muzzle.CFrame.Position.Y - grip.CFrame.Position.Y)
	return model
end

-- How the hand holds a template tool. The grip's frame is the model's own
-- (front +Z, up +Y); a half-turn makes the front point where the character
-- faces with the top up. Measured in a playtest with the R15 tool-hold pose:
-- the nozzle's LookVector came out at (-0.08, -0.02, -1.00) in root space.
local TEMPLATE_GRIP = CFrame.Angles(0, math.pi, 0)

-- Grip translation, measured the same way: +Y lowers the model by that many
-- studs, -Z pushes it further out in front.
local function templateGrip(rise: number): CFrame
	return CFrame.new(0, math.max(0, rise - 0.15), -0.4) * TEMPLATE_GRIP
end

local function buildToolModel(tool: ToolConfig.Tool): (Model, boolean)
	local ok, model = pcall(buildTemplateModel, tool)
	if ok and model then
		return model, true
	end
	if not ok then
		warn(`[EquipmentService] tool template failed for {tool.id}: {model}`)
	end
	return buildBoxModel(tool), false
end

-- Give the character the equipped tool as a real Tool, so Roblox handles the
-- grip, the backpack slot and the equip animation for us.
function EquipmentService.applyToCharacter(player: Player)
	local profile = PlayerDataService.get(player)
	local character = player.Character
	if not profile or not character then
		return
	end

	local backpack = player:FindFirstChildOfClass("Backpack")
	-- Only a tool already in hand goes back in hand; a fresh character starts
	-- empty-handed with the melter in the hotbar.
	local wasHeld = character:FindFirstChildOfClass("Tool") ~= nil
	if backpack then
		for _, child in ipairs(backpack:GetChildren()) do
			if child:IsA("Tool") then
				child:Destroy()
			end
		end
	end
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Tool") then
			child:Destroy()
		end
	end

	local config = ToolConfig.get(profile.equippedTool)
	if not config then
		return
	end

	local tool = Instance.new("Tool")
	tool.Name = config.name
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	tool.ToolTip = `Melts {config.meltPerSecond} ice per second, {config.range} stud reach`
	tool:SetAttribute("ToolId", config.id)

	local model, fromTemplate = buildToolModel(config)
	local rise = model:GetAttribute("MuzzleRise")
	for _, child in ipairs(model:GetChildren()) do
		child.Parent = tool
	end
	model:Destroy()
	if fromTemplate then
		tool.Grip = templateGrip(if type(rise) == "number" then rise else 0)
	end

	tool.Parent = if wasHeld or not backpack then character else backpack
end

function EquipmentService.equippedTool(player: Player): ToolConfig.Tool?
	local profile = PlayerDataService.get(player)
	if not profile then
		return nil
	end
	-- Trust the profile, not the Tool instance in the character: a client could
	-- reparent that, but it cannot touch the profile.
	if not profile.ownedTools[profile.equippedTool] then
		profile.equippedTool = ToolConfig.STARTER_TOOL
	end
	return ToolConfig.get(profile.equippedTool)
end

function EquipmentService.buy(player: Player, toolId: string): boolean
	local profile = PlayerDataService.get(player)
	if not profile or type(toolId) ~= "string" then
		return false
	end

	local config = ToolConfig.get(toolId)
	if not config then
		return false
	end
	if profile.ownedTools[toolId] then
		return false
	end

	if not EconomyService.spendCoins(player, config.price, "buyTool:" .. toolId) then
		RemoteManager.event("Notify"):FireClient(player, "Not enough coins.", "warn")
		return false
	end

	profile.ownedTools[toolId] = true
	profile.equippedTool = toolId
	PlayerDataService.replicate(player)
	EquipmentService.applyToCharacter(player)
	RemoteManager.event("Purchased"):FireClient(player, config.name, "Equipped and ready to melt", config.price)
	return true
end

function EquipmentService.equip(player: Player, toolId: string): boolean
	local profile = PlayerDataService.get(player)
	if not profile or type(toolId) ~= "string" then
		return false
	end
	if not profile.ownedTools[toolId] or not ToolConfig.get(toolId) then
		return false
	end
	profile.equippedTool = toolId
	PlayerDataService.replicate(player)
	EquipmentService.applyToCharacter(player)
	return true
end

function EquipmentService.start()
	RemoteManager.event("BuyTool").OnServerEvent:Connect(function(player, toolId)
		EquipmentService.buy(player, toolId :: any)
	end)
	RemoteManager.event("EquipTool").OnServerEvent:Connect(function(player, toolId)
		EquipmentService.equip(player, toolId :: any)
	end)

	local function hook(player: Player)
		player.CharacterAdded:Connect(function()
			-- Give the profile a moment to land on a first join.
			for _ = 1, 50 do
				if PlayerDataService.get(player) then
					break
				end
				task.wait(0.1)
			end
			EquipmentService.applyToCharacter(player)
		end)
		if player.Character then
			EquipmentService.applyToCharacter(player)
		end
	end

	Players.PlayerAdded:Connect(hook)
	for _, player in ipairs(Players:GetPlayers()) do
		hook(player)
	end
end

return EquipmentService
