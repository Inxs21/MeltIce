--!strict
-- GuardianController
-- Drives the Guardian Den experience on the client:
--   1. Cinematic Awakening Cutscene (letterbox, smooth camera to Guardian +
--      glowing aura + stylized title banner -> smooth return to player).
--   2. Boss Combat HUD (Top-center Boss HP / Ice Shield / Exposed phase bar +
--      bottom-center Player HP bar + Retreat button).
--   3. 3D Combat VFX (ground aura ring, red snowball/boulder telegraphs &
--      parabolic projectiles, faceted Ice Armor Shell + snowflake core,
--      rotating radial frost beams, Exposed golden heated ring & steam).
--   4. Victory & Heater-Upgrade Tip modals.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GuardianConfig = require(Shared.Config.GuardianConfig)
local Format = require(Shared.Util.Format)
local Types = require(Shared.Types)

local UITheme = require(script.Parent.UITheme)
local Windows = require(script.Parent.Windows)
local Juice = require(script.Parent.Juice)

local GuardianController = {}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local profile: Types.ProfileView? = nil
local inCutscene = false
local skipRequested = false
local activeGuardianId: string? = nil
local fxFolder: Folder? = nil

-- Active 3D combat VFX references
local auraRing: Instance? = nil
local iceShellModel: Model? = nil
local beamParts: { Part } = {}
local beamMeta: {
	bossPos: Vector3,
	arenaY: number,
	count: number,
	speed: number,
	length: number,
	startAngle: number,
	activeAt: number,
} ? = nil
local steamEmitterPart: Part? = nil

-- HUD references
local battleGui: ScreenGui
local bossFrame: Frame
local bossTitleLabel: TextLabel
local phaseBadge: Frame
local phaseBadgeText: TextLabel
local hpFill: Frame
local hpGhost: Frame
local hpText: TextLabel
local subBar: Frame
local subFill: Frame
local subText: TextLabel
local playerHpFrame: Frame
local playerHpFill: Frame
local playerHpText: TextLabel
local hintToast: Frame
local hintToastText: TextLabel

-- Cutscene UI references
local cutsceneGui: ScreenGui
local topBar: Frame
local botBar: Frame
local titleHolder: Frame
local titleMain: TextLabel
local titleSub: TextLabel
local skipBtn: TextButton

-- Result modal references
local resultGui: ScreenGui
local resultCard: Frame

local remotes: Folder
local cutsceneDoneRemote: RemoteEvent
local retreatRemote: RemoteEvent

local lastBossHpFrac = 1
local ghostBossHpFrac = 1
local lastPlayerHp = GuardianConfig.PLAYER_MAX_HP

---------------------------------------------------------------------------
-- Public queries (used by MeltController & GateController)
---------------------------------------------------------------------------

function GuardianController.isInCutscene(): boolean
	return inCutscene
end

function GuardianController.activeGuardianId(): string?
	return activeGuardianId
end

function GuardianController.activeGuardianModel(): Model?
	if not activeGuardianId then
		return nil
	end
	local folder = Workspace:FindFirstChild("ActiveGuardians")
	local model = folder and folder:FindFirstChild(activeGuardianId)
	return if model and model:IsA("Model") then model else nil
end

function GuardianController.setProfile(view: Types.ProfileView)
	profile = view
	-- Hide rematch prompts on guardians the player hasn't defeated yet (since
	-- walking in auto-triggers the encounter for first-time challengers).
	local folder = Workspace:FindFirstChild("ActiveGuardians")
	if folder then
		for _, m in ipairs(folder:GetChildren()) do
			local gId = m:GetAttribute("GuardianId")
			if type(gId) == "string" then
				local prompt = m:FindFirstChild("GuardianRematchPrompt", true)
				if prompt and prompt:IsA("ProximityPrompt") then
					local defeated = view.defeatedGuardians and view.defeatedGuardians[gId] == true
					local state = m:GetAttribute("State")
					prompt.Enabled = defeated and (state == "Idle")
				end
			end
		end
	end
end

---------------------------------------------------------------------------
-- 3D FX Helpers
---------------------------------------------------------------------------

local function getFxFolder(): Folder
	if fxFolder and fxFolder.Parent then
		return fxFolder
	end
	local f = Instance.new("Folder")
	f.Name = "GuardianFX"
	f.Parent = Workspace
	fxFolder = f
	return f
end

local function clearCombatFX()
	if auraRing then
		auraRing:Destroy()
		auraRing = nil
	end
	if iceShellModel then
		iceShellModel:Destroy()
		iceShellModel = nil
	end
	for _, b in ipairs(beamParts) do
		if b.Parent then
			b:Destroy()
		end
	end
	beamParts = {}
	beamMeta = nil
	if steamEmitterPart then
		steamEmitterPart:Destroy()
		steamEmitterPart = nil
	end
end

local function makeRingPart(name: string, pos: Vector3, radius: number, color: Color3, transparency: number): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = transparency
	p.Size = Vector3.new(0.28, radius * 2, radius * 2)
	p.CFrame = CFrame.new(pos + Vector3.new(0, 0.22, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	p.Parent = getFxFolder()
	return p
end

local function setAuraRing(center: Vector3, arenaY: number, radius: number, color: Color3)
	if auraRing and auraRing.Parent then
		auraRing:Destroy()
	end
	local container = Instance.new("Model")
	container.Name = "BossAuraRing"
	local segCount = 28
	local segLen = (math.pi * 2 * radius) / segCount + 0.5
	local anchor: Part? = nil
	for i = 1, segCount do
		local a = (i / segCount) * math.pi * 2
		local px = center.X + math.cos(a) * radius
		local pz = center.Z + math.sin(a) * radius
		local seg = Instance.new("Part")
		seg.Name = "RingSeg"
		seg.Anchored = true
		seg.CanCollide = false
		seg.CanQuery = false
		seg.CanTouch = false
		seg.Material = Enum.Material.Neon
		seg.Color = color
		seg.Transparency = 0.16
		seg.Size = Vector3.new(1.1, 0.32, segLen)
		seg.CFrame = CFrame.new(px, arenaY + 0.28, pz) * CFrame.Angles(0, -a, 0)
		seg.Parent = container
		if not anchor then
			anchor = seg
		end
	end
	if anchor then
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = math.min(60, radius * 1.6)
		light.Brightness = 1.5
		light.Parent = anchor
		container.PrimaryPart = anchor
	end
	container.Parent = getFxFolder()
	auraRing = container :: any
end

-- Faceted blue Ice Armor Shell + glowing Snowflake Core around the Guardian
local function spawnIceShell(guardianId: string, bossPos: Vector3)
	if iceShellModel then
		iceShellModel:Destroy()
		iceShellModel = nil
	end
	local g = GuardianConfig.get(guardianId)
	if not g then
		return
	end
	local m = Instance.new("Model")
	m.Name = "IceArmorShell"
	local scale = if guardianId == "Golem" then 2.35 else 1.0
	local baseR = 9.5 * scale
	local h = 15 * scale

	-- 8 angled translucent crystal plates ringing the guardian's lower/mid body
	for i = 1, 8 do
		local a = (i / 8) * math.pi * 2
		local plate = Instance.new("Part")
		plate.Name = "IcePlate" .. i
		plate.Anchored = true
		plate.CanCollide = false
		plate.CanQuery = false
		plate.CanTouch = false
		plate.Material = Enum.Material.Glass
		plate.Color = Color3.fromRGB(92, 212, 255)
		plate.Transparency = 0.26
		plate.Reflectance = 0.18
		plate.Size = Vector3.new(baseR * 0.85, h * (0.85 + (i % 2) * 0.22), 2.8 * scale)
		local pPos = bossPos + Vector3.new(math.cos(a) * baseR, h * 0.48, math.sin(a) * baseR)
		plate.CFrame = CFrame.lookAt(pPos, Vector3.new(bossPos.X, pPos.Y, bossPos.Z)) * CFrame.Angles(math.rad(-10), 0, 0)
		plate.Parent = m
	end

	-- Glowing 6-point Snowflake Core on the front of the Ice Armor
	local frontDir = g.bossLook.Unit
	local flakeCenter = bossPos + frontDir * (baseR + 1.4 * scale) + Vector3.new(0, h * 0.5, 0)
	local flakeCF = CFrame.lookAt(flakeCenter, flakeCenter + frontDir)
	for k = 0, 2 do
		local bar = Instance.new("Part")
		bar.Name = "SnowflakeArm" .. k
		bar.Anchored = true
		bar.CanCollide = false
		bar.CanQuery = false
		bar.CanTouch = false
		bar.Material = Enum.Material.Neon
		bar.Color = Color3.fromRGB(205, 250, 255)
		bar.Size = Vector3.new(6.8 * scale, 0.9 * scale, 0.7 * scale)
		bar.CFrame = flakeCF * CFrame.Angles(0, 0, k * math.pi / 3)
		bar.Parent = m
	end
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(90, 232, 255)
	glow.Range = 28 * scale
	glow.Brightness = 3
	glow.Parent = m:FindFirstChild("SnowflakeArm0")

	m.Parent = getFxFolder()
	iceShellModel = m
end

local function clearBeams()
	for _, b in ipairs(beamParts) do
		if b.Parent then
			b:Destroy()
		end
	end
	beamParts = {}
	beamMeta = nil
end

local function spawnFrostBeams(bossPos: Vector3, arenaY: number, count: number, speed: number, length: number, startAngle: number, telegraphDelay: number)
	clearBeams()
	beamMeta = {
		bossPos = bossPos,
		arenaY = arenaY,
		count = count,
		speed = speed,
		length = length,
		startAngle = startAngle,
		activeAt = os.clock() + telegraphDelay,
	}
	for i = 1, count do
		local b = Instance.new("Part")
		b.Name = "FrostBeam" .. i
		b.Anchored = true
		b.CanCollide = false
		b.CanQuery = false
		b.CanTouch = false
		b.Material = Enum.Material.Neon
		b.Color = Color3.fromRGB(110, 236, 255)
		b.Transparency = 0.65
		b.Size = Vector3.new(0.4, 0.3, length)
		b.Parent = getFxFolder()
		table.insert(beamParts, b)
	end
end

local function spawnExposedSteam(bossPos: Vector3, guardianId: string)
	if steamEmitterPart then
		steamEmitterPart:Destroy()
	end
	local scale = if guardianId == "Golem" then 2.2 else 1.0
	local p = Instance.new("Part")
	p.Name = "ExposedSteam"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(12 * scale, 2, 12 * scale)
	p.CFrame = CFrame.new(bossPos + Vector3.new(0, 6 * scale, 0))
	p.Parent = getFxFolder()

	local e = Instance.new("ParticleEmitter")
	e.Texture = Juice.TEX.Smoke
	e.Rate = 28
	e.Lifetime = NumberRange.new(1.0, 1.8)
	e.Speed = NumberRange.new(4, 9)
	e.SpreadAngle = Vector2.new(25, 25)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 2.2 * scale),
		NumberSequenceKeypoint.new(1, 5.5 * scale),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.4),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Color = ColorSequence.new(Color3.fromRGB(240, 248, 255))
	e.Parent = p
	steamEmitterPart = p
