--!strict
-- PlotController
-- Your own plot, from your side of the screen:
--
--  * a small "YOUR SANCTUARY" marker over it, shown only while you are in the
--    sanctuary neighbourhood and faded in and out with distance;
--  * while you carry a pet, a glowing spot on each empty slot of your own
--    plot, which you click (or use the prompt on) to set the pet down;
--  * a banner saying what you are carrying, with a button to put it away.
--
-- Everything here is local and decides nothing. The server checks the slot,
-- the plot, the distance and the pet again before anything is placed.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared.Types)
local Format = require(Shared.Util.Format)
local AnimalConfig = require(Shared.Config.AnimalConfig)
local GridConfig = require(Shared.Config.GridConfig)

local UITheme = require(script.Parent.UITheme)

local PlotController = {}

-- Tuning ------------------------------------------------------------------
PlotController.Config = {
	-- The marker shows inside the hub/neighbourhood bounds grown by this margin,
	-- and scales UP with distance so your plot is easy to spot from across the
	-- plaza/rink, then shrinks down smoothly as you approach.
	NEIGHBOURHOOD_MARGIN = 120,
	MAX_DISPLAY_DISTANCE = 380,
	-- Fade bands, in studs: fades in over the last FADE_FAR studs of range,
	-- and fades out as you step into your own yard.
	FADE_FAR = 24,
	NEAR_HIDE = 18,
	NEAR_FADE = 16,
	-- Dynamic world-stud size & height: compact up close, bold and legible far away.
	NEAR_DIST = 35,
	FAR_DIST = 220,
	NEAR_SIZE_STUDS = Vector2.new(11, 4.6),
	FAR_SIZE_STUDS = Vector2.new(34, 14.2),
	NEAR_HEIGHT = 12,
	FAR_HEIGHT = 25,
	SIZE_STUDS = Vector2.new(18, 7.5),
	HEIGHT = 16,
}
local CFG = PlotController.Config

local player = Players.LocalPlayer
local plotsFolder: Folder? = nil
local marker: BillboardGui? = nil
local markerParts: { GuiObject } = {}
local currentIndex = 0
local subtitle: TextLabel? = nil
local view: Types.ProfileView? = nil

-- The neighbourhood's footprint, from the grid the map is built from.
local hoodMin: Vector2, hoodMax: Vector2
do
	local half = GridConfig.Sanctuary.plotSize / 2
	local lo, hi = Vector2.new(math.huge, math.huge), Vector2.new(-math.huge, -math.huge)
	if GridConfig.Sanctuary.plots then
		for _, spot in ipairs(GridConfig.Sanctuary.plots) do
			local c = spot.center
			lo = Vector2.new(math.min(lo.X, c.X - half.X), math.min(lo.Y, c.Z - half.Y))
			hi = Vector2.new(math.max(hi.X, c.X + half.X), math.max(hi.Y, c.Z + half.Y))
		end
	elseif GridConfig.Sanctuary.rows then
		for _, row in ipairs(GridConfig.Sanctuary.rows) do
			for _, x in ipairs(row.xs) do
				lo = Vector2.new(math.min(lo.X, x - half.X), math.min(lo.Y, row.z - half.Y))
				hi = Vector2.new(math.max(hi.X, x + half.X), math.max(hi.Y, row.z + half.Y))
			end
		end
	end
	hoodMin, hoodMax = lo, hi
end

-- How far outside the neighbourhood's rectangle a point is (0 inside).
local function outsideHood(p: Vector3): number
	local dx = math.max(hoodMin.X - p.X, 0, p.X - hoodMax.X)
	local dz = math.max(hoodMin.Y - p.Z, 0, p.Z - hoodMax.Y)
	return math.sqrt(dx * dx + dz * dz)
end

local function myPlot(): Model?
	local plot = plotsFolder and plotsFolder:FindFirstChild(`Plot_{currentIndex}`)
	return if plot and plot:IsA("Model") then plot else nil
end

---------------------------------------------------------------------------
-- Marker
---------------------------------------------------------------------------

local function buildMarker(): BillboardGui
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "MyPlotMarker"
	billboard.Size = UDim2.fromScale(CFG.SIZE_STUDS.X, CFG.SIZE_STUDS.Y)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, CFG.HEIGHT, 0)
	billboard.AlwaysOnTop = false
	billboard.LightInfluence = 0
	billboard.MaxDistance = CFG.MAX_DISPLAY_DISTANCE + 10
	billboard.Enabled = false
	billboard.ResetOnSpawn = false
	billboard.Parent = player:WaitForChild("PlayerGui")

	local plate = UITheme.gem(billboard, "Plate", "Ice", 60)
	plate.Size = UDim2.fromScale(1, 0.52)
	local title = UITheme.label(plate, "Title", "YOUR SANCTUARY", 40, UITheme.WHITE, 3)
	title.Size = UDim2.new(1, -16, 1, -4)
	title.Position = UDim2.fromOffset(8, 0)
	title.TextScaled = true

	local detail = UITheme.label(billboard, "Subtitle", "", 30, UITheme.INCOME, 2.5)
	detail.Position = UDim2.fromScale(0, 0.54)
	detail.Size = UDim2.fromScale(1, 0.27)
	detail.TextScaled = true
	subtitle = detail

	-- Glowing icy pointer under the badge, aimed directly at your plot.
	local tip = UITheme.label(billboard, "Tip", "▼", 30, UITheme.CYAN, 2.5)
	tip.AnchorPoint = Vector2.new(0.5, 0)
	tip.Position = UDim2.fromScale(0.5, 0.80)
	tip.Size = UDim2.fromScale(0.24, 0.20)
	tip.TextScaled = true
	tip.Visible = true

	for _, d in ipairs(billboard:GetDescendants()) do
		if d:IsA("GuiObject") then
			table.insert(markerParts, d)
		end
	end
	return billboard
