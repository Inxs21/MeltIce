--!strict
-- Hatch
-- What happens after the ice breaks: the egg that was inside it hatches.
--
-- The egg starts plain and climbs the rarity ladder -- Common, Uncommon,
-- Rare... -- wobbling harder and cracking further at every step, and stops
-- on the real rarity. Nothing here decides anything: the record was settled on
-- the server when the block spawned, and the ladder only ever ends where that
-- record says. Every step it takes is a step the animal really earned.
--
-- Two lengths:
--   quick      Common / Uncommon. About a second, in place, camera untouched,
--              so farming small ice stays fast.
--   cinematic  Rare and up. The camera zooms in on the egg, the world dims,
--              each rung gets its own beat and the rarity name, and long odds
--              get "1 in N" before it bursts.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Palette = require(Shared.Config.Palette)
local IceConfig = require(Shared.Config.IceConfig)
local AnimalBuilder = require(Shared.Util.AnimalBuilder)
local EggBuilder = require(Shared.Util.EggBuilder)
local Types = require(Shared.Types)

local UITheme = require(script.Parent.UITheme)
local Windows = require(script.Parent.Windows)
local Juice = require(script.Parent.Juice)
local ShatterFX = require(script.Parent.ShatterFX)

local player = Players.LocalPlayer

local Hatch = {}

-- Rarer than this, and the final rung also reads the odds out loud.
local SHOW_ODDS_FROM = 50

function Hatch.isCinematic(record: Types.AnimalRecord): boolean
	return Juice.tier(record.rarity) >= 3 or record.eventOrigin == "tutorialFirst"
end

local function comma(n: number): string
	local out = tostring(math.floor(n))
	while true do
		local replaced
		out, replaced = out:gsub("^(%-?%d+)(%d%d%d)", "%1,%2")
		if replaced == 0 then
			break
		end
	end
	return out
end

local function groundBelow(at: Vector3): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { Juice.fxFolder() }
	if player.Character then table.insert(ignore, player.Character) end
	local active = Workspace:FindFirstChild("ActiveIce")
	if active then table.insert(ignore, active) end
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	local hit = Workspace:Raycast(at + Vector3.new(0, 3, 0), Vector3.new(0, -40, 0), params)
	return if hit then hit.Position.Y else at.Y - 2
end

-- Big centred caption for the cinematic: the rung's rarity name.
local function caption(gui: ScreenGui, text: string, color: Color3, y: number, size: number): TextLabel
	local label = UITheme.label(gui, "Caption", text, size, color, 4)
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, y)
	label.Size = UDim2.fromOffset(900, size + 20)
	label.ZIndex = 5
	Juice.punch(label, 1.8, 0.3)
	return label
end

