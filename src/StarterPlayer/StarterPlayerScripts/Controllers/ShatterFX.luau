--!strict
-- ShatterFX
-- The instant a block breaks. Scales with the size of the ice, never with the
-- rarity inside: the egg's hatch is where the rarity is revealed, and a
-- rarity-coloured explosion here would give the climb away.
--
-- Called from the AnimalRevealed push, which carries where the block was.
-- Cosmetic only: the animal is already in the bag before this runs.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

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

-- The egg's last burst, in the rarity's colour. Hatch calls this when the
-- egg breaks open, which is the first moment the rarity is public.
function ShatterFX.hatchBurst(record: Types.AnimalRecord, ground: Vector3)
	local tier = Juice.tier(record.rarity)
	local rarityColor = Palette.Rarity[record.rarity] or Color3.new(1, 1, 1)
	if tier >= 3 then
		-- A beacon: visible to everyone around as "something good just hatched".
		Juice.pillar(ground, rarityColor, 40 + tier * 15, 1.2 + tier * 0.2)
		Juice.ring(ground, rarityColor, 18 + tier * 5, 0.7)
	end
	if tier >= 5 then
		-- Second shockwave a beat later: the aftershock.
		task.delay(0.18, function()
			Juice.ring(ground + Vector3.new(0, 2, 0), rarityColor, 30 + tier * 6, 0.9)
			Juice.shake(0.35)
			Juice.burst(ground + Vector3.new(0, 4, 0), Color3.fromRGB(255, 240, 180), { count = 60, size = 2, speed = NumberRange.new(20, 50), gravity = 6, light = 1 })
		end)
	end
end

return ShatterFX
