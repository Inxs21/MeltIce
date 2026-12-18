--!strict
-- Recipes.World
-- Everything that hides the edge of the map: the sea plane, a ring of iceberg
-- walls, painted background ranges behind them, a painted sky, and a drifting
-- snow haze in front of the empty space so the horizon never reads as nothing.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Build = require(Shared.Util.Build)
local GridConfig = require(Shared.Config.GridConfig)
local Palette = require(Shared.Config.Palette)

local World = {}

-- The sea: one flat plane, plus floating ice floes so it is not a blank sheet.
local function sea(parent: Instance)
	local radius = GridConfig.WALL_RADIUS
	-- One plane wide enough to reach the Deep Hollow as well, so the portal
	-- does not drop the player over a hole in the world.
	local reach = math.max(radius * 2.4, math.abs(GridConfig.Portal.deep.X) * 2 + 1600)

	local plane = Build.box({
		parent = parent, family = "Water",
		size = Vector3.new(reach, 2, reach),
		cf = CFrame.new(0, GridConfig.SEA_LEVEL - 1, 0),
		name = "Sea",
	})
	plane.CanQuery = false

	-- Deeper water showing through, as a darker stroke under the surface.
	Build.box({
		parent = parent, family = "DeepWater",
		size = Vector3.new(reach, 2, reach),
		cf = CFrame.new(0, GridConfig.SEA_LEVEL - 3.5, 0),
		name = "SeaFloor",
	}).CanQuery = false

	-- Floes scattered on the water, placed deterministically.
	local rng = Random.new(20261216)
	for i = 1, 110 do
		local angle = rng:NextNumber() * math.pi * 2
		local dist = 260 + rng:NextNumber() * (radius - 320)
		local at = Vector3.new(math.cos(angle) * dist, GridConfig.SEA_LEVEL + 0.6, math.sin(angle) * dist)
		local w = rng:NextNumber(8, 26)
		local floe = Build.box({
			parent = parent, family = "Snow",
			size = Vector3.new(w, 1.6, w * rng:NextNumber(0.6, 1.1)),
			cf = CFrame.new(at) * CFrame.Angles(0, rng:NextNumber() * math.pi, 0),
			jitterKey = i, name = "Floe",
		})
		floe.CanCollide = false
		floe.CanQuery = false
	end
end

-- The wall: a ring of iceberg slabs that stops the player and blocks the view out.
-- Takes a centre and a family so the Deep Hollow, far across the map, gets the
-- same treatment in its own colours rather than sitting on open water.
local function wall(parent: Instance, center: Vector3, radius: number, family: string, seed: number)
	local count = math.max(40, math.floor(radius / 9))
	for i = 0, count - 1 do
		local angle = (i / count) * math.pi * 2
		local height = 70 + (math.sin(i * 1.7 + seed) + 1) * 22
		local at = center + Vector3.new(
			math.cos(angle) * radius,
			GridConfig.SEA_LEVEL + height / 2 - 4,
			math.sin(angle) * radius
		)
		local berg = Build.box({
			parent = parent, family = family,
			size = Vector3.new(76, height, 48),
			cf = CFrame.new(at) * CFrame.Angles(0, -angle, 0) * CFrame.Angles(0, 0, math.sin(i * 2.3) * 0.06),
			jitterKey = i + seed, name = `Berg_{i}`,
		})
		berg.CanQuery = false
	end
end

-- Painted background: mountain ranges well beyond the wall. They are never
-- reached, never collided with, and exist only to give the horizon depth.
local function backdrop(parent: Instance)
	local rng = Random.new(773311)
	for layer = 1, 3 do
		local radius = GridConfig.WALL_RADIUS + 220 * layer
		local count = 30 + layer * 8
		local shade = layer       -- further back = lighter, so distance reads
		for i = 0, count - 1 do
			local angle = (i / count) * math.pi * 2 + layer * 0.21
			local height = (200 - layer * 28) * rng:NextNumber(0.7, 1.35)
			local at = Vector3.new(math.cos(angle) * radius, GridConfig.SEA_LEVEL + height / 2 - 30, math.sin(angle) * radius)
			local peak = Build.box({
				parent = parent, family = "SnowShade",
				size = Vector3.new(rng:NextNumber(180, 340), height, 60),
				cf = CFrame.new(at) * CFrame.Angles(0, -angle, 0) * CFrame.Angles(0, 0, math.rad(45)),
				shade = shade, name = `Peak_L{layer}_{i}`,
			})
			peak.CanCollide = false
			peak.CanQuery = false
			peak.CastShadow = false
		end
	end
