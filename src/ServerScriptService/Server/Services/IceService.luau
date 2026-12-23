--!strict
-- IceService
-- Spawns ice, melts it, hands out the animal inside, and respawns the point.
--
-- The client sends only "I am aiming at this model" and "I stopped". All heat
-- is applied by a server tick that re-validates range, sight, ownership and
-- tool on every single tick, so holding a stale permission buys nothing.
--
-- Ice state lives in attributes on the model, which replicate on their own:
-- no per-frame remotes, and the client health bar is just a property read.

local Debris = game:GetService("Debris")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local IceConfig = require(Shared.Config.IceConfig)
local ZoneConfig = require(Shared.Config.ZoneConfig)
local Palette = require(Shared.Config.Palette)
local EconomyConfig = require(Shared.Config.EconomyConfig)
local Weighted = require(Shared.Util.Weighted)
local EggBuilder = require(Shared.Util.EggBuilder)
local Types = require(Shared.Types)

local PlayerDataService = require(script.Parent.PlayerDataService)
local EquipmentService = require(script.Parent.EquipmentService)
local InventoryService = require(script.Parent.InventoryService)
local AnimalService = require(script.Parent.AnimalService)
local RemoteManager = require(script.Parent.Parent.RemoteManager)

local IceService = {}

local shatteredCallbacks: { (Player, Types.AnimalRecord, Model) -> () } = {}
function IceService.onShattered(fn: (Player, Types.AnimalRecord, Model) -> ())
	table.insert(shatteredCallbacks, fn)
end

local rng = Random.new(os.clock() * 1e6 % 2 ^ 31)

type MeltState = {
	target: Model,
	lastTick: number,
	lastRequest: number,
	requests: number,
	windowStart: number,
}

type PieceGeo = {
	part: BasePart,
	baseSize: Vector3,
	localOffset: Vector3, -- offset from bottom ground anchor (corePos.X, bottomY, corePos.Z)
	localRot: CFrame,
	baseTrans: number,
	isCrack: boolean,
}

type IceGeo = {
	coreBaseSize: Vector3,
	coreRot: CFrame,
	anchorPos: Vector3, -- (corePos.X, bottomY, corePos.Z)
	pieces: { PieceGeo },
}

local melting: { [Player]: MeltState } = {}
local iceGeo: { [Model]: IceGeo } = {}
local spawnPoints: { [string]: { BasePart } } = {}
local activeFolder: Folder

-- Rate limit: a legitimate client fires MeltStart on a press, not per frame.
local MAX_REQUESTS_PER_WINDOW = 12
local REQUEST_WINDOW = 2

---------------------------------------------------------------------------
-- Building a block
---------------------------------------------------------------------------

