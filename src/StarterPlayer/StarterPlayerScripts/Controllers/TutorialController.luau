--!strict
-- TutorialController
-- Client-side interactive first-time player experience:
--   - Animated enchanted-ice Welcome overlay (dynamic game title)
--   - Upper-center Objective HUD with checkmark flash, platform hints & Skip
--   - Responsive contextual UI highlight + animated pointer (adapts to any viewport)
--   - Reserved beginner ice highlight & GuidanceTrail integration
--   - Passive income highlight, progression preview & completion celebration
--   - Unobtrusive Replay Guide button once completed (zero duplicate rewards)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TutorialConfig = require(Shared.Config.TutorialConfig)
local Types = require(Shared.Types)

local UITheme = require(script.Parent.UITheme)
local GuidanceTrail = require(script.Parent.GuidanceTrail)
local Windows = require(script.Parent.Windows)

local TutorialController = {}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")

type StatePayload = {
	step: string,
	completed: boolean,
	replay: boolean,
	iceUid: string?,
	icePos: Vector3?,
	animalUid: string?,
}

local state: StatePayload = {
	step = "Completed",
	completed = true,
	replay = false,
}
local profile: Types.ProfileView? = nil

-- UI elements
local gui: ScreenGui
local welcomeHolder: Frame
local objHolder: Frame
local objIcon: ImageLabel
local objTitle: TextLabel
local objText: TextLabel
local objCounter: TextLabel
local objActionBtn: TextButton
local objActionLabel: TextLabel
local objCheck: Frame
local objSkipBtn: TextButton
local completeBanner: Frame
local completeSub: TextLabel
local replayBtn: TextButton

-- Contextual UI highlight overlay (tracks any GuiObject dynamically)
local hlBox: Frame
local hlStroke: UIStroke
local hlPointer: TextLabel
local hlTarget: GuiObject? = nil
local hlSide: string = "right" -- "right" | "left" | "top" | "bottom"

-- World highlight on the reserved beginner ice deposit
local iceHighlight: Highlight? = nil

-- Throttled state tracking
local sentArrivedIce = false
local sentArrivedSanctuary = false
local sentRevealClosed = false
local revealSawOpen = false
local lastCheckAt = 0

---------------------------------------------------------------------------
-- Sound helpers (subtle, welcoming, safe if audio fails)
---------------------------------------------------------------------------
local function playChime(pitch: number, volume: number?)
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://9119713951" -- crisp soft chime
	s.Volume = volume or 0.45
	s.PlaybackSpeed = pitch
	s.Parent = SoundService
	s:Play()
	s.Ended:Connect(function()
		s:Destroy()
	end)
	task.delay(3, function()
		if s.Parent then
			s:Destroy()
		end
	end)
end

local function sendAction(action: string, arg: any?)
	local ev = remotes:FindFirstChild("TutorialAction")
	if ev and ev:IsA("RemoteEvent") then
		ev:FireServer(action, arg)
	end
end

---------------------------------------------------------------------------
-- Target finders
---------------------------------------------------------------------------
local function findReservedIce(): Model?
	local activeIce = Workspace:FindFirstChild("ActiveIce")
	if not activeIce then
		return nil
	end
	if state.iceUid then
		for _, m in ipairs(activeIce:GetChildren()) do
			if m:IsA("Model") and m:GetAttribute("Uid") == state.iceUid and m:GetAttribute("Alive") == true then
				return m
			end
		end
	end
	for _, m in ipairs(activeIce:GetChildren()) do
		if m:IsA("Model") and m:GetAttribute("ReservedFor") == player.UserId and m:GetAttribute("Alive") == true then
			return m
		end
	end
	return nil
end

local function myPlot(): Model?
	local idx = if profile then profile.plotIndex else 0
	if idx <= 0 then
		return nil
	end
	local map = Workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("SanctuaryPlots")
	local plot = plots and plots:FindFirstChild(`Plot_{idx}`)
	return if plot and plot:IsA("Model") then plot else nil
end

