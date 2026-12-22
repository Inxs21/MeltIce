--!strict
-- SanctuaryBorderService
-- Configuration-driven modular Sanctuary Border instantiation & live theme swapping.
-- Preserves Pad, Yard, Slots, Display (animals), ArrivalPoint, DoorPoint, SlotPrompt,
-- and dynamic NameSign text without rebuilding the plot or deleting original assets.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Config.SanctuaryBorderConfig)

local SanctuaryBorderService = {}

local BORDER_MODEL_NAME = "BorderThemeModel"
local ORIGINAL_NAMES = {
	FencePost = true,
	FenceRail = true,
	FenceSnow = true,
	PostSnow = true,
	GatePost = true,
	GatePostSnow = true,
	NameSign = true,
}

local function getAssetsRoot(): Folder?
	return ServerStorage:FindFirstChild("SanctuaryAssets") :: Folder?
end

-- Compute the plot's exact surface frame: origin at Pad top center, local -Z pointing toward street (DoorPoint).
local function getPlotFrame(plot: Model): CFrame?
	local pad = (plot.PrimaryPart or plot:FindFirstChild("Pad")) :: BasePart?
	if not pad then
		return nil
	end
	local surfaceY = pad.Position.Y + pad.Size.Y / 2
	local center = Vector3.new(pad.Position.X, surfaceY, pad.Position.Z)

	local door = plot:GetAttribute("DoorPoint")
	local frontDir = Vector3.new(0, 0, -1)
	if typeof(door) == "Vector3" then
		local v = Vector3.new(door.X - center.X, 0, door.Z - center.Z)
		if v.Magnitude > 0.1 then
			frontDir = v.Unit
		end
	end
	-- CFrame.lookAt(center, center + frontDir) puts local -Z along frontDir (street side)!
	return CFrame.lookAt(center, center + frontDir)
end

-- Read current sign text from existing NameSign so swapping themes preserves live owner text.
local function readSignText(plot: Model): string
	local sign = plot:FindFirstChild("NameSign")
	local board = sign and sign:FindFirstChild("Board")
	if board then
		local gui = board:FindFirstChildWhichIsA("SurfaceGui")
		local lbl = gui and gui:FindFirstChildWhichIsA("TextLabel")
		if lbl and lbl.Text ~= "" then
			return lbl.Text
		end
	end
	return "Empty Sanctuary"
end

-- Archive original graybox fence & sign cleanly into ServerStorage._OriginalPlotBackups (never deleted!).
local HORSESHOE_LEGACY_NAMES = {
	CornerPost = true,
	FenceLantern = true,
	LanternCap = true,
	LanternSnow = true,
	PlotCornerAccent = true,
	PlotCornerSnow = true,
}

local function stashOverlappingHorseshoePosts(frame: CFrame)
	local village = Workspace:FindFirstChild("Map") and Workspace.Map:FindFirstChild("Village")
	local hs = village and village:FindFirstChild("SanctuaryHorseshoe")
	local root = getAssetsRoot()
	if not hs or not root then
		return
	end
	local backups = root:FindFirstChild("_OriginalPlotBackups") :: Folder?
	if not backups then
		backups = Instance.new("Folder")
		backups.Name = "_OriginalPlotBackups"
		backups.Parent = root
	end
	local hsBackup = backups:FindFirstChild("_HorseshoeCornerPosts") :: Folder?
	if not hsBackup then
		hsBackup = Instance.new("Folder")
		hsBackup.Name = "_HorseshoeCornerPosts"
		hsBackup.Parent = backups
	end

	local c1 = (frame * CFrame.new(-15.0, 0, -15.0)).Position
	local c2 = (frame * CFrame.new( 15.0, 0, -15.0)).Position
	for _, child in ipairs(hs:GetChildren()) do
		if child:IsA("BasePart") and HORSESHOE_LEGACY_NAMES[child.Name] then
			local p = child.Position
			local d1 = math.sqrt((p.X - c1.X) ^ 2 + (p.Z - c1.Z) ^ 2)
			local d2 = math.sqrt((p.X - c2.X) ^ 2 + (p.Z - c2.Z) ^ 2)
			if d1 < 2.6 or d2 < 2.6 then
				child.Parent = hsBackup
			end
		end
	end
end

