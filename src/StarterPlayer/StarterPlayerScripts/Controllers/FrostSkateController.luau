--!strict
-- FrostSkateController
-- Client-side skating polish for the Enchanted Frost Courtyard:
--   * Smooth procedural skating glide animation (R15 & R6 compatible) using
--     Motor6D.Transform so default animations stay intact and restore instantly.
--   * Lightweight icy foot Trails + subtle frost sparkles (mobile-friendly).
--   * Renders for both the local player (zero-latency classification) and
--     remote players (via the server-replicated FrostSurface attribute).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FrostSurface = require(Shared.Util.FrostSurface)

local FrostSkateController = {}

local localPlayer = Players.LocalPlayer

type SkateRig = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	trails: { Trail },
	sparkles: ParticleEmitter?,
	spray: ParticleEmitter?,
	waist: Motor6D?,
	leftHip: Motor6D?,
	rightHip: Motor6D?,
	leftShoulder: Motor6D?,
	rightShoulder: Motor6D?,
	phase: number,
	blend: number,
}

local rigs: { [Model]: SkateRig } = {}

local function attachFootTrail(part: BasePart): Trail
	local a0 = Instance.new("Attachment")
	a0.Name = "SkateTrailA0"
	a0.Position = Vector3.new(-0.28, -part.Size.Y * 0.45, 0)
	a0.Parent = part

	local a1 = Instance.new("Attachment")
	a1.Name = "SkateTrailA1"
	a1.Position = Vector3.new(0.28, -part.Size.Y * 0.45, 0)
	a1.Parent = part

	local tr = Instance.new("Trail")
	tr.Name = "FrostSkateTrail"
	tr.Attachment0 = a0
	tr.Attachment1 = a1
	tr.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(235, 252, 255)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(130, 228, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(90, 195, 255)),
	})
	tr.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.6, 0.58),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	tr.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.0),
		NumberSequenceKeypoint.new(1, 0.2),
	})
	tr.Lifetime = 0.45
	tr.MinLength = 0.25
	tr.LightEmission = 0.55
	tr.FaceCamera = false
	tr.Enabled = false
	tr.Parent = part
	return tr
end

local function findMotor(char: Model, name: string): Motor6D?
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("Motor6D") and d.Name == name then
			return d
		end
	end
	return nil
end

local function setupCharacter(char: Model)
	if rigs[char] then
		return
	end
	local hum = char:WaitForChild("Humanoid", 8) :: Humanoid?
	local root = char:WaitForChild("HumanoidRootPart", 8) :: BasePart?
	if not hum or not root then
		return
	end

	local trails: { Trail } = {}
	-- Support both R15 (LeftFoot/RightFoot) and R6 (Left Leg/Right Leg)
	local footNames = { "LeftFoot", "RightFoot", "Left Leg", "Right Leg" }
	for _, fname in ipairs(footNames) do
		local fp = char:FindFirstChild(fname)
		if fp and fp:IsA("BasePart") then
			table.insert(trails, attachFootTrail(fp))
		end
	end

	-- Rich icy frost sparkles + powdery ice-shaving spray kicking up behind skates
	local sparkAtt = Instance.new("Attachment")
	sparkAtt.Name = "SkateSparkleAtt"
	sparkAtt.Position = Vector3.new(0, -2.5, 0.4)
	sparkAtt.Parent = root

	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "FrostSkateSparkles"
	sparkles.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(240, 253, 255)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(130, 232, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(95, 200, 255)),
	})
	sparkles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(0.5, 0.3),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(0.7, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparkles.Lifetime = NumberRange.new(0.35, 0.65)
	sparkles.Speed = NumberRange.new(3.0, 7.5)
	sparkles.SpreadAngle = Vector2.new(75, 45)
	sparkles.Acceleration = Vector3.new(0, -4, 0)
	sparkles.Drag = 2.5
	sparkles.LightEmission = 0.75
	sparkles.Rate = 0
	sparkles.Enabled = true
	sparkles.Parent = sparkAtt

	local spray = Instance.new("ParticleEmitter")
	spray.Name = "FrostIceSpray"
	spray.Color = ColorSequence.new(Color3.fromRGB(220, 245, 255), Color3.fromRGB(165, 224, 255))
	spray.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.6, 1.15),
		NumberSequenceKeypoint.new(1, 1.5),
	})
	spray.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.42),
		NumberSequenceKeypoint.new(0.5, 0.68),
		NumberSequenceKeypoint.new(1, 1),
	})
	spray.Lifetime = NumberRange.new(0.28, 0.52)
	spray.Speed = NumberRange.new(2.0, 5.5)
	spray.SpreadAngle = Vector2.new(65, 28)
	spray.Acceleration = Vector3.new(0, -6, 0)
	spray.Drag = 3.5
	spray.LightEmission = 0.35
	spray.Rate = 0
	spray.Enabled = true
	spray.Parent = sparkAtt

	local rig: SkateRig = {
		character = char,
		humanoid = hum,
		root = root,
		trails = trails,
		sparkles = sparkles,
		spray = spray,
		waist = findMotor(char, "Waist") or findMotor(char, "RootJoint"),
		leftHip = findMotor(char, "LeftHip") or findMotor(char, "Left Hip"),
		rightHip = findMotor(char, "RightHip") or findMotor(char, "Right Hip"),
		leftShoulder = findMotor(char, "LeftShoulder") or findMotor(char, "Left Shoulder"),
		rightShoulder = findMotor(char, "RightShoulder") or findMotor(char, "Right Shoulder"),
		phase = 0,
		blend = 0,
	}
	rigs[char] = rig

	char.AncestryChanged:Connect(function(_, parent)
		if not parent then
			rigs[char] = nil
		end
	end)
