--!strict
-- ShatterFX
-- The instant a block breaks. Scales with the size of the ice, never with the
-- rarity inside: the egg's hatch is where the rarity is revealed, and a
-- rarity-coloured explosion here would give the climb away.
--
-- Called from the AnimalRevealed push, which carries where the block was.
-- Cosmetic only: the animal is already in the bag before this runs.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Palette = require(Shared.Config.Palette)
local IceConfig = require(Shared.Config.IceConfig)
local Types = require(Shared.Types)

local Juice = require(script.Parent.Juice)

local ShatterFX = {}

function ShatterFX.play(record: Types.AnimalRecord, iceTypeId: string, at: Vector3?)
	local _ = record
	local ice = IceConfig.get(iceTypeId)
	local family = if ice then ice.family else "Ice"
	local scale = if ice then ice.size.X / 4 else 1
	local iceColor = Palette.shade(family, 2)

	-- Screen: every break gets a hit; bigger ice hits harder.
	Juice.sound("Shatter", { volume = 0.8 + scale * 0.1, speed = 1.15 - math.min(scale, 3) * 0.08 })
	Juice.shake(0.3 + scale * 0.1)
	Juice.fovPunch(4 + scale * 1.5)
	Juice.flash(Color3.new(1, 1, 1):Lerp(iceColor, 0.2), 0.3 + scale * 0.05, 0.3)

	if not at then
		return
	end

	-- World: ice chunks, sparkles in the ice's colour, then rarity colour.
	Juice.chunks(at, Palette.shade(family, 1), Palette.material(family), 8 + math.floor(scale * 4), math.max(0.8, scale * 0.6))
	Juice.burst(at, Palette.shade(family, 2), { count = 40 + math.floor(scale * 15), size = 1.3 * scale, speed = NumberRange.new(16, 36) })
	Juice.ring(at - Vector3.new(0, scale * 1.6, 0), iceColor, 10 + scale * 4, 0.45)
end

-- Layered magical reveal burst when the animal emerges from the hatched egg.
-- Replaces the old static Neon pillar with an expanding enchanted energy burst,
-- glowing ice fragments, crystalline particles, layered light rings, brief
-- ground illumination, and rarity-scaled audio — optimized for mobile.
function ShatterFX.hatchBurst(record: Types.AnimalRecord, ground: Vector3)
	local tier = Juice.tier(record.rarity)
	local rarityColor = Palette.Rarity[record.rarity] or Color3.fromRGB(130, 230, 255)
	local iceTint = Color3.fromRGB(160, 240, 255):Lerp(rarityColor, 0.55)
	local fx = Juice.fxFolder()
	local center = ground + Vector3.new(0, 2.2, 0)

	-- 1. Brief illuminated ground glow disc + localized PointLight
	local disc = Instance.new("Part")
	disc.Name = "RevealGroundGlow"
	disc.Shape = Enum.PartType.Cylinder
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CanTouch = false
	disc.Material = Enum.Material.Neon
	disc.Color = rarityColor
	disc.Transparency = 0.25
	disc.Size = Vector3.new(0.18, 2.5, 2.5)
	disc.CFrame = CFrame.new(ground + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90))
	disc.Parent = fx

	local light = Instance.new("PointLight")
	light.Color = rarityColor
	light.Range = 12 + tier * 4
	light.Brightness = 2.2 + tier * 0.6
	light.Shadows = false
	light.Parent = disc

	local discSpan = 7 + tier * 2.5
	TweenService:Create(disc, TweenInfo.new(0.55, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.12, discSpan, discSpan),
		Transparency = 1,
	}):Play()
	TweenService:Create(light, TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Brightness = 0,
	}):Play()
	Debris:AddItem(disc, 0.85)

	-- 2. Expanding enchanted energy sphere burst
	local dome = Instance.new("Part")
	dome.Name = "RevealEnergyBurst"
	dome.Shape = Enum.PartType.Ball
	dome.Anchored = true
	dome.CanCollide = false
	dome.CanQuery = false
	dome.CanTouch = false
	dome.Material = Enum.Material.ForceField
	dome.Color = iceTint
	dome.Transparency = 0.15
	dome.Size = Vector3.one * 1.4
	dome.CFrame = CFrame.new(center)
	dome.Parent = fx

	local domeEnd = 7.5 + tier * 2.6
	TweenService:Create(dome, TweenInfo.new(0.42, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = Vector3.one * domeEnd,
		Transparency = 1,
	}):Play()
	Debris:AddItem(dome, 0.5)

	-- 3. Glowing crystalline ice fragments radiating outward
	local shardCount = math.min(12, 4 + tier * 2)
	Juice.chunks(center, iceTint, Enum.Material.Neon, shardCount, 0.55 + tier * 0.08)

	-- 4. Animated crystalline sparkle burst
	Juice.burst(center, iceTint, {
		count = 20 + tier * 10,
		size = 0.85 + tier * 0.16,
		speed = NumberRange.new(10, 22 + tier * 4),
		gravity = 8,
		light = 1,
	})

	-- 5. Primary ground shockwave ring + coordinated audio
	Juice.ring(ground + Vector3.new(0, 0.25, 0), rarityColor, 10 + tier * 3.5, 0.52)
	Juice.sound("Chime", { speed = 0.95 + tier * 0.1, volume = 0.6 + tier * 0.08 })

	-- 6. Layered elevated crystalline ring for Rare+ finds
	if tier >= 3 then
		task.delay(0.1, function()
			Juice.ring(ground + Vector3.new(0, 2.6, 0), iceTint, 14 + tier * 4, 0.62)
			Juice.burst(center + Vector3.new(0, 1.5, 0), rarityColor, {
				count = 16 + tier * 8,
				size = 1.1 + tier * 0.15,
				speed = NumberRange.new(12, 26 + tier * 3),
				gravity = 4,
				light = 1,
			})
		end)
	end

	-- 7. Golden crystalline aftershock for Legendary / Mythical finds
	if tier >= 5 then
		task.delay(0.22, function()
			Juice.ring(ground + Vector3.new(0, 4.2, 0), Color3.fromRGB(255, 240, 175), 22 + tier * 4, 0.78)
			Juice.shake(0.28)
			Juice.sound("Tada", { speed = 1.05, volume = 0.85 })
			Juice.burst(center + Vector3.new(0, 2.5, 0), Color3.fromRGB(255, 244, 190), {
				count = 36,
				size = 1.5,
				speed = NumberRange.new(16, 36),
				gravity = 4,
				light = 1,
			})
		end)
	end
end

return ShatterFX
