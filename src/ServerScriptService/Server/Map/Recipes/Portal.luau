--!strict
-- Recipes.Portal
-- Two portals: one at Portal Point on the home map, one in the Deep Hollow.
-- Built from the same function, so the far side is recognisably the same door.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Build = require(Shared.Util.Build)
local GridConfig = require(Shared.Config.GridConfig)
local ZoneConfig = require(Shared.Config.ZoneConfig)
local Palette = require(Shared.Config.Palette)
local Format = require(Shared.Util.Format)

local Portal = {}

local GROUND = GridConfig.GROUND_Y

local function buildArch(parent: Instance, name: string, at: Vector3, facing: number, actionText: string, objectText: string): Model
	local model = Instance.new("Model")
	model.Name = name

	local base = CFrame.new(Vector3.new(at.X, GROUND, at.Z)) * CFrame.Angles(0, facing, 0)

	-- Stepped dais, so the portal reads as somewhere you arrive at.
	for step = 1, 3 do
		local width = 46 - step * 8
		Build.box({
			parent = model, family = "Stone",
			size = Vector3.new(width, 1.4, width),
			cf = base * CFrame.new(0, (step - 1) * 1.3 + 0.7, 0),
			shade = step - 2, name = `Dais{step}`,
		})
	end

	-- The arch: two legs and a lintel, in the aurora colour family.
	local height = 34
	for _, side in ipairs({ -1, 1 }) do
		Build.box({
			parent = model, family = "Void",
			size = Vector3.new(4, height, 4),
			cf = base * CFrame.new(side * 13, 4 + height / 2, 0),
			name = "PortalLeg",
		})
		Build.box({
			parent = model, family = "Aurora",
			size = Vector3.new(1.6, height * 0.8, 1.6),
			cf = base * CFrame.new(side * 13, 4 + height / 2, 2.4),
			name = "LegGlow",
		})
	end
	Build.box({
		parent = model, family = "Void",
		size = Vector3.new(30, 5, 4),
		cf = base * CFrame.new(0, 4 + height + 1.5, 0),
		name = "PortalLintel",
	})

	-- The sheet you walk through.
	local sheet = Build.box({
		parent = model, family = "Aurora",
		size = Vector3.new(22, height - 2, 1),
		cf = base * CFrame.new(0, 4 + height / 2, 0),
		name = "Sheet", transparency = 0.35,
	})
	sheet.CanCollide = false
	sheet.CastShadow = false

	local light = Instance.new("PointLight")
	light.Range = 46
	light.Brightness = 2.4
	light.Color = Palette.shade("Aurora", 1)
	light.Parent = sheet

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PortalPrompt"
	prompt.ActionText = actionText
	prompt.ObjectText = objectText
	prompt.HoldDuration = 0.8
	prompt.MaxActivationDistance = 16
	prompt.RequiresLineOfSight = false
	-- At chest height on the dais, not at the middle of a 32-stud sheet, so
	-- the prompt sits in a normal third-person view.
	local anchor = Instance.new("Attachment")
	anchor.Name = "PromptAnchor"
	anchor.Position = Vector3.new(0, -(height - 2) / 2 + 3, 0)
	anchor.Parent = sheet
	prompt.Parent = anchor

	-- A board above the arch that states the terms of the trip.
	local board = Build.box({
		parent = model, family = "Void",
		size = Vector3.new(34, 11, 1),
		cf = base * CFrame.new(0, 4 + height + 10, 0),
		name = "Board", shade = -1,
	})

	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 32
		gui.LightInfluence = 0
		gui.Parent = board

		local holder = Instance.new("Frame")
		holder.Name = "Holder"
		holder.Size = UDim2.fromScale(1, 1)
		holder.BackgroundTransparency = 1
		holder.Parent = gui

		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.Size = UDim2.fromScale(1, 0.5)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.FredokaOne
		title.Text = objectText
		title.TextScaled = true
		title.TextColor3 = Palette.shade("Aurora", 2)
		title.Parent = holder

		local status = Instance.new("TextLabel")
		status.Name = "Status"
		status.Position = UDim2.fromScale(0, 0.52)
		status.Size = UDim2.fromScale(1, 0.4)
		status.BackgroundTransparency = 1
		status.Font = Enum.Font.FredokaOne
		status.Text = ""
		status.TextScaled = true
		status.TextColor3 = Palette.shade("Snow", 0)
		status.Parent = holder
	end

	model.Parent = parent
	return model
end

function Portal.build(parent: Instance)
	local folder = Build.freshFolder(parent, "Portals")
	local deep = ZoneConfig.get("DeepHollow")
	local price = if deep then deep.unlockPrice else 0

	local home = buildArch(folder, "HomePortal", GridConfig.Portal.home, 0,
		`Enter ({Format.coins(price)} once)`, "The Deep Hollow")
	home:SetAttribute("Side", "home")

	local back = buildArch(folder, "DeepPortal", GridConfig.Portal.deep, math.pi,
		"Carry your catch home", "Back to the Village")
	back:SetAttribute("Side", "deep")

	-- (v117) The yellow "thaw pad" in front of the arch was removed: banking
	-- happens when the portal is used (ZoneService.usePortal), not on a pad.

end

return Portal
