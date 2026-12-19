--!strict
-- SanctuaryLife
-- Makes the animals in every Sanctuary yard look alive and happy: they hop
-- about, stop to look around, get the zoomies, do little spin-jumps and sit
-- down for a rest.
--
-- All of it is local and cosmetic. The server only places the models (see
-- SanctuaryService); each client animates whatever is near its camera at
-- frame rate, so it is smooth and costs nothing on the network. Two players
-- will see the same pets in different spots, which is fine for scenery.
--
-- Also: your own expand pad pulses; other players' pads are hidden from you,
-- since only the owner can use one.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Juice = require(script.Parent.Juice)

local player = Players.LocalPlayer

local SanctuaryLife = {}

-- Plots further than this from the camera are left frozen.
local ACTIVE_RANGE = 150
-- Sparkles only close up, where they can be seen.
local SPARKLE_RANGE = 70

type State = "idle" | "hop" | "zoom" | "jump" | "sit"

type Pet = {
	model: Model,
	plot: Model,
	yard: BasePart,
	groundY: number,
	height: number,
	pos: Vector3,      -- flat position (y unused)
	yaw: number,
	state: State,
	untilT: number,
	startT: number,
	target: Vector3,
	speed: number,
	phase: number,
	lookBase: number,
	zoomCentre: Vector3,
	zoomAngle: number,
	zoomRadius: number,
	zoomDir: number,
	lean: number,      -- smoothed pitch
	roll: number,      -- smoothed roll
	sparkled: boolean,
}

local pets: { [Model]: Pet } = {}
local rng = Random.new()

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- A random point inside the yard, kept clear of the fence by the pet's size.
local function yardPoint(pet: Pet): Vector3
	local yard = pet.yard
	local margin = 1 + pet.height * 0.6
	local hx = math.max(0.5, yard.Size.X / 2 - margin)
	local hz = math.max(0.5, yard.Size.Z / 2 - margin)
	local localPoint = Vector3.new(rng:NextNumber(-hx, hx), 0, rng:NextNumber(-hz, hz))
	return flat(yard.CFrame:PointToWorldSpace(localPoint))
end

local function insideYard(pet: Pet, p: Vector3): Vector3
	local yard = pet.yard
	local margin = 1 + pet.height * 0.6
	local l = yard.CFrame:PointToObjectSpace(Vector3.new(p.X, yard.Position.Y, p.Z))
	local hx = math.max(0.5, yard.Size.X / 2 - margin)
	local hz = math.max(0.5, yard.Size.Z / 2 - margin)
	local clamped = Vector3.new(math.clamp(l.X, -hx, hx), 0, math.clamp(l.Z, -hz, hz))
	return flat(yard.CFrame:PointToWorldSpace(clamped))
end

local function angleTo(from: number, to: number, rate: number): number
	local diff = (to - from + math.pi) % (2 * math.pi) - math.pi
	return from + diff * math.min(1, rate)
end

-- What to do next. Mostly pottering about; now and then something joyful.
local function choose(pet: Pet, now: number)
	local roll = rng:NextNumber()
	pet.startT = now
	pet.sparkled = false
	if pet.state == "hop" and roll < 0.18 then
		pet.state = "jump"
		pet.untilT = now + 0.75
	elseif roll < 0.12 then
		pet.state = "zoom"
		pet.untilT = now + rng:NextNumber(2.5, 4.5)
		pet.zoomRadius = math.clamp(pet.height * 1.4, 1.5, 3.5)
		pet.zoomCentre = insideYard(pet, pet.pos + Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)) * pet.zoomRadius)
		pet.zoomAngle = math.atan2(pet.pos.X - pet.zoomCentre.X, pet.pos.Z - pet.zoomCentre.Z)
		pet.zoomDir = if rng:NextNumber() < 0.5 then 1 else -1
	elseif roll < 0.22 then
		pet.state = "sit"
		pet.untilT = now + rng:NextNumber(3, 6)
	elseif roll < 0.55 then
		pet.state = "idle"
		pet.untilT = now + rng:NextNumber(1, 3)
		pet.lookBase = pet.yaw
	else
		pet.state = "hop"
		pet.target = yardPoint(pet)
		-- Small pets scamper; big ones amble. Studs per second.
		pet.speed = rng:NextNumber(2.2, 3.4) * math.clamp(pet.height / 2.2, 0.8, 1.4)
		pet.untilT = now + 12
	end
