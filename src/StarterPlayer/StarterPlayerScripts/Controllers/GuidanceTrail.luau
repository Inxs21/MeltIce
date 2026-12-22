--!strict
-- GuidanceTrail
-- Reusable client-side linear enchanted directional chevron trail.
--
-- Features:
--   - Strictly linear, direct line of pooled icy-cyan neon chevrons (with
--     frost-white core tips) extending from near the player straight to the
--     target object (e.g. attached directly to the ice block or sanctuary slot).
--   - Zero per-frame allocations (24 pre-allocated chevrons under CurrentCamera),
--     non-collidable, non-queryable, invisible to other players.
--   - Smoothly interpolates height between player and target so it never looks
--     disconnected when the player walks off-road.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GuidanceTrail = {}

local POOL_SIZE = 24
local SPACING = 3.0           -- studs between chevrons
local START_OFFSET = 3.8      -- studs in front of player (never clips avatar)
local MAX_TRAIL_LENGTH = 70   -- cap visible span on long distances
local FLOW_SPEED = 9.0        -- studs/sec forward chevron wave

local CYAN_GLOW = Color3.fromRGB(72, 236, 255)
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
local renderConn: RBXScriptConnection? = nil
local phase = 0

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
		local left = makeWing(`ChL_{i}`, Vector3.new(0.26, 0.12, 1.5), CYAN_GLOW, folder)
		local right = makeWing(`ChR_{i}`, Vector3.new(0.26, 0.12, 1.5), CYAN_GLOW, folder)
		local core = makeWing(`ChC_{i}`, Vector3.new(0.3, 0.15, 0.5), WHITE_CORE, folder)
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
	local wingT = math.clamp(1 - alpha * 0.78, 0.18, 1)
	local coreT = math.clamp(1 - alpha * 0.9, 0.08, 1)
	local tipOffset = CFrame.new(0, 0, -0.45)
	ch.left.Color = tint
	ch.right.Color = tint
	ch.left.CFrame = cf * tipOffset * CFrame.new(-0.44, 0, 0.5) * CFrame.Angles(0, math.rad(-42), 0)
	ch.right.CFrame = cf * tipOffset * CFrame.new(0.44, 0, 0.5) * CFrame.Angles(0, math.rad(42), 0)
	ch.core.CFrame = cf * tipOffset * CFrame.new(0, 0.02, 0.18)
	ch.left.Transparency = wingT
	ch.right.Transparency = wingT
	ch.core.Transparency = coreT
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

---------------------------------------------------------------------------
-- Per-frame linear update (strictly straight from player to target)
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

	local origin = root.Position - Vector3.new(0, 1.4, 0) -- waist/knee height, clear of avatar
	local toDest = dest - origin
	local totalDist = toDest.Magnitude
	local arrival = currentOpts.arrivalRadius or 6
	if totalDist <= arrival then
		hideAll()
		return
	end

	local dir3D = toDest / totalDist
	local maxSpan = math.min(totalDist - 2.2, MAX_TRAIL_LENGTH)
	if maxSpan <= START_OFFSET then
		hideAll()
		return
	end

	local now = os.clock()
	phase = (phase + dt * FLOW_SPEED) % SPACING
	local tint = currentOpts.color or CYAN_GLOW

	local placed = 0
	local d = START_OFFSET + phase
	while d <= maxSpan and placed < POOL_SIZE do
		local worldPos = origin + dir3D * d
		local fadeIn = math.clamp((d - START_OFFSET) / 4.0, 0.25, 1)
		local fadeOut = math.clamp((maxSpan - d) / 10.0, 0.2, 1)
		local wave = 0.72 + 0.28 * math.sin((d * 0.45) - (now * 6.5))
		local alpha = fadeIn * fadeOut * wave

		placed += 1
		local cf = CFrame.lookAt(worldPos, dest)
		positionChevron(pool[placed], cf, alpha, tint)
		d += SPACING
	end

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
	active = true
	if not renderConn then
		renderConn = RunService.RenderStepped:Connect(step)
	end
end

function GuidanceTrail.clear()
	active = false
	targetPos = nil
	targetInst = nil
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