end

-- Red circular ground telegraph + flying parabolic snowball/boulder
local function playTelegraphAttack(origin: Vector3, target: Vector3, radius: number, delay: number, isBoulder: boolean)
	-- Crisp glowing red outer rim + faint translucent fill that expands over `delay`
	local ring = makeRingPart("TelegraphRing", target, radius, Color3.fromRGB(255, 58, 58), 0.78)
	local rimSegments = {}
	local segCount = 20
	local segLen = (math.pi * 2 * radius) / segCount + 0.35
	for i = 1, segCount do
		local a = (i / segCount) * math.pi * 2
		local px = target.X + math.cos(a) * radius
		local pz = target.Z + math.sin(a) * radius
		local seg = Instance.new("Part")
		seg.Name = "TelegraphRim"
		seg.Anchored = true
		seg.CanCollide = false
		seg.CanQuery = false
		seg.CanTouch = false
		seg.Material = Enum.Material.Neon
		seg.Color = Color3.fromRGB(255, 66, 66)
		seg.Transparency = 0.12
		seg.Size = Vector3.new(0.65, 0.25, segLen)
		seg.CFrame = CFrame.new(px, target.Y + 0.28, pz) * CFrame.Angles(0, -a, 0)
		seg.Parent = getFxFolder()
		table.insert(rimSegments, seg)
	end
	local fill = makeRingPart("TelegraphFill", target + Vector3.new(0, 0.04, 0), 0.5, Color3.fromRGB(255, 82, 72), 0.88)
	TweenService:Create(fill, TweenInfo.new(delay, Enum.EasingStyle.Linear), {
		Size = Vector3.new(0.16, radius * 2, radius * 2),
		Transparency = 0.66,
	}):Play()

	-- Flying projectile
	local proj = Instance.new("Part")
	proj.Name = if isBoulder then "GlacierBoulder" else "Snowball"
	proj.Shape = if isBoulder then Enum.PartType.Block else Enum.PartType.Ball
	proj.Anchored = true
	proj.CanCollide = false
	proj.CanQuery = false
	proj.CanTouch = false
	proj.Material = if isBoulder then Enum.Material.Ice else Enum.Material.Snow
	proj.Color = if isBoulder then Color3.fromRGB(130, 218, 255) else Color3.fromRGB(245, 249, 255)
	proj.Size = if isBoulder then Vector3.new(7, 7, 7) else Vector3.new(4.8, 4.8, 4.8)
	proj.CFrame = CFrame.new(origin)
	proj.Parent = getFxFolder()

	local started = os.clock()
	local arcHeight = if isBoulder then 34 else 22
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - started) / delay
		if t >= 1 then
			conn:Disconnect()
			proj:Destroy()
			ring:Destroy()
			fill:Destroy()
			for _, seg in ipairs(rimSegments) do
				if seg.Parent then seg:Destroy() end
			end
			-- Impact burst
			Juice.burst(target + Vector3.new(0, 1.5, 0), if isBoulder then Color3.fromRGB(140, 224, 255) else Color3.fromRGB(245, 250, 255), {
				count = 26,
				size = if isBoulder then 1.8 else 1.2,
				speed = NumberRange.new(12, 28),
			})
			Juice.ring(target + Vector3.new(0, 0.4, 0), Color3.fromRGB(255, 110, 100), radius * 1.15, 0.4)
			Juice.sound("Crack", { volume = 0.65, speed = if isBoulder then 0.72 else 1.05 })
			Juice.shake(0.05)
			return
		end
		local pos = origin:Lerp(target, t) + Vector3.new(0, math.sin(t * math.pi) * arcHeight, 0)
		proj.CFrame = CFrame.new(pos) * CFrame.Angles(t * 7, t * 5, 0)
	end)
end

-- === GLACIER GOLEM UNIQUE ATTACK VFX ===

local function playGolemGroundSlam(origin: Vector3, arenaY: number, windup: number, slamRadius: number, waveRadius: number)
	-- Warning danger ring around Golem during overhead windup
	local warnRing = makeRingPart("SlamWarn", Vector3.new(origin.X, arenaY, origin.Z), slamRadius, Color3.fromRGB(255, 86, 86), 0.78)
	local innerFill = makeRingPart("SlamFill", Vector3.new(origin.X, arenaY + 0.04, origin.Z), 1, Color3.fromRGB(102, 228, 255), 0.85)
	TweenService:Create(innerFill, TweenInfo.new(windup, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Size = Vector3.new(0.18, slamRadius * 2, slamRadius * 2),
		Transparency = 0.58,
	}):Play()

	task.delay(windup, function()
		if warnRing.Parent then warnRing:Destroy() end
		if innerFill.Parent then innerFill:Destroy() end
		local impact = Vector3.new(origin.X, arenaY + 0.5, origin.Z)
		Juice.burst(impact + Vector3.new(0, 1.5, 0), Color3.fromRGB(120, 236, 255), { count = 38, size = 1.6, speed = NumberRange.new(16, 36) })
		Juice.chunks(impact + Vector3.new(0, 2, 0), Color3.fromRGB(154, 212, 248), Enum.Material.Ice, 12, 1.8)
		Juice.sound("Shatter", { volume = 0.85, speed = 0.72 })
		Juice.shake(0.12)

		-- Expanding jumpable frost shockwave ring!
		local wave = makeRingPart("SlamWave", Vector3.new(origin.X, arenaY + 0.4, origin.Z), slamRadius, Color3.fromRGB(96, 240, 255), 0.15)
		wave.Size = Vector3.new(1.2, slamRadius * 2, slamRadius * 2)
		TweenService:Create(wave, TweenInfo.new(0.72, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.4, waveRadius * 2, waveRadius * 2),
			Transparency = 0.92,
		}):Play()
		task.delay(0.76, function()
			if wave.Parent then wave:Destroy() end
		end)
	end)
end

