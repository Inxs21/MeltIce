--!strict
-- Recipes.Village
-- The starting hub: plaza and crystal fountain, the main road west to Snowy
-- Meadow with the shops along it, the hub hall, the event arena, the side
-- roads to the other bridges, and the sanctuary neighbourhood.
--
-- This is the GRAYBOX: every piece is at its final size and position, so the
-- layout can be walked and judged before any of it is dressed. Dressing
-- (imported models) replaces what these boxes look like, not where they are.
--
-- Every building comes out of ONE kit function, `hut`. A shop is told apart by
-- its silhouette -- footprint, roof pitch, awning, chimney -- not by a different
-- construction. Changing the kit changes the whole village at once.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Build = require(Shared.Util.Build)
local GridConfig = require(Shared.Config.GridConfig)
local Palette = require(Shared.Config.Palette)

local Village = {}

local GROUND = GridConfig.GROUND_Y

export type HutSpec = {
	name: string,
	position: Vector3,
	facing: number,          -- radians, 0 faces +Z
	footprint: Vector2,
	wallHeight: number,
	roofPitch: number,       -- 0 = flat, 1 = steep
	wallFamily: string,
	roofFamily: string,
	awning: boolean,
	awningFamily: string?,
	chimney: boolean,
	signText: string?,
}

