--!strict
-- Recipes.GolemDen
-- Builds the enchanted Glacier Golem boss rig (~28 studs tall, fits cleanly in
-- default camera view) and transforms Golem's Hall into a natural glacier den:
--   * Open frosted glacier combat floor with inlaid cyan frost runes
--   * Perimeter glacier formations, frozen rock walls, enchanted crystal clusters,
--     icicle overhangs, and invisible rim colliders (wide openings to East Den
--     entrance and North Glacier Caves exit)
--   * Articulated Glacier Golem rig (Torso, MagicCore, Head, Left/Right Legs &
--     Arms, 4 progressively breakable translucent Ice Armor sections, and a
--     DormantShell frozen-rock mound for the awakening cutscene)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GuardianConfig = require(Shared.Config.GuardianConfig)

local GolemDen = {}

local TAU = math.pi * 2

-- Palette: low-poly winter glacier tones (opaque frosted rock + translucent ice + cyan glow)
local ROCK_DARK   = Color3.fromRGB(58, 76, 118)
local ROCK_MID    = Color3.fromRGB(78, 102, 148)
local ROCK_LIGHT  = Color3.fromRGB(108, 134, 182)
local FROST_SLAB  = Color3.fromRGB(154, 212, 248)
local ICE_BLUE    = Color3.fromRGB(96, 204, 255)
local ICE_DEEP    = Color3.fromRGB(54, 142, 224)
local SNOW        = Color3.fromRGB(238, 245, 255)
local SNOW_SHADE  = Color3.fromRGB(210, 224, 246)
local CORE_CYAN   = Color3.fromRGB(104, 242, 255)
local CORE_WHITE  = Color3.fromRGB(224, 253, 255)
local CRYSTAL_VIO = Color3.fromRGB(152, 132, 255)

local function makePart(parent: Instance, props: {
	name: string,
	cf: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	shape: Enum.PartType?,
	collide: boolean?,
	reflectance: number?,
	group: string?,
	armor: number?,
	isEye: boolean?,
	isCore: boolean?,
}): Part
	local p = Instance.new("Part")
	p.Name = props.name
	p.Anchored = true
	p.CanCollide = props.collide == true
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = (props.transparency or 0) < 0.5
	p.Size = props.size
	p.CFrame = props.cf
	p.Color = props.color
	p.Material = props.material or Enum.Material.SmoothPlastic
	p.Transparency = props.transparency or 0
	p.Reflectance = props.reflectance or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props.shape then
		p.Shape = props.shape
	end
	if props.group then
		p:SetAttribute("Group", props.group)
	end
	if props.armor then
		p:SetAttribute("ArmorSection", props.armor)
	end
	if props.isEye then
		p:SetAttribute("IsEye", true)
	end
	if props.isCore then
		p:SetAttribute("IsCore", true)
	end
	p.Parent = parent
	return p
end