local function buildIceModel(iceType: IceConfig.IceType, zoneId: string, at: Vector3): Model
	local model = Instance.new("Model")
	model.Name = "Ice"

	-- A touch of per-block size variation, so a field does not look stamped.
	local variance = rng:NextNumber(0.92, 1.1)
	local size = iceType.size * variance

	local core = Instance.new("Part")
	core.Name = "Core"
	core.Size = size
	core.CFrame = CFrame.new(at + Vector3.new(0, size.Y / 2, 0)) * CFrame.Angles(0, rng:NextNumber() * math.pi, 0)
	core.Anchored = true
	core.CanCollide = true
	core.CanQuery = true
	core.CanTouch = false
	core.Material = Palette.material(iceType.family)
	core.Color = Palette.shade(iceType.family, 0)
	core.Transparency = 0.15
	core.Reflectance = 0.08
	core.TopSurface = Enum.SurfaceType.Smooth
	core.BottomSurface = Enum.SurfaceType.Smooth
	core.Parent = model
	model.PrimaryPart = core

	-- Decoration. Every piece is named Shard* so applyStage fades it out with
	-- the melt rather than leaving it hanging in the air.
	local shardIndex = 0
	local function shard(localCf: CFrame, shardSize: Vector3, shade: number): Part
		shardIndex += 1
		local piece = Instance.new("Part")
		piece.Name = `Shard{shardIndex}`
		piece.Size = shardSize
		piece.CFrame = core.CFrame * localCf
		piece.Anchored = true
		piece.CanCollide = false
		piece.CanQuery = false
		piece.CanTouch = false
		piece.Material = core.Material
		piece.Color = Palette.shade(iceType.family, shade)
		piece.Transparency = 0.1
		piece.Reflectance = core.Reflectance
		piece.Parent = model
		return piece
	end

	-- One silhouette per tier, so the tier is legible at a distance from
	-- shape alone.
	local shape = iceType.shape

	if shape == "pebble" then
		-- A lone rounded lump: the humblest thing in the field.
		core.Shape = Enum.PartType.Block
		shard(CFrame.new(0, size.Y * 0.42, 0) * CFrame.Angles(0, math.pi / 4, 0),
			Vector3.new(size.X * 0.62, size.Y * 0.3, size.Z * 0.62), 1)

	elseif shape == "chipped" then
		-- A squat block with its corners knocked off and a tilted cap.
		for i = 1, 4 do
			local a = (i / 4) * math.pi * 2 + math.pi / 4
			shard(CFrame.new(math.cos(a) * size.X * 0.42, -size.Y * 0.18, math.sin(a) * size.Z * 0.42)
				* CFrame.Angles(0, -a, math.rad(38)),
				Vector3.new(size.X * 0.34, size.Y * 0.34, size.Z * 0.34), -1)
		end
		shard(CFrame.new(0, size.Y * 0.46, 0) * CFrame.Angles(math.rad(9), math.pi / 5, 0),
			Vector3.new(size.X * 0.84, size.Y * 0.22, size.Z * 0.84), 1)

	elseif shape == "boulder" then
		-- A broad plinth with a heavy slanted cap: wide and low, unmistakably
		-- bigger than the two tiers below it.
		shard(CFrame.new(0, -size.Y * 0.44, 0),
			Vector3.new(size.X * 1.18, size.Y * 0.2, size.Z * 1.18), -2)
		shard(CFrame.new(0, size.Y * 0.4, 0) * CFrame.Angles(math.rad(13), math.pi / 7, math.rad(7)),
			Vector3.new(size.X * 1.02, size.Y * 0.34, size.Z * 0.92), 1)
		for i = 1, 3 do
			local a = (i / 3) * math.pi * 2
			shard(CFrame.new(math.cos(a) * size.X * 0.5, 0, math.sin(a) * size.Z * 0.5)
				* CFrame.Angles(0, -a, math.rad(18)),
				Vector3.new(size.X * 0.26, size.Y * 0.7, size.Z * 0.26), 0)
		end

	elseif shape == "cluster" then
		-- A ring of tall spikes around a column: reads as grown, not dropped.
		for i = 1, 7 do
			local a = (i / 7) * math.pi * 2
			local lean = rng:NextNumber(0.16, 0.34)
			local tall = size.Y * rng:NextNumber(0.75, 1.25)
			shard(CFrame.new(math.cos(a) * size.X * 0.44, tall * 0.25, math.sin(a) * size.Z * 0.44)
				* CFrame.Angles(math.sin(a) * lean, -a, -math.cos(a) * lean),
				Vector3.new(size.X * 0.2, tall, size.Z * 0.2), if i % 2 == 0 then 1 else 2)
		end
		shard(CFrame.new(0, size.Y * 0.58, 0) * CFrame.Angles(0, math.pi / 4, 0),
			Vector3.new(size.X * 0.42, size.Y * 0.9, size.Z * 0.42), 2)

	elseif shape == "spire" then
		-- A faceted tower: two crossed blocks make an eight-sided column, with
		-- a tapering crown and veins of a lighter step running up it.
		shard(CFrame.Angles(0, math.pi / 4, 0), size * Vector3.new(0.78, 1.02, 0.78), -1)
		for step = 1, 3 do
			local t = step / 4
			shard(CFrame.new(0, size.Y * (0.5 + t * 0.5), 0) * CFrame.Angles(0, t * 1.1, 0),
				Vector3.new(size.X * (1 - t * 0.78), size.Y * 0.34, size.Z * (1 - t * 0.78)), step)
		end
		for i = 1, 4 do
			local a = (i / 4) * math.pi * 2
			local vein = shard(CFrame.new(math.cos(a) * size.X * 0.5, 0, math.sin(a) * size.Z * 0.5)
				* CFrame.Angles(0, -a, 0),
				Vector3.new(0.3, size.Y * 0.92, 0.3), 3)
			vein.Material = Enum.Material.Neon
			vein.Transparency = 0.25
		end
	end

	if iceType.emissive then
		local glow = Instance.new("PointLight")
		glow.Range = size.X * 2.6
		glow.Brightness = 1.8
		glow.Color = Palette.shade(iceType.family, 2)
		glow.Parent = core
	end

	-- Cracks: thin strokes, hidden until the melt reaches each stage.
	local cracks = Instance.new("Folder")
	cracks.Name = "Cracks"
	cracks.Parent = model
	for i = 1, 6 do
		local crack = Instance.new("Part")
		crack.Name = `Crack{i}`
		crack.Size = Vector3.new(size.X * rng:NextNumber(0.5, 0.95), 0.18, 0.18)
		crack.CFrame = core.CFrame
			* CFrame.Angles(rng:NextNumber() * 3, rng:NextNumber() * 3, rng:NextNumber() * 3)
			* CFrame.new(0, 0, size.Z * 0.5)
		crack.Anchored = true
		crack.CanCollide = false
		crack.CanQuery = false
		crack.CanTouch = false
		crack.Material = Enum.Material.SmoothPlastic
		crack.Color = Palette.shade(iceType.family, -3)
		crack.Transparency = 1
		crack.Parent = cracks
	end

	model:SetAttribute("Uid", HttpService:GenerateGUID(false))
	model:SetAttribute("IceType", iceType.id)
	model:SetAttribute("ZoneId", zoneId)
	model:SetAttribute("MaxHealth", iceType.health)
	model:SetAttribute("CurrentHealth", iceType.health)
	model:SetAttribute("ClaimedBy", 0)
	model:SetAttribute("Alive", true)
	model:SetAttribute("BaseSize", size)
	-- Shrinking must keep the block standing on the ground, not floating, so
	-- the bottom is remembered and the centre is recomputed from it.
	local bottomY = core.Position.Y - size.Y / 2
	model:SetAttribute("BottomY", bottomY)

	-- Record unified geometry for Core, all Shard* parts, and all Crack* parts
	-- so the entire ice formation shrinks smoothly together into the ground.
	local anchorPos = Vector3.new(core.Position.X, bottomY, core.Position.Z)
	local pieces: { PieceGeo } = {}
	for _, child in ipairs(model:GetChildren()) do
		if child:IsA("BasePart") and child.Name:match("^Shard") then
			table.insert(pieces, {
				part = child,
				baseSize = child.Size,
				localOffset = child.Position - anchorPos,
				localRot = child.CFrame.Rotation,
				baseTrans = child.Transparency,
				isCrack = false,
			})
		end
	end
	for _, crack in ipairs(cracks:GetChildren()) do
		if crack:IsA("BasePart") then
			table.insert(pieces, {
				part = crack,
				baseSize = crack.Size,
				localOffset = crack.Position - anchorPos,
				localRot = crack.CFrame.Rotation,
				baseTrans = 0.1,
				isCrack = true,
			})
		end
	end
	iceGeo[model] = {
		coreBaseSize = size,
		coreRot = core.CFrame.Rotation,
		anchorPos = anchorPos,
		pieces = pieces,
	}
	model.Destroying:Connect(function()
		iceGeo[model] = nil
	end)

	return model