end

local function watchPlayer(p: Player)
	p.CharacterAdded:Connect(function(char)
		task.spawn(setupCharacter, char)
	end)
	if p.Character then
		task.spawn(setupCharacter, p.Character)
	end
end

function FrostSkateController.start()
	Players.PlayerAdded:Connect(watchPlayer)
	for _, p in ipairs(Players:GetPlayers()) do
		watchPlayer(p)
	end

	-- Stepped runs right after Animator updates Motor6D.Transform, letting us blend
	-- a crisp, responsive skating glide cleanly without fighting default animations.
	RunService.Stepped:Connect(function(_, dt: number)
		for char, rig in pairs(rigs) do
			if not char.Parent or rig.humanoid.Health <= 0 then
				continue
			end

			local isLocal = (localPlayer.Character == char)
			local surface: FrostSurface.SurfaceKind
			if isLocal then
				surface = FrostSurface.classify(rig.root.Position)
				-- Immediate responsive speed prediction on local client (server enforces same value)
				local targetSpeed = FrostSurface.speedFor(surface)
				if math.abs(rig.humanoid.WalkSpeed - targetSpeed) > 0.1 then
					rig.humanoid.WalkSpeed = targetSpeed
				end
			else
				local attr = char:GetAttribute("FrostSurface")
				surface = if attr == "FrostPath" or attr == "IceRink" then attr :: FrostSurface.SurfaceKind else "Normal"
			end

			local vel = rig.root.AssemblyLinearVelocity
			local horizSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
			local grounded = rig.humanoid.FloorMaterial ~= Enum.Material.Air
			local skating = (surface ~= "Normal") and grounded and (horizSpeed > 3.5)

			-- Smoothly blend skating pose in/out
			local targetBlend = if skating then 1 else 0
			rig.blend += (targetBlend - rig.blend) * math.min(1, dt * 10)

			-- Enable/disable icy foot trails, frost sparkles & ice shaving spray
			for _, tr in ipairs(rig.trails) do
				tr.Enabled = skating
				if skating then
					tr.Lifetime = 0.52
				end
			end
			if rig.sparkles then
				rig.sparkles.Rate = if skating then 42 else 0
			end
			if rig.spray then
				rig.spray.Rate = if skating then 30 else 0
			end

			-- Apply subtle procedural skating glide stride when skating
			if rig.blend > 0.02 then
				local strideFreq = if surface == "FrostPath" then 5.8 else 4.8
				rig.phase += dt * strideFreq
				local sway = math.sin(rig.phase) * rig.blend
				local b = rig.blend

				if rig.waist then
					-- Gentle forward athletic skating lean + rhythmic side-to-side carving roll
					rig.waist.Transform = rig.waist.Transform * CFrame.Angles(math.rad(-10 * b), math.rad(6 * sway), math.rad(-9 * sway))
				end
				if rig.leftHip and rig.rightHip then
					-- Alternating glide push-off
					rig.leftHip.Transform = rig.leftHip.Transform * CFrame.Angles(math.rad(14 * sway), 0, math.rad(-8 * b))
					rig.rightHip.Transform = rig.rightHip.Transform * CFrame.Angles(math.rad(-14 * sway), 0, math.rad(8 * b))
				end
				if rig.leftShoulder and rig.rightShoulder then
					-- Counter-balancing arm swing
					rig.leftShoulder.Transform = rig.leftShoulder.Transform * CFrame.Angles(math.rad(-18 * sway), 0, math.rad(-14 * b))
					rig.rightShoulder.Transform = rig.rightShoulder.Transform * CFrame.Angles(math.rad(18 * sway), 0, math.rad(14 * b))
				end
			end
		end
	end)
end

return FrostSkateController