end

local function adopt(model: Model, plot: Model)
	if pets[model] then
		return
	end
	local yard = plot:FindFirstChild("Yard") :: BasePart?
	if not yard or not model.PrimaryPart then
		return
	end
	local pivot = model:GetPivot()
	local attr = model:GetAttribute("PetHeight")
	local height = if type(attr) == "number" then attr else model:GetExtentsSize().Y
	local look = pivot.LookVector
	local pet: Pet = {
		model = model,
		plot = plot,
		yard = yard,
		groundY = pivot.Position.Y,
		height = height,
		pos = flat(pivot.Position),
		yaw = math.atan2(-look.X, -look.Z),
		state = "idle",
		untilT = os.clock() + rng:NextNumber(0, 2),
		startT = os.clock(),
		target = flat(pivot.Position),
		speed = 2.5,
		phase = rng:NextNumber() * math.pi * 2,
		lookBase = 0,
		zoomCentre = flat(pivot.Position),
		zoomAngle = 0,
		zoomRadius = 2,
		zoomDir = 1,
		lean = 0,
		roll = 0,
		sparkled = false,
	}
	pet.lookBase = pet.yaw
	pets[model] = pet
end

local function step(pet: Pet, now: number, dt: number, near: boolean)
	if now >= pet.untilT then
		choose(pet, now)
	end

	local h = pet.height
	local t = now - pet.startT
	local lift = 0
	local wantLean, wantRoll = 0, 0
	local spin = 0

	if pet.state == "hop" then
		local to = pet.target - pet.pos
		local dist = to.Magnitude
		if dist < 0.25 then
			choose(pet, now)
		else
			local dir = to / dist
			pet.pos += dir * math.min(dist, pet.speed * dt)
			pet.yaw = angleTo(pet.yaw, math.atan2(dir.X, dir.Z), dt * 8)
			-- Bouncy gait: one hop per stride, height and rate by size.
			local rate = 9 / math.sqrt(math.max(h, 0.8))
			local s = math.abs(math.sin(now * rate + pet.phase))
			lift = s * h * 0.16
			wantLean = math.rad(8)
			wantRoll = math.sin(now * rate + pet.phase) * math.rad(6)
		end
	elseif pet.state == "zoom" then
		-- Zoomies: tight fast laps, leaning into the turn.
		local angular = (pet.speed * 2.6 + 4) / pet.zoomRadius
		pet.zoomAngle += angular * dt * pet.zoomDir
		local want = insideYard(pet, pet.zoomCentre + Vector3.new(math.sin(pet.zoomAngle), 0, math.cos(pet.zoomAngle)) * pet.zoomRadius)
		local move = want - pet.pos
		if move.Magnitude > 1e-3 then
			pet.yaw = angleTo(pet.yaw, math.atan2(move.X, move.Z), dt * 14)
		end
		pet.pos = want
		local rate = 15 / math.sqrt(math.max(h, 0.8))
		lift = math.abs(math.sin(now * rate + pet.phase)) * h * 0.12
		wantLean = math.rad(14)
		wantRoll = math.rad(16) * -pet.zoomDir
	elseif pet.state == "jump" then
		-- A happy spin-jump with a burst of sparkles at the top.
		local p = math.clamp(t / 0.75, 0, 1)
		lift = math.sin(p * math.pi) * h * 0.75
		spin = p * math.pi * 2
		wantLean = math.rad(-10) * math.sin(p * math.pi)
		if near and not pet.sparkled and p > 0.45 then
			pet.sparkled = true
			Juice.burst(Vector3.new(pet.pos.X, pet.groundY + h * 1.1, pet.pos.Z), Color3.fromRGB(255, 190, 220), {
				count = 8, size = 0.35, speed = NumberRange.new(3, 6), gravity = 4, lifetime = NumberRange.new(0.4, 0.8),
			})
		end
	elseif pet.state == "sit" then
		-- Settle down, lean back, breathe slowly.
		lift = -h * 0.08 + math.sin(now * 2 + pet.phase) * h * 0.015
		wantLean = math.rad(-12)
	else -- idle
		-- Breathe, and look around now and then.
		lift = math.abs(math.sin(now * 3 + pet.phase)) * h * 0.02
		local look = math.sin((now + pet.phase) * 1.3) * math.rad(25)
		pet.yaw = angleTo(pet.yaw, pet.lookBase + look, dt * 3)
		-- An occasional excited wiggle.
		if math.sin((now + pet.phase * 3) * 0.9) > 0.97 then
			wantRoll = math.sin(now * 30) * math.rad(10)
		end
	end

	pet.lean += (wantLean - pet.lean) * math.min(1, dt * 8)
	pet.roll += (wantRoll - pet.roll) * math.min(1, dt * 10)

	pet.model:PivotTo(
		CFrame.new(pet.pos.X, pet.groundY + lift, pet.pos.Z)
			-- Models face +Z, and turning +Z by yaw points it along the travel
			-- direction (yaw = atan2(dir.X, dir.Z)).
			* CFrame.Angles(0, pet.yaw + spin, 0)
			-- A positive pitch dips the +Z nose: a forward lean.
			* CFrame.Angles(pet.lean, 0, pet.roll)
	)
