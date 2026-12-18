--!strict
-- Weighted
-- Weighted picking and seeded randomness. Every roll that decides a reward goes
-- through here on the server, so there is exactly one place to audit odds.

local Weighted = {}

export type WeightMap = { [string]: number }

-- Pick a key from `weights`, chance proportional to its value.
-- `rng` is required so callers must be explicit about which stream they rolled on.
function Weighted.pick(weights: WeightMap, rng: Random): string?
	local total = 0
	for _, w in pairs(weights) do
		if w > 0 then
			total += w
		end
	end
	if total <= 0 then
		return nil
	end

	-- Sorted keys keep the walk deterministic for a given seed.
	local keys: { string } = {}
	for key, w in pairs(weights) do
		if w > 0 then
			table.insert(keys, key)
		end
	end
	table.sort(keys)

	local roll = rng:NextNumber() * total
	local running = 0
	for _, key in ipairs(keys) do
		running += weights[key]
		if roll <= running then
			return key
		end
	end
	return keys[#keys]
end

-- Multiply one weight map by another, keeping only keys present in the base.
function Weighted.scale(base: WeightMap, multipliers: WeightMap?): WeightMap
	local out: WeightMap = {}
	for key, weight in pairs(base) do
		local m = if multipliers then multipliers[key] else nil
		out[key] = weight * (m or 1)
	end
	return out
end

function Weighted.pickList<T>(list: { T }, rng: Random): T?
	if #list == 0 then
		return nil
	end
	return list[rng:NextInteger(1, #list)]
end

-- Normalised percentages, for showing odds in the UI.
function Weighted.percentages(weights: WeightMap): WeightMap
	local total = 0
	for _, w in pairs(weights) do
		total += math.max(0, w)
	end
	local out: WeightMap = {}
	if total <= 0 then
		return out
	end
	for key, w in pairs(weights) do
		out[key] = math.max(0, w) / total * 100
	end
	return out
end

return Weighted
