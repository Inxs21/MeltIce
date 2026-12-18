--!strict
-- MeltController
-- Picks what the player is aiming at, tells the server when they start and
-- stop, and draws the beam and steam.
--
-- It sends no damage and no progress. The ice's own attributes are the truth;
-- this file only reads them to draw a bar. That is the whole reason an
-- exploiter editing this script gains nothing but a prettier beam.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Palette = require(Shared.Config.Palette)
local ToolConfig = require(Shared.Config.ToolConfig)
local IceConfig = require(Shared.Config.IceConfig)

local UIController = require(script.Parent.UIController)

local player = Players.LocalPlayer

local MeltController = {}

local activeIce: Folder
local remotes: Folder
local meltStart: RemoteEvent
local meltStop: RemoteEvent

local holding = false
local target: Model? = nil
local sentTarget: Model? = nil
local lastSend = 0
local highlight: Highlight
local beam: Part
local steam: ParticleEmitter
local droplets: ParticleEmitter

local RESEND_INTERVAL = 0.25

local function equippedTool(): ToolConfig.Tool?
	local view = UIController.profile()
	if not view then
		return nil
	end
	return ToolConfig.get(view.equippedTool)
end

local function characterRoot(): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function iceModelFrom(instance: Instance?): Model?
	local node = instance
	while node and node ~= activeIce do
		if node:IsA("Model") and node.Parent == activeIce then
			return node
		end
		node = node.Parent
	end
	return nil
end

-- Can the player actually see this block? The server asks the same question
-- before it applies any heat, so the two must agree: if the client picked
-- targets the server will refuse, the beam would point at ice that never melts.
local function hasSight(model: Model, root: BasePart): boolean
	local core = model.PrimaryPart
	if not core then
		return false
	end
	if (core.Position - root.Position).Magnitude <= 5 then
		return true
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	params.IgnoreWater = true

	for _, lift in ipairs({ 0, 1.6, -1.2 }) do
		local from = root.Position + Vector3.new(0, lift, 0)
		local hit = Workspace:Raycast(from, core.Position - from, params)
		if hit and hit.Instance:IsDescendantOf(model) then
			return true
		end
	end
	return false
end

local function isMeltable(model: Model?, root: BasePart, range: number): boolean
	if not model or model:GetAttribute("Alive") ~= true then
		return false
	end
	local core = model.PrimaryPart
	if not core then
		return false
	end
	if (core.Position - root.Position).Magnitude > range then
		return false
	end
	return hasSight(model, root)
end

-- Pointer devices aim; touch auto-targets, because a thumb cannot aim and move.
local function pickTarget(): Model?
	local root = characterRoot()
	local tool = equippedTool()
	local camera = Workspace.CurrentCamera
	if not root or not tool or not camera then
		return nil
	end

	local reach = tool.range + IceConfig.RANGE_SLACK

	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		-- Nearest live block that is roughly in front of the camera.
		local best: Model? = nil
		local bestScore = math.huge
		local look = camera.CFrame.LookVector
		for _, model in ipairs(activeIce:GetChildren()) do
			if model:IsA("Model") and isMeltable(model, root, reach) then
				local core = model.PrimaryPart :: BasePart
				local offset = core.Position - root.Position
				local facing = look:Dot(offset.Unit)
				if facing > 0.35 then
					local score = offset.Magnitude * (2 - facing)
					if score < bestScore then
						bestScore = score
						best = model
					end
				end
			end
		end
		return best
	end

	-- Aim with the pointer on mouse and keyboard; with the crosshair on a pad.
	local origin, direction
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		origin = camera.CFrame.Position
		direction = camera.CFrame.LookVector
	else
		local mouse = UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
		origin = ray.Origin
		direction = ray.Direction
	end

	-- Everything is a candidate, and only a hit on ice counts. Including just
	-- the ice folder would let the pointer reach a block standing behind a
	-- tree, which the server would then refuse to melt.
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	params.IgnoreWater = true

	-- The ray starts at the CAMERA but the range is measured from the
	-- CHARACTER, so its length has to cover the gap between them first.
	--
	-- This is why melting failed while zoomed out: at full zoom the camera
	-- sits about thirty studs behind the player, so a fixed length of
	-- reach + 24 was spent crossing that gap and the ray stopped short of a
	-- block the player was standing next to. Nothing was wrong with the
	-- range check or the line of sight; the pointer simply never found the
	-- block to begin with.
	local camGap = (camera.CFrame.Position - root.Position).Magnitude
	local hit = Workspace:Raycast(origin, direction * (camGap + reach + 24), params)
	if not hit then
		return nil
	end

	local model = iceModelFrom(hit.Instance)
	if isMeltable(model, root, reach) then
		return model
	end
	return nil