end

-- The animal is rolled when the block spawns, not when it breaks, so the
-- glow the player sees at 55% is honestly the rarity they will get.
--
-- What sits inside the ice is an egg, not the animal: every block holds the
-- same plain egg, visible through the ice from the start. The animal itself
-- is only ever seen hatching, on the client, after the break.
--
-- The egg is fully opaque on purpose: Glass does not draw transparent parts
-- behind it, so a "ghostly" egg simply vanished inside Crystal and Ice blocks.
local EGG_GHOST = 0

local function fillWithAnimal(model: Model, zoneId: string, iceTypeId: string)
	local record = AnimalService.roll(zoneId, iceTypeId)
	if not record then
		return
	end

	model:SetAttribute("RecordJson", HttpService:JSONEncode(record))

	local core = model.PrimaryPart :: BasePart
	local height = math.min(core.Size.Y * 0.62, core.Size.X * 0.62 * 1.3)
	local captive = EggBuilder.build(height, core.CFrame * CFrame.Angles(0, rng:NextNumber() * math.pi * 2, 0))
	captive.Name = "Captive"
	for _, part in ipairs(captive:GetDescendants()) do
		if part:IsA("BasePart") and not (part.Parent and part.Parent.Name == "Cracks") then
			part.Transparency = EGG_GHOST
		end
	end
	captive.Parent = model