-- The one building kit. Walls, a pitched roof of two angled slabs, optional
-- awning, optional chimney, a door and two windows. All boxes, all on the grid.
function Village.hut(parent: Instance, spec: HutSpec): Model
	local model = Instance.new("Model")
	model.Name = spec.name

	local base = CFrame.new(spec.position) * CFrame.Angles(0, spec.facing, 0)
	local w, d = spec.footprint.X, spec.footprint.Y
	local h = spec.wallHeight

	-- Floor, one step darker than the walls so the building sits on the ground.
	Build.box({
		parent = model, family = spec.wallFamily, shade = -1,
		size = Vector3.new(w + 1.5, 1, d + 1.5),
		cf = base * CFrame.new(0, 0.5, 0), name = "Floor",
	})

	-- Four walls as slabs, so the inside stays hollow and cheap.
	local t = 1 -- wall thickness
	local walls = {
		{ size = Vector3.new(w, h, t), offset = Vector3.new(0, h / 2 + 1, d / 2 - t / 2), name = "WallFront" },
		{ size = Vector3.new(w, h, t), offset = Vector3.new(0, h / 2 + 1, -d / 2 + t / 2), name = "WallBack" },
		{ size = Vector3.new(t, h, d), offset = Vector3.new(w / 2 - t / 2, h / 2 + 1, 0), name = "WallLeft" },
		{ size = Vector3.new(t, h, d), offset = Vector3.new(-w / 2 + t / 2, h / 2 + 1, 0), name = "WallRight" },
	}
	for _, wall in ipairs(walls) do
		Build.box({
			parent = model, family = spec.wallFamily,
			size = wall.size, cf = base * CFrame.new(wall.offset), name = wall.name,
		})
	end

	-- Corner posts: a stroke one step darker, which is all the edge definition
	-- these shapes need.
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			Build.box({
				parent = model, family = "WoodDark",
				size = Vector3.new(1.3, h + 1, 1.3),
				cf = base * CFrame.new(sx * w / 2, h / 2 + 1, sz * d / 2),
				name = "Post",
			})
		end
	end

	-- Roof: two angled slabs meeting at a ridge. Pitch is the building's accent.
	-- A slab runs from the eave at (z = +-d/2, y = h+1) up to the ridge at
	-- (z = 0, y = h+1+rise), so its centre sits at z = +-d/4, y = h+1+rise/2.
	-- Rotating about X by +side*slope drops the eave end; the opposite sign
	-- splays the pair into a V.
	-- Check: for side = +1 the eave is the slab's local +Z end, which rotation
	-- by rx moves to y = -(L/2)*sin(rx); that is below centre only when
	-- sin(rx) > 0, so rx = +slope. The side = -1 case mirrors to the same sign.
	local rise = (d / 2) * spec.roofPitch
	local slope = math.atan2(rise, d / 2)
	local slabLength = math.sqrt((d / 2) ^ 2 + rise ^ 2) + 1.5
	for _, side in ipairs({ -1, 1 }) do
		local slabCf = base
			* CFrame.new(0, h + 1 + rise / 2, side * d / 4)
			* CFrame.Angles(side * slope, 0, 0)
		Build.box({
			parent = model, family = spec.roofFamily,
			size = Vector3.new(w + 3, 0.9, slabLength),
			cf = slabCf, name = "RoofSlab",
		})
		-- Snow on the roof: a stroke a step lighter, lying on the same plane.
		local snow = Build.box({
			parent = model, family = "Snow",
			size = Vector3.new(w + 2.4, 0.45, slabLength * 0.78),
			cf = slabCf * CFrame.new(0, 0.68, -side * slabLength * 0.08),
			name = "RoofSnow",
		})
		snow.CanCollide = false
		snow.CanQuery = false
	end
	Build.box({
		parent = model, family = spec.roofFamily, shade = -1,
		size = Vector3.new(w + 3.4, 1, 1.2),
		cf = base * CFrame.new(0, h + 1 + rise, 0), name = "Ridge",
	})

	-- Door and windows, cut as darker inset boxes on the front face.
	Build.box({
		parent = model, family = "WoodDark", shade = -1,
		size = Vector3.new(3.2, 5, 0.4),
		cf = base * CFrame.new(0, 3.5, d / 2), name = "Door",
	})

	-- Where someone travelling here should arrive: on the doorstep, outside,
	-- facing in. Teleporting to the building's own position drops the player
	-- inside the walls, behind the shopkeeper, which is both disorienting and
	-- skips the shopfront the building exists to show.
	model:SetAttribute("ArrivalPoint", (base * CFrame.new(0, 0, d / 2 + 8)).Position)
	model:SetAttribute("DoorPoint", (base * CFrame.new(0, 0, d / 2)).Position)
	for _, sx in ipairs({ -1, 1 }) do
		Build.box({
			parent = model, family = "Gold",
			size = Vector3.new(2.4, 2.4, 0.3),
			cf = base * CFrame.new(sx * (w / 2 - 2.6), h * 0.65 + 1, d / 2),
			name = "Window",
		})
	end

	if spec.awning then
		local family = spec.awningFamily or "Awning"
		Build.box({
			parent = model, family = family,
			size = Vector3.new(w + 1, 0.6, 4),
			cf = base * CFrame.new(0, h - 0.5, d / 2 + 2) * CFrame.Angles(-0.35, 0, 0),
			name = "Awning",
		})
		-- Stripes: alternating strokes, a step lighter, no gradient.
		for i = 0, 4 do
			Build.stroke(model, family,
				(base * CFrame.new(-w / 2 + 1 + i * (w / 4), h - 0.3, d / 2 + 2)
					* CFrame.Angles(-0.35, 0, 0)).Position,
				Vector3.new(1.1, 0.3, 3.8), 2, "AwningStripe")
		end
	end

	if spec.chimney then
		-- The chimney must clear the slope it pokes through, so its height is
		-- measured from the roof plane directly above its own z offset.
		local chimneyZ = -d / 5
		local roofYAtChimney = h + 1 + rise * (1 - math.abs(chimneyZ) / (d / 2))
		local stackHeight = roofYAtChimney - (h + 1) + 6
		Build.box({
			parent = model, family = "Stone",
			size = Vector3.new(2.6, stackHeight, 2.6),
			cf = base * CFrame.new(w / 4, h + 1 + stackHeight / 2, chimneyZ),
			name = "Chimney",
		})
		Build.stroke(model, "Snow",
			(base * CFrame.new(w / 4, h + 1 + stackHeight, chimneyZ)).Position,
			Vector3.new(3.1, 0.5, 3.1), 0, "ChimneyCap")
	end

	if spec.signText then
		Build.sign(model, (base * CFrame.new(0, 0, d / 2 + 6)).Position, spec.facing, spec.signText, 0.9)
	end

	model.Parent = parent
	model.PrimaryPart = model:FindFirstChild("Floor") :: BasePart?
	return model
end

local H = GridConfig.Hub
local SURFACE = H.surface

