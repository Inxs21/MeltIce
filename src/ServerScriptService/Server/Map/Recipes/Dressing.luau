--!strict
-- Recipes.Dressing
-- Paints the graybox with imported models from ServerStorage.AssetLibrary.
--
-- The box map stays underneath as the collision and the thing that can break:
-- boxes that a model replaces turn invisible but keep colliding, and the
-- model's meshes are paint only (no collision, no queries). Deleting this
-- stage gives you back the plain graybox, unchanged.
--
-- Models in the library stand on their pivot at the bottom centre with their
-- front facing -Z, so placing one is: where, which way it faces, how big.

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GridConfig = require(ReplicatedStorage:WaitForChild("Shared").Config.GridConfig)

local Dressing = {}

local H = GridConfig.Hub
local SURFACE = H.surface

local function library(): Instance?
	return ServerStorage:FindFirstChild("AssetLibrary")
end

-- One family per kind, so the packs read as one world: chunky layered pines
-- with thick snow and round snowy bushes. Thin, realistic-looking trees and
-- dry grass from the nature pack are mapped onto them here.
local ALIAS: { [string]: string } = {
	TREE_01_PineLargeSnowy = "SM_Pine_Snowy_Large", TREE_02_PineMediumSnowy = "SM_Pine_Snowy_Large",
	TREE_04_PineTallThin = "SM_Pine_Snowy_Large", TREE_05_PineWide = "SM_Pine_Snowy_Large",
	TREE_06_PineDense = "SM_Pine_Snowy_Large", TREE_09_FirLargeSnowy = "SM_Pine_Snowy_Large",
	HERO_01_AncientSnowyPine = "SM_Pine_Snowy_Large", SM_Pine_Plain = "SM_Pine_Snowy_Large",
	TREE_10_FirMediumSnowy = "SM_Pine_Snowy_Medium", TREE_03_PineSmallSnowy = "SM_Pine_Snowy_Small",
	TREE_11_FirSmallSnowy = "SM_Pine_Snowy_Small",
	PLANT_05_BushSmall = "SM_Bush_Snowy", PLANT_06_BushMedium = "SM_Bush_Snowy", PLANT_08_FrostedShrub = "SM_Bush_Snowy",
	PLANT_01_GrassSnowy = "SM_Holly_Bush",
}
local treeSpots: { { x: number, z: number, h: number, y: number } } = {}

local function find(name: string): Model?
	name = ALIAS[name] or name
	local lib = library()
	if not lib then
		return nil
	end
	for _, folder in ipairs(lib:GetChildren()) do
		local m = folder:FindFirstChild(name)
		if m and m:IsA("Model") then
			return m
		end
	end
	return nil
end

-- One placed model. facing: radians, 0 = the model's front looks toward +Z
-- (the same convention as the hut kit). height: target height in studs.
function Dressing.spots()
	return treeSpots
end

function Dressing.place(parent: Instance, name: string, at: Vector3, facing: number, height: number, label: string?): Model?
	local resolved = ALIAS[name] or name
	if resolved:find("Pine", 1, true) and height > 9 then
		for _, s in ipairs(treeSpots) do
			local d = Vector3.new(s.x - at.X, 0, s.z - at.Z).Magnitude
			if d < (height + s.h) * 0.11 and math.abs(s.y - at.Y) < 25 then
				return nil
			end
		end
		table.insert(treeSpots, { x = at.X, z = at.Z, h = height, y = at.Y })
	end
	local source = find(name)
	if not source then
		warn(`Dressing: '{name}' is not in ServerStorage.AssetLibrary; left as graybox`)
		return nil
	end
	local model = source:Clone()
	model.Name = label or name
	local native = (source:GetAttribute("NativeHeight") :: number?) or source:GetExtentsSize().Y
	model:ScaleTo(height / native)
	-- Front is -Z in the library, so a half turn makes facing 0 look at +Z.
	model:PivotTo(CFrame.new(at) * CFrame.Angles(0, facing + math.pi, 0))
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			d.CastShadow = true
		end
	end
	model.Parent = parent
	return model
end

local function onSurface(x: number, z: number): Vector3
	return Vector3.new(x, SURFACE, z)
end

-- Hide a graybox building's boxes (keeping their collision) and stand the
-- real model on its floor. The hut keeps its name, attributes and sign, which
-- is what the travel buttons and the shops read.
local function dressBuilding(hut: Model?, assetName: string, height: number)
	if not hut then
		return
	end
	local floor = hut.PrimaryPart
	if not floor then
		return
	end
	-- The door says which way the building faces.
	local door = hut:GetAttribute("DoorPoint")
	local facing = 0
	if typeof(door) == "Vector3" then
		facing = math.atan2(door.X - floor.Position.X, door.Z - floor.Position.Z)
	end
	local placed = Dressing.place(hut, assetName, Vector3.new(floor.Position.X, SURFACE, floor.Position.Z), facing, height, "Dressing")
	if not placed then
		return
	end
	for _, d in ipairs(hut:GetChildren()) do
		if d:IsA("BasePart") then
			d.Transparency = 1
		end
	end
end

