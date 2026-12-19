--!strict
-- Juice
-- Game-feel toolkit: everything that makes a moment land. Camera shake, FOV
-- punch, screen flashes, world bursts, floating numbers, shockwave rings,
-- light pillars, UI confetti, sunbursts, count-ups and sound.
--
-- Purely cosmetic and purely client-side. Nothing here reads or writes game
-- state; it is safe to call from anywhere, any number of times, and every
-- call cleans up after itself.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer

local Juice = {}

---------------------------------------------------------------------------
-- Sound
---------------------------------------------------------------------------

-- Free Creator Store sounds. Swap any id here to retune the whole game.
Juice.SOUNDS = {
	Sizzle    = { id = 4772620521,  volume = 0.35 },  -- steam hiss, looped under the beam
	Crack     = { id = 9114858761,  volume = 0.9, length = 0.55 }, -- ice cracks (sliced)
	Shatter   = { id = 9114855870,  volume = 1.0 },   -- ice block shatter
	Pop       = { id = 7381723941,  volume = 0.7 },   -- small pick-up blip
	Chime     = { id = 125668431395078, volume = 0.8 }, -- milestone chime
	Reveal    = { id = 90618709727045, volume = 0.9 },  -- common/uncommon reveal
	RevealBig = { id = 76947328391909, volume = 1.0 },  -- rare+ reveal burst
	Tada      = { id = 4757565956,  volume = 0.9 },   -- legendary/mythical fanfare
	Beat      = { id = 6556968450,  volume = 1.0, length = 0.45 }, -- drumroll heartbeat
}

local output: AudioDeviceOutput? = nil
local function audioOut(): AudioDeviceOutput
	if output and output.Parent then
		return output
	end
	local o = Instance.new("AudioDeviceOutput")
	o.Name = "JuiceOutput"
	o.Parent = SoundService
	output = o
	return o
end

local function makePlayer(name: string): AudioPlayer?
	local def = Juice.SOUNDS[name]
	if not def then
		return nil
	end
	local ap = Instance.new("AudioPlayer")
	ap.Name = "Juice_" .. name
	ap.Asset = `rbxassetid://{def.id}`
	ap.Volume = def.volume
	ap.Parent = SoundService
	local wire = Instance.new("Wire")
	wire.SourceInstance = ap
	wire.TargetInstance = audioOut()
	wire.Parent = ap
	return ap
end

export type SoundOpts = { volume: number?, speed: number?, length: number? }

-- Fire-and-forget one-shot.
function Juice.sound(name: string, opts: SoundOpts?)
	local o: SoundOpts = opts or {}
	local def = Juice.SOUNDS[name]
	local ap = makePlayer(name)
	if not ap or not def then
		return
	end
	ap.Volume = def.volume * (o.volume or 1)
	ap.PlaybackSpeed = o.speed or 1
	ap:Play()
	local length = o.length or def.length
	if length then
		task.delay(length, function()
			if ap.Parent then
				TweenService:Create(ap, TweenInfo.new(0.08), { Volume = 0 }):Play()
				task.delay(0.1, function() ap:Destroy() end)
			end
		end)
	else
		ap.Ended:Once(function() ap:Destroy() end)
		task.delay(8, function() if ap.Parent then ap:Destroy() end end)
	end
end

export type Loop = {
	set: (volume: number, speed: number?) -> (),
	destroy: () -> (),
}

-- A looping sound whose volume and pitch can be driven every frame.
function Juice.loop(name: string): Loop
	local def = Juice.SOUNDS[name]
	local ap = makePlayer(name)
	local playing = false
	if ap then
		ap.Looping = true
		ap.Volume = 0
	end
	return {
		set = function(volume: number, speed: number?)
			if not ap or not def then return end
			ap.Volume = def.volume * volume
			if speed then ap.PlaybackSpeed = speed end
			if volume > 0.001 and not playing then
				playing = true
				ap:Play()
			elseif volume <= 0.001 and playing then
				playing = false
				ap:Stop()
			end
		end,
		destroy = function()
			if ap then ap:Destroy() end
		end,
	}