end

local function muzzlePosition(): Vector3?
	local character = player.Character
	if not character then
		return nil
	end
	local tool = character:FindFirstChildOfClass("Tool")
	if tool then
		local nozzle = tool:FindFirstChild("Nozzle")
		if nozzle and nozzle:IsA("BasePart") then
			return nozzle.Position + nozzle.CFrame.LookVector * 0.4
		end
	end
	local root = characterRoot()
	return if root then root.Position + Vector3.new(0, 1, 0) else nil
end

local function buildEffects()
	highlight = Instance.new("Highlight")
	highlight.Name = "MeltTarget"
	highlight.FillTransparency = 0.85
	highlight.OutlineColor = Palette.shade("Heat", 1)
	highlight.FillColor = Palette.shade("Heat", 2)
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = false
	-- Under the camera, not Workspace (v117). Measured in playtest: a Highlight
	-- in Workspace stalled one frame for ~120 ms the first time it turned on
	-- (the "first hover lag"); under the camera it showed no stall across 36
	-- hovers. It is also warmed up once at load (see warmHighlight).
	highlight.Parent = Workspace.CurrentCamera
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		if Workspace.CurrentCamera then
			highlight.Parent = Workspace.CurrentCamera
		end
	end)

	-- The beam is one stretched neon box: no textures, no gradients.
	beam = Instance.new("Part")
	beam.Name = "HeatBeam"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.Material = Enum.Material.Neon
	beam.Color = Palette.shade("Heat", 1)
	beam.Transparency = 0.25
	beam.Size = Vector3.new(0.3, 0.3, 1)
	beam.Parent = Workspace
	beam.Transparency = 1

	local impact = Instance.new("Attachment")
	impact.Name = "Impact"
	impact.Position = Vector3.new(0, 0, -0.5)
	impact.Parent = beam

	steam = Instance.new("ParticleEmitter")
	steam.Name = "Steam"
	steam.Rate = 0
	steam.Lifetime = NumberRange.new(0.5, 1.1)
	steam.Speed = NumberRange.new(5, 11)
	steam.SpreadAngle = Vector2.new(35, 35)
	steam.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(1, 3.4),
	})
	steam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	steam.Color = ColorSequence.new(Palette.shade("Snow", 0))
	steam.LightEmission = 0.4
	steam.Parent = impact

	droplets = Instance.new("ParticleEmitter")
	droplets.Name = "Droplets"
	droplets.Rate = 0
	droplets.Lifetime = NumberRange.new(0.4, 0.8)
	droplets.Speed = NumberRange.new(4, 9)
	droplets.SpreadAngle = Vector2.new(50, 50)
	droplets.Acceleration = Vector3.new(0, -42, 0)
	droplets.Size = NumberSequence.new(0.3)
	droplets.Transparency = NumberSequence.new(0.1)
	droplets.Color = ColorSequence.new(Palette.shade("Ice", 1))
	droplets.Parent = impact
end

