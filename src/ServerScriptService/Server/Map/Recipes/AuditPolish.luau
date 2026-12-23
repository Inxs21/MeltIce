--!strict
-- Recipes.AuditPolish
-- Phase 1 & Phase 2 map audit remediation:
--   Phase 1 (Safety & Collisions):
--     * Solid rail colliders on Bridge_PortalPoint + Island_PortalPoint rim
--     * Glacier Caves open south & east rim parapet + solid guard colliders
--     * Sanctuary Horseshoe outer cliff perimeter colliders (prevents jump-clip)
--     * Floating/orphaned prop cleanup (FallPool, GateSpur, RampFence, CliffBoulders)
--     * Box CollisionFidelity on collidable prop MeshParts
--   Phase 2 (Hub Cleanup, Sightlines & Cozy Winter Lighting):
--     * Delete blank abandoned shop/gate signboards & hardware
--     * Clear spawn-vista blocking banners & walkway snowdrifts
--     * Remove duplicate stacked Village.LampPost/LampHead overlapping SM_Lamp_Post
--     * Replace warped hourglass PortalRoad ice arch with cozy stone & timber arch
--     * Tune FloatingSigns distances/positions & remove gate-overlapping duplicates
--     * Brighten Lighting/Atmosphere to crisp, vibrant enchanted winter twilight

local Lighting = game:GetService("Lighting")

local AuditPolish = {}

local STONE      = Color3.fromRGB(148, 146, 186)
local STONE_DARK = Color3.fromRGB(108, 106, 148)
local WOOD_DARK  = Color3.fromRGB(82, 54, 40)
local WOOD_WARM  = Color3.fromRGB(118, 76, 52)
local SNOW       = Color3.fromRGB(240, 246, 255)
local ICE_BLUE   = Color3.fromRGB(128, 218, 255)
local CYAN_GLOW  = Color3.fromRGB(108, 238, 255)

