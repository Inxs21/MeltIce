--!strict
-- Recipes.SanctuaryHorseshoe
-- Single-level inward-facing horseshoe sanctuary neighborhood (7W + 6S + 7E = 20
-- plots) surrounding a compact, open enchanted viewing courtyard, framed by
-- layered cliffs, a centered glowing frozen waterfall, tall snowy conifers,
-- and enchanted cyan crystals.
--
-- Preserves all 20 plots, 30x30 dimensions, 12 slots, ArrivalPoint/DoorPoint,
-- NameSign, Pad, Yard, and SanctuaryService/PlotController/TravelService contracts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GridConfig = require(Shared.Config.GridConfig)
local Build = require(Shared.Util.Build)
local FrostSurface = require(Shared.Util.FrostSurface)

local SanctuaryHorseshoe = {}

local H = GridConfig.Hub
local S = GridConfig.Sanctuary
local Y = H.surface -- 7.0 walkable surface
local TAU = math.pi * 2

-- Palette matching the blue-purple enchanted winter village & concept
local COL_SNOW       = Color3.fromRGB(204, 220, 240)
local COL_SNOW_BRIGHT = Color3.fromRGB(235, 242, 255)
local COL_STONE_A    = Color3.fromRGB(186, 184, 218)
local COL_STONE_B    = Color3.fromRGB(174, 172, 208)
local COL_KERB       = Color3.fromRGB(146, 142, 184)
local COL_ICE_INLAY  = Color3.fromRGB(154, 212, 246)
local COL_ICE_RIM    = Color3.fromRGB(122, 178, 228)
local COL_WOOD       = Color3.fromRGB(176, 128, 84)
local COL_WOOD_DARK  = Color3.fromRGB(128, 88, 56)
local COL_AMBER      = Color3.fromRGB(255, 192, 108)
local COL_CYAN_GLOW  = Color3.fromRGB(108, 232, 255)
local COL_BANNER     = Color3.fromRGB(116, 78, 178)
local COL_CLIFF_BASE = Color3.fromRGB(122, 126, 168)

-- Asset lookup helper (reuses imported models from ServerStorage.AssetLibrary)
local assetCache: { [string]: Instance? } = {}
local function findAsset(name: string): Instance?
	if assetCache[name] ~= nil then
		return assetCache[name]
	end
	local lib = ServerStorage:FindFirstChild("AssetLibrary")
	if not lib then
		return nil
	end
	local found = lib:FindFirstChild(name, true)
	assetCache[name] = found or false
	return found
end