local function setBeam(from: Vector3?, to: Vector3?)
	if not from or not to then
		beam.Transparency = 1
		steam.Rate = 0
		droplets.Rate = 0
		return
	end
	local span = to - from
	local length = span.Magnitude
	if length < 0.1 then
		beam.Transparency = 1
		return
	end
	beam.Size = Vector3.new(0.34, 0.34, length)
	beam.CFrame = CFrame.lookAt(from + span * 0.5, to)
	beam.Transparency = 0.25
	steam.Rate = 26
	droplets.Rate = 18
end

local function sendStart(model: Model)
	local now = os.clock()
	if sentTarget == model and now - lastSend < RESEND_INTERVAL then
		return
	end
	lastSend = now
	sentTarget = model
	meltStart:FireServer(model)
end

local function sendStop()
	if sentTarget == nil then
		return
	end
	sentTarget = nil
	meltStop:FireServer()
end

local function update()
	target = pickTarget()

	highlight.Adornee = target
	highlight.Enabled = target ~= nil
	UIController.setTarget(target)

	if target then
		local maxHealth = target:GetAttribute("MaxHealth")
		local current = target:GetAttribute("CurrentHealth")
		if type(maxHealth) == "number" and type(current) == "number" and maxHealth > 0 then
			UIController.setProgress(current / maxHealth)
		end
	end

	-- Heat only comes out of a melter in hand: the server checks this too.
	local character = player.Character
	local inHand = character ~= nil and character:FindFirstChildOfClass("Tool") ~= nil
	UIController.setToolReady(inHand)

	if holding and target and inHand then
		sendStart(target)
		local core = target.PrimaryPart
		setBeam(muzzlePosition(), if core then core.Position else nil)
	else
		if holding and (not target or not inHand) then
			-- Keep the hold, but tell the server to stop burning nothing.
			sendStop()
		end
		setBeam(nil, nil)
	end
end

function MeltController.start()
	activeIce = Workspace:WaitForChild("ActiveIce") :: Folder
	remotes = ReplicatedStorage:WaitForChild("Remotes") :: Folder
	meltStart = remotes:WaitForChild("MeltStart") :: RemoteEvent
	meltStop = remotes:WaitForChild("MeltStop") :: RemoteEvent

	buildEffects()

	-- Turn the outline on once, out of sight, while the game is still
	-- loading in, so any one-off setup cost is paid before the first hover.
	task.spawn(function()
		local dummy = Instance.new("Part")
		dummy.Name = "HighlightWarmup"
		dummy.Anchored = true
		dummy.CanCollide = false
		dummy.CanQuery = false
		dummy.CanTouch = false
		dummy.Size = Vector3.new(0.2, 0.2, 0.2)
		dummy.CFrame = CFrame.new(0, -500, 0)
		dummy.Parent = Workspace.CurrentCamera
		local warm = highlight:Clone()
		warm.Adornee = dummy
		warm.Enabled = true
		warm.Parent = Workspace.CurrentCamera
		for _ = 1, 3 do
			RunService.RenderStepped:Wait()
		end
		warm:Destroy()
		dummy:Destroy()
	end)

	local action = ReplicatedStorage:WaitForChild("Inputs")
		:WaitForChild("PlayContext")
		:WaitForChild("Melt") :: InputAction

	action.Pressed:Connect(function()
		holding = true
		local character = player.Character
		if target and character and character:FindFirstChildOfClass("Tool") then
			sendStart(target)
		end
	end)

	action.Released:Connect(function()
		holding = false
		sendStop()
		setBeam(nil, nil)
	end)

	RunService.RenderStepped:Connect(function()
		local ok, err = pcall(update)
		if not ok then
			warn(`[MeltController] {err}`)
		end
	end)

	-- Dropping the character mid-melt must not leave a claim hanging.
	player.CharacterRemoving:Connect(function()
		holding = false
		sendStop()
		setBeam(nil, nil)
	end)
end

return MeltController