-- A point on the island's surface, from hub coordinates.
local function onSurface(p: Vector3, lift: number?): Vector3
	return Vector3.new(p.X, SURFACE + (lift or 0), p.Z)
end

-- A flat disc lying on the surface. A cylinder part is still one primitive,
-- and a round plaza made of a hundred boxes was the reason the old one could
-- not be seen.
local function disc(parent: Instance, family: string, center: Vector3, radius: number, thickness: number, shade: number?, name: string): Part
	local part = Build.box({
		parent = parent, family = family, shade = shade,
		size = Vector3.new(thickness, radius * 2, radius * 2),
		cf = CFrame.new(onSurface(center, thickness / 2 - 0.2)) * CFrame.Angles(0, 0, math.pi / 2),
		name = name,
	})
	part.Shape = Enum.PartType.Cylinder
	return part
end

-- One stretch of paving between two points.
local function road(parent: Instance, spec: { name: string, from: Vector3, to: Vector3, width: number })
	local a, b = onSurface(spec.from, 0), onSurface(spec.to, 0)
	local span = b - a
	local mid = a + span / 2
	Build.box({
		parent = parent, family = "Cobble",
		size = Vector3.new(spec.width, 0.4, span.Magnitude + spec.width * 0.5),
		cf = CFrame.lookAt(mid, mid + span.Unit) * CFrame.new(0, 0, 0),
		name = spec.name,
	})
end

-- The plaza: a paved disc, a kerb, and the crystal fountain in the middle.
-- The fountain is the first landmark a new player sees, so it is tall enough
-- to read across the whole village.
local function plaza(parent: Instance)
	local c = H.plaza.center
	local r = H.plaza.radius
	disc(parent, "Cobble", c, r, 0.6, 0, "PlazaFloor")
	disc(parent, "Cobble", c, r * 0.55, 0.7, 1, "PlazaInner")

	-- Kerb, low enough to step over: it marks the edge, it is not a wall.
	-- Skipped wherever a road comes in, so no road starts with a ledge.
	local pieces = 44
	for i = 0, pieces - 1 do
		local angle = (i / pieces) * math.pi * 2
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local at = c + dir * (r + 1)
		local blocked = false
		for _, spec in ipairs(H.roads) do
			local a, b = spec.from, spec.to
			local ab = b - a
			local t = math.clamp((at - a):Dot(ab) / ab:Dot(ab), 0, 1)
			if (a + ab * t - at).Magnitude < spec.width / 2 + 3 then
				blocked = true
				break
			end
		end
		if not blocked then
			Build.box({
				parent = parent, family = "Stone", shade = -1,
				size = Vector3.new(6.4, 1, 1.6),
				cf = CFrame.new(onSurface(at, 0.5)) * CFrame.Angles(0, -angle + math.pi / 2, 0),
				name = "Kerb",
			})
		end
	end

	-- Fountain basin and the crystal.
	Build.ring(parent, "Stone", onSurface(c, 1.4), 10, 18, Vector3.new(3.6, 2.8, 2.2), 0, "FountainWall")
	disc(parent, "Water", c, 9, 1.4, 1, "FountainWater")
	local crystal = Build.box({
		parent = parent, family = "Crystal",
		size = Vector3.new(5, 18, 5),
		cf = CFrame.new(onSurface(c, 10)) * CFrame.Angles(0, 0.6, 0.06),
		name = "FountainCrystal", transparency = 0.15,
	})
	crystal.CanCollide = false
	for i = 0, 4 do
		local angle = i / 5 * math.pi * 2
		local at = c + Vector3.new(math.cos(angle) * 3.4, 0, math.sin(angle) * 3.4)
		local shard = Build.box({
			parent = parent, family = "Crystal",
			size = Vector3.new(2.6, 9 + (i % 2) * 3, 2.6),
			cf = CFrame.new(onSurface(at, 5.5)) * CFrame.Angles(math.cos(angle) * 0.35, angle, math.sin(angle) * -0.35),
			name = "FountainShard", transparency = 0.15,
		})
		shard.CanCollide = false
	end
end