local function stashOriginalIfNeeded(plot: Model)
	local root = getAssetsRoot()
	if not root then
		return
	end
	local backups = root:FindFirstChild("_OriginalPlotBackups") :: Folder?
	if not backups then
		backups = Instance.new("Folder")
		backups.Name = "_OriginalPlotBackups"
		backups.Parent = root
	end
	if backups:FindFirstChild(plot.Name) then
		return
	end
	local plotBackup = Instance.new("Folder")
	plotBackup.Name = plot.Name
	plotBackup.Parent = backups

	for _, child in ipairs(plot:GetChildren()) do
		if ORIGINAL_NAMES[child.Name] then
			child.Parent = plotBackup
		end
	end
end

local function addPointLight(parent: BasePart, spec: Config.LightSpec, name: string)
	local att = Instance.new("Attachment")
	att.Name = name .. "_Att"
	att.Position = spec.offset
	att.Parent = parent

	local light = Instance.new("PointLight")
	light.Name = name
	light.Color = spec.color
	light.Range = spec.range
	light.Brightness = spec.brightness
	light.Shadows = false -- optimized for mobile & multi-plot performance
	light.Parent = att
end

local function addSparkles(parent: BasePart, spec: Config.SparkleSpec)
	local att = Instance.new("Attachment")
	att.Name = "SparkleAtt"
	att.Position = Vector3.new(0, parent.Size.Y * 0.25, 0)
	att.Parent = parent

	local pe = Instance.new("ParticleEmitter")
	pe.Name = "CrystalSparkles"
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(spec.colorStart, spec.colorEnd)
	pe.LightEmission = 0.85
	pe.LightInfluence = 0
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.25, spec.size),
		NumberSequenceKeypoint.new(0.75, spec.size * 0.75),
		NumberSequenceKeypoint.new(1, 0),
	})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.18, 0.12),
		NumberSequenceKeypoint.new(0.82, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Rate = spec.rate
	pe.Lifetime = NumberRange.new(spec.lifetimeMin, spec.lifetimeMax)
	pe.Speed = NumberRange.new(spec.speedMin, spec.speedMax)
	pe.SpreadAngle = Vector2.new(38, 38)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Drag = 1.2
	pe.RotSpeed = NumberRange.new(-90, 90)
	pe.Parent = att
end

local function tagPulseIfConfigured(part: MeshPart, shortName: string, theme: Config.ThemeSpec, phaseIndex: number)
	for _, p in ipairs(theme.pulses) do
		if p.target == shortName then
			part:SetAttribute("PulseBase", p.baseStrength)
			part:SetAttribute("PulseAmp", p.amplitude)
			part:SetAttribute("PulseSpeed", p.speed)
			part:SetAttribute("PulsePhase", phaseIndex * 0.55)
			CollectionService:AddTag(part, "SanctuaryPulse")
			return
		end
	end
end

-- Build simplified 5-box collision perimeter (exact 13-stud scaled centered gate opening; zero decorative collisions).
local function buildCollisionHull(parent: Instance, frame: CFrame)
	local S = Config.FIT_SCALE
	local H = Config.HALF_SPAN
	local G = Config.GATE_HALF
	local wallH = 3.55 * S
	local wallT = 1.55 * S
	local wingW = (H - G) + wallT * 0.5
	local wingCenterX = G + (H - G) * 0.5

	local boxes = {
		{ name = "Col_Rear",       cf = frame * CFrame.new(0, wallH / 2,  H),           size = Vector3.new(H * 2 + wallT, wallH, wallT) },
		{ name = "Col_Left",       cf = frame * CFrame.new(-H, wallH / 2, 0),           size = Vector3.new(wallT, wallH, H * 2 + wallT) },
		{ name = "Col_Right",      cf = frame * CFrame.new( H, wallH / 2, 0),           size = Vector3.new(wallT, wallH, H * 2 + wallT) },
		{ name = "Col_FrontLeft",  cf = frame * CFrame.new(-wingCenterX, wallH / 2, -H), size = Vector3.new(wingW, wallH, wallT) },
		{ name = "Col_FrontRight", cf = frame * CFrame.new( wingCenterX, wallH / 2, -H), size = Vector3.new(wingW, wallH, wallT) },
	}
	for _, b in ipairs(boxes) do
		local p = Instance.new("Part")
		p.Name = b.name
		p.Anchored = true
		p.CanCollide = true
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Transparency = 1
		p.Size = b.size
		p.CFrame = b.cf
		p.Parent = parent
	end
end

-- Build the compatible NameSign model wrapping the themed OwnerSign mesh + SurfaceGui Board.
local function buildThemedNameSign(plot: Model, frame: CFrame, theme: Config.ThemeSpec, templates: Folder, currentText: string)
	local oldSign = plot:FindFirstChild("NameSign")
	if oldSign then
		oldSign:Destroy()
	end

	local S = Config.FIT_SCALE
	local signOrigin = frame * CFrame.new(Config.SIGN_X, 0, Config.SIGN_Z)

	local signModel = Instance.new("Model")
	signModel.Name = "NameSign"

	local signTpl = templates:FindFirstChild("OwnerSign") :: MeshPart?
	if signTpl then
		local signMesh = signTpl:Clone()
		signMesh.Name = "OwnerSignMesh"
		signMesh.Size = signTpl.Size * S
		signMesh.PivotOffset = CFrame.new(signTpl.PivotOffset.Position * S)
		signMesh:PivotTo(signOrigin)
		signMesh.Parent = signModel
	end

	if theme.hasSignGem then
		local gemTpl = templates:FindFirstChild("SignGem") :: MeshPart?
		if gemTpl then
			local gemMesh = gemTpl:Clone()
			gemMesh.Name = "SignGem"
			gemMesh.Size = gemTpl.Size * S
			gemMesh.PivotOffset = CFrame.new(gemTpl.PivotOffset.Position * S)
			gemMesh:PivotTo(signOrigin)
			tagPulseIfConfigured(gemMesh, "SignGem", theme, 7)
			if theme.sparkles then
				addSparkles(gemMesh, theme.sparkles)
			end
			gemMesh.Parent = signModel
		end
	end

	-- Invisible SurfaceGui carrier aligned cleanly to the recessed front panel of OwnerSign
	local board = Instance.new("Part")
	board.Name = "Board"
	board.Anchored = true
	board.CanCollide = false
	board.CanQuery = false
	board.CanTouch = false
	board.CastShadow = false
	board.Transparency = 1
	board.Size = theme.signBoardSize * S
	board.CFrame = signOrigin * CFrame.new(theme.signBoardOffset * S)
	board.Parent = signModel

	local gui = Instance.new("SurfaceGui")
	gui.Name = "SignGui"
	gui.Face = Enum.NormalId.Front -- board local -Z points toward street (-Z is Enum.NormalId.Front in Roblox!)
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 36
	gui.LightInfluence = 0.15
	gui.AlwaysOnTop = false
	gui.Parent = board

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.06, 0)
	pad.PaddingRight = UDim.new(0.06, 0)
	pad.PaddingTop = UDim.new(0.10, 0)
	pad.PaddingBottom = UDim.new(0.10, 0)
	pad.Parent = gui

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextWrapped = true
	label.Text = currentText
	label.TextColor3 = theme.signTextColor
	label.TextStrokeColor3 = theme.signStrokeColor
	label.TextStrokeTransparency = 0.25
	label.Parent = gui

	signModel.Parent = plot
