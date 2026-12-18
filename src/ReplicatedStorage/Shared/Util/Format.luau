--!strict
-- Format
-- Display helpers. Shared so the HUD, the reveal card and a sign all abbreviate
-- the same number the same way.

local Format = {}

local SUFFIXES = { "", "K", "M", "B", "T" }

function Format.coins(amount: number): string
	local value = math.floor(amount)
	if value < 1000 then
		return tostring(value)
	end
	local tier = math.min(math.floor(math.log(value, 1000)), #SUFFIXES - 1)
	local scaled = value / (1000 ^ tier)
	local text = if scaled < 10 then string.format("%.2f", scaled)
		elseif scaled < 100 then string.format("%.1f", scaled)
		else string.format("%.0f", scaled)
	-- Trim a trailing .0 / .00 so "1.00K" reads as "1K". Only decimals:
	-- trimming a whole number turned 150K into "15K" and 100K into "1K".
	if text:find("%.") then
		text = text:gsub("%.?0+$", "")
	end
	return text .. SUFFIXES[tier + 1]
end

-- A whole number with thousands separators: 12450 -> "12,450". For totals a
-- player is about to confirm, where an abbreviation would hide the exact sum.
function Format.commas(amount: number): string
	local text = tostring(math.floor(amount))
	local sign, digits = text:match("^(-?)(%d+)$")
	if not digits then
		return text
	end
	local out = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return sign .. out:gsub("^,", "")
end

-- A per-second earning rate.
--
-- Rates are shown per second rather than per minute because a per-minute
-- figure cannot be checked against anything: the number on screen never moves
-- at the rate it claims. Per second, a player can watch the purse and see the
-- figure is true. Small rates keep two decimals for the same reason -- a pet
-- earning 0.04 a second should not round to a flat zero.
function Format.rate(perSecond: number): string
	if perSecond <= 0 then
		return "0"
	elseif perSecond < 10 then
		return string.format("%.2f", perSecond)
	elseif perSecond < 1000 then
		return string.format("%.1f", perSecond)
	end
	return Format.coins(perSecond)
end

function Format.weight(kg: number): string
	if kg < 1 then
		return string.format("%.2f kg", kg)
	elseif kg < 100 then
		return string.format("%.1f kg", kg)
	end
	return string.format("%d kg", math.floor(kg + 0.5))
end

function Format.clock(seconds: number): string
	local whole = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", whole // 60, whole % 60)
end

function Format.percent(fraction: number): string
	return string.format("%d%%", math.floor(fraction * 100 + 0.5))
end

return Format
