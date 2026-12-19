--!strict
-- RevealDrumroll
-- The moment before a big animal is named.
--
-- A rescue used to resolve instantly: the block broke and a card appeared with
-- the answer already on it. The roll had happened, but the player never got to
-- watch it happen, so a one-in-a-thousand find felt the same as a one-in-four.
--
-- This stretches that instant out. A black silhouette stands in for the animal
-- while the odds climb in stages -- 1 in 4, 1 in 16, 1 in 63, 1 in 251,
-- 1 in 1,000 -- each stage a step brighter and held a beat longer, before the
-- real card arrives.
--
-- Nothing here decides anything. The animal, and the number the ladder climbs
-- to, were both settled on the server before this ran; the ladder is only a way
-- of reading the number out loud. It would be easy to make the last step always
-- say something enormous, and that is exactly the lie this is built not to tell.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Palette = require(Shared.Config.Palette)
local AnimalBuilder = require(Shared.Util.AnimalBuilder)
local IceConfig = require(Shared.Config.IceConfig)
local Types = require(Shared.Types)

local UITheme = require(script.Parent.UITheme)
local Juice = require(script.Parent.Juice)

local player = Players.LocalPlayer

-- Resolved when the drumroll first runs, not when this module is required.
-- Waiting at require time blocks the whole controller chain behind it, and
-- Studio reported an infinite-yield warning from exactly that.
local RevealDrumroll = {}

-- Ice that earns a drumroll by itself: anything above Large.
local BIG_ICE = { Ancient = true, Golden = true }

-- ...and any result long enough that it deserves the moment whatever block it
-- came out of. A Mythical from a Small block is the rarest thing that can
-- happen to a new player, and it would be absurd to skip the ceremony because
-- the ice was cheap.
local LONG_ODDS = 150

-- Each stage is a step up the ladder: colour, and how long it is held.
local STAGES = {
	{ family = "Stone",   shade = 2,  hold = 0.42 },
	{ family = "Ice",     shade = 1,  hold = 0.46 },
	{ family = "Crystal", shade = 1,  hold = 0.52 },
	{ family = "Aurora",  shade = 1,  hold = 0.62 },
	{ family = "Gold",    shade = 0,  hold = 1.15 },
}

function RevealDrumroll.shouldPlay(record: Types.AnimalRecord, iceTypeId: string): boolean
	if BIG_ICE[iceTypeId] then
		return true
	end
	return (record.oneIn or 1) >= LONG_ODDS
end

