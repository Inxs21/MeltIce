--!strict
-- GuidanceTrail
-- Reusable client-side enchanted directional chevron trail.
--
-- Features:
--   - Pooled, zero-allocation neon icy-cyan chevron arrows (with crisp white
--     core highlights) parented under CurrentCamera so they are strictly local,
--     non-collidable, non-queryable, and invisible to other players.
--   - Supports predefined accessible waypoint spines (e.g. Hub -> Meadow),
--     throttled PathfindingService obstacle avoidance, and direct guidance.
--   - Conforms smoothly to terrain/ramp heights and fades softly at both ends.
--   - Reusable public API for tutorials, quests, guardians, events & portals.

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GuidanceTrail = {}

local POOL_SIZE = 24
local SPACING = 3.1           -- studs between chevrons
local START_OFFSET = 3.8      -- studs in front of player (never clips avatar)
local MAX_TRAIL_LENGTH = 68   -- cap visible trail length on long journeys
local FLOW_SPEED = 8.5        -- studs/sec forward chevron animation
local FLOAT_HEIGHT = 1.25     -- height above ground
local REPATH_INTERVAL = 0.65  -- seconds between path recalculations
local REPATH_MOVE = 5.0       -- studs moved before repathing

local CYAN_GLOW = Color3.fromRGB(64, 232, 255)
local WHITE_CORE = Color3.fromRGB(238, 252, 255)
local HIDDEN_CF = CFrame.new(0, -10000, 0)

export type Options = {
	waypoints: { Vector3 }?,
	usePathfinding: boolean?,
	arrivalRadius: number?,
	color: Color3?,
}

type Chevron = {
	left: Part,
	right: Part,
	core: Part,
}

local player = Players.LocalPlayer
local poolFolder: Folder? = nil
local pool: { Chevron } = {}

local active = false
local targetPos: Vector3? = nil
local targetInst: Instance? = nil
local currentOpts: Options = {}
local cachedPath: { Vector3 } = {}
local lastPathTime = 0
local lastPathOrigin = Vector3.zero
local renderConn: RBXScriptConnection? = nil
local phase = 0
local computingPath = false