---------------------------------------------------------------------------
-- 1. Enchanted Glacier Golem Rig (~28 studs tall, local -Z = front)
---------------------------------------------------------------------------
local function buildGolemRig(parent: Instance, g: GuardianConfig.Guardian): Model
	local existing = parent:FindFirstChild("GolemRig")
	if existing then
		existing:Destroy()
	end

	local model = Instance.new("Model")
	model.Name = "GolemRig"
	local o = CFrame.lookAt(g.bossPos, g.bossPos + g.bossLook)
	model.WorldPivot = o

	-- Helper for local offsets relative to ground pivot `o` (local -Z = front!)
	local function cf(x: number, y: number, z: number, rx: number?, ry: number?, rz: number?): CFrame
		return o * CFrame.new(x, y, z) * CFrame.Angles(math.rad(rx or 0), math.rad(ry or 0), math.rad(rz or 0))
	end

	-- === LEGS (chunky faceted glacier stone + frosted boots) ===
	for _, s in ipairs({ -1, 1 }) do
		local grp = if s < 0 then "LeftLeg" else "RightLeg"
		local x = s * 4.4
		-- Upper thigh
		makePart(model, { name = grp .. "_Thigh", cf = cf(x, 6.2, 0, 0, s * 6, s * -4), size = Vector3.new(4.8, 5.4, 5.0), color = ROCK_MID, material = Enum.Material.Slate, group = grp })
		-- Frosted knee cap
		makePart(model, { name = grp .. "_Knee", cf = cf(x, 5.2, -2.5, -12, 0, 0), size = Vector3.new(3.8, 2.8, 1.8), color = FROST_SLAB, material = Enum.Material.Ice, group = grp })
		-- Lower shin & heavy ice boot
		makePart(model, { name = grp .. "_Boot", cf = cf(x, 2.1, -0.4, 0, s * 8, 0), size = Vector3.new(5.4, 4.2, 6.4), color = ROCK_DARK, material = Enum.Material.Slate, group = grp })
		makePart(model, { name = grp .. "_BootFrost", cf = cf(x, 0.8, -1.2), size = Vector3.new(5.8, 1.6, 5.6), color = SNOW_SHADE, material = Enum.Material.Snow, group = grp })
	end

	-- === TORSO (pelvis + broad irregular glacier boulder chest + glowing cavity) ===
	makePart(model, { name = "Pelvis", cf = cf(0, 9.6, 0), size = Vector3.new(11.6, 3.6, 7.6), color = ROCK_DARK, material = Enum.Material.Slate, group = "Torso" })
	makePart(model, { name = "WaistIce", cf = cf(0, 11.4, -0.2), size = Vector3.new(10.2, 2.4, 6.8), color = ICE_DEEP, material = Enum.Material.Ice, group = "Torso" })
	-- Broad chest blocks flanking the central magical core cavity
	makePart(model, { name = "ChestBack", cf = cf(0, 16.4, 2.2), size = Vector3.new(15.6, 9.8, 5.2), color = ROCK_MID, material = Enum.Material.Slate, group = "Torso" })
	for _, s in ipairs({ -1, 1 }) do
		makePart(model, { name = "ChestPillar", cf = cf(s * 5.2, 16.6, -1.6, 0, s * -10, s * 6), size = Vector3.new(5.8, 9.4, 5.4), color = ROCK_LIGHT, material = Enum.Material.Slate, group = "Torso" })
		makePart(model, { name = "ChestSnow", cf = cf(s * 5.6, 21.3, -0.4, 0, 0, s * -12), size = Vector3.new(5.4, 1.4, 6.0), color = SNOW, material = Enum.Material.Snow, group = "Torso" })
		-- Subtle glowing cyan rune veins on outer chest flanks
		makePart(model, { name = "ChestRune", cf = cf(s * 8.1, 16.4, -1.2, 0, 0, s * 15), size = Vector3.new(0.4, 4.4, 1.1), color = CORE_CYAN, material = Enum.Material.Neon, group = "Torso", isCore = true })
	end
	makePart(model, { name = "ChestCollar", cf = cf(0, 20.8, -1.6, 12, 0, 0), size = Vector3.new(10.4, 2.4, 4.6), color = FROST_SLAB, material = Enum.Material.Ice, group = "Torso" })
	makePart(model, { name = "ChestLowerRim", cf = cf(0, 12.6, -2.4, -10, 0, 0), size = Vector3.new(9.0, 2.2, 4.0), color = ROCK_DARK, material = Enum.Material.Slate, group = "Torso" })

	-- === MAGICAL CHEST CORE (glowing faceted heart inside the chest cavity) ===
	local coreHeart = makePart(model, {
		name = "MagicCoreHeart",
		cf = cf(0, 16.4, -2.8, 0, 0, 45),
		size = Vector3.new(3.8, 3.8, 3.8),
		color = CORE_WHITE,
		material = Enum.Material.Neon,
		group = "MagicCore",
		isCore = true,
	})
	local coreLight = Instance.new("PointLight")
	coreLight.Name = "CoreLight"
	coreLight.Color = CORE_CYAN
	coreLight.Range = 28
	coreLight.Brightness = 2.6
	coreLight.Parent = coreHeart
	-- Outer glowing cyan crystal cage around the core
	makePart(model, { name = "MagicCoreAura", cf = cf(0, 16.4, -2.8, 45, 45, 0), size = Vector3.new(4.8, 4.8, 4.8), color = CORE_CYAN, material = Enum.Material.Glass, transparency = 0.28, reflectance = 0.25, group = "MagicCore", isCore = true })
	makePart(model, { name = "MagicCoreRingA", cf = cf(0, 16.4, -3.5, 0, 0, 30), size = Vector3.new(5.8, 0.55, 0.55), color = CORE_CYAN, material = Enum.Material.Neon, group = "MagicCore", isCore = true })
	makePart(model, { name = "MagicCoreRingB", cf = cf(0, 16.4, -3.5, 0, 0, -30), size = Vector3.new(5.8, 0.55, 0.55), color = CORE_CYAN, material = Enum.Material.Neon, group = "MagicCore", isCore = true })

	-- === HEAD (chiseled frosted glacier helm + glowing icy blue eyes) ===
	makePart(model, { name = "HeadCore", cf = cf(0, 23.4, -0.8), size = Vector3.new(6.4, 5.2, 6.2), color = ROCK_MID, material = Enum.Material.Slate, group = "Head" })
	makePart(model, { name = "HeadBrow", cf = cf(0, 25.4, -2.2, 16, 0, 0), size = Vector3.new(7.2, 1.8, 4.2), color = FROST_SLAB, material = Enum.Material.Ice, group = "Head" })
	makePart(model, { name = "HeadSnowCap", cf = cf(0, 26.3, -0.6), size = Vector3.new(6.6, 1.1, 6.2), color = SNOW, material = Enum.Material.Snow, group = "Head" })
	makePart(model, { name = "HeadJaw", cf = cf(0, 21.4, -2.2, -10, 0, 0), size = Vector3.new(5.6, 1.8, 3.8), color = ROCK_DARK, material = Enum.Material.Slate, group = "Head" })
	for _, s in ipairs({ -1, 1 }) do
		makePart(model, { name = if s < 0 then "LeftEye" else "RightEye", cf = cf(s * 1.65, 23.8, -3.95, 0, 0, s * -12), size = Vector3.new(1.75, 0.95, 0.45), color = CORE_CYAN, material = Enum.Material.Neon, group = "Head", isEye = true })
		makePart(model, { name = "CheekPlate", cf = cf(s * 3.1, 22.8, -2.2, 0, s * 18, 0), size = Vector3.new(1.6, 2.8, 3.0), color = ICE_DEEP, material = Enum.Material.Ice, group = "Head" })
	end

	-- === MASSIVE ARMS (distinctive broad-shouldered guardian silhouette) ===
	for _, s in ipairs({ -1, 1 }) do
		local grp = if s < 0 then "LeftArm" else "RightArm"
		local sx = s * 10.6
		-- Massive glacier boulder shoulder
		makePart(model, { name = grp .. "_Shoulder", cf = cf(sx, 19.4, 0, 0, s * -8, s * -14), size = Vector3.new(6.8, 6.4, 7.0), color = ROCK_LIGHT, material = Enum.Material.Slate, group = grp })
		makePart(model, { name = grp .. "_ShoulderSnow", cf = cf(sx, 22.6, 0, 0, 0, s * -14), size = Vector3.new(6.6, 1.3, 6.4), color = SNOW, material = Enum.Material.Snow, group = grp })
		-- Upper arm
		makePart(model, { name = grp .. "_Upper", cf = cf(s * 11.4, 14.4, -0.4, 6, 0, s * -6), size = Vector3.new(4.8, 6.2, 5.0), color = ROCK_DARK, material = Enum.Material.Slate, group = grp })
		-- Oversized chunky glacier forearm & fist
		makePart(model, { name = grp .. "_Forearm", cf = cf(s * 11.6, 9.2, -1.8, 16, 0, s * 5), size = Vector3.new(6.4, 7.2, 6.6), color = ICE_DEEP, material = Enum.Material.Ice, group = grp })
		makePart(model, { name = grp .. "_Fist", cf = cf(s * 11.4, 5.4, -2.6, 8, 0, 0), size = Vector3.new(7.0, 4.4, 7.2), color = FROST_SLAB, material = Enum.Material.Ice, group = grp })
		-- Cyan energy knuckle band
		makePart(model, { name = grp .. "_Rune", cf = cf(s * 11.6, 8.8, -5.1), size = Vector3.new(4.2, 0.75, 0.5), color = CORE_CYAN, material = Enum.Material.Neon, group = grp, isCore = true })
	end

	-- === 4 BREAKABLE ICE ARMOR SECTIONS (translucent blue glacier crystals) ===
	-- Section 1 (breaks at 80% HP): Left Gauntlet & Shoulder Glacier Armor
	makePart(model, { name = "Armor1_Pauldron", cf = cf(-11.4, 21.2, -0.6, 8, -14, -22), size = Vector3.new(7.4, 5.2, 7.8), color = ICE_BLUE, material = Enum.Material.Glass, transparency = 0.22, reflectance = 0.2, group = "LeftArm", armor = 1 })
	makePart(model, { name = "Armor1_SpikeA", cf = cf(-13.8, 24.4, 0.4, -10, 0, 28), size = Vector3.new(2.2, 6.4, 2.2), color = CORE_CYAN, material = Enum.Material.Glass, transparency = 0.18, reflectance = 0.25, group = "LeftArm", armor = 1 })
	makePart(model, { name = "Armor1_SpikeB", cf = cf(-11.6, 24.0, 2.4, -22, 12, 14), size = Vector3.new(1.8, 4.8, 1.8), color = ICE_BLUE, material = Enum.Material.Glass, transparency = 0.2, group = "LeftArm", armor = 1 })
	makePart(model, { name = "Armor1_Gauntlet", cf = cf(-12.2, 8.2, -2.2, 14, -10, 8), size = Vector3.new(7.8, 8.4, 7.8), color = ICE_BLUE, material = Enum.Material.Glass, transparency = 0.24, reflectance = 0.2, group = "LeftArm", armor = 1 })
	makePart(model, { name = "Armor1_Claw", cf = cf(-14.6, 9.6, -2.4, 0, 0, 38), size = Vector3.new(1.8, 5.2, 2.2), color = FROST_SLAB, material = Enum.Material.Ice, group = "LeftArm", armor = 1 })

	-- Section 2 (breaks at 60% HP): Right Gauntlet & Shoulder Glacier Armor
	makePart(model, { name = "Armor2_Pauldron", cf = cf(11.4, 21.2, -0.6, 8, 14, 22), size = Vector3.new(7.4, 5.2, 7.8), color = ICE_BLUE, material = Enum.Material.Glass, transparency = 0.22, reflectance = 0.2, group = "RightArm", armor = 2 })
	makePart(model, { name = "Armor2_SpikeA", cf = cf(13.8, 24.4, 0.4, -10, 0, -28), size = Vector3.new(2.2, 6.4, 2.2), color = CORE_CYAN, material = Enum.Material.Glass, transparency = 0.18, reflectance = 0.25, group = "RightArm", armor = 2 })
	makePart(model, { name = "Armor2_SpikeB", cf = cf(11.6, 24.0, 2.4, -22, -12, -14), size = Vector3.new(1.8, 4.8, 1.8), color = ICE_BLUE, material = Enum.Material.Glass, transparency = 0.2, group = "RightArm", armor = 2 })
	makePart(model, { name = "Armor2_Gauntlet", cf = cf(12.2, 8.2, -2.2, 14, 10, -8), size = Vector3.new(7.8, 8.4, 7.8), color = ICE_BLUE, material = Enum.Material.Glass, transparency = 0.24, reflectance = 0.2, group = "RightArm", armor = 2 })
	makePart(model, { name = "Armor2_Claw", cf = cf(14.6, 9.6, -2.4, 0, 0, -38), size = Vector3.new(1.8, 5.2, 2.2), color = FROST_SLAB, material = Enum.Material.Ice, group = "RightArm", armor = 2 })

	-- Section 3 (breaks at 40% HP): Chest Glacier Shield guarding the MagicCore
	makePart(model, { name = "Armor3_ChestLeft", cf = cf(-3.6, 16.4, -4.6, 6, -18, 12), size = Vector3.new(5.6, 8.4, 2.4), color = ICE_BLUE, material = Enum.Material.Glass, transparency = 0.22, reflectance = 0.24, group = "Torso", armor = 3 })
	makePart(model, { name = "Armor3_ChestRight", cf = cf(3.6, 16.4, -4.6, 6, 18, -12), size = Vector3.new(5.6, 8.4, 2.4), color = ICE_BLUE, material = Enum.Material.Glass, transparency = 0.22, reflectance = 0.24, group = "Torso", armor = 3 })
	makePart(model, { name = "Armor3_CenterBar", cf = cf(0, 16.4, -5.2, 0, 0, 45), size = Vector3.new(4.2, 4.2, 1.6), color = FROST_SLAB, material = Enum.Material.Glass, transparency = 0.34, group = "Torso", armor = 3 })
	makePart(model, { name = "Armor3_Belt", cf = cf(0, 11.4, -4.4, -14, 0, 0), size = Vector3.new(11.4, 3.0, 2.4), color = ICE_DEEP, material = Enum.Material.Ice, group = "Torso", armor = 3 })

	-- Section 4 (breaks at 20% HP): Glacier Crown & Dorsal Ice Spires
	makePart(model, { name = "Armor4_CrownCenter", cf = cf(0, 28.4, 0.2, -16, 0, 0), size = Vector3.new(2.6, 6.8, 2.4), color = CORE_CYAN, material = Enum.Material.Glass, transparency = 0.16, reflectance = 0.25, group = "Head", armor = 4 })
	for _, s in ipairs({ -1, 1 }) do
		makePart(model, { name = "Armor4_CrownHorn", cf = cf(s * 2.8, 27.2, 0.4, -14, 0, s * -26), size = Vector3.new(1.8, 5.4, 1.8), color = ICE_BLUE, material = Enum.Material.Glass, transparency = 0.18, group = "Head", armor = 4 })
		makePart(model, { name = "Armor4_BackSpire", cf = cf(s * 4.4, 22.8, 5.2, -32, s * 10, s * -16), size = Vector3.new(3.2, 9.6, 3.2), color = ICE_BLUE, material = Enum.Material.Glass, transparency = 0.22, group = "Torso", armor = 4 })
	end
	makePart(model, { name = "Armor4_BackSpine", cf = cf(0, 21.8, 5.8, -36, 0, 0), size = Vector3.new(3.8, 10.8, 3.6), color = FROST_SLAB, material = Enum.Material.Ice, group = "Torso", armor = 4 })

	-- === DORMANT FROZEN ROCK SHELL (visible when Idle/Dormant before cutscene) ===
	makePart(model, { name = "Dormant_MoundFront", cf = cf(0, 5.5, -5.8, 22, 0, 0), size = Vector3.new(16.5, 11.5, 6.5), color = ROCK_DARK, material = Enum.Material.Slate, group = "Dormant" })
	makePart(model, { name = "Dormant_MoundLeft", cf = cf(-10.5, 6.2, -1.0, 8, -26, -18), size = Vector3.new(10.5, 13.0, 12.5), color = ROCK_MID, material = Enum.Material.Slate, group = "Dormant" })
	makePart(model, { name = "Dormant_MoundRight", cf = cf(10.5, 6.2, -1.0, 8, 26, 18), size = Vector3.new(10.5, 13.0, 12.5), color = ROCK_MID, material = Enum.Material.Slate, group = "Dormant" })
	makePart(model, { name = "Dormant_CapIce", cf = cf(0, 12.2, -1.4, 14, 8, -6), size = Vector3.new(18.0, 5.2, 13.5), color = FROST_SLAB, material = Enum.Material.Ice, group = "Dormant" })
	makePart(model, { name = "Dormant_SnowDrift", cf = cf(0, 14.4, -1.0, 10, 0, 0), size = Vector3.new(15.5, 2.2, 11.5), color = SNOW, material = Enum.Material.Snow, group = "Dormant" })
	makePart(model, { name = "Dormant_IceShardL", cf = cf(-6.2, 15.8, -3.2, 18, 0, 24), size = Vector3.new(3.0, 7.6, 2.8), color = ICE_BLUE, material = Enum.Material.Glass, transparency = 0.22, group = "Dormant" })
	makePart(model, { name = "Dormant_IceShardR", cf = cf(6.2, 15.4, -2.6, 16, 0, -22), size = Vector3.new(3.2, 8.2, 2.8), color = ICE_BLUE, material = Enum.Material.Glass, transparency = 0.22, group = "Dormant" })

	model.Parent = parent
	return model