end

-- A snow haze standing in front of the empty space, the way a sandstorm hides a
-- desert map's edge. Thin, cheap, and it never reaches the playable islands.
local function haze(parent: Instance)
	local radius = GridConfig.WALL_RADIUS - 40
	local count = 34
	for i = 0, count - 1 do
		local angle = (i / count) * math.pi * 2
		local at = Vector3.new(math.cos(angle) * radius, GridConfig.SEA_LEVEL + 12, math.sin(angle) * radius)
		local anchor = Build.box({
			parent = parent, family = "Snow",
			size = Vector3.new(2, 2, 2), cf = CFrame.new(at),
			name = `HazeAnchor_{i}`, transparency = 1,
		})
		anchor.CanCollide = false
		anchor.CanQuery = false

		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "Haze"
		-- Kept deliberately thin. At rate 6 and size 90 the plumes stacked into
		-- a solid white bank wherever the camera got near the ring, which hid
		-- the wall instead of softening it.
		emitter.Rate = 2
		emitter.Lifetime = NumberRange.new(5, 8)
		emitter.Speed = NumberRange.new(2, 5)
		emitter.Size = NumberSequence.new(44)
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.RotSpeed = NumberRange.new(-6, 6)
		emitter.Color = ColorSequence.new(Palette.shade("Snow", 1))
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.4, 0.9),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.LightEmission = 0.3
		emitter.EmissionDirection = Enum.NormalId.Top
		emitter.Parent = anchor
	end
end

-- Painted sky and matching lighting. Bright, cold, high key -- no gloom.
local function sky()
	local existing = Lighting:FindFirstChildOfClass("Sky")
	if existing then
		existing:Destroy()
	end
	local s = Instance.new("Sky")
	s.Name = "MeltIceSky"
	s.CelestialBodiesShown = false
	s.Parent = Lighting

	Lighting.Ambient = Palette.shade("Stone", 1)
	Lighting.OutdoorAmbient = Palette.shade("Ice", 1)
	-- Brightness 2.4 with exposure above zero clipped the snow to white and
	-- flattened every shade out of it. A lower sun, pulled back, leaves the
	-- palette's own steps visible and gives the boxes a readable light side
	-- and dark side.
	Lighting.Brightness = 1.8
	Lighting.ClockTime = 15.6
	Lighting.GeographicLatitude = 34
	Lighting.ExposureCompensation = -0.15
	Lighting.EnvironmentDiffuseScale = 0.45
	Lighting.EnvironmentSpecularScale = 0.2
	Lighting.GlobalShadows = true
	Lighting.FogEnd = 4200
	Lighting.FogStart = 1800
	Lighting.FogColor = Palette.shade("Ice", 2)

	for _, className in ipairs({ "Atmosphere", "BloomEffect", "ColorCorrectionEffect" }) do
		local old = Lighting:FindFirstChildOfClass(className)
		if old then
			old:Destroy()
		end
	end

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.18
	atmosphere.Offset = 0.05
	atmosphere.Color = Palette.shade("Snow", 0)
	atmosphere.Decay = Palette.shade("Ice", -1)
	atmosphere.Glare = 0.05
	atmosphere.Haze = 0.4
	atmosphere.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.45
	bloom.Size = 20
	bloom.Threshold = 1.4
	bloom.Parent = Lighting
end

function World.build(parent: Instance)
	local folder = Build.freshFolder(parent, "World")
	sea(folder)
	wall(folder, Vector3.zero, GridConfig.WALL_RADIUS, "SnowShade", 0)
	-- The Deep Hollow gets its own ring, in the darker family, so arriving
	-- there reads as somewhere else rather than as the same sea.
	wall(folder, Vector3.new(GridConfig.Portal.deep.X, 0, 0), 480, "Void", 3.1)
	backdrop(folder)
	haze(folder)
	sky()
end

return World