end

-- Find every pet on every plot. Run on a slow timer: Display folders are
-- rebuilt whenever a plot changes, and models stream in and out.
local function scan(plots: Instance)
	for model, pet in pairs(pets) do
		if not model.Parent or not model:IsDescendantOf(pet.plot) then
			pets[model] = nil
		end
	end
	for _, plot in ipairs(plots:GetChildren()) do
		if plot:IsA("Model") then
			local display = plot:FindFirstChild("Display")
			if display then
				for _, model in ipairs(display:GetChildren()) do
					if model:IsA("Model") then
						adopt(model, plot)
					end
				end
			end

			-- Expand pads: only the owner sees and uses theirs.
			local pad = plot:FindFirstChild("ExpandPad")
			if pad then
				local mine = plot:GetAttribute("OwnerUserId") == player.UserId
				for _, d in ipairs(pad:GetDescendants()) do
					if d:IsA("BasePart") then
						d.LocalTransparencyModifier = if mine then 0 else 1
					elseif d:IsA("SurfaceGui") or d:IsA("BillboardGui") then
						d.Enabled = mine
					elseif d:IsA("ProximityPrompt") and not mine then
						d.Enabled = false
					end
				end
			end
		end
	end
end

function SanctuaryLife.start()
	task.spawn(function()
		local map = Workspace:WaitForChild("Map")
		local plots = map:WaitForChild("SanctuaryPlots")
		while true do
			local ok, err = pcall(scan, plots)
			if not ok then
				warn(`[SanctuaryLife] scan: {err}`)
			end
			task.wait(1)
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		local now = os.clock()
		dt = math.min(dt, 0.1)
		local pulse = 0.5 + 0.5 * math.sin(now * 3)
		local seenPlots: { [Model]: boolean } = {}
		for model, pet in pairs(pets) do
			local near = seenPlots[pet.plot]
			if near == nil then
				near = (pet.yard.Position - eye).Magnitude < ACTIVE_RANGE
				seenPlots[pet.plot] = near
			end
			if near and model.Parent then
				local ok = pcall(step, pet, now, dt, (pet.yard.Position - eye).Magnitude < SPARKLE_RANGE)
				if not ok then
					pets[model] = nil
				end
			end
		end
		-- Your own pad breathes so it reads as something to step up to.
		local plots = Workspace:FindFirstChild("Map") and Workspace.Map:FindFirstChild("SanctuaryPlots")
		if plots then
			for _, plot in ipairs(plots:GetChildren()) do
				if plot:GetAttribute("OwnerUserId") == player.UserId then
					local pad = plot:FindFirstChild("ExpandPad")
					if pad then
						for _, name in ipairs({ "Glow", "Glow2" }) do
							local g = pad:FindFirstChild(name) :: BasePart?
							if g then
								g.Transparency = 0.05 + pulse * 0.45
							end
						end
					end
					break
				end
			end
		end
	end)
end

return SanctuaryLife
