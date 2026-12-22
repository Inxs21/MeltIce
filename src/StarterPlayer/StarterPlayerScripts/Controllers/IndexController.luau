--!strict
-- IndexController
-- Comprehensive Animal Index window matching Melt Ice's v116 crystalline UI:
-- overall progress, zone tabs, Frost Token milestone claims, live 3D species
-- cards (with dark silhouettes for undiscovered animals), and detail inspector.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimalConfig = require(Shared.Config.AnimalConfig)
local ZoneConfig = require(Shared.Config.ZoneConfig)
local IndexConfig = require(Shared.Config.IndexConfig)
local Palette = require(Shared.Config.Palette)
local Format = require(Shared.Util.Format)
local AnimalBuilder = require(Shared.Util.AnimalBuilder)
local Types = require(Shared.Types)

local UITheme = require(script.Parent.UITheme)
local Windows = require(script.Parent.Windows)
local Juice = require(script.Parent.Juice)

local IndexController = {}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local W, H = 960, 620

local gui: ScreenGui
local holder: Frame
local body: Frame
local overallLabel: TextLabel
local overallFill: Frame
local zoneTabsFrame: Frame
local zoneProgressLabel: TextLabel
local milestonesFrame: Frame
local gridScroll: ScrollingFrame
local detailFrame: Frame

local currentProfile: Types.ProfileView? = nil
local selectedZone: string = ZoneConfig.Order[1] or "SnowyMeadow"
local selectedSpecies: string? = nil
local activeSpins: { RBXScriptConnection } = {}
local detailSpin: RBXScriptConnection? = nil
local isOpen = false

local function clearSpins()
	for _, conn in ipairs(activeSpins) do
		conn:Disconnect()
	end
	table.clear(activeSpins)
end

local function clearDetailSpin()
	if detailSpin then
		detailSpin:Disconnect()
		detailSpin = nil
	end
end

-- Renders a live 3D ViewportFrame preview of a species (full colour if
-- discovered, mysterious dark midnight silhouette if undiscovered).
local function mountPreview(parent: Instance, speciesId: string, discovered: boolean, rotate: boolean): RBXScriptConnection?
	local vp = Instance.new("ViewportFrame")
	vp.Name = "Preview"
	vp.Size = UDim2.fromScale(1, 1)
	vp.BackgroundTransparency = 1
	vp.BorderSizePixel = 0
	if discovered then
		vp.Ambient = Color3.fromRGB(215, 232, 255)
		vp.LightColor = Color3.fromRGB(255, 255, 255)
	else
		vp.Ambient = Color3.fromRGB(0, 0, 0)
		vp.LightColor = Color3.fromRGB(0, 0, 0)
	end
	vp.Parent = parent

	local model = AnimalBuilder.build({
		species = speciesId,
		mutation = "Normal",
		scale = 1,
	})
	if not model then
		return nil
	end

	if not discovered then
		for _, part in ipairs(model:GetDescendants()) do
			if part:IsA("BasePart") then
				part.Color = Color3.fromRGB(16, 26, 52)
				part.Material = Enum.Material.SmoothPlastic
				part.Reflectance = 0
			end
		end
	end

	model.Parent = vp
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.Parent = vp
	vp.CurrentCamera = cam

	local cf, extents = model:GetBoundingBox()
	local maxDim = math.max(extents.X, extents.Y, extents.Z, 1)
	local dist = maxDim * 2.15 + 1.2
	local focus = cf.Position
	local baseAngle = math.rad(28)

	local function pose(angle: number)
		cam.CFrame = CFrame.new(
			focus + Vector3.new(math.sin(angle) * dist, dist * 0.3, math.cos(angle) * dist),
			focus
		)
	end
	pose(baseAngle)

	if rotate then
		local a = baseAngle
		return RunService.RenderStepped:Connect(function(dt)
			if not vp.Parent or not isOpen then
				return
			end
			a += dt * 0.65
			pose(a)
		end)
	end
	return nil
end

