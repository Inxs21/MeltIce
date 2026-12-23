--!strict
-- MeltController
-- Picks what the player is aiming at, tells the server when they start and
-- stop, and draws the beam and steam.
--
-- It sends no damage and no progress. The ice's own attributes are the truth;
-- this file only reads them to draw a bar. That is the whole reason an
-- exploiter editing this script gains nothing but a prettier beam.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Palette = require(Shared.Config.Palette)
local ToolConfig = require(Shared.Config.ToolConfig)
local IceConfig = require(Shared.Config.IceConfig)
local GuardianConfig = require(Shared.Config.GuardianConfig)

local UIController = require(script.Parent.UIController)
local Windows = require(script.Parent.Windows)
local Juice = require(script.Parent.Juice)
local GuardianController = require(script.Parent.GuardianController)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

-- Passive ScreenGuis / frames that never block gameplay clicks.
local PASSIVE_GUIS = {
	Toasts = true,
	FrostSkateGui = true,
	GuardianHud = true,
}

local function isGuiReallyVisible(obj: GuiObject): boolean
	local cur: Instance? = obj
	while cur and cur ~= playerGui do
		if cur:IsA("GuiObject") and not cur.Visible then
			return false
		elseif cur:IsA("ScreenGui") then
			if not cur.Enabled or PASSIVE_GUIS[cur.Name] then
				return false
			end
			return true
		end
		cur = cur.Parent
	end
	return false
end

-- Root-level UI hit-test: returns true whenever any window/modal is open OR
-- the mouse/touch pointer is over an interactive HUD element (nav buttons,
-- pills, panels, modals), preventing click-through melting across all UI.
local function isPointerOverUI(): boolean
	if Windows.isBlocked() then
		return true
	end
	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		return false
	end
	local mouse = UserInputService:GetMouseLocation()
	local inset = GuiService:GetGuiInset()
	local hits = playerGui:GetGuiObjectsAtPosition(mouse.X, mouse.Y - inset.Y)
	for _, obj in ipairs(hits) do
		if obj.Name ~= "MeltPanel" and not obj:IsDescendantOf(playerGui:FindFirstChild("Notifications") or playerGui) then
			-- Skip passive notification stack or invisible full-screen containers
			local inPassive = false
			local p: Instance? = obj
			while p and p ~= playerGui do
				if p.Name == "Notifications" or p.Name == "Gains" or p.Name == "MeltPanel" then
					inPassive = true
					break
				end
				p = p.Parent
			end
			if not inPassive and isGuiReallyVisible(obj) then
				if obj:IsA("GuiButton") or obj.Active or obj.BackgroundTransparency < 0.95 then
					return true
				end
				if (obj:IsA("ImageLabel") or obj:IsA("ImageButton")) and obj.Image ~= "" and obj.ImageTransparency < 0.95 then
					return true
				end
			end
		end
	end
	return false
end

local MeltController = {}

local activeIce: Folder
local activeGuardians: Folder? = nil
local remotes: Folder
local meltStart: RemoteEvent
local meltStop: RemoteEvent
local guardianMeltStart: RemoteEvent
local guardianMeltStop: RemoteEvent

local holding = false
local target: Model? = nil
local sentTarget: Model? = nil
local sentGuardianId: string? = nil
local lastSend = 0
local highlight: Highlight
local beam: Part
local steam: ParticleEmitter
local droplets: ParticleEmitter
local beamCore: Part
local sparks: ParticleEmitter
local impactLight: PointLight
local flare: Part
local flareLight: PointLight
local sizzle: Juice.Loop

-- Feel state. All cosmetic.
local charge = 0                 -- 0..1, how long the beam has been firing
local firing = false
local trackedTarget: Model? = nil
local lastHealth = 0
local pendingDamage = 0
local lastNumberAt = 0
local milestonesHit: { [number]: boolean } = {}
local teaseRarity: string? = nil
local teaseShown = false

local MILESTONES = { 0.25, 0.5, 0.75 }
local HEAT_HOT = Color3.fromRGB(255, 248, 210)

local RESEND_INTERVAL = 0.25

local function equippedTool(): ToolConfig.Tool?
	local view = UIController.profile()
	if not view then
		return nil
	end
	return ToolConfig.get(view.equippedTool)
