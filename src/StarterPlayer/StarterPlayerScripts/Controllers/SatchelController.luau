--!strict
-- SatchelController
-- While the player is in the Deep Hollow: how many still-frozen animals they
-- are carrying, out of the satchel's size.
--
-- Display only. The count is the number of `unstable` records in the profile
-- the server replicates, and the size is EconomyConfig.Expedition.satchelSize,
-- the same number the server enforces. Nothing here changes either rule.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyConfig = require(Shared.Config.EconomyConfig)
local GridConfig = require(Shared.Config.GridConfig)
local Types = require(Shared.Types)

local UITheme = require(script.Parent.UITheme)

local SatchelController = {}

local SATCHEL_ICON = "rbxassetid://94936693131290"
local W, H = 250, 84

local player = Players.LocalPlayer
local holder: Frame
local frame: ImageLabel
local countLabel: TextLabel
local stateLabel: TextLabel
local pulse: Tween? = nil
local count = 0
local inside = false

-- Same test TravelService uses to refuse menu travel inside the Hollow.
local function inHollow(): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local deep = GridConfig.Areas.DeepHollow
	if not root or not deep then
		return false
	end
	local d = root.Position - deep.origin
	return math.abs(d.X) <= deep.size.X / 2 + 40 and math.abs(d.Z) <= deep.size.Y / 2 + 40
end

local function paint()
	if not holder then
		return
	end
	local size = EconomyConfig.Expedition.satchelSize
	holder.Visible = inside
	countLabel.Text = `{count}/{size}`
	local full = count >= size
	local almost = not full and count >= size - 1
	local colour = if full then Color3.fromRGB(255, 120, 120)
		elseif almost then Color3.fromRGB(255, 214, 90)
		else UITheme.WHITE
	countLabel.TextColor3 = colour
	stateLabel.Text = if full then "FULL - take it home!" elseif almost then "Almost full" else "SATCHEL"
	stateLabel.TextColor3 = if full or almost then colour else Color3.fromRGB(200, 186, 255)
	frame.ImageColor3 = if full then Color3.fromRGB(255, 170, 170) else Color3.fromRGB(214, 196, 255)
	if full and inside and not pulse then
		local scale = holder:FindFirstChild("Pulse", true) :: UIScale
		pulse = TweenService:Create(scale, TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.06 })
		;(pulse :: Tween):Play()
	elseif (not full or not inside) and pulse then
		pulse:Cancel()
		pulse = nil
		;(holder:FindFirstChild("Pulse", true) :: UIScale).Scale = 1
	end
end

function SatchelController.setProfile(view: Types.ProfileView)
	local n = 0
	for _, record in ipairs(view.inventory) do
		if record.unstable then
			n += 1
		end
	end
	count = n
	paint()
end

function SatchelController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Satchel"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 6
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Right edge, middle: clear of the purse and nav (left), the hotbar
	-- (bottom) and the toasts (top right).
	holder = Instance.new("Frame")
	holder.Name = "Holder"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(1, 0.5)
	holder.Position = UDim2.new(1, -18, 0.5, 0)
	holder.Size = UDim2.fromOffset(W, H)
	holder.Visible = false
	holder.Parent = gui
	local fit = Instance.new("UIScale")
	fit.Name = "Fit"
	fit.Parent = holder
	local function refit()
		local cam = workspace.CurrentCamera
		local vp = if cam then cam.ViewportSize else Vector2.new(1366, 768)
		fit.Scale = math.clamp(math.min(vp.X / 1150, vp.Y / 680), 0.5, 1.1)
	end
	refit()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(refit)
	end
	local inner = Instance.new("Frame")
	inner.BackgroundTransparency = 1
	inner.Size = UDim2.fromScale(1, 1)
	inner.Parent = holder
	local pulseScale = Instance.new("UIScale")
	pulseScale.Name = "Pulse"
	pulseScale.Parent = inner

	-- The same bevelled ice frame as the nav buttons, tinted to the Hollow's violet.
	frame = Instance.new("ImageLabel")
	frame.Name = "Frame"
	frame.BackgroundTransparency = 1
	frame.Image = UITheme.IMG.NavFrame
	frame.ScaleType = Enum.ScaleType.Slice
	frame.SliceCenter = Rect.new(36, 36, 364, 88)
	frame.SliceScale = H / 124
	frame.Position = UDim2.fromOffset(H * 0.55, 0)
	frame.Size = UDim2.new(1, -H * 0.55, 1, 0)
	frame.Parent = inner

	UITheme.icon(inner, "Icon", SATCHEL_ICON, UDim2.fromOffset(H * 1.12, H * 1.12), UDim2.fromOffset(-H * 0.04, -H * 0.1)).ZIndex = 3

	stateLabel = UITheme.label(frame, "State", "SATCHEL", 17, Color3.fromRGB(200, 186, 255), 2)
	stateLabel.Position = UDim2.fromOffset(H * 0.62, 8)
	stateLabel.Size = UDim2.new(1, -H * 0.62 - 10, 0, 22)
	stateLabel.TextScaled = true
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = 17
	cap.Parent = stateLabel
	countLabel = UITheme.label(frame, "Count", "0/0", 38, UITheme.WHITE, 3.4)
	countLabel.Position = UDim2.fromOffset(H * 0.62, 28)
	countLabel.Size = UDim2.new(1, -H * 0.62 - 10, 0, 46)

	-- Entering or leaving the Hollow is a teleport through the portal, so a
	-- light poll is enough and needs no zone events.
	task.spawn(function()
		while true do
			local now = inHollow()
			if now ~= inside then
				inside = now
				paint()
			end
			task.wait(0.3)
		end
	end)
	paint()
end

return SatchelController
