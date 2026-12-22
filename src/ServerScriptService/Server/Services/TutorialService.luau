--!strict
-- TutorialService
-- Server-authoritative first-time player experience & onboarding state machine.
--
-- Owns:
--   - Per-player tutorial checkpoint persistence (through PlayerDataService)
--   - Multiplayer-safe reserved beginner ice block in Snowy Meadow
--   - Guaranteed first Arctic Fox (idempotent via firstAnimalClaimed)
--   - Event-driven step progression from IceService, SanctuaryService, Travel
--   - One-time modest completion reward (idempotent via completionRewardClaimed)
--   - Replay mode (full guidance without duplicate rewards) & Skip
--   - Onboarding funnel analytics (AnalyticsService + elapsed timing)

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TutorialConfig = require(Shared.Config.TutorialConfig)
local Types = require(Shared.Types)

local PlayerDataService = require(script.Parent.PlayerDataService)
local AnimalService = require(script.Parent.AnimalService)
local EconomyService = require(script.Parent.EconomyService)
local IceService = require(script.Parent.IceService)
local SanctuaryService = require(script.Parent.SanctuaryService)
local RemoteManager = require(script.Parent.Parent.RemoteManager)

local TutorialService = {}

type Session = {
	step: string,
	completed: boolean,
	replay: boolean,
	startedAt: number,
	stepStartedAt: number,
	iceModel: Model?,
	iceUid: string?,
	icePos: Vector3?,
	animalUid: string?,
	lastActionAt: number,
	sanctuaryVisited: boolean,
}

local sessions: { [Player]: Session } = {}
local spawnSlotCounter = 0

---------------------------------------------------------------------------
-- Analytics
---------------------------------------------------------------------------
local function logMilestone(player: Player, milestone: string, session: Session)
	local stepNum = TutorialConfig.FUNNEL_STEP[milestone]
	local elapsed = math.floor((os.clock() - session.startedAt) * 10) / 10
	if stepNum and not session.replay then
		pcall(function()
			AnalyticsService:LogOnboardingFunnelStepEvent(player, stepNum, milestone)
		end)
	end
	RemoteManager.event("TutorialMilestone"):FireClient(player, milestone, {
		elapsed = elapsed,
		replay = session.replay,
	})
end

---------------------------------------------------------------------------
-- Reserved Beginner Ice (multiplayer-safe)
---------------------------------------------------------------------------
local function destroyReservedIce(session: Session)
	if session.iceModel and session.iceModel.Parent then
		session.iceModel:Destroy()
	end
	session.iceModel = nil
	session.iceUid = nil
	session.icePos = nil
end

local function tutorialIcePosition(): Vector3
	spawnSlotCounter = (spawnSlotCounter % 8) + 1
	local base = TutorialConfig.TUTORIAL_ICE.basePosition
	local angle = ((spawnSlotCounter - 1) / 8) * math.pi * 2
	local r = if spawnSlotCounter == 1 then 0 else TutorialConfig.TUTORIAL_ICE.ringRadius
	local x = base.X + math.cos(angle) * r
	local z = base.Z + math.sin(angle) * r
	-- Raycast onto Snowy Meadow ground so the block stands flush on the snow
	local islands = Workspace:FindFirstChild("Map") and Workspace.Map:FindFirstChild("Islands")
	local y = base.Y
	if islands then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { islands }
		local hit = Workspace:Raycast(Vector3.new(x, base.Y + 20, z), Vector3.new(0, -40, 0), params)
		if hit then
			y = hit.Position.Y
		end
	end
	return Vector3.new(x, y, z)
end