end

local function characterRoot(): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function iceModelFrom(instance: Instance?): Model?
	local node = instance
	while node and node ~= activeIce do
		if node:IsA("Model") and node.Parent == activeIce then
			return node
		end
		node = node.Parent
	end
	return nil
end

-- Can the player actually see this block? The server asks the same question
-- before it applies any heat, so the two must agree: if the client picked
-- targets the server will refuse, the beam would point at ice that never melts.
local function hasSight(model: Model, root: BasePart): boolean
	local core = model.PrimaryPart
	if not core then
		return false
	end
	if (core.Position - root.Position).Magnitude <= 5 then
		return true
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	params.IgnoreWater = true

	for _, lift in ipairs({ 0, 1.6, -1.2 }) do
		local from = root.Position + Vector3.new(0, lift, 0)
		local hit = Workspace:Raycast(from, core.Position - from, params)
		if hit and hit.Instance:IsDescendantOf(model) then
			return true
		end
	end
	return false
end

local function isMeltable(model: Model?, root: BasePart, range: number): boolean
	if not model or model:GetAttribute("Alive") ~= true then
		return false
	end
	local core = model.PrimaryPart
	if not core then
		return false
	end
	if (core.Position - root.Position).Magnitude > range then
		return false
	end
	return hasSight(model, root)
end

-- Pointer devices aim; touch auto-targets, because a thumb cannot aim and move.
local function isGuardianModel(model: Model?): boolean
	return model ~= nil and activeGuardians ~= nil and model.Parent == activeGuardians
end

local function isGuardianMeltable(model: Model?, root: BasePart, tool: ToolConfig.Tool): boolean
	if not model or model:GetAttribute("Alive") ~= true then
		return false
	end
	local state = model:GetAttribute("State")
	if state ~= "HeatDodge" and state ~= "BreakIce" and state ~= "Exposed" then
		return false
	end
	local gId = model:GetAttribute("GuardianId")
	if type(gId) ~= "string" or gId ~= GuardianController.activeGuardianId() then
		return false
	end
	local bossPos = model:GetAttribute("BossPos")
	local hitRadius = (model:GetAttribute("HitRadius") :: number?) or 12
	if typeof(bossPos) ~= "Vector3" then
		return false
	end
	local flatDist = (Vector3.new(root.Position.X, bossPos.Y, root.Position.Z) - bossPos).Magnitude
	return flatDist <= tool.range + hitRadius + GuardianConfig.RANGE_BONUS
end