end

---------------------------------------------------------------------------
-- Spawning and respawning
---------------------------------------------------------------------------

local function freePoints(zoneId: string): { BasePart }
	local free: { BasePart } = {}
	for _, point in ipairs(spawnPoints[zoneId] or {}) do
		if point:GetAttribute("Occupied") ~= true then
			table.insert(free, point)
		end
	end
	return free
end

local function spawnOne(zoneId: string): Model?
	local zone = ZoneConfig.get(zoneId)
	if not zone then
		return nil
	end

	local candidates = freePoints(zoneId)
	if #candidates == 0 then
		return nil
	end
	local point = candidates[rng:NextInteger(1, #candidates)]

	local iceTypeId = Weighted.pick(zone.iceWeights, rng)
	local iceType = iceTypeId and IceConfig.get(iceTypeId)
	if not iceType then
		return nil
	end

	local model = buildIceModel(iceType, zoneId, point.Position - Vector3.new(0, 0.5, 0))
	model:SetAttribute("SpawnPoint", point:GetFullName())
	fillWithAnimal(model, zoneId, iceType.id)

	point:SetAttribute("Occupied", true)
	model.Parent = activeFolder

	-- Remember the point so the respawn timer can free it again.
	local link = Instance.new("ObjectValue")
	link.Name = "Point"
	link.Value = point
	link.Parent = model

	return model
end

local function countLive(zoneId: string): number
	local n = 0
	for _, model in ipairs(activeFolder:GetChildren()) do
		if model:GetAttribute("ZoneId") == zoneId and model:GetAttribute("Alive") == true then
			n += 1
		end
	end
	return n
end

---------------------------------------------------------------------------
-- Breaking
---------------------------------------------------------------------------

local function shatter(model: Model, breaker: Player?)
	-- Idempotent: a second call can never pay a second reward.
	if model:GetAttribute("Alive") ~= true then
		return
	end
	model:SetAttribute("Alive", false)

	local core = model.PrimaryPart
	local iceTypeId = model:GetAttribute("IceType") :: string
	local zoneId = model:GetAttribute("ZoneId") :: string
	local iceType = IceConfig.get(iceTypeId)
	local at = if core then core.Position else Vector3.zero

	-- Debris: a handful of unanchored boxes that clean themselves up.
	if core and iceType then
		for i = 1, IceConfig.SHATTER_PIECES do
			local shard = Instance.new("Part")
			shard.Name = "Shard"
			shard.Size = core.Size * rng:NextNumber(0.12, 0.26)
			shard.CFrame = core.CFrame * CFrame.new(
				rng:NextNumber(-1, 1) * core.Size.X * 0.3,
				rng:NextNumber(-1, 1) * core.Size.Y * 0.3,
				rng:NextNumber(-1, 1) * core.Size.Z * 0.3
			)
			shard.Material = Palette.material(iceType.family)
			shard.Color = Palette.shade(iceType.family, (i % 3) - 1)
			shard.Transparency = 0.2
			shard.CanCollide = false
			shard.CanQuery = false
			shard.Anchored = false
			shard.Parent = Workspace
			shard.AssemblyLinearVelocity = Vector3.new(
				rng:NextNumber(-18, 18), rng:NextNumber(10, 26), rng:NextNumber(-18, 18))
			Debris:AddItem(shard, 2.5)
		end
	end

	-- Reward. One record, one owner, delivered once.
	local json = model:GetAttribute("RecordJson")
	if breaker and breaker.Parent and type(json) == "string" then
		local ok, record = pcall(HttpService.JSONDecode, HttpService, json)
		if ok and type(record) == "table" then
			model:SetAttribute("RecordJson", nil)
			local typed = record :: Types.AnimalRecord
			local added, discovery = InventoryService.add(breaker, typed)
			if added then
				local profile = PlayerDataService.get(breaker)
				if profile then
					profile.stats.iceMelted += 1
				end
				RemoteManager.event("AnimalRevealed"):FireClient(breaker, typed, iceTypeId, at, discovery)
				-- Shared moment: the whole server hears about a rare find. Sent
				-- from here, after the animal is safely in the bag, using the
				-- real record, so no client can announce a find it never made.
				if typed.rarity == "Epic" or typed.rarity == "Legendary" or typed.rarity == "Mythical" then
					RemoteManager.event("RareHatch"):FireAllClients(breaker.UserId, breaker.DisplayName,
						typed.species, typed.rarity, typed.mutation, typed.oneIn, at)
				end
				for _, fn in ipairs(shatteredCallbacks) do
					task.spawn(fn, breaker, typed, model)
				end
			end
		end
	end

	-- Free the point and schedule its next block.
	local link = model:FindFirstChild("Point") :: ObjectValue?
	local point = link and link.Value :: BasePart?
	model:Destroy()

	if point and iceType then
		local delay = rng:NextNumber(iceType.respawnMin, iceType.respawnMax)
		task.delay(delay, function()
			if point.Parent then
				point:SetAttribute("Occupied", false)
			end
		end)
	end

	local _ = zoneId
end

---------------------------------------------------------------------------
-- Melting
---------------------------------------------------------------------------

local function rootOf(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Everything that must be true for one tick of heat to land. Re-run every tick.
local function validate(player: Player, model: Model): (boolean, string?)
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return false, "bad target"
	end
	if model.Parent ~= activeFolder or model:GetAttribute("Alive") ~= true then
		return false, "gone"
	end

	local profile = PlayerDataService.get(player)
	if not profile then
		return false, "no profile"
	end

	local zoneId = model:GetAttribute("ZoneId") :: string
	if not profile.unlockedZones[zoneId] then
		return false, "zone locked"
	end

	local tool = EquipmentService.equippedTool(player)
	if not tool then
		return false, "no tool"
	end
	local inHand = player.Character and player.Character:FindFirstChildOfClass("Tool")
	if not inHand or inHand:GetAttribute("ToolId") ~= tool.id then
		return false, "not holding"
	end

	local root = rootOf(player)
	local core = model.PrimaryPart
	if not root or not core then
		return false, "no character"
	end

	local offset = core.Position - root.Position
	local distance = offset.Magnitude
	if distance > tool.range + IceConfig.RANGE_SLACK then
		return false, "out of range"
	end

	-- Line of sight.
	--
	-- The earlier version excluded all ice and asked whether the ray hit
	-- anything. That let heat pass straight through trees: a ray from the
	-- torso to a block's centre runs at about head height, under a pine's
	-- foliage and past its thin trunk, so it hit nothing and counted as clear.
	--
	-- Asking instead that the ice be the FIRST thing the ray meets is the
	-- honest test, and it is checked from three heights so the beam cannot
	-- thread a gap that the player cannot see through.
	if distance > 5 then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { player.Character :: Instance }
		params.IgnoreWater = true

		local clear = false
		for _, lift in ipairs({ 0, 1.6, -1.2 }) do
			local from = root.Position + Vector3.new(0, lift, 0)
			local hit = Workspace:Raycast(from, core.Position - from, params)
			if hit and hit.Instance:IsDescendantOf(model) then
				clear = true
				break
			end
		end
		if not clear then
			return false, "blocked"
		end
	end

	-- A full bag stops the melt rather than the reward.
	--
	-- InventoryService.add already refuses past the cap, but by the time it
	-- is called the block has shattered and the record is the only copy of
	-- that animal: refusing there loses it. Refusing here costs the player
	-- nothing but a message.
	if InventoryService.isFull(player) then
		return false, "bag full"
	end

	-- The Deep Hollow satchel. Once it is full the ice will not open for you,
	-- which is what forces the trip home.
	local zone = ZoneConfig.get(zoneId)
	if zone and zone.deep then
		if InventoryService.satchelCount(player) >= EconomyConfig.Expedition.satchelSize then
			return false, "satchel full"
		end
	end

	local reservedFor = model:GetAttribute("ReservedFor")
	if type(reservedFor) == "number" and reservedFor ~= 0 and reservedFor ~= player.UserId then
		return false, "reserved for a new player"
	end

	local claimedBy = model:GetAttribute("ClaimedBy")
	if type(claimedBy) == "number" and claimedBy ~= 0 and claimedBy ~= player.UserId then
		-- Someone else is on it, unless their claim has gone stale.
		local claimedAt = model:GetAttribute("ClaimedAt")
		local stale = type(claimedAt) ~= "number" or (os.clock() - claimedAt) > IceConfig.CLAIM_TIMEOUT
		if not stale then
			return false, "someone else is melting this"
		end
	end

	return true, nil
end

-- Repaint and smoothly shrink the entire ice deposit (Core, Shards, Cracks)
-- together into its ground anchor as it melts. Because every part shrinks in
-- lockstep, both the interaction hitbox and Highlight outline stay tight to
-- the visible ice at every stage.
local function applyStage(model: Model, fraction: number)
	local core = model.PrimaryPart
	if not core then
		return
	end

	fraction = math.clamp(fraction, 0, 1)
	local shrink = 1 - 0.68 * (fraction ^ 0.9) -- 1.00 -> 0.32 smoothly

	local geo = iceGeo[model]
	local bottomY = model:GetAttribute("BottomY")
	if geo then
		local coreNewSize = geo.coreBaseSize * shrink
		local anchor = geo.anchorPos
		core.Size = coreNewSize
		core.CFrame = CFrame.new(anchor.X, anchor.Y + coreNewSize.Y * 0.5, anchor.Z) * geo.coreRot

		for _, info in ipairs(geo.pieces) do
			if info.part.Parent then
				info.part.Size = info.baseSize * shrink
				info.part.CFrame = CFrame.new(anchor + info.localOffset * shrink) * info.localRot
				if not info.isCrack then
					-- Preserve gradual transparency while keeping shards visually attached
					info.part.Transparency = math.min(0.92, info.baseTrans + fraction * 0.72)
				end
			end
		end
	else
		local baseSize = model:GetAttribute("BaseSize")
		if typeof(baseSize) == "Vector3" and type(bottomY) == "number" then
			local newSize = baseSize * shrink
			local rotation = core.CFrame.Rotation
			core.Size = newSize
			core.CFrame = CFrame.new(core.Position.X, bottomY + newSize.Y * 0.5, core.Position.Z) * rotation
		end
		for _, child in ipairs(model:GetChildren()) do
			if child:IsA("BasePart") and child.Name:match("^Shard") then
				child.Transparency = math.min(0.92, 0.1 + fraction * 0.72)
			end
		end
	end
	core.Transparency = 0.15 + fraction * 0.55

	local cracks = model:FindFirstChild("Cracks")
	if cracks then
		local children = cracks:GetChildren()
		local shown = 0
		if fraction >= IceConfig.Stages.deepCrack then
			shown = #children
		elseif fraction >= IceConfig.Stages.firstCrack then
			shown = math.ceil(#children * 0.5)
		end
		for i, crack in ipairs(children) do
			if crack:IsA("BasePart") then
				crack.Transparency = if i <= shown then 0.12 else 1
			end
		end
	end

	local captive = model:FindFirstChild("Captive")
	if captive then
		-- The egg stays grounded and becomes increasingly clear as the ice shrinks around it.
		local start = IceConfig.Stages.silhouette
		local reveal = math.clamp(fraction / math.max(start, 0.01), 0, 1)
		if captive:IsA("Model") then
			local egg = captive :: Model
			local pivot = egg:GetPivot()
			local _, eggSize = egg:GetBoundingBox()
			local floor = if type(bottomY) == "number" then bottomY else (core.Position.Y - core.Size.Y * 0.5)
			local y = floor + eggSize.Y * 0.5
			egg:PivotTo(CFrame.new(pivot.Position.X, y, pivot.Position.Z) * pivot.Rotation)
		end
		for _, part in ipairs(captive:GetDescendants()) do
			if part:IsA("BasePart") and not (part.Parent and part.Parent.Name == "Cracks") then
				part.Transparency = EGG_GHOST * (1 - reveal)
			end
		end
	end
end

local function stopMelting(player: Player, reason: string?)
	local state = melting[player]
	if not state then
		return
	end
	melting[player] = nil

	local model = state.target
	if model.Parent and model:GetAttribute("ClaimedBy") == player.UserId then
		model:SetAttribute("ClaimedBy", 0)
		model:SetAttribute("ClaimedAt", nil)
	end
	if reason then
		RemoteManager.event("MeltFeedback"):FireClient(player, false, reason)
	end
end

local function startMelting(player: Player, model: any)
	local now = os.clock()
	local state = melting[player]

	-- Rate limit on requests, not on heat: heat is already paced by the tick.
	local previous = state or { requests = 0, windowStart = now }
	if now - previous.windowStart > REQUEST_WINDOW then
		previous.windowStart = now
		previous.requests = 0
	end
	previous.requests += 1
	if previous.requests > MAX_REQUESTS_PER_WINDOW then
		return
	end

	local ok, reason = validate(player, model)
	if not ok then
		RemoteManager.event("MeltFeedback"):FireClient(player, false, reason)
		return
	end

	if state and state.target ~= model then
		stopMelting(player, nil)
	end

	model:SetAttribute("ClaimedBy", player.UserId)
	model:SetAttribute("ClaimedAt", os.clock())

	melting[player] = {
		target = model,
		lastTick = now,
		lastRequest = now,
		requests = previous.requests,
		windowStart = previous.windowStart,
	}
	RemoteManager.event("MeltFeedback"):FireClient(player, true, nil)
end

local function tick()
	local now = os.clock()
	for player, state in pairs(melting) do
		if not player.Parent then
			melting[player] = nil
			continue
		end

		local ok, reason = validate(player, state.target)
		if not ok then
			stopMelting(player, reason)
			continue
		end

		local tool = EquipmentService.equippedTool(player)
		if not tool then
			stopMelting(player, "no tool")
			continue
		end

		local model = state.target
		local elapsed = math.min(now - state.lastTick, 0.5) -- a lag spike cannot pay out
		state.lastTick = now
		model:SetAttribute("ClaimedAt", now)

		local maxHealth = model:GetAttribute("MaxHealth") :: number
		local current = model:GetAttribute("CurrentHealth") :: number
		local damage = tool.meltPerSecond * elapsed
		local remaining = math.max(0, current - damage)
		model:SetAttribute("CurrentHealth", remaining)

		applyStage(model, 1 - remaining / maxHealth)

		if remaining <= 0 then
			melting[player] = nil
			shatter(model, player)
		end
	end
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

local function collectSpawnPoints()
	local root = Workspace:WaitForChild("Map"):WaitForChild("IceSpawnPoints")
	for _, zoneId in ipairs(ZoneConfig.Order) do
		local folder = root:FindFirstChild(zoneId)
		local points: { BasePart } = {}
		if folder then
			for _, child in ipairs(folder:GetChildren()) do
				if child:IsA("BasePart") then
					child:SetAttribute("Occupied", false)
					table.insert(points, child)
				end
			end
		end
		spawnPoints[zoneId] = points
	end
end

function IceService.start()
	activeFolder = Workspace:FindFirstChild("ActiveIce") :: Folder
	if not activeFolder then
		activeFolder = Instance.new("Folder")
		activeFolder.Name = "ActiveIce"
		activeFolder.Parent = Workspace
	end

	collectSpawnPoints()

	RemoteManager.event("MeltStart").OnServerEvent:Connect(startMelting)
	RemoteManager.event("MeltStop").OnServerEvent:Connect(function(player)
		stopMelting(player, nil)
	end)

	Players.PlayerRemoving:Connect(function(player)
		stopMelting(player, nil)
	end)

	-- Heat ticks on a fixed clock, independent of anyone's frame rate.
	task.spawn(function()
		local interval = 1 / IceConfig.TICK_RATE
		while true do
			task.wait(interval)
			local ok, err = pcall(tick)
			if not ok then
				warn(`[IceService] tick error: {err}`)
			end
		end
	end)

	-- Keep every zone topped up.
	task.spawn(function()
		while true do
			for _, zoneId in ipairs(ZoneConfig.Order) do
				local zone = ZoneConfig.get(zoneId)
				if zone then
					local deficit = zone.concurrentIce - countLive(zoneId)
					for _ = 1, math.min(deficit, 4) do
						spawnOne(zoneId)
					end
				end
			end
			task.wait(1.5)
		end
	end)

	local _ = RunService
end

-- Spawn a per-player reserved beginner ice block (used by TutorialService).
-- Reuses the exact same melting, cracking, egg-reveal, and shatter pipeline.
function IceService.spawnReserved(player: Player, at: Vector3, record: Types.AnimalRecord, health: number): Model?
	if not activeFolder then
		return nil
	end
	local iceType = IceConfig.get(record.iceType) or IceConfig.get("Small")
	if not iceType then
		return nil
	end
	local model = buildIceModel(iceType, record.zone, at)
	model:SetAttribute("MaxHealth", health)
	model:SetAttribute("CurrentHealth", health)
	model:SetAttribute("ReservedFor", player.UserId)
	model:SetAttribute("TutorialIce", true)
	model:SetAttribute("RecordJson", HttpService:JSONEncode(record))

	local core = model.PrimaryPart :: BasePart
	local height = math.min(core.Size.Y * 0.62, core.Size.X * 0.62 * 1.3)
	local captive = EggBuilder.build(height, core.CFrame * CFrame.Angles(0, rng:NextNumber() * math.pi * 2, 0))
	captive.Name = "Captive"
	for _, part in ipairs(captive:GetDescendants()) do
		if part:IsA("BasePart") and not (part.Parent and part.Parent.Name == "Cracks") then
			part.Transparency = EGG_GHOST
		end
	end
	captive.Parent = model

	-- Soft icy-cyan glow so the reserved beginner block reads warmly in Snowy Meadow
	local glow = Instance.new("PointLight")
	glow.Name = "TutorialGlow"
	glow.Color = Color3.fromRGB(110, 232, 255)
	glow.Range = 16
	glow.Brightness = 1.4
	glow.Shadows = false
	glow.Parent = core

	model.Parent = activeFolder
	return model
end

-- Exposed for tests and for the event system in Phase 6.
IceService.spawnOne = spawnOne
IceService.shatter = shatter

return IceService