end

local function setMarkerAlpha(alpha: number)
	local m = marker
	if not m then
		return
	end
	m.Enabled = alpha > 0.01
	local t = 1 - alpha
	for _, d in ipairs(markerParts) do
		if d:IsA("ImageLabel") then
			d.ImageTransparency = t
		elseif d:IsA("TextLabel") then
			d.TextTransparency = t
			local stroke = d:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Transparency = t
			end
		end
	end
end

---------------------------------------------------------------------------
-- Carrying and placing
---------------------------------------------------------------------------

local spotsFolder: Folder? = nil
local spotTweens: { Tween } = {}
local banner: Frame? = nil
local bannerText: TextLabel? = nil

local function carriedRecord(): Types.AnimalRecord?
	local uid = player:GetAttribute("CarriedPet")
	if type(uid) ~= "string" or not view then
		return nil
	end
	for _, r in ipairs(view.inventory) do
		if r.uid == uid then
			return r
		end
	end
	return nil
end

local function speciesName(record: Types.AnimalRecord): string
	local species = AnimalConfig.get(record.species)
	return if species then species.name else record.species
end

local function clearSpots()
	for _, t in ipairs(spotTweens) do
		t:Cancel()
	end
	table.clear(spotTweens)
	if spotsFolder then
		spotsFolder:Destroy()
		spotsFolder = nil
	end
end

local placeRemote: RemoteEvent? = nil

-- One glowing ice ring per empty slot on your own plot, each with a click
-- target and a prompt, so it works with a mouse, a gamepad or a finger.
local function buildSpots(record: Types.AnimalRecord)
	clearSpots()
	local plot = myPlot()
	local slots = plot and plot:FindFirstChild("Slots")
	if not plot or not slots or not view then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "PlaceSpots"
	local name = speciesName(record)
	for index = #view.sanctuary + 1, view.sanctuarySlots do
		local pad = slots:FindFirstChild(`Slot_{index}`) :: BasePart?
		if pad then
			-- On the yard's surface (the slot markers are buried in it).
			local yard = plot:FindFirstChild("Yard") :: BasePart?
			local ground = (if yard then yard.Position.Y + yard.Size.Y / 2 else pad.Position.Y) + 0.07
			local ring = Instance.new("Part")
			ring.Name = `Spot_{index}`
			ring.Shape = Enum.PartType.Cylinder
			ring.Size = Vector3.new(0.12, 4.6, 4.6)
			ring.CFrame = CFrame.new(pad.Position.X, ground, pad.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
			ring.Anchored = true
			ring.CanCollide = false
			ring.CanTouch = false
			ring.Material = Enum.Material.Neon
			ring.Color = Color3.fromRGB(120, 232, 255)
			ring.Transparency = 0.45
			ring.Parent = folder

			local core = Instance.new("Part")
			core.Name = "Core"
			core.Shape = Enum.PartType.Cylinder
			core.Size = Vector3.new(0.14, 3.2, 3.2)
			core.CFrame = ring.CFrame
			core.Anchored = true
			core.CanCollide = false
			core.CanTouch = false
			core.CanQuery = false -- clicks go through to the ring's detector
			core.Material = Enum.Material.Glass
			core.Color = Color3.fromRGB(220, 248, 255)
			core.Transparency = 0.3
			core.Parent = ring

			local glow = Instance.new("PointLight")
			glow.Color = Color3.fromRGB(140, 230, 255)
			glow.Range = 8
			glow.Brightness = 1.4
			glow.Parent = ring

			local tween = TweenService:Create(ring, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
				Transparency = 0.15,
			})
			tween:Play()
			table.insert(spotTweens, tween)

			local function place()
				if placeRemote then
					placeRemote:FireServer(index)
				end
			end

			local click = Instance.new("ClickDetector")
			click.MaxActivationDistance = 40
			click.Parent = ring
			click.MouseClick:Connect(place)

			local anchor = Instance.new("Attachment")
			anchor.Position = Vector3.new(1.4, 0, 0) -- 1.4 studs above the ring (its X is world up)
			anchor.Parent = ring
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = `Place {name}`
			prompt.ObjectText = "Empty spot"
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = 9
			prompt.RequiresLineOfSight = false
			prompt.Parent = anchor
			prompt.Triggered:Connect(place)
		end
	end
	-- In Workspace so the mouse can hit them (parts under the Camera are
	-- drawn but never clicked). Made on this client, so only you see them.
	folder.Parent = Workspace
	spotsFolder = folder