-- The denominators to count through, ending exactly on the real one.
--
-- Geometric rather than even: N^(1/k), N^(2/k), ... N. Even steps would spend
-- the whole run in the boring half -- 200, 400, 600, 800, 1000 reads as a
-- progress bar, while 4, 16, 63, 251, 1000 reads as the odds getting away
-- from you.
local function ladder(final: number): { number }
	final = math.max(1, math.floor(final))
	if final < 12 then
		return { final }
	end

	local steps = if final >= 800 then 5 elseif final >= 120 then 4 else 3
	local rungs: { number } = {}
	for i = 1, steps do
		local value = math.floor(final ^ (i / steps) + 0.5)
		-- Strictly increasing, or a stage would appear to repeat.
		local previous = rungs[#rungs] or 1
		rungs[i] = math.max(value, previous + 1)
	end
	rungs[steps] = final
	return rungs
end

RevealDrumroll.ladder = ladder

local function comma(n: number): string
	local text = tostring(math.floor(n))
	local out = text
	while true do
		local replaced
		out, replaced = out:gsub("^(%-?%d+)(%d%d%d)", "%1,%2")
		if replaced == 0 then
			break
		end
	end
	return out
end

-- Blocks until the drumroll finishes. The caller shows the real card after.
function RevealDrumroll.play(record: Types.AnimalRecord, iceTypeId: string)
	local rungs = ladder(record.oneIn or 1)

	local gui = Instance.new("ScreenGui")
	gui.Name = "Drumroll"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 12
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Dim the world so the silhouette is the only thing with an edge.
	local dim = Instance.new("Frame")
	dim.Name = "Dim"
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Color3.fromRGB(8, 6, 18)
	dim.BackgroundTransparency = 1
	dim.BorderSizePixel = 0
	dim.Parent = gui
	-- Dark enough that the silhouette is the only thing with an edge. At 0.45
	-- the snow showed through and a black animal on near-white ground read as
	-- a hole in the screen rather than a shape.
	TweenService:Create(dim, TweenInfo.new(0.25), { BackgroundTransparency = 0.12 }):Play()

	-- The glow behind the animal, which is where the stage colour lives.
	local glow = Instance.new("Frame")
	glow.Name = "Glow"
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.fromScale(0.5, 0.56)
	glow.Size = UDim2.fromOffset(260, 260)
	glow.BackgroundColor3 = Palette.shade("Stone", 0)
	glow.BackgroundTransparency = 0.45
	glow.BorderSizePixel = 0
	glow.Parent = gui
	UITheme.corner(glow, 130)

	-- God-rays behind the silhouette; they speed up and recolour every rung.
	local raysHolder = Instance.new("Frame")
	raysHolder.Name = "Rays"
	raysHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	raysHolder.Position = UDim2.fromScale(0.5, 0.56)
	raysHolder.Size = UDim2.fromOffset(10, 10)
	raysHolder.BackgroundTransparency = 1
	raysHolder.Parent = gui
	local rays: Frame? = nil
	local function setRays(color: Color3, size: number, count: number, speed: number)
		if rays then
			rays:Destroy()
		end
		rays = Juice.sunburst(raysHolder, color, size, count, speed)
	end
	glow.ZIndex = 2

	-- The screen edges breathe with the tension.
	local vignette = Juice.vignette(Color3.fromRGB(255, 255, 255))

	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "Silhouette"
	viewport.AnchorPoint = Vector2.new(0.5, 0.5)
	viewport.Position = UDim2.fromScale(0.5, 0.56)
	viewport.Size = UDim2.fromOffset(560, 480)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(0, 0, 0)
	viewport.LightColor = Color3.fromRGB(0, 0, 0)
	viewport.ZIndex = 3
	viewport.Parent = gui
	local silhouetteScale = Instance.new("UIScale")
	silhouetteScale.Parent = viewport

	local model = AnimalBuilder.build({
		species = record.species,
		mutation = "Normal",   -- the mutation is part of the answer; do not leak it
		scale = 1,
	})
	local spin: RBXScriptConnection? = nil
	if model then
		-- Silhouette: flat black, no material, no reflection. The shape is the
		-- only clue the player gets, which is the point -- antlers and wings
		-- are recognisable, and that is what makes the wait bearable.
		for _, part in ipairs(model:GetDescendants()) do
			if part:IsA("BasePart") then
				part.Color = Color3.fromRGB(10, 8, 20)
				part.Material = Enum.Material.SmoothPlastic
				part.Reflectance = 0
			end
		end
		model.Parent = viewport

		local camera = Instance.new("Camera")
		camera.Parent = viewport
		viewport.CurrentCamera = camera
		local extents = model:GetExtentsSize()
		-- Frame the whole animal with room to spare. At 1.85 a Mammoth's head
		-- was cut off by the top of the viewport, which rather spoils a
		-- silhouette whose only job is to be a recognisable shape.
		local reach = math.max(extents.X, extents.Y, extents.Z) * 2.7 + 3
		local focus = model:GetPivot().Position + Vector3.new(0, extents.Y * 0.1, 0)
		local angle = 0
		spin = RunService.RenderStepped:Connect(function(dt)
			angle += dt * 0.45
			camera.CFrame = CFrame.new(
				focus + Vector3.new(math.sin(angle) * reach, reach * 0.18, math.cos(angle) * reach),
				focus
			)
		end)
	end

	-- "1 in N", in two pieces so the number can be coloured on its own.
	local header = Instance.new("Frame")
	header.Name = "Odds"
	header.AnchorPoint = Vector2.new(0.5, 0.5)
	header.Position = UDim2.fromScale(0.5, 0.2)
	header.Size = UDim2.fromOffset(620, 110)
	header.BackgroundTransparency = 1
	header.Parent = gui

	local prefix = Instance.new("TextLabel")
	prefix.Name = "Prefix"
	prefix.AnchorPoint = Vector2.new(1, 0.5)
	prefix.Position = UDim2.fromScale(0.42, 0.5)
	prefix.Size = UDim2.fromOffset(240, 96)
	prefix.BackgroundTransparency = 1
	prefix.Font = UITheme.FONT
	prefix.Text = "1 in"
	prefix.TextScaled = true
	prefix.TextXAlignment = Enum.TextXAlignment.Right
	prefix.TextColor3 = UITheme.PAPER
	prefix.TextStrokeColor3 = UITheme.OUTLINE
	prefix.TextStrokeTransparency = 0
	prefix.Parent = header

	local number = Instance.new("TextLabel")
	number.Name = "Number"
	number.AnchorPoint = Vector2.new(0, 0.5)
	number.Position = UDim2.fromScale(0.45, 0.5)
	number.Size = UDim2.fromOffset(340, 108)
	number.BackgroundTransparency = 1
	number.Font = UITheme.FONT
	number.Text = ""
	number.TextScaled = true
	number.TextXAlignment = Enum.TextXAlignment.Left
	number.TextColor3 = UITheme.PAPER
	number.TextStrokeColor3 = UITheme.OUTLINE
	number.TextStrokeTransparency = 0
	number.Parent = header

	local ice = IceConfig.get(iceTypeId)
	local source = Instance.new("TextLabel")
	source.Name = "Source"
	source.AnchorPoint = Vector2.new(0.5, 0)
	source.Position = UDim2.fromScale(0.5, 0.29)
	source.Size = UDim2.fromOffset(460, 28)
	source.BackgroundTransparency = 1
	source.Font = UITheme.FONT
	source.Text = if ice then `from {ice.name}` else ""
	source.TextScaled = true
	source.TextTransparency = 0.25
	source.TextColor3 = UITheme.PAPER
	source.TextStrokeColor3 = UITheme.OUTLINE
	source.TextStrokeTransparency = 0.4
	source.Parent = gui

	-- Climb.
	for index, rung in ipairs(rungs) do
		-- Short ladders start partway up the colour ramp, so a three-rung climb
		-- still ends on gold rather than fizzling out at blue.
		local stage = STAGES[#STAGES - #rungs + index] or STAGES[index] or STAGES[#STAGES]
		local tint = Palette.shade(stage.family, stage.shade)
		local last = index == #rungs

		number.Text = comma(rung)
		number.TextColor3 = tint
		glow.BackgroundColor3 = tint

		-- A punch on every rung: the number snaps large then settles, and the
		-- glow swells. The last one punches hardest and does not settle back.
		local punch = if last then 1.5 else 1.25
		number.Size = UDim2.fromOffset(340 * punch, 108 * punch)
		TweenService:Create(number, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(340, if last then 128 else 108),
		}):Play()

		-- Heartbeat, faster and higher each rung; the screen jolts with it.
		local heat = index / #rungs
		Juice.sound("Beat", { speed = 0.9 + heat * 0.5, volume = 0.7 + heat * 0.5 })
		Juice.shake(0.12 + heat * 0.25 + (if last then 0.3 else 0))
		setRays(tint, 380 + index * 70 + (if last then 160 else 0), 8 + index * 2, 20 + index * 25)
		vignette(heat)
		silhouetteScale.Scale = 1.12 + heat * 0.1
		TweenService:Create(silhouetteScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 + heat * 0.08 }):Play()
		Juice.twinkle(number, tint, 2 + index, 0.3)
		if last then
			Juice.flash(tint, 0.55, 0.45)
			Juice.fovPunch(8)
			Juice.confetti(70)
		end

		local glowSize = 260 + index * 30 + (if last then 80 else 0)
		TweenService:Create(glow, TweenInfo.new(stage.hold * 0.7, Enum.EasingStyle.Quad), {
			Size = UDim2.fromOffset(glowSize, glowSize),
			BackgroundTransparency = math.max(0.18, 0.45 - index * 0.06),
		}):Play()

		if last then
			prefix.TextColor3 = tint
			number.Text = `{comma(rung)}!`
		end

		task.wait(stage.hold)
	end

	-- Hand over to the card.
	TweenService:Create(dim, TweenInfo.new(0.22), { BackgroundTransparency = 1 }):Play()
	TweenService:Create(glow, TweenInfo.new(0.22), { BackgroundTransparency = 1 }):Play()
	for _, label in ipairs({ prefix, number, source }) do
		TweenService:Create(label, TweenInfo.new(0.22), {
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}):Play()
	end
	if rays then
		TweenService:Create(rays, TweenInfo.new(0.22), { Size = UDim2.fromOffset(0, 0) }):Play()
	end
	vignette(-1)
	task.wait(0.24)

	if spin then
		spin:Disconnect()
	end
	gui:Destroy()
end

return RevealDrumroll
