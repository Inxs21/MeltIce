--!strict
-- Recipes.BossModels
-- Installs the faceted guardian models (built at edit time by AnimalForge from
-- BossRecipes into ServerStorage.BossModels) into the rigs GuardianService
-- animates. Runs after Den and GolemDen, so it paints over their older
-- stand-ins; with no templates present it does nothing.
--
-- GuardianService only needs tagged BaseParts inside each rig (Group,
-- ArmorSection, IsCore, IsEye) placed relative to
-- CFrame.lookAt(bossPos, bossPos + bossLook); the templates are authored in
-- exactly that space (feet at the origin, front -Z), so a PivotTo puts every
-- part where the animator expects it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local GuardianConfig = require(ReplicatedStorage:WaitForChild("Shared").Config.GuardianConfig)

local BossModels = {}

local TEMPLATE_FOR = {
	Frosty = "Frosty",
	Golem = "GlacierGolem",
}

-- Frosty's snow body was solid before; keep it so players cannot walk into
-- him. The Golem's old rig was walk-through, and stays so.
local SOLID = { Frosty = true }

local function guardians(): { GuardianConfig.Guardian }
	local list = {}
	local source: any = (GuardianConfig :: any).Guardians or GuardianConfig
	for _, g in pairs(source) do
		if type(g) == "table" and type(g.behavior) == "string" and g.standinName then
			table.insert(list, g)
		end
	end
	return list
end

function BossModels.build(map: Instance)
	local folder = ServerStorage:FindFirstChild("BossModels")
	local ascent = map:FindFirstChild("Ascent")
	if not folder or not ascent then
		return
	end

	for _, g in ipairs(guardians()) do
		local template = folder:FindFirstChild(TEMPLATE_FOR[g.behavior] or "")
		local rig = ascent:FindFirstChild(g.standinName)
		if template and template:IsA("Model") and rig then
			-- Clear the old stand-in's geometry; keep the rig object itself.
			for _, child in ipairs(rig:GetChildren()) do
				if child:IsA("BasePart") or child:IsA("Model") or child:IsA("Folder") then
					child:Destroy()
				end
			end
			-- Frosty's older art pieces live beside the rig in an art folder
			-- and are animated with it; the new model replaces them too.
			local art = map:FindFirstChild(g.artFolderName)
			if art and g.artPrefix ~= "__NONE__" then
				for _, child in ipairs(art:GetChildren()) do
					if child.Name:sub(1, #g.artPrefix) == g.artPrefix then
						child:Destroy()
					end
				end
			end

			local clone = (template :: Model):Clone()
			clone:PivotTo(CFrame.lookAt(g.bossPos, g.bossPos + g.bossLook))
			for _, part in ipairs(clone:GetChildren()) do
				if part.Name ~= "Root" then
					if part:IsA("BasePart") and SOLID[g.behavior] and part:GetAttribute("Paint") == "Body" then
						part.CanCollide = true
						part.CanQuery = true
					end
					part.Parent = rig
				end
			end
			clone:Destroy()
			rig:SetAttribute("BossModel", (template :: Model):GetAttribute("Recipe") or 1)
		end
	end
end

return BossModels
