--!strict
-- MapBuilder
-- The whole world is a recipe. Run MapBuilder.build() and the map is torn down
-- and rebuilt from the configs; run it again after editing a number and you get
-- the fix, not a merge conflict with hand-placed parts.
--
-- VERSION is bumped whenever a recipe changes shape. ensure() rebuilds only
-- when the map in the place was built by an older version, so a published place
-- does not pay the build cost on every server start.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local World = require(script.Parent.Recipes.World)
local Zones = require(script.Parent.Recipes.Zones)
local Village = require(script.Parent.Recipes.Village)
local Gates = require(script.Parent.Recipes.Gates)
local Portal = require(script.Parent.Recipes.Portal)
local Dressing = require(script.Parent.Recipes.Dressing)
local Ascent = require(script.Parent.Recipes.Ascent)
local Sightlines = require(script.Parent.Recipes.Sightlines)
local Meadow = require(script.Parent.Recipes.Meadow)
local MeadowNature = require(script.Parent.Recipes.MeadowNature)
local Den = require(script.Parent.Recipes.Den)
local GolemDen = require(script.Parent.Recipes.GolemDen)
local BossModels = require(script.Parent.Recipes.BossModels)
local Caves = require(script.Parent.Recipes.Caves)
local Arrivals = require(script.Parent.Recipes.Arrivals)
local HubOverhaul = require(script.Parent.Recipes.HubOverhaul)
local SanctuaryHorseshoe = require(script.Parent.Recipes.SanctuaryHorseshoe)
local FloatingSigns = require(script.Parent.Recipes.FloatingSigns)
local AuditPolish = require(script.Parent.Recipes.AuditPolish)
local Colliders = require(script.Parent.Recipes.Colliders)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GridConfig = require(Shared.Config.GridConfig)

local MapBuilder = {}

-- 3: buildings carry an ArrivalPoint, so travel lands at the door.
-- 4: the hub redesign graybox: main road west, sanctuary neighbourhood.
-- 5: dressing stage, the imported-model sample over the graybox.
-- 6: the ascending world graybox: zones as rising terraces on one mountain.
-- 7: bigger arenas, open glacier grotto, cleared sightlines.
-- 8: Snowy Meadow and Frosty's Den art pass.
MapBuilder.VERSION = 8

-- Each stage is parented and then yielded on, so Studio never freezes on one
-- enormous insert and the MCP connection survives a full rebuild.
local STAGES = {
	{ name = "World", run = World.build },
	{ name = "Islands and zones", run = Zones.build },
	{ name = "Village", run = Village.build },
	-- The climb between the terraces, fitted to the built land. Before the
	-- gates, which stand on the fitted edges of the guardians' floors.
	{ name = "Ascent", run = Ascent.build },
	{ name = "Zone gates", run = Gates.build },
	{ name = "Portals", run = Portal.build },
	-- Last: dressing paints over boxes the stages above have already placed.
	{ name = "Dressing", run = Dressing.build },
	-- The art pass over Snowy Meadow and Frosty's Den.
	{ name = "Meadow", run = Meadow.build },
	-- v125 landscape over it: banks and knolls, the meandering stream, layered
	-- trees; moves any ice spawn point a new feature covers.
	{ name = "MeadowNature", run = function(map) MeadowNature.build(map) end },
	-- Frosty's Den to the four-angle reference: replaces Meadow's first-pass Den.
	{ name = "Den", run = Den.build },
	-- Enchanted Glacier Golem rig + atmospheric glacier den in Golem's Hall.
	{ name = "GolemDen", run = GolemDen.build },
	-- Faceted guardian models over the Den/GolemDen stand-ins (no-op without
	-- ServerStorage.BossModels).
	{ name = "BossModels", run = BossModels.build },
	-- After everything: clear the views from the village to the climb.
	{ name = "Sightlines", run = Sightlines.build },
	-- The Glacier Golem's gate, the Glacier Caves and their climbs, to the
	-- concept: paints over the caves graybox and Meadow's first-pass Golem gate.
	{ name = "Caves", run = Caves.build },
	-- Where the Zones menu drops a player, one marker per zone.
	{ name = "Arrivals", run = Arrivals.build },
	-- Enchanted Hub overhaul: terrain relief, village stream + waterfall + bridge,
	-- varied conifers, continuous plaza borders, cozy vignettes & mountain framing.
	{ name = "HubOverhaul", run = function(map) HubOverhaul.build(map) end },
	-- Single-level inward-facing horseshoe sanctuary exhibition courtyard.
	{ name = "SanctuaryHorseshoe", run = function(map) SanctuaryHorseshoe.build(map) end },
	-- Sleek icy floating place labels replacing wooden place/zone signboards.
	{ name = "FloatingSigns", run = function(map) FloatingSigns.build(map) end },
	-- Phase 1 & 2 Audit remediation: safety rim/bridge colliders, floating prop cleanup, Hub sightlines & lighting.
	{ name = "AuditPolish", run = function(map) AuditPolish.build(map) end },
	-- Last: needs every prop placed first. One invisible collider per solid prop.
	{ name = "Colliders", run = function(map) Colliders.build(map) end },
}

local function placeSpawn(map: Folder)
	for _, child in ipairs(Workspace:GetChildren()) do
		if child:IsA("SpawnLocation") then
			child:Destroy()
		end
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "VillageSpawn"
	spawn.Size = Vector3.new(14, 1, 14)
	-- A spawn's orientation is the way a new character faces, so this one
	-- looks down the main road.
	local H = GridConfig.Hub
	local at = Vector3.new(H.spawn.X, H.surface + 0.5, H.spawn.Z)
	spawn.CFrame = CFrame.lookAt(at, at + H.spawnLook)
	spawn.Anchored = true
	spawn.CanCollide = true
	spawn.Transparency = 1
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = map
end

function MapBuilder.build(): Folder
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate then
		baseplate:Destroy()
	end

	local existing = Workspace:FindFirstChild("Map")
	if existing then
		existing:Destroy()
	end

	local map = Instance.new("Folder")
	map.Name = "Map"
	map.Parent = Workspace

	for _, stage in ipairs(STAGES) do
		stage.run(map)
		task.wait()
	end

	placeSpawn(map)

	-- Live ice lives outside Map so a map rebuild never destroys a block a
	-- player is mid-melt on, and so IceService owns exactly one container.
	local active = Workspace:FindFirstChild("ActiveIce")
	if not active then
		active = Instance.new("Folder")
		;(active :: Folder).Name = "ActiveIce"
		;(active :: Folder).Parent = Workspace
	end

	map:SetAttribute("BuildVersion", MapBuilder.VERSION)
	map:SetAttribute("BuiltAt", os.time())
	return map
end

-- Build only if the place has no map, or an out-of-date one.
function MapBuilder.ensure(): Folder
	local existing = Workspace:FindFirstChild("Map")
	if existing and existing:GetAttribute("BuildVersion") == MapBuilder.VERSION then
		return existing :: Folder
	end
	return MapBuilder.build()
end

-- Count what a build produced, for the build report.
function MapBuilder.stats(): { parts: number, models: number }
	local map = Workspace:FindFirstChild("Map")
	if not map then
		return { parts = 0, models = 0 }
	end
	local parts, models = 0, 0
	for _, descendant in ipairs(map:GetDescendants()) do
		if descendant:IsA("BasePart") then
			parts += 1
		elseif descendant:IsA("Model") then
			models += 1
		end
	end
	return { parts = parts, models = models }
end

return MapBuilder