local function makeBox(parent: Instance, name: string, cf: CFrame, size: Vector3, color: Color3, mat: Enum.Material?, tr: number?, collide: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = collide == true
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = (tr or 0) < 0.5 and size.Y >= 5
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Transparency = tr or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function collider(parent: Instance, name: string, cf: CFrame, size: Vector3): Part
	return makeBox(parent, name, cf, size, STONE_DARK, Enum.Material.Plastic, 1, true)
end

---------------------------------------------------------------------------
-- Phase 1: Safety Colliders & Floating Prop Cleanup
---------------------------------------------------------------------------
local function buildSafetyColliders(folder: Folder)
	-- 1. Bridge_PortalPoint side rails (prevents walking off into World.Sea)
	for _, sx in ipairs({ -1, 1 }) do
		collider(folder, "PortalBridgeRailCollider", CFrame.new(sx * 13.8, 11, -296), Vector3.new(1.8, 10, 206))
	end

	-- 2. Island_PortalPoint perimeter rim colliders (keep south bridge mouth X=-14..14 open)
	collider(folder, "PortalIslandNorthRim", CFrame.new(0, 12, -610), Vector3.new(260, 14, 4))
	collider(folder, "PortalIslandWestRim",  CFrame.new(-128, 12, -500), Vector3.new(4, 14, 224))
	collider(folder, "PortalIslandEastRim",  CFrame.new(128, 12, -500), Vector3.new(4, 14, 224))
	collider(folder, "PortalIslandSouthL",   CFrame.new(-71, 12, -392), Vector3.new(112, 14, 4))
	collider(folder, "PortalIslandSouthR",   CFrame.new(71, 12, -392), Vector3.new(112, 14, 4))

	-- 3. Glacier Caves open south & east rim parapet + invisible guard wall (prevents 110-stud fall)
	local caveY = 117
	collider(folder, "GlacierCavesSouthRim", CFrame.new(-270, caveY + 6, -540), Vector3.new(244, 14, 4))
	collider(folder, "GlacierCavesEastRim",  CFrame.new(-150, caveY + 6, -630), Vector3.new(4, 14, 184))
	-- Subtle visual snow-capped icy rocks along the south cave rim so the safety edge reads naturally
	local rng = Random.new(4412)
	for x = -380, -160, 22 do
		local h = rng:NextNumber(2.8, 4.4)
		local w = rng:NextNumber(9, 14)
		makeBox(folder, "CaveRimRock", CFrame.new(x, caveY + h * 0.45, -541.5) * CFrame.Angles(0, math.rad(rng:NextNumber(-14, 14)), 0),
			Vector3.new(w, h, 4.2), STONE, Enum.Material.Slate, 0, false)
		makeBox(folder, "CaveRimSnow", CFrame.new(x, caveY + h * 0.92, -541.5),
			Vector3.new(w * 0.88, 0.7, 3.8), SNOW, Enum.Material.Snow, 0, false)
	end

	-- 4. Sanctuary Horseshoe outer perimeter walls (blocks jumping over low 2.4-stud fences into cliffs)
	collider(folder, "SanctuaryWestOuterWall",  CFrame.new(-122.5, 21, 178), Vector3.new(3, 30, 246))
	collider(folder, "SanctuaryEastOuterWall",  CFrame.new(122.5, 21, 178),  Vector3.new(3, 30, 246))
	collider(folder, "SanctuarySouthOuterWall", CFrame.new(0, 21, 298.5),    Vector3.new(248, 30, 3))
end

local function cleanFloatingProps(map: Instance)
	local lakeArt = map:FindFirstChild("LakeArt")
	if lakeArt then
		for _, ch in ipairs(lakeArt:GetChildren()) do
			if ch.Name == "FallPool" then
				local p = if ch:IsA("Model") then ch:GetPivot().Position elseif ch:IsA("BasePart") then ch.Position else Vector3.zero
				if (p - Vector3.new(-200, 6.5, -188.3)).Magnitude < 12 then
					ch:Destroy()
				end
			elseif ch.Name == "RampFence" then
				local p = if ch:IsA("Model") then ch:GetPivot().Position elseif ch:IsA("BasePart") then ch.Position else Vector3.zero
				if (p - Vector3.new(-361.8, 50.3, -213.7)).Magnitude < 10 then
					ch:Destroy()
				end
			elseif ch.Name == "CliffBoulder" and ch:IsA("Model") and not ch:GetAttribute("AuditSeated") then
				ch:PivotTo(ch:GetPivot() * CFrame.new(0, -2.5, 0))
				ch:SetAttribute("AuditSeated", true)
			end
		end
	end

	local meadowArt = map:FindFirstChild("MeadowArt")
	if meadowArt then
		for _, ch in ipairs(meadowArt:GetChildren()) do
			if ch.Name == "GateSpur" then
				ch:Destroy()
			elseif ch.Name == "CliffBoulder" and ch:IsA("Model") and not ch:GetAttribute("AuditSeated") then
				ch:PivotTo(ch:GetPivot() * CFrame.new(0, -2.5, 0))
				ch:SetAttribute("AuditSeated", true)
			end
		end
	end

	-- Switch collidable MeshParts from Default to Box fidelity for cleaner physics & lower memory
	for _, d in ipairs(map:GetDescendants()) do
		if d:IsA("MeshPart") and d.CanCollide and d.CollisionFidelity == Enum.CollisionFidelity.Default then
			pcall(function()
				d.CollisionFidelity = Enum.CollisionFidelity.Box
			end)
		end
	end
end

---------------------------------------------------------------------------
-- Phase 2: Hub Sightline Cleanup, Blank Signboards, Portal Arch & Lighting
---------------------------------------------------------------------------
local function cleanHub(map: Instance, folder: Folder)
	local village = map:FindFirstChild("Village")
	if not village then
		return
	end

	-- 1. Remove blank abandoned legacy signboards & hardware
	local polish = village:FindFirstChild("HubPolish")
	if polish then
		local BLANK_BOARDS = {
			HangingSignFrame = true, HangingSignSnow = true,
			SignChain = true, SignBrace = true, SignArm = true,
			MeadowBoardFrame = true, MeadowBoardSnow = true,
		}
		for _, ch in ipairs(polish:GetChildren()) do
			if BLANK_BOARDS[ch.Name] then
				ch:Destroy()
			elseif ch:IsA("BasePart") and math.abs(ch.Position.X - 50) < 1.5 and math.abs(ch.Position.Z) <= 12 then
				-- Remove the 2 spawn-road foreground banners (X=50, Z=±7.8..10.4) blocking Plaza vista!
				local n = ch.Name
				if n == "Banner" or n == "BannerTrim" or n == "BannerEmblem" or n == "BannerRod"
					or n == "BannerArm" or n == "BannerPole" or n == "PoleFinial" or n == "PoleFoot" then
					ch:Destroy()
				end
			end
		end
	end

	-- Remove TokenShop blank grey Shop_Sign
	for _, d in ipairs(village:GetDescendants()) do
		if d:IsA("BasePart") and d.Name == "Shop_Sign" and (d.Position - Vector3.new(-136, 21.2, -32.9)).Magnitude < 6 then
			d:Destroy()
		end
	end

	-- 2. Remove snowdrifts encroaching directly onto the Spawn paving (X=45..82, |Z|<=11.5)
	for _, subName in ipairs({ "HubDetail", "HubOverhaul", "HubDressing2" }) do
		local sub = village:FindFirstChild(subName)
		if sub then
			for _, ch in ipairs(sub:GetChildren()) do
				if ch.Name == "Shoulder" and ch:IsA("Model") then
					local p = ch:GetPivot().Position
					if p.X >= 45 and p.X <= 82 and math.abs(p.Z) <= 11.5 then
						ch:Destroy()
					end
				end
			end
		end
	end

	-- 3. Remove duplicate wooden Village.LampPost/LampHead and HubDetail.RoadLantern overlapping SM_Lamp_Post
	local meshLampPositions: { Vector3 } = {}
	for _, d in ipairs(village:GetDescendants()) do
		if d:IsA("BasePart") and d.Name == "SM_Lamp_Post" then
			table.insert(meshLampPositions, d.Position)
		end
	end
	for _, ch in ipairs(village:GetChildren()) do
		if ch:IsA("BasePart") and (ch.Name == "LampPost" or ch.Name == "LampHead") then
			for _, mp in ipairs(meshLampPositions) do
				if Vector3.new(ch.Position.X - mp.X, 0, ch.Position.Z - mp.Z).Magnitude < 4.5 then
					ch:Destroy()
					break
				end
			end
		end
	end
	local hubDetail = village:FindFirstChild("HubDetail")
	if hubDetail then
		for _, ch in ipairs(hubDetail:GetChildren()) do
			if ch.Name == "RoadLantern" and ch:IsA("Model") then
				local p = ch:GetPivot().Position
				for _, mp in ipairs(meshLampPositions) do
					if Vector3.new(p.X - mp.X, 0, p.Z - mp.Z).Magnitude < 6.0 then
						ch:Destroy()
						break
					end
				end
			end
		end
	end

	-- 4. Replace warped hourglass HERO_04_LargeIceArch over PortalRoad with a cohesive Timber & Stone Arch
	for _, d in ipairs(village:GetDescendants()) do
		if d:IsA("Model") and d.Name == "PortalArch" then
			d:Destroy()
		end
	end
	local archZ = -58
	local archY = 7
	for _, sx in ipairs({ -1, 1 }) do
		local x = sx * 12.5
		makeBox(folder, "PortalArchPlinth", CFrame.new(x, archY + 2.5, archZ), Vector3.new(4.8, 5, 4.8), STONE_DARK, Enum.Material.Slate, 0, true)
		makeBox(folder, "PortalArchPillar", CFrame.new(x, archY + 12, archZ), Vector3.new(3.4, 15, 3.4), WOOD_DARK, Enum.Material.Wood, 0, true)
		makeBox(folder, "PortalArchBrace", CFrame.new(x - sx * 2.2, archY + 17.5, archZ) * CFrame.Angles(0, 0, math.rad(sx * 38)), Vector3.new(1.4, 5.5, 1.8), WOOD_WARM, Enum.Material.Wood, 0, false)
		makeBox(folder, "PortalArchCrystal", CFrame.new(x, archY + 22.8, archZ) * CFrame.Angles(0, math.rad(45), 0), Vector3.new(2.2, 4.2, 2.2), ICE_BLUE, Enum.Material.Glass, 0.2, false)
	end
	-- Timber lintel & snow-covered pitched gable roof
	makeBox(folder, "PortalArchBeam", CFrame.new(0, archY + 20.4, archZ), Vector3.new(29, 2.6, 3.8), WOOD_DARK, Enum.Material.Wood, 0, false)
	makeBox(folder, "PortalArchTrim", CFrame.new(0, archY + 20.4, archZ), Vector3.new(24, 0.8, 4.2), CYAN_GLOW, Enum.Material.Neon, 0.2, false)
	makeBox(folder, "PortalArchRoofL", CFrame.new(-7.5, archY + 23.2, archZ) * CFrame.Angles(0, 0, math.rad(14)), Vector3.new(16, 1.4, 5.4), SNOW, Enum.Material.Snow, 0, false)
	makeBox(folder, "PortalArchRoofR", CFrame.new(7.5, archY + 23.2, archZ) * CFrame.Angles(0, 0, math.rad(-14)), Vector3.new(16, 1.4, 5.4), SNOW, Enum.Material.Snow, 0, false)

	-- 5. Polish live FloatingSigns positions & visibility distances
	local signs = map:FindFirstChild("FloatingSigns")
	if signs then
		local REMOVE_REDUNDANT = {
			FloatingSign_FROSTYSDEN = true,
			FloatingSign_FROZENLAKE = true,
		}
		for _, s in ipairs(signs:GetChildren()) do
			if REMOVE_REDUNDANT[s.Name] then
				s:Destroy()
			elseif s:IsA("BasePart") then
				local bb = s:FindFirstChildOfClass("BillboardGui")
				if bb then
					bb.MaxDistance = math.min(bb.MaxDistance, 130)
				end
				if s.Name == "FloatingSign_SANCTUARY" then
					-- Center above the Sanctuary bridge with 82-stud range so it clears the left HUD at Spawn
					s.Position = Vector3.new(0, 22, 66)
					if bb then
						bb.MaxDistance = 82
					end
				elseif s.Name == "FloatingSign_SNOWYMEADOW" then
					-- Lift cleanly above the Meadow Gate arch & string lights
					s.Position = Vector3.new(s.Position.X, 39, s.Position.Z)
				elseif s.Name == "FloatingSign_GLACIERCAVES" then
					s.Position = Vector3.new(s.Position.X, s.Position.Y + 6, s.Position.Z)
				end
			end
		end
	end
end

---------------------------------------------------------------------------
-- Cozy Enchanted Winter Lighting Polish
---------------------------------------------------------------------------
local function polishLighting()
	Lighting.ClockTime = 16.85
	Lighting.Brightness = 1.9
	Lighting.ExposureCompensation = 0.0
	Lighting.Ambient = Color3.fromRGB(132, 146, 180)
	Lighting.OutdoorAmbient = Color3.fromRGB(154, 170, 206)
	Lighting.EnvironmentDiffuseScale = 0.38

	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmo then
		atmo.Density = 0.24
		atmo.Offset = 0.28
		atmo.Color = Color3.fromRGB(196, 214, 245)
		atmo.Decay = Color3.fromRGB(142, 146, 198)
		atmo.Haze = 1.0
	end

	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom then
		bloom.Intensity = 0.22
		bloom.Size = 22
		bloom.Threshold = 1.65
	end

	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		cc.Brightness = 0.0
		cc.Contrast = 0.08
		cc.Saturation = 0.10
	end
end

function AuditPolish.build(map: Instance)
	local existing = map:FindFirstChild("AuditPolish")
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "AuditPolish"
	folder.Parent = map

	buildSafetyColliders(folder)
	cleanFloatingProps(map)
	cleanHub(map, folder)
	polishLighting()
end

return AuditPolish
