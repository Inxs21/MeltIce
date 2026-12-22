--!strict
-- SanctuaryBorderFX
-- 1. Drives smooth, restrained pulsing on Enchanted Ice & Black Ice emissive
--    sanctuary components (SurfaceAppearance.EmissiveStrength) via CollectionService
--    at ~20 Hz with camera distance culling.
-- 2. Plays a high-dopamine physical transformation & celebration animation whenever
--    any Sanctuary plot upgrades its slot count or evolves to a new border tier!

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BorderConfig = require(Shared.Config.SanctuaryBorderConfig)
local EconomyConfig = require(Shared.Config.EconomyConfig)
local Juice = require(script.Parent.Juice)

local SanctuaryBorderFX = {}

local localPlayer = Players.LocalPlayer
local TAG = "SanctuaryPulse"
local UPDATE_INTERVAL = 1 / 20
local MAX_DIST_SQ = 190 * 190
local MAX_ANIM_DIST = 260

type Entry = {
	part: BasePart,
	sa: SurfaceAppearance,
	base: number,
	amp: number,
	speed: number,
	phase: number,
}

local entries: { [Instance]: Entry } = {}
local activeAnimPlots: { [Model]: boolean } = {}
local started = false

local function register(inst: Instance)
	if not inst:IsA("BasePart") then
		return
	end
	local sa = inst:FindFirstChildWhichIsA("SurfaceAppearance")
	if not sa then
		return
	end
	entries[inst] = {
		part = inst,
		sa = sa,
		base = tonumber(inst:GetAttribute("PulseBase")) or 2.5,
		amp = tonumber(inst:GetAttribute("PulseAmp")) or 0.5,
		speed = tonumber(inst:GetAttribute("PulseSpeed")) or 1.4,
		phase = tonumber(inst:GetAttribute("PulsePhase")) or 0,
	}
end

local function unregister(inst: Instance)
	entries[inst] = nil
end

---------------------------------------------------------------------------
-- Dopamine Plot Upgrade Animation
---------------------------------------------------------------------------

local function collectVisualParts(plot: Model): { BasePart }
	local list: { BasePart } = {}
	for _, containerName in ipairs({ "BorderThemeModel", "NameSign" }) do
		local container = plot:FindFirstChild(containerName)
		if container then
			for _, d in ipairs(container:GetDescendants()) do
				if d:IsA("BasePart") and d.Transparency < 0.95 then
					table.insert(list, d)
				end
			end
		end
	end
	return list
end