local function playGolemCrystalEruption(spots: { Vector3 }, radius: number, delay: number, arenaY: number)
	for _, spot in ipairs(spots) do
		local groundPos = Vector3.new(spot.X, arenaY, spot.Z)
		local rune = makeRingPart("CrystalRune", groundPos, radius, Color3.fromRGB(96, 238, 255), 0.62)
		local inner = makeRingPart("CrystalCharge", groundPos + Vector3.new(0, 0.04, 0), 0.6, Color3.fromRGB(190, 250, 255), 0.7)
		TweenService:Create(inner, TweenInfo.new(delay, Enum.EasingStyle.Linear), {
			Size = Vector3.new(0.16, radius * 2, radius * 2),
			Transparency = 0.35,
		}):Play()

		task.delay(delay, function()
			if rune.Parent then rune:Destroy() end
			if inner.Parent then inner:Destroy() end

			-- Jagged translucent crystal spire erupts from the ice!
			local spire = Instance.new("Part")
			spire.Name = "EruptedCrystal"
			spire.Anchored = true
			spire.CanCollide = false
			spire.CanQuery = false
			spire.CanTouch = false
			spire.Material = Enum.Material.Glass
			spire.Color = Color3.fromRGB(104, 224, 255)
			spire.Transparency = 0.18
			spire.Reflectance = 0.25
			spire.Size = Vector3.new(radius * 0.85, 1, radius * 0.85)
			spire.CFrame = CFrame.new(groundPos) * CFrame.Angles(0, math.random() * math.pi, math.rad(math.random(-12, 12)))
			spire.Parent = getFxFolder()

			TweenService:Create(spire, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Size = Vector3.new(radius * 0.95, 16, radius * 0.95),
				CFrame = CFrame.new(groundPos + Vector3.new(0, 7.5, 0)) * CFrame.Angles(0, math.random() * math.pi, math.rad(math.random(-10, 10))),
			}):Play()

			Juice.burst(groundPos + Vector3.new(0, 4, 0), Color3.fromRGB(130, 240, 255), { count = 18, size = 1.2 })
			Juice.sound("Crack", { volume = 0.6, speed = 1.15 })
			Juice.shake(0.06)

			task.delay(1.5, function()
				if spire.Parent then
					Juice.chunks(groundPos + Vector3.new(0, 6, 0), Color3.fromRGB(115, 225, 255), Enum.Material.Glass, 6, 1.3)
					spire:Destroy()
				end
			end)
		end)
	end
end

local function playGolemFrozenPatch(pos: Vector3, radius: number, duration: number)
	local patch = makeRingPart("FrozenTrailPatch", pos, radius, Color3.fromRGB(130, 236, 255), 0.36)
	patch.Material = Enum.Material.Ice
	patch.Size = Vector3.new(0.24, 2, 2)
	TweenService:Create(patch, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.24, radius * 2, radius * 2),
	}):Play()

	local mist = Instance.new("ParticleEmitter")
	mist.Texture = Juice.TEX.Smoke
	mist.Rate = 10
	mist.Lifetime = NumberRange.new(0.7, 1.2)
	mist.Speed = NumberRange.new(1, 3)
	mist.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 3.0) })
	mist.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	mist.Color = ColorSequence.new(Color3.fromRGB(165, 240, 255))
	mist.Parent = patch

	task.delay(math.max(0.5, duration - 0.8), function()
		if patch.Parent then
			mist.Rate = 0
			TweenService:Create(patch, TweenInfo.new(0.8), { Transparency = 1 }):Play()
			task.delay(0.85, function()
				if patch.Parent then patch:Destroy() end
			end)
		end
	end)
end

local function playGolemCorePulse(origin: Vector3, arenaY: number, chargeTime: number, orbCount: number, startAngle: number, range: number)
	local chestPos = Vector3.new(origin.X, arenaY + 14.5, origin.Z)
	-- Charging core energy sphere
	local chargeBall = Instance.new("Part")
	chargeBall.Name = "CoreChargeBall"
	chargeBall.Shape = Enum.PartType.Ball
	chargeBall.Anchored = true
	chargeBall.CanCollide = false
	chargeBall.CanQuery = false
	chargeBall.CanTouch = false
	chargeBall.Material = Enum.Material.Neon
	chargeBall.Color = Color3.fromRGB(120, 248, 255)
	chargeBall.Transparency = 0.2
	chargeBall.Size = Vector3.one * 2
	chargeBall.CFrame = CFrame.new(chestPos)
	chargeBall.Parent = getFxFolder()

	TweenService:Create(chargeBall, TweenInfo.new(chargeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Size = Vector3.one * 9.5,
		Color = Color3.fromRGB(235, 254, 255),
	}):Play()
	Juice.sound("Chime", { volume = 0.7, speed = 0.75 })

	task.delay(chargeTime, function()
		if chargeBall.Parent then chargeBall:Destroy() end
		Juice.ring(Vector3.new(origin.X, arenaY + 0.5, origin.Z), Color3.fromRGB(115, 248, 255), 24, 0.5)
		Juice.burst(chestPos, Color3.fromRGB(150, 248, 255), { count = 34, size = 1.6 })
		Juice.sound("RevealBig", { volume = 0.75, speed = 1.15 })
		Juice.shake(0.11)

		local stepAng = (math.pi * 2) / orbCount
		for k = 0, orbCount - 1 do
			local a = startAngle + k * stepAng
			local dir = Vector3.new(math.cos(a), 0, math.sin(a))
			local orb = Instance.new("Part")
			orb.Name = "CoreEnergyOrb"
			orb.Shape = Enum.PartType.Ball
			orb.Anchored = true
			orb.CanCollide = false
			orb.CanQuery = false
			orb.CanTouch = false
			orb.Material = Enum.Material.Neon
			orb.Color = Color3.fromRGB(110, 246, 255)
			orb.Size = Vector3.one * 4.8
			orb.CFrame = CFrame.new(origin.X, arenaY + 3.2, origin.Z)
			orb.Parent = getFxFolder()
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(110, 246, 255)
			light.Range = 18
			light.Brightness = 2.2
			light.Parent = orb

			local dest = Vector3.new(origin.X + dir.X * range, arenaY + 3.2, origin.Z + dir.Z * range)
			TweenService:Create(orb, TweenInfo.new(0.88, Enum.EasingStyle.Linear), {
				CFrame = CFrame.new(dest),
				Size = Vector3.one * 1.5,
				Transparency = 0.7,
			}):Play()
			task.delay(0.92, function()
				if orb.Parent then orb:Destroy() end
			end)
		end
	end)
end

---------------------------------------------------------------------------
-- UI Builders (Ice-Kit Style)
---------------------------------------------------------------------------

local function setMainHudVisible(visible: boolean)
	local hud = playerGui:FindFirstChild("HUD")
	if hud and hud:IsA("ScreenGui") then
		hud.Enabled = visible
	end
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, visible)
	end)
end

local function buildCutsceneUI()
	cutsceneGui = Instance.new("ScreenGui")
	cutsceneGui.Name = "GuardianCutscene"
	cutsceneGui.ResetOnSpawn = false
	cutsceneGui.IgnoreGuiInset = true
	cutsceneGui.DisplayOrder = 40
	cutsceneGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	cutsceneGui.Enabled = false
	cutsceneGui.Parent = playerGui

	topBar = Instance.new("Frame")
	topBar.Name = "TopBar"
	topBar.Size = UDim2.new(1, 0, 0, 74)
	topBar.Position = UDim2.new(0, 0, 0, -74)
	topBar.BackgroundColor3 = Color3.fromRGB(6, 12, 28)
	topBar.BorderSizePixel = 0
	topBar.Parent = cutsceneGui

	botBar = Instance.new("Frame")
	botBar.Name = "BotBar"
	botBar.AnchorPoint = Vector2.new(0, 1)
	botBar.Size = UDim2.new(1, 0, 0, 74)
	botBar.Position = UDim2.new(0, 0, 1, 74)
	botBar.BackgroundColor3 = Color3.fromRGB(6, 12, 28)
	botBar.BorderSizePixel = 0
	botBar.Parent = cutsceneGui

	titleHolder = Instance.new("Frame")
	titleHolder.Name = "TitleBanner"
	titleHolder.AnchorPoint = Vector2.new(0.5, 1)
	titleHolder.Position = UDim2.new(0.5, 0, 1, -104)
	titleHolder.Size = UDim2.fromOffset(720, 128)
	titleHolder.BackgroundTransparency = 1
	titleHolder.Parent = cutsceneGui
	UITheme.fit(cutsceneGui, titleHolder, 1200, 720, 0.55, 1.15)

	titleMain = UITheme.label(titleHolder, "BossName", "FROSTY", 76, UITheme.WHITE, 5)
	titleMain.Size = UDim2.new(1, 0, 0, 82)
	titleMain.Position = UDim2.fromOffset(0, 0)
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(164, 240, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(72, 198, 255)),
	})
	grad.Rotation = 90
	grad.Parent = titleMain

	titleSub = UITheme.label(titleHolder, "BossSub", "— Guardian of the Glacier —", 28, Color3.fromRGB(220, 244, 255), 3)
	titleSub.Size = UDim2.new(1, 0, 0, 38)
	titleSub.Position = UDim2.fromOffset(0, 82)

	skipBtn = UITheme.glossy(cutsceneGui, "SkipBtn", "SKIP >>", "Blue", UDim2.fromOffset(136, 44), 20)
	skipBtn.AnchorPoint = Vector2.new(1, 1)
	skipBtn.Position = UDim2.new(1, -24, 1, -16)
	skipBtn.Visible = false
	skipBtn.ZIndex = 10
	skipBtn.Activated:Connect(function()
		skipRequested = true
	end)