local function pickTarget(): Model?
	if GuardianController.isInCutscene() or isPointerOverUI() then
		return nil
	end
	local root = characterRoot()
	local tool = equippedTool()
	local camera = Workspace.CurrentCamera
	if not root or not tool or not camera then
		return nil
	end

	-- Inside an active Guardian encounter, prioritize targeting the Guardian
	-- whenever the player aims near it or holds melt in range (making dodge +
	-- heat effortless on PC, mobile, and controller!).
	local activeBoss = GuardianController.activeGuardianModel()
	if activeBoss and isGuardianMeltable(activeBoss, root, tool) then
		if UserInputService.PreferredInput == Enum.PreferredInput.Touch or holding then
			return activeBoss
		end
		-- On desktop hover, check if cursor is pointed near the Guardian
		local mouse = UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
		local bossPos = activeBoss:GetAttribute("BossPos") :: Vector3
		local hitRadius = (activeBoss:GetAttribute("HitRadius") :: number?) or 12
		local aimCenter = bossPos + Vector3.new(0, if activeBoss.Name == "Golem" then 34 else 13, 0)
		local toCenter = aimCenter - ray.Origin
		local proj = toCenter:Dot(ray.Direction)
		if proj > 0 then
			local closest = ray.Origin + ray.Direction * proj
			if (closest - aimCenter).Magnitude <= hitRadius * 1.45 then
				return activeBoss
			end
		end
	end

	local reach = tool.range + IceConfig.RANGE_SLACK

	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		-- Nearest live block that is roughly in front of the camera.
		local best: Model? = nil
		local bestScore = math.huge
		local look = camera.CFrame.LookVector
		for _, model in ipairs(activeIce:GetChildren()) do
			if model:IsA("Model") and isMeltable(model, root, reach) then
				local core = model.PrimaryPart :: BasePart
				local offset = core.Position - root.Position
				local facing = look:Dot(offset.Unit)
				if facing > 0.35 then
					local score = offset.Magnitude * (2 - facing)
					if score < bestScore then
						bestScore = score
						best = model
					end
				end
			end
		end
		return best
	end

	-- Aim with the pointer on mouse and keyboard; with the crosshair on a pad.
	local origin, direction
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		origin = camera.CFrame.Position
		direction = camera.CFrame.LookVector
	else
		local mouse = UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
		origin = ray.Origin
		direction = ray.Direction
	end

	-- Everything is a candidate, and only a hit on ice counts. Including just
	-- the ice folder would let the pointer reach a block standing behind a
	-- tree, which the server would then refuse to melt.
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	params.IgnoreWater = true

	-- The ray starts at the CAMERA but the range is measured from the
	-- CHARACTER, so its length has to cover the gap between them first.
	--
	-- This is why melting failed while zoomed out: at full zoom the camera
	-- sits about thirty studs behind the player, so a fixed length of
	-- reach + 24 was spent crossing that gap and the ray stopped short of a
	-- block the player was standing next to. Nothing was wrong with the
	-- range check or the line of sight; the pointer simply never found the
	-- block to begin with.
	local camGap = (camera.CFrame.Position - root.Position).Magnitude
	local hit = Workspace:Raycast(origin, direction * (camGap + reach + 24), params)
	local model = if hit then iceModelFrom(hit.Instance) else nil
	if isMeltable(model, root, reach) then
		return model
	end

	-- Sticky target: while melt is held, the block being melted stays the
	-- target as long as it is in range and in sight, even when the pointer
	-- slips off it. Blocks shrink into the ground as they melt, so the last
	-- few percent became a sliver the pointer kept missing and the melt
	-- stalled at ~95% (seen in a new-player playtest, 2026-12-21).
	if holding and sentTarget and isMeltable(sentTarget, root, reach) then
		return sentTarget
	end
	return nil
end

local function muzzlePosition(): Vector3?
	local character = player.Character
	if not character then
		return nil
	end
	local tool = character:FindFirstChildOfClass("Tool")
	if tool then
		local nozzle = tool:FindFirstChild("Nozzle")
		if nozzle and nozzle:IsA("BasePart") then
			return nozzle.Position + nozzle.CFrame.LookVector * 0.4
		end
	end
	local root = characterRoot()
	return if root then root.Position + Vector3.new(0, 1, 0) else nil
end

