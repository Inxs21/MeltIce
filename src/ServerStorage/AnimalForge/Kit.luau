--!strict
-- Kit
-- Small helpers recipes use to place pieces with CFrame maths (wings, fans,
-- horns) and to describe common shapes. Recipes stay data; this is the only
-- shared code they lean on.

local Kit = {}

-- A piece spec positioned by a full CFrame (centre of the piece).
function Kit.at(cf: CFrame, spec)
	local rx, ry, rz = cf:ToOrientation()
	spec.at = cf.Position
	spec.rot = Vector3.new(math.deg(rx), math.deg(ry), math.deg(rz))
	return spec
end

-- Bipyramid gem (sparkles, floating diamonds): a box pointed at both ends.
function Kit.diamond(at: Vector3, width: number, height: number, spec)
	local hx, hy = width / 2, height / 2
	local cuts = {}
	for _, v in ipairs({ Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1) }) do
		local up = (v * hy + Vector3.new(0, hx, 0)).Unit
		table.insert(cuts, { n = up, d = up:Dot(Vector3.new(0, hy, 0)) })
		local down = (v * hy - Vector3.new(0, hx, 0)).Unit
		table.insert(cuts, { n = down, d = down:Dot(Vector3.new(0, -hy, 0)) })
	end
	spec.size = Vector3.new(width, height, width)
	spec.at = at
	spec.rot = spec.rot or Vector3.new(0, 45, 0)
	spec.bevel = 0
	spec.cuts = cuts
	spec.bands = spec.bands or "flat"
	return spec
end

-- A feather or crystal blade: thin plate along local +Y with a pointed tip.
-- Placed from a base CFrame: the plate grows out of `base` along its +Y.
function Kit.blade(base: CFrame, length: number, width: number, thickness: number, spec)
	spec.size = Vector3.new(width, length, thickness)
	spec.tip = spec.tip or { len = length * 0.45 }
	spec.bevel = spec.bevel or thickness * 0.3
	return Kit.at(base * CFrame.new(0, length / 2, 0), spec)
end

return Kit