end

local function buildBattleHUD()
	battleGui = Instance.new("ScreenGui")
	battleGui.Name = "GuardianHud"
	battleGui.ResetOnSpawn = false
	battleGui.IgnoreGuiInset = false
	battleGui.DisplayOrder = 12
	battleGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	battleGui.Enabled = false
	battleGui.Parent = playerGui

	-- TOP-CENTER BOSS BAR (matches Storyboard 2)
	bossFrame = Instance.new("Frame")
	bossFrame.Name = "BossBar"
	bossFrame.AnchorPoint = Vector2.new(0.5, 0)
	bossFrame.Position = UDim2.new(0.5, 0, 0, 12)
	bossFrame.Size = UDim2.fromOffset(560, 92)
	bossFrame.BackgroundTransparency = 1
	bossFrame.Parent = battleGui
	UITheme.fit(battleGui, bossFrame, 1180, 700, 0.58, 1.12)

	bossTitleLabel = UITheme.label(bossFrame, "BossTitle", "❄  FROSTY  ❄", 28, UITheme.WHITE, 3.2)
	bossTitleLabel.Size = UDim2.new(0.62, 0, 0, 34)
	bossTitleLabel.Position = UDim2.fromOffset(0, 0)
	bossTitleLabel.TextXAlignment = Enum.TextXAlignment.Left

	phaseBadge = Instance.new("Frame")
	phaseBadge.Name = "PhaseBadge"
	phaseBadge.AnchorPoint = Vector2.new(1, 0)
	phaseBadge.Position = UDim2.new(1, 0, 0, 3)
	phaseBadge.Size = UDim2.fromOffset(210, 28)
	phaseBadge.BackgroundColor3 = Color3.fromRGB(235, 92, 34)
	phaseBadge.BorderSizePixel = 0
	phaseBadge.Parent = bossFrame
	UITheme.corner(phaseBadge, 14)
	UITheme.stroke(phaseBadge, 2.2, UITheme.NAVY)

	phaseBadgeText = UITheme.label(phaseBadge, "Text", "HEAT & DODGE", 16, UITheme.WHITE, 1.8)
	phaseBadgeText.Size = UDim2.fromScale(1, 1)

	local track = Instance.new("Frame")
	track.Name = "Track"
	track.Position = UDim2.fromOffset(0, 36)
	track.Size = UDim2.new(1, 0, 0, 28)
	track.BackgroundColor3 = Color3.fromRGB(14, 24, 48)
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Parent = bossFrame
	UITheme.corner(track, 14)
	UITheme.stroke(track, 3, Color3.fromRGB(160, 224, 255))

	hpGhost = Instance.new("Frame")
	hpGhost.Name = "Ghost"
	hpGhost.Size = UDim2.fromScale(1, 1)
	hpGhost.BackgroundColor3 = Color3.fromRGB(255, 242, 220)
	hpGhost.BorderSizePixel = 0
	hpGhost.ZIndex = 2
	hpGhost.Parent = track
	UITheme.corner(hpGhost, 12)

	hpFill = Instance.new("Frame")
	hpFill.Name = "Fill"
	hpFill.Size = UDim2.fromScale(1, 1)
	hpFill.BackgroundColor3 = UITheme.WHITE
	hpFill.BorderSizePixel = 0
	hpFill.ZIndex = 3
	hpFill.Parent = track
	UITheme.corner(hpFill, 12)
	UITheme.gradient(hpFill, { Color3.fromRGB(255, 86, 86), Color3.fromRGB(196, 18, 38) }, 90)

	hpText = UITheme.label(track, "HpText", "1,400 / 1,400", 17, UITheme.WHITE, 2)
	hpText.Size = UDim2.fromScale(1, 1)
	hpText.ZIndex = 4

	-- Sub-bar for Ice Shield OR Exposed Timer
	subBar = Instance.new("Frame")
	subBar.Name = "SubBar"
	subBar.Position = UDim2.fromOffset(24, 70)
	subBar.Size = UDim2.new(1, -48, 0, 22)
	subBar.BackgroundColor3 = Color3.fromRGB(10, 30, 64)
	subBar.BorderSizePixel = 0
	subBar.ClipsDescendants = true
	subBar.Visible = false
	subBar.Parent = bossFrame
	UITheme.corner(subBar, 11)
	UITheme.stroke(subBar, 2.2, UITheme.CYAN)

	subFill = Instance.new("Frame")
	subFill.Name = "Fill"
	subFill.Size = UDim2.fromScale(1, 1)
	subFill.BackgroundColor3 = UITheme.CYAN
	subFill.BorderSizePixel = 0
	subFill.ZIndex = 2
	subFill.Parent = subBar
	UITheme.corner(subFill, 10)

	subText = UITheme.label(subBar, "SubText", "ICE SHIELD — MELT IT!", 14, UITheme.WHITE, 1.8)
	subText.Size = UDim2.fromScale(1, 1)
	subText.ZIndex = 3

	-- BOTTOM-CENTER PLAYER HP BAR + RETREAT BUTTON (above Roblox hotbar)
	playerHpFrame = Instance.new("Frame")
	playerHpFrame.Name = "PlayerHp"
	playerHpFrame.AnchorPoint = Vector2.new(0.5, 1)
	playerHpFrame.Position = UDim2.new(0.5, 0, 1, -86)
	playerHpFrame.Size = UDim2.fromOffset(380, 42)
	playerHpFrame.BackgroundTransparency = 1
	playerHpFrame.Parent = battleGui
	UITheme.fit(battleGui, playerHpFrame, 1180, 700, 0.65, 1.1)

	local heart = UITheme.label(playerHpFrame, "Heart", "♥", 32, Color3.fromRGB(255, 68, 86), 2.5)
	heart.Size = UDim2.fromOffset(36, 36)
	heart.Position = UDim2.fromOffset(0, 3)

	local pTrack = Instance.new("Frame")
	pTrack.Name = "Track"
	pTrack.Position = UDim2.fromOffset(40, 8)
	pTrack.Size = UDim2.fromOffset(210, 26)
	pTrack.BackgroundColor3 = Color3.fromRGB(16, 28, 52)
	pTrack.BorderSizePixel = 0
	pTrack.ClipsDescendants = true
	pTrack.Parent = playerHpFrame
	UITheme.corner(pTrack, 13)
	UITheme.stroke(pTrack, 2.5, UITheme.NAVY)

	playerHpFill = Instance.new("Frame")
	playerHpFill.Name = "Fill"
	playerHpFill.Size = UDim2.fromScale(1, 1)
	playerHpFill.BackgroundColor3 = Color3.fromRGB(54, 224, 92)
	playerHpFill.BorderSizePixel = 0
	playerHpFill.ZIndex = 2
	playerHpFill.Parent = pTrack
	UITheme.corner(playerHpFill, 11)

	playerHpText = UITheme.label(pTrack, "Text", "100 / 100", 17, UITheme.WHITE, 2)
	playerHpText.Size = UDim2.fromScale(1, 1)
	playerHpText.ZIndex = 3

	local retreatBtn = UITheme.glossy(playerHpFrame, "RetreatBtn", "RETREAT", "Red", UDim2.fromOffset(116, 34), 17)
	retreatBtn.Position = UDim2.fromOffset(262, 4)
	retreatBtn.Activated:Connect(function()
		retreatRemote:FireServer()
	end)

	-- Mid-battle upgrade / phase callout toast (just below Boss Bar)
	hintToast = Instance.new("Frame")
	hintToast.Name = "HintToast"
	hintToast.AnchorPoint = Vector2.new(0.5, 0)
	hintToast.Position = UDim2.new(0.5, 0, 0, 114)
	hintToast.Size = UDim2.fromOffset(560, 44)
	hintToast.BackgroundColor3 = Color3.fromRGB(16, 30, 74)
	hintToast.BackgroundTransparency = 0.08
	hintToast.BorderSizePixel = 0
	hintToast.Visible = false
	hintToast.Parent = battleGui
	UITheme.corner(hintToast, 14)
	UITheme.stroke(hintToast, 2.5, Color3.fromRGB(255, 206, 76))
	UITheme.fit(battleGui, hintToast, 1180, 700, 0.58, 1.1)

	hintToastText = UITheme.label(hintToast, "Text", "", 18, Color3.fromRGB(255, 232, 130), 2)
	hintToastText.Size = UDim2.new(1, -24, 1, 0)
	hintToastText.Position = UDim2.fromOffset(12, 0)
	hintToastText.TextWrapped = true