end

---------------------------------------------------------------------------
-- Camera: trauma-based shake and FOV punch
---------------------------------------------------------------------------

local trauma = 0
local fovKick = 0
local fovBase: number? = nil
local seed = math.random() * 1000

-- Adds shake. 0.15 is a tap, 0.4 a hit, 0.8+ an explosion. Stacks, capped at 1.
function Juice.shake(amount: number)
	trauma = math.min(1, trauma + amount)
end

-- Widens the view for a beat, then springs back.
function Juice.fovPunch(degrees: number)
	fovKick = math.max(fovKick, degrees)
end

RunService:BindToRenderStep("JuiceCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	if trauma > 0 then
		local t = os.clock() * 28
		local s = trauma * trauma
		local rx = math.noise(seed, t) * 0.07 * s
		local ry = math.noise(seed + 11, t) * 0.07 * s
		local rz = math.noise(seed + 23, t) * 0.09 * s
		local ox = math.noise(seed + 37, t) * 0.9 * s
		local oy = math.noise(seed + 51, t) * 0.9 * s
		camera.CFrame = camera.CFrame * CFrame.new(ox, oy, 0) * CFrame.Angles(rx, ry, rz)
		trauma = math.max(0, trauma - dt * 1.6)
	end
	if fovKick > 0.01 then
		if not fovBase then
			fovBase = camera.FieldOfView
		end
		camera.FieldOfView = (fovBase :: number) + fovKick
		fovKick = fovKick * math.exp(-dt * 7)
	elseif fovBase then
		camera.FieldOfView = fovBase
		fovBase = nil
		fovKick = 0
	end
end)

---------------------------------------------------------------------------
-- Screen overlay
---------------------------------------------------------------------------

local overlay: ScreenGui? = nil
function Juice.overlay(): ScreenGui
	if overlay and overlay.Parent then
		return overlay
	end
	local g = Instance.new("ScreenGui")
	g.Name = "JuiceOverlay"
	g.ResetOnSpawn = false
	g.IgnoreGuiInset = true
	g.DisplayOrder = 50
	g.Parent = player:WaitForChild("PlayerGui")
	overlay = g
	return g
end

-- A full-screen flash of colour that fades out.
function Juice.flash(color: Color3, strength: number?, duration: number?)
	local f = Instance.new("Frame")
	f.Name = "Flash"
	f.Size = UDim2.fromScale(1, 1)
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.BackgroundTransparency = 1 - (strength or 0.6)
	f.ZIndex = 100
	f.Parent = Juice.overlay()
	local tween = TweenService:Create(f, TweenInfo.new(duration or 0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		BackgroundTransparency = 1,
	})
	tween:Play()
	tween.Completed:Once(function() f:Destroy() end)
end

-- Coloured vignette edges that breathe, for tension. Returns a stop function.
function Juice.vignette(color: Color3): (number) -> ()
	local holder = Instance.new("Frame")
	holder.Name = "Vignette"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromScale(1, 1)
	holder.ZIndex = 90
	holder.Parent = Juice.overlay()
	local edges = {}
	for i, rot in ipairs({ 0, 90, 180, 270 }) do
		local e = Instance.new("Frame")
		e.BorderSizePixel = 0
		e.BackgroundColor3 = color
		e.BackgroundTransparency = 1
		e.ZIndex = 90
		local horizontal = i % 2 == 1
		e.Size = if horizontal then UDim2.fromScale(1, 0.22) else UDim2.fromScale(0.16, 1)
		e.AnchorPoint = Vector2.new(if rot == 90 then 1 else 0, if rot == 180 then 1 else 0)
		e.Position = UDim2.fromScale(if rot == 90 then 1 else 0, if rot == 180 then 1 else 0)
		local g = Instance.new("UIGradient")
		g.Rotation = rot + 90
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		g.Parent = e
		e.Parent = holder
		table.insert(edges, e)
	end
	local alive = true
	local level = 0
	local conn = RunService.RenderStepped:Connect(function()
		local pulse = 0.5 + 0.5 * math.sin(os.clock() * 7)
		for _, e in ipairs(edges) do
			e.BackgroundTransparency = 1 - level * (0.35 + 0.3 * pulse)
		end
	end)
	return function(newLevel: number)
		if not alive then return end
		level = newLevel
		if newLevel < 0 then
			alive = false
			conn:Disconnect()
			holder:Destroy()
		end
	end
