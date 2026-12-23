--!strict
-- GuardianService
-- Server-authoritative guardian boss encounters (Frosty & Glacier Golem).
--
-- Flow:
--   1. Player pays coins at DenGate_<id> (ZoneService.unlockDen) — priced below
--      the heater tier needed to shatter the guardian's Ice Shield.
--   2. Walking into the Den triggers a dramatic awakening cutscene (player
--      frozen & invulnerable, TravelBlocked set, heater auto-equipped).
--   3. 3-phase combat loop:
--        HeatDodge -> BreakIce (Ice Shield + rotating frost beams + DPS check)
--        -> Exposed (melted/stunned, 1.75x damage) -> repeat until defeated.
--   4. Defeating the guardian permanently unlocks the next zone (FrozenLake /
--      GlacierCaves) and awards one-time bonus coins & Frost Tokens.
--   5. Failing to break the Ice Shield triggers Frost Nova (heals boss + hints
--      at the heater upgrade needed in the Shop).

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GuardianConfig = require(Shared.Config.GuardianConfig)
local ToolConfig = require(Shared.Config.ToolConfig)
local ZoneConfig = require(Shared.Config.ZoneConfig)
local Format = require(Shared.Util.Format)

local PlayerDataService = require(script.Parent.PlayerDataService)
local EconomyService = require(script.Parent.EconomyService)
local EquipmentService = require(script.Parent.EquipmentService)
local ZoneService = require(script.Parent.ZoneService)
local RemoteManager = require(script.Parent.Parent.RemoteManager)

local GuardianService = {}

type RigPart = {
	part: BasePart,
	localCF: CFrame, -- relative to basePivot
	baseSize: Vector3,
	baseColor: Color3,
	baseMaterial: Enum.Material,
	baseTransparency: number,
	isEye: boolean,
	isCore: boolean,
	group: string,
	armorSection: number?,
}

type FrozenPatch = {
	pos: Vector3,
	radius: number,
	expiresAt: number,
}

type Challenger = {
	player: Player,
	hp: number,
	inCutscene: boolean,
	cutsceneStarted: number,
	lastHit: number,
	melting: boolean,
	lastMeltTick: number,
	damageDealt: number,
}

type Encounter = {
	config: GuardianConfig.Guardian,
	model: Model,
	hitbox: Part,
	rematchPrompt: ProximityPrompt,
	basePivot: CFrame,
	rigParts: { RigPart },
	state: string, -- "Idle" | "Cutscene" | "HeatDodge" | "BreakIce" | "Exposed" | "Defeated"
	health: number,
	maxHealth: number,
	shield: number,
	maxShield: number,
	shieldTimeLeft: number,
	exposedTimeLeft: number,
	triggeredThresholds: { [number]: boolean },
	activeThresholdIndex: number?,
	challengers: { [Player]: Challenger },
	nextAttackAt: number,
	beamStartAngle: number,
	beamActiveAt: number,
	lastBeamCheck: number,
	currentYaw: number,
	animClock: number,
	defeatedAt: number,
	-- Glacier Golem specific dynamic state
	golemPos: Vector3,
	golemPose: string, -- "Dormant" | "Awakening" | "Walk" | "SlamWindup" | "SlamImpact" | "Throw" | "CoreCharge" | "Stagger" | "Defeat"
	golemPoseUntil: number,
	golemWalkCycle: number,
	golemMoveLockUntil: number,
	golemAttackIndex: number,
	golemRushTarget: Vector3?,
	golemRushUntil: number,
	golemNextTrailAt: number,
	brokenArmor: { [number]: boolean },
	frozenPatches: { FrozenPatch },
	coreLight: PointLight?,
}

local encounters: { [string]: Encounter } = {}
local playerEncounter: { [Player]: Encounter } = {}
local retreatCooldown: { [Player]: number } = {}
local seenCutsceneSession: { [Player]: { [string]: boolean } } = {}
local activeFolder: Folder

local function rootOf(player: Player): BasePart?
	local char = player.Character
	if not char then
		return nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return nil
	end
	return char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function fireGuardianEvent(player: Player, kind: string, guardianId: string, payload: any?)
	RemoteManager.event("GuardianEvent"):FireClient(player, kind, guardianId, payload)
end

local function broadcastEncounter(enc: Encounter, kind: string, payload: any?)
	local remote = RemoteManager.event("GuardianEvent")
	for player in pairs(enc.challengers) do
		if player.Parent then
			remote:FireClient(player, kind, enc.config.id, payload)
		end
	end
end

local function teleportPlayer(player: Player, pos: Vector3, lookAt: Vector3)
	local root = rootOf(player)
	if not root then
		return
	end
	local flat = Vector3.new(lookAt.X, pos.Y, lookAt.Z)
	if (flat - pos).Magnitude < 1 then
		flat = pos + Vector3.new(0, 0, 1)
	end
	root.CFrame = CFrame.lookAt(pos + Vector3.new(0, 3.5, 0), flat + Vector3.new(0, 3.5, 0))
	root.AssemblyLinearVelocity = Vector3.zero
end

local function equipHeaterInHand(player: Player)
	local char = player.Character
	if not char then
		return
	end
	if char:FindFirstChildOfClass("Tool") then
		return
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not backpack or not hum then
		return
	end
	local tool = backpack:FindFirstChildOfClass("Tool")
	if tool then
		hum:EquipTool(tool)
	end
end

local function upgradeHintPayload(player: Player, g: GuardianConfig.Guardian): { [string]: any }
	local current = EquipmentService.equippedTool(player)
	local rec = ToolConfig.get(g.recommendedToolId)
	local needsUpgrade = true
	if current and rec and current.meltPerSecond >= rec.meltPerSecond then
		needsUpgrade = false
	end
	return {
		needsUpgrade = needsUpgrade,
		currentTool = if current then current.name else "Hair Dryer",
		currentDps = if current then current.meltPerSecond else 10,
		recommendedTool = if rec then rec.name else "Heat Gun",
		recommendedPrice = if rec then rec.price else 1500,
		recommendedDps = if rec then rec.meltPerSecond else 60,
		guardianName = g.name,
	}
end

---------------------------------------------------------------------------
-- Rig collection & procedural animation (preserves original map parts)
---------------------------------------------------------------------------