end

local function showHintBanner(msg: string, duration: number?)
	hintToastText.Text = msg
	hintToast.Visible = true
	Juice.punch(hintToast, 1.08, 0.25)
	task.delay(duration or 4.5, function()
		if hintToastText.Text == msg then
			hintToast.Visible = false
		end
	end)
end

local function buildResultGui()
	resultGui = Instance.new("ScreenGui")
	resultGui.Name = "GuardianResult"
	resultGui.ResetOnSpawn = false
	resultGui.IgnoreGuiInset = true
	resultGui.DisplayOrder = 32
	resultGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	resultGui.Enabled = false
	resultGui.Parent = playerGui
end

local function closeResultModal()
	if resultCard and resultCard.Parent then
		resultCard:Destroy()
	end
	resultGui.Enabled = false
	Windows.setModal("GuardianResult", false)
end

local function showVictoryModal(payload: any)
	closeResultModal()
	resultGui.Enabled = true
	Windows.setModal("GuardianResult", true)

	local scrim = Instance.new("Frame")
	scrim.Name = "Scrim"
	scrim.Size = UDim2.fromScale(1, 1)
	scrim.BackgroundColor3 = Color3.fromRGB(4, 12, 32)
	scrim.BackgroundTransparency = 0.42
	scrim.BorderSizePixel = 0
	scrim.Parent = resultGui
	resultCard = scrim

	local burst = Juice.sunburst(scrim, Color3.fromRGB(110, 238, 255), 540, 14, 28)
	burst.ZIndex = 1

	local card = Instance.new("Frame")
	card.Name = "Card"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromOffset(540, 340)
	card.BackgroundColor3 = Color3.fromRGB(10, 32, 84)
	card.BorderSizePixel = 0
	card.ZIndex = 3
	card.Parent = scrim
	UITheme.corner(card, 22)
	UITheme.stroke(card, 4, UITheme.CYAN)
	UITheme.fit(resultGui, card, 1080, 680, 0.6, 1.15)

	local header = UITheme.label(card, "Title", `{payload.guardianName or "GUARDIAN"} DEFEATED!`, 38, Color3.fromRGB(255, 236, 98), 3.6)
	header.Position = UDim2.fromOffset(20, 22)
	header.Size = UDim2.new(1, -40, 0, 50)
	header.ZIndex = 4

	local subText = if payload.firstClear
		then `{payload.zoneName or "Next Zone"} IS NOW UNLOCKED!`
		else `Rematch Victory! {payload.zoneName or "Zone"} remains open.`
	local sub = UITheme.label(card, "Sub", subText, 24, UITheme.INCOME, 2.5)
	sub.Position = UDim2.fromOffset(20, 82)
	sub.Size = UDim2.new(1, -40, 0, 40)
	sub.TextWrapped = true
	sub.ZIndex = 4

	local rewardLines = {}
	if (payload.coins or 0) > 0 then
		table.insert(rewardLines, `+{Format.coins(payload.coins)} Coins`)
	end
	if (payload.tokens or 0) > 0 then
		table.insert(rewardLines, `+{payload.tokens} Frost Tokens`)
	end
	local rewardStr = if #rewardLines > 0 then table.concat(rewardLines, "   •   ") else "Guardian Vanquished!"
	local reward = UITheme.label(card, "Reward", rewardStr, 26, Color3.fromRGB(160, 242, 255), 2.4)
	reward.Position = UDim2.fromOffset(20, 140)
	reward.Size = UDim2.new(1, -40, 0, 44)
	reward.ZIndex = 4

	local tip = UITheme.label(card, "Tip", `Walk through the newly opened gate to enter {payload.zoneName or "the next zone"}!`, 19, Color3.fromRGB(216, 236, 255), 1.8)
	tip.Position = UDim2.fromOffset(26, 194)
	tip.Size = UDim2.new(1, -52, 0, 46)
	tip.TextWrapped = true
	tip.ZIndex = 4

	local okBtn = UITheme.glossy(card, "ContinueBtn", "AWESOME!", "Green", UDim2.fromOffset(210, 54), 24)
	okBtn.AnchorPoint = Vector2.new(0.5, 1)
	okBtn.Position = UDim2.new(0.5, 0, 1, -22)
	okBtn.ZIndex = 5
	okBtn.Activated:Connect(closeResultModal)

	Juice.punch(card, 0.78, 0.35)
	Juice.confetti(52)
	Juice.sound("Tada", { volume = 0.9 })
end

local function showDefeatModal(payload: any)
	closeResultModal()
	resultGui.Enabled = true
	Windows.setModal("GuardianResult", true)

	local scrim = Instance.new("Frame")
	scrim.Name = "Scrim"
	scrim.Size = UDim2.fromScale(1, 1)
	scrim.BackgroundColor3 = Color3.fromRGB(12, 8, 24)
	scrim.BackgroundTransparency = 0.45
	scrim.BorderSizePixel = 0
	scrim.Parent = resultGui
	resultCard = scrim

	local card = Instance.new("Frame")
	card.Name = "Card"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromOffset(540, 320)
	card.BackgroundColor3 = Color3.fromRGB(18, 24, 62)
	card.BorderSizePixel = 0
	card.ZIndex = 3
	card.Parent = scrim
	UITheme.corner(card, 22)
	UITheme.stroke(card, 4, Color3.fromRGB(255, 108, 108))
	UITheme.fit(resultGui, card, 1080, 680, 0.6, 1.15)

	local needsUpgrade = payload and payload.needsUpgrade == true
	local titleStr = if needsUpgrade then "HEATER NOT STRONG ENOUGH!" else "FROZEN OUT!"
	local header = UITheme.label(card, "Title", titleStr, 32, Color3.fromRGB(255, 198, 96), 3.2)
	header.Position = UDim2.fromOffset(20, 22)
	header.Size = UDim2.new(1, -40, 0, 46)
	header.ZIndex = 4

	local bodyStr: string
	if needsUpgrade then
		bodyStr = `Your {payload.currentTool} ({payload.currentDps} DPS) couldn't melt through {payload.guardianName}'s Ice Shield!\n\nUpgrade to the {payload.recommendedTool} ({Format.coins(payload.recommendedPrice)} coins) at the Shop and come back stronger!`
	else
		bodyStr = `{payload.guardianName} froze you out! Dodge the red danger rings & rotating frost beams, then melt the Ice Shield fast to expose the Guardian!`
	end
	local body = UITheme.label(card, "Body", bodyStr, 21, Color3.fromRGB(228, 242, 255), 2)
	body.Position = UDim2.fromOffset(28, 78)
	body.Size = UDim2.new(1, -56, 0, 144)
	body.TextWrapped = true
	body.ZIndex = 4

	if needsUpgrade then
		local shopBtn = UITheme.glossy(card, "ShopBtn", "OPEN SHOP", "Gold", UDim2.fromOffset(200, 52), 22)
		shopBtn.AnchorPoint = Vector2.new(0.5, 1)
		shopBtn.Position = UDim2.new(0.32, 0, 1, -24)
		shopBtn.ZIndex = 5
		shopBtn.Activated:Connect(function()
			closeResultModal()
			Windows.open("Shop")
		end)

		local closeBtn = UITheme.glossy(card, "CloseBtn", "LATER", "Blue", UDim2.fromOffset(170, 52), 22)
		closeBtn.AnchorPoint = Vector2.new(0.5, 1)
		closeBtn.Position = UDim2.new(0.72, 0, 1, -24)
		closeBtn.ZIndex = 5
		closeBtn.Activated:Connect(closeResultModal)
	else
		local closeBtn = UITheme.glossy(card, "CloseBtn", "TRY AGAIN", "Blue", UDim2.fromOffset(210, 52), 22)
		closeBtn.AnchorPoint = Vector2.new(0.5, 1)
		closeBtn.Position = UDim2.new(0.5, 0, 1, -24)
		closeBtn.ZIndex = 5
		closeBtn.Activated:Connect(closeResultModal)
	end

	Juice.punch(card, 0.82, 0.3)
end

---------------------------------------------------------------------------
-- Cutscene Choreography (01 Enter -> 02 Awakens -> 03 Battle Begins)
---------------------------------------------------------------------------

