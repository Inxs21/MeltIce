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

-- The held tool, built from boxes like everything else: a barrel, a grip, and a
-- glowing nozzle whose colour says the tool is live.
local function buildToolModel(tool: ToolConfig.Tool): Model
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

	local model = buildToolModel(config)
	for _, child in ipairs(model:GetChildren()) do
		child.Parent = tool
	end
	model:Destroy()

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