local function collectRig(g: GuardianConfig.Guardian): (CFrame, { RigPart }, PointLight?)
	local basePivot = CFrame.lookAt(g.bossPos, g.bossPos + g.bossLook)
	local parts: { RigPart } = {}
	local seen: { [Instance]: boolean } = {}
	local coreLight: PointLight? = nil

	local function addPart(p: BasePart)
		if seen[p] then
			return
		end
		seen[p] = true
		local lower = p.Name:lower()
		local isEye = (p:GetAttribute("IsEye") == true) or lower == "frostyeye" or lower == "eyes" or lower == "frostyeyeshine"
		local isCore = (p:GetAttribute("IsCore") == true)
		local group = p:GetAttribute("Group")
		local armor = p:GetAttribute("ArmorSection")
		local cl = p:FindFirstChild("CoreLight")
		if cl and cl:IsA("PointLight") then
			coreLight = cl
		end
		table.insert(parts, {
			part = p,
			localCF = basePivot:ToObjectSpace(p.CFrame),
			baseSize = p.Size,
			baseColor = p.Color,
			baseMaterial = p.Material,
			baseTransparency = p.Transparency,
			isEye = isEye,
			isCore = isCore,
			group = if type(group) == "string" then group else "Body",
			armorSection = if type(armor) == "number" then armor else nil,
		})
	end

	local map = Workspace:FindFirstChild("Map")
	local ascent = map and map:FindFirstChild("Ascent")
	local standin = ascent and ascent:FindFirstChild(g.standinName)
	if standin then
		for _, desc in ipairs(standin:GetDescendants()) do
			if desc:IsA("BasePart") then
				addPart(desc)
			end
		end
	end

	local artFolder = map and map:FindFirstChild(g.artFolderName)
	if artFolder and g.artPrefix ~= "__NONE__" then
		for _, child in ipairs(artFolder:GetChildren()) do
			if child.Name:sub(1, #g.artPrefix) == g.artPrefix and not g.artExclude[child.Name] then
				if child:IsA("BasePart") then
					addPart(child)
				elseif child:IsA("Model") then
					for _, desc in ipairs(child:GetDescendants()) do
						if desc:IsA("BasePart") then
							addPart(desc)
						end
					end
				end
			end
		end
	end

	return basePivot, parts, coreLight
end

local function brokenArmorCount(enc: Encounter): number
	local n = 0
	for i = 1, 4 do
		if enc.brokenArmor[i] then
			n += 1
		end
	end
	return n
end

-- Articulated Glacier Golem animator: handles dormant crouch, walking leg/arm
-- swing, slam windup/impact, core charge, stagger, progressive armor cracking
-- & detachment, and core exposure glow!
local function applyGolemRig(enc: Encounter)
	local broken = brokenArmorCount(enc)
	local hpFrac = enc.health / math.max(1, enc.maxHealth)
	local pose = enc.golemPose
	local t = enc.animClock

	-- Golem shrinks subtly as chunky outer ice armor strips off (1.0 -> 0.82)
	local scale = 1.0 - broken * 0.045
	local sinkY = 0
	local torsoPitch = 0
	local leftArmPitch, rightArmPitch = 0, 0
	local leftArmRoll, rightArmRoll = 0, 0
	local leftLegPitch, rightLegPitch = 0, 0
	local showDormant = false
	local eyesLit = true
	local coreGlow = 2.4 + broken * 0.85
	local defeatFade = 0

	if pose == "Dormant" then
		showDormant = true
		sinkY = -6.8
		torsoPitch = 0.24
		leftArmPitch = -0.35
		rightArmPitch = -0.35
		eyesLit = false
		coreGlow = 0.15
	elseif pose == "Awakening" then
		local prog = math.clamp((t % 10), 0, 3.5)
		if prog < 1.8 then
			showDormant = true
			sinkY = -6.8 + math.sin(t * 28) * 0.25
			torsoPitch = 0.22
			eyesLit = prog > 0.9
			coreGlow = if prog > 0.9 then 3.5 else 0.2
		elseif prog < 2.45 then
			-- Rising & raising arms overhead for awakening slam
			local u = (prog - 1.8) / 0.65
			sinkY = -6.8 * (1 - u)
			leftArmPitch = u * 2.1
			rightArmPitch = u * 2.1
			coreGlow = 4.2
		else
			-- Slam impact!
			leftArmPitch = -0.85
			rightArmPitch = -0.85
			torsoPitch = 0.18
			coreGlow = 4.5
		end
	elseif pose == "SlamWindup" then
		leftArmPitch = 2.15
		rightArmPitch = 2.15
		torsoPitch = -0.14
		sinkY = 0.8
	elseif pose == "SlamImpact" then
		leftArmPitch = -0.9
		rightArmPitch = -0.9
		torsoPitch = 0.24
		sinkY = -1.2
	elseif pose == "Throw" then
		rightArmPitch = 1.55
		leftArmPitch = -0.35
		torsoPitch = -0.1
	elseif pose == "CoreCharge" then
		leftArmRoll = 0.68
		rightArmRoll = -0.68
		torsoPitch = -0.16
		coreGlow = 6.0 + math.sin(t * 22) * 1.2
	elseif pose == "Stagger" then
		torsoPitch = 0.26 + math.sin(t * 16) * 0.06
		leftArmPitch = -0.45
		rightArmPitch = -0.45
		sinkY = -1.8
		coreGlow = 5.2
	elseif pose == "Defeat" then
		local dtDef = math.clamp(os.clock() - enc.defeatedAt, 0, 2.2)
		if dtDef < 1.15 then
			local u = dtDef / 1.15
			sinkY = -u * 5.2
			torsoPitch = u * 0.45
			leftArmPitch = -u * 0.7
			rightArmPitch = -u * 0.7
			coreGlow = 4 + u * 8
		else
			local u = math.clamp((dtDef - 1.15) / 0.9, 0, 1)
			scale = math.max(0.08, scale * (1 - u * 0.9))
			sinkY = -5.2 - u * 3
			defeatFade = u
			coreGlow = 12 * (1 - u)
		end
	else
		-- Active Walk / Idle-in-combat animation
		local stride = math.sin(enc.golemWalkCycle)
		leftLegPitch = stride * 0.42
		rightLegPitch = -stride * 0.42
		leftArmPitch = -stride * 0.34
		rightArmPitch = stride * 0.34
		sinkY = math.abs(stride) * 0.65
	end

	-- Determine which armor section is currently cracking (within 10% of breaking)
	local crackingSection: number? = nil
	for idx, thresh in ipairs(enc.config.shieldThresholds) do
		if not enc.brokenArmor[idx] and hpFrac <= thresh + 0.12 then
			crackingSection = idx
			break
		end
	end

	local rootCF = CFrame.lookAt(enc.golemPos, enc.golemPos + enc.config.bossLook)
		* CFrame.Angles(0, enc.currentYaw, 0)
		* CFrame.new(0, sinkY, 0)

	local corePulse = 1 + math.sin(t * (5 + broken * 2)) * 0.06
	local hipPivotL = Vector3.new(-4.4, 8.5, 0)
	local hipPivotR = Vector3.new(4.4, 8.5, 0)
	local shPivotL = Vector3.new(-10.2, 19.6, 0)
	local shPivotR = Vector3.new(10.2, 19.6, 0)
	local waistPivot = Vector3.new(0, 10.5, 0)

	if enc.coreLight and enc.coreLight.Parent then
		enc.coreLight.Brightness = coreGlow
		enc.coreLight.Range = 22 + broken * 6
	end

	for _, rp in ipairs(enc.rigParts) do
		if not rp.part.Parent then
			continue
		end
		-- Handle Dormant frozen-rock mound parts
		if rp.group == "Dormant" then
			if showDormant then
				local lp = rp.localCF.Position
				local rot = rp.localCF - lp
				rp.part.CFrame = CFrame.lookAt(enc.golemPos, enc.golemPos + enc.config.bossLook) * CFrame.new(lp) * rot
				rp.part.Size = rp.baseSize
				rp.part.Transparency = rp.baseTransparency
			else
				rp.part.Transparency = 1
			end
			continue
		end

		-- Hide broken armor sections cleanly
		if rp.armorSection and enc.brokenArmor[rp.armorSection] then
			rp.part.Transparency = 1
			continue
		end

		local lp = rp.localCF.Position * scale
		local rot = rp.localCF - rp.localCF.Position
		local partCF = CFrame.new(lp) * rot

		if rp.group == "LeftLeg" then
			local piv = hipPivotL * scale
			partCF = CFrame.new(piv) * CFrame.Angles(leftLegPitch, 0, 0) * CFrame.new(-piv) * partCF
		elseif rp.group == "RightLeg" then
			local piv = hipPivotR * scale
			partCF = CFrame.new(piv) * CFrame.Angles(rightLegPitch, 0, 0) * CFrame.new(-piv) * partCF
		elseif rp.group == "LeftArm" then
			local piv = shPivotL * scale
			local wp = waistPivot * scale
			partCF = CFrame.new(wp) * CFrame.Angles(torsoPitch, 0, 0) * CFrame.new(-wp)
				* CFrame.new(piv) * CFrame.Angles(leftArmPitch, 0, leftArmRoll) * CFrame.new(-piv) * partCF
		elseif rp.group == "RightArm" then
			local piv = shPivotR * scale
			local wp = waistPivot * scale
			partCF = CFrame.new(wp) * CFrame.Angles(torsoPitch, 0, 0) * CFrame.new(-wp)
				* CFrame.new(piv) * CFrame.Angles(rightArmPitch, 0, rightArmRoll) * CFrame.new(-piv) * partCF
		elseif rp.group == "MagicCore" then
			local wp = waistPivot * scale
			local spin = CFrame.Angles(0, 0, t * (1.2 + broken * 0.6))
			partCF = CFrame.new(wp) * CFrame.Angles(torsoPitch, 0, 0) * CFrame.new(-wp) * CFrame.new(lp) * spin * rot
		else
			-- Torso / Head
			local wp = waistPivot * scale
			partCF = CFrame.new(wp) * CFrame.Angles(torsoPitch, 0, 0) * CFrame.new(-wp) * partCF
		end

		rp.part.CFrame = rootCF * partCF
		local sMult = if rp.group == "MagicCore" then scale * corePulse * (1 + broken * 0.05) else scale
		rp.part.Size = Vector3.new(
			math.max(0.15, rp.baseSize.X * sMult),
			math.max(0.15, rp.baseSize.Y * sMult),
			math.max(0.15, rp.baseSize.Z * sMult)
		)

		-- Lighting & cracking visual states
		if rp.isEye then
			rp.part.Material = if eyesLit then Enum.Material.Neon else Enum.Material.SmoothPlastic
			rp.part.Color = if eyesLit then Color3.fromRGB(104, 244, 255) else Color3.fromRGB(36, 48, 76)
			rp.part.Transparency = math.clamp(defeatFade, 0, 1)
		elseif rp.isCore then
			rp.part.Material = if eyesLit then rp.baseMaterial else Enum.Material.SmoothPlastic
			rp.part.Color = if not eyesLit then Color3.fromRGB(48, 74, 112)
				elseif enc.state == "Exposed" then Color3.fromRGB(255, 224, 110)
				else rp.baseColor
			rp.part.Transparency = math.clamp(rp.baseTransparency + defeatFade, 0, 1)
		elseif rp.armorSection and crackingSection == rp.armorSection then
			local flicker = 0.5 + 0.5 * math.sin(t * 20)
			rp.part.Color = rp.baseColor:Lerp(Color3.fromRGB(220, 252, 255), flicker * 0.65)
			rp.part.Transparency = math.clamp(rp.baseTransparency + 0.14 + flicker * 0.15 + defeatFade, 0, 1)
		else
			rp.part.Color = rp.baseColor
			rp.part.Material = rp.baseMaterial
			rp.part.Transparency = math.clamp(rp.baseTransparency + defeatFade, 0, 1)
		end
	end
end

local function applyRigTransform(enc: Encounter, yawOffset: number, scaleXZ: number, scaleY: number, sinkY: number, pitchRad: number, glowEyes: boolean, transparencyAdd: number)
	local pivot = enc.basePivot * CFrame.Angles(0, yawOffset, 0) * CFrame.new(0, sinkY, 0) * CFrame.Angles(pitchRad, 0, 0)
	for _, rp in ipairs(enc.rigParts) do
		if rp.part.Parent then
			local lp = rp.localCF.Position
			local scaledPos = Vector3.new(lp.X * scaleXZ, lp.Y * scaleY, lp.Z * scaleXZ)
			local rot = rp.localCF - lp
			rp.part.CFrame = pivot * CFrame.new(scaledPos) * rot
			rp.part.Size = Vector3.new(
				math.max(0.15, rp.baseSize.X * scaleXZ),
				math.max(0.15, rp.baseSize.Y * scaleY),
				math.max(0.15, rp.baseSize.Z * scaleXZ)
			)
			if rp.isEye then
				if glowEyes then
					rp.part.Material = Enum.Material.Neon
					rp.part.Color = Color3.fromRGB(92, 242, 255)
				else
					rp.part.Material = rp.baseMaterial
					rp.part.Color = rp.baseColor
				end
			end
			rp.part.Transparency = math.clamp(rp.baseTransparency + transparencyAdd, 0, 1)
		end
	end
end

local function restoreRig(enc: Encounter)
	enc.currentYaw = 0
	enc.golemPos = enc.config.bossPos
	enc.golemPose = "Dormant"
	enc.golemWalkCycle = 0
	enc.golemRushTarget = nil
	enc.brokenArmor = {}
	enc.frozenPatches = {}
	if enc.config.behavior == "Golem" then
		applyGolemRig(enc)
	else
		applyRigTransform(enc, 0, 1, 1, 0, 0, false, 0)
	end
end

local function syncAttributes(enc: Encounter)
	local m = enc.model
	local curPos = if enc.config.behavior == "Golem" then enc.golemPos else enc.config.bossPos
	m:SetAttribute("State", enc.state)
	m:SetAttribute("Health", math.max(0, math.floor(enc.health + 0.5)))
	m:SetAttribute("MaxHealth", enc.maxHealth)
	m:SetAttribute("Shield", math.max(0, math.floor(enc.shield + 0.5)))
	m:SetAttribute("MaxShield", enc.maxShield)
	m:SetAttribute("ShieldTimeLeft", math.max(0, math.floor(enc.shieldTimeLeft * 10 + 0.5) / 10))
	m:SetAttribute("ExposedTimeLeft", math.max(0, math.floor(enc.exposedTimeLeft * 10 + 0.5) / 10))
	m:SetAttribute("Active", enc.state ~= "Idle" and enc.state ~= "Defeated")
	m:SetAttribute("Alive", enc.state ~= "Defeated")
	m:SetAttribute("BossPos", curPos)
	m:SetAttribute("ArmorRemaining", math.max(0, 4 - brokenArmorCount(enc)))
	m:SetAttribute("Behavior", enc.config.behavior)
	enc.hitbox.CFrame = CFrame.new(curPos + Vector3.new(0, enc.hitbox.Size.Y * 0.5, 0))
	enc.rematchPrompt.Enabled = (enc.state == "Idle")
end

---------------------------------------------------------------------------
-- Encounter state management
---------------------------------------------------------------------------

local function challengerCount(enc: Encounter): number
	local n = 0
	for p in pairs(enc.challengers) do
		if p.Parent then
			n += 1
		end
	end
	return n
end

local function resetEncounter(enc: Encounter)
	enc.state = "Idle"
	enc.health = enc.config.maxHealth
	enc.maxHealth = enc.config.maxHealth
	enc.shield = 0
	enc.maxShield = enc.config.shieldHp
	enc.shieldTimeLeft = 0
	enc.exposedTimeLeft = 0
	enc.triggeredThresholds = {}
	enc.activeThresholdIndex = nil
	enc.nextAttackAt = 0
	enc.beamActiveAt = 0
	restoreRig(enc)
	syncAttributes(enc)
end

local function removeChallenger(player: Player, reason: string, teleportOut: boolean)
	local enc = playerEncounter[player]
	if not enc then
		return
	end
	local g = enc.config
	enc.challengers[player] = nil
	playerEncounter[player] = nil

	player:SetAttribute("TravelBlocked", nil)
	player:SetAttribute("GuardianId", nil)
	player:SetAttribute("InCutscene", false)
	player:SetAttribute("ChilledUntil", nil)
	player:SetAttribute("GuardianHP", GuardianConfig.PLAYER_MAX_HP)

	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		hum.WalkSpeed = 26
	end

	if teleportOut then
		retreatCooldown[player] = os.clock() + 4.0
		teleportPlayer(player, g.retreatPos, g.retreatLook)
	end

	if reason == "defeated" then
		fireGuardianEvent(player, "PlayerDefeated", g.id, upgradeHintPayload(player, g))
	elseif reason == "retreat" then
		fireGuardianEvent(player, "Retreated", g.id, upgradeHintPayload(player, g))
	end

	if challengerCount(enc) == 0 and enc.state ~= "Defeated" then
		resetEncounter(enc)
	end
end

local function startBattlePhase(enc: Encounter)
	enc.state = "HeatDodge"
	enc.nextAttackAt = os.clock() + 1.5
	if enc.config.behavior == "Golem" then
		enc.golemPose = "Walk"
		enc.golemPoseUntil = 0
		enc.golemMoveLockUntil = 0
		enc.golemAttackIndex = 0
	end
	syncAttributes(enc)
	broadcastEncounter(enc, "BattleStart", {
		name = enc.config.name,
		title = enc.config.title,
		behavior = enc.config.behavior,
		maxHealth = enc.maxHealth,
		arenaCenter = enc.config.arenaCenter,
		arenaY = enc.config.arenaY,
		bossPos = if enc.config.behavior == "Golem" then enc.golemPos else enc.config.bossPos,
	})
end

local function enrollChallenger(enc: Encounter, player: Player)
	if playerEncounter[player] then
		return
	end
	local g = enc.config
	local now = os.clock()
	local seenMap = seenCutsceneSession[player]
	if not seenMap then
		seenMap = {}
		seenCutsceneSession[player] = seenMap
	end
	local isRetry = seenMap[g.id] == true
	seenMap[g.id] = true

	local wasIdle = enc.state == "Idle"
	if wasIdle then
		enc.health = g.maxHealth
		enc.maxHealth = g.maxHealth
		enc.shield = 0
		enc.maxShield = g.shieldHp
		enc.shieldTimeLeft = 0
		enc.exposedTimeLeft = 0
		enc.triggeredThresholds = {}
		enc.activeThresholdIndex = nil
		enc.brokenArmor = {}
		enc.frozenPatches = {}
		enc.golemPos = g.bossPos
		enc.golemPose = "Awakening"
		enc.animClock = 0
		enc.state = "Cutscene"
	end

	local ch: Challenger = {
		player = player,
		hp = GuardianConfig.PLAYER_MAX_HP,
		inCutscene = true,
		cutsceneStarted = now,
		lastHit = 0,
		melting = false,
		lastMeltTick = now,
		damageDealt = 0,
	}
	enc.challengers[player] = ch
	playerEncounter[player] = enc

	player:SetAttribute("TravelBlocked", `You are battling {g.name}! Defeat or Retreat first.`)
	player:SetAttribute("GuardianId", g.id)
	player:SetAttribute("GuardianHP", ch.hp)
	player:SetAttribute("InCutscene", true)

	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = 0
	end
	equipHeaterInHand(player)

	syncAttributes(enc)

	fireGuardianEvent(player, "CutsceneStart", g.id, {
		name = g.name,
		title = g.title,
		denName = g.denName,
		behavior = g.behavior,
		bossPos = g.bossPos,
		bossLook = g.bossLook,
		arenaCenter = g.arenaCenter,
		arenaY = g.arenaY,
		isRetry = isRetry,
		primaryColor = g.primaryColor,
		accentColor = g.accentColor,
	})
end

local function finishCutscene(player: Player, guardianId: string)
	local enc = playerEncounter[player]
	if not enc or enc.config.id ~= guardianId then
		return
	end
	local ch = enc.challengers[player]
	if not ch or not ch.inCutscene then
		return
	end
	ch.inCutscene = false
	player:SetAttribute("InCutscene", false)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		hum.WalkSpeed = 26
	end
	equipHeaterInHand(player)

	if enc.state == "Cutscene" then
		startBattlePhase(enc)
	else
		-- Late joiner enters the ongoing battle HUD directly
		fireGuardianEvent(player, "BattleStart", enc.config.id, {
			name = enc.config.name,
			title = enc.config.title,
			maxHealth = enc.maxHealth,
			arenaCenter = enc.config.arenaCenter,
			arenaY = enc.config.arenaY,
			bossPos = enc.config.bossPos,
		})
	end
end

local function damagePlayer(enc: Encounter, ch: Challenger, amount: number, sourcePos: Vector3?, knockback: number?)
	if ch.inCutscene or enc.state == "Defeated" or enc.state == "Idle" then
		return
	end
	local now = os.clock()
	if now - ch.lastHit < GuardianConfig.HIT_IFRAMES then
		return
	end
	ch.lastHit = now
	ch.hp = math.max(0, ch.hp - amount)
	ch.player:SetAttribute("GuardianHP", ch.hp)

	local root = rootOf(ch.player)
	if root and sourcePos and knockback and knockback > 0 then
		local push = root.Position - sourcePos
		local flat = Vector3.new(push.X, 0, push.Z)
		local dir = if flat.Magnitude > 0.5 then flat.Unit else enc.config.bossLook
		root.AssemblyLinearVelocity = dir * knockback + Vector3.new(0, 18, 0)
	end

	fireGuardianEvent(ch.player, "PlayerHit", enc.config.id, {
		damage = amount,
		hp = ch.hp,
		maxHp = GuardianConfig.PLAYER_MAX_HP,
	})

	if ch.hp <= 0 then
		removeChallenger(ch.player, "defeated", true)
	end
end

---------------------------------------------------------------------------
-- Boss Phase Transitions & Attacks
---------------------------------------------------------------------------

local function startBreakIcePhase(enc: Encounter, thresholdIdx: number)
	local g = enc.config
	enc.state = "BreakIce"
	enc.activeThresholdIndex = thresholdIdx
	enc.shield = g.shieldHp
	enc.maxShield = g.shieldHp
	enc.shieldTimeLeft = g.shieldDuration
	enc.beamStartAngle = math.random() * math.pi * 2
	enc.beamActiveAt = os.clock() + 1.35 -- 1.35s telegraph before beams deal damage
	enc.lastBeamCheck = os.clock()
	syncAttributes(enc)

	broadcastEncounter(enc, "PhaseBreakIce", {
		shieldHp = g.shieldHp,
		duration = g.shieldDuration,
		beamCount = g.beamCount,
		beamSpeed = g.beamSpeed,
		beamLength = g.beamLength,
		beamStartAngle = enc.beamStartAngle,
		telegraphDelay = 1.35,
		bossPos = g.bossPos,
		arenaY = g.arenaY,
	})
end

local function startExposedPhase(enc: Encounter)
	local g = enc.config
	if enc.activeThresholdIndex then
		enc.triggeredThresholds[enc.activeThresholdIndex] = true
		enc.activeThresholdIndex = nil
	end
	enc.state = "Exposed"
	enc.shield = 0
	enc.shieldTimeLeft = 0
	enc.exposedTimeLeft = g.exposedDuration
	syncAttributes(enc)

	broadcastEncounter(enc, "ShieldBroken", {
		duration = g.exposedDuration,
		damageMult = g.exposedDamageMult,
		bossPos = g.bossPos,
		arenaCenter = g.arenaCenter,
		arenaRadius = g.arenaRadius,
		arenaY = g.arenaY,
	})
end

local function triggerFrostNova(enc: Encounter)
	local g = enc.config
	-- Boss heals back up; threshold stays UNMARKED so player must truly shatter it!
	local heal = math.floor(enc.maxHealth * g.novaHealFraction)
	enc.health = math.min(enc.maxHealth, enc.health + heal)
	enc.shield = 0
	enc.shieldTimeLeft = 0
	enc.activeThresholdIndex = nil
	enc.state = "HeatDodge"
	enc.nextAttackAt = os.clock() + 2.2
	syncAttributes(enc)

	local targets: { Challenger } = {}
	for _, ch in pairs(enc.challengers) do
		table.insert(targets, ch)
	end
	for _, ch in ipairs(targets) do
		if ch.player.Parent and enc.challengers[ch.player] then
			fireGuardianEvent(ch.player, "FrostNova", g.id, {
				heal = heal,
				bossPos = g.bossPos,
				hint = upgradeHintPayload(ch.player, g),
			})
			damagePlayer(enc, ch, g.novaDamage, g.bossPos, 48)
		end
	end
end

local function handleVictory(enc: Encounter)
	if enc.state == "Defeated" then
		return
	end
	local g = enc.config
	enc.state = "Defeated"
	enc.health = 0
	enc.shield = 0
	enc.defeatedAt = os.clock()
	enc.golemPose = "Defeat"
	enc.frozenPatches = {}
	syncAttributes(enc)

	local unlockedZone = ZoneConfig.get(g.unlocksZone)
	local zoneName = if unlockedZone then unlockedZone.name else g.unlocksZone

	local winners: { Player } = {}
	for player in pairs(enc.challengers) do
		table.insert(winners, player)
	end

	for _, player in ipairs(winners) do
		enc.challengers[player] = nil
		playerEncounter[player] = nil
		if player.Parent then
			player:SetAttribute("TravelBlocked", nil)
			player:SetAttribute("GuardianId", nil)
			player:SetAttribute("InCutscene", false)
			player:SetAttribute("GuardianHP", GuardianConfig.PLAYER_MAX_HP)

			local char = player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then
				hum.WalkSpeed = 26
			end

			local profile = PlayerDataService.get(player)
			local firstClear = false
			local coinsEarned = 0
			local tokensEarned = 0
			if profile then
				firstClear = profile.defeatedGuardians[g.id] ~= true
				profile.defeatedGuardians[g.id] = true
				ZoneService.grantGuardianZone(player, g.unlocksZone)
				if firstClear then
					coinsEarned = g.firstClearCoins
					tokensEarned = g.firstClearTokens
					EconomyService.addCoins(player, coinsEarned, "guardianFirstClear:" .. g.id)
					EconomyService.addTokens(player, tokensEarned, "guardianFirstClear:" .. g.id)
				else
					tokensEarned = g.replayTokens
					EconomyService.addTokens(player, tokensEarned, "guardianRematch:" .. g.id)
				end
				PlayerDataService.replicate(player)
			end

			fireGuardianEvent(player, "Victory", g.id, {
				guardianName = g.name,
				behavior = g.behavior,
				unlocksZone = g.unlocksZone,
				zoneName = zoneName,
				firstClear = firstClear,
				coins = coinsEarned,
				tokens = tokensEarned,
				bossPos = if g.behavior == "Golem" then enc.golemPos else g.bossPos,
			})
		end
	end

	-- Respawn the guardian cleanly after cooldown so future players or rematches can challenge
	task.delay(GuardianConfig.RESPAWN_COOLDOWN, function()
		if enc.state == "Defeated" then
			resetEncounter(enc)
		end
	end)
end

local function launchSnowballAttack(enc: Encounter)
	local g = enc.config
	local living: { Challenger } = {}
	for _, ch in pairs(enc.challengers) do
		if not ch.inCutscene and ch.player.Parent and rootOf(ch.player) then
			table.insert(living, ch)
		end
	end
	if #living == 0 then
		return
	end

	local targetCh = living[math.random(1, #living)]
	local root = rootOf(targetCh.player)
	if not root then
		return
	end

	local hpFrac = enc.health / enc.maxHealth
	local count = if hpFrac <= 0.48 then 3 elseif hpFrac <= 0.78 then 2 else 1
	local handHeight = if g.behavior == "Golem" then 18 else 18
	local origin = (if g.behavior == "Golem" then enc.golemPos else g.bossPos) + Vector3.new(0, handHeight, 0)

	for i = 1, count do
		task.delay((i - 1) * 0.35, function()
			if enc.state ~= "HeatDodge" then
				return
			end
			local curRoot = rootOf(targetCh.player)
			local basePos = if curRoot then curRoot.Position else root.Position
			local jitter = if i == 1 then Vector3.zero else Vector3.new((math.random() - 0.5) * 18, 0, (math.random() - 0.5) * 18)
			local aim = Vector3.new(basePos.X + jitter.X, g.arenaY, basePos.Z + jitter.Z)
			-- Clamp inside the arena floor
			local offset = Vector3.new(aim.X - g.arenaCenter.X, 0, aim.Z - g.arenaCenter.Z)
			if offset.Magnitude > g.arenaRadius - 7 then
				offset = offset.Unit * (g.arenaRadius - 7)
				aim = Vector3.new(g.arenaCenter.X + offset.X, g.arenaY, g.arenaCenter.Z + offset.Z)
			end

			broadcastEncounter(enc, "TelegraphAttack", {
				origin = origin,
				target = aim,
				radius = g.projectileRadius,
				delay = g.projectileTelegraph,
				isBoulder = (g.id == "Golem"),
			})

			task.delay(g.projectileTelegraph, function()
				if enc.state ~= "HeatDodge" then
					return
				end
				-- Check every active challenger against the impact circle
				local snapshot: { Challenger } = {}
				for _, ch in pairs(enc.challengers) do
					table.insert(snapshot, ch)
				end
				for _, ch in ipairs(snapshot) do
					if ch.player.Parent and enc.challengers[ch.player] and not ch.inCutscene then
						local r = rootOf(ch.player)
						if r then
							local dx = r.Position.X - aim.X
							local dz = r.Position.Z - aim.Z
							local dist = math.sqrt(dx * dx + dz * dz)
							if dist <= g.projectileRadius + 1.5 and r.Position.Y <= g.arenaY + 10 then
								damagePlayer(enc, ch, g.projectileDamage, aim, 32)
							end
						end
					end
				end
			end)
		end)
	end
end

local function checkBeamHits(enc: Encounter, now: number)
	if now < enc.beamActiveAt then
		return
	end
	local g = enc.config
	local elapsed = now - enc.beamActiveAt
	local baseAngle = enc.beamStartAngle + elapsed * g.beamSpeed
	local step = (math.pi * 2) / g.beamCount

	local snapshot: { Challenger } = {}
	for _, ch in pairs(enc.challengers) do
		table.insert(snapshot, ch)
	end

	for _, ch in ipairs(snapshot) do
		if ch.player.Parent and enc.challengers[ch.player] and not ch.inCutscene then
			local r = rootOf(ch.player)
			if r and r.Position.Y < g.arenaY + 5.2 then
				local rx = r.Position.X - g.bossPos.X
				local rz = r.Position.Z - g.bossPos.Z
				local dist = math.sqrt(rx * rx + rz * rz)
				if dist > 4 and dist < g.beamLength then
					for k = 0, g.beamCount - 1 do
						local a = baseAngle + k * step
						local dirX, dirZ = math.cos(a), math.sin(a)
						local proj = rx * dirX + rz * dirZ
						if proj > 3 and proj < g.beamLength then
							local perp = math.abs(rx * (-dirZ) + rz * dirX)
							if perp <= 2.3 then
								damagePlayer(enc, ch, g.beamDamage, g.bossPos, 24)
								break
							end
						end
					end
				end
			end
		end
	end
end

---------------------------------------------------------------------------
-- Heater damage validation & tick
---------------------------------------------------------------------------

---------------------------------------------------------------------------
-- Glacier Golem Unique Attacks (5 Distinct Patterns + Armor Stripping)
---------------------------------------------------------------------------

local ARMOR_NAMES = {
	[1] = "LEFT GAUNTLET ARMOR",
	[2] = "RIGHT GAUNTLET ARMOR",
	[3] = "CHEST SHIELD — CORE EXPOSED!",
	[4] = "GLACIER CROWN — FULL CORE EXPOSURE!",
}

local function shatterGolemArmor(enc: Encounter, sectionIdx: number)
	if enc.brokenArmor[sectionIdx] then
		return
	end
	enc.brokenArmor[sectionIdx] = true
	local broken = brokenArmorCount(enc)
	enc.golemPose = "Stagger"
	enc.golemPoseUntil = os.clock() + 1.8
	enc.golemMoveLockUntil = os.clock() + 1.8
	enc.state = "Exposed"
	enc.exposedTimeLeft = enc.config.exposedDuration
	syncAttributes(enc)

	broadcastEncounter(enc, "GolemArmorBroken", {
		section = sectionIdx,
		armorName = ARMOR_NAMES[sectionIdx] or "ICE ARMOR",
		brokenCount = broken,
		bossPos = enc.golemPos,
		duration = enc.config.exposedDuration,
	})
end

local function clampInsideArena(g: GuardianConfig.Guardian, pos: Vector3, pad: number): Vector3
	local off = Vector3.new(pos.X - g.arenaCenter.X, 0, pos.Z - g.arenaCenter.Z)
	local maxR = g.arenaRadius - pad
	if off.Magnitude > maxR then
		off = off.Unit * maxR
	end
	return Vector3.new(g.arenaCenter.X + off.X, g.arenaY, g.arenaCenter.Z + off.Z)
end

local function nearestChallenger(enc: Encounter): (Challenger?, BasePart?, number)
	local bestCh: Challenger? = nil
	local bestRoot: BasePart? = nil
	local bestDist = math.huge
	local refPos = if enc.config.behavior == "Golem" then enc.golemPos else enc.config.bossPos
	for _, ch in pairs(enc.challengers) do
		if not ch.inCutscene and ch.player.Parent then
			local r = rootOf(ch.player)
			if r then
				local d = (Vector3.new(r.Position.X, refPos.Y, r.Position.Z) - refPos).Magnitude
				if d < bestDist then
					bestDist = d
					bestCh = ch
					bestRoot = r
				end
			end
		end
	end
	return bestCh, bestRoot, bestDist
end

local function golemGroundSlam(enc: Encounter)
	local g = enc.config
	local now = os.clock()
	enc.golemPose = "SlamWindup"
	enc.golemPoseUntil = now + 1.05
	enc.golemMoveLockUntil = now + 1.75
	local origin = enc.golemPos
	local slamRadius = 22
	local waveMaxRadius = 54

	broadcastEncounter(enc, "GolemGroundSlam", {
		origin = origin,
		arenaY = g.arenaY,
		windup = 1.05,
		slamRadius = slamRadius,
		waveRadius = waveMaxRadius,
	})

	task.delay(1.05, function()
		if enc.state ~= "HeatDodge" then
			return
		end
		enc.golemPose = "SlamImpact"
		enc.golemPoseUntil = os.clock() + 0.65
		local hitPos = enc.golemPos
		-- Inner slam check
		for _, ch in pairs(enc.challengers) do
			if ch.player.Parent and not ch.inCutscene then
				local r = rootOf(ch.player)
				if r and r.Position.Y < g.arenaY + 8 then
					local d = (Vector3.new(r.Position.X, g.arenaY, r.Position.Z) - hitPos).Magnitude
					if d <= slamRadius then
						damagePlayer(enc, ch, 20, hitPos, 38)
					end
				end
			end
		end
		-- Expanding frost shockwave ring check (can be jumped over!)
		for step = 1, 5 do
			task.delay(step * 0.14, function()
				if enc.state ~= "HeatDodge" then
					return
				end
				local ringR = slamRadius + (waveMaxRadius - slamRadius) * (step / 5)
				for _, ch in pairs(enc.challengers) do
					if ch.player.Parent and not ch.inCutscene then
						local r = rootOf(ch.player)
						if r and r.Position.Y < g.arenaY + 4.8 then
							local d = (Vector3.new(r.Position.X, g.arenaY, r.Position.Z) - hitPos).Magnitude
							if math.abs(d - ringR) <= 5.0 then
								damagePlayer(enc, ch, 15, hitPos, 28)
							end
						end
					end
				end
			end)
		end
	end)
end

local function golemCrystalEruptions(enc: Encounter)
	local g = enc.config
	local _, targetRoot = nearestChallenger(enc)
	if not targetRoot then
		return
	end
	local now = os.clock()
	enc.golemPose = "SlamImpact"
	enc.golemPoseUntil = now + 0.75
	enc.golemMoveLockUntil = now + 1.0

	local count = if brokenArmorCount(enc) >= 2 then 5 else 4
	local spots: { Vector3 } = {}
	for i = 1, count do
		local base = targetRoot.Position
		local off = if i == 1 then Vector3.zero else Vector3.new((math.random() - 0.5) * 34, 0, (math.random() - 0.5) * 34)
		table.insert(spots, clampInsideArena(g, base + off, 9))
	end

	local radius = 6.5
	local delay = 1.2
	broadcastEncounter(enc, "GolemCrystalEruption", {
		spots = spots,
		radius = radius,
		delay = delay,
		arenaY = g.arenaY,
	})

	task.delay(delay, function()
		if enc.state ~= "HeatDodge" then
			return
		end
		for _, ch in pairs(enc.challengers) do
			if ch.player.Parent and not ch.inCutscene then
				local r = rootOf(ch.player)
				if r and r.Position.Y < g.arenaY + 12 then
					for _, spot in ipairs(spots) do
						local d = (Vector3.new(r.Position.X, g.arenaY, r.Position.Z) - spot).Magnitude
						if d <= radius + 1.2 then
							damagePlayer(enc, ch, 18, spot, 30)
							break
						end
					end
				end
			end
		end
	end)
end

local function golemFrozenTrailRush(enc: Encounter)
	local g = enc.config
	local _, targetRoot = nearestChallenger(enc)
	if not targetRoot then
		return
	end
	local dir = Vector3.new(targetRoot.Position.X - enc.golemPos.X, 0, targetRoot.Position.Z - enc.golemPos.Z)
	if dir.Magnitude < 2 then
		dir = g.bossLook
	else
		dir = dir.Unit
	end
	local dest = clampInsideArena(g, enc.golemPos + dir * 32, 14)
	enc.golemRushTarget = dest
	enc.golemRushUntil = os.clock() + 1.4
	enc.golemNextTrailAt = os.clock()
	enc.golemPose = "Walk"
end

local function golemCoreEnergyPulse(enc: Encounter)
	local g = enc.config
	local now = os.clock()
	enc.golemPose = "CoreCharge"
	enc.golemPoseUntil = now + 1.55
	enc.golemMoveLockUntil = now + 1.75
	local origin = enc.golemPos
	local orbCount = 6
	local startAngle = math.random() * math.pi * 2

	broadcastEncounter(enc, "GolemCorePulse", {
		origin = origin,
		arenaY = g.arenaY,
		chargeTime = 1.3,
		orbCount = orbCount,
		startAngle = startAngle,
		range = 56,
	})

	task.delay(1.3, function()
		if enc.state ~= "HeatDodge" then
			return
		end
		-- Check inner pulse + outward orbs over 0.9s
		for step = 1, 6 do
			task.delay((step - 1) * 0.14, function()
				if enc.state ~= "HeatDodge" and enc.state ~= "Exposed" then
					return
				end
				local dist = 10 + (step - 1) * 9
				local stepAng = (math.pi * 2) / orbCount
				for _, ch in pairs(enc.challengers) do
					if ch.player.Parent and not ch.inCutscene then
						local r = rootOf(ch.player)
						if r and r.Position.Y < g.arenaY + 9 then
							for k = 0, orbCount - 1 do
								local a = startAngle + k * stepAng
								local orbPos = Vector3.new(origin.X + math.cos(a) * dist, g.arenaY, origin.Z + math.sin(a) * dist)
								local d = (Vector3.new(r.Position.X, g.arenaY, r.Position.Z) - orbPos).Magnitude
								if d <= 5.2 then
									damagePlayer(enc, ch, 19, origin, 32)
									break
								end
							end
						end
					end
				end
			end)
		end

		-- Brief 2.4s overheated core reward window right after firing!
		task.delay(0.45, function()
			if enc.state == "HeatDodge" then
				enc.state = "Exposed"
				enc.exposedTimeLeft = 2.4
				enc.golemPose = "Stagger"
				enc.golemPoseUntil = os.clock() + 2.4
				syncAttributes(enc)
				broadcastEncounter(enc, "GolemCoreOverheat", {
					bossPos = enc.golemPos,
					duration = 2.4,
				})
			end
		end)
	end)
end

local function runGolemAttack(enc: Encounter)
	local broken = brokenArmorCount(enc)
	enc.golemAttackIndex += 1
	local roll = enc.golemAttackIndex % 5

	-- Phase 1 (0 armor broken): Ground Slam & Ice Projectiles
	if broken == 0 then
		if roll % 2 == 0 then
			golemGroundSlam(enc)
		else
			enc.golemPose = "Throw"
			enc.golemPoseUntil = os.clock() + 0.8
			launchSnowballAttack(enc)
		end
		return
	end

	-- Phase 2 (1-2 armor broken): Adds Crystal Eruptions & Frozen Trail Rush
	if broken <= 2 then
		local pick = enc.golemAttackIndex % 4
		if pick == 1 then
			golemGroundSlam(enc)
		elseif pick == 2 then
			golemCrystalEruptions(enc)
		elseif pick == 3 then
			golemFrozenTrailRush(enc)
		else
			enc.golemPose = "Throw"
			enc.golemPoseUntil = os.clock() + 0.8
			launchSnowballAttack(enc)
		end
		return
	end

	-- Phase 3-4 (3-4 armor broken, Chest Core exposed!): Unleashes all 5 attacks including Core Energy Pulse!
	if roll == 1 then
		golemCoreEnergyPulse(enc)
	elseif roll == 2 then
		golemFrozenTrailRush(enc)
	elseif roll == 3 then
		golemCrystalEruptions(enc)
	elseif roll == 4 then
		golemGroundSlam(enc)
	else
		enc.golemPose = "Throw"
		enc.golemPoseUntil = os.clock() + 0.8
		launchSnowballAttack(enc)
	end
end

local function validateMelt(enc: Encounter, ch: Challenger): (boolean, ToolConfig.Tool?)
	if ch.inCutscene then
		return false, nil
	end
	if enc.state ~= "HeatDodge" and enc.state ~= "BreakIce" and enc.state ~= "Exposed" then
		return false, nil
	end
	local tool = EquipmentService.equippedTool(ch.player)
	if not tool then
		return false, nil
	end
	local char = ch.player.Character
	local inHand = char and char:FindFirstChildOfClass("Tool")
	if not inHand or inHand:GetAttribute("ToolId") ~= tool.id then
		return false, nil
	end
	local root = rootOf(ch.player)
	if not root then
		return false, nil
	end
	local bossPos = if enc.config.behavior == "Golem" then enc.golemPos else enc.config.bossPos
	local dist = (Vector3.new(root.Position.X, bossPos.Y, root.Position.Z) - bossPos).Magnitude
	if dist > tool.range + enc.config.hitRadius + GuardianConfig.RANGE_BONUS then
		return false, nil
	end
	return true, tool
end

local function tickCombat(dt: number)
	local now = os.clock()

	for _, enc in pairs(encounters) do
		local g = enc.config
		local isGolem = (g.behavior == "Golem")

		-- Safety timeout on Cutscene so a slow/laggy client never locks the boss
		if enc.state == "Cutscene" then
			local anyWaiting = false
			for _, ch in pairs(enc.challengers) do
				if ch.inCutscene then
					if now - ch.cutsceneStarted >= GuardianConfig.CUTSCENE_MAX_WAIT then
						finishCutscene(ch.player, g.id)
					else
						anyWaiting = true
					end
				end
			end
			if not anyWaiting and challengerCount(enc) > 0 and enc.state == "Cutscene" then
				startBattlePhase(enc)
			end
		end

		if enc.state == "HeatDodge" or enc.state == "BreakIce" or enc.state == "Exposed" then
			local broken = if isGolem then brokenArmorCount(enc) else 0
			-- Apply heater DPS from all melting challengers
			local totalTickDamage = 0
			for _, ch in pairs(enc.challengers) do
				if ch.melting then
					local ok, tool = validateMelt(enc, ch)
					if ok and tool then
						local elapsed = math.min(now - ch.lastMeltTick, 0.35)
						ch.lastMeltTick = now
						local mult = 1.0
						if isGolem then
							-- Progressive Core Exposure multiplier + Front Core aiming skill bonus!
							local baseMult = 1.0 + broken * 0.21
							if enc.state == "Exposed" then
								mult = g.exposedDamageMult
							else
								mult = baseMult
								local r = rootOf(ch.player)
								if r and broken >= 1 then
									local fwd = (CFrame.lookAt(enc.golemPos, enc.golemPos + g.bossLook) * CFrame.Angles(0, enc.currentYaw, 0)).LookVector
									local toP = Vector3.new(r.Position.X - enc.golemPos.X, 0, r.Position.Z - enc.golemPos.Z)
									if toP.Magnitude > 1 and fwd:Dot(toP.Unit) > 0.35 then
										mult *= 1.25 -- Front Magic Core critical heat bonus
									end
								end
							end
						elseif enc.state == "Exposed" then
							mult = g.exposedDamageMult
						end
						local dmg = tool.meltPerSecond * mult * elapsed
						totalTickDamage += dmg
						ch.damageDealt += dmg
					else
						ch.lastMeltTick = now
					end
				else
					ch.lastMeltTick = now
				end
			end

			if isGolem then
				-- Golem Frozen Trail expiration & chill slow check
				for i = #enc.frozenPatches, 1, -1 do
					local patch = enc.frozenPatches[i]
					if now >= patch.expiresAt then
						table.remove(enc.frozenPatches, i)
					else
						for _, ch in pairs(enc.challengers) do
							if ch.player.Parent and not ch.inCutscene then
								local r = rootOf(ch.player)
								if r and r.Position.Y < g.arenaY + 5 then
									local d = (Vector3.new(r.Position.X, g.arenaY, r.Position.Z) - patch.pos).Magnitude
									if d <= patch.radius then
										local prev = ch.player:GetAttribute("ChilledUntil")
										ch.player:SetAttribute("ChilledUntil", now + 1.5)
										if type(prev) ~= "number" or now > prev then
											fireGuardianEvent(ch.player, "PlayerChilled", g.id, { duration = 1.5 })
										end
									end
								end
							end
						end
					end
				end

				-- Active Golem arena movement & Rush Trail
				if enc.state == "HeatDodge" then
					if enc.golemRushTarget and now < enc.golemRushUntil then
						local diff = enc.golemRushTarget - enc.golemPos
						local flat = Vector3.new(diff.X, 0, diff.Z)
						if flat.Magnitude > 2 then
							local step = math.min(flat.Magnitude, (28 + broken * 3) * dt)
							enc.golemPos = clampInsideArena(g, enc.golemPos + flat.Unit * step, 14)
							enc.golemWalkCycle += dt * 11
							if now >= enc.golemNextTrailAt then
								enc.golemNextTrailAt = now + 0.24
								local patchPos = Vector3.new(enc.golemPos.X, g.arenaY, enc.golemPos.Z)
								table.insert(enc.frozenPatches, { pos = patchPos, radius = 7.5, expiresAt = now + 6.5 })
								broadcastEncounter(enc, "GolemFrozenPatch", { pos = patchPos, radius = 7.5, duration = 6.5 })
							end
						else
							enc.golemRushTarget = nil
						end
					else
						enc.golemRushTarget = nil
						if now >= enc.golemMoveLockUntil then
							local _, tRoot, tDist = nearestChallenger(enc)
							if tRoot and tDist > 18 then
								local dir = Vector3.new(tRoot.Position.X - enc.golemPos.X, 0, tRoot.Position.Z - enc.golemPos.Z)
								if dir.Magnitude > 0.5 then
									local moveSpeed = 10 + broken * 2.8
									enc.golemPos = clampInsideArena(g, enc.golemPos + dir.Unit * moveSpeed * dt, 15)
									enc.golemWalkCycle += dt * (4.5 + broken * 0.9)
								end
							end
						end
					end
					if now >= enc.golemPoseUntil and enc.golemPose ~= "Walk" then
						enc.golemPose = "Walk"
					end
				end

				-- Apply damage & check 4 progressive Ice Armor breakpoints
				if totalTickDamage > 0 then
					enc.health = math.max(0, enc.health - totalTickDamage)
					local newBreak: number? = nil
					for idx, thresh in ipairs(g.shieldThresholds) do
						if not enc.brokenArmor[idx] and (enc.health / enc.maxHealth) <= thresh then
							newBreak = idx
							break
						end
					end
					if enc.health <= 0 then
						handleVictory(enc)
					elseif newBreak then
						shatterGolemArmor(enc, newBreak)
					else
						syncAttributes(enc)
					end
				end

				if enc.state == "Exposed" then
					enc.exposedTimeLeft -= dt
					if enc.exposedTimeLeft <= 0 then
						enc.state = "HeatDodge"
						enc.golemPose = "Walk"
						enc.nextAttackAt = now + 1.0
						syncAttributes(enc)
						broadcastEncounter(enc, "PhaseHeatDodge", { bossPos = enc.golemPos })
					else
						syncAttributes(enc)
					end
				elseif enc.state == "HeatDodge" and now >= enc.nextAttackAt and not enc.golemRushTarget then
					-- Becomes progressively more aggressive as armor breaks!
					local cd = math.max(1.65, g.attackInterval - broken * 0.24)
					enc.nextAttackAt = now + cd
					runGolemAttack(enc)
				end

			elseif enc.state == "BreakIce" then
				-- Frosty Ice Shield phase
				enc.shield = math.clamp(enc.shield - totalTickDamage + g.shieldRegen * dt, 0, enc.maxShield)
				enc.shieldTimeLeft -= dt
				if now - enc.lastBeamCheck >= 0.14 then
					enc.lastBeamCheck = now
					checkBeamHits(enc, now)
				end
				if enc.shield <= 0 then
					startExposedPhase(enc)
				elseif enc.shieldTimeLeft <= 0 then
					triggerFrostNova(enc)
				else
					syncAttributes(enc)
				end
			elseif enc.state == "Exposed" then
				enc.health = math.max(0, enc.health - totalTickDamage)
				enc.exposedTimeLeft -= dt
				if enc.health <= 0 then
					handleVictory(enc)
				elseif enc.exposedTimeLeft <= 0 then
					enc.state = "HeatDodge"
					enc.nextAttackAt = now + 1.4
					syncAttributes(enc)
					broadcastEncounter(enc, "PhaseHeatDodge", { bossPos = g.bossPos })
				else
					syncAttributes(enc)
				end
			elseif enc.state == "HeatDodge" then
				if totalTickDamage > 0 then
					enc.health = math.max(0, enc.health - totalTickDamage)
					local triggeredIdx: number? = nil
					for idx, thresh in ipairs(g.shieldThresholds) do
						if not enc.triggeredThresholds[idx] and (enc.health / enc.maxHealth) <= thresh then
							enc.health = math.max(enc.health, enc.maxHealth * thresh)
							triggeredIdx = idx
							break
						end
					end
					if triggeredIdx then
						startBreakIcePhase(enc, triggeredIdx)
					elseif enc.health <= 0 then
						handleVictory(enc)
					else
						syncAttributes(enc)
					end
				end

				if enc.state == "HeatDodge" and now >= enc.nextAttackAt then
					enc.nextAttackAt = now + g.attackInterval
					launchSnowballAttack(enc)
				end
			end
		end

		-- Procedural Guardian rig animation (10 Hz)
		enc.animClock += dt
		if isGolem then
			if enc.state == "HeatDodge" or enc.state == "Exposed" then
				local _, tRoot = nearestChallenger(enc)
				if tRoot then
					local lookRef = CFrame.lookAt(enc.golemPos, enc.golemPos + g.bossLook)
					local localDir = lookRef:VectorToObjectSpace(tRoot.Position - enc.golemPos)
					local targetYaw = math.atan2(-localDir.X, -localDir.Z)
					local diff = ((targetYaw - enc.currentYaw + math.pi) % (math.pi * 2)) - math.pi
					enc.currentYaw += diff * math.min(1, dt * 5.0)
				end
			end
			applyGolemRig(enc)
			if enc.state ~= "Idle" and enc.state ~= "Defeated" then
				syncAttributes(enc)
			end
		elseif enc.state == "Idle" then
			local bob = math.sin(enc.animClock * 1.8) * 0.25
			applyRigTransform(enc, 0, 1, 1, bob, 0, false, 0)
		elseif enc.state == "Cutscene" then
			local pulse = 1 + math.sin(enc.animClock * 5) * 0.025
			applyRigTransform(enc, 0, pulse, pulse, 0.35, -0.05, true, 0)
		elseif enc.state == "HeatDodge" or enc.state == "BreakIce" then
			local targetYaw = enc.currentYaw
			local bestDist = math.huge
			for _, ch in pairs(enc.challengers) do
				local r = rootOf(ch.player)
				if r then
					local d = (r.Position - g.bossPos).Magnitude
					if d < bestDist then
						bestDist = d
						local localDir = enc.basePivot:VectorToObjectSpace(r.Position - g.bossPos)
						targetYaw = math.atan2(-localDir.X, -localDir.Z)
					end
				end
			end
			local diff = ((targetYaw - enc.currentYaw + math.pi) % (math.pi * 2)) - math.pi
			enc.currentYaw += diff * math.min(1, dt * 4.5)
			local bob = math.sin(enc.animClock * 3.5) * 0.35
			applyRigTransform(enc, enc.currentYaw, 1, 1, bob, 0, true, 0)
		elseif enc.state == "Exposed" then
			local wobble = math.sin(enc.animClock * 6) * 0.03
			applyRigTransform(enc, enc.currentYaw, 1.08, 0.56, -0.8, 0.16 + wobble, false, 0)
		elseif enc.state == "Defeated" then
			local t = math.clamp((now - enc.defeatedAt) / 1.2, 0, 1)
			local s = math.max(0.08, 1 - t * 0.92)
			applyRigTransform(enc, enc.currentYaw + t * 2.5, s, s * 0.6, -t * 2, t * 0.4, false, t)
		end
	end
end

local function checkArenaEntries()
	local now = os.clock()
	for _, player in ipairs(Players:GetPlayers()) do
		local root = rootOf(player)
		local profile = PlayerDataService.get(player)
		if not root or not profile then
			continue
		end
		local pos = root.Position

		-- First check if player left their current encounter arena
		local cur = playerEncounter[player]
		if cur then
			local g = cur.config
			local dx = pos.X - g.arenaCenter.X
			local dz = pos.Z - g.arenaCenter.Z
			local dist = math.sqrt(dx * dx + dz * dz)
			if dist > g.arenaRadius + 12 or pos.Y < g.entryMinY - 6 then
				removeChallenger(player, "retreat", false)
			end
			continue
		end

		-- Otherwise check if player stepped into any Guardian's Den
		for _, enc in pairs(encounters) do
			local g = enc.config
			local dx = pos.X - g.arenaCenter.X
			local dz = pos.Z - g.arenaCenter.Z
			local dist = math.sqrt(dx * dx + dz * dz)
			if dist <= g.arenaRadius - 2 and pos.Y >= g.entryMinY and pos.Y <= g.arenaY + 42 then
				if not profile.unlockedDens[g.id] then
					-- Server-authoritative gate check: return outside Den arch
					teleportPlayer(player, g.retreatPos, g.retreatLook)
					RemoteManager.event("Notify"):FireClient(
						player,
						`Unlock {g.denName} at the gate first ({Format.coins(g.denGatePrice)} coins)!`,
						"warn"
					)
					break
				end

				if now < (retreatCooldown[player] or 0) then
					break
				end

				-- Auto-trigger fight if player hasn't defeated this guardian yet OR a battle is already live
				local alreadyDefeated = profile.defeatedGuardians[g.id] == true
				if (not alreadyDefeated and enc.state ~= "Defeated") or (enc.state ~= "Idle" and enc.state ~= "Defeated") then
					enrollChallenger(enc, player)
				end
				break
			end
		end
	end
end

---------------------------------------------------------------------------
-- Setup & Lifecycle
---------------------------------------------------------------------------

local function setupGuardian(g: GuardianConfig.Guardian)
	local basePivot, rigParts, coreLight = collectRig(g)

	local model = Instance.new("Model")
	model.Name = g.id
	model:SetAttribute("GuardianId", g.id)
	model:SetAttribute("Name", g.name)
	model:SetAttribute("Title", g.title)
	model:SetAttribute("Behavior", g.behavior)
	model:SetAttribute("HitRadius", g.hitRadius)
	model:SetAttribute("BossPos", g.bossPos)
	model:SetAttribute("ArenaCenter", g.arenaCenter)
	model:SetAttribute("ArenaY", g.arenaY)

	local height = 28
	local hitbox = Instance.new("Part")
	hitbox.Name = "Hitbox"
	hitbox.Anchored = true
	hitbox.CanCollide = false
	hitbox.CanQuery = true
	hitbox.CanTouch = false
	hitbox.Transparency = 1
	hitbox.Size = Vector3.new(g.hitRadius * 1.9, height, g.hitRadius * 1.9)
	hitbox.CFrame = CFrame.new(g.bossPos + Vector3.new(0, height * 0.5, 0))
	hitbox.Parent = model
	model.PrimaryPart = hitbox

	-- Pedestal anchor in front of the guardian for optional Rematch after defeat
	local promptAnchor = Instance.new("Part")
	promptAnchor.Name = "RematchAnchor"
	promptAnchor.Anchored = true
	promptAnchor.CanCollide = false
	promptAnchor.CanQuery = false
	promptAnchor.CanTouch = false
	promptAnchor.Transparency = 1
	promptAnchor.Size = Vector3.new(2, 2, 2)
	promptAnchor.CFrame = CFrame.new(g.bossPos + g.bossLook * (g.hitRadius + 4) + Vector3.new(0, 4, 0))
	promptAnchor.Parent = model

	local rematch = Instance.new("ProximityPrompt")
	rematch.Name = "GuardianRematchPrompt"
	rematch.ActionText = `Challenge {g.name}`
	rematch.ObjectText = `{g.denName} (Rematch)`
	rematch.HoldDuration = 0.4
	rematch.MaxActivationDistance = 18
	rematch.RequiresLineOfSight = false
	rematch.Parent = promptAnchor

	model.Parent = activeFolder

	local enc: Encounter = {
		config = g,
		model = model,
		hitbox = hitbox,
		rematchPrompt = rematch,
		basePivot = basePivot,
		rigParts = rigParts,
		state = "Idle",
		health = g.maxHealth,
		maxHealth = g.maxHealth,
		shield = 0,
		maxShield = g.shieldHp,
		shieldTimeLeft = 0,
		exposedTimeLeft = 0,
		triggeredThresholds = {},
		activeThresholdIndex = nil,
		challengers = {},
		nextAttackAt = 0,
		beamStartAngle = 0,
		beamActiveAt = 0,
		lastBeamCheck = 0,
		currentYaw = 0,
		animClock = 0,
		defeatedAt = 0,
		golemPos = g.bossPos,
		golemPose = "Dormant",
		golemPoseUntil = 0,
		golemWalkCycle = 0,
		golemMoveLockUntil = 0,
		golemAttackIndex = 0,
		golemRushTarget = nil,
		golemRushUntil = 0,
		golemNextTrailAt = 0,
		brokenArmor = {},
		frozenPatches = {},
		coreLight = coreLight,
	}
	encounters[g.id] = enc
	restoreRig(enc)
	syncAttributes(enc)
end

function GuardianService.start()
	local existing = Workspace:FindFirstChild("ActiveGuardians")
	if existing then
		existing:Destroy()
	end
	activeFolder = Instance.new("Folder")
	activeFolder.Name = "ActiveGuardians"
	activeFolder.Parent = Workspace

	for _, guardianId in ipairs(GuardianConfig.Order) do
		local g = GuardianConfig.get(guardianId)
		if g then
			setupGuardian(g)
		end
	end

	RemoteManager.event("GuardianCutsceneDone").OnServerEvent:Connect(function(player, guardianId)
		if type(guardianId) == "string" then
			finishCutscene(player, guardianId)
		end
	end)

	RemoteManager.event("GuardianMeltStart").OnServerEvent:Connect(function(player, guardianId)
		local enc = playerEncounter[player]
		if not enc or enc.config.id ~= guardianId then
			return
		end
		local ch = enc.challengers[player]
		if not ch or ch.inCutscene then
			return
		end
		ch.melting = true
		ch.lastMeltTick = os.clock()
	end)

	RemoteManager.event("GuardianMeltStop").OnServerEvent:Connect(function(player)
		local enc = playerEncounter[player]
		local ch = enc and enc.challengers[player]
		if ch then
			ch.melting = false
		end
	end)

	RemoteManager.event("GuardianRetreat").OnServerEvent:Connect(function(player)
		if playerEncounter[player] then
			removeChallenger(player, "retreat", true)
		end
	end)

	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		if prompt.Name == "GuardianRematchPrompt" then
			local model = prompt:FindFirstAncestorWhichIsA("Model")
			local gId = model and model:GetAttribute("GuardianId")
			if type(gId) == "string" then
				local enc = encounters[gId]
				local profile = PlayerDataService.get(player)
				if enc and profile and profile.unlockedDens[gId] and enc.state ~= "Defeated" then
					enrollChallenger(enc, player)
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		removeChallenger(player, "leave", false)
		retreatCooldown[player] = nil
		seenCutsceneSession[player] = nil
	end)

	local function watchCharacter(player: Player)
		player.CharacterAdded:Connect(function(char)
			local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
			if hum then
				hum.Died:Connect(function()
					removeChallenger(player, "died", false)
				end)
			end
		end)
	end
	Players.PlayerAdded:Connect(watchCharacter)
	for _, p in ipairs(Players:GetPlayers()) do
		watchCharacter(p)
	end

	-- Fixed 10 Hz combat & animation tick + 5 Hz Den entry scanner
	local combatAccum = 0
	local entryAccum = 0
	local COMBAT_STEP = 1 / GuardianConfig.COMBAT_TICK_RATE
	RunService.Heartbeat:Connect(function(dt)
		combatAccum += dt
		entryAccum += dt
		if combatAccum >= COMBAT_STEP then
			local step = math.min(combatAccum, 0.25)
			combatAccum = 0
			local ok, err = pcall(tickCombat, step)
			if not ok then
				warn(`[GuardianService] combat tick error: {err}`)
			end
		end
		if entryAccum >= 0.2 then
			entryAccum = 0
			local ok, err = pcall(checkArenaEntries)
			if not ok then
				warn(`[GuardianService] entry check error: {err}`)
			end
		end
	end)
end

return GuardianService