-- The event arena: a round floor, a low wall, banner posts.
local function arena(parent: Instance)
	local a = H.arena.center
	local r = H.arena.radius
	disc(parent, "Stone", a, r, 0.8, 1, "ArenaFloor")
	Build.ring(parent, "Stone", onSurface(a, 1.4), r, 30, Vector3.new(5.4, 2.4, 2), -1, "ArenaWall")
	for i = 0, 5 do
		local angle = (i / 6) * math.pi * 2 + 0.3
		local postAt = a + Vector3.new(math.cos(angle) * (r + 3), 0, math.sin(angle) * (r + 3))
		Build.at(parent, "WoodDark", onSurface(postAt, 7), Vector3.new(1.2, 14, 1.2), 0, "BannerPost")
		Build.at(parent, "Aurora", onSurface(postAt, 10), Vector3.new(0.4, 6, 3.6), 0, "Banner")
	end
	-- The sign faces the path in from the plaza.
	local toward = (H.plaza.center - a).Unit
	Build.sign(parent, onSurface(a + toward * (r + 8)), math.atan2(toward.X, toward.Z), "Event Arena", 1.2)
end

-- The gate out to Snowy Meadow. In the finished world a guardian stands here;
-- for now it is the landmark at the end of the main road, tall enough to be
-- seen from the spawn.
local function meadowGate(parent: Instance)
	local g = H.meadowGate
	for _, side in ipairs({ -1, 1 }) do
		Build.at(parent, "Crystal", onSurface(g + Vector3.new(0, 0, side * 17), 20), Vector3.new(7, 40, 7), 0, "GatePillar")
	end
	Build.at(parent, "Crystal", onSurface(g, 41), Vector3.new(8, 6, 42), 1, "GateLintel")
	Build.sign(parent, onSurface(g + Vector3.new(10, 0, 0)), math.pi / 2, "Snowy Meadow", 1.3)
end