local function buildEffects()
	highlight = Instance.new("Highlight")
	highlight.Name = "MeltTarget"
	highlight.FillTransparency = 0.85
	highlight.OutlineColor = Palette.shade("Heat", 1)
	highlight.FillColor = Palette.shade("Heat", 2)
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = false
	-- Under the camera, not Workspace (v117). Measured in playtest: a Highlight
	-- in Workspace stalled one frame for ~120 ms the first time it turned on
	-- (the "first hover lag"); under the camera it showed no stall across 36
	-- hovers. It is also warmed up once at load (see warmHighlight).
	highlight.Parent = Workspace.CurrentCamera
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		if Workspace.CurrentCamera then
			highlight.Parent = Workspace.CurrentCamera
		end
	end)

	-- The beam is one stretched neon box: no textures, no gradients.
	beam = Instance.new("Part")
	beam.Name = "HeatBeam"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.Material = Enum.Material.Neon
	beam.Color = Palette.shade("Heat", 1)
	beam.Transparency = 0.25
	beam.Size = Vector3.new(0.3, 0.3, 1)
	beam.Parent = Workspace
	beam.Transparency = 1

	local impact = Instance.new("Attachment")
	impact.Name = "Impact"
	impact.Position = Vector3.new(0, 0, -0.5)
	impact.Parent = beam

	steam = Instance.new("ParticleEmitter")
	steam.Name = "Steam"
	steam.Rate = 0
	steam.Lifetime = NumberRange.new(0.5, 1.1)
	steam.Speed = NumberRange.new(5, 11)
	steam.SpreadAngle = Vector2.new(35, 35)
	steam.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(1, 3.4),
	})
	steam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	steam.Color = ColorSequence.new(Palette.shade("Snow", 0))
	steam.LightEmission = 0.4
	steam.Parent = impact

	droplets = Instance.new("ParticleEmitter")
	droplets.Name = "Droplets"
	droplets.Rate = 0
	droplets.Lifetime = NumberRange.new(0.4, 0.8)
	droplets.Speed = NumberRange.new(4, 9)
	droplets.SpreadAngle = Vector2.new(50, 50)
	droplets.Acceleration = Vector3.new(0, -42, 0)
	droplets.Size = NumberSequence.new(0.3)
	droplets.Transparency = NumberSequence.new(0.1)
	droplets.Color = ColorSequence.new(Palette.shade("Ice", 1))
	droplets.Parent = impact

	-- A white-hot core inside the beam, so it reads as energy, not a stick.
	beamCore = beam:Clone()
	beamCore.Name = "HeatBeamCore"
	for _, child in ipairs(beamCore:GetChildren()) do
		child:Destroy()
	end
	beamCore.Color = HEAT_HOT
	beamCore.Parent = Workspace

	sparks = Instance.new("ParticleEmitter")
	sparks.Name = "Sparks"
	sparks.Rate = 0
	sparks.Texture = Juice.TEX.Sparkle
	sparks.LightEmission = 1
	sparks.Lifetime = NumberRange.new(0.25, 0.55)
	sparks.Speed = NumberRange.new(10, 24)
	sparks.SpreadAngle = Vector2.new(70, 70)
	sparks.Acceleration = Vector3.new(0, -30, 0)
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.7),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Color = ColorSequence.new(HEAT_HOT, Palette.shade("Heat", 0))
	sparks.Parent = impact

	impactLight = Instance.new("PointLight")
	impactLight.Color = Palette.shade("Heat", 1)
	impactLight.Range = 14
	impactLight.Brightness = 0
	impactLight.Parent = impact

	-- Muzzle flare: a glowing ball at the nozzle that throbs while firing.
	flare = Instance.new("Part")
	flare.Name = "MuzzleFlare"
	flare.Shape = Enum.PartType.Ball
	flare.Anchored = true
	flare.CanCollide = false
	flare.CanQuery = false
	flare.CanTouch = false
	flare.Material = Enum.Material.Neon
	flare.Color = HEAT_HOT
	flare.Transparency = 1
	flare.Size = Vector3.one * 0.8
	flare.Parent = Workspace
	flareLight = Instance.new("PointLight")
	flareLight.Color = Palette.shade("Heat", 1)
	flareLight.Range = 10
	flareLight.Brightness = 0
	flareLight.Parent = flare

	sizzle = Juice.loop("Sizzle")
end

local function beamOff()
	beam.Transparency = 1
	beamCore.Transparency = 1
	flare.Transparency = 1
	flareLight.Brightness = 0
	impactLight.Brightness = 0
	steam.Rate = 0
	droplets.Rate = 0
	sparks.Rate = 0
end

-- The beam throbs, thickens and whitens the longer it is held: holding feels
-- like it is building to something, because it is.
local function setBeam(from: Vector3?, to: Vector3?)
	if not from or not to then
		beamOff()
		return
	end
	local span = to - from
	local length = span.Magnitude
	if length < 0.1 then
		beamOff()
		return
	end
	local t = os.clock()
	local throb = 0.5 + 0.5 * math.sin(t * 30)
	local width = 0.34 + charge * 0.3 + throb * 0.12
	local cf = CFrame.lookAt(from + span * 0.5, to)
	beam.Size = Vector3.new(width, width, length)
	beam.CFrame = cf
	beam.Color = Palette.shade("Heat", 1):Lerp(Color3.fromRGB(255, 90, 40), charge * 0.6)
	beam.Transparency = 0.3 - throb * 0.1
	beamCore.Size = Vector3.new(width * 0.42, width * 0.42, length)
	beamCore.CFrame = cf
	beamCore.Transparency = 0.15

	flare.CFrame = CFrame.new(from)
	flare.Size = Vector3.one * (0.7 + charge * 0.5 + throb * 0.35)
	flare.Transparency = 0.1
	flareLight.Brightness = 2 + charge * 3
	impactLight.Brightness = 3 + charge * 4 + throb * 2

	steam.Rate = 26 + charge * 30
	droplets.Rate = 18 + charge * 20
	sparks.Rate = 30 + charge * 70