end

---------------------------------------------------------------------------
-- 2. Golem's Hall Glacier Den Environment
---------------------------------------------------------------------------
local function buildDenArt(parent: Instance, g: GuardianConfig.Guardian)
	local existing = parent:FindFirstChild("GolemDenArt")
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "GolemDenArt"

	local c = g.arenaCenter
	local Y = g.arenaY
	local rng = Random.new(9187)

	-- Wide open glacier combat floor (flush, zero trip hazards)
	local function disc(r: number, dy: number, color: Color3, mat: Enum.Material, name: string, tr: number?)
		makePart(folder, {
			name = name,
			cf = CFrame.new(c.X, Y + dy, c.Z) * CFrame.Angles(0, 0, math.pi / 2),
			size = Vector3.new(0.16, r * 2, r * 2),
			color = color,
			material = mat,
			shape = Enum.PartType.Cylinder,
			transparency = tr or 0,
		})
	end
	disc(68, 0.04, SNOW_SHADE, Enum.Material.Snow, "GlacierFloorRim")
	disc(60, 0.08, Color3.fromRGB(186, 224, 250), Enum.Material.Ice, "GlacierFloorIce")
	disc(44, 0.11, Color3.fromRGB(164, 214, 248), Enum.Material.SmoothPlastic, "GlacierFloorCore")

	-- Subtle inlaid glowing cyan frost rune octagon on the arena floor
	for i = 0, 7 do
		local a = (i / 8) * TAU
		local r = 34
		local mid = Vector3.new(c.X + math.cos(a) * r, Y + 0.14, c.Z + math.sin(a) * r)
		makePart(folder, {
			name = "FloorRuneSeg",
			cf = CFrame.new(mid) * CFrame.Angles(0, -a, 0),
			size = Vector3.new(0.9, 0.08, 26.5),
			color = CORE_CYAN,
			material = Enum.Material.Neon,
			transparency = 0.48,
		})
	end

	-- Opening angles to keep wide clear: East entrance (-406, -494) & North exit (-490, -627)
	-- Tightly bounded so the south cliff rim stays 100% sealed against accidental fall-offs.
	local eastAng = math.atan2(-494 - c.Z, -406 - c.X)
	local northAng = math.atan2(-627 - c.Z, -490 - c.X)
	local function angDiff(a: number, b: number): number
		return math.abs((a - b + math.pi) % TAU - math.pi)
	end
	local function inOpening(a: number, pad: number): boolean
		return angDiff(a, eastAng) < (0.24 + pad) or angDiff(a, northAng) < (0.22 + pad)
	end

	-- Perimeter frozen rock walls, towering glacier formations, enchanted crystals & icicles
	local wallCount = 32
	for k = 0, wallCount - 1 do
		local a = (k / wallCount) * TAU
		if not inOpening(a, 0) then
			local r = 70 + rng:NextNumber(-2, 4)
			local px = c.X + math.cos(a) * r
			local pz = c.Z + math.sin(a) * r
			local inward = CFrame.lookAt(Vector3.new(px, Y, pz), Vector3.new(c.X, Y, c.Z))

			-- Invisible smooth collider wall right inside the rock perimeter (fixed r=64.5 so seams overlap cleanly and players can never reach the cliff drop-off)
			local colX = c.X + math.cos(a) * 64.5
			local colZ = c.Z + math.sin(a) * 64.5
			local colInward = CFrame.lookAt(Vector3.new(colX, Y, colZ), Vector3.new(c.X, Y, c.Z))
			makePart(folder, {
				name = "DenRimCollider",
				cf = colInward * CFrame.new(0, 14, 0),
				size = Vector3.new(17, 28, 3.5),
				color = ROCK_DARK,
				transparency = 1,
				collide = true,
			})

			-- Layered frozen rock wall + towering translucent glacier formation
			local rockH = rng:NextNumber(22, 38)
			local rockW = rng:NextNumber(16, 24)
			makePart(folder, {
				name = "FrozenRockWall",
				cf = inward * CFrame.new(0, rockH * 0.45, -2) * CFrame.Angles(math.rad(rng:NextNumber(-8, 10)), math.rad(rng:NextNumber(-12, 12)), math.rad(rng:NextNumber(-6, 6))),
				size = Vector3.new(rockW, rockH, rng:NextNumber(11, 16)),
				color = if k % 2 == 0 then ROCK_DARK else ROCK_MID,
				material = Enum.Material.Slate,
			})
			-- Snow cap on rock wall
			makePart(folder, {
				name = "WallSnowCap",
				cf = inward * CFrame.new(0, rockH * 0.92, -2),
				size = Vector3.new(rockW * 0.92, 2.2, 11),
				color = SNOW,
				material = Enum.Material.Snow,
			})

			-- Translucent glacier ice monolith with tapered crystal peak rising behind every other rock
			if k % 2 == 0 then
				local glacH = rng:NextNumber(30, 46)
				local glacW = rng:NextNumber(10, 15)
				local glacCF = inward * CFrame.new(rng:NextNumber(-4, 4), glacH * 0.45, -6) * CFrame.Angles(math.rad(-10), math.rad(rng:NextNumber(-18, 18)), math.rad(rng:NextNumber(-8, 8)))
				makePart(folder, {
					name = "GlacierFormation",
					cf = glacCF,
					size = Vector3.new(glacW, glacH, rng:NextNumber(8, 11)),
					color = if k % 4 == 0 then ICE_BLUE else FROST_SLAB,
					material = Enum.Material.Glass,
					transparency = 0.24,
					reflectance = 0.18,
				})
				-- Tapered crystalline spire tip on top so monoliths read as jagged glacier peaks
				makePart(folder, {
					name = "GlacierPeakTip",
					cf = glacCF * CFrame.new(0, glacH * 0.56, 0) * CFrame.Angles(0, math.rad(45), math.rad(rng:NextNumber(-10, 10))),
					size = Vector3.new(glacW * 0.58, glacH * 0.34, glacW * 0.58),
					color = CORE_CYAN,
					material = Enum.Material.Glass,
					transparency = 0.22,
					reflectance = 0.24,
				})
			end

			-- Hanging icicle spurs high up on glacier overhangs (non-obstructing)
			if k % 3 == 0 then
				local overH = rng:NextNumber(26, 34)
				local brow = makePart(folder, {
					name = "GlacierOverhang",
					cf = inward * CFrame.new(0, overH, 5) * CFrame.Angles(math.rad(14), 0, 0),
					size = Vector3.new(14, 4, 11),
					color = FROST_SLAB,
					material = Enum.Material.Ice,
				})
				for j = -1, 1 do
					makePart(folder, {
						name = "HangingIcicle",
						cf = brow.CFrame * CFrame.new(j * 4, -5.2, 2.5),
						size = Vector3.new(1.4, rng:NextNumber(6.5, 10.5), 1.4),
						color = ICE_BLUE,
						material = Enum.Material.Glass,
						transparency = 0.18,
					})
				end
			end
		end
	end

	-- 8 Enchanted Glowing Crystal Clusters around the outer edge (atmospheric rim lighting)
	for i = 0, 7 do
		local a = (i / 8) * TAU + 0.22
		if not inOpening(a, 0.08) then
			local r = 64.5
			local base = Vector3.new(c.X + math.cos(a) * r, Y, c.Z + math.sin(a) * r)
			local inward = CFrame.lookAt(base, Vector3.new(c.X, Y, c.Z))
			local crystalCol = if i % 2 == 0 then CORE_CYAN else CRYSTAL_VIO

			local main = makePart(folder, {
				name = "EnchantedCrystal",
				cf = inward * CFrame.new(0, 6.2, 0) * CFrame.Angles(math.rad(10), 0, math.rad(rng:NextNumber(-12, 12))),
				size = Vector3.new(2.8, 13.5, 2.8),
				color = crystalCol,
				material = Enum.Material.Neon,
				transparency = 0.15,
			})
			makePart(folder, {
				name = "EnchantedCrystalSub",
				cf = inward * CFrame.new(2.8, 3.8, 0.6) * CFrame.Angles(math.rad(18), 0, math.rad(-24)),
				size = Vector3.new(2.0, 8.2, 2.0),
				color = ICE_BLUE,
				material = Enum.Material.Glass,
				transparency = 0.2,
			})
			makePart(folder, {
				name = "EnchantedCrystalSub",
				cf = inward * CFrame.new(-2.4, 3.2, -0.6) * CFrame.Angles(math.rad(-12), 0, math.rad(28)),
				size = Vector3.new(1.8, 7.0, 1.8),
				color = crystalCol,
				material = Enum.Material.Glass,
				transparency = 0.22,
			})
			local light = Instance.new("PointLight")
			light.Color = crystalCol
			light.Range = 36
			light.Brightness = 1.65
			light.Parent = main
		end
	end

	folder.Parent = parent