local function playCutscene(guardianId: string, data: any)
	if inCutscene then
		return
	end
	inCutscene = true
	skipRequested = false
	activeGuardianId = guardianId
	Windows.close() -- close any open menu so cutscene is unobstructed
	setMainHudVisible(false)

	local camera = Workspace.CurrentCamera
	local bossPos: Vector3 = data.bossPos
	local bossLook: Vector3 = data.bossLook
	local isGolem = (guardianId == "Golem")
	local isRetry = data.isRetry == true

	titleMain.Text = data.name or guardianId
	titleSub.Text = `— {data.title or "Guardian"} —`
	titleHolder.Visible = false
	skipBtn.Visible = isRetry
	cutsceneGui.Enabled = true

	-- Slide cinema bars in
	TweenService:Create(topBar, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.new(0, 0, 0, 0) }):Play()
	TweenService:Create(botBar, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.new(0, 0, 1, 0) }):Play()

	-- Dramatic aura ring (only for Frosty; Golem starts dormant as frozen rocks!)
	if not isGolem then
		setAuraRing(bossPos, data.arenaY or bossPos.Y, 18, Color3.fromRGB(90, 232, 255))
	end

	local ok, err = pcall(function()
		if not camera then
			return
		end
		camera.CameraType = Enum.CameraType.Scriptable

		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local startCF = camera.CFrame

		-- Frame the full body cleanly (28-stud Golem & 28.5-stud Frosty)
		local focusHeight = if isGolem then 15 else 18
		local camDist = if isGolem then 38 else 30
		local camHeight = if isGolem then 16 else 14
		local bossFocus = bossPos + Vector3.new(0, focusHeight, 0)
		local rightVec = bossLook:Cross(Vector3.yAxis)
		if rightVec.Magnitude < 0.01 then
			rightVec = Vector3.xAxis
		else
			rightVec = rightVec.Unit
		end

		local shotA = CFrame.lookAt(bossPos + bossLook * camDist + rightVec * (camDist * 0.16) + Vector3.new(0, camHeight, 0), bossFocus)
		local shotB = CFrame.lookAt(bossPos + bossLook * (camDist * 0.96) - rightVec * (camDist * 0.18) + Vector3.new(0, camHeight + 2.5, 0), bossFocus)

		-- Glide from player toward the dormant/resting Guardian
		local glideTime = if isRetry then 0.55 else 1.05
		local t0 = os.clock()
		while os.clock() - t0 < glideTime and not skipRequested do
			local a = math.clamp((os.clock() - t0) / glideTime, 0, 1)
			local eased = 1 - (1 - a) ^ 3
			camera.CFrame = startCF:Lerp(shotA, eased)
			RunService.RenderStepped:Wait()
		end

		-- Awakening choreography
		if not skipRequested then
			if isGolem then
				-- Beat 1: Frozen rocks crack, cyan eyes & chest core ignite!
				Juice.sound("Crack", { volume = 0.85, speed = 0.78 })
				Juice.burst(bossPos + Vector3.new(0, 14, 0), Color3.fromRGB(108, 242, 255), { count = 24, size = 1.2 })
				local crackWait = if isRetry then 0.35 else 0.78
				local tc = os.clock()
				while os.clock() - tc < crackWait and not skipRequested do
					local a = math.clamp((os.clock() - tc) / crackWait, 0, 1)
					camera.CFrame = shotA:Lerp(shotB, a * 0.35)
					RunService.RenderStepped:Wait()
				end

				-- Beat 2: Dormant rock mound shatters + Golem rises and performs Ground Slam!
				if not skipRequested then
					Juice.chunks(bossPos + Vector3.new(0, 8, 0), Color3.fromRGB(82, 114, 166), Enum.Material.Slate, 14, 2.0)
					Juice.chunks(bossPos + Vector3.new(0, 12, 0), Color3.fromRGB(115, 224, 255), Enum.Material.Ice, 12, 1.6)
					Juice.sound("Shatter", { volume = 0.9, speed = 0.7 })

					local slamWait = if isRetry then 0.3 else 0.65
					local ts = os.clock()
					while os.clock() - ts < slamWait and not skipRequested do
						local a = math.clamp((os.clock() - ts) / slamWait, 0, 1)
						camera.CFrame = shotA:Lerp(shotB, 0.35 + a * 0.3)
						RunService.RenderStepped:Wait()
					end
				end

				-- Beat 3: Ground Slam impact shockwave + GLACIER GOLEM title card!
				if not skipRequested then
					Juice.ring(bossPos + Vector3.new(0, 0.5, 0), Color3.fromRGB(96, 240, 255), 48, 0.9)
					Juice.burst(bossPos + Vector3.new(0, 4, 0), Color3.fromRGB(145, 244, 255), { count = 46, size = 1.7, speed = NumberRange.new(18, 38) })
					Juice.shake(0.14)
					Juice.sound("Shatter", { volume = 0.95, speed = 0.65 })
					Juice.sound("Chime", { volume = 0.75, speed = 0.8 })

					titleHolder.Visible = true
					Juice.punch(titleHolder, 0.74, 0.32)

					local holdTime = if isRetry then 0.65 else 1.45
					local th = os.clock()
					while os.clock() - th < holdTime and not skipRequested do
						local a = math.clamp((os.clock() - th) / holdTime, 0, 1)
						camera.CFrame = shotA:Lerp(shotB, 0.65 + a * 0.35)
						RunService.RenderStepped:Wait()
					end
				end
			else
				-- Frosty awakening beat
				Juice.ring(bossPos + Vector3.new(0, 0.5, 0), Color3.fromRGB(96, 238, 255), 28, 0.85)
				Juice.burst(bossFocus, Color3.fromRGB(120, 240, 255), { count = 42, size = 1.4, speed = NumberRange.new(16, 36) })
				Juice.shake(0.12)
				Juice.sound("Crack", { volume = 0.85, speed = 0.78 })
				Juice.sound("Chime", { volume = 0.75, speed = 0.85 })

				titleHolder.Visible = true
				Juice.punch(titleHolder, 0.72, 0.32)

				local holdTime = if isRetry then 0.9 else 2.05
				local t1 = os.clock()
				while os.clock() - t1 < holdTime and not skipRequested do
					local a = math.clamp((os.clock() - t1) / holdTime, 0, 1)
					camera.CFrame = shotA:Lerp(shotB, a)
					RunService.RenderStepped:Wait()
				end
			end
		end

		titleHolder.Visible = false

		-- Return smoothly behind the player facing the Guardian (03 BATTLE BEGINS)
		if root and not skipRequested then
			local toBoss = Vector3.new(bossPos.X - root.Position.X, 0, bossPos.Z - root.Position.Z)
			local dir = if toBoss.Magnitude > 1 then toBoss.Unit else -bossLook
			local returnPos = root.Position - dir * 16 + Vector3.new(0, 7.5, 0)
			local returnLook = bossPos + Vector3.new(0, 13, 0)
			local endCF = CFrame.lookAt(returnPos, returnLook)
			local fromCF = camera.CFrame
			local backTime = if isRetry then 0.35 else 0.7
			local t2 = os.clock()
			while os.clock() - t2 < backTime and not skipRequested do
				local a = math.clamp((os.clock() - t2) / backTime, 0, 1)
				local eased = a * a * (3 - 2 * a)
				camera.CFrame = fromCF:Lerp(endCF, eased)
				RunService.RenderStepped:Wait()
			end
		end
	end)

	if not ok then
		warn(`[GuardianController] cutscene error: {err}`)
	end

	-- Restore camera & UI cleanly
	if camera then
		camera.CameraType = Enum.CameraType.Custom
	end
	TweenService:Create(topBar, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.new(0, 0, 0, -74) }):Play()
	TweenService:Create(botBar, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.new(0, 0, 1, 74) }):Play()
	task.delay(0.3, function()
		if not inCutscene then
			cutsceneGui.Enabled = false
		end
	end)

	inCutscene = false
	setMainHudVisible(true)
	cutsceneDoneRemote:FireServer(guardianId)
end

---------------------------------------------------------------------------
-- Live HUD & 3D FX Frame Update
---------------------------------------------------------------------------