end

---------------------------------------------------------------------------
-- World effects
---------------------------------------------------------------------------

local fxFolder: Folder? = nil
local function fx(): Folder
	if fxFolder and fxFolder.Parent then
		return fxFolder
	end
	local f = Instance.new("Folder")
	f.Name = "JuiceFX"
	f.Parent = Workspace
	fxFolder = f
	return f
end
Juice.fxFolder = fx

local function anchorPart(at: Vector3): Part
	local p = Instance.new("Part")
	p.Name = "FX"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.CFrame = CFrame.new(at)
	p.Parent = fx()
	return p
end

Juice.TEX = {
	Sparkle = "rbxasset://textures/particles/sparkles_main.dds",
	Fire    = "rbxasset://textures/particles/fire_main.dds",
	Smoke   = "rbxasset://textures/particles/smoke_main.dds",
}

export type BurstOpts = {
	count: number?,
	speed: NumberRange?,
	size: number?,
	lifetime: NumberRange?,
	texture: string?,
	gravity: number?,
	spread: number?,
	light: number?,
}

-- A one-shot particle explosion at a point in the world.
function Juice.burst(at: Vector3, color: Color3, opts: BurstOpts?)
	local o: BurstOpts = opts or {}
	local p = anchorPart(at)
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.Texture = o.texture or Juice.TEX.Sparkle
	e.Color = ColorSequence.new(Color3.new(1, 1, 1):Lerp(color, 0.4), color)
	e.LightEmission = o.light or 0.8
	e.Lifetime = o.lifetime or NumberRange.new(0.5, 1.1)
	e.Speed = o.speed or NumberRange.new(12, 30)
	e.SpreadAngle = Vector2.new(o.spread or 180, o.spread or 180)
	e.Acceleration = Vector3.new(0, -(o.gravity or 30), 0)
	e.Drag = 2
	e.RotSpeed = NumberRange.new(-200, 200)
	e.Rotation = NumberRange.new(0, 360)
	local s = o.size or 1
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, s),
		NumberSequenceKeypoint.new(0.6, s * 0.8),
		NumberSequenceKeypoint.new(1, 0),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.7, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Parent = p
	e:Emit(o.count or 30)
	task.delay(3, function() p:Destroy() end)
end

-- Chunks of the actual material flying out, client-side, so they never lag.
function Juice.chunks(at: Vector3, color: Color3, material: Enum.Material, count: number, scale: number)
	for _ = 1, count do
		local c = Instance.new("Part")
		c.Name = "Chunk"
		c.Size = Vector3.one * scale * (0.3 + math.random() * 0.6)
		c.CFrame = CFrame.new(at) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		c.Color = color
		c.Material = material
		c.Transparency = 0.15
		c.CanCollide = false
		c.CanQuery = false
		c.CanTouch = false
		c.Parent = fx()
		local dir = Vector3.new(math.random() - 0.5, 0.6 + math.random(), math.random() - 0.5).Unit
		c.AssemblyLinearVelocity = dir * (18 + math.random() * 22)
		c.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 30
		TweenService:Create(c, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Size = Vector3.one * 0.05,
			Transparency = 1,
		}):Play()
		task.delay(1.25, function() c:Destroy() end)
	end
end