end

-- Apply any configured Sanctuary Border theme to a plot in-place without rebuilding the plot.
function SanctuaryBorderService.applyTheme(plot: Model, themeId: string): boolean
	local theme = Config.get(themeId)
	if not theme then
		warn(`[SanctuaryBorderService] Unknown theme '{themeId}'`)
		return false
	end
	local root = getAssetsRoot()
	local templates = root and root:FindFirstChild(theme.templateFolder) :: Folder?
	if not templates then
		warn(`[SanctuaryBorderService] Missing ServerStorage.SanctuaryAssets.{theme.templateFolder}`)
		return false
	end
	local frame = getPlotFrame(plot)
	if not frame then
		warn(`[SanctuaryBorderService] Plot '{plot.Name}' missing Pad PrimaryPart`)
		return false
	end

	-- Preserve live sign text & archive original graybox pieces (never destroyed!)
	local liveSignText = readSignText(plot)
	stashOriginalIfNeeded(plot)
	stashOverlappingHorseshoePosts(frame)

	local existing = plot:FindFirstChild(BORDER_MODEL_NAME)
	if existing then
		existing:Destroy()
	end

	local borderModel = Instance.new("Model")
	borderModel.Name = BORDER_MODEL_NAME

	local S = Config.FIT_SCALE
	local H = Config.HALF_SPAN
	local G = Config.GATE_HALF
	local MID_STEP = H * 0.5 -- 7.075 studs (4 spans/side)
	local FRONT_RAIL_X = (H + G) * 0.5
	local FRONT_SCALE_X = 2.38 / 2.10
	local PI = math.pi
	local HALF = PI * 0.5

	local phaseCounter = 0

	local function placePiece(tplName: string, instName: string, localX: number, localY: number, localZ: number, yawRad: number, scaleX: number?): MeshPart?
		local tpl = templates:FindFirstChild(tplName) :: MeshPart?
		if not tpl then
			return nil
		end
		local sx = scaleX or 1.0
		local clone = tpl:Clone()
		clone.Name = instName
		clone.Size = Vector3.new(tpl.Size.X * S * sx, tpl.Size.Y * S, tpl.Size.Z * S)
		local pOff = tpl.PivotOffset.Position
		clone.PivotOffset = CFrame.new(pOff.X * S * sx, pOff.Y * S, pOff.Z * S)
		local targetCF = frame * CFrame.new(localX, localY, localZ) * CFrame.Angles(0, yawRad, 0)
		clone:PivotTo(targetCF)
		phaseCounter += 1
		tagPulseIfConfigured(clone, tplName, theme, phaseCounter)
		clone.Parent = borderModel
		return clone
	end

	local function placePostGems(tag: string, lx: number, lz: number, yawA: number, yawB: number)
		if not theme.hasPostGems then
			return
		end
		placePiece("PostGem", `Gem_{tag}_A`, lx, 0, lz, yawA)
		placePiece("PostGem", `Gem_{tag}_B`, lx, 0, lz, yawB)
	end

	local function placeRail(tag: string, lx: number, lz: number, yaw: number, sx: number?)
		placePiece("FenceSegment", `Rail_{tag}`, lx, 0, lz, yaw, sx)
		if theme.hasRailGlow then
			placePiece("RailGlow", `RailGlow_{tag}`, lx, 0, lz, yaw, sx)
		end
	end

	local function placeLantern(tag: string, lx: number, ly: number, lz: number, yaw: number)
		placePiece("Lantern", `Lantern_{tag}`, lx, ly, lz, yaw)
		local glow = placePiece("LanternGlow", `LanternGlow_{tag}`, lx, ly, lz, yaw)
		if glow then
			addPointLight(glow, theme.lanternLight, `Pt_Lantern_{tag}`)
		end
	end

	local function placeFinial(tag: string, lx: number, ly: number, lz: number, yaw: number, addLight: boolean)
		local fin = placePiece("CrystalFinial", `Finial_{tag}`, lx, ly, lz, yaw)
		if fin then
			if addLight and theme.cornerLight then
				addPointLight(fin, theme.cornerLight, `Pt_Corner_{tag}`)
			end
			if theme.sparkles then
				addSparkles(fin, theme.sparkles)
			end
		end
	end

	local POST_TOP_Y = (1.00 / 0.28) * S -- exact top of corner & entrance posts (~3.37 studs)

	-- ---------------------------------------------------------------------
	-- 1. Four Outer Corners (zero overlap: centered at +-H = +-14.15 studs)
	--    Note on glTF X-mirror: PostCorner bezels sit on local -Z & +X, so
	--    rotating FL by -HALF puts bezels on -Z (front) & -X (left exterior)!
	-- ---------------------------------------------------------------------
	if theme.layoutStyle == "WoodlandCorner" then
		-- Woodland: Front outer corners use PostEntrance + Lantern; Rear outer corners use PostCorner
		local LANT_Y = (0.96 / 0.28) * S
		placePiece("PostEntrance", "Post_Corner_FL", -H, 0, -H, 0)
		placeLantern("FL", -H, LANT_Y, -H, 0)
		placePiece("PostEntrance", "Post_Corner_FR",  H, 0, -H, 0)
		placeLantern("FR",  H, LANT_Y, -H, 0)
		placePiece("PostCorner",   "Post_Corner_RR",  H, 0,  H, 0)
		placePiece("PostCorner",   "Post_Corner_RL", -H, 0,  H, 0)
		-- Inner gateposts
		placePiece("PostCorner",   "Post_Gate_L",    -G, 0, -H, 0)
		placePiece("PostCorner",   "Post_Gate_R",     G, 0, -H, 0)

	elseif theme.layoutStyle == "GlacierBracket" then
		-- GlacierIce: Front outer corners use PostEntrance (with forward bracket at -Z) + hanging Lantern + Finial on top!
		local LANT_Z_OFF = (-0.252 / 0.28) * S
		local LANT_Y = (0.785 / 0.28) * S
		local FRONT_FINIAL_Y = (1.18 / 0.28) * S
		placePiece("PostEntrance", "Post_Corner_FL", -H, 0, -H, 0)
		placeLantern("FL", -H, LANT_Y, -H + LANT_Z_OFF, 0)
		placeFinial("FL", -H, FRONT_FINIAL_Y, -H, 0, false) -- front corners already lit by warm lanterns!

		placePiece("PostEntrance", "Post_Corner_FR",  H, 0, -H, 0)
		placeLantern("FR",  H, LANT_Y, -H + LANT_Z_OFF, 0)
		placeFinial("FR",  H, FRONT_FINIAL_Y, -H, HALF, false)

		placePiece("PostCorner", "Post_Corner_RR",  H, 0,  H, PI)
		placeFinial("RR",  H, POST_TOP_Y,  H, PI, true)
		placePiece("PostCorner", "Post_Corner_RL", -H, 0,  H, -HALF)
		placeFinial("RL", -H, POST_TOP_Y,  H, -HALF, true)

		-- Inner gateposts
		placePiece("PostCorner", "Post_Gate_L", -G, 0, -H, 0)
		placePiece("PostCorner", "Post_Gate_R",  G, 0, -H, PI)

	else
		-- GateLantern (EnchantedIce & BlackIce):
		-- All 4 outer corners = PostCorner + dual exterior PostGems + CrystalFinial
		-- 2 inner entrance posts = PostEntrance + front/back PostGems + Lantern
		-- PostCorner has bezels at local -Z and +X (from Blender -Y and -X via glTF X-flip):
		--   FL (-H, -H) needs exterior bezels at -Z & -X -> yaw = +HALF (local +X -> -Z, local -Z -> -X!)
		--   FR (+H, -H) needs exterior bezels at -Z & +X -> yaw = 0     (local -Z -> -Z, local +X -> +X!)
		--   RR (+H, +H) needs exterior bezels at +Z & +X -> yaw = -HALF (local +X -> +Z, local -Z -> +X!)
		--   RL (-H, +H) needs exterior bezels at +Z & -X -> yaw = PI    (local -Z -> +Z, local +X -> -X!)
		local corners = {
			{ tag = "FL", x = -H, z = -H, postYaw =  HALF, gemA = 0,    gemB =  HALF },
			{ tag = "FR", x =  H, z = -H, postYaw =  0,    gemA = 0,    gemB = -HALF },
			{ tag = "RR", x =  H, z =  H, postYaw = -HALF, gemA = PI,   gemB = -HALF },
			{ tag = "RL", x = -H, z =  H, postYaw =  PI,   gemA = PI,   gemB =  HALF },
		}
		for _, c in ipairs(corners) do
			placePiece("PostCorner", `Post_Corner_{c.tag}`, c.x, 0, c.z, c.postYaw)
			placePostGems(`Corner_{c.tag}`, c.x, c.z, c.gemA, c.gemB)
			placeFinial(c.tag, c.x, POST_TOP_Y, c.z, c.postYaw, true)
		end

		-- Inner entrance gateposts with warm lanterns
		for _, g in ipairs({ { tag = "L", x = -G }, { tag = "R", x = G } }) do
			placePiece("PostEntrance", `Post_Gate_{g.tag}`, g.x, 0, -H, 0)
			placePostGems(`Gate_{g.tag}`, g.x, -H, 0, PI)
			placeLantern(`Gate_{g.tag}`, g.x, POST_TOP_Y, -H, 0)
		end
	end

	-- ---------------------------------------------------------------------
	-- 2. Rear Side: 3 Middle Posts + 4 Double-Rail Spans
	-- ---------------------------------------------------------------------
	for i, lx in ipairs({ -MID_STEP, 0, MID_STEP }) do
		local pyaw = if i % 2 == 1 then 0 else PI
		placePiece("PostMiddle", `Post_RearMid_{i}`, lx, 0, H, pyaw)
		placePostGems(`RearMid_{i}`, lx, H, 0, PI)
	end
	for i, lx in ipairs({ -H * 0.75, -H * 0.25, H * 0.25, H * 0.75 }) do
		local ryaw = if i % 2 == 1 then 0 else PI
		placeRail(`Rear_{i}`, lx, H, ryaw)
	end

	-- ---------------------------------------------------------------------
	-- 3. Left Side (-X): 3 Middle Posts + 4 Double-Rail Spans
	-- ---------------------------------------------------------------------
	for i, lz in ipairs({ -MID_STEP, 0, MID_STEP }) do
		local pyaw = if i % 2 == 1 then HALF else -HALF
		placePiece("PostMiddle", `Post_LeftMid_{i}`, -H, 0, lz, pyaw)
		placePostGems(`LeftMid_{i}`, -H, lz, HALF, -HALF)
	end
	for i, lz in ipairs({ -H * 0.75, -H * 0.25, H * 0.25, H * 0.75 }) do
		local ryaw = if i % 2 == 1 then HALF else -HALF
		placeRail(`Left_{i}`, -H, lz, ryaw)
	end

	-- ---------------------------------------------------------------------
	-- 4. Right Side (+X): 3 Middle Posts + 4 Double-Rail Spans
	-- ---------------------------------------------------------------------
	for i, lz in ipairs({ -MID_STEP, 0, MID_STEP }) do
		local pyaw = if i % 2 == 1 then -HALF else HALF
		placePiece("PostMiddle", `Post_RightMid_{i}`, H, 0, lz, pyaw)
		placePostGems(`RightMid_{i}`, H, lz, HALF, -HALF)
	end
	for i, lz in ipairs({ -H * 0.75, -H * 0.25, H * 0.25, H * 0.75 }) do
		local ryaw = if i % 2 == 1 then -HALF else HALF
		placeRail(`Right_{i}`, H, lz, ryaw)
	end

	-- ---------------------------------------------------------------------
	-- 5. Front Left & Right Wing Rails (2.38 m span -> scaleX = 2.38/2.10)
	-- ---------------------------------------------------------------------
	placeRail("FrontLeft",  -FRONT_RAIL_X, -H, 0,  FRONT_SCALE_X)
	placeRail("FrontRight",  FRONT_RAIL_X, -H, PI, FRONT_SCALE_X)

	-- ---------------------------------------------------------------------
	-- 6. Simplified 5-Box Collision Hull & Themed Dynamic Owner Sign
	-- ---------------------------------------------------------------------
	buildCollisionHull(borderModel, frame)
	borderModel.Parent = plot
	buildThemedNameSign(plot, frame, theme, templates, liveSignText)

	plot:SetAttribute("BorderTheme", theme.id)
	return true
