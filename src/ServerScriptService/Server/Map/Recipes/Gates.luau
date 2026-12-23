--!strict
-- Recipes.Gates
-- A translucent wall across each bridge mouth that says where the bridge goes,
-- whether it is locked, and what opens it.
--
-- The wall is built once and shared, but whether it blocks you is decided on
-- YOUR client: GateController flips CanCollide locally from your own unlocked
-- zones. The server still refuses melting in a zone you have not bought, so a
-- client that disables its own wall walks into a field it cannot use.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Build = require(Shared.Util.Build)
local GridConfig = require(Shared.Config.GridConfig)
local ZoneConfig = require(Shared.Config.ZoneConfig)
local GuardianConfig = require(Shared.Config.GuardianConfig)
local Palette = require(Shared.Config.Palette)
local Format = require(Shared.Util.Format)

local Gates = {}

local GROUND = GridConfig.GROUND_Y

local function buildGate(parent: Instance, zone: ZoneConfig.Zone)
	local bridge = GridConfig.gateRoute(zone.id)
	if not bridge then
		return
	end

	-- Level, whatever the slope of the path beyond: the barrier stands on the
	-- flat floor at the path's start (a bridge's gate stands a little way out).
	local span = Vector3.new(bridge.to.X - bridge.from.X, 0, bridge.to.Z - bridge.from.Z)
	local direction = span.Unit
	local at = bridge.from + direction * bridge.offset
	local facing = CFrame.lookAt(at, at + direction)

	local model = Instance.new("Model")
	model.Name = `Gate_{zone.id}`
	model:SetAttribute("ZoneId", zone.id)

	local width = bridge.width + 6
	-- The guardian gates on the mountain tower over the player.
	local height = if bridge.offset == 0 then 46 else 26

	-- The barrier itself. Starts non-colliding; the client turns it solid.
	local wall = Build.box({
		parent = model, family = "Snow",
		size = Vector3.new(width, height, 1.5),
		cf = facing * CFrame.new(0, height / 2, 0),
		name = "Barrier",
		transparency = 0.62,
	})
	wall.Material = Enum.Material.SmoothPlastic
	wall.CanCollide = false
	wall.CanQuery = false
	wall.CastShadow = false
	wall:SetAttribute("ZoneId", zone.id)

	-- Posts either side, so the gate reads as built rather than as a glitch.
	for _, side in ipairs({ -1, 1 }) do
		Build.box({
			parent = model, family = "WoodDark",
			size = Vector3.new(2.4, height + 3, 2.4),
			cf = facing * CFrame.new(side * width / 2, (height + 3) / 2, 0),
			name = "GatePost",
		})
	end
	Build.box({
		parent = model, family = "WoodDark",
		size = Vector3.new(width + 4, 2.4, 2.4),
		cf = facing * CFrame.new(0, height + 2, 0),
		name = "GateLintel",
	})

	local guardian = if zone.guardianId then GuardianConfig.get(zone.guardianId) else nil

	-- The sign, on both faces, so it reads coming and going.
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local gui = Instance.new("SurfaceGui")
		gui.Name = `Panel_{face.Name}`
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 26
		gui.LightInfluence = 0
		gui.Parent = wall

		local holder = Instance.new("Frame")
		holder.Name = "Holder"
		holder.Size = UDim2.fromScale(1, 1)
		holder.BackgroundTransparency = 1
		holder.Parent = gui

		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.AnchorPoint = Vector2.new(0.5, 0)
		title.Position = UDim2.fromScale(0.5, 0.2)
		title.Size = UDim2.fromScale(0.9, 0.24)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.FredokaOne
		title.Text = zone.name
		title.TextScaled = true
		title.TextColor3 = Palette.shade("Void", 0)
		title.TextStrokeTransparency = 0.6
		title.Parent = holder

		local status = Instance.new("TextLabel")
		status.Name = "Status"
		status.AnchorPoint = Vector2.new(0.5, 0)
		status.Position = UDim2.fromScale(0.5, 0.46)
		status.Size = UDim2.fromScale(0.9, 0.17)
		status.BackgroundTransparency = 1
		status.Font = Enum.Font.FredokaOne
		status.Text = if guardian
			then `SEALED BY {guardian.name}`
			elseif zone.unlockPrice > 0 then `LOCKED - {Format.coins(zone.unlockPrice)} coins`
			else "OPEN"
		status.TextScaled = true
		status.TextColor3 = if guardian then Color3.fromRGB(110, 232, 255) else Palette.shade("Awning", -1)
		status.Parent = holder

		local hint = Instance.new("TextLabel")
		hint.Name = "Hint"
		hint.AnchorPoint = Vector2.new(0.5, 0)
		hint.Position = UDim2.fromScale(0.5, 0.65)
		hint.Size = UDim2.fromScale(0.9, 0.13)
		hint.BackgroundTransparency = 1
		hint.Font = Enum.Font.FredokaOne
		hint.Text = if guardian then `Defeat {guardian.name} in {guardian.denName}!` else ""
		hint.TextScaled = true
		hint.TextColor3 = Palette.shade("Void", 2)
		hint.Parent = holder
	end

	-- Buying the zone happens at the gate only for non-guardian gates.
	if zone.unlockPrice > 0 and not guardian then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "UnlockPrompt"
		prompt.ActionText = `Unlock for {Format.coins(zone.unlockPrice)}`
		prompt.ObjectText = zone.name
		prompt.HoldDuration = 0.5
		prompt.MaxActivationDistance = 18
		prompt.RequiresLineOfSight = false
		prompt.Parent = wall
	end

	model.Parent = parent