function SanctuaryBorderFX.playUpgradeAnimation(
	plotIndex: number,
	newSlots: number,
	_oldTheme: string,
	newTheme: string,
	tierChanged: boolean,
	ownerUserId: number
)
	local map = Workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("SanctuaryPlots")
	local plot = plots and plots:FindFirstChild(`Plot_{plotIndex}`) :: Model?
	if not plot then
		return
	end

	local pad = (plot.PrimaryPart or plot:FindFirstChild("Pad")) :: BasePart?
	if not pad then
		return
	end

	local isOwner = (localPlayer and localPlayer.UserId == ownerUserId)
	local cam = Workspace.CurrentCamera
	if not isOwner and cam and (cam.CFrame.Position - pad.Position).Magnitude > MAX_ANIM_DIST then
		return
	end

	-- Prevent overlapping transforms if a player clicks upgrade twice rapidly
	if activeAnimPlots[plot] then
		return
	end
	activeAnimPlots[plot] = true

	local surfaceY = pad.Position.Y + pad.Size.Y / 2
	local center = Vector3.new(pad.Position.X, surfaceY, pad.Position.Z)
	local doorAttr = plot:GetAttribute("DoorPoint")
	local gatePos = if typeof(doorAttr) == "Vector3"
		then Vector3.new(doorAttr.X, surfaceY, doorAttr.Z)
		else center + Vector3.new(0, 0, -14)
	local frontDir = (gatePos - center)
	frontDir = if frontDir.Magnitude > 0.1 then Vector3.new(frontDir.X, 0, frontDir.Z).Unit else Vector3.new(0, 0, -1)
	local frame = CFrame.lookAt(center, center + frontDir)

	local accent, secondary = BorderConfig.tierAccent(newTheme)
	local themeSpec = BorderConfig.get(newTheme)
	local themeTitle = if themeSpec then themeSpec.displayName else newTheme
	local H = BorderConfig.HALF_SPAN
	local corners = {
		(frame * CFrame.new(-H, 0.4, -H)).Position,
		(frame * CFrame.new( H, 0.4, -H)).Position,
		(frame * CFrame.new( H, 0.4,  H)).Position,
		(frame * CFrame.new(-H, 0.4,  H)).Position,
	}

	-- Gather visual border parts & sort by distance from the entrance gate for a cascading wave!
	local parts = collectVisualParts(plot)
	local restCF: { [BasePart]: CFrame } = {}
	local restSize: { [BasePart]: Vector3 } = {}
	local maxDist = 1
	for _, p in ipairs(parts) do
		restCF[p] = p.CFrame
		restSize[p] = p.Size
		local d = (p.Position - gatePos).Magnitude
		if d > maxDist then
			maxDist = d
		end
	end
	table.sort(parts, function(a, b)
		return (a.Position - gatePos).Magnitude < (b.Position - gatePos).Magnitude
	end)

	-- 1. Immediate tactile audio & anticipation hit
	if isOwner then
		Juice.sound("Crack", { volume = 0.7, speed = if tierChanged then 0.92 else 1.15 })
		Juice.shake(if tierChanged then 0.35 else 0.20)
		Juice.fovPunch(if tierChanged then 7.5 else 3.5)
	end

	-- Ground shockwave blasting outward from the plot center
	Juice.ring(center + Vector3.new(0, 0.25, 0), accent, if tierChanged then 24 else 17, if tierChanged then 0.72 else 0.50)

	if tierChanged then
		-- =================================================================
		-- MAJOR TIER EVOLUTION: Cascading spring rise + 4 corner pillars +
		-- crystal bursts + screen flash + fanfare + confetti!
		-- =================================================================
		-- Drop all visual pieces underground at tiny scale, then spring them up in a wave from the gate!
		for _, p in ipairs(parts) do
			local cf = restCF[p]
			local sz = restSize[p]
			p.CFrame = cf * CFrame.new(0, -3.2, 0)
			p.Size = sz * Vector3.new(0.25, 0.15, 0.25)
		end

		local waveDuration = 0.65
		local popTime = 0.46
		for i, p in ipairs(parts) do
			local frac = (p.Position - gatePos).Magnitude / maxDist
			local delayT = frac * waveDuration
			local targetCF = restCF[p]
			local targetSz = restSize[p]
			task.delay(delayT, function()
				if not p.Parent then return end
				TweenService:Create(p, TweenInfo.new(popTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
					CFrame = targetCF,
					Size = targetSz,
				}):Play()
				if isOwner and i % 10 == 1 then
					Juice.sound("Pop", { volume = 0.45, speed = 0.95 + frac * 0.55 })
				end
			end)
		end

		-- Secondary shockwave & corner light pillars at wave midpoint
		task.delay(0.18, function()
			Juice.ring(center + Vector3.new(0, 0.3, 0), secondary, 28, 0.85)
			for idx, cPos in ipairs(corners) do
				task.delay((idx - 1) * 0.08, function()
					Juice.pillar(cPos, if idx % 2 == 1 then accent else secondary, 28, 1.55)
					Juice.burst(cPos + Vector3.new(0, 2.5, 0), accent, {
						count = 26,
						speed = NumberRange.new(10, 24),
						size = 0.9,
						lifetime = NumberRange.new(0.6, 1.2),
					})
					Juice.chunks(cPos + Vector3.new(0, 1.8, 0), accent, Enum.Material.Ice, 5, 0.55)
				end)
			end
			Juice.burst(gatePos + Vector3.new(0, 2.5, 0), secondary, {
				count = 36,
				speed = NumberRange.new(14, 30),
				size = 1.05,
			})
		end)

		-- Owner climax dopamine: screen flash, big fanfare, confetti shower, triumphant 3D popText!
		task.delay(0.28, function()
			if isOwner then
				Juice.flash(accent, 0.34, 0.48)
				Juice.shake(0.55)
				Juice.sound("RevealBig", { volume = 0.95 })
				Juice.sound("Tada", { volume = 0.85, speed = 1.04 })
				Juice.confetti(58, Vector2.new(0.5, 0.42), {
					accent, secondary, Color3.fromRGB(255, 224, 92), Color3.fromRGB(255, 255, 255),
				})
			end
			Juice.popText(gatePos + Vector3.new(0, 5.5, 0), `★ {string.upper(themeTitle)}! ★`, accent, {
				size = 44,
				rise = 5.5,
				duration = 2.0,
				spread = 0.4,
			})
			task.delay(0.22, function()
				Juice.popText(gatePos + Vector3.new(0, 3.6, 0), `NOW {newSlots}/{EconomyConfig.SANCTUARY_MAX_SLOTS} PET SLOTS`, Color3.fromRGB(255, 232, 120), {
					size = 32,
					rise = 4.2,
					duration = 1.7,
					spread = 0.3,
				})
			end)
		end)

		-- Guarantee exact rest state after animation finishes
		task.delay(waveDuration + popTime + 0.15, function()
			for _, p in ipairs(parts) do
				if p.Parent then
					p.CFrame = restCF[p]
					p.Size = restSize[p]
				end
			end
			activeAnimPlots[plot] = nil
		end)
	else
		-- =================================================================
		-- SLOT UPGRADE: Snappy elastic ripple bounce around the entire fence
		-- + sparkle bursts + chime + celebratory popText!
		-- =================================================================
		local waveDuration = 0.38
		for i, p in ipairs(parts) do
			local frac = (p.Position - gatePos).Magnitude / maxDist
			local delayT = frac * waveDuration
			local baseCF = restCF[p]
			local baseSz = restSize[p]
			task.delay(delayT, function()
				if not p.Parent then return end
				local upTween = TweenService:Create(p, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					CFrame = baseCF * CFrame.new(0, 0.72, 0),
					Size = baseSz * Vector3.new(1.06, 1.12, 1.06),
				})
				upTween:Play()
				upTween.Completed:Once(function()
					if not p.Parent then return end
					TweenService:Create(p, TweenInfo.new(0.26, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
						CFrame = baseCF,
						Size = baseSz,
					}):Play()
				end)
				if isOwner and i % 12 == 1 then
					Juice.sound("Pop", { volume = 0.4, speed = 1.05 + frac * 0.4 })
				end
			end)
		end

		-- Gate & front corner sparkle bursts
		Juice.burst(gatePos + Vector3.new(0, 2.2, 0), accent, {
			count = 24,
			speed = NumberRange.new(10, 22),
			size = 0.8,
		})
		for idx = 1, 2 do
			Juice.burst(corners[idx] + Vector3.new(0, 2.2, 0), secondary, {
				count = 16,
				speed = NumberRange.new(8, 18),
				size = 0.7,
			})
		end

		if isOwner then
			Juice.flash(accent, 0.18, 0.28)
			Juice.sound("Chime", { volume = 0.85, speed = 1.0 + (newSlots - 4) * 0.04 })
			Juice.sound("Reveal", { volume = 0.65, speed = 1.08 })
			Juice.confetti(24, Vector2.new(0.5, 0.46), {
				accent, secondary, Color3.fromRGB(255, 224, 92), Color3.fromRGB(255, 255, 255),
			})
		end

		Juice.popText(gatePos + Vector3.new(0, 4.6, 0), `+1 PET SLOT! ({newSlots}/{EconomyConfig.SANCTUARY_MAX_SLOTS})`, Color3.fromRGB(255, 232, 118), {
			size = 36,
			rise = 4.2,
			duration = 1.5,
			spread = 0.3,
		})

		task.delay(waveDuration + 0.50, function()
			for _, p in ipairs(parts) do
				if p.Parent then
					p.CFrame = restCF[p]
					p.Size = restSize[p]
				end
			end
			activeAnimPlots[plot] = nil
		end)
	end