local function firstFreeSlotPad(): BasePart?
	local plot = myPlot()
	if not plot then
		return nil
	end
	local slots = plot:FindFirstChild("Slots")
	if not slots then
		return nil
	end
	local nextIndex = if profile then (#profile.sanctuary + 1) else 1
	local pad = slots:FindFirstChild(`Slot_{nextIndex}`)
	if pad and pad:IsA("BasePart") then
		return pad
	end
	local first = slots:FindFirstChild("Slot_1")
	return if first and first:IsA("BasePart") then first else nil
end

local function isHoldingMelter(): boolean
	local char = player.Character
	if not char then
		return false
	end
	local tool = char:FindFirstChildOfClass("Tool")
	return tool ~= nil and tool:GetAttribute("ToolId") ~= nil
end

local function findHudButton(name: string): GuiObject?
	local hud = playerGui:FindFirstChild("HUD")
	local tl = hud and hud:FindFirstChild("TopLeft")
	local b = tl and tl:FindFirstChild(name)
	return if b and b:IsA("GuiObject") then b else nil
end

local function findBagEquipButton(): GuiObject?
	local bag = playerGui:FindFirstChild("Bag")
	if not bag then
		return nil
	end
	local win = bag:FindFirstChild("BagWindow")
	if not win or not (win :: GuiObject).Visible then
		return nil
	end
	local eq = win:FindFirstChild("Equip", true)
	return if eq and eq:IsA("GuiObject") then eq else nil
end

---------------------------------------------------------------------------
-- Ice Highlight (under CurrentCamera for zero hover stutter)
---------------------------------------------------------------------------
local function clearIceHighlight()
	if iceHighlight then
		iceHighlight:Destroy()
		iceHighlight = nil
	end
end

local function updateIceHighlight(target: Model?)
	if not target then
		clearIceHighlight()
		return
	end
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	if not iceHighlight or iceHighlight.Parent ~= cam then
		clearIceHighlight()
		local hl = Instance.new("Highlight")
		hl.Name = "TutorialIceHighlight"
		hl.FillColor = Color3.fromRGB(80, 236, 255)
		hl.FillTransparency = 0.72
		hl.OutlineColor = Color3.fromRGB(190, 250, 255)
		hl.OutlineTransparency = 0.05
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Parent = cam
		iceHighlight = hl
	end
	if iceHighlight then
		iceHighlight.Adornee = target
	end
end

---------------------------------------------------------------------------
-- Contextual UI Highlighter (tracks AbsolutePosition/Size dynamically)
---------------------------------------------------------------------------
local function setUiHighlight(target: GuiObject?, side: string?)
	hlTarget = target
	hlSide = side or "right"
	if not target then
		hlBox.Visible = false
		hlPointer.Visible = false
	end
end

local function updateUiHighlight(now: number)
	local t = hlTarget
	if not t or not t.Parent or not t.Visible then
		hlBox.Visible = false
		hlPointer.Visible = false
		return
	end
	-- Check ancestors are visible
	local cur: Instance? = t.Parent
	while cur and cur ~= playerGui do
		if cur:IsA("GuiObject") and not cur.Visible then
			hlBox.Visible = false
			hlPointer.Visible = false
			return
		elseif cur:IsA("ScreenGui") and not cur.Enabled then
			hlBox.Visible = false
			hlPointer.Visible = false
			return
		end
		cur = cur.Parent
	end

	local pos = t.AbsolutePosition
	local sz = t.AbsoluteSize
	if sz.X < 2 or sz.Y < 2 then
		hlBox.Visible = false
		hlPointer.Visible = false
		return
	end

	local pulse = 0.5 + 0.5 * math.sin(now * 6.5)
	local pad = 5 + pulse * 3
	hlBox.Visible = true
	hlBox.Position = UDim2.fromOffset(pos.X - pad, pos.Y - pad)
	hlBox.Size = UDim2.fromOffset(sz.X + pad * 2, sz.Y + pad * 2)
	hlStroke.Thickness = 3.5 + pulse * 2
	hlStroke.Color = Color3.fromRGB(255, 224, 68):Lerp(Color3.fromRGB(72, 240, 255), pulse)

	local bob = math.sin(now * 7.5) * 7
	hlPointer.Visible = true
	if hlSide == "right" then
		hlPointer.Text = "◀"
		hlPointer.Position = UDim2.fromOffset(pos.X + sz.X + 12 + bob, pos.Y + sz.Y / 2 - 20)
	elseif hlSide == "left" then
		hlPointer.Text = "▶"
		hlPointer.Position = UDim2.fromOffset(pos.X - 48 - bob, pos.Y + sz.Y / 2 - 20)
	elseif hlSide == "top" then
		hlPointer.Text = "▼"
		hlPointer.Position = UDim2.fromOffset(pos.X + sz.X / 2 - 20, pos.Y - 46 - bob)
	else
		hlPointer.Text = "▲"
		hlPointer.Position = UDim2.fromOffset(pos.X + sz.X / 2 - 20, pos.Y + sz.Y + 10 + bob)
	end
end

---------------------------------------------------------------------------
-- Platform-appropriate Melt instruction
---------------------------------------------------------------------------
local function meltInstruction(): string
	local pref = UserInputService.PreferredInput
	local holding = isHoldingMelter()
	if holding then
		if pref == Enum.PreferredInput.Touch then
			return "Hold MELT while facing the glowing ice!"
		elseif pref == Enum.PreferredInput.Gamepad then
			return "Hold RT to melt the glowing ice!"
		end
		return "Hold Left Click on the glowing ice to melt it!"
	end
	if pref == Enum.PreferredInput.Touch then
		return "Tap your melter in the hotbar, then hold MELT!"
	elseif pref == Enum.PreferredInput.Gamepad then
		return "Press RB to equip your melter, then hold RT!"
	end
	return "Press 1 to equip your melter, then hold Left Click!"
end

---------------------------------------------------------------------------
-- Completion celebration & step checkmark flash
---------------------------------------------------------------------------
local function flashCheckmark()
	playChime(1.22, 0.4)
	objCheck.Visible = true
	local s = objCheck:FindFirstChildOfClass("UIScale")
	if s then
		s.Scale = 0.4
		TweenService:Create(s, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	task.delay(0.65, function()
		if objCheck then
			objCheck.Visible = false
		end
	end)
end

local function showCompletionBanner(wasReplay: boolean)
	playChime(1.38, 0.55)
	if wasReplay then
		completeSub.Text = "Melt ice, discover rare animals, and explore new zones!"
	else
		completeSub.Text = `Melt ice, discover rare animals, and explore new zones! (+{TutorialConfig.COMPLETION_REWARD_COINS} Bonus Coins)`
	end
	completeBanner.Visible = true
	local s = completeBanner:FindFirstChildOfClass("UIScale")
	if s then
		s.Scale = 0.78
		TweenService:Create(s, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	task.delay(4.8, function()
		if completeBanner and completeBanner.Visible then
			local out = TweenService:Create(s :: UIScale, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0.82 })
			out:Play()
			out.Completed:Wait()
			completeBanner.Visible = false
		end
	end)
end

---------------------------------------------------------------------------
-- Apply current step to UI, GuidanceTrail & Highlights
---------------------------------------------------------------------------
local function applyStep(prevStep: string?)
	local step = state.step
	local active = not state.completed and step ~= "Completed"

	-- Replay button appears cleanly once tutorial is finished
	replayBtn.Visible = not active

	if prevStep and prevStep ~= step and prevStep ~= "Welcome" and prevStep ~= "Completed" and step ~= "Welcome" then
		flashCheckmark()
	end

	-- Clear step-specific guidance before applying new step
	GuidanceTrail.clear()
	setUiHighlight(nil)
	clearIceHighlight()
	objActionBtn.Visible = false

	if not active then
		welcomeHolder.Visible = false
		objHolder.Visible = false
		return
	end

	if step == "Welcome" then
		objHolder.Visible = false
		welcomeHolder.Visible = true
		UITheme.popIn(welcomeHolder)
		playChime(1.05, 0.45)
		return
	end

	welcomeHolder.Visible = false
	objHolder.Visible = true

	local meta = TutorialConfig.META[step]
	if meta then
		objTitle.Text = meta.title
		objText.Text = if step == "MeltFirstIce" then meltInstruction() else meta.instruction
		objCounter.Text = `{meta.index} / {meta.total}`
		objIcon.Image = UITheme.ICONS[meta.icon] or UITheme.ICONS.Bag
	end

	if step == "NavigateToIce" then
		sentArrivedIce = false
		local ice = findReservedIce()
		local dest: any = ice or state.icePos or TutorialConfig.TUTORIAL_ICE.basePosition
		GuidanceTrail.setTarget(dest, {
			waypoints = TutorialConfig.MEADOW_ROUTE,
			arrivalRadius = 8,
		})
		if ice then
			updateIceHighlight(ice)
		end
	elseif step == "MeltFirstIce" then
		local ice = findReservedIce()
		if ice then
			updateIceHighlight(ice)
			GuidanceTrail.setTarget(ice, { arrivalRadius = 9 })
		end
	elseif step == "DiscoverFirstAnimal" then
		sentRevealClosed = false
		revealSawOpen = false
		objTitle.Text = "You discovered your first animal!"
		objText.Text = "Animals earn coins for you when placed in your Sanctuary."
	elseif step == "EquipAnimal" then
		-- Highlight Bag button until Bag opens, then highlight Equip button inside Bag!
		local eqBtn = findBagEquipButton()
		if eqBtn then
			setUiHighlight(eqBtn, "top")
		else
			setUiHighlight(findHudButton("BagButton"), "right")
		end
	elseif step == "VisitSanctuary" then
		sentArrivedSanctuary = false
		setUiHighlight(findHudButton("SanctuaryButton"), "right")
	elseif step == "PlaceAnimal" then
		local pad = firstFreeSlotPad()
		if pad then
			GuidanceTrail.setTarget(pad, { usePathfinding = true, arrivalRadius = 5 })
		end
	elseif step == "GenerateFirstIncome" then
		setUiHighlight(findHudButton("Coins"), "right")
	elseif step == "IntroduceProgression" then
		setUiHighlight(findHudButton("ShopButton"), "right")
		objActionBtn.Visible = true
		objActionLabel.Text = "Got It!"
	end
end

---------------------------------------------------------------------------
-- Live frame loop (contextual highlights, proximity checks, reveal close)
---------------------------------------------------------------------------
local function onRenderStepped()
	local now = os.clock()
	updateUiHighlight(now)

	if state.completed or state.step == "Completed" or state.step == "Welcome" then
		return
	end
	if now - lastCheckAt < 0.2 then
		return
	end
	lastCheckAt = now

	local step = state.step
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?

	if step == "NavigateToIce" then
		local ice = findReservedIce()
		if ice then
			updateIceHighlight(ice)
		end
		local pos = if ice and ice.PrimaryPart then ice.PrimaryPart.Position else (state.icePos or TutorialConfig.TUTORIAL_ICE.basePosition)
		if root and not sentArrivedIce and (root.Position - pos).Magnitude <= TutorialConfig.TUTORIAL_ICE.approachDistance then
			sentArrivedIce = true
			sendAction("arrivedIce")
		end
	elseif step == "MeltFirstIce" then
		objText.Text = meltInstruction()
		local ice = findReservedIce()
		if ice then
			updateIceHighlight(ice)
		end
	elseif step == "DiscoverFirstAnimal" then
		local revealGui = playerGui:FindFirstChild("AnimalReveal")
		local cardOpen = revealGui ~= nil and revealGui:FindFirstChild("Card") ~= nil
		if cardOpen then
			revealSawOpen = true
		elseif revealSawOpen and not sentRevealClosed then
			sentRevealClosed = true
			sendAction("revealClosed")
		end
		-- Also advance immediately if player opens Bag early
		if Windows.current() == "Bag" and not sentRevealClosed then
			sentRevealClosed = true
			sendAction("revealClosed")
		end
	elseif step == "EquipAnimal" then
		local eqBtn = findBagEquipButton()
		if eqBtn then
			if hlTarget ~= eqBtn then
				setUiHighlight(eqBtn, "top")
			end
		else
			local bagBtn = findHudButton("BagButton")
			if hlTarget ~= bagBtn then
				setUiHighlight(bagBtn, "right")
			end
		end
	elseif step == "VisitSanctuary" then
		local plot = myPlot()
		if root and plot and plot.PrimaryPart and not sentArrivedSanctuary then
			if (root.Position - plot.PrimaryPart.Position).Magnitude <= 42 then
				sentArrivedSanctuary = true
				sendAction("arrivedSanctuary")
			end
		end
	elseif step == "PlaceAnimal" then
		if not GuidanceTrail.isActive() then
			local pad = firstFreeSlotPad()
			if pad then
				GuidanceTrail.setTarget(pad, { usePathfinding = true, arrivalRadius = 5 })
			end
		end
	elseif step == "IntroduceProgression" then
		if Windows.current() == "Shop" then
			sendAction("complete")
		end
	end
end

---------------------------------------------------------------------------
-- Build UI (matches Melt Ice saturated crystalline ice aesthetic)
---------------------------------------------------------------------------
local function buildUi()
	gui = Instance.new("ScreenGui")
	gui.Name = "Tutorial"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 25
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	-- 1. Welcome Card (clean centered crystal frame, environment visible behind!)
	welcomeHolder = Instance.new("Frame")
	welcomeHolder.Name = "WelcomeCard"
	welcomeHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	welcomeHolder.Position = UDim2.fromScale(0.5, 0.48)
	welcomeHolder.Size = UDim2.fromOffset(560, 290)
	welcomeHolder.BackgroundTransparency = 1
	welcomeHolder.Visible = false
	welcomeHolder.Parent = gui
	UITheme.fit(gui, welcomeHolder, 1080, 640, 0.62, 1.15)

	local wShell = Instance.new("Frame")
	wShell.Name = "Shell"
	wShell.Size = UDim2.fromScale(1, 1)
	wShell.BackgroundTransparency = 1
	wShell.Parent = welcomeHolder
	local wPop = Instance.new("UIScale")
	wPop.Name = "Pop"
	wPop.Parent = wShell

	local wFrame = UITheme.slice(wShell, "Frame", "Window", 240)
	local wGrad = Instance.new("UIGradient")
	wGrad.Color = UITheme.ICE_FRAME_SEQ
	wGrad.Rotation = 90
	wGrad.Parent = wFrame

	-- Frost sparkle accents on welcome frame
	for i, spot in ipairs({
		UDim2.new(0.08, 0, 0.14, 0), UDim2.new(0.92, 0, 0.16, 0),
		UDim2.new(0.12, 0, 0.82, 0), UDim2.new(0.88, 0, 0.78, 0),
	}) do
		local star = UITheme.label(wShell, `Sparkle{i}`, if i % 2 == 0 then "✦" else "✧", 22, Color3.fromRGB(186, 246, 255), 0)
		star.AnchorPoint = Vector2.new(0.5, 0.5)
		star.Position = spot
		star.Size = UDim2.fromOffset(28, 28)
		star.ZIndex = 4
		TweenService:Create(star, TweenInfo.new(1.2 + i * 0.25, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
			TextTransparency = 0.75,
		}):Play()
	end

	local wTitle = UITheme.label(wShell, "Title", `Welcome to {TutorialConfig.GAME_TITLE}!`, 40, UITheme.WHITE, 4)
	wTitle.Position = UDim2.fromOffset(24, 30)
	wTitle.Size = UDim2.new(1, -48, 0, 52)
	wTitle.TextScaled = true
	wTitle.ZIndex = 3
	local wTitleCap = Instance.new("UITextSizeConstraint")
	wTitleCap.MaxTextSize = 40
	wTitleCap.Parent = wTitle

	local wSub = UITheme.label(wShell, "Subtitle", "Discover animals hidden beneath the ice and build your own sanctuary!", 22, Color3.fromRGB(210, 244, 255), 2.2)
	wSub.Position = UDim2.fromOffset(36, 94)
	wSub.Size = UDim2.new(1, -72, 0, 68)
	wSub.TextWrapped = true
	wSub.ZIndex = 3

	local goBtn = UITheme.glossy(wShell, "LetsGo", "Let's Go!", "Green", UDim2.fromOffset(230, 60), 28)
	goBtn.AnchorPoint = Vector2.new(0.5, 1)
	goBtn.Position = UDim2.new(0.5, 0, 1, -28)
	goBtn.ZIndex = 4
	goBtn.Activated:Connect(function()
		sendAction("start")
	end)

	local wSkip = Instance.new("TextButton")
	wSkip.Name = "SkipWelcome"
	wSkip.BackgroundTransparency = 1
	wSkip.AnchorPoint = Vector2.new(1, 1)
	wSkip.Position = UDim2.new(1, -20, 1, -14)
	wSkip.Size = UDim2.fromOffset(64, 26)
	wSkip.Font = UITheme.FONT
	wSkip.Text = "Skip"
	wSkip.TextSize = 15
	wSkip.TextColor3 = Color3.fromRGB(164, 206, 244)
	wSkip.ZIndex = 5
	wSkip.Parent = wShell
	wSkip.Activated:Connect(function()
		sendAction("skip")
	end)

	-- 2. Upper-Center Objective Banner (compact, crystal ice style, mobile-safe)
	objHolder = Instance.new("Frame")
	objHolder.Name = "ObjectiveHUD"
	objHolder.AnchorPoint = Vector2.new(0.5, 0)
	objHolder.Position = UDim2.new(0.5, 0, 0, 12)
	objHolder.Size = UDim2.fromOffset(470, 88)
	objHolder.BackgroundTransparency = 1
	objHolder.Visible = false
	objHolder.Parent = gui
	UITheme.fit(gui, objHolder, 1080, 640, 0.58, 1.08)

	local oBack = UITheme.panel9(objHolder, "Back", 110)
	oBack.ImageColor3 = Color3.fromRGB(24, 124, 236)
	oBack.ZIndex = 1

	objIcon = UITheme.icon(objHolder, "Icon", UITheme.ICONS.Bag, UDim2.fromOffset(54, 54), UDim2.fromOffset(16, 17))
	objIcon.ZIndex = 3

	objTitle = UITheme.label(objHolder, "Title", "Your First Animal", 24, UITheme.WHITE, 2.6)
	objTitle.TextXAlignment = Enum.TextXAlignment.Left
	objTitle.Position = UDim2.fromOffset(80, 10)
	objTitle.Size = UDim2.new(1, -168, 0, 28)
	objTitle.TextScaled = true
	objTitle.ZIndex = 3
	local otCap = Instance.new("UITextSizeConstraint")
	otCap.MaxTextSize = 24
	otCap.Parent = objTitle

	objText = UITheme.label(objHolder, "Instruction", "Find your first frozen animal!", 17, Color3.fromRGB(204, 242, 255), 1.8)
	objText.TextXAlignment = Enum.TextXAlignment.Left
	objText.Position = UDim2.fromOffset(80, 38)
	objText.Size = UDim2.new(1, -98, 0, 38)
	objText.TextWrapped = true
	objText.ZIndex = 3

	objCounter = UITheme.label(objHolder, "Counter", "1 / 7", 15, UITheme.CYAN, 1.8)
	objCounter.AnchorPoint = Vector2.new(1, 0)
	objCounter.Position = UDim2.new(1, -56, 0, 12)
	objCounter.Size = UDim2.fromOffset(48, 22)
	objCounter.TextXAlignment = Enum.TextXAlignment.Right
	objCounter.ZIndex = 3

	objSkipBtn = Instance.new("TextButton")
	objSkipBtn.Name = "Skip"
	objSkipBtn.BackgroundTransparency = 1
	objSkipBtn.AnchorPoint = Vector2.new(1, 0)
	objSkipBtn.Position = UDim2.new(1, -12, 0, 12)
	objSkipBtn.Size = UDim2.fromOffset(40, 22)
	objSkipBtn.Font = UITheme.FONT
	objSkipBtn.Text = "Skip"
	objSkipBtn.TextSize = 14
	objSkipBtn.TextColor3 = Color3.fromRGB(168, 208, 244)
	objSkipBtn.ZIndex = 4
	objSkipBtn.Parent = objHolder
	objSkipBtn.Activated:Connect(function()
		sendAction("skip")
	end)

	-- Optional action pill below Objective Banner (used on Step 7: Got It!)
	objActionBtn, objActionLabel = UITheme.glossy(objHolder, "Action", "Got It!", "Green", UDim2.fromOffset(156, 40), 20)
	objActionBtn.AnchorPoint = Vector2.new(0.5, 0)
	objActionBtn.Position = UDim2.new(0.5, 0, 1, 8)
	objActionBtn.Visible = false
	objActionBtn.ZIndex = 5
	objActionBtn.Activated:Connect(function()
		if state.step == "IntroduceProgression" then
			sendAction("complete")
		end
	end)

	-- Green checkmark burst on objective completion
	objCheck = Instance.new("Frame")
	objCheck.Name = "Check"
	objCheck.AnchorPoint = Vector2.new(0.5, 0.5)
	objCheck.Position = UDim2.fromOffset(43, 44)
	objCheck.Size = UDim2.fromOffset(50, 50)
	objCheck.BackgroundColor3 = Color3.fromRGB(18, 218, 66)
	objCheck.BorderSizePixel = 0
	objCheck.Visible = false
	objCheck.ZIndex = 6
	objCheck.Parent = objHolder
	UITheme.corner(objCheck, 25)
	UITheme.stroke(objCheck, 3, UITheme.WHITE)
	local checkScale = Instance.new("UIScale")
	checkScale.Parent = objCheck
	local checkLbl = UITheme.label(objCheck, "Tick", "✓", 32, UITheme.WHITE, 2.5)
	checkLbl.Size = UDim2.fromScale(1, 1)
	checkLbl.ZIndex = 7

	-- 3. Completion Celebration Banner ("Your Adventure Begins!")
	completeBanner = Instance.new("Frame")
	completeBanner.Name = "CompleteBanner"
	completeBanner.AnchorPoint = Vector2.new(0.5, 0)
	completeBanner.Position = UDim2.new(0.5, 0, 0, 18)
	completeBanner.Size = UDim2.fromOffset(520, 114)
	completeBanner.BackgroundTransparency = 1
	completeBanner.Visible = false
	completeBanner.Parent = gui
	local cScale = Instance.new("UIScale")
	cScale.Parent = completeBanner

	local cFrame = UITheme.slice(completeBanner, "Frame", "Window", 180)
	local cGrad = Instance.new("UIGradient")
	cGrad.Color = UITheme.ICE_FRAME_SEQ
	cGrad.Rotation = 90
	cGrad.Parent = cFrame

	local cTitle = UITheme.label(completeBanner, "Title", "Your Adventure Begins!", 34, Color3.fromRGB(255, 236, 96), 3.4)
	cTitle.Position = UDim2.fromOffset(20, 14)
	cTitle.Size = UDim2.new(1, -40, 0, 42)
	cTitle.ZIndex = 3

	completeSub = UITheme.label(completeBanner, "Sub", "Melt ice, discover rare animals, and explore new zones!", 18, UITheme.WHITE, 2)
	completeSub.Position = UDim2.fromOffset(24, 58)
	completeSub.Size = UDim2.new(1, -48, 0, 40)
	completeSub.TextWrapped = true
	completeSub.ZIndex = 3

	-- 4. Contextual UI Highlight Ring + Bouncing Pointer
	hlBox = Instance.new("Frame")
	hlBox.Name = "HighlightRing"
	hlBox.BackgroundTransparency = 1
	hlBox.Visible = false
	hlBox.ZIndex = 30
	hlBox.Parent = gui
	UITheme.corner(hlBox, 16)
	hlStroke = UITheme.stroke(hlBox, 4, Color3.fromRGB(255, 224, 68))

	hlPointer = UITheme.label(gui, "Pointer", "◀", 38, Color3.fromRGB(255, 228, 74), 3.2)
	hlPointer.Size = UDim2.fromOffset(42, 42)
	hlPointer.Visible = false
	hlPointer.ZIndex = 31

	-- 5. Subtle Replay Guide button (bottom-left corner, unobtrusive)
	replayBtn = UITheme.glossy(gui, "ReplayGuide", "? Guide", "DarkBlue", UDim2.fromOffset(96, 36), 16)
	replayBtn.AnchorPoint = Vector2.new(0, 1)
	replayBtn.Position = UDim2.new(0, 14, 1, -14)
	replayBtn.Visible = false
	replayBtn.ZIndex = 8
	replayBtn.Activated:Connect(function()
		sendAction("replay")
	end)
end

---------------------------------------------------------------------------
-- Public API & Lifecycle
---------------------------------------------------------------------------
function TutorialController.setProfile(view: Types.ProfileView)
	profile = view
end

function TutorialController.onCoinsEarned(amount: number, reason: string?)
	if state.step == "GenerateFirstIncome" and reason == "plotIncome" and amount > 0 then
		playChime(1.32, 0.5)
	end
end

function TutorialController.start()
	buildUi()

	;(remotes:WaitForChild("TutorialState") :: RemoteEvent).OnClientEvent:Connect(function(nextState: StatePayload)
		local prev = state.step
		state = nextState
		applyStep(prev)
	end)

	;(remotes:WaitForChild("TutorialMilestone") :: RemoteEvent).OnClientEvent:Connect(function(name: string, payload: any)
		if name == "TutorialCompleted" then
			local wasReplay = type(payload) == "table" and payload.replay == true
			showCompletionBanner(wasReplay)
		end
	end)

	-- Keep GuidanceTrail & highlights intact across character respawns
	player.CharacterAdded:Connect(function()
		task.delay(0.4, function()
			if not state.completed and state.step ~= "Completed" then
				applyStep(nil)
			end
		end)
	end)

	RunService.RenderStepped:Connect(onRenderStepped)
end

return TutorialController