-- A flat neon ring that blasts outward along the ground.
function Juice.ring(at: Vector3, color: Color3, radius: number, duration: number?)
	local r = Instance.new("Part")
	r.Name = "Shockwave"
	r.Shape = Enum.PartType.Cylinder
	r.Anchored = true
	r.CanCollide = false
	r.CanQuery = false
	r.CanTouch = false
	r.Material = Enum.Material.Neon
	r.Color = color
	r.Transparency = 0.2
	r.Size = Vector3.new(0.3, 1, 1)
	r.CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90))
	r.Parent = fx()
	local d = duration or 0.5
	TweenService:Create(r, TweenInfo.new(d, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.05, radius * 2, radius * 2),
		Transparency = 1,
	}):Play()
	task.delay(d + 0.05, function() r:Destroy() end)
end

-- A column of light shooting up from a point: the "something good happened
-- over there" beacon.
function Juice.pillar(at: Vector3, color: Color3, height: number, duration: number?)
	local d = duration or 1.6
	local p = Instance.new("Part")
	p.Name = "Pillar"
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = 0.1
	p.Size = Vector3.new(0.5, 0.2, 0.2)
	p.CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90))
	p.Parent = fx()
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 24
	light.Brightness = 6
	light.Parent = p
	TweenService:Create(p, TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = Vector3.new(height, 3.2, 3.2),
		CFrame = CFrame.new(at + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
	}):Play()
	task.delay(0.25, function()
		TweenService:Create(p, TweenInfo.new(d, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Size = Vector3.new(height * 1.1, 0.1, 0.1),
			Transparency = 1,
		}):Play()
		TweenService:Create(light, TweenInfo.new(d), { Brightness = 0 }):Play()
	end)
	task.delay(d + 0.35, function() p:Destroy() end)
end

export type PopOpts = { size: number?, rise: number?, duration: number?, spread: number?, stroke: Color3? }

-- Floating text in the world that pops, rises and fades. Damage numbers,
-- "CRACK!", "+1" -- anything that should feel physical.
function Juice.popText(at: Vector3, text: string, color: Color3, opts: PopOpts?)
	local o: PopOpts = opts or {}
	local spread = o.spread or 1.5
	local p = anchorPart(at + Vector3.new((math.random() - 0.5) * spread, (math.random() - 0.2) * spread * 0.6, (math.random() - 0.5) * spread))
	local size = o.size or 34
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(size * 8, size * 1.6)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = 200
	bb.Parent = p
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.Text = text
	label.TextScaled = true
	label.TextColor3 = color
	label.Parent = bb
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = math.max(2, size / 11)
	stroke.Color = o.stroke or Color3.fromRGB(26, 18, 48)
	stroke.Parent = label
	local scale = Instance.new("UIScale")
	scale.Scale = 0.2
	scale.Parent = label
	local d = o.duration or 0.9
	TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.15 }):Play()
	task.delay(0.18, function()
		TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1 }):Play()
	end)
	TweenService:Create(bb, TweenInfo.new(d, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffsetWorldSpace = Vector3.new(0, o.rise or 3, 0),
	}):Play()
	task.delay(d * 0.55, function()
		local fade = TweenInfo.new(d * 0.45)
		TweenService:Create(label, fade, { TextTransparency = 1 }):Play()
		TweenService:Create(stroke, fade, { Transparency = 1 }):Play()
	end)
	task.delay(d + 0.05, function() p:Destroy() end)
end

---------------------------------------------------------------------------
-- UI effects
---------------------------------------------------------------------------