-- Swap a plot's box fence for the snowy wooden fence model, panel by panel.
-- The box rails stay as the invisible collision.
local function dressPlot(plot: Model?)
	if not plot or not plot.PrimaryPart then
		return
	end
	local pad = plot.PrimaryPart :: BasePart
	local door = plot:GetAttribute("DoorPoint")
	if typeof(door) ~= "Vector3" then
		return
	end
	local centre = Vector3.new(pad.Position.X, SURFACE, pad.Position.Z)
	local front = Vector3.new(door.X - centre.X, 0, door.Z - centre.Z).Unit
	local right = front:Cross(Vector3.yAxis)
	local half = pad.Size.X / 2
	local FENCE_H = 2.6

	local folder = Instance.new("Folder")
	folder.Name = "Dressing"
	folder.Parent = plot

	local function run(a: Vector3, b: Vector3, panels: number)
		local span = b - a
		local step = span / panels
		for i = 0, panels - 1 do
			local mid = a + step * (i + 0.5)
			local along = span.Unit
			-- The fence model's long side is its X axis.
			local m = Dressing.place(folder, "SM_Fence", mid, 0, FENCE_H)
			if m then
				-- Stretch each panel to its share of the side, but never so
				-- tall that it hides the animals behind it.
				local native = (find("SM_Fence") :: Model):GetExtentsSize()
				m:ScaleTo(math.min(step.Magnitude / native.X, FENCE_H * 1.25 / native.Y))
				m:PivotTo(CFrame.fromMatrix(mid, along, Vector3.yAxis))
			end
		end
	end
	local function corner(x: number, z: number): Vector3
		-- x along right, z along front (positive = street side)
		return centre + right * x + front * z
	end
	local GAP = 5
	run(corner(-half, -half), corner(half, -half), 5)       -- back
	run(corner(-half, -half), corner(-half, half), 5)       -- one side
	run(corner(half, -half), corner(half, half), 5)         -- other side
	run(corner(-half, half), corner(-GAP, half), 2)         -- street side, left of the gate
	run(corner(GAP, half), corner(half, half), 2)           -- street side, right of the gate

	for _, d in ipairs(plot:GetChildren()) do
		if d:IsA("BasePart") and (d.Name == "FenceRail" or d.Name == "FencePost") then
			d.Transparency = 1
		end
	end

	-- A small group by the gate, inside the fence, off the yard's middle.
	local sled = corner(half - 4, half - 3)
	Dressing.place(folder, "SM_Sled", sled, math.atan2(front.X, front.Z) + 0.4, 1.4)
	Dressing.place(folder, "SM_Snowball_Pile", corner(half - 6.5, half - 2.5), 0, 1.6)
end

-- Pines in clumps of different heights: never one size, never in a row.
local function clump(parent: Instance, x: number, z: number, seed: number, count: number)
	local rng = Random.new(seed)
	for i = 1, count do
		local angle = rng:NextNumber() * math.pi * 2
		local r = if i == 1 then 0 else rng:NextNumber(7, 13)
		local at = onSurface(x + math.cos(angle) * r, z + math.sin(angle) * r)
		local name = if rng:NextNumber() < 0.6 then "SM_Pine_Plain" else "SM_Pine_Snowy_Small"
		local height = if i == 1 then rng:NextNumber(34, 40) else rng:NextNumber(24, 32)
		Dressing.place(parent, name, at, rng:NextNumber() * math.pi * 2, height, "Pine")
	end
	local rockAt = onSurface(x + rng:NextNumber(-6, 6), z + rng:NextNumber(-6, 6))
	Dressing.place(parent, "SM_Rock_Snowy_Large", rockAt, rng:NextNumber() * math.pi * 2, rng:NextNumber(2.4, 3.6), "Rock")
end

-- THE SAMPLE: the equipment shop, two plots, a market corner on the main road,
-- and the trees around the shop. Judged before the rest of the hub is dressed.
function Dressing.build(parent: Instance)
	table.clear(treeSpots)
	if not library() then
		warn("Dressing: no ServerStorage.AssetLibrary; the map stays graybox")
		return
	end
	local village = parent:FindFirstChild("Village")
	local plots = parent:FindFirstChild("SanctuaryPlots")
	if not village or not plots then
		return
	end

	dressBuilding(village:FindFirstChild("EquipmentShop") :: Model?, "SM_Workshop", 28)
	-- The sample proved the fence on Plot_1 and Plot_2; every plot gets it.
	for _, plot in ipairs(plots:GetChildren()) do
		if plot:IsA("Model") then
			dressPlot(plot)
		end
	end

	local props = Instance.new("Folder")
	props.Name = "HubDressing"
	props.Parent = village

	-- Market corner: a sweets stall and a cocoa stand where the main road
	-- leaves the plaza, facing the road, out of the walking lane.
	Dressing.place(props, "SM_Market_Stall_Sweets", onSurface(-52, -26), 0, 10, "SweetsStall")
	Dressing.place(props, "SM_Cocoa_Stand", onSurface(-52, 30), math.pi, 8, "CocoaStand")

	-- Trees frame the equipment shop from behind and between the shops; none
	-- stand in front of a door, a road or a sanctuary yard.
	clump(props, -96, -76, 11, 3)
	clump(props, -111, -58, 12, 2)
	clump(props, -122, -84, 13, 2)

	-- The other buildings take pack houses: a cottage sells, a log cabin
	-- trades tokens, the big cottage is the lodge on its terrace.
	dressBuilding(village:FindFirstChild("SellStation") :: Model?, "SM_House_Cottage", 24)
	dressBuilding(village:FindFirstChild("TokenShop") :: Model?, "SM_House_Cabin", 22)
	dressBuilding(village:FindFirstChild("Lodge") :: Model?, "SM_House_Cottage", 32)

	-- The full hub pass (plaza, lamps, gates, groves, cliffs, light).
	require(script.Parent.Hub).build(parent, Dressing.place)
end

return Dressing
