--!strict
-- GateController
-- Makes each zone gate solid or open for THIS player, and writes the right
-- words on it.
--
-- The gate is one shared part, so the lock has to be local: a part's
-- CanCollide set on the client only blocks that client's own character. This
-- is presentation, not enforcement -- a player who removes their own barrier
-- walks onto an island whose ice the server still refuses to let them melt.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ZoneConfig = require(Shared.Config.ZoneConfig)
local GuardianConfig = require(Shared.Config.GuardianConfig)
local Palette = require(Shared.Config.Palette)
local Format = require(Shared.Util.Format)
local Types = require(Shared.Types)

local GateController = {}

local player = Players.LocalPlayer
local gatesFolder: Folder? = nil
local view: Types.ProfileView? = nil

local function applyDenGate(gate: Model)
	local guardianId = gate:GetAttribute("GuardianId")
	if type(guardianId) ~= "string" then
		return
	end
	local guardian = GuardianConfig.get(guardianId)
	local barrier = gate:FindFirstChild("Barrier") :: BasePart?
	if not guardian or not barrier then
		return
	end

	local unlocked = view ~= nil and view.unlockedDens ~= nil and view.unlockedDens[guardianId] == true
	local coins = if view then view.coins else 0

	barrier.CanCollide = not unlocked
	barrier.Transparency = if unlocked then 1 else 0.48

	local seal = gate:FindFirstChild("SealGlow") :: BasePart?
	if seal then
		seal.Transparency = if unlocked then 1 else 0.1
	end

	local prompt = gate:FindFirstChild("UnlockDenPrompt", true) :: ProximityPrompt?
	if prompt then
		prompt.Enabled = not unlocked
	end

	for _, gui in ipairs(barrier:GetChildren()) do
		if gui:IsA("SurfaceGui") then
			local holder = gui:FindFirstChild("Holder")
			local title = holder and holder:FindFirstChild("Title") :: TextLabel?
			local status = holder and holder:FindFirstChild("Status") :: TextLabel?
			local hint = holder and holder:FindFirstChild("Hint") :: TextLabel?
			if title then
				title.Text = if unlocked then "" else guardian.denName
			end
			if status then
				if unlocked then
					status.Text = ""
				else
					status.Text = `LOCKED - {Format.coins(guardian.denGatePrice)} coins`
					status.TextColor3 = Color3.fromRGB(255, 224, 96)
				end
			end
			if hint then
				if unlocked then
					hint.Text = ""
				elseif guardian.requiresZone and not (view and view.unlockedZones[guardian.requiresZone]) then
					local needed = ZoneConfig.get(guardian.requiresZone)
					hint.Text = `Unlock {needed and needed.name or guardian.requiresZone} first`
				elseif coins >= guardian.denGatePrice then
					hint.Text = "Hold E to open the Den & face the Guardian!"
				else
					hint.Text = `{Format.coins(guardian.denGatePrice - coins)} more coins to open`
				end
			end
		end
	end
end

local function applyGate(gate: Model)
	if gate:GetAttribute("GateKind") == "Den" then
		applyDenGate(gate)
		return
	end
	local zoneId = gate:GetAttribute("ZoneId")
	if type(zoneId) ~= "string" then
		return
	end
	local zone = ZoneConfig.get(zoneId)
	local barrier = gate:FindFirstChild("Barrier") :: BasePart?
	if not zone or not barrier then
		return
	end

	local unlocked = view ~= nil and view.unlockedZones[zoneId] == true
	local coins = if view then view.coins else 0
	local guardian = if zone.guardianId then GuardianConfig.get(zone.guardianId) else nil

	-- An open gate is just a doorway with the zone's name over it. The wall
	-- disappears completely rather than fading to nearly-clear: a pane you
	-- can still faintly see, labelled OPEN, reads as something you have to
	-- deal with every time you walk past it.
	barrier.CanCollide = not unlocked
	barrier.Transparency = if unlocked then 1 else 0.6

	local prompt = barrier:FindFirstChild("UnlockPrompt") :: ProximityPrompt?
	if prompt then
		prompt.Enabled = (not unlocked) and (guardian == nil)
	end

	for _, gui in ipairs(barrier:GetChildren()) do
		if gui:IsA("SurfaceGui") then
			local holder = gui:FindFirstChild("Holder")
			local status = holder and holder:FindFirstChild("Status") :: TextLabel?
			local hint = holder and holder:FindFirstChild("Hint") :: TextLabel?
			if status then
				if unlocked then
					status.Text = ""
				elseif guardian then
					status.Text = `SEALED BY {guardian.name}`
					status.TextColor3 = Color3.fromRGB(110, 232, 255)
				else
					status.Text = `LOCKED - {Format.coins(zone.unlockPrice)} coins`
					status.TextColor3 = Palette.shade("Awning", -1)
				end
			end
			if hint then
				if unlocked then
					hint.Text = ""
				elseif guardian then
					hint.Text = `Defeat {guardian.name} in {guardian.denName}!`
				elseif zone.requires and not (view and view.unlockedZones[zone.requires]) then
					local needed = ZoneConfig.get(zone.requires)
					hint.Text = `Open {needed and needed.name or zone.requires} first`
				elseif coins >= zone.unlockPrice then
					hint.Text = "Hold E at the gate to open it"
				else
					hint.Text = `{Format.coins(zone.unlockPrice - coins)} more to go`
				end
			end
		end
	end
end

-- The village portal's prompt and board say what using it will do for THIS
-- player. The server decides; this only stops an owned unlock from still
-- reading like a price every time you walk through.
local function applyPortal()
	local map = Workspace:FindFirstChild("Map")
	local portals = map and map:FindFirstChild("Portals")
	local arch = portals and portals:FindFirstChild("HomePortal")
	local zone = ZoneConfig.get("DeepHollow")
	if not arch or not zone then
		return
	end
	local unlocked = view ~= nil and view.unlockedZones.DeepHollow == true
	local needsFirst = zone.requires and not (view and view.unlockedZones[zone.requires])
	local price = Format.coins(zone.unlockPrice)
	for _, d in ipairs(arch:GetDescendants()) do
		if d:IsA("ProximityPrompt") and d.Name == "PortalPrompt" then
			d.ActionText = if unlocked then "Enter" else `Unlock & enter ({price})`
		elseif d:IsA("TextLabel") and d.Name == "Status" then
			if unlocked then
				d.Text = "Open to you"
			elseif needsFirst then
				local needed = ZoneConfig.get(zone.requires :: string)
				d.Text = `Open {needed and needed.name or zone.requires} first`
			else
				d.Text = `One-time unlock: {price} coins`
			end
		end
	end
end

local function applyAll()
	applyPortal()
	if not gatesFolder then
		return
	end
	for _, gate in ipairs(gatesFolder:GetChildren()) do
		if gate:IsA("Model") then
			applyGate(gate)
		end
	end
end

function GateController.setProfile(next: Types.ProfileView)
	view = next
	applyAll()
end

function GateController.start()
	task.spawn(function()
		local map = Workspace:WaitForChild("Map", 30)
		if not map then
			return
		end
		gatesFolder = map:WaitForChild("ZoneGates", 30) :: Folder?
		if not gatesFolder then
			return
		end
		applyAll()
		-- A gate that streams in after the profile arrives still needs setting.
		;(gatesFolder :: Folder).ChildAdded:Connect(function(child)
			if child:IsA("Model") then
				applyGate(child)
			end
		end)
	end)

	local _ = player
end

return GateController