local function ensureReservedIce(player: Player, session: Session)
	if session.iceModel and session.iceModel.Parent and session.iceModel:GetAttribute("Alive") == true then
		return
	end
	destroyReservedIce(session)

	local profile = PlayerDataService.get(player)
	if not profile then
		return
	end

	-- Guaranteed attractive beginner Arctic Fox (Uncommon — NEVER a Common!)
	-- Tagged with eventOrigin = "tutorialFirst" so the client plays the full
	-- cinematic egg-cracking hatch animation to hook the player in.
	local record: Types.AnimalRecord?
	if not session.replay and not profile.tutorial.firstAnimalClaimed then
		local cfg = TutorialConfig.FIRST_ANIMAL
		record = AnimalService.createGuaranteed(cfg.species, cfg.mutation, cfg.weightFraction, cfg.zone, cfg.iceType)
	else
		-- Replay mode: still never give a Common on the first tutorial block
		local nonCommon = { "ArcticFox", "Seal", "SnowyOwl" }
		local pick = nonCommon[math.random(1, #nonCommon)]
		record = AnimalService.createGuaranteed(pick, "Normal", 0.5, "SnowyMeadow", "Small")
	end
	if not record then
		return
	end
	record.eventOrigin = "tutorialFirst"

	local pos = tutorialIcePosition()
	local model = IceService.spawnReserved(player, pos, record, TutorialConfig.TUTORIAL_ICE.health)
	if model then
		session.iceModel = model
		session.iceUid = model:GetAttribute("Uid") :: string?
		session.icePos = pos
	end
end

---------------------------------------------------------------------------
-- State persistence & replication
---------------------------------------------------------------------------
local function pushState(player: Player, session: Session)
	local icePos = session.icePos
	if session.iceModel and session.iceModel.Parent and session.iceModel.PrimaryPart then
		icePos = session.iceModel.PrimaryPart.Position
	end
	RemoteManager.event("TutorialState"):FireClient(player, {
		step = session.step,
		completed = session.completed,
		replay = session.replay,
		iceUid = session.iceUid,
		icePos = icePos,
		animalUid = session.animalUid,
	})
end

local function setStep(player: Player, session: Session, nextStep: string)
	if not TutorialConfig.STEP_INDEX[nextStep] then
		return
	end
	session.step = nextStep
	session.stepStartedAt = os.clock()
	if nextStep == "Completed" then
		session.completed = true
		destroyReservedIce(session)
	end

	local profile = PlayerDataService.get(player)
	if profile and not session.replay then
		profile.tutorial.step = nextStep
		if nextStep == "Completed" then
			profile.tutorial.completed = true
		end
		PlayerDataService.replicate(player)
	end

	if nextStep == "NavigateToIce" or nextStep == "MeltFirstIce" then
		ensureReservedIce(player, session)
	end

	pushState(player, session)
end

-- Determine a valid checkpoint when a player joins/rejoins mid-tutorial.
local function resolveResumeStep(profile: Types.Profile): string
	if profile.tutorial.completed or profile.tutorial.step == "Completed" then
		return "Completed"
	end
	local saved = profile.tutorial.step
	-- If they already placed a pet in Sanctuary, jump straight to income/progression
	if #profile.sanctuary > 0 then
		if saved == "IntroduceProgression" then
			return "IntroduceProgression"
		end
		return "GenerateFirstIncome"
	end
	-- If they already have an animal in inventory, resume at EquipAnimal
	if #profile.inventory > 0 then
		if saved == "VisitSanctuary" or saved == "PlaceAnimal" then
			return "EquipAnimal" -- carried state is session-only, so re-equip first
		end
		if TutorialConfig.STEP_INDEX[saved] >= TutorialConfig.STEP_INDEX.DiscoverFirstAnimal then
			return "EquipAnimal"
		end
	end
	-- Otherwise start at Welcome (or NavigateToIce if they already dismissed Welcome)
	if saved == "NavigateToIce" or saved == "MeltFirstIce" then
		return "NavigateToIce"
	end
	return "Welcome"
end

---------------------------------------------------------------------------
-- Completion & Rewards (server-authoritative, strictly once)
---------------------------------------------------------------------------
local function finishTutorial(player: Player, session: Session, skipped: boolean)
	if session.completed and not session.replay then
		return
	end
	local profile = PlayerDataService.get(player)
	local wasReplay = session.replay
	session.completed = true
	session.replay = false
	destroyReservedIce(session)

	if profile and not wasReplay then
		profile.tutorial.completed = true
		profile.tutorial.step = "Completed"
		if not skipped and not profile.tutorial.completionRewardClaimed then
			profile.tutorial.completionRewardClaimed = true
			EconomyService.addCoins(player, TutorialConfig.COMPLETION_REWARD_COINS, "tutorialComplete")
		end
		PlayerDataService.replicate(player)
	end

	if skipped then
		logMilestone(player, "TutorialSkipped", session)
	else
		logMilestone(player, "TutorialCompleted", session)
	end

	session.step = "Completed"
	pushState(player, session)
end

---------------------------------------------------------------------------
-- Event Hooks (driven by actual gameplay actions!)
---------------------------------------------------------------------------
local function onIceMelted(player: Player, record: Types.AnimalRecord, model: Model)
	local session = sessions[player]
	if not session or session.completed then
		return
	end
	local idx = TutorialConfig.STEP_INDEX[session.step] or 99
	if idx <= TutorialConfig.STEP_INDEX.MeltFirstIce then
		local profile = PlayerDataService.get(player)
		if profile and not session.replay then
			profile.tutorial.firstAnimalClaimed = true
		end
		if session.iceModel == model then
			session.iceModel = nil
			session.iceUid = nil
			session.icePos = nil
		end
		session.animalUid = record.uid
		logMilestone(player, "FirstIceMelted", session)
		logMilestone(player, "FirstAnimalAcquired", session)
		setStep(player, session, "DiscoverFirstAnimal")
	end
end

local function onAnimalEquipped(player: Player, uid: string)
	local session = sessions[player]
	if not session or session.completed then
		return
	end
	local idx = TutorialConfig.STEP_INDEX[session.step] or 99
	if idx >= TutorialConfig.STEP_INDEX.DiscoverFirstAnimal and idx <= TutorialConfig.STEP_INDEX.EquipAnimal then
		session.animalUid = uid
		logMilestone(player, "FirstAnimalEquipped", session)
		-- Check if already standing near their own Sanctuary plot
		local plot = SanctuaryService.plotOf(player)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if plot and plot.PrimaryPart and root and (root.Position - plot.PrimaryPart.Position).Magnitude < 36 then
			session.sanctuaryVisited = true
			logMilestone(player, "SanctuaryVisited", session)
			setStep(player, session, "PlaceAnimal")
		else
			setStep(player, session, "VisitSanctuary")
		end
	end
end

local function onAnimalPlaced(player: Player, _uid: string, _slotIndex: number)
	local session = sessions[player]
	if not session or session.completed then
		return
	end
	local idx = TutorialConfig.STEP_INDEX[session.step] or 99
	if idx >= TutorialConfig.STEP_INDEX.EquipAnimal and idx <= TutorialConfig.STEP_INDEX.PlaceAnimal then
		if not session.sanctuaryVisited then
			session.sanctuaryVisited = true
			logMilestone(player, "SanctuaryVisited", session)
		end
		logMilestone(player, "FirstAnimalPlaced", session)
		setStep(player, session, "GenerateFirstIncome")
	end
end

local function onIncomePaid(player: Player, _amount: number)
	local session = sessions[player]
	if not session or session.completed then
		return
	end
	if session.step == "GenerateFirstIncome" then
		logMilestone(player, "FirstIncomeReceived", session)
		-- Give the player ~3.2s to notice the highlighted currency HUD & coin chime
		task.delay(3.2, function()
			if sessions[player] == session and session.step == "GenerateFirstIncome" then
				setStep(player, session, "IntroduceProgression")
			end
		end)
	end
end

---------------------------------------------------------------------------
-- Client Actions (strictly validated; never lets client forge rewards)
---------------------------------------------------------------------------
local function onTutorialAction(player: Player, action: any, arg: any)
	if type(action) ~= "string" then
		return
	end
	local session = sessions[player]
	if not session then
		return
	end
	local now = os.clock()
	if now - session.lastActionAt < 0.2 then
		return
	end
	session.lastActionAt = now

	if action == "start" then
		if session.step == "Welcome" then
			logMilestone(player, "TutorialStarted", session)
			setStep(player, session, "NavigateToIce")
		end
	elseif action == "arrivedIce" then
		if session.step == "NavigateToIce" then
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local targetPos = session.icePos
			if session.iceModel and session.iceModel.Parent and session.iceModel.PrimaryPart then
				targetPos = session.iceModel.PrimaryPart.Position
			end
			if root and targetPos and (root.Position - targetPos).Magnitude <= TutorialConfig.TUTORIAL_ICE.approachDistance + 8 then
				setStep(player, session, "MeltFirstIce")
			end
		end
	elseif action == "revealClosed" then
		if session.step == "DiscoverFirstAnimal" then
			-- If they already equipped or placed during reveal, advance accordingly
			local profile = PlayerDataService.get(player)
			if profile and #profile.sanctuary > 0 and not session.replay then
				setStep(player, session, "GenerateFirstIncome")
			elseif SanctuaryService.carried(player) then
				setStep(player, session, "VisitSanctuary")
			else
				setStep(player, session, "EquipAnimal")
			end
		end
	elseif action == "arrivedSanctuary" then
		if session.step == "VisitSanctuary" then
			local plot = SanctuaryService.plotOf(player)
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if plot and plot.PrimaryPart and root and (root.Position - plot.PrimaryPart.Position).Magnitude <= 46 then
				session.sanctuaryVisited = true
				logMilestone(player, "SanctuaryVisited", session)
				setStep(player, session, "PlaceAnimal")
			end
		end
	elseif action == "complete" then
		if session.step == "IntroduceProgression" then
			finishTutorial(player, session, false)
		end
	elseif action == "skip" then
		if not session.completed then
			finishTutorial(player, session, true)
		end
	elseif action == "replay" then
		-- Replay mode: walk through the full tutorial with zero duplicate rewards
		destroyReservedIce(session)
		session.completed = false
		session.replay = true
		session.startedAt = os.clock()
		session.sanctuaryVisited = false
		session.animalUid = nil
		setStep(player, session, "Welcome")
	end
	local _ = arg
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------
local function onPlayerAdded(player: Player)
	task.spawn(function()
		local profile: Types.Profile? = nil
		for _ = 1, 100 do
			profile = PlayerDataService.get(player)
			if profile then
				break
			end
			task.wait(0.1)
		end
		if not player.Parent or not profile then
			return
		end

		local resumeStep = resolveResumeStep(profile)
		local session: Session = {
			step = resumeStep,
			completed = resumeStep == "Completed",
			replay = false,
			startedAt = os.clock(),
			stepStartedAt = os.clock(),
			iceModel = nil,
			iceUid = nil,
			icePos = nil,
			animalUid = if #profile.inventory > 0 then profile.inventory[#profile.inventory].uid else nil,
			lastActionAt = 0,
			sanctuaryVisited = false,
		}
		sessions[player] = session

		if resumeStep == "NavigateToIce" or resumeStep == "MeltFirstIce" then
			ensureReservedIce(player, session)
		end

		-- Push initial state shortly after join so ClientBootstrap has connected
		task.delay(0.4, function()
			if sessions[player] == session and player.Parent then
				pushState(player, session)
			end
		end)
	end)
end

local function onPlayerRemoving(player: Player)
	local session = sessions[player]
	if session then
		destroyReservedIce(session)
		sessions[player] = nil
	end
end

function TutorialService.start()
	IceService.onShattered(onIceMelted)
	SanctuaryService.onEquipped(onAnimalEquipped)
	SanctuaryService.onPlaced(onAnimalPlaced)
	SanctuaryService.onIncomePaid(onIncomePaid)

	RemoteManager.event("TutorialAction").OnServerEvent:Connect(onTutorialAction)

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in ipairs(Players:GetPlayers()) do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(onPlayerRemoving)
end

return TutorialService