end

local function refreshCarry()
	local record = carriedRecord()
	if record then
		buildSpots(record)
	else
		clearSpots()
	end
	if banner and bannerText then
		banner.Visible = record ~= nil
		if record then
			local free = if view then view.sanctuarySlots - #view.sanctuary else 0
			bannerText.Text = if free > 0
				then `Carrying {speciesName(record)}: place it on a glowing spot in your Sanctuary`
				else `Carrying {speciesName(record)}: your Sanctuary is full, buy a slot at the Sanctuary sign`
		end
	end
end

local function buildBanner()
	local gui = Instance.new("ScreenGui")
	gui.Name = "CarryBanner"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 4
	gui.Parent = player:WaitForChild("PlayerGui")

	local frame = Instance.new("Frame")
	frame.Name = "Banner"
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = UDim2.new(0.5, 0, 1, -96)
	frame.Size = UDim2.fromOffset(620, 54)
	frame.BackgroundTransparency = 1
	frame.Visible = false
	frame.Parent = gui
	UITheme.fit(gui, frame, 1150, 680, 0.55, 1.1)

	local plate = UITheme.gem(frame, "Plate", "Blue", 54)
	plate.Size = UDim2.new(1, -150, 1, 0)
	local text = UITheme.label(plate, "Text", "", 18, UITheme.WHITE, 2)
	text.Position = UDim2.fromOffset(20, 0)
	text.Size = UDim2.new(1, -40, 1, -2)
	text.TextScaled = true
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = 19
	cap.Parent = text

	local putAway = UITheme.glossy(frame, "PutAway", "Put away", "Purple", UDim2.fromOffset(140, 50), 19)
	putAway.AnchorPoint = Vector2.new(1, 0.5)
	putAway.Position = UDim2.new(1, 0, 0.5, 0)
	putAway.Activated:Connect(function()
		(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("EquipAnimal") :: RemoteEvent):FireServer(nil)
	end)

	banner = frame
	bannerText = text
end

---------------------------------------------------------------------------

function PlotController.setProfile(next: Types.ProfileView)
	view = next
	if not marker then
		marker = buildMarker()
	end
	local index = next.plotIndex or 0
	if index ~= currentIndex then
		currentIndex = index
		local plot = myPlot()
		;(marker :: BillboardGui).Adornee = plot and plot.PrimaryPart
	end
	if subtitle then
		local perSecond = next.incomePerSecond or 0
		subtitle.Text = if perSecond > 0 then `+{Format.rate(perSecond)}/s` else "no animals yet"
	end
	-- Only rebuild the spots when what they show could have changed.
	local key = `{player:GetAttribute("CarriedPet")}|{#next.sanctuary}|{next.sanctuarySlots}|{currentIndex}`
	if key ~= (PlotController :: any)._carryKey then
		(PlotController :: any)._carryKey = key
		refreshCarry()
	end
end

function PlotController.start()
	local map = Workspace:WaitForChild("Map")
	plotsFolder = map:WaitForChild("SanctuaryPlots") :: Folder
	placeRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PlaceAnimal") :: RemoteEvent
	buildBanner()

	player:GetAttributeChangedSignal("CarriedPet"):Connect(function()
		(PlotController :: any)._carryKey = nil
		refreshCarry()
	end)

	RunService.RenderStepped:Connect(function()
		local m = marker
		local pad = m and m.Adornee :: BasePart?
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not m or not pad or not root then
			setMarkerAlpha(0)
			return
		end
		local at = root.Position
		local away = outsideHood(at)
		local distance = (Vector3.new(at.X, 0, at.Z) - Vector3.new(pad.Position.X, 0, pad.Position.Z)).Magnitude

		-- In range: inside the neighbourhood (plus margin) and within the
		-- display distance of your plot, fading over the outer band.
		local farAlpha = math.min(
			math.clamp((CFG.NEIGHBOURHOOD_MARGIN - away) / CFG.FADE_FAR, 0, 1),
			math.clamp((CFG.MAX_DISPLAY_DISTANCE - distance) / CFG.FADE_FAR, 0, 1)
		)
		-- Scale UP when far away so your plot is unmistakable across the plaza/rink,
		-- and shrink smoothly as you walk closer.
		local distT = math.clamp((distance - CFG.NEAR_DIST) / (CFG.FAR_DIST - CFG.NEAR_DIST), 0, 1)
		local sz = CFG.NEAR_SIZE_STUDS:Lerp(CFG.FAR_SIZE_STUDS, distT)
		m.Size = UDim2.fromScale(sz.X, sz.Y)
		m.StudsOffsetWorldSpace = Vector3.new(0, CFG.NEAR_HEIGHT + (CFG.FAR_HEIGHT - CFG.NEAR_HEIGHT) * distT, 0)

		-- Out of the way once you are standing in your own yard.
		local nearAlpha = math.clamp((distance - CFG.NEAR_HIDE) / CFG.NEAR_FADE, 0, 1)
		setMarkerAlpha(farAlpha * nearAlpha)
	end)
end

return PlotController