local function refreshDetail()
	clearDetailSpin()
	for _, c in ipairs(detailFrame:GetChildren()) do
		if not c:IsA("UICorner") and not c:IsA("UIStroke") and not c:IsA("UIGradient") then
			c:Destroy()
		end
	end

	local sid = selectedSpecies
	if not sid then
		local pool = IndexConfig.ZoneSpecies[selectedZone] or {}
		sid = pool[1]
		selectedSpecies = sid
	end
	if not sid then
		return
	end

	local species = AnimalConfig.get(sid)
	if not species then
		return
	end

	local records = if currentProfile then currentProfile.indexRecords else nil
	local entry = if records then records[sid] else nil
	local discovered = entry ~= nil and (entry.count or 0) > 0
	local rarityCol = UITheme.rarityColor(species.rarity)

	-- Rarity top pill
	local pill = Instance.new("Frame")
	pill.Name = "RarityPill"
	pill.AnchorPoint = Vector2.new(0.5, 0)
	pill.Position = UDim2.new(0.5, 0, 0, 12)
	pill.Size = UDim2.new(1, -28, 0, 30)
	pill.BackgroundColor3 = if discovered then rarityCol else Color3.fromRGB(36, 58, 102)
	pill.BorderSizePixel = 0
	pill.Parent = detailFrame
	UITheme.corner(pill, 10)
	local pLabel = UITheme.label(pill, "Text", species.rarity:upper(), 16, UITheme.WHITE, 2)
	pLabel.Size = UDim2.fromScale(1, 1)

	-- Large 3D preview frame
	local stage = Instance.new("Frame")
	stage.Name = "Stage"
	stage.Position = UDim2.fromOffset(14, 46)
	stage.Size = UDim2.new(1, -28, 0, 118)
	stage.BackgroundColor3 = Color3.fromRGB(14, 30, 68)
	stage.BackgroundTransparency = 0.25
	stage.BorderSizePixel = 0
	stage.Parent = detailFrame
	UITheme.corner(stage, 14)
	local stStroke = Instance.new("UIStroke")
	stStroke.Color = if discovered then rarityCol else Color3.fromRGB(64, 110, 175)
	stStroke.Thickness = 2
	stStroke.Parent = stage
	detailSpin = mountPreview(stage, sid, discovered, true)

	-- Name
	local title = UITheme.label(detailFrame, "Name", if discovered then species.name else "??? (Undiscovered)", 21, UITheme.WHITE, 2.4)
	title.Position = UDim2.fromOffset(12, 168)
	title.Size = UDim2.new(1, -24, 0, 24)
	title.TextScaled = true
	local tCap = Instance.new("UITextSizeConstraint")
	tCap.MaxTextSize = 21
	tCap.Parent = title

	-- Native zone & availability
	local nativeId = IndexConfig.NativeZone[sid] or selectedZone
	local nativeZone = ZoneConfig.get(nativeId)
	local zoneNames: { string } = {}
	for _, zid in ipairs(IndexConfig.SpeciesZones[sid] or {}) do
		local z = ZoneConfig.get(zid)
		if z then
			table.insert(zoneNames, z.name)
		end
	end
	local nativeText = UITheme.label(detailFrame, "Native", `Native: {if nativeZone then nativeZone.name else nativeId}`, 14, Color3.fromRGB(150, 232, 255), 1.6)
	nativeText.Position = UDim2.fromOffset(12, 194)
	nativeText.Size = UDim2.new(1, -24, 0, 18)

	local foundIn = UITheme.label(detailFrame, "FoundIn", `Found in: {table.concat(zoneNames, ", ")}`, 12, Color3.fromRGB(190, 218, 250), 1.2)
	foundIn.Position = UDim2.fromOffset(12, 213)
	foundIn.Size = UDim2.new(1, -24, 0, 26)
	foundIn.TextWrapped = true
	foundIn.TextYAlignment = Enum.TextYAlignment.Top

	-- Stats box
	local stats = Instance.new("Frame")
	stats.Name = "Stats"
	stats.Position = UDim2.fromOffset(14, 242)
	stats.Size = UDim2.new(1, -28, 0, 48)
	stats.BackgroundColor3 = Color3.fromRGB(14, 30, 68)
	stats.BackgroundTransparency = 0.3
	stats.BorderSizePixel = 0
	stats.Parent = detailFrame
	UITheme.corner(stats, 10)

	local bestWeightStr = if discovered and entry and entry.maxWeight > 0
		then Format.weight(entry.maxWeight)
		elseif discovered then "Recorded on next catch"
		else "Locked"
	local wLabel = UITheme.label(stats, "BestWeight", `Largest Weight: {bestWeightStr}`, 14, Color3.fromRGB(255, 228, 120), 1.6)
	wLabel.Position = UDim2.fromOffset(10, 4)
	wLabel.Size = UDim2.new(1, -20, 0, 20)
	wLabel.TextXAlignment = Enum.TextXAlignment.Left

	local countStr = if discovered and entry then tostring(entry.count) else "0"
	local cLabel = UITheme.label(stats, "Count", `Times Discovered: {countStr}`, 14, UITheme.WHITE, 1.6)
	cLabel.Position = UDim2.fromOffset(10, 24)
	cLabel.Size = UDim2.new(1, -20, 0, 20)
	cLabel.TextXAlignment = Enum.TextXAlignment.Left

	-- Mutations section
	local mHead = UITheme.label(detailFrame, "MutHead", "DISCOVERED MUTATIONS", 12, Color3.fromRGB(165, 224, 255), 1.4)
	mHead.Position = UDim2.fromOffset(14, 294)
	mHead.Size = UDim2.new(1, -28, 0, 16)
	mHead.TextXAlignment = Enum.TextXAlignment.Left

	local mutRow = Instance.new("Frame")
	mutRow.Name = "Mutations"
	mutRow.BackgroundTransparency = 1
	mutRow.Position = UDim2.fromOffset(14, 313)
	mutRow.Size = UDim2.new(1, -28, 0, 32)
	mutRow.Parent = detailFrame

	local ml = Instance.new("UIListLayout")
	ml.FillDirection = Enum.FillDirection.Horizontal
	ml.SortOrder = Enum.SortOrder.LayoutOrder
	ml.Padding = UDim.new(0, 6)
	ml.HorizontalAlignment = Enum.HorizontalAlignment.Center
	ml.Parent = mutRow

	for mIdx, mut in ipairs(AnimalConfig.Mutations) do
		local hasMut = discovered and entry ~= nil and entry.mutations ~= nil and entry.mutations[mut.id] == true
		local chip = Instance.new("Frame")
		chip.Name = mut.id
		chip.LayoutOrder = mIdx
		chip.Size = UDim2.fromOffset(64, 30)
		local col = if mut.id == "Normal"
			then Color3.fromRGB(90, 175, 235)
			else (Palette.Mutation[mut.id] or Color3.fromRGB(200, 160, 255))
		chip.BackgroundColor3 = if hasMut then col else Color3.fromRGB(20, 34, 66)
		chip.BackgroundTransparency = if hasMut then 0.1 else 0.45
		chip.BorderSizePixel = 0
		chip.Parent = mutRow
		UITheme.corner(chip, 8)
		local cs = Instance.new("UIStroke")
		cs.Color = if hasMut then Color3.new(1, 1, 1) else Color3.fromRGB(58, 86, 136)
		cs.Thickness = if hasMut then 1.8 else 1.2
		cs.Parent = chip
		local cl = UITheme.label(chip, "Label", if hasMut then mut.name else "???", 12, if hasMut then UITheme.WHITE else Color3.fromRGB(120, 145, 190), 1.4)
		cl.Size = UDim2.fromScale(1, 1)
	end