end

local function buildDenGate(parent: Instance, guardian: GuardianConfig.Guardian)
	local existing = parent:FindFirstChild(`DenGate_{guardian.id}`)
	if existing then
		existing:Destroy()
	end

	local g = guardian.denGate
	local facing = CFrame.lookAt(g.at, g.at + g.look)

	local model = Instance.new("Model")
	model.Name = `DenGate_{guardian.id}`
	model:SetAttribute("GuardianId", guardian.id)
	model:SetAttribute("GateKind", "Den")

	local wall = Build.box({
		parent = model, family = "Ice",
		size = Vector3.new(g.width, g.height, 1.8),
		cf = facing * CFrame.new(0, g.height / 2, 0),
		name = "Barrier",
		transparency = 0.48,
	})
	wall.Material = Enum.Material.Glass
	wall.Color = guardian.primaryColor
	wall.CanCollide = false
	wall.CanQuery = false
	wall.CastShadow = false
	wall:SetAttribute("GuardianId", guardian.id)

	-- Glowing frost seal strip along the bottom so the barrier reads crisply in the arch.
	local seal = Instance.new("Part")
	seal.Name = "SealGlow"
	seal.Anchored = true
	seal.CanCollide = false
	seal.CanQuery = false
	seal.CanTouch = false
	seal.Material = Enum.Material.Neon
	seal.Color = guardian.primaryColor
	seal.Size = Vector3.new(g.width - 2, 0.8, 2.2)
	seal.CFrame = facing * CFrame.new(0, 0.5, 0)
	seal.Parent = model

	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local gui = Instance.new("SurfaceGui")
		gui.Name = `Panel_{face.Name}`
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 24
		gui.LightInfluence = 0
		gui.Parent = wall

		local holder = Instance.new("Frame")
		holder.Name = "Holder"
		holder.Size = UDim2.fromScale(1, 1)
		holder.BackgroundTransparency = 1
		holder.Parent = gui

		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.AnchorPoint = Vector2.new(0.5, 0)
		title.Position = UDim2.fromScale(0.5, 0.42)
		title.Size = UDim2.fromScale(0.88, 0.16)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.FredokaOne
		title.Text = guardian.denName
		title.TextScaled = true
		title.TextColor3 = Color3.fromRGB(255, 255, 255)
		title.TextStrokeColor3 = Color3.fromRGB(10, 26, 68)
		title.TextStrokeTransparency = 0
		title.Parent = holder

		local status = Instance.new("TextLabel")
		status.Name = "Status"
		status.AnchorPoint = Vector2.new(0.5, 0)
		status.Position = UDim2.fromScale(0.5, 0.58)
		status.Size = UDim2.fromScale(0.86, 0.12)
		status.BackgroundTransparency = 1
		status.Font = Enum.Font.FredokaOne
		status.Text = `LOCKED - {Format.coins(guardian.denGatePrice)} coins`
		status.TextScaled = true
		status.TextColor3 = Color3.fromRGB(255, 224, 96)
		status.TextStrokeColor3 = Color3.fromRGB(20, 14, 42)
		status.TextStrokeTransparency = 0
		status.Parent = holder

		local hint = Instance.new("TextLabel")
		hint.Name = "Hint"
		hint.AnchorPoint = Vector2.new(0.5, 0)
		hint.Position = UDim2.fromScale(0.5, 0.72)
		hint.Size = UDim2.fromScale(0.86, 0.09)
		hint.BackgroundTransparency = 1
		hint.Font = Enum.Font.FredokaOne
		hint.Text = `Defeat {guardian.name} inside to unlock the next zone!`
		hint.TextScaled = true
		hint.TextColor3 = Color3.fromRGB(200, 242, 255)
		hint.TextStrokeColor3 = Color3.fromRGB(10, 24, 58)
		hint.TextStrokeTransparency = 0.15
		hint.Parent = holder
	end

	-- Low anchor part for the ProximityPrompt so players on foot trigger it comfortably
	local promptAnchor = Instance.new("Part")
	promptAnchor.Name = "PromptAnchor"
	promptAnchor.Anchored = true
	promptAnchor.CanCollide = false
	promptAnchor.CanQuery = false
	promptAnchor.CanTouch = false
	promptAnchor.Transparency = 1
	promptAnchor.Size = Vector3.new(2, 2, 2)
	promptAnchor.CFrame = facing * CFrame.new(0, 6, 0)
	promptAnchor.Parent = model

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "UnlockDenPrompt"
	prompt.ActionText = `Open Den ({Format.coins(guardian.denGatePrice)} coins)`
	prompt.ObjectText = guardian.denName
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 20
	prompt.RequiresLineOfSight = false
	prompt.Parent = promptAnchor

	model.Parent = parent
end

function Gates.buildDenGates(folder: Instance)
	for _, guardianId in ipairs(GuardianConfig.Order) do
		local guardian = GuardianConfig.get(guardianId)
		if guardian then
			buildDenGate(folder, guardian)
		end
	end
end

function Gates.build(parent: Instance)
	local folder = Build.freshFolder(parent, "ZoneGates")
	for _, zoneId in ipairs(ZoneConfig.Order) do
		local zone = ZoneConfig.get(zoneId)
		if zone and zone.unlockPrice > 0 then
			buildGate(folder, zone)
		end
	end
	Gates.buildDenGates(folder)
end

return Gates