-- Plays the whole hatch and returns once the animal is out. The animal model
-- is left standing for a moment and cleans itself up.
function Hatch.play(record: Types.AnimalRecord, iceTypeId: string, at: Vector3)
	local tier = Juice.tier(record.rarity)
	local cinematic = tier >= 3
	local rarityColor = Palette.Rarity[record.rarity] or Color3.new(1, 1, 1)
	local ice = IceConfig.get(iceTypeId)
	local iceScale = if ice then ice.size.Y / 4 else 1

	-- The egg, standing where the block was, turned to face the camera.
	local height = if cinematic then math.clamp(2.6 + iceScale * 0.5, 3, 5) else math.clamp(2 + iceScale * 0.4, 2.2, 3.4)
	local ground = groundBelow(at)
	local camera = Workspace.CurrentCamera
	local camPos = camera.CFrame.Position
	local centre = Vector3.new(at.X, ground + height / 2, at.Z)
	local facing = CFrame.lookAt(centre, Vector3.new(camPos.X, centre.Y, camPos.Z))
	local egg = EggBuilder.build(height, facing)
	egg.Parent = Juice.fxFolder()

	-- Egg motion: a wobble that rocks about its base, a hop, and a scale.
	local amp = 0
	local hop = 0
	local size = 0.2
	local current = 0.2
	local bottom = CFrame.new(0, -height / 2, 0)
	local motion = RunService.RenderStepped:Connect(function(dt)
		local t = os.clock()
		current += (size - current) * math.min(1, dt * 18)
		local wobble = CFrame.Angles(math.sin(t * 23) * amp * 0.5, 0, math.sin(t * 31) * amp)
		egg:PivotTo(facing * CFrame.new(0, hop, 0) * bottom * wobble * bottom:Inverse())
		if math.abs(egg:GetScale() - current) > 0.002 then
			egg:ScaleTo(math.max(0.05, current))
		end
		hop = math.max(0, hop - dt * 6)
	end)

	-- Cinematic setup: take the camera, dim and saturate the world, open a
	-- caption layer.
	local grade: ColorCorrectionEffect? = nil
	local gui: ScreenGui? = nil
	local camBlend: NumberValue? = nil
	local savedType = camera.CameraType
	local savedCf = camera.CFrame
	local vignette: ((number) -> ())? = nil
	if cinematic then
		Windows.setModal("Hatch", true)
		local g = Instance.new("ColorCorrectionEffect")
		g.Name = "HatchGrade"
		g.Parent = Lighting
		TweenService:Create(g, TweenInfo.new(0.4), { Brightness = -0.12, Contrast = 0.15, Saturation = 0.25 }):Play()
		grade = g

		local sg = Instance.new("ScreenGui")
		sg.Name = "Hatch"
		sg.ResetOnSpawn = false
		sg.IgnoreGuiInset = true
		sg.DisplayOrder = 11
		sg.Parent = player:WaitForChild("PlayerGui")
		gui = sg
		vignette = Juice.vignette(rarityColor)

		local blend = Instance.new("NumberValue")
		blend.Value = 0
		camBlend = blend
		camera.CameraType = Enum.CameraType.Scriptable
		local away = (camPos - centre) * Vector3.new(1, 0, 1)
		local angle = if away.Magnitude > 0.1 then math.atan2(away.X, away.Z) else 0
		local dist = height * 2.6
		RunService:BindToRenderStep("HatchCamera", Enum.RenderPriority.Camera.Value, function(dt)
			angle += dt * 0.22
			local eye = centre + Vector3.new(math.sin(angle) * dist, height * 0.35, math.cos(angle) * dist)
			local close = CFrame.lookAt(eye, centre + Vector3.new(0, height * 0.1, 0))
			camera.CFrame = savedCf:Lerp(close, blend.Value)
		end)
		TweenService:Create(blend, TweenInfo.new(0.55, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Value = 1 }):Play()
		Juice.fovPunch(-6)
	end

	-- Pop the egg in.
	size = 1.15
	Juice.sound("Pop", { speed = 0.7, volume = 1.1 })
	task.wait(0.12)
	size = 1
	task.wait(if cinematic then 0.45 else 0.12)

	-- Climb the ladder. Each rung: wobble harder, crack further, repaint.
	local rungs = tier
	local segments = 10
	local lastCaption: TextLabel? = nil
	for i = 1, rungs do
		local name = EggBuilder.LADDER[i]
		local color = Palette.Rarity[name] or Color3.new(1, 1, 1)
		local heat = i / math.max(rungs, 1)
		local last = i == rungs

		-- Build-up: the egg shakes before it changes.
		amp = (if cinematic then 0.08 else 0.12) + i * 0.035
		if cinematic then
			Juice.sound("Beat", { speed = 0.85 + i * 0.1, volume = 0.6 + i * 0.1 })
			if vignette then vignette(0.25 + heat * 0.6) end
			task.wait(0.28 + i * 0.07 + (if last then 0.25 else 0))
		else
			task.wait(0.18)
		end

		-- The change.
		EggBuilder.paint(egg, name)
		EggBuilder.crack(egg, math.ceil(segments * i / math.max(rungs, 1) * (if last then 1 else 0.85)))
		hop = height * (0.15 + i * 0.03)
		size = 1.12
		task.delay(0.08, function() size = 1 end)
		amp = 0.03
		Juice.burst(centre, color, { count = 10 + i * 6, size = 0.6 + i * 0.12, speed = NumberRange.new(8, 16 + i * 3), gravity = 14 })
		Juice.shake((if cinematic then 0.12 else 0.06) + i * 0.04)
		if cinematic then
			Juice.sound("Chime", { speed = 0.85 + i * 0.12, volume = 0.5 + i * 0.1 })
			Juice.flash(color, 0.15 + i * 0.04, 0.25)
			if lastCaption then lastCaption:Destroy() end
			lastCaption = caption(gui :: ScreenGui, `{name:upper()}{if last then "!" else ""}`, color, 0.2, if last then 84 else 60)
			if last and (record.oneIn or 1) >= SHOW_ODDS_FROM then
				local odds = caption(gui :: ScreenGui, `1 in {comma(record.oneIn or 1)}`, Color3.new(1, 1, 1), 0.3, 44)
				Juice.twinkle(odds, color, 8, 0.8)
			end
		else
			Juice.sound("Pop", { speed = 1 + i * 0.25 })
		end
	end

	-- Bonus beat: a mutation is a second prize, so it gets its own reveal.
	if record.mutation and record.mutation ~= "Normal" then
		local mColor = Palette.Mutation[record.mutation] or Color3.new(1, 1, 1)
		amp = 0.25
		task.wait(if cinematic then 0.45 else 0.2)
		local shell = egg.PrimaryPart :: BasePart
		shell.Color = mColor
		shell.Material = Enum.Material.Neon
		if record.mutation == "Rainbow" then
			task.spawn(function()
				while shell.Parent do
					shell.Color = Color3.fromHSV((os.clock() * 0.8) % 1, 0.55, 1)
					task.wait()
				end
			end)
		end
		hop = height * 0.35
		Juice.sound("Chime", { speed = 1.5, volume = 1 })
		Juice.flash(mColor, 0.4, 0.35)
		Juice.shake(0.3)
		Juice.burst(centre, mColor, { count = 50, size = 1.2, light = 1 })
		if cinematic and gui then
			caption(gui, `+ {record.mutation:upper()}!`, mColor, 0.38, 52)
		else
			Juice.popText(centre + Vector3.new(0, height, 0), `+{record.mutation:upper()}!`, mColor, { size = 36, spread = 0, rise = 3 })
		end
	end

	-- The last strain before it goes.
	amp = if cinematic then 0.32 else 0.22
	EggBuilder.crack(egg, segments)
	if cinematic then
		Juice.sound("Beat", { speed = 1.6, volume = 1.2 })
		if vignette then vignette(1) end
		task.wait(0.55)
	else
		task.wait(0.16)
	end

	-- Burst. Shell pieces fly, the egg is gone.
	local shellPart = egg.PrimaryPart :: BasePart
	local shellColor = shellPart.Color
	motion:Disconnect()
	egg:Destroy()
	Juice.sound("Crack", { speed = 1.3, volume = 1.1 })
	Juice.chunks(centre, shellColor, Enum.Material.SmoothPlastic, if cinematic then 14 else 7, height * 0.22)
	Juice.burst(centre, rarityColor, { count = 30 + tier * 15, size = 1 + tier * 0.2, speed = NumberRange.new(14, 30 + tier * 4), light = 1, gravity = 10 })
	Juice.ring(Vector3.new(centre.X, ground + 0.2, centre.Z), rarityColor, 8 + tier * 3, 0.5)
	ShatterFX.hatchBurst(record, Vector3.new(centre.X, ground, centre.Z))
	Juice.shake(if cinematic then 0.5 else 0.2)
	Juice.flash(Color3.new(1, 1, 1):Lerp(rarityColor, 0.4), if cinematic then 0.7 else 0.25, 0.4)
	if cinematic then
		Juice.fovPunch(10)
		Juice.confetti(40 + tier * 15)
	end

	-- The animal pops out, bounces up and spins round once.
	local animal = AnimalBuilder.build({ species = record.species, mutation = record.mutation, scale = 1 })
	if animal then
		local _, extents = animal:GetBoundingBox()
		local fit = (height * (if cinematic then 1.25 else 1.1)) / math.max(extents.Y, extents.X * 0.7, 0.1)
		animal:ScaleTo(animal:GetScale() * fit * 0.2)
		local full = animal:GetScale() * 5
		animal.Parent = Juice.fxFolder()
		local _, sizeNow = animal:GetBoundingBox()
		local born = os.clock()
		local spinStart = math.atan2(-facing.LookVector.X, -facing.LookVector.Z)
		local pose = RunService.RenderStepped:Connect(function()
			local t = os.clock() - born
			-- Overshoot to 1.2x, settle to 1x.
			local s = if t < 0.18 then 0.2 + (1.2 - 0.2) * (t / 0.18)
				elseif t < 0.35 then 1.2 - 0.2 * ((t - 0.18) / 0.17)
				else 1
			animal:ScaleTo(math.max(0.01, full * s))
			local _, sz = animal:GetBoundingBox()
			sizeNow = sz
			local jump = math.max(0, math.sin(math.min(t / 0.5, 1) * math.pi)) * height * 0.6
			local spin = spinStart + math.pi + math.min(t / 0.7, 1) * math.pi * 2
			animal:PivotTo(CFrame.new(centre.X, ground + sizeNow.Y / 2 + jump, centre.Z) * CFrame.Angles(0, spin, 0))
		end)
		Juice.popText(centre + Vector3.new(0, height * 1.3, 0), if cinematic then `{record.rarity:upper()}!` else "HATCHED!", rarityColor, {
			size = if cinematic then 48 else 34, spread = 0, rise = 3, duration = 1.1,
		})
		-- Linger, then shrink away while the card takes over.
		task.delay(if cinematic then 3.2 else 2.2, function()
			pose:Disconnect()
			local startScale = animal:GetScale()
			for k = 1, 10 do
				if not animal.Parent then break end
				animal:ScaleTo(math.max(0.01, startScale * (1 - k / 10)))
				task.wait(0.02)
			end
			animal:Destroy()
		end)
	end

	task.wait(if cinematic then 1.1 else 0.45)

	-- Hand the camera back.
	if cinematic then
		if camBlend then
			local back = TweenService:Create(camBlend, TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.InOut), { Value = 0 })
			back:Play()
			back.Completed:Wait()
		end
		RunService:UnbindFromRenderStep("HatchCamera")
		camera.CameraType = if savedType == Enum.CameraType.Scriptable then Enum.CameraType.Custom else savedType
		if grade then
			local g = grade
			TweenService:Create(g, TweenInfo.new(0.3), { Brightness = 0, Contrast = 0, Saturation = 0 }):Play()
			task.delay(0.35, function() g:Destroy() end)
		end
		if vignette then vignette(-1) end
		if gui then gui:Destroy() end
		Windows.setModal("Hatch", false)
	end
end

-- Safety net: if anything above throws mid-cinematic, the camera must not be
-- left stuck. Called by the caller after a failed play.
function Hatch.recover()
	Windows.setModal("Hatch", false)
	pcall(function() RunService:UnbindFromRenderStep("HatchCamera") end)
	local camera = Workspace.CurrentCamera
	if camera and camera.CameraType == Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Custom
	end
	local g = Lighting:FindFirstChild("HatchGrade")
	if g then g:Destroy() end
	local pg = player:FindFirstChild("PlayerGui")
	local h = pg and pg:FindFirstChild("Hatch")
	if h then h:Destroy() end
end

return Hatch