local function updateFrame(dt: number)
	-- Animate rotating frost beams during BreakIce
	if beamMeta and #beamParts > 0 then
		local now = os.clock()
		local active = now >= beamMeta.activeAt
		local elapsed = if active then (now - beamMeta.activeAt) else 0
		local baseAngle = beamMeta.startAngle + elapsed * beamMeta.speed
		local step = (math.pi * 2) / beamMeta.count
		local pulse = 0.5 + 0.5 * math.sin(now * 24)
		for i, b in ipairs(beamParts) do
			if b.Parent then
				local a = baseAngle + (i - 1) * step
				local dir = Vector3.new(math.cos(a), 0, math.sin(a))
				local len = beamMeta.length
				local startPos = Vector3.new(beamMeta.bossPos.X, beamMeta.arenaY + 1.4, beamMeta.bossPos.Z)
				local mid = startPos + dir * (len * 0.5)
				b.CFrame = CFrame.lookAt(mid, mid + dir)
				if active then
					b.Size = Vector3.new(1.5 + pulse * 0.35, 1.4 + pulse * 0.3, len)
					b.Transparency = 0.14
					b.Color = Color3.fromRGB(96, 238, 255)
				else
					b.Size = Vector3.new(0.4, 0.25, len)
					b.Transparency = 0.55 + pulse * 0.25
					b.Color = Color3.fromRGB(190, 246, 255)
				end
			end
		end
	end

	-- Pulse aura ring gently
	if auraRing and auraRing.Parent then
		local pulse = 0.5 + 0.5 * math.sin(os.clock() * 4.5)
		local tr = 0.12 + pulse * 0.22
		for _, ch in ipairs(auraRing:GetChildren()) do
			if ch:IsA("BasePart") then
				ch.Transparency = tr
			end
		end
	end

	-- Sync Boss & Player HP bars from replicated Attributes
	if not activeGuardianId or inCutscene then
		return
	end
	local model = GuardianController.activeGuardianModel()
	if not model then
		return
	end

	local state = model:GetAttribute("State") :: string?
	local behavior = model:GetAttribute("Behavior") :: string?
	local hp = model:GetAttribute("Health") :: number? or 0
	local maxHp = math.max(1, (model:GetAttribute("MaxHealth") :: number?) or 1)
	local shield = model:GetAttribute("Shield") :: number? or 0
	local maxShield = math.max(1, (model:GetAttribute("MaxShield") :: number?) or 1)
	local shieldTime = model:GetAttribute("ShieldTimeLeft") :: number? or 0
	local exposedTime = model:GetAttribute("ExposedTimeLeft") :: number? or 0
	local armorLeft = (model:GetAttribute("ArmorRemaining") :: number?) or 0

	local hpFrac = math.clamp(hp / maxHp, 0, 1)
	if hpFrac < lastBossHpFrac - 0.002 then
		Juice.punch(bossFrame, 1.025, 0.12)
	end
	lastBossHpFrac = hpFrac
	ghostBossHpFrac = math.max(hpFrac, ghostBossHpFrac - dt * 0.55)

	hpFill.Size = UDim2.fromScale(hpFrac, 1)
	hpGhost.Size = UDim2.fromScale(ghostBossHpFrac, 1)
	hpText.Text = `{Format.coins(math.ceil(hp))} / {Format.coins(maxHp)}`

	if behavior == "Golem" then
		if state == "Exposed" then
			phaseBadge.BackgroundColor3 = Color3.fromRGB(245, 168, 22)
			phaseBadgeText.Text = "CORE EXPOSED — 1.9x!"
			subBar.Visible = true
			subFill.BackgroundColor3 = Color3.fromRGB(255, 214, 72)
			subFill.Size = UDim2.fromScale(math.clamp(exposedTime / 2.6, 0, 1), 1)
			subText.Text = string.format("AIM AT THE GLOWING CORE! (%.1fs)", exposedTime)
		else
			local phaseNum = 5 - armorLeft -- 1..5
			if armorLeft == 0 then
				phaseBadge.BackgroundColor3 = Color3.fromRGB(224, 56, 128)
				phaseBadgeText.Text = "FINAL CORE PHASE!"
				subBar.Visible = true
				subFill.BackgroundColor3 = Color3.fromRGB(110, 246, 255)
				subFill.Size = UDim2.fromScale(1, 1)
				subText.Text = "ARMOR SHATTERED — MAGIC CORE FULLY EXPOSED!"
			else
				phaseBadge.BackgroundColor3 = if phaseNum >= 3 then Color3.fromRGB(36, 152, 246) else Color3.fromRGB(52, 134, 214)
				phaseBadgeText.Text = `PHASE {phaseNum} — GLACIER ASSAULT`
				subBar.Visible = true
				subFill.BackgroundColor3 = Color3.fromRGB(96, 224, 255)
				subFill.Size = UDim2.fromScale(armorLeft / 4, 1)
				subText.Text = `ICE ARMOR: {armorLeft} / 4 SECTIONS  (Aim at Chest Core for Bonus!)`
			end
		end
	elseif state == "BreakIce" then
		phaseBadge.BackgroundColor3 = Color3.fromRGB(22, 168, 240)
		phaseBadgeText.Text = "BREAK THE ICE!"
		subBar.Visible = true
		subFill.BackgroundColor3 = Color3.fromRGB(80, 232, 255)
		subFill.Size = UDim2.fromScale(math.clamp(shield / maxShield, 0, 1), 1)
		subText.Text = string.format("ICE SHIELD: %d  (%.1fs)", math.ceil(shield), shieldTime)
	elseif state == "Exposed" then
		phaseBadge.BackgroundColor3 = Color3.fromRGB(245, 168, 22)
		phaseBadgeText.Text = "EXPOSED — 2.0x DMG!"
		subBar.Visible = true
		subFill.BackgroundColor3 = Color3.fromRGB(255, 206, 62)
		local g = GuardianConfig.get(activeGuardianId)
		local dur = if g then g.exposedDuration else 7.5
		subFill.Size = UDim2.fromScale(math.clamp(exposedTime / dur, 0, 1), 1)
		subText.Text = string.format("EXPOSED GUARDIAN! MELT FAST (%.1fs)", exposedTime)
	else
		phaseBadge.BackgroundColor3 = Color3.fromRGB(235, 92, 34)
		phaseBadgeText.Text = "HEAT & DODGE"
		subBar.Visible = false
	end

	-- Player HP bar
	local pHp = (player:GetAttribute("GuardianHP") :: number?) or GuardianConfig.PLAYER_MAX_HP
	local pFrac = math.clamp(pHp / GuardianConfig.PLAYER_MAX_HP, 0, 1)
	playerHpFill.Size = UDim2.fromScale(pFrac, 1)
	playerHpText.Text = `{math.ceil(pHp)} / {GuardianConfig.PLAYER_MAX_HP}`
	if pFrac <= 0.28 then
		playerHpFill.BackgroundColor3 = Color3.fromRGB(245, 62, 68)
	elseif pFrac <= 0.55 then
		playerHpFill.BackgroundColor3 = Color3.fromRGB(248, 198, 48)
	else
		playerHpFill.BackgroundColor3 = Color3.fromRGB(54, 224, 92)
	end
	if pHp < lastPlayerHp then
		Juice.punch(playerHpFrame, 1.12, 0.2)
	end
	lastPlayerHp = pHp
end

---------------------------------------------------------------------------
-- Server Event Handler
---------------------------------------------------------------------------