end

-- Rarity of the animal inside, read from the replicated record. Used only to
-- tint the glow once the silhouette shows, never to say the word.
local function rarityInside(model: Model): string?
	local json = model:GetAttribute("RecordJson")
	if type(json) ~= "string" then
		return nil
	end
	local ok, record = pcall(HttpService.JSONDecode, HttpService, json)
	if ok and type(record) == "table" and type(record.rarity) == "string" then
		return record.rarity
	end
	return nil
end

local function resetFeel(model: Model?)
	trackedTarget = model
	pendingDamage = 0
	milestonesHit = {}
	teaseShown = false
	teaseRarity = nil
	highlight.OutlineColor = Palette.shade("Heat", 1)
	highlight.FillColor = Palette.shade("Heat", 2)
	if model then
		local current = model:GetAttribute("CurrentHealth")
		lastHealth = if type(current) == "number" then current else 0
		local maxHealth = model:GetAttribute("MaxHealth")
		if type(maxHealth) == "number" and maxHealth > 0 then
			local fraction = 1 - lastHealth / maxHealth
			for _, m in ipairs(MILESTONES) do
				if fraction >= m then milestonesHit[m] = true end
			end
			if fraction >= IceConfig.Stages.silhouette then
				teaseShown = true
				teaseRarity = rarityInside(model)
			end
		end
	end
end

-- Reacts to the health the server writes. Damage numbers, milestone cracks and
-- the rarity tease all come from watching that one attribute go down.
local function feelHits(model: Model, dt: number)
	local core = model.PrimaryPart
	local maxHealth = model:GetAttribute("MaxHealth")
	local current = model:GetAttribute("CurrentHealth")
	if not core or type(maxHealth) ~= "number" or type(current) ~= "number" or maxHealth <= 0 then
		return
	end

	local dealt = lastHealth - current
	lastHealth = current
	if dealt > 0 then
		pendingDamage += dealt
		Juice.shake(0.04 + charge * 0.03)
		UIController.hitBar()
		-- Outline flicker on every server tick so each hit reads.
		highlight.OutlineTransparency = 0
		highlight.FillTransparency = 0.55
	end

	local now = os.clock()
	if pendingDamage > 0 and now - lastNumberAt > 0.18 then
		lastNumberAt = now
		pendingDamage = 0
		-- Crisp heat-impact spark burst instead of unexplained raw damage numbers
		local hot = Color3.fromRGB(255, 224, 120):Lerp(Color3.fromRGB(255, 115, 55), charge)
		Juice.burst(core.Position + Vector3.new(0, core.Size.Y * 0.2, 0), hot, {
			count = 4 + math.floor(charge * 4),
			size = 0.45 + charge * 0.25,
			speed = NumberRange.new(6, 14),
			gravity = 22,
			light = 0.9,
		})
	end

	local fraction = 1 - current / maxHealth
	local iceType = IceConfig.get(model:GetAttribute("IceType") :: string)
	local family = if iceType then iceType.family else "Ice"
	for i, m in ipairs(MILESTONES) do
		if fraction >= m and not milestonesHit[m] then
			milestonesHit[m] = true
			Juice.sound("Crack", { speed = 0.95 + i * 0.12 })
			Juice.shake(0.18 + i * 0.06)
			Juice.burst(core.Position, Palette.shade(family, 2), { count = 18 + i * 8, size = 0.8, speed = NumberRange.new(14, 28) })
			Juice.chunks(core.Position + Vector3.new(0, core.Size.Y * 0.3, 0), Palette.shade(family, 1), Palette.material(family), 3 + i, math.max(0.8, core.Size.X * 0.14))
			local words = { "75% LEFT!", "50% MELTED!", "25% — ALMOST!" }
			Juice.popText(core.Position + Vector3.new(0, core.Size.Y * 0.8, 0), words[i], Color3.fromRGB(255, 255, 255), {
				size = 38 + i * 5, rise = 4, duration = 0.9, spread = 0.4,
				stroke = Palette.shade(family, -3),
			})
			UIController.milestoneBar(i)
		end
	end

	-- The silhouette moment: the glow turns the colour of what is inside.
	if fraction >= IceConfig.Stages.silhouette and not teaseShown then
		teaseShown = true
		teaseRarity = rarityInside(model)
		local tier = Juice.tier(teaseRarity)
		local color = Palette.Rarity[teaseRarity or "Common"] or Color3.new(1, 1, 1)
		Juice.sound("Chime", { volume = 0.5 + tier * 0.08, speed = 0.9 + tier * 0.06 })
		Juice.burst(core.Position, color, { count = 20 + tier * 12, size = 1.2, light = 1 })
		if tier >= 3 then
			Juice.ring(core.Position - Vector3.new(0, core.Size.Y * 0.4, 0), color, 10 + tier * 3)
			Juice.shake(0.12 + tier * 0.04)
		end
		Juice.popText(core.Position + Vector3.new(0, core.Size.Y + 1, 0), if tier >= 4 then "? ? ? !" else "? ? ?", color, {
			size = 44, rise = 2.5, duration = 1.4, spread = 0,
		})
	end

	-- Decay the hit flicker, and pulse in rarity colour once teased.
	local pulse = 0.5 + 0.5 * math.sin(now * (6 + Juice.tier(teaseRarity) * 2))
	highlight.OutlineTransparency = math.min(0.2, highlight.OutlineTransparency + dt * 2)
	if teaseShown then
		local color = Palette.Rarity[teaseRarity or "Common"] or Color3.new(1, 1, 1)
		highlight.OutlineColor = color
		highlight.FillColor = color
		highlight.FillTransparency = 0.75 - pulse * 0.25
	else
		highlight.FillTransparency = math.min(0.85, highlight.FillTransparency + dt * 1.5)
	end