end

function SanctuaryBorderFX.start()
	if started then
		return
	end
	started = true

	for _, inst in ipairs(CollectionService:GetTagged(TAG)) do
		register(inst)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(register)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(unregister)

	-- Listen for server-broadcast sanctuary upgrades
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local upgradedRemote = remotes:WaitForChild("SanctuaryUpgraded") :: RemoteEvent
	upgradedRemote.OnClientEvent:Connect(function(plotIndex, newSlots, oldTheme, newTheme, tierChanged, ownerUserId)
		SanctuaryBorderFX.playUpgradeAnimation(plotIndex, newSlots, oldTheme, newTheme, tierChanged, ownerUserId)
	end)

	local accum = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accum += dt
		if accum < UPDATE_INTERVAL then
			return
		end
		accum = 0

		local cam = Workspace.CurrentCamera
		local camPos = if cam then cam.CFrame.Position else nil
		local now = os.clock()

		for inst, e in pairs(entries) do
			if not inst.Parent then
				entries[inst] = nil
				continue
			end
			if camPos then
				local d = e.part.Position - camPos
				if d:Dot(d) > MAX_DIST_SQ then
					continue
				end
			end
			local strength = e.base + math.sin(now * e.speed + e.phase) * e.amp
			pcall(function()
				(e.sa :: any).EmissiveStrength = strength
			end)
		end
	end)
end

return SanctuaryBorderFX