end

local function refreshAll()
	if not isOpen then
		return
	end
	clearSpins()

	local records = if currentProfile then currentProfile.indexRecords else nil
	local claimed = if currentProfile then currentProfile.claimedIndexMilestones else nil

	-- 1. Overall progress header
	local totalFound, totalSpecies = IndexConfig.countTotalDiscovered(records)
	local pct = if totalSpecies > 0 then math.floor((totalFound / totalSpecies) * 100 + 0.5) else 0
	overallLabel.Text = `Overall Collection: {totalFound} / {totalSpecies} Species ({pct}%)`
	TweenService:Create(overallFill, TweenInfo.new(0.25, Enum.EasingStyle.Quad), {
		Size = UDim2.fromScale(if totalSpecies > 0 then math.clamp(totalFound / totalSpecies, 0, 1) else 0, 1),
	}):Play()

	-- 2. Zone Tabs
	for _, c in ipairs(zoneTabsFrame:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	for i, zid in ipairs(ZoneConfig.Order) do
		local zone = ZoneConfig.get(zid)
		if not zone then continue end
		local found, total = IndexConfig.countDiscoveredInZone(zid, records)
		local active = selectedZone == zid

		-- Check if any milestone in this zone is claimable
		local hasReady = false
		for _, m in ipairs(IndexConfig.MilestonesByZone[zid] or {}) do
			if not (claimed and claimed[m.id]) and found >= m.required then
				hasReady = true
				break
			end
		end

		local tab = Instance.new("TextButton")
		tab.Name = "Tab_" .. zid
		tab.LayoutOrder = i
		tab.Size = UDim2.fromOffset(214, 40)
		tab.BackgroundColor3 = if active then Color3.fromRGB(48, 152, 238) else Color3.fromRGB(22, 48, 102)
		tab.AutoButtonColor = true
		tab.Text = ""
		tab.BorderSizePixel = 0
		tab.Parent = zoneTabsFrame
		UITheme.corner(tab, 12)
		local ts = Instance.new("UIStroke")
		ts.Color = if active then Color3.fromRGB(165, 240, 255) else Color3.fromRGB(64, 118, 195)
		ts.Thickness = if active then 2.6 else 1.5
		ts.Parent = tab

		local lbl = UITheme.label(tab, "Label", `{zone.name}  {found}/{total}`, 15, UITheme.WHITE, 1.8)
		lbl.Size = UDim2.new(1, -16, 1, 0)
		lbl.Position = UDim2.fromOffset(8, 0)
		lbl.TextScaled = true
		local cap = Instance.new("UITextSizeConstraint")
		cap.MaxTextSize = 15
		cap.Parent = lbl

		if hasReady then
			local dot = Instance.new("Frame")
			dot.Name = "ReadyDot"
			dot.AnchorPoint = Vector2.new(1, 0)
			dot.Position = UDim2.new(1, -4, 0, -4)
			dot.Size = UDim2.fromOffset(14, 14)
			dot.BackgroundColor3 = Color3.fromRGB(255, 212, 64)
			dot.BorderSizePixel = 0
			dot.Parent = tab
			UITheme.corner(dot, 7)
			local ds = Instance.new("UIStroke")
			ds.Color = Color3.fromRGB(90, 46, 0)
			ds.Thickness = 2
			ds.Parent = dot
		end

		tab.Activated:Connect(function()
			if selectedZone ~= zid then
				selectedZone = zid
				local pool = IndexConfig.ZoneSpecies[zid] or {}
				selectedSpecies = pool[1]
				Juice.sound("Pop", { speed = 1.15, volume = 0.5 })
				refreshAll()
			end
		end)
	end

	-- 3. Zone Progress & Milestones
	local zObj = ZoneConfig.get(selectedZone)
	local zFound, zTotal = IndexConfig.countDiscoveredInZone(selectedZone, records)
	zoneProgressLabel.Text = `{if zObj then zObj.name else selectedZone} — {zFound}/{zTotal} species discovered`

	for _, c in ipairs(milestonesFrame:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	for idx, m in ipairs(IndexConfig.MilestonesByZone[selectedZone] or {}) do
		local isClaimed = claimed ~= nil and claimed[m.id] == true
		local isReady = not isClaimed and zFound >= m.required

		local card = Instance.new("Frame")
		card.Name = "Milestone_" .. m.id
		card.LayoutOrder = idx
		card.Size = UDim2.fromOffset(440, 48)
		card.BackgroundColor3 = if isReady then Color3.fromRGB(28, 86, 128) else Color3.fromRGB(16, 36, 82)
		card.BorderSizePixel = 0
		card.Parent = milestonesFrame
		UITheme.corner(card, 12)
		local ms = Instance.new("UIStroke")
		ms.Color = if isReady then Color3.fromRGB(255, 220, 90) elseif isClaimed then Color3.fromRGB(90, 210, 130) else Color3.fromRGB(64, 118, 195)
		ms.Thickness = if isReady then 2.4 else 1.4
		ms.Parent = card

		local mTitle = UITheme.label(card, "Title", m.title, 14, UITheme.WHITE, 1.6)
		mTitle.TextXAlignment = Enum.TextXAlignment.Left
		mTitle.Position = UDim2.fromOffset(12, 4)
		mTitle.Size = UDim2.new(1, -138, 0, 20)

		local mSub = UITheme.label(card, "Reward", `Reward: {m.rewardTokens} Frost Tokens`, 13, Color3.fromRGB(150, 236, 255), 1.4)
		mSub.TextXAlignment = Enum.TextXAlignment.Left
		mSub.Position = UDim2.fromOffset(12, 24)
		mSub.Size = UDim2.new(1, -138, 0, 18)

		if isReady then
			local claimBtn = UITheme.glossy(card, "Claim", `CLAIM +{m.rewardTokens}`, "Green", UDim2.fromOffset(118, 34), 15)
			claimBtn.AnchorPoint = Vector2.new(1, 0.5)
			claimBtn.Position = UDim2.new(1, -8, 0.5, 0)
			claimBtn.Activated:Connect(function()
				local remotes = ReplicatedStorage:WaitForChild("Remotes")
				;(remotes:WaitForChild("ClaimIndexMilestone") :: RemoteEvent):FireServer(m.id)
				Juice.sound("Chime", { speed = 1.2, volume = 0.8 })
			end)
		else
			local statusBadge = Instance.new("Frame")
			statusBadge.Name = "Status"
			statusBadge.AnchorPoint = Vector2.new(1, 0.5)
			statusBadge.Position = UDim2.new(1, -8, 0.5, 0)
			statusBadge.Size = UDim2.fromOffset(106, 30)
			statusBadge.BackgroundColor3 = if isClaimed then Color3.fromRGB(36, 128, 76) else Color3.fromRGB(28, 52, 98)
			statusBadge.BorderSizePixel = 0
			statusBadge.Parent = card
			UITheme.corner(statusBadge, 8)
			local sl = UITheme.label(statusBadge, "Text", if isClaimed then "CLAIMED" else `{zFound}/{m.required}`, 14, if isClaimed then Color3.fromRGB(190, 255, 205) else Color3.fromRGB(185, 210, 245), 1.6)
			sl.Size = UDim2.fromScale(1, 1)
		end
	end

	-- 4. Species Grid
	for _, c in ipairs(gridScroll:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end

	local pool = IndexConfig.ZoneSpecies[selectedZone] or {}
	local validSel = false
	for _, sid in ipairs(pool) do
		if sid == selectedSpecies then
			validSel = true
			break
		end
	end
	if not validSel then
		selectedSpecies = pool[1]
	end

	for i, sid in ipairs(pool) do
		local species = AnimalConfig.get(sid)
		if not species then continue end
		local entry = if records then records[sid] else nil
		local discovered = entry ~= nil and (entry.count or 0) > 0
		local isSelected = selectedSpecies == sid
		local rarityCol = UITheme.rarityColor(species.rarity)

		local cell = Instance.new("TextButton")
		cell.Name = "Species_" .. sid
		cell.LayoutOrder = i
		cell.BackgroundColor3 = if discovered then Color3.fromRGB(24, 52, 108) else Color3.fromRGB(14, 26, 56)
		cell.AutoButtonColor = true
		cell.Text = ""
		cell.BorderSizePixel = 0
		cell.Parent = gridScroll
		UITheme.corner(cell, 14)

		local stroke = Instance.new("UIStroke")
		stroke.Color = if isSelected then Color3.fromRGB(255, 230, 110) elseif discovered then rarityCol else Color3.fromRGB(52, 82, 135)
		stroke.Thickness = if isSelected then 3.2 else 2
		stroke.Parent = cell

		-- Preview viewport
		local vpHolder = Instance.new("Frame")
		vpHolder.Name = "VPHolder"
		vpHolder.BackgroundTransparency = 1
		vpHolder.Position = UDim2.fromOffset(6, 4)
		vpHolder.Size = UDim2.new(1, -12, 0, 82)
		vpHolder.Parent = cell
		mountPreview(vpHolder, sid, discovered, false)

		-- Name
		local nameL = UITheme.label(cell, "Name", if discovered then species.name else "???", 14, if discovered then UITheme.WHITE else Color3.fromRGB(130, 155, 195), 1.8)
		nameL.Position = UDim2.fromOffset(6, 86)
		nameL.Size = UDim2.new(1, -12, 0, 20)
		nameL.TextScaled = true
		local nCap = Instance.new("UITextSizeConstraint")
		nCap.MaxTextSize = 14
		nCap.Parent = nameL

		-- Rarity tag
		local rarL = UITheme.label(cell, "Rarity", species.rarity, 12, rarityCol, 1.4)
		rarL.Position = UDim2.fromOffset(6, 106)
		rarL.Size = UDim2.new(1, -12, 0, 16)

		-- Mutation indicator dots if discovered
		if discovered and entry and entry.mutations then
			local dots = Instance.new("Frame")
			dots.Name = "MutDots"
			dots.BackgroundTransparency = 1
			dots.Position = UDim2.fromOffset(6, 6)
			dots.Size = UDim2.fromOffset(60, 12)
			dots.Parent = cell
			local dl = Instance.new("UIListLayout")
			dl.FillDirection = Enum.FillDirection.Horizontal
			dl.Padding = UDim.new(0, 3)
			dl.Parent = dots
			for _, mut in ipairs(AnimalConfig.Mutations) do
				if mut.id ~= "Normal" and entry.mutations[mut.id] then
					local d = Instance.new("Frame")
					d.Size = UDim2.fromOffset(10, 10)
					d.BackgroundColor3 = Palette.Mutation[mut.id] or Color3.fromRGB(255, 220, 80)
					d.BorderSizePixel = 0
					d.Parent = dots
					UITheme.corner(d, 5)
				end
			end
		end

		cell.Activated:Connect(function()
			selectedSpecies = sid
			Juice.sound("Pop", { speed = 1.25, volume = 0.45 })
			refreshAll()
		end)
	end

	-- 5. Detail panel
	refreshDetail()
end

function IndexController.setProfile(view: Types.ProfileView)
	currentProfile = view
	if isOpen then
		refreshAll()
	end
end

function IndexController.start()
	gui = Instance.new("ScreenGui")
	gui.Name = "IndexWindowGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 6
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = playerGui

	local closeBtn: TextButton
	holder, body, closeBtn = UITheme.glossWindow(gui, "IndexWindow", "ANIMAL INDEX", W, H)
	closeBtn.Activated:Connect(function()
		Windows.close("Index")
	end)

	-- Top overall progress bar
	local topBar = Instance.new("Frame")
	topBar.Name = "OverallBar"
	topBar.Position = UDim2.fromOffset(16, 10)
	topBar.Size = UDim2.new(1, -32, 0, 38)
	topBar.BackgroundColor3 = Color3.fromRGB(16, 36, 80)
	topBar.BorderSizePixel = 0
	topBar.Parent = body
	UITheme.corner(topBar, 12)

	overallLabel = UITheme.label(topBar, "Label", "Overall Collection: 0 / 20 Species (0%)", 17, UITheme.WHITE, 2)
	overallLabel.TextXAlignment = Enum.TextXAlignment.Left
	overallLabel.Position = UDim2.fromOffset(14, 0)
	overallLabel.Size = UDim2.new(0.48, 0, 1, 0)

	local oTrack = Instance.new("Frame")
	oTrack.Name = "Track"
	oTrack.AnchorPoint = Vector2.new(1, 0.5)
	oTrack.Position = UDim2.new(1, -14, 0.5, 0)
	oTrack.Size = UDim2.new(0.46, 0, 0, 16)
	oTrack.BackgroundColor3 = Color3.fromRGB(10, 22, 50)
	oTrack.BorderSizePixel = 0
	oTrack.Parent = topBar
	UITheme.corner(oTrack, 8)

	overallFill = Instance.new("Frame")
	overallFill.Name = "Fill"
	overallFill.Size = UDim2.fromScale(0, 1)
	overallFill.BackgroundColor3 = Color3.fromRGB(80, 222, 255)
	overallFill.BorderSizePixel = 0
	overallFill.Parent = oTrack
	UITheme.corner(overallFill, 8)

	-- Zone tabs strip
	zoneTabsFrame = Instance.new("Frame")
	zoneTabsFrame.Name = "ZoneTabs"
	zoneTabsFrame.BackgroundTransparency = 1
	zoneTabsFrame.Position = UDim2.fromOffset(16, 54)
	zoneTabsFrame.Size = UDim2.new(1, -32, 0, 42)
	zoneTabsFrame.Parent = body
	local ztl = Instance.new("UIListLayout")
	ztl.FillDirection = Enum.FillDirection.Horizontal
	ztl.SortOrder = Enum.SortOrder.LayoutOrder
	ztl.Padding = UDim.new(0, 10)
	ztl.HorizontalAlignment = Enum.HorizontalAlignment.Center
	ztl.Parent = zoneTabsFrame

	-- Zone progress label
	zoneProgressLabel = UITheme.label(body, "ZoneProgress", "Snowy Meadow — 0/13 species discovered", 18, Color3.fromRGB(165, 240, 255), 2)
	zoneProgressLabel.TextXAlignment = Enum.TextXAlignment.Left
	zoneProgressLabel.Position = UDim2.fromOffset(18, 100)
	zoneProgressLabel.Size = UDim2.new(1, -36, 0, 24)

	-- Milestones strip
	milestonesFrame = Instance.new("Frame")
	milestonesFrame.Name = "Milestones"
	milestonesFrame.BackgroundTransparency = 1
	milestonesFrame.Position = UDim2.fromOffset(16, 126)
	milestonesFrame.Size = UDim2.new(1, -32, 0, 50)
	milestonesFrame.Parent = body
	local mll = Instance.new("UIListLayout")
	mll.FillDirection = Enum.FillDirection.Horizontal
	mll.SortOrder = Enum.SortOrder.LayoutOrder
	mll.Padding = UDim.new(0, 12)
	mll.HorizontalAlignment = Enum.HorizontalAlignment.Center
	mll.Parent = milestonesFrame

	-- Main split: Species Grid (left) + Detail Inspector (right)
	gridScroll = Instance.new("ScrollingFrame")
	gridScroll.Name = "SpeciesGrid"
	gridScroll.Position = UDim2.fromOffset(16, 184)
	gridScroll.Size = UDim2.new(1, -342, 1, -198)
	gridScroll.BackgroundColor3 = Color3.fromRGB(12, 26, 62)
	gridScroll.BackgroundTransparency = 0.25
	gridScroll.BorderSizePixel = 0
	gridScroll.ScrollBarThickness = 6
	gridScroll.ScrollBarImageColor3 = Color3.fromRGB(120, 224, 255)
	gridScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	gridScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	gridScroll.Parent = body
	UITheme.corner(gridScroll, 14)

	local gp = Instance.new("UIPadding")
	gp.PaddingTop = UDim.new(0, 10)
	gp.PaddingBottom = UDim.new(0, 10)
	gp.PaddingLeft = UDim.new(0, 10)
	gp.PaddingRight = UDim.new(0, 10)
	gp.Parent = gridScroll

	local gl = Instance.new("UIGridLayout")
	gl.CellSize = UDim2.fromOffset(132, 128)
	gl.CellPadding = UDim2.fromOffset(10, 10)
	gl.SortOrder = Enum.SortOrder.LayoutOrder
	gl.Parent = gridScroll

	detailFrame = Instance.new("Frame")
	detailFrame.Name = "DetailPanel"
	detailFrame.AnchorPoint = Vector2.new(1, 0)
	detailFrame.Position = UDim2.new(1, -16, 0, 184)
	detailFrame.Size = UDim2.new(0, 314, 1, -198)
	detailFrame.BackgroundColor3 = Color3.fromRGB(16, 36, 80)
	detailFrame.BackgroundTransparency = 0.15
	detailFrame.BorderSizePixel = 0
	detailFrame.Parent = body
	UITheme.corner(detailFrame, 14)
	local ds = Instance.new("UIStroke")
	ds.Color = Color3.fromRGB(92, 184, 248)
	ds.Thickness = 2
	ds.Parent = detailFrame

	Windows.register("Index", function()
		isOpen = true
		gui.Enabled = true
		refreshAll()
	end, function()
		isOpen = false
		gui.Enabled = false
		clearSpins()
		clearDetailSpin()
	end)
end

return IndexController