end

function SanctuaryBorderService.getTheme(plot: Model): string
	local attr = plot:GetAttribute("BorderTheme")
	return if type(attr) == "string" then attr else "Original"
end

function SanctuaryBorderService.restoreOriginal(plot: Model): boolean
	local root = getAssetsRoot()
	local backups = root and root:FindFirstChild("_OriginalPlotBackups")
	local plotBackup = backups and backups:FindFirstChild(plot.Name)
	if not plotBackup then
		return false
	end
	local liveText = readSignText(plot)
	local border = plot:FindFirstChild(BORDER_MODEL_NAME)
	if border then border:Destroy() end
	local themedSign = plot:FindFirstChild("NameSign")
	if themedSign then themedSign:Destroy() end

	for _, child in ipairs(plotBackup:GetChildren()) do
		child.Parent = plot
	end
	plotBackup:Destroy()
	plot:SetAttribute("BorderTheme", nil)

	-- Restore live sign text onto original sign
	local sign = plot:FindFirstChild("NameSign")
	local board = sign and sign:FindFirstChild("Board")
	if board then
		for _, g in ipairs(board:GetChildren()) do
			if g:IsA("SurfaceGui") then
				local l = g:FindFirstChildWhichIsA("TextLabel")
				if l then l.Text = liveText end
			end
		end
	end
	return true
end

function SanctuaryBorderService.start()
	local map = Workspace:WaitForChild("Map")
	local plots = map:WaitForChild("SanctuaryPlots")
	-- Ensure any plots with a pre-assigned BorderTheme attribute have their themed border ready
	for _, plot in ipairs(plots:GetChildren()) do
		if plot:IsA("Model") then
			local themeId = plot:GetAttribute("BorderTheme")
			local resolved = if type(themeId) == "string" then themeId else Config.DEFAULT_THEME
			if not plot:FindFirstChild(BORDER_MODEL_NAME) then
				SanctuaryBorderService.applyTheme(plot, resolved)
			end
		end
	end
end

return SanctuaryBorderService
