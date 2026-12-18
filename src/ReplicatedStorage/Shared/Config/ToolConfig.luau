--!strict
-- ToolConfig
-- Six heating tools. Melting power and event combat power are separate numbers
-- on purpose: buying the Industrial Melter must not make you win Ice Rush. The
-- `pvp` block is normalised so every tool sits inside a narrow band.

local ToolConfig = {}

export type Pvp = {
	heatPerSecond: number,   -- temperature added to a target per second of beam
	range: number,
	beamWidth: number,
}

export type Tool = {
	id: string,
	name: string,
	price: number,
	order: number,
	meltPerSecond: number,
	range: number,
	bodyFamily: string,
	accentFamily: string,
	pvp: Pvp,
}

local Tools: { [string]: Tool } = {
	HairDryer = {
		id = "HairDryer", name = "Hair Dryer", price = 0, order = 1,
		meltPerSecond = 10, range = 8,
		bodyFamily = "Canvas", accentFamily = "Awning",
		pvp = { heatPerSecond = 20, range = 16, beamWidth = 1.6 },
	},
	PortableHeater = {
		id = "PortableHeater", name = "Portable Heater", price = 250, order = 2,
		meltPerSecond = 25, range = 10,
		bodyFamily = "Stone", accentFamily = "Heat",
		pvp = { heatPerSecond = 22, range = 17, beamWidth = 1.7 },
	},
	HeatGun = {
		id = "HeatGun", name = "Heat Gun", price = 1500, order = 3,
		meltPerSecond = 60, range = 14,
		bodyFamily = "Awning", accentFamily = "Heat",
		pvp = { heatPerSecond = 24, range = 18, beamWidth = 1.8 },
	},
	ThermalBlower = {
		id = "ThermalBlower", name = "Thermal Blower", price = 7500, order = 4,
		meltPerSecond = 140, range = 16,
		bodyFamily = "WoodDark", accentFamily = "Heat",
		pvp = { heatPerSecond = 26, range = 19, beamWidth = 1.9 },
	},
	HeatBlaster = {
		id = "HeatBlaster", name = "Heat Blaster", price = 30000, order = 5,
		meltPerSecond = 350, range = 18,
		bodyFamily = "Void", accentFamily = "Heat",
		pvp = { heatPerSecond = 28, range = 20, beamWidth = 2.0 },
	},
	IndustrialMelter = {
		id = "IndustrialMelter", name = "Industrial Melter", price = 125000, order = 6,
		meltPerSecond = 900, range = 22,
		bodyFamily = "Gold", accentFamily = "Heat",
		pvp = { heatPerSecond = 30, range = 21, beamWidth = 2.1 },
	},
}
ToolConfig.Tools = Tools

ToolConfig.STARTER_TOOL = "HairDryer"

-- Cheapest to dearest, for the shop list and for "next upgrade" hints.
local order: { string } = {}
for id in pairs(Tools) do
	table.insert(order, id)
end
table.sort(order, function(a, b)
	return Tools[a].order < Tools[b].order
end)
ToolConfig.Order = order

function ToolConfig.get(toolId: string): Tool?
	return Tools[toolId]
end

function ToolConfig.nextAfter(toolId: string): Tool?
	local current = Tools[toolId]
	if not current then
		return Tools[ToolConfig.STARTER_TOOL]
	end
	for _, id in ipairs(order) do
		if Tools[id].order == current.order + 1 then
			return Tools[id]
		end
	end
	return nil
end

return ToolConfig