-- Spinning god-rays behind something. Returns the holder; destroy it to stop.
function Juice.sunburst(parent: Instance, color: Color3, diameter: number, rays: number?, speed: number?): Frame
	local holder = Instance.new("Frame")
	holder.Name = "Sunburst"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromOffset(diameter, diameter)
	holder.BackgroundTransparency = 1
	holder.Parent = parent
	local n = rays or 12
	for i = 1, n do
		local ray = Instance.new("Frame")
		ray.Name = "Ray"
		ray.AnchorPoint = Vector2.new(0.5, 0.5)
		ray.Position = UDim2.fromScale(0.5, 0.5)
		ray.Size = UDim2.new(1, 0, 0, math.max(14, diameter * 0.07))
		ray.Rotation = (i / n) * 180
		ray.BorderSizePixel = 0
		ray.BackgroundColor3 = color
		ray.BackgroundTransparency = 0.25
		local g = Instance.new("UIGradient")
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.32, 0.55),
			NumberSequenceKeypoint.new(0.5, 0.15),
			NumberSequenceKeypoint.new(0.68, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		})
		g.Parent = ray
		ray.Parent = holder
	end
	local glow = Instance.new("Frame")
	glow.Name = "Core"
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.fromScale(0.5, 0.5)
	glow.Size = UDim2.fromScale(0.55, 0.55)
	glow.BackgroundColor3 = color
	glow.BackgroundTransparency = 0.35
	glow.BorderSizePixel = 0
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = glow
	local rg = Instance.new("UIGradient")
	rg.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	rg.Parent = glow
	glow.Parent = holder
	local spin = speed or 40
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function(dt)
		if not holder.Parent then
			conn:Disconnect()
			return
		end
		holder.Rotation = (holder.Rotation + dt * spin) % 360
	end)
	return holder
end

local CONFETTI = {
	Color3.fromRGB(255, 92, 120), Color3.fromRGB(255, 196, 60), Color3.fromRGB(90, 220, 130),
	Color3.fromRGB(80, 170, 255), Color3.fromRGB(186, 120, 255), Color3.fromRGB(255, 255, 255),
}

-- Confetti bursting from a screen point (scale coords) and fluttering down.
function Juice.confetti(count: number, origin: Vector2?, colors: { Color3 }?)
	local gui = Juice.overlay()
	local from = origin or Vector2.new(0.5, 0.45)
	local palette = colors or CONFETTI
	local viewport = gui.AbsoluteSize
	for _ = 1, count do
		local piece = Instance.new("Frame")
		piece.Name = "Confetti"
		piece.AnchorPoint = Vector2.new(0.5, 0.5)
		piece.BorderSizePixel = 0
		piece.BackgroundColor3 = palette[math.random(1, #palette)]
		piece.Size = UDim2.fromOffset(math.random(8, 14), math.random(14, 22))
		piece.Position = UDim2.fromScale(from.X, from.Y)
		piece.Rotation = math.random(0, 360)
		piece.ZIndex = 80
		piece.Parent = gui
		local angle = math.random() * math.pi * 2
		local power = 180 + math.random() * 380
		local peak = Vector2.new(math.cos(angle) * power, math.sin(angle) * power * 0.7 - 160)
		local fall = viewport.Y * (0.55 + math.random() * 0.5)
		local t1 = 0.35 + math.random() * 0.15
		local t2 = 1.4 + math.random() * 0.9
		TweenService:Create(piece, TweenInfo.new(t1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.new(from.X, peak.X, from.Y, peak.Y),
			Rotation = piece.Rotation + math.random(-360, 360),
		}):Play()
		task.delay(t1, function()
			TweenService:Create(piece, TweenInfo.new(t2, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
				Position = UDim2.new(from.X, peak.X + math.random(-80, 80), from.Y, peak.Y + fall),
				Rotation = piece.Rotation + math.random(-720, 720),
				BackgroundTransparency = 1,
			}):Play()
		end)
		task.delay(t1 + t2 + 0.05, function() piece:Destroy() end)
	end
end

-- Sparkle stars that twinkle around a gui element for a while.
function Juice.twinkle(parent: GuiObject, color: Color3, count: number, duration: number)
	for i = 1, count do
		task.delay((i - 1) * (duration / count), function()
			if not parent.Parent then return end
			-- A four-point sparkle drawn from two crossed tapered bars, so it
			-- never depends on a font having the glyph.
			local star = Instance.new("Frame")
			star.BackgroundTransparency = 1
			for _, rot in ipairs({ 0, 90 }) do
				local bar = Instance.new("Frame")
				bar.AnchorPoint = Vector2.new(0.5, 0.5)
				bar.Position = UDim2.fromScale(0.5, 0.5)
				bar.Size = UDim2.fromScale(1, 0.24)
				bar.Rotation = rot
				bar.BorderSizePixel = 0
				bar.BackgroundColor3 = color
				bar.ZIndex = 20
				local c = Instance.new("UICorner")
				c.CornerRadius = UDim.new(0.5, 0)
				c.Parent = bar
				local g = Instance.new("UIGradient")
				g.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.5, 0),
					NumberSequenceKeypoint.new(1, 1),
				})
				g.Parent = bar
				bar.Parent = star
			end
			star.AnchorPoint = Vector2.new(0.5, 0.5)
			star.Position = UDim2.fromScale(math.random() * 1.2 - 0.1, math.random() * 1.2 - 0.1)
			star.Size = UDim2.fromOffset(0, 0)
			star.ZIndex = 20
			star.Parent = parent
			local s = math.random(18, 34)
			TweenService:Create(star, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Size = UDim2.fromOffset(s, s), Rotation = 90,
			}):Play()
			task.delay(0.35, function()
				TweenService:Create(star, TweenInfo.new(0.35), { Size = UDim2.fromOffset(0, 0), Rotation = 180 }):Play()
			end)
			task.delay(0.75, function() star:Destroy() end)
		end)
	end