-- Twenty fenced plots in one neighbourhood, each with a name sign facing its
-- street. The plot model's contract with SanctuaryService is unchanged: a Pad
-- as PrimaryPart, a NameSign with a Board, a Slots folder, and a Yard.
local function sanctuaryPlots(parent: Instance): Folder
	local folder = Build.freshFolder(parent, "SanctuaryPlots")
	local S = GridConfig.Sanctuary

	-- Use the explicit horseshoe plot order if provided (already ordered
	-- nearest-to-hub first), otherwise fall back to sorting legacy rows.
	local spots = {}
	if S.plots then
		for _, spot in ipairs(S.plots) do
			table.insert(spots, spot)
		end
	elseif S.rows then
		for _, row in ipairs(S.rows) do
			for _, x in ipairs(row.xs) do
				table.insert(spots, { center = Vector3.new(x, 0, row.z), front = row.front })
			end
		end
		table.sort(spots, function(a, b)
			return a.center.Magnitude < b.center.Magnitude
		end)
	end

	for i = 1, math.min(S.count, #spots) do
		local spot = spots[i]
		local center = onSurface(spot.center)

		local plot = Instance.new("Model")
		plot.Name = `Plot_{i}`
		plot:SetAttribute("PlotIndex", i)
		plot:SetAttribute("OwnerUserId", 0)

		-- The pad lies on the surface rather than sinking into it.
		local pad = Build.slab(plot, "Snow", center - Vector3.new(0, 0.6, 0), S.plotSize, 0.8, 0, "Pad")
		plot.PrimaryPart = pad

		-- The plot's own frame: local -Z is the street side.
		local half = S.plotSize / 2
		local frame = CFrame.lookAt(center, center + spot.front)
		local yaw = math.atan2(-spot.front.X, -spot.front.Z)

		-- Fence: LOW, about knee height on a player. It marks the yard; it must
		-- never hide what is inside it from someone walking past. The street
		-- side has a wide gap in the middle so the yard reads as open.
		local FENCE = 2.4
		local function rail(from: Vector3, to: Vector3)
			local span = to - from
			local mid = from + span / 2
			for _, h in ipairs({ 1.0, 2.0 }) do
				Build.box({
					parent = plot, family = "Wood",
					size = Vector3.new(0.4, 0.36, span.Magnitude),
					cf = CFrame.lookAt(mid, mid + span.Unit) * CFrame.new(0, h, 0),
					name = "FenceRail",
				})
			end
			local posts = math.max(1, math.floor(span.Magnitude / 6))
			for p = 0, posts do
				local at = from + span * (p / posts)
				Build.box({
					parent = plot, family = "WoodDark",
					size = Vector3.new(0.6, FENCE, 0.6),
					cf = CFrame.new(at + Vector3.new(0, FENCE / 2, 0)),
					name = "FencePost",
				})
			end
		end
		local function corner(x: number, z: number): Vector3
			return (frame * CFrame.new(x, 0, z)).Position
		end
		local GAP = 6.5 -- wide 13-stud open exhibition mouth on the courtyard side
		rail(corner(-half.X, half.Y), corner(half.X, half.Y))       -- back
		rail(corner(-half.X, -half.Y), corner(-half.X, half.Y))     -- left
		rail(corner(half.X, -half.Y), corner(half.X, half.Y))       -- right
		rail(corner(-half.X, -half.Y), corner(-GAP, -half.Y))       -- front, left of gate
		rail(corner(GAP, -half.Y), corner(half.X, -half.Y))         -- front, right of gate

		-- Where travel to this plot should land: on the street, at the gate,
		-- looking in. TravelService reads it, so it does not have to guess
		-- which way a plot faces.
		plot:SetAttribute("ArrivalPoint", corner(0, -half.Y - 6))
		plot:SetAttribute("DoorPoint", corner(0, -half.Y))

		-- Slot markers, deliberately invisible.
		--
		-- These used to be paving tiles an animal stood on, which made a plot
		-- read as a shop shelf. The animals walk around the yard now, so a slot
		-- is only a number -- how many you may keep -- and the marker survives
		-- just to give each new arrival somewhere to start from.
		local slots = Instance.new("Folder")
		slots.Name = "Slots"
		slots.Parent = plot
		for slot = 1, 12 do
			local col = (slot - 1) % 4
			local row = math.floor((slot - 1) / 4)
			local marker = Instance.new("Part")
			marker.Name = `Slot_{slot}`
			marker.Size = Vector3.new(1, 1, 1)
			marker.CFrame = frame * CFrame.new(-10.5 + col * 7, 0.3, -7 + row * 7)
			marker.Anchored = true
			marker.CanCollide = false
			marker.CanQuery = false
			marker.CanTouch = false
			marker.Transparency = 1
			marker:SetAttribute("SlotIndex", slot)
			marker.Parent = slots
		end

		-- A patch of trodden snow in the middle of the yard, so the ground the
		-- animals walk on does not read as untouched.
		Build.box({
			parent = plot, family = "Snow",
			size = Vector3.new(S.plotSize.X - 9, 0.3, S.plotSize.Y - 9),
			cf = frame * CFrame.new(0, 0.05, 0), shade = -1, name = "Yard",
			collide = false,
		})

		-- Low-profile owner sign at the gatepost so it never hides pets.
		local signAt = corner(-GAP - 3.5, -half.Y - 1.4)
		local sign = Build.sign(plot, Vector3.new(signAt.X, SURFACE, signAt.Z), yaw, "Empty Sanctuary", 0.55)
		sign.Name = "NameSign"

		plot.Parent = folder
	end

	return folder
end

-- Bridges from the plaza out to each zone.
local function bridges(parent: Instance)
	for _, bridge in ipairs(GridConfig.Bridges) do
		local from = Vector3.new(bridge.from.X, GROUND, bridge.from.Z)
		local to = Vector3.new(bridge.to.X, GROUND, bridge.to.Z)
		local span = (to - from)
		local length = span.Magnitude
		local mid = from + span * 0.5
		local look = CFrame.lookAt(mid, mid + span.Unit)

		-- Deck, in planks, with a gentle arch.
		local planks = math.floor(length / 4)
		for i = 0, planks - 1 do
			local t = (i + 0.5) / planks
			local arch = math.sin(t * math.pi) * 2.5
			local at = from + span * t + Vector3.new(0, arch, 0)
			Build.box({
				parent = parent, family = "Wood",
				size = Vector3.new(bridge.width, 0.9, 4.2),
				cf = CFrame.lookAt(at, at + span.Unit),
				shade = if i % 2 == 0 then 0 else 1,
				name = `Bridge_{bridge.zone}_Plank{i}`,
			})
		end

		-- Moving walkways, one lane each way.
		--
		-- The brief warns that bridges bottleneck players, and the rescale made
		-- every crossing about a third longer. A conveyor lane keeps the walk
		-- short without shrinking the map or handing out a speed boost that
		-- would also apply inside the ice fields. Walking against a lane still
		-- works, at a crawl, so nobody is ever carried somewhere they did not
		-- choose to go.
		--
		-- An anchored part with AssemblyLinearVelocity set is Roblox's conveyor:
		-- the part itself never moves, and anything resting on it is pushed.
		-- 20 studs/s of surface, against a walk speed of 20. Friction eats some
		-- of it: standing on a lane measured 13.4 studs/s at a setting of 16, so
		-- riding one is a little slower than walking and walking along one is
		-- close to twice as fast. Walking the wrong way up a lane still moves
		-- you, slowly, which is the point of not making it faster than this.
		local laneWidth = bridge.width / 2 - 1.4
		for _, side in ipairs({ -1, 1 }) do
			local direction = span.Unit * side * 20
			for i = 0, planks - 1 do
				local t = (i + 0.5) / planks
				local arch = math.sin(t * math.pi) * 2.5
				local at = from + span * t + Vector3.new(0, arch, 0)
				local lane = Build.box({
					parent = parent, family = "Stone",
					size = Vector3.new(laneWidth, 0.5, 4.2),
					cf = CFrame.lookAt(at, at + span.Unit)
						* CFrame.new(side * (laneWidth / 2 + 0.7), 0.7, 0),
					shade = if i % 2 == 0 then 1 else 2,
					name = `Bridge_{bridge.zone}_Lane{if side < 0 then "Out" else "In"}{i}`,
				})
				lane.TopSurface = Enum.SurfaceType.Smooth
				lane.AssemblyLinearVelocity = direction
			end
		end

		-- Rails and posts.
		for _, side in ipairs({ -1, 1 }) do
			for i = 0, 5 do
				local t = i / 5
				local arch = math.sin(t * math.pi) * 2.5
				local at = from + span * t + Vector3.new(0, arch, 0)
				local cf = CFrame.lookAt(at, at + span.Unit) * CFrame.new(side * bridge.width / 2, 2.5, 0)
				Build.box({ parent = parent, family = "WoodDark", size = Vector3.new(0.8, 4.5, 0.8), cf = cf, name = "BridgePost" })
			end
			Build.box({
				parent = parent, family = "Wood",
				size = Vector3.new(0.6, 0.7, length),
				cf = look * CFrame.new(side * bridge.width / 2, 4.2, 0),
				name = "BridgeRail",
			})
		end
	end
end

-- Shops and the hub hall, from the same kit, at the sizes the scale guide
-- asks for: shops 25-35 studs to the ridge, the hall bigger than any of them.
-- In the graybox these are massing; dressing swaps their look, and keeps the
-- ArrivalPoint and DoorPoint the travel buttons rely on.
local function buildings(parent: Instance)
	local function at(spec: { position: Vector3, facing: number }): Vector3
		return Vector3.new(spec.position.X, SURFACE - 1, spec.position.Z)
	end

	Village.hut(parent, {
		name = "EquipmentShop",
		position = at(H.equipmentShop), facing = H.equipmentShop.facing,
		footprint = Vector2.new(26, 22), wallHeight = 14, roofPitch = 0.95,
		wallFamily = "Wood", roofFamily = "Roof",
		awning = true, awningFamily = "Awning", chimney = false,
		signText = "Equipment Shop",
	})

	Village.hut(parent, {
		name = "SellStation",
		position = at(H.sellStation), facing = H.sellStation.facing,
		footprint = Vector2.new(24, 22), wallHeight = 13, roofPitch = 0.95,
		wallFamily = "Wood", roofFamily = "Gold",
		awning = true, awningFamily = "Gold", chimney = true,
		signText = "Sell Animals",
	})

	Village.hut(parent, {
		name = "TokenShop",
		position = at(H.tokenShop), facing = H.tokenShop.facing,
		footprint = Vector2.new(22, 20), wallHeight = 13, roofPitch = 1.3,
		wallFamily = "Void", roofFamily = "Aurora",
		awning = false, chimney = false,
		signText = "Frost Token Shop",
	})

	-- The hub hall stands on a terrace, a few steps up: the one change of
	-- level in the village, and the reason it reads as the important building.
	local L = H.lodge.position
	local TERRACE = 3
	Build.at(parent, "Stone", onSurface(L + Vector3.new(0, 0, 4), TERRACE / 2 - 0.2), Vector3.new(54, TERRACE, 46), 0, "LodgeTerrace")
	-- Steps down to the plaza side, each one a stud high.
	for step = 1, TERRACE do
		Build.at(parent, "Stone", onSurface(L + Vector3.new(0, 0, 27 + step * 2.4), (TERRACE - step) + 0.5 - 0.2),
			Vector3.new(20, 1, 2.6), 1, "LodgeStep")
	end
	Village.hut(parent, {
		name = "Lodge",
		position = Vector3.new(L.X, SURFACE + TERRACE - 1.2, L.Z), facing = H.lodge.facing,
		footprint = Vector2.new(36, 26), wallHeight = 18, roofPitch = 1.2,
		wallFamily = "Wood", roofFamily = "Roof",
		awning = false, chimney = true,
		signText = nil,
	})
end

-- Lamps line every road and ring the plaza: warm points of light that also
-- mark where to walk. About two player heights tall.
local function lamp(parent: Instance, at: Vector3)
	local base = onSurface(at)
	Build.at(parent, "WoodDark", base + Vector3.new(0, 5.5, 0), Vector3.new(0.8, 11, 0.8), 0, "LampPost")
	local head = Build.at(parent, "Gold", base + Vector3.new(0, 11.2, 0), Vector3.new(2, 2.4, 2), 0, "LampHead")
	head.Material = Enum.Material.Neon
	local light = Instance.new("PointLight")
	light.Range = 20
	light.Brightness = 1
	light.Color = Palette.shade("Heat", 1)
	light.Parent = head
end

local function lamps(parent: Instance)
	-- Plaza ring, with gaps where the roads come in.
	for i = 0, 7 do
		local angle = (i / 8) * math.pi * 2 + math.pi / 8
		lamp(parent, Vector3.new(math.cos(angle), 0, math.sin(angle)) * (H.plaza.radius - 3))
	end
	-- Along the roads, both sides, staggered.
	for _, spec in ipairs(H.roads) do
		local span = spec.to - spec.from
		local side = Vector3.new(-span.Unit.Z, 0, span.Unit.X)
		local spacing = if spec.name == "MeadowRoad" then 24 else 34
		local n = math.floor(span.Magnitude / spacing)
		for k = 1, n - 1 do
			local at = spec.from + span.Unit * (k * spacing)
			local s = if k % 2 == 0 then 1 else -1
			if spec.name == "MeadowRoad" then
				-- The main road gets them on both sides: it is the one road
				-- that should read as an avenue from the spawn.
				lamp(parent, at + side * (spec.width / 2 + 1.5))
				lamp(parent, at - side * (spec.width / 2 + 1.5))
			else
				lamp(parent, at + side * s * (spec.width / 2 + 1.5))
			end
		end
	end
end

-- Signposts where a choice of direction is made.
local function signposts(parent: Instance)
	local c = H.plaza.center
	local r = H.plaza.radius
	-- At the plaza's south exit, pointing into the neighbourhood.
	Build.sign(parent, onSurface(c + Vector3.new(14, 0, r + 4)), 0, "Sanctuary", 1)
	-- At the west exit, down the main road.
	Build.sign(parent, onSurface(c + Vector3.new(-r - 4, 0, 18)), math.pi / 2, "Shops & Meadow", 1)
end

function Village.build(parent: Instance)
	local folder = Build.freshFolder(parent, "Village")
	for _, spec in ipairs(H.roads) do
		road(folder, spec)
	end
	plaza(folder)
	arena(folder)
	buildings(folder)
	meadowGate(folder)
	lamps(folder)
	signposts(folder)
	bridges(folder)
	sanctuaryPlots(parent)
end

return Village
