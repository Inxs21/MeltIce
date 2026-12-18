--!strict
-- Arrivals
-- Where the Zones menu drops a player: one invisible marker per zone, just
-- inside the zone's walkable entrance (past its gate), facing the ice.
-- TravelService reads them by name; nothing else touches them.
--
--   Map.ZoneArrivals.Arrival_<ZoneId>   Part, attributes ZoneId, LookAt
--
-- The Deep Hollow has no walkable entrance: its marker stands in front of the
-- village portal, so the trip out still goes through the portal (and its
-- price, and the satchel rule).

local Arrivals = {}

Arrivals.POINTS = {
	{ zone = "SnowyMeadow", at = Vector3.new(-334, 27, 0), look = Vector3.new(-470, 27, 0) },
	{ zone = "FrozenLake", at = Vector3.new(-300, 67, -318), look = Vector3.new(-250, 67, -330) },
	{ zone = "GlacierCaves", at = Vector3.new(-372, 117, -664), look = Vector3.new(-280, 117, -650) },
	{ zone = "DeepHollow", at = Vector3.new(0, 11, -452), look = Vector3.new(0, 11, -500) },
}

function Arrivals.build(map: Instance)
	local old = map:FindFirstChild("ZoneArrivals")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "ZoneArrivals"
	for _, p in ipairs(Arrivals.POINTS) do
		local part = Instance.new("Part")
		part.Name = "Arrival_" .. p.zone
		part.Size = Vector3.new(4, 1, 4)
		part.CFrame = CFrame.lookAt(p.at, Vector3.new(p.look.X, p.at.Y, p.look.Z))
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Transparency = 1
		part:SetAttribute("ZoneId", p.zone)
		part:SetAttribute("LookAt", p.look)
		part.Parent = folder
	end
	folder.Parent = map
	return folder
end

return Arrivals