end

local function sendStart(model: Model)
	local now = os.clock()
	if isGuardianModel(model) then
		local gId = model:GetAttribute("GuardianId") :: string
		if sentTarget ~= nil then
			sentTarget = nil
			meltStop:FireServer()
		end
		if sentGuardianId == gId and now - lastSend < RESEND_INTERVAL then
			return
		end
		lastSend = now
		sentGuardianId = gId
		guardianMeltStart:FireServer(gId)
		return
	end
	if sentGuardianId ~= nil then
		sentGuardianId = nil
		guardianMeltStop:FireServer()
	end
	if sentTarget == model and now - lastSend < RESEND_INTERVAL then
		return
	end
	lastSend = now
	sentTarget = model
	meltStart:FireServer(model)
end

local function sendStop()
	if sentTarget ~= nil then
		sentTarget = nil
		meltStop:FireServer()
	end
	if sentGuardianId ~= nil then
		sentGuardianId = nil
		guardianMeltStop:FireServer()
	end
end

local function update(dt: number)
	if Windows.isBlocked() or GuardianController.isInCutscene() then
		if holding or firing or sentTarget or sentGuardianId then
			holding = false
			firing = false
			sendStop()
			beamOff()
		end
		target = nil
		if trackedTarget ~= nil then
			resetFeel(nil)
		end
		highlight.Adornee = nil
		highlight.Enabled = false
		UIController.setTarget(nil)
		sizzle.set(0, 1)
		return
	end

	target = pickTarget()
	local targetIsBoss = isGuardianModel(target)
	if target ~= trackedTarget then
		resetFeel(if targetIsBoss then nil else target)
		if targetIsBoss then
			trackedTarget = target
		end
	end

	highlight.Adornee = if targetIsBoss then nil else target
	highlight.Enabled = (target ~= nil and not targetIsBoss)
	UIController.setTarget(if targetIsBoss then nil else target)

	if target and not targetIsBoss then
		local maxHealth = target:GetAttribute("MaxHealth")
		local current = target:GetAttribute("CurrentHealth")
		if type(maxHealth) == "number" and type(current) == "number" and maxHealth > 0 then
			UIController.setProgress(current / maxHealth)
			local tool = equippedTool()
			if tool and UIController.setMeltRate then
				UIController.setMeltRate(tool.name, (tool.meltPerSecond / maxHealth) * 100)
			end
		end
	end

	-- Heat only comes out of a melter in hand: the server checks this too.
	local character = player.Character
	local inHand = character ~= nil and character:FindFirstChildOfClass("Tool") ~= nil
	UIController.setToolReady(inHand)

	local wasFiring = firing
	firing = holding and target ~= nil and inHand
	if firing then
		charge = math.min(1, charge + dt / 2.5)
	else
		charge = math.max(0, charge - dt * 3)
	end
	if firing and not wasFiring then
		-- Ignition kick.
		Juice.shake(0.1)
		Juice.fovPunch(1.5)
	end

	if target and not targetIsBoss then
		feelHits(target, dt)
	end

	local progress = 0
	if target and not targetIsBoss then
		local m = target:GetAttribute("MaxHealth")
		local c = target:GetAttribute("CurrentHealth")
		if type(m) == "number" and type(c) == "number" and m > 0 then
			progress = 1 - c / m
		end
	end
	sizzle.set(if firing then 0.6 + charge * 0.4 else 0, 0.9 + progress * 0.5)

	if firing and target then
		sendStart(target)
		if targetIsBoss then
			local bossPos = target:GetAttribute("BossPos") :: Vector3?
			local state = target:GetAttribute("State") :: string?
			local aimY = if state == "Exposed" then 6 elseif target.Name == "Golem" then 13 else 11
			setBeam(muzzlePosition(), if bossPos then bossPos + Vector3.new(0, aimY, 0) else nil)
		else
			local core = target.PrimaryPart
			setBeam(muzzlePosition(), if core then core.Position else nil)
		end
	else
		if holding and (not target or not inHand) then
			-- Keep the hold, but tell the server to stop burning nothing.
			sendStop()
		end
		setBeam(nil, nil)
	end