local function part(parent: Instance, cf: CFrame, size: Vector3, color: Color3, name: string, mat: Enum.Material?, collide: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = collide == true
	p.CanQuery = collide == true
	p.CanTouch = false
	p.Material = mat or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.CFrame = cf
	p.Size = size
	p.Parent = parent
	return p
end

local function placeModel(parent: Instance, assetName: string, pos: Vector3, yawRad: number, targetHeight: number, label: string?): Model?
	local src = findAsset(assetName)
	if not src then
		return nil
	end
	local clone = src:Clone()
	local model: Model
	if clone:IsA("Model") then
		model = clone
	else
		model = Instance.new("Model")
		clone.Parent = model
	end
	model.Name = label or assetName

	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		elseif d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end

	local cf, sz = model:GetBoundingBox()
	if sz.Y > 0.01 and targetHeight > 0 then
		local scale = targetHeight / sz.Y
		model:ScaleTo(math.clamp(scale, 0.05, 25))
		cf, sz = model:GetBoundingBox()
	end

	local pivot = model:GetPivot()
	local bottomY = cf.Position.Y - sz.Y / 2
	local offset = pivot.Position - Vector3.new(cf.Position.X, bottomY, cf.Position.Z)
	local rot = CFrame.Angles(0, yawRad, 0)
	model:PivotTo(CFrame.new(pos) * rot * CFrame.new(rot:VectorToObjectSpace(offset)))
	model.Parent = parent
	return model
end

local function addWarmLight(parent: Instance, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = COL_AMBER
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = parent
end

local function addCyanLight(parent: Instance, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = COL_CYAN_GLOW
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = parent
end

---------------------------------------------------------------------------
-- 1. Clean legacy stacked-sanctuary clutter in Z > 51
---------------------------------------------------------------------------
local function clearLegacySouth(map: Folder)
	local village = map:FindFirstChild("Village")
	if not village then
		return
	end

	-- Remove old stacked roads and roadside lamp posts in Z > 51
	local legacyRoadNames = {
		AvenueA = true, AvenueB = true, LoopWest = true, LoopEast = true, GlacierLane = true,
	}
	for _, c in ipairs(village:GetChildren()) do
		if c:IsA("BasePart") then
			if legacyRoadNames[c.Name] then
				c:Destroy()
			elseif c.Position.Z > 51 and (c.Name == "LampPost" or c.Name == "LampHead" or c.Name == "Kerb") then
				c:Destroy()
			end
		end
	end

	-- Remove old southern dressing/detail/polish/overhaul objects in Z > 52
	-- (strictly preserves Plaza z <= 46 and SellStation z ≈ 38..49)
	for _, fname in ipairs({ "HubDetail", "HubDressing2", "HubPolish", "HubOverhaul" }) do
		local f = village:FindFirstChild(fname)
		if f then
			for _, c in ipairs(f:GetChildren()) do
				local pos: Vector3? = nil
				if c:IsA("BasePart") then
					pos = c.Position
				elseif c:IsA("Model") then
					pos = c:GetPivot().Position
				end
				if pos and pos.Z > 52 then
					c:Destroy()
				end
			end
		end
	end
end

---------------------------------------------------------------------------
-- 2. Seamless Southern Snow Peninsula Extension (Y = 7.0)
---------------------------------------------------------------------------
local function buildPeninsula(layer: Folder)
	local folder = Instance.new("Folder")
	folder.Name = "Peninsula"
	folder.Parent = layer

	-- Main flat walkable snow deck extending from Z = 170 to Z = 330, X = [-175, 175]
	-- Overlaps Island_Village (which ends at Z = 210) cleanly with identical color & material.
	local deckH = 14
	part(
		folder,
		CFrame.new(0, Y - deckH / 2, 250),
		Vector3.new(350, deckH, 164),
		COL_SNOW,
		"SouthPeninsulaDeck",
		Enum.Material.Snow,
		true
	)

	-- Rounded outer snow shoulders so the peninsula has a natural coastline beneath the cliffs
	local shoulders = {
		{ x = -155, z = 250, sx = 72, sz = 170 },
		{ x =  155, z = 250, sx = 72, sz = 170 },
		{ x =    0, z = 342, sx = 320, sz = 68 },
		{ x = -128, z = 322, sx = 96, sz = 84 },
		{ x =  128, z = 322, sx = 96, sz = 84 },
	}
	for i, sh in ipairs(shoulders) do
		part(
			folder,
			CFrame.new(sh.x, Y - deckH / 2 - 0.1, sh.z),
			Vector3.new(sh.sx, deckH, sh.sz),
			COL_SNOW,
			"PeninsulaShoulder_" .. i,
			Enum.Material.Snow,
			true
		)
	end

	-- Underwater rock foundation skirt so cliffs never look floating from low angles
	part(
		folder,
		CFrame.new(0, -4, 258),
		Vector3.new(385, 16, 210),
		COL_CLIFF_BASE,
		"PeninsulaRockBase",
		Enum.Material.Slate,
		false
	)
end

---------------------------------------------------------------------------
-- 3. Rebuild all 20 Sanctuary Plots in the Horseshoe Formation
---------------------------------------------------------------------------
local function buildHorseshoePlots(map: Folder, decoFolder: Folder)
	local oldPlots = map:FindFirstChild("SanctuaryPlots")
	if oldPlots then
		oldPlots:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = "SanctuaryPlots"
	folder.Parent = map

	local half = S.plotSize / 2
	local FENCE = 2.4
	local GAP = 6.5 -- 13-stud wide open exhibition mouth

	for i, spot in ipairs(S.plots) do
		if i > S.count then
			break
		end
		local center = Vector3.new(spot.center.X, Y, spot.center.Z)
		local front = spot.front.Unit
		local frame = CFrame.lookAt(center, center + front)
		local yaw = math.atan2(-front.X, -front.Z)

		local plot = Instance.new("Model")
		plot.Name = `Plot_{i}`
		plot:SetAttribute("PlotIndex", i)
		plot:SetAttribute("OwnerUserId", 0)
		plot:SetAttribute("Wing", spot.wing or "Main")

		-- Base Pad (PrimaryPart contract)
		local pad = Build.slab(plot, "Snow", center - Vector3.new(0, 0.6, 0), S.plotSize, 0.8, 0, "Pad")
		plot.PrimaryPart = pad

		local function corner(x: number, z: number): Vector3
			return (frame * CFrame.new(x, 0, z)).Position
		end

		-- Low-profile snowy wooden fence (knee-height so pets are 100% visible)
		local function rail(from: Vector3, to: Vector3)
			local span = to - from
			local mid = from + span / 2
			for _, h in ipairs({ 0.95, 1.85 }) do
				Build.box({
					parent = plot, family = "Wood",
					size = Vector3.new(0.36, 0.32, span.Magnitude),
					cf = CFrame.lookAt(mid, mid + span.Unit) * CFrame.new(0, h, 0),
					name = "FenceRail",
				})
			end
			-- Thin snow cap along the top rail
			part(
				plot,
				CFrame.lookAt(mid, mid + span.Unit) * CFrame.new(0, 2.08, 0),
				Vector3.new(0.42, 0.16, span.Magnitude - 0.3),
				COL_SNOW_BRIGHT,
				"FenceSnow",
				Enum.Material.Snow,
				false
			)
			local posts = math.max(1, math.floor(span.Magnitude / 7.5))
			for p = 0, posts do
				local at = from + span * (p / posts)
				Build.box({
					parent = plot, family = "WoodDark",
					size = Vector3.new(0.65, FENCE, 0.65),
					cf = CFrame.new(at + Vector3.new(0, FENCE / 2, 0)),
					name = "FencePost",
				})
				part(
					plot,
					CFrame.new(at + Vector3.new(0, FENCE + 0.12, 0)),
					Vector3.new(0.76, 0.24, 0.76),
					COL_SNOW_BRIGHT,
					"PostSnow",
					Enum.Material.Snow,
					false
				)
			end
		end

		rail(corner(-half.X,  half.Y), corner( half.X,  half.Y)) -- back
		rail(corner(-half.X, -half.Y), corner(-half.X,  half.Y)) -- left
		rail(corner( half.X, -half.Y), corner( half.X,  half.Y)) -- right
		rail(corner(-half.X, -half.Y), corner(-GAP,    -half.Y)) -- front left
		rail(corner( GAP,    -half.Y), corner( half.X, -half.Y)) -- front right

		-- Gate posts (slightly sturdier, still low-profile at 3.2 studs) + warm amber corner lanterns!
		for _, sx in ipairs({ -1, 1 }) do
			local gp = corner(sx * GAP, -half.Y)
			part(plot, CFrame.new(gp + Vector3.new(0, 1.5, 0)), Vector3.new(0.9, 3.0, 0.9), COL_WOOD_DARK, "GatePost", Enum.Material.Wood, true)
			part(plot, CFrame.new(gp + Vector3.new(0, 3.12, 0)), Vector3.new(1.05, 0.26, 1.05), COL_SNOW_BRIGHT, "GatePostSnow", Enum.Material.Snow, false)
		end

		-- Warm glowing lantern on front-right corner post (creates a golden perimeter ribbon
		-- around the entire horseshoe, matching the concept without excess PointLights)
		local lanternPos = corner(half.X, -half.Y)
		part(decoFolder, CFrame.new(lanternPos + Vector3.new(0, 1.8, 0)), Vector3.new(0.85, 3.6, 0.85), COL_WOOD_DARK, "CornerPost", Enum.Material.Wood, false)
		local lamp = part(decoFolder, CFrame.new(lanternPos + Vector3.new(0, 4.05, 0)), Vector3.new(0.75, 0.95, 0.75), COL_AMBER, "FenceLantern", Enum.Material.Neon, false)
		part(decoFolder, CFrame.new(lanternPos + Vector3.new(0, 4.65, 0)), Vector3.new(1.05, 0.28, 1.05), COL_WOOD_DARK, "LanternCap", Enum.Material.Wood, false)
		part(decoFolder, CFrame.new(lanternPos + Vector3.new(0, 4.86, 0)), Vector3.new(0.95, 0.2, 0.95), COL_SNOW_BRIGHT, "LanternSnow", Enum.Material.Snow, false)
		-- Place PointLight on every plot's corner lantern (20 soft warm lights total -> lightweight!)
		addWarmLight(lamp, 24, 1.15)

		-- TravelService & SanctuaryService attributes
		plot:SetAttribute("ArrivalPoint", corner(0, -half.Y - 7))
		plot:SetAttribute("DoorPoint", corner(0, -half.Y))

		-- 12 invisible Slot markers (exact 4x3 layout preserved)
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

		-- Trodden snow yard center
		Build.box({
			parent = plot, family = "Snow",
			size = Vector3.new(S.plotSize.X - 7, 0.28, S.plotSize.Y - 7),
			cf = frame * CFrame.new(0, 0.04, 0), shade = -1, name = "Yard",
			collide = false,
		})

		-- Low-profile owner NameSign right beside front-left fence (never blocks pets)
		local signAt = corner(-GAP - 3.6, -half.Y - 1.3)
		local sign = Build.sign(plot, Vector3.new(signAt.X, Y, signAt.Z), yaw, "Empty Sanctuary", 0.52)
		sign.Name = "NameSign"
		for _, t in ipairs(sign:GetDescendants()) do
			if t:IsA("TextLabel") then
				t.TextScaled = true
				t.TextStrokeTransparency = 0.5
			end
		end

		-- Subtle low decorative touches in the back corners (strictly < 1.5 studs, outside all slots)
		local cBackL = corner(-half.X + 2.2, half.Y - 2.2)
		local cBackR = corner( half.X - 2.2, half.Y - 2.2)
		placeModel(decoFolder, "SM_Snow_Pile", Vector3.new(cBackL.X, Y, cBackL.Z), i * 1.1, 1.1, "PlotCornerSnow")
		placeModel(decoFolder, if i % 2 == 0 then "ROCK_01_SmallSnowy" else "PLANT_01_GrassSnowy", Vector3.new(cBackR.X, Y, cBackR.Z), i * 1.7, 1.2, "PlotCornerAccent")

		plot.Parent = folder
	end
end

---------------------------------------------------------------------------
-- 4. Enchanted Frost Courtyard (Faceted Blue Ice Rink + Glowing Frost Paths)
---------------------------------------------------------------------------
-- Exact 2-WedgePart flat-topped horizontal triangle builder (zero gaps!)
local function buildIceTriangle(parent: Instance, a: Vector2, b: Vector2, c: Vector2, topY: number, thick: number, color: Color3)
	-- Pick the longest edge as the base so the altitude always falls strictly inside the base
	local ab = (b - a).Magnitude
	local bc = (c - b).Magnitude
	local ca = (a - c).Magnitude
	local p1, p2, apex = a, b, c
	if bc >= ab and bc >= ca then
		p1, p2, apex = b, c, a
	elseif ca >= ab and ca >= bc then
		p1, p2, apex = c, a, b
	end

	local baseVec = p2 - p1
	local baseLen = baseVec.Magnitude
	if baseLen < 0.05 then
		return
	end
	local baseDir = baseVec / baseLen
	local proj = (apex - p1):Dot(baseDir)
	local foot = p1 + baseDir * proj
	local altVec = apex - foot
	local altLen = altVec.Magnitude
	if altLen < 0.05 then
		return
	end

	local function makeRightWedge(corner: Vector2, baseEnd: Vector2)
		local seg = baseEnd - corner
		local segLen = seg.Magnitude
		if segLen < 0.05 then
			return
		end
		local dirB = Vector3.new(seg.X / segLen, 0, seg.Y / segLen)
		local dirA = Vector3.new(altVec.X / altLen, 0, altVec.Y / altLen)
		-- Roblox WedgePart 90-deg corner is at (-Y/2, +Z/2), apex at (+Y/2, +Z/2), baseEnd at (-Y/2, -Z/2).
		-- So +Y = dirA (foot -> apex), -Z = dirB (foot -> baseEnd) => zAxis = -dirB!
		local yAxis = dirA
		local zAxis = -dirB
		local xAxis = yAxis:Cross(zAxis)
		if xAxis.Magnitude < 0.5 then
			return
		end
		xAxis = xAxis.Unit
		local sx, sy, sz = thick, altLen + 0.04, segLen + 0.04
		local midXZ = corner + (baseEnd - corner) * 0.5 + altVec * 0.5
		local center = Vector3.new(midXZ.X, topY - thick * 0.5, midXZ.Y)
		local w = Instance.new("WedgePart")
		w.Name = "IceFacet"
		w.Anchored = true
		w.CanCollide = false
		w.CanQuery = false
		w.CanTouch = false
		w.Material = Enum.Material.SmoothPlastic
		w.Reflectance = 0.20
		w.Color = color
		w.Size = Vector3.new(sx, sy, sz)
		w.CFrame = CFrame.fromMatrix(center, xAxis, yAxis, zAxis)
		w.Parent = parent
	end

	makeRightWedge(foot, p1)
	makeRightWedge(foot, p2)
end

-- Seamless flat 3D Bezier Beam builder (FaceCamera = false -> lies 100% flat on XZ ground!)
-- Zero segmented parts, zero overlapping transparency seams, mathematically smooth curves.
local KAPPA = 0.5522847498 -- exact cubic Bezier handle ratio for a 90-degree circular arc

local function makeFlatAttachment(host: BasePart, pos: Vector3, tangentXZ: Vector3): Attachment
	local t = Vector3.new(tangentXZ.X, 0, tangentXZ.Z)
	if t.Magnitude < 1e-5 then
		t = Vector3.new(1, 0, 0)
	else
		t = t.Unit
	end
	-- Beam width runs along SecondaryAxis (Y). Placing SecondaryAxis horizontally in XZ
	-- perpendicular to tangent guarantees the Beam lies 100% flat facing straight up!
	local side = Vector3.yAxis:Cross(t).Unit
	local att = Instance.new("Attachment")
	att.CFrame = host.CFrame:ToObjectSpace(CFrame.fromMatrix(pos, t, side))
	att.Parent = host
	return att
end

local function addFlatBeam(
	host: BasePart,
	p0: Vector2, t0: Vector2, c0: number,
	p1: Vector2, t1: Vector2, c1: number,
	y: number,
	width: number,
	color: Color3,
	transp: number,
	lightEmission: number,
	lightInfluence: number,
	segments: number,
	name: string
): Beam
	local a0 = makeFlatAttachment(host, Vector3.new(p0.X, y, p0.Y), Vector3.new(t0.X, 0, t0.Y))
	local a1 = makeFlatAttachment(host, Vector3.new(p1.X, y, p1.Y), Vector3.new(t1.X, 0, t1.Y))
	local b = Instance.new("Beam")
	b.Name = name
	b.Attachment0 = a0
	b.Attachment1 = a1
	b.CurveSize0 = c0
	b.CurveSize1 = c1
	b.Width0 = width
	b.Width1 = width
	b.Color = ColorSequence.new(color)
	b.Transparency = NumberSequence.new(transp)
	b.LightEmission = lightEmission
	b.LightInfluence = lightInfluence
	b.FaceCamera = false
	b.Segments = segments
	b.ZOffset = 0
	b.Parent = host
	return b
end

-- Build a mathematically perfect rounded rectangle using 4 straight Beams + 4 exact 90-deg Bezier arc Beams!
local function buildRoundedRectBeam(
	host: BasePart,
	minX: number, maxX: number, minZ: number, maxZ: number, r: number,
	y: number, width: number, color: Color3, transp: number,
	lightEmission: number, lightInfluence: number, name: string
)
	local k = r * KAPPA
	-- 4 straight edges (clockwise: North, East, South, West)
	addFlatBeam(host, Vector2.new(minX + r, minZ), Vector2.new( 1,  0), 0, Vector2.new(maxX - r, minZ), Vector2.new( 1,  0), 0, y, width, color, transp, lightEmission, lightInfluence, 2, name .. "_N")
	addFlatBeam(host, Vector2.new(maxX, minZ + r), Vector2.new( 0,  1), 0, Vector2.new(maxX, maxZ - r), Vector2.new( 0,  1), 0, y, width, color, transp, lightEmission, lightInfluence, 2, name .. "_E")
	addFlatBeam(host, Vector2.new(maxX - r, maxZ), Vector2.new(-1,  0), 0, Vector2.new(minX + r, maxZ), Vector2.new(-1,  0), 0, y, width, color, transp, lightEmission, lightInfluence, 2, name .. "_S")
	addFlatBeam(host, Vector2.new(minX, maxZ - r), Vector2.new( 0, -1), 0, Vector2.new(minX, minZ + r), Vector2.new( 0, -1), 0, y, width, color, transp, lightEmission, lightInfluence, 2, name .. "_W")
	-- 4 exact 90-degree circular Bezier corners (NE, SE, SW, NW)
	addFlatBeam(host, Vector2.new(maxX - r, minZ), Vector2.new( 1,  0), k, Vector2.new(maxX, minZ + r), Vector2.new( 0,  1), -k, y, width, color, transp, lightEmission, lightInfluence, 20, name .. "_NE")
	addFlatBeam(host, Vector2.new(maxX, maxZ - r), Vector2.new( 0,  1), k, Vector2.new(maxX - r, maxZ), Vector2.new(-1,  0), -k, y, width, color, transp, lightEmission, lightInfluence, 20, name .. "_SE")
	addFlatBeam(host, Vector2.new(minX + r, maxZ), Vector2.new(-1,  0), k, Vector2.new(minX, maxZ - r), Vector2.new( 0, -1), -k, y, width, color, transp, lightEmission, lightInfluence, 20, name .. "_SW")
	addFlatBeam(host, Vector2.new(minX, minZ + r), Vector2.new( 0, -1), k, Vector2.new(minX + r, minZ), Vector2.new( 1,  0), -k, y, width, color, transp, lightEmission, lightInfluence, 20, name .. "_NW")
end

-- Build a mathematically perfect circle using 4 exact 90-deg Bezier arc Beams!
local function buildCircleBeam(host: BasePart, cx: number, cz: number, r: number, y: number, width: number, color: Color3, transp: number, lightEmission: number, name: string)
	local k = r * KAPPA
	addFlatBeam(host, Vector2.new(cx, cz - r), Vector2.new( 1,  0), k, Vector2.new(cx + r, cz), Vector2.new( 0,  1), -k, y, width, color, transp, lightEmission, 0.25, 20, name .. "_NE")
	addFlatBeam(host, Vector2.new(cx + r, cz), Vector2.new( 0,  1), k, Vector2.new(cx, cz + r), Vector2.new(-1,  0), -k, y, width, color, transp, lightEmission, 0.25, 20, name .. "_SE")
	addFlatBeam(host, Vector2.new(cx, cz + r), Vector2.new(-1,  0), k, Vector2.new(cx - r, cz), Vector2.new( 0, -1), -k, y, width, color, transp, lightEmission, 0.25, 20, name .. "_SW")
	addFlatBeam(host, Vector2.new(cx - r, cz), Vector2.new( 0, -1), k, Vector2.new(cx, cz - r), Vector2.new( 1,  0), -k, y, width, color, transp, lightEmission, 0.25, 20, name .. "_NW")
end

-- Build a single cubic Bezier curve Beam directly from control points P0, P1, P2, P3!
local function addCubicBezierBeam(
	host: BasePart,
	p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2,
	y: number, width: number, color: Color3, transp: number,
	lightEmission: number, lightInfluence: number, segments: number, name: string
)
	local v0 = p1 - p0
	local v1 = p3 - p2
	local c0 = v0.Magnitude
	local c1 = v1.Magnitude
	local t0 = if c0 > 1e-5 then v0 / c0 else (p3 - p0).Unit
	local t1 = if c1 > 1e-5 then v1 / c1 else (p3 - p0).Unit
	addFlatBeam(host, p0, t0, c0, p3, t1, -c1, y, width, color, transp, lightEmission, lightInfluence, segments, name)
end

-- Crisp glowing directional triple-chevron (>>>) rendered via SurfaceGui (zero blocky Parts!)
local function buildTripleChevron(parent: Instance, pos: Vector2, dir: Vector2, topY: number)
	local d = dir.Unit
	-- Point Top face's +X (right) along travel direction `d` so ">>>" points straight along `d`!
	local right = Vector3.new(d.X, 0, d.Y)
	local up = Vector3.yAxis
	local back = right:Cross(up).Unit -- ensures right-handed CFrame where Top face (+Y) has +X = `d`
	local holder = part(
		parent,
		CFrame.fromMatrix(Vector3.new(pos.X, topY, pos.Y), right, up, back),
		Vector3.new(12, 0.05, 8),
		COL_CYAN_GLOW,
		"ChevronSurface",
		Enum.Material.SmoothPlastic,
		false
	)
	holder.Transparency = 1

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.LightInfluence = 0
	gui.Brightness = 2.0
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 32
	gui.Parent = holder

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Text = "›››"
	lbl.Font = Enum.Font.FredokaOne
	lbl.TextScaled = true
	lbl.TextColor3 = Color3.fromRGB(224, 252, 255)
	lbl.TextStrokeColor3 = Color3.fromRGB(70, 215, 255)
	lbl.TextStrokeTransparency = 0.2
	lbl.Parent = gui
end

-- Organic branching frost crack embedded in the ice surface
local function buildIceCrack(parent: Instance, origin: Vector2, yaw: number, scale: number, topY: number)
	local cf = CFrame.new(origin.X, topY, origin.Y) * CFrame.Angles(0, yaw, 0)
	local col = Color3.fromRGB(212, 238, 255)
	local segs = {
		{ x = 0, z = 0, a = 0, l = 9 * scale, w = 0.28 },
		{ x = 0.6 * scale, z = 4.5 * scale, a = 0.35, l = 7.5 * scale, w = 0.22 },
		{ x = -1.2 * scale, z = -3.8 * scale, a = -0.52, l = 6.5 * scale, w = 0.20 },
		{ x = 2.8 * scale, z = 8.2 * scale, a = -0.28, l = 5.5 * scale, w = 0.16 },
		{ x = -2.2 * scale, z = 2.0 * scale, a = 0.92, l = 4.2 * scale, w = 0.15 },
	}
	for _, s in ipairs(segs) do
		local p = part(
			parent,
			cf * CFrame.new(s.x, 0, s.z) * CFrame.Angles(0, s.a, 0),
			Vector3.new(s.w, 0.04, s.l),
			col,
			"IceCrack",
			Enum.Material.Ice,
			false
		)
		p.Transparency = 0.22
	end
end

-- Generate smooth rounded-rectangle polyline in XZ (exact circular corner arcs!)
local function roundedRectPoints(minX: number, maxX: number, minZ: number, maxZ: number, r: number, arcSteps: number): { Vector2 }
	local pts: { Vector2 } = {}
	local corners = {
		{ cx = maxX - r, cz = minZ + r, a0 = -math.pi / 2, a1 = 0 },
		{ cx = maxX - r, cz = maxZ - r, a0 = 0,            a1 = math.pi / 2 },
		{ cx = minX + r, cz = maxZ - r, a0 = math.pi / 2,  a1 = math.pi },
		{ cx = minX + r, cz = minZ + r, a0 = math.pi,      a1 = math.pi * 1.5 },
	}
	for _, c in ipairs(corners) do
		for s = 0, arcSteps do
			local a = c.a0 + (c.a1 - c.a0) * (s / arcSteps)
			table.insert(pts, Vector2.new(c.cx + math.cos(a) * r, c.cz + math.sin(a) * r))
		end
	end
	return pts
end

-- Seamless polyline ribbon with round cylinder joints at every vertex (zero notches/gaps!)
local function buildRibbon(
	parent: Instance,
	pts: { Vector2 },
	topY: number,
	width: number,
	thick: number,
	color: Color3,
	mat: Enum.Material,
	transp: number,
	closed: boolean,
	name: string
)
	local count = if closed then #pts else #pts - 1
	local cy = topY - thick * 0.5
	for i = 1, count do
		local a = pts[i]
		local b = pts[(i % #pts) + 1]
		local d = b - a
		local len = d.Magnitude
		if len > 0.05 then
			local mid = (a + b) * 0.5
			local cf = CFrame.lookAt(Vector3.new(mid.X, cy, mid.Y), Vector3.new(b.X, cy, b.Y))
			local p = part(parent, cf, Vector3.new(width, thick, len), color, name, mat, false)
			p.Transparency = transp
		end
		local j = part(parent, CFrame.new(a.X, cy, a.Y) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(thick, width, width), color, name .. "Joint", mat, false)
		j.Shape = Enum.PartType.Cylinder
		j.Transparency = transp
	end
end

local function buildCourtyard(layer: Folder)
	local folder = Instance.new("Folder")
	folder.Name = "Courtyard"
	folder.Parent = layer

	local O = FrostSurface.OUTER -- minX=-89.5, maxX=89.5, minZ=56.0, maxZ=265.0, r=24
	local R = FrostSurface.RINK  -- minX=-72.0, maxX=72.0, minZ=73.5, maxZ=247.5, r=17
	local cZ = FrostSurface.CENTER_Z -- 160.5

	-- Smooth invisible flat walkable floor collider covering the entire courtyard (zero bump skating!)
	local floorCol = part(
		folder,
		CFrame.new(0, Y + 0.04, cZ),
		Vector3.new(182, 0.12, 214),
		COL_SNOW,
		"CourtyardFloorCollider",
		Enum.Material.Ice,
		true
	)
	floorCol.Transparency = 1

	-- 4a. Entrance stone lantern piers + flanking benches + enchanted crystals (connects Hub Plaza cleanly)
	for _, sx in ipairs({ -1, 1 }) do
		local px, pz = sx * 21, 52
		part(folder, CFrame.new(px, Y + 1.9, pz), Vector3.new(3.0, 3.8, 3.0), COL_KERB, "EntrancePier", Enum.Material.SmoothPlastic, true)
		part(folder, CFrame.new(px, Y + 3.95, pz), Vector3.new(3.4, 0.36, 3.4), COL_SNOW_BRIGHT, "EntrancePierSnow", Enum.Material.Snow, false)
		local lp = part(folder, CFrame.new(px, Y + 4.75, pz), Vector3.new(1.25, 1.4, 1.25), COL_AMBER, "EntranceLantern", Enum.Material.Neon, false)
		part(folder, CFrame.new(px, Y + 5.6, pz), Vector3.new(1.7, 0.32, 1.7), COL_WOOD_DARK, "EntranceLanternCap", Enum.Material.Wood, false)
		addWarmLight(lp, 26, 1.25)

		placeModel(folder, "PROP_08_WinterBench", Vector3.new(sx * 36, Y, 54.5), math.pi, 2.7, "EntranceBench")
		placeModel(folder, "SM_Snowdrift", Vector3.new(sx * 46, Y, 53.5), sx * 0.5, 1.5, "EntranceDrift")
		placeModel(folder, "SM_Holly_Bush", Vector3.new(sx * 28, Y, 53.5), 0, 2.0, "EntranceHolly")

		local crys = placeModel(folder, "SM_Ice_Crystal", Vector3.new(sx * 54, Y, 51.5), sx * 0.6, 5.5, "EntranceCrystal")
		if crys then
			local glow = part(folder, CFrame.new(sx * 54, Y + 2.2, 51.5), Vector3.new(1.2, 1.2, 1.2), COL_CYAN_GLOW, "EntranceCrystalGlow", Enum.Material.Neon, false)
			glow.Transparency = 1
			addCyanLight(glow, 18, 0.85)
		end
	end

	-- 4b. Faceted Blue Ice Skating Courtyard (irregular low-poly triangular ice facets!)
	local iceFolder = Instance.new("Folder")
	iceFolder.Name = "FrozenSkatingRink"
	iceFolder.Parent = folder

	-- Curated polished blue-cyan ice palette (crisp crystalline low-poly facet contrast)
	local icePalette = {
		Color3.fromRGB(76, 138, 206),
		Color3.fromRGB(92, 154, 218),
		Color3.fromRGB(108, 170, 228),
		Color3.fromRGB(70, 130, 198),
		Color3.fromRGB(122, 184, 238),
		Color3.fromRGB(84, 146, 212),
	}
	local rng = Random.new(88421)
	local COLS, ROWS = 8, 10
	local padX = -0.5
	local padZ = -0.5
	local grid: { { Vector2 } } = {}
	for r = 0, ROWS do
		grid[r] = {}
		local tz = r / ROWS
		local baseZ = (R.minZ - padZ) + ((R.maxZ + padZ) - (R.minZ - padZ)) * tz
		for c = 0, COLS do
			local tx = c / COLS
			local baseX = (R.minX - padX) + ((R.maxX + padX) - (R.minX - padX)) * tx
			local jx = if c == 0 or c == COLS then 0 else rng:NextNumber(-4.2, 4.2)
			local jz = if r == 0 or r == ROWS then 0 else rng:NextNumber(-4.2, 4.2)
			grid[r][c] = Vector2.new(baseX + jx, baseZ + jz)
		end
	end

	-- Clamp corner vertices strictly inside the rounded-rectangle outline so zero facets poke out
	local function clampToRoundedRink(p: Vector2): Vector2
		local cx = 0
		local cz = cZ
		local hx = (R.maxX - R.minX) * 0.5 - R.radius
		local hz = (R.maxZ - R.minZ) * 0.5 - R.radius
		local dx = math.abs(p.X - cx) - hx
		local dz = math.abs(p.Y - cz) - hz
		if dx > 0 and dz > 0 then
			local dist = math.sqrt(dx * dx + dz * dz)
			local maxR = R.radius - 0.5
			if dist > maxR then
				local s = maxR / dist
				return Vector2.new(
					cx + (if p.X >= cx then 1 else -1) * (hx + dx * s),
					cz + (if p.Y >= cz then 1 else -1) * (hz + dz * s)
				)
			end
		end
		return p
	end

	for r = 0, ROWS do
		for c = 0, COLS do
			grid[r][c] = clampToRoundedRink(grid[r][c])
		end
	end

	-- Rounded-rectangle ice backing + glossy glaze (strictly fits inside the glowing outline!)
	local function buildRoundedSlab(parent: Instance, topY: number, thick: number, color: Color3, mat: Enum.Material, transp: number, refl: number, inset: number, tag: string)
		local w = (R.maxX - R.minX) - inset * 2
		local d = (R.maxZ - R.minZ) - inset * 2
		local cr = math.max(1, R.radius - inset)
		local cy = topY - thick * 0.5
		local function addSlab(cf: CFrame, sz: Vector3, isCyl: boolean?)
			local p = part(parent, cf, sz, color, tag, mat, false)
			if isCyl then p.Shape = Enum.PartType.Cylinder end
			p.Transparency = transp
			p.Reflectance = refl
		end
		addSlab(CFrame.new(0, cy, cZ), Vector3.new(w - cr * 2, thick, d), false)
		addSlab(CFrame.new(0, cy, cZ), Vector3.new(w, thick, d - cr * 2), false)
		for _, sx in ipairs({ -1, 1 }) do
			for _, szSign in ipairs({ -1, 1 }) do
				local px = sx * (w * 0.5 - cr)
				local pz = cZ + szSign * (d * 0.5 - cr)
				addSlab(CFrame.new(px, cy, pz) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(thick, cr * 2, cr * 2), true)
			end
		end
	end

	-- Opaque backing slab tucked strictly beneath the facets (zero transparency overlap -> zero corner circles!)
	buildRoundedSlab(iceFolder, Y + 0.045, 0.12, Color3.fromRGB(88, 148, 214), Enum.Material.SmoothPlastic, 0, 0.20, 0.3, "IceFacetBacking")

	for r = 0, ROWS - 1 do
		for c = 0, COLS - 1 do
			local p00 = grid[r][c]
			local p10 = grid[r][c + 1]
			local p01 = grid[r + 1][c]
			local p11 = grid[r + 1][c + 1]
			local col1 = icePalette[rng:NextInteger(1, #icePalette)]
			local col2 = icePalette[rng:NextInteger(1, #icePalette)]
			local y1 = Y + 0.08 + ((r * 7 + c * 3) % 5) * 0.0012
			local y2 = Y + 0.08 + ((r * 5 + c * 11 + 2) % 5) * 0.0012
			if (r + c) % 2 == 0 then
				buildIceTriangle(iceFolder, p00, p10, p11, y1, 0.24, col1)
				buildIceTriangle(iceFolder, p00, p11, p01, y2, 0.24, col2)
			else
				buildIceTriangle(iceFolder, p00, p10, p01, y1, 0.24, col1)
				buildIceTriangle(iceFolder, p10, p11, p01, y2, 0.24, col2)
			end
		end
	end

	-- Delicate natural ice cracks in the SW, SE, and NE quadrants
	buildIceCrack(iceFolder, Vector2.new(-36, 214),  0.65, 1.35, Y + 0.105)
	buildIceCrack(iceFolder, Vector2.new( 34, 202), -0.85, 1.20, Y + 0.105)
	buildIceCrack(iceFolder, Vector2.new( 40, 114),  0.42, 0.95, Y + 0.105)

	-- 4c. Glowing Central Snowflake Emblem integrated directly into the blue ice
	local flakeR = FrostSurface.SNOWFLAKE_R -- 23.5
	local COL_FLAKE_HALO = Color3.fromRGB(70, 214, 255)
	local COL_FLAKE_CORE = Color3.fromRGB(196, 246, 255)

	local ringPts: { Vector2 } = {}
	for i = 0, 35 do
		local a = (i / 36) * TAU
		table.insert(ringPts, Vector2.new(math.cos(a) * flakeR, cZ + math.sin(a) * flakeR))
	end
	buildRibbon(iceFolder, ringPts, Y + 0.112, 2.6, 0.05, COL_FLAKE_HALO, Enum.Material.Neon, 0.50, true, "SnowflakeRingHalo")
	buildRibbon(iceFolder, ringPts, Y + 0.122, 1.2, 0.05, COL_FLAKE_CORE, Enum.Material.Neon, 0.08, true, "SnowflakeRing")

	local hubGlow = part(iceFolder, CFrame.new(0, Y + 0.115, cZ) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.05, 5.2, 5.2), COL_FLAKE_HALO, "SnowflakeCenterGlow", Enum.Material.Neon, false)
	hubGlow.Shape = Enum.PartType.Cylinder
	hubGlow.Transparency = 0.45
	local hubDot = part(iceFolder, CFrame.new(0, Y + 0.122, cZ) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.05, 3.6, 3.6), COL_FLAKE_CORE, "SnowflakeCenter", Enum.Material.Neon, false)
	hubDot.Shape = Enum.PartType.Cylinder
	hubDot.Transparency = 0.06

	for arm = 0, 5 do
		local ang = arm * (math.pi / 3)
		local cf = CFrame.new(0, Y + 0.115, cZ) * CFrame.Angles(0, ang, 0)
		local armHalo = part(iceFolder, cf * CFrame.new(0, 0, -flakeR * 0.43), Vector3.new(2.8, 0.04, flakeR * 0.86), COL_FLAKE_HALO, "FlakeArmHalo", Enum.Material.Neon, false)
		armHalo.Transparency = 0.52
		local mainArm = part(iceFolder, cf * CFrame.new(0, 0.008, -flakeR * 0.43), Vector3.new(1.35, 0.05, flakeR * 0.86), COL_FLAKE_CORE, "FlakeArm", Enum.Material.Neon, false)
		mainArm.Transparency = 0.08
		for _, dist in ipairs({ flakeR * 0.46, flakeR * 0.72 }) do
			for _, side in ipairs({ -1, 1 }) do
				local bCF = cf * CFrame.new(0, 0, -dist) * CFrame.Angles(0, side * math.rad(48), 0) * CFrame.new(0, 0, -2.9)
				local brHalo = part(iceFolder, bCF, Vector3.new(2.1, 0.04, 5.8), COL_FLAKE_HALO, "FlakeBranchHalo", Enum.Material.Neon, false)
				brHalo.Transparency = 0.52
				local br = part(iceFolder, bCF * CFrame.new(0, 0.008, 0), Vector3.new(0.95, 0.05, 5.8), COL_FLAKE_CORE, "FlakeBranch", Enum.Material.Neon, false)
				br.Transparency = 0.08
			end
		end
	end

	-- 4d. Exact Seamless Glowing Cyan Edge Outline ONLY around the rounded-rectangle ice rink
	-- Uses 16-step smooth corner arcs + flush cylinder vertex joints (zero notches, zero corner steps!)
	local outlineFolder = Instance.new("Folder")
	outlineFolder.Name = "RinkEdgeOutline"
	outlineFolder.Parent = folder

	local COL_TRACK_BEVEL = Color3.fromRGB(132, 174, 224)
	local COL_HALO_CYAN   = Color3.fromRGB(68, 214, 255)
	local COL_MID_CYAN    = Color3.fromRGB(132, 240, 255)
	local COL_CORE_WHITE  = Color3.fromRGB(240, 253, 255)

	local innerRim = roundedRectPoints(R.minX, R.maxX, R.minZ, R.maxZ, R.radius, 16)
	buildRibbon(outlineFolder, innerRim, Y + 0.125, 2.2, 0.12, COL_TRACK_BEVEL, Enum.Material.Ice, 0.06, true, "InnerBevel")
	buildRibbon(outlineFolder, innerRim, Y + 0.138, 3.4, 0.06, COL_HALO_CYAN, Enum.Material.Neon, 0.48, true, "InnerGlowHalo")
	buildRibbon(outlineFolder, innerRim, Y + 0.146, 1.5, 0.05, COL_MID_CYAN, Enum.Material.Neon, 0.20, true, "InnerGlowMid")
	buildRibbon(outlineFolder, innerRim, Y + 0.154, 0.65, 0.04, COL_CORE_WHITE, Enum.Material.Neon, 0.04, true, "InnerGlowCore")
end

---------------------------------------------------------------------------
-- 5. Exterior Framing: Layered Cliffs, Glowing Frozen Waterfall, Tall Pines & Crystals
---------------------------------------------------------------------------
local function buildExterior(layer: Folder)
	local folder = Instance.new("Folder")
	folder.Name = "ExteriorFraming"
	folder.Parent = layer

	local rng = Random.new(918273)

	-- 5a. Centered Monumental Frozen Waterfall directly behind the South exhibition row (X = 0, Z = 315..345)
	-- Framed so it rises prominently above the South plots and is immediately visible from the Hub Plaza!
	do
		local wfZ = 318
		-- Towering icy cliffs flanking the waterfall
		placeModel(folder, "ROCK_15_IcyCliffFormation", Vector3.new(-32, Y - 2, wfZ + 8), 0.25, 68, "WaterfallCliffL")
		placeModel(folder, "ROCK_15_IcyCliffFormation", Vector3.new( 32, Y - 2, wfZ + 8), -0.3, 70, "WaterfallCliffR")
		placeModel(folder, "ROCK_12_CliffLarge",        Vector3.new(-54, Y - 2, wfZ + 14), 0.1, 62, "WaterfallShoulderL")
		placeModel(folder, "ROCK_12_CliffLarge",        Vector3.new( 54, Y - 2, wfZ + 14), -0.15, 64, "WaterfallShoulderR")
		placeModel(folder, "ROCK_12_CliffLarge",        Vector3.new(  0, Y - 2, wfZ + 22), 0, 82, "WaterfallPeak")

		-- Imported HERO_02_FrozenWaterfall centerpiece
		placeModel(folder, "HERO_02_FrozenWaterfall", Vector3.new(0, Y - 1, wfZ + 4), math.pi, 54, "SanctuaryFrozenWaterfall")

		-- Enchanted cyan luminous cascade ribbon + plunge pool glow (concept match!)
		local fallSheet = part(
			folder,
			CFrame.new(0, Y + 25, wfZ - 3.5) * CFrame.Angles(math.rad(-7), 0, 0),
			Vector3.new(16, 48, 2.2),
			COL_CYAN_GLOW,
			"WaterfallGlowSheet",
			Enum.Material.Neon,
			false
		)
		fallSheet.Transparency = 0.42

		local coreRibbon = part(
			folder,
			CFrame.new(0, Y + 24, wfZ - 4.4) * CFrame.Angles(math.rad(-7), 0, 0),
			Vector3.new(7, 46, 1.2),
			Color3.fromRGB(190, 248, 255),
			"WaterfallCoreRibbon",
			Enum.Material.Neon,
			false
		)
		coreRibbon.Transparency = 0.25

		-- Plunge pool at the base of the waterfall (behind the south plots)
		local pool = part(
			folder,
			CFrame.new(0, Y + 0.15, wfZ - 11) * CFrame.Angles(0, 0, math.pi / 2),
			Vector3.new(0.4, 34, 34),
			COL_CYAN_GLOW,
			"WaterfallPlungePool",
			Enum.Material.Neon,
			false
		)
		pool.Shape = Enum.PartType.Cylinder
		pool.Transparency = 0.35
		addCyanLight(pool, 60, 2.2)

		-- Soft rising frost mist at the waterfall base
		local mist = Instance.new("ParticleEmitter")
		mist.Color = ColorSequence.new(Color3.fromRGB(185, 242, 255), Color3.fromRGB(230, 248, 255))
		mist.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 10) })
		mist.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.85), NumberSequenceKeypoint.new(0.4, 0.68), NumberSequenceKeypoint.new(1, 1) })
		mist.Lifetime = NumberRange.new(2.5, 4.2)
		mist.Rate = 10
		mist.Speed = NumberRange.new(2, 5)
		mist.SpreadAngle = Vector2.new(35, 35)
		mist.Parent = pool

		-- Flanking cyan crystal spires beside the waterfall base
		for _, sx in ipairs({ -1, 1 }) do
			placeModel(folder, "SM_Ice_Crystal", Vector3.new(sx * 19, Y, wfZ - 10), sx * 0.4, 11, "WaterfallCrystal")
			placeModel(folder, "SM_Ice_Crystal", Vector3.new(sx * 25, Y, wfZ - 12), sx * 0.9, 7.5, "WaterfallCrystalSm")
		end
	end

	-- 5b. Layered Horseshoe Cliff Rim (West, SW, South, SE, East)
	local cliffAssets = { "ROCK_12_CliffLarge", "ROCK_15_IcyCliffFormation", "ROCK_11_CliffMedium", "ROCK_13_CliffCorner" }
	local function cliff(x: number, z: number, h: number, yaw: number)
		local pick = cliffAssets[rng:NextInteger(1, #cliffAssets)]
		placeModel(folder, pick, Vector3.new(x, Y - 2, z), yaw, h, "HorseshoeCliff")
	end

	-- West outer cliff ridge (x = -148..-168, z = 75..305)
	for z = 82, 302, 34 do
		local xOff = rng:NextNumber(-152, -166)
		local h = rng:NextNumber(34, 58)
		cliff(xOff, z, h, math.pi / 2 + rng:NextNumber(-0.4, 0.4))
		-- Secondary inner snowbank/boulder tier to hide seams
		placeModel(folder, "ROCK_03_LargeSnowy", Vector3.new(-133 + rng:NextNumber(-4, 3), Y - 0.5, z + rng:NextNumber(-10, 10)), rng:NextNumber() * TAU, rng:NextNumber(7, 13), "WestBoulder")
	end

	-- East outer cliff ridge (x = +148..+168, z = 75..305)
	for z = 82, 302, 34 do
		local xOff = rng:NextNumber(152, 166)
		local h = rng:NextNumber(34, 58)
		cliff(xOff, z, h, -math.pi / 2 + rng:NextNumber(-0.4, 0.4))
		placeModel(folder, "ROCK_03_LargeSnowy", Vector3.new(133 + rng:NextNumber(-3, 4), Y - 0.5, z + rng:NextNumber(-10, 10)), rng:NextNumber() * TAU, rng:NextNumber(7, 13), "EastBoulder")
	end

	-- South cliff ridge wings (monumental mountain silhouette hiding distant world-edge blocks!)
	for _, sx in ipairs({ -1, 1 }) do
		for _, ax in ipairs({ 68, 98, 128, 154 }) do
			cliff(sx * ax, rng:NextNumber(320, 338), rng:NextNumber(56, 88), rng:NextNumber(-0.5, 0.5))
		end
		-- Distant towering rear peaks behind the south cliffs
		cliff(sx * 44, 356, 98, sx * 0.2)
		cliff(sx * 105, 358, 92, sx * -0.25)
	end
	cliff(0, 360, 108, 0)

	-- 5c. Tall Multi-Height Full-Crowned Stylized Snowy Conifers framing the entire horseshoe exterior
	-- Strictly uses chunky full-crowned SM_Pine_Snowy models (no spindly trees!) matching the concept.
	local tallPines = { "SM_Pine_Snowy_Large" }
	local medPines  = { "SM_Pine_Snowy_Large", "SM_Pine_Snowy_Medium" }

	local function tree(x: number, z: number, minH: number, maxH: number, isHero: boolean?)
		local list = if isHero then tallPines else medPines
		local pick = list[rng:NextInteger(1, #list)]
		placeModel(folder, pick, Vector3.new(x, Y - 0.3, z), rng:NextNumber() * TAU, rng:NextNumber(minH, maxH), "HorseshoePine")
	end

	-- West & East exterior forest borders
	for _, sx in ipairs({ -1, 1 }) do
		-- North entrance flank hero pines
		tree(sx * 134, 58, 36, 48, true)
		tree(sx * 150, 68, 26, 36, false)
		tree(sx * 124, 48, 22, 30, false)

		for z = 82, 298, 24 do
			-- Foreground rim pine (just behind plot back fences)
			tree(sx * rng:NextNumber(130, 140), z + rng:NextNumber(-5, 5), 24, 38, z % 48 == 0)
			-- Background tall pine on outer cliff ridge
			tree(sx * rng:NextNumber(148, 166), z + rng:NextNumber(-8, 8), 38, 56, true)
		end

		-- SW and SE corner groves
		tree(sx * 124, 312, 36, 50, true)
		tree(sx * 106, 320, 28, 40, false)
	end

	-- South exterior pines framing the waterfall (leaving a wide 64-stud clear window around x = 0!)
	for _, sx in ipairs({ -1, 1 }) do
		for _, ax in ipairs({ 36, 56, 78, 100, 120 }) do
			tree(sx * ax, rng:NextNumber(306, 316), 26, 42, ax == 56 or ax == 100)
			tree(sx * (ax + 8), rng:NextNumber(326, 338), 40, 58, true)
		end
	end

	-- 5d. Enchanted Cyan Crystal Accents nestled around the exterior rim
	local crystalSpots = {
		{ -129, 102, 7.5 }, { -131, 162, 9.0 }, { -129, 224, 7.5 }, { -118, 304, 8.5 },
		{  129, 102, 7.5 }, {  131, 162, 9.0 }, {  129, 224, 7.5 }, {  118, 304, 8.5 },
		{  -58, 305, 8.0 }, {   58, 305, 8.0 },
	}
	for _, cs in ipairs(crystalSpots) do
		placeModel(folder, "SM_Ice_Crystal", Vector3.new(cs[1], Y, cs[2]), rng:NextNumber() * TAU, cs[3], "RimCrystal")
		local cg = part(folder, CFrame.new(cs[1], Y + cs[3] * 0.4, cs[2]), Vector3.new(1, 1, 1), COL_CYAN_GLOW, "CrystalGlow", Enum.Material.Neon, false)
		cg.Transparency = 1
		addCyanLight(cg, 20, 0.95)
	end
end

---------------------------------------------------------------------------
-- Entry point
---------------------------------------------------------------------------
function SanctuaryHorseshoe.build(map: Folder): Folder
	clearLegacySouth(map)

	local village = map:FindFirstChild("Village")
	local parent: Instance = village or map
	local existing = parent:FindFirstChild("SanctuaryHorseshoe")
	if existing then
		existing:Destroy()
	end

	local layer = Instance.new("Folder")
	layer.Name = "SanctuaryHorseshoe"
	layer.Parent = parent

	buildPeninsula(layer)
	buildHorseshoePlots(map, layer)
	buildCourtyard(layer)
	buildExterior(layer)

	return layer
end

return SanctuaryHorseshoe