local function onGuardianEvent(kind: string, guardianId: string, payload: any)
	if kind == "CutsceneStart" then
		closeResultModal()
		clearCombatFX()
		battleGui.Enabled = false
		task.spawn(playCutscene, guardianId, payload)

	elseif kind == "BattleStart" then
		closeResultModal()
		activeGuardianId = guardianId
		lastBossHpFrac = 1
		ghostBossHpFrac = 1
		lastPlayerHp = GuardianConfig.PLAYER_MAX_HP
		bossTitleLabel.Text = `❄  {payload.name or guardianId}  ❄`
		hintToast.Visible = false
		battleGui.Enabled = true
		Juice.punch(bossFrame, 0.85, 0.28)
		if payload.behavior ~= "Golem" then
			setAuraRing(payload.bossPos, payload.arenaY or payload.bossPos.Y, 18, Color3.fromRGB(90, 232, 255))
		end

	elseif kind == "TelegraphAttack" then
		playTelegraphAttack(payload.origin, payload.target, payload.radius, payload.delay, payload.isBoulder == true)

	elseif kind == "GolemGroundSlam" then
		playGolemGroundSlam(payload.origin, payload.arenaY, payload.windup, payload.slamRadius, payload.waveRadius)

	elseif kind == "GolemCrystalEruption" then
		playGolemCrystalEruption(payload.spots, payload.radius, payload.delay, payload.arenaY)

	elseif kind == "GolemFrozenPatch" then
		playGolemFrozenPatch(payload.pos, payload.radius, payload.duration)

	elseif kind == "GolemCorePulse" then
		playGolemCorePulse(payload.origin, payload.arenaY, payload.chargeTime, payload.orbCount, payload.startAngle, payload.range)

	elseif kind == "GolemArmorBroken" then
		Juice.chunks(payload.bossPos + Vector3.new(0, 14, 0), Color3.fromRGB(102, 218, 255), Enum.Material.Glass, 18, 2.0)
		Juice.burst(payload.bossPos + Vector3.new(0, 15, 0), Color3.fromRGB(140, 246, 255), { count = 34, size = 1.5 })
		Juice.ring(payload.bossPos + Vector3.new(0, 0.5, 0), Color3.fromRGB(115, 244, 255), 32, 0.65)
		Juice.sound("Shatter", { volume = 0.95 })
		Juice.shake(0.14)
		Juice.popText(payload.bossPos + Vector3.new(0, 24, 0), `{payload.armorName} SHATTERED!`, Color3.fromRGB(128, 246, 255), {
			size = 42, rise = 5, duration = 1.4,
		})
		showHintBanner(`{payload.armorName} shattered! Aim at the glowing Magic Core for bonus damage!`, 3.6)

	elseif kind == "GolemCoreOverheat" then
		Juice.burst(payload.bossPos + Vector3.new(0, 15, 0), Color3.fromRGB(255, 224, 96), { count = 26, size = 1.4 })
		Juice.popText(payload.bossPos + Vector3.new(0, 22, 0), "CORE OVERHEATED! 1.9x DMG!", Color3.fromRGB(255, 224, 92), {
			size = 40, rise = 4, duration = 1.3,
		})

	elseif kind == "PlayerChilled" then
		Juice.flash(Color3.fromRGB(120, 226, 255), 0.2, 0.25)
		showHintBanner("CHILLED by Frozen Trail! Step off the ice slick!", 2.0)

	elseif kind == "PhaseBreakIce" then
		if steamEmitterPart then
			steamEmitterPart:Destroy()
			steamEmitterPart = nil
		end
		spawnIceShell(guardianId, payload.bossPos)
		spawnFrostBeams(payload.bossPos, payload.arenaY, payload.beamCount, payload.beamSpeed, payload.beamLength, payload.beamStartAngle, payload.telegraphDelay)
		Juice.ring(payload.bossPos + Vector3.new(0, 0.5, 0), Color3.fromRGB(96, 236, 255), 34, 0.6)
		Juice.shake(0.1)
		Juice.sound("Crack", { volume = 0.9, speed = 0.8 })
		showHintBanner("ICE SHIELD UP! Dodge the frost beams & melt the shield fast!", 3.8)

	elseif kind == "ShieldBroken" then
		clearBeams()
		if iceShellModel then
			iceShellModel:Destroy()
			iceShellModel = nil
		end
		Juice.chunks(payload.bossPos + Vector3.new(0, 12, 0), Color3.fromRGB(110, 225, 255), Enum.Material.Glass, 18, 2.2)
		Juice.burst(payload.bossPos + Vector3.new(0, 10, 0), Color3.fromRGB(255, 212, 92), { count = 40, size = 1.6 })
		Juice.ring(payload.bossPos + Vector3.new(0, 0.4, 0), Color3.fromRGB(255, 168, 56), payload.arenaRadius * 0.72, 0.75)
		Juice.flash(Color3.fromRGB(255, 224, 150), 0.3, 0.3)
		Juice.shake(0.15)
		Juice.sound("Shatter", { volume = 1.0 })
		Juice.popText(payload.bossPos + Vector3.new(0, 22, 0), "SHIELD BROKEN! 2.0x DMG!", Color3.fromRGB(255, 220, 86), {
			size = 46, rise = 6, duration = 1.5,
		})
		setAuraRing(payload.arenaCenter, payload.arenaY, payload.arenaRadius * 0.72, Color3.fromRGB(255, 146, 52))
		spawnExposedSteam(payload.bossPos, guardianId)

	elseif kind == "PhaseHeatDodge" then
		if steamEmitterPart then
			steamEmitterPart:Destroy()
			steamEmitterPart = nil
		end
		local g = GuardianConfig.get(guardianId)
		if g and g.behavior ~= "Golem" then
			setAuraRing(g.bossPos, g.arenaY, 18, Color3.fromRGB(90, 232, 255))
		end

	elseif kind == "FrostNova" then
		clearBeams()
		if iceShellModel then
			iceShellModel:Destroy()
			iceShellModel = nil
		end
		Juice.ring(payload.bossPos + Vector3.new(0, 0.6, 0), Color3.fromRGB(130, 235, 255), 55, 0.75)
		Juice.flash(Color3.fromRGB(140, 226, 255), 0.45, 0.4)
		Juice.shake(0.16)
		Juice.sound("Shatter", { volume = 0.9, speed = 0.7 })
		Juice.popText(payload.bossPos + Vector3.new(0, 20, 0), `FROST NOVA! +{payload.heal} HP`, Color3.fromRGB(136, 238, 255), {
			size = 44, rise = 5, duration = 1.4,
		})
		if payload.hint and payload.hint.needsUpgrade then
			showHintBanner(
				`Heater too weak! Upgrade to {payload.hint.recommendedTool} ({Format.coins(payload.hint.recommendedPrice)} coins) at the Shop!`,
				5.5
			)
		else
			showHintBanner("Ice Shield didn't break in time! Focus your beam on the shield!", 4.0)
		end

	elseif kind == "PlayerHit" then
		Juice.flash(Color3.fromRGB(255, 72, 72), 0.32, 0.22)
		Juice.shake(0.1)
		Juice.sound("Beat", { volume = 0.7, speed = 1.15 })

	elseif kind == "PlayerDefeated" then
		activeGuardianId = nil
		battleGui.Enabled = false
		clearCombatFX()
		showDefeatModal(payload)

	elseif kind == "Retreated" then
		activeGuardianId = nil
		battleGui.Enabled = false
		clearCombatFX()
		if payload and payload.needsUpgrade then
			showDefeatModal(payload)
		end

	elseif kind == "Victory" then
		activeGuardianId = nil
		battleGui.Enabled = false
		clearCombatFX()
		if payload.behavior == "Golem" and payload.bossPos then
			-- Golem collapse -> core flare -> icy burst -> Victory modal
			Juice.chunks(payload.bossPos + Vector3.new(0, 14, 0), Color3.fromRGB(108, 224, 255), Enum.Material.Glass, 22, 2.2)
			Juice.sound("Crack", { volume = 0.9, speed = 0.7 })
			Juice.shake(0.12)
			task.delay(1.15, function()
				Juice.burst(payload.bossPos + Vector3.new(0, 12, 0), Color3.fromRGB(130, 248, 255), { count = 72, size = 2.2, speed = NumberRange.new(20, 48) })
				Juice.ring(payload.bossPos + Vector3.new(0, 0.6, 0), Color3.fromRGB(115, 246, 255), 58, 0.95)
				Juice.flash(Color3.fromRGB(200, 250, 255), 0.5, 0.5)
				Juice.shake(0.16)
				Juice.sound("Shatter", { volume = 1.0 })
				showVictoryModal(payload)
			end)
		else
			if payload.bossPos then
				Juice.burst(payload.bossPos + Vector3.new(0, 14, 0), Color3.fromRGB(255, 236, 110), { count = 65, size = 2.0, speed = NumberRange.new(18, 42) })
				Juice.chunks(payload.bossPos + Vector3.new(0, 12, 0), Color3.fromRGB(235, 245, 255), Enum.Material.Snow, 22, 2.4)
				Juice.ring(payload.bossPos + Vector3.new(0, 0.6, 0), Color3.fromRGB(255, 226, 98), 52, 0.9)
			end
			Juice.flash(Color3.fromRGB(255, 250, 210), 0.45, 0.45)
			Juice.shake(0.16)
			Juice.sound("Shatter", { volume = 1.0 })
			showVictoryModal(payload)
		end
	end
end

function GuardianController.start()
	remotes = ReplicatedStorage:WaitForChild("Remotes") :: Folder
	cutsceneDoneRemote = remotes:WaitForChild("GuardianCutsceneDone") :: RemoteEvent
	retreatRemote = remotes:WaitForChild("GuardianRetreat") :: RemoteEvent

	buildCutsceneUI()
	buildBattleHUD()
	buildResultGui()

	;(remotes:WaitForChild("GuardianEvent") :: RemoteEvent).OnClientEvent:Connect(function(kind, guardianId, payload)
		local ok, err = pcall(onGuardianEvent, kind, guardianId, payload)
		if not ok then
			warn(`[GuardianController] event '{tostring(kind)}' error: {err}`)
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		local ok, err = pcall(updateFrame, dt)
		if not ok then
			warn(`[GuardianController] frame error: {err}`)
		end
	end)

	player.CharacterRemoving:Connect(function()
		if inCutscene then
			inCutscene = false
			cutsceneGui.Enabled = false
			setMainHudVisible(true)
			if Workspace.CurrentCamera then
				Workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
			end
		end
		activeGuardianId = nil
		battleGui.Enabled = false
		clearCombatFX()
	end)
end

return GuardianController