end

function MeltController.start()
	activeIce = Workspace:WaitForChild("ActiveIce") :: Folder
	activeGuardians = Workspace:FindFirstChild("ActiveGuardians") :: Folder?
	if not activeGuardians then
		task.spawn(function()
			activeGuardians = Workspace:WaitForChild("ActiveGuardians", 30) :: Folder?
		end)
	end
	remotes = ReplicatedStorage:WaitForChild("Remotes") :: Folder
	meltStart = remotes:WaitForChild("MeltStart") :: RemoteEvent
	meltStop = remotes:WaitForChild("MeltStop") :: RemoteEvent
	guardianMeltStart = remotes:WaitForChild("GuardianMeltStart") :: RemoteEvent
	guardianMeltStop = remotes:WaitForChild("GuardianMeltStop") :: RemoteEvent

	buildEffects()

	-- Turn the outline on once, out of sight, while the game is still
	-- loading in, so any one-off setup cost is paid before the first hover.
	task.spawn(function()
		local dummy = Instance.new("Part")
		dummy.Name = "HighlightWarmup"
		dummy.Anchored = true
		dummy.CanCollide = false
		dummy.CanQuery = false
		dummy.CanTouch = false
		dummy.Size = Vector3.new(0.2, 0.2, 0.2)
		dummy.CFrame = CFrame.new(0, -500, 0)
		dummy.Parent = Workspace.CurrentCamera
		local warm = highlight:Clone()
		warm.Adornee = dummy
		warm.Enabled = true
		warm.Parent = Workspace.CurrentCamera
		for _ = 1, 3 do
			RunService.RenderStepped:Wait()
		end
		warm:Destroy()
		dummy:Destroy()
	end)

	local action = ReplicatedStorage:WaitForChild("Inputs")
		:WaitForChild("PlayContext")
		:WaitForChild("Melt") :: InputAction

	action.Pressed:Connect(function()
		if isPointerOverUI() then
			return
		end
		holding = true
		local character = player.Character
		if target and character and character:FindFirstChildOfClass("Tool") then
			sendStart(target)
		end
	end)

	action.Released:Connect(function()
		holding = false
		sendStop()
		setBeam(nil, nil)
	end)

	Windows.BlockedChanged:Connect(function(blocked: boolean)
		if blocked then
			holding = false
			firing = false
			sendStop()
			beamOff()
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		local ok, err = pcall(update, dt)
		if not ok then
			warn(`[MeltController] {err}`)
		end
	end)

	-- Dropping the character mid-melt must not leave a claim hanging.
	player.CharacterRemoving:Connect(function()
		holding = false
		sendStop()
		setBeam(nil, nil)
	end)
end

return MeltController