end

---------------------------------------------------------------------------
-- Cleanup old Golem stand-in & build new GolemRig + GolemDenArt
---------------------------------------------------------------------------
function GolemDen.build(map: Instance)
	local g = GuardianConfig.get("Golem")
	if not g then
		return
	end

	-- Remove the old oversized 90-stud graybox stand-in & its LakeArt stand-in pieces
	local ascent = map:FindFirstChild("Ascent")
	if ascent then
		local oldStandin = ascent:FindFirstChild("Golem_Standin")
		if oldStandin then
			oldStandin:Destroy()
		end
	end
	local lakeArt = map:FindFirstChild("LakeArt")
	if lakeArt then
		local OLD_GOLEM_PROPS = {
			GolemSpike = true, GolemCrown = true, GolemFist = true,
			GolemBack = true, GolemBrow = true, GolemMouth = true, GolemSnow = true,
			GolemLamp = true, ArenaRing = true, ArenaLamp = true,
		}
		for _, ch in ipairs(lakeArt:GetChildren()) do
			if OLD_GOLEM_PROPS[ch.Name] then
				ch:Destroy()
			else
				-- Also clear stray RimDrift/Undergrowth/ArenaLamp/SnowPatch sitting inside Golem's Hall floor
				local pos: Vector3? = nil
				if ch:IsA("BasePart") then
					pos = ch.Position
				elseif ch:IsA("Model") then
					pos = ch:GetPivot().Position
				end
				if pos and pos.Y >= 82 then
					local flatDist = Vector3.new(pos.X - g.arenaCenter.X, 0, pos.Z - g.arenaCenter.Z).Magnitude
					if flatDist < 66 then
						ch:Destroy()
					end
				end
			end
		end
	end

	buildDenArt(map, g)
	buildGolemRig(ascent or map, g)
end

return GolemDen