end

-- A bright diagonal shine that sweeps across a gui element once.
function Juice.shine(target: GuiObject, delay: number?)
	local sweep = Instance.new("Frame")
	sweep.Name = "ShineSweep"
	sweep.BackgroundColor3 = Color3.new(1, 1, 1)
	sweep.BorderSizePixel = 0
	sweep.Size = UDim2.fromScale(1, 1)
	sweep.ZIndex = 30
	sweep.BackgroundTransparency = 0.35
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 18)
	corner.Parent = sweep
	local g = Instance.new("UIGradient")
	g.Rotation = 25
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.42, 1),
		NumberSequenceKeypoint.new(0.5, 0.1),
		NumberSequenceKeypoint.new(0.58, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	g.Offset = Vector2.new(-1, 0)
	g.Parent = sweep
	sweep.Parent = target
	task.delay(delay or 0, function()
		local t = TweenService:Create(g, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Offset = Vector2.new(1, 0) })
		t:Play()
		t.Completed:Once(function() sweep:Destroy() end)
	end)
end

-- Counts a label's number up with a tick sound, ending on a little pop.
function Juice.countUp(label: TextLabel, target: number, duration: number, format: (number) -> string, ticks: boolean?)
	local start = os.clock()
	local lastTick = 0
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		if not label.Parent then
			conn:Disconnect()
			return
		end
		local t = math.clamp((os.clock() - start) / duration, 0, 1)
		local eased = 1 - (1 - t) ^ 3
		label.Text = format(target * eased)
		if ticks and t < 1 and os.clock() - lastTick > 0.07 then
			lastTick = os.clock()
			Juice.sound("Pop", { volume = 0.35, speed = 1.2 + t * 0.9, length = 0.12 })
		end
		if t >= 1 then
			conn:Disconnect()
			label.Text = format(target)
			local s = label:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
			s.Parent = label
			s.Scale = 1.3
			TweenService:Create(s, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end
	end)
end

-- A quick scale punch on any gui object (through a UIScale, never its Size).
function Juice.punch(target: GuiObject, amount: number, duration: number?)
	local s = target:FindFirstChild("JuicePunch") :: UIScale?
	if not s then
		local ns = Instance.new("UIScale")
		ns.Name = "JuicePunch"
		ns.Parent = target
		s = ns
	end
	local scale = s :: UIScale
	scale.Scale = amount
	TweenService:Create(scale, TweenInfo.new(duration or 0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

-- Rarity -> intensity tier, 1..6. Everything scales off this.
local TIERS = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythical = 6 }
function Juice.tier(rarity: string?): number
	return if rarity then (TIERS[rarity] or 1) else 1
end

return Juice