---------------------------------------------------------------------------
-- Pool creation (built once, reused forever)
---------------------------------------------------------------------------
local function makeWing(name: string, size: Vector3, color: Color3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = size
	p.CFrame = HIDDEN_CF
	p.Transparency = 1
	p.Parent = parent
	return p
end

local function ensurePool()
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	if poolFolder and poolFolder.Parent == cam and #pool == POOL_SIZE then
		return
	end
	if poolFolder then
		poolFolder:Destroy()
	end
	table.clear(pool)

	local folder = Instance.new("Folder")
	folder.Name = "GuidanceTrailPool"
	folder.Parent = cam
	poolFolder = folder

	for i = 1, POOL_SIZE do
		local left = makeWing(`ChL_{i}`, Vector3.new(0.28, 0.12, 1.55), CYAN_GLOW, folder)
		local right = makeWing(`ChR_{i}`, Vector3.new(0.28, 0.12, 1.55), CYAN_GLOW, folder)
		local core = makeWing(`ChC_{i}`, Vector3.new(0.32, 0.15, 0.52), WHITE_CORE, folder)
		table.insert(pool, { left = left, right = right, core = core })
	end
end

local function hideAll()
	for _, ch in ipairs(pool) do
		ch.left.CFrame = HIDDEN_CF
		ch.right.CFrame = HIDDEN_CF
		ch.core.CFrame = HIDDEN_CF
		ch.left.Transparency = 1
		ch.right.Transparency = 1
		ch.core.Transparency = 1
	end
end

local function positionChevron(ch: Chevron, cf: CFrame, alpha: number, tint: Color3)
	-- Alpha 0 = invisible, 1 = full bright; restrain transparency for cozy enchanted look
	local wingT = math.clamp(1 - alpha * 0.78, 0.18, 1)
	local coreT = math.clamp(1 - alpha * 0.88, 0.08, 1)
	-- Left & right wings swept back 42 degrees from the forward tip (-Z is forward in LookAt)
	local tipOffset = CFrame.new(0, 0, -0.45)
	ch.left.Color = tint
	ch.right.Color = tint
	ch.left.CFrame = cf * tipOffset * CFrame.new(-0.46, 0, 0.52) * CFrame.Angles(0, math.rad(-42), 0)
	ch.right.CFrame = cf * tipOffset * CFrame.new(0.46, 0, 0.52) * CFrame.Angles(0, math.rad(42), 0)
	ch.core.CFrame = cf * tipOffset * CFrame.new(0, 0.02, 0.18)
	ch.left.Transparency = wingT
	ch.right.Transparency = wingT
	ch.core.Transparency = coreT
end

---------------------------------------------------------------------------
-- Ground height & routing
---------------------------------------------------------------------------
local function groundY(x: number, yHint: number, z: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}
	if player.Character then
		table.insert(ignore, player.Character)
	end
	if Workspace.CurrentCamera then
		table.insert(ignore, Workspace.CurrentCamera)
	end
	local activeIce = Workspace:FindFirstChild("ActiveIce")
	if activeIce then
		table.insert(ignore, activeIce)
	end
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	local hit = Workspace:Raycast(Vector3.new(x, yHint + 16, z), Vector3.new(0, -40, 0), params)
	return if hit then hit.Position.Y else (yHint - 3)
end

local function resolveTargetPosition(): Vector3?
	if targetInst then
		if not targetInst.Parent then
			return targetPos
		end
		if targetInst:IsA("Model") then
			if targetInst.PrimaryPart then
				return targetInst.PrimaryPart.Position
			end
			return targetInst:GetPivot().Position
		elseif targetInst:IsA("BasePart") then
			return targetInst.Position
		end
	end
	return targetPos
end

-- Build a clean polyline from `origin` to `dest` using waypoint spine or PathfindingService.
local function recomputePath(origin: Vector3, dest: Vector3)
	if computingPath then
		return
	end

	-- 1. If a curated waypoint spine is provided, pick the nearest forward waypoint
	--    so the trail smoothly follows roads/ramps around the fountain & buildings.
	if currentOpts.waypoints and #currentOpts.waypoints > 0 then
		local pts = currentOpts.waypoints
		local bestIdx = 1
		local bestDist = math.huge
		for i, wp in ipairs(pts) do
			local d = Vector3.new(wp.X - origin.X, 0, wp.Z - origin.Z).Magnitude
			if d < bestDist then
				bestDist = d
				bestIdx = i
			end
		end
		-- Advance past the closest waypoint if it is behind our direction toward the next one
		if bestIdx < #pts then
			local cur = pts[bestIdx]
			local nxt = pts[bestIdx + 1]
			local seg = Vector3.new(nxt.X - cur.X, 0, nxt.Z - cur.Z)
			local toPlayer = Vector3.new(origin.X - cur.X, 0, origin.Z - cur.Z)
			if seg.Magnitude > 0.1 and toPlayer:Dot(seg) > 0 then
				bestIdx += 1
			end
		end
		local route: { Vector3 } = { origin }
		local distToDest = Vector3.new(dest.X - origin.X, 0, dest.Z - origin.Z).Magnitude
		if distToDest > 28 then
			for i = bestIdx, #pts do
				local wp = pts[i]
				-- Stop adding spine points once we are past or close to destination
				if Vector3.new(wp.X - dest.X, 0, wp.Z - dest.Z).Magnitude < 12 then
					break
				end
				table.insert(route, wp)
			end
		end
		table.insert(route, dest)
		cachedPath = route
		return
	end

	-- 2. Local obstacle avoidance via PathfindingService (throttled & async)
	if currentOpts.usePathfinding and (dest - origin).Magnitude > 14 then
		computingPath = true
		task.spawn(function()
			local path = PathfindingService:CreatePath({
				AgentRadius = 2.2,
				AgentHeight = 5.0,
				AgentCanJump = false,
				WaypointSpacing = 6,
			})
			local ok = pcall(function()
				path:ComputeAsync(origin, dest)
			end)
			if ok and path.Status == Enum.PathStatus.Success then
				local wps = path:GetWaypoints()
				local route: { Vector3 } = { origin }
				for i = 2, #wps do
					table.insert(route, wps[i].Position)
				end
				table.insert(route, dest)
				cachedPath = route
			else
				cachedPath = { origin, dest }
			end
			computingPath = false
		end)
		if #cachedPath < 2 then
			cachedPath = { origin, dest }
		end
		return
	end

	-- 3. Direct line
	cachedPath = { origin, dest }
end

---------------------------------------------------------------------------
-- Per-frame visual update (zero allocations, pooled instances only)
---------------------------------------------------------------------------
local function step(dt: number)
	if not active then
		return
	end
	ensurePool()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local dest = resolveTargetPosition()
	if not root or not dest then
		hideAll()
		return
	end

	local origin = root.Position
	local flatDist = Vector3.new(dest.X - origin.X, 0, dest.Z - origin.Z).Magnitude
	local arrival = currentOpts.arrivalRadius or 6
	if flatDist <= arrival then
		hideAll()
		return
	end

	local now = os.clock()
	if #cachedPath < 2 or (now - lastPathTime) >= REPATH_INTERVAL or (origin - lastPathOrigin).Magnitude >= REPATH_MOVE then
		lastPathTime = now
		lastPathOrigin = origin
		recomputePath(origin, dest)
	end

	-- Always anchor segment 1 to the live player position so the trail tracks smoothly
	local route = cachedPath
	if #route < 2 then
		hideAll()
		return
	end
	route[1] = origin

	phase = (phase + dt * FLOW_SPEED) % SPACING
	local tint = currentOpts.color or CYAN_GLOW

	-- Walk along the polyline, placing pooled chevrons at evenly spaced intervals
	local segIdx = 1
	local segOffset = 0
	local walked = 0
	local nextSample = START_OFFSET + phase
	local placed = 0

	while segIdx < #route and placed < POOL_SIZE and nextSample <= MAX_TRAIL_LENGTH do
		local a = route[segIdx]
		local b = route[segIdx + 1]
		local diff = b - a
		local segLen = diff.Magnitude
		if segLen < 0.05 then
			segIdx += 1
			continue
		end
		local remainingInSeg = segLen - segOffset
		local needed = nextSample - walked
		if needed <= remainingInSeg then
			segOffset += needed
			walked = nextSample
			local pos = a + diff * (segOffset / segLen)
			local dir = Vector3.new(diff.X, 0, diff.Z)
			if dir.Magnitude < 0.01 then
				dir = Vector3.new(0, 0, -1)
			else
				dir = dir.Unit
			end
			-- Stop before colliding with the destination object itself
			local distToEnd = Vector3.new(dest.X - pos.X, 0, dest.Z - pos.Z).Magnitude
			if distToEnd < 2.2 then
				break
			end

			local gy = groundY(pos.X, pos.Y, pos.Z)
			local worldPos = Vector3.new(pos.X, gy + FLOAT_HEIGHT, pos.Z)
			-- Gentle fade-in near player, fade-out near max length, plus travelling glow wave
			local fadeIn = math.clamp((walked - START_OFFSET) / 4.5, 0.25, 1)
			local fadeOut = math.clamp((MAX_TRAIL_LENGTH - walked) / 14, 0.15, 1)
			local wave = 0.72 + 0.28 * math.sin((walked * 0.45) - (now * 6.0))
			local alpha = fadeIn * fadeOut * wave

			placed += 1
			local cf = CFrame.lookAt(worldPos, worldPos + dir)
			positionChevron(pool[placed], cf, alpha, tint)
			nextSample += SPACING
		else
			walked += remainingInSeg
			segIdx += 1
			segOffset = 0
		end
	end

	-- Hide unused chevrons in the pool
	for i = placed + 1, POOL_SIZE do
		local ch = pool[i]
		ch.left.CFrame = HIDDEN_CF
		ch.right.CFrame = HIDDEN_CF
		ch.core.CFrame = HIDDEN_CF
		ch.left.Transparency = 1
		ch.right.Transparency = 1
		ch.core.Transparency = 1
	end
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------
function GuidanceTrail.setTarget(target: Vector3 | Instance, opts: Options?)
	ensurePool()
	if typeof(target) == "Vector3" then
		targetPos = target
		targetInst = nil
	elseif typeof(target) == "Instance" then
		targetInst = target
		targetPos = nil
	else
		return
	end
	currentOpts = opts or {}
	cachedPath = {}
	lastPathTime = 0
	active = true
	if not renderConn then
		renderConn = RunService.RenderStepped:Connect(step)
	end
end

function GuidanceTrail.clear()
	active = false
	targetPos = nil
	targetInst = nil
	cachedPath = {}
	hideAll()
	if renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end
end

function GuidanceTrail.isActive(): boolean
	return active
end

return GuidanceTrail
