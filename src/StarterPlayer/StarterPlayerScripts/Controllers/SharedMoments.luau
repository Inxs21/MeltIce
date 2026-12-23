--!strict
-- SharedMoments
-- When anyone on the server hatches something rare (Epic and up), everyone
-- gets to see it: an animated banner slides in at the top of the screen, a
-- line appears in chat, and players nearby see the rarity-coloured light
-- beam rise from the spot. Seeing other people's big finds is a large part
-- of why "one more block" feels worth it.
--
-- The server sends RareHatch only after the animal is in the finder's bag,
-- from the real record, so nothing here can be faked by a client.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Palette = require(Shared.Config.Palette)
local AnimalConfig = require(Shared.Config.AnimalConfig)

local UITheme = require(script.Parent.UITheme)
local Juice = require(script.Parent.Juice)

local player = Players.LocalPlayer

local SharedMoments = {}

-- Beams are only drawn for finds close enough to be worth looking at.
local BEACON_RANGE = 320
local BANNER_HOLD = 4.2

local gui: ScreenGui? = nil
local queue: { () -> () } = {}
local showing = false

local function comma(n: number): string
	local out = tostring(math.floor(n))
	while true do
		local replaced
		out, replaced = out:gsub("^(%-?%d+)(%d%d%d)", "%1,%2")
		if replaced == 0 then
			break
		end
	end
	return out
end

local function layer(): ScreenGui
	if gui and gui.Parent then
		return gui
	end
	local g = Instance.new("ScreenGui")
	g.Name = "SharedMoments"
	g.ResetOnSpawn = false
	g.IgnoreGuiInset = false
	g.DisplayOrder = 9
	g.Parent = player:WaitForChild("PlayerGui")
	gui = g
	return g
end

-- One banner at a time; extra finds wait their turn so none is missed.
local function pump()
	if showing then
		return
	end
	local nextBanner = table.remove(queue, 1)
	if not nextBanner then
		return
	end
	showing = true
	task.spawn(function()
		pcall(nextBanner)
		showing = false
		pump()
	end)
end

local function banner(name: string, speciesName: string, rarity: string, mutation: string?, oneIn: number?)
	local color = Palette.Rarity[rarity] or Color3.new(1, 1, 1)
	local tier = Juice.tier(rarity)
	local g = layer()

	local holder = Instance.new("Frame")
	holder.Name = "RareHatchBanner"
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Position = UDim2.new(0.5, 0, 0, -120)
	holder.Size = UDim2.fromOffset(560, 74)
	holder.BackgroundTransparency = 1
	holder.Parent = g
	UITheme.fit(g, holder, 1080, 640, 0.6, 1.05)

	local plate = UITheme.gem(holder, "Plate", "White", 74, color)
	plate.Size = UDim2.fromScale(1, 1)

	local mutationWord = if mutation and mutation ~= "Normal" then `{mutation} ` else ""
	local line1 = UITheme.label(plate, "Who", `{name} hatched a`, 20, UITheme.WHITE, 2.2)
	line1.Position = UDim2.new(0, 0, 0, 6)
	line1.Size = UDim2.new(1, 0, 0, 22)
	local line2 = UITheme.label(plate, "What", `{rarity:upper()} {mutationWord}{speciesName}!`, 30, UITheme.WHITE, 3)
	line2.Position = UDim2.new(0, 0, 0, 28)
	line2.Size = UDim2.new(1, 0, 0, 32)
	if oneIn and oneIn >= 50 then
		local odds = UITheme.label(plate, "Odds", `1 in {comma(oneIn)}`, 15, Color3.fromRGB(255, 244, 200), 1.8)
		odds.AnchorPoint = Vector2.new(1, 0)
		odds.Position = UDim2.new(1, -18, 0, 6)
		odds.Size = UDim2.fromOffset(120, 18)
		odds.TextXAlignment = Enum.TextXAlignment.Right
	end

	-- Drop in with an overshoot, sparkle, then lift away.
	Juice.sound(if tier >= 5 then "Tada" else "Chime", { volume = 0.55, speed = if tier >= 5 then 1 else 1.1 })
	TweenService:Create(holder, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, 0, 0, 96),
	}):Play()
	task.delay(0.3, function()
		Juice.punch(plate, 1.12, 0.3)
		Juice.twinkle(plate, Color3.new(1, 1, 1):Lerp(color, 0.3), 6 + tier * 2, 1.4)
		Juice.shine(plate, 0)
	end)
	if tier >= 6 then
		Juice.confetti(40, Vector2.new(0.5, 0.16))
	end
	task.wait(BANNER_HOLD)
	TweenService:Create(holder, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Position = UDim2.new(0.5, 0, 0, -120),
	}):Play()
	task.wait(0.4)
	holder:Destroy()
end

local function chatLine(name: string, speciesName: string, rarity: string, mutation: string?, oneIn: number?)
	local channels = TextChatService:FindFirstChild("TextChannels")
	local general = channels and channels:FindFirstChild("RBXGeneral")
	if not general or not general:IsA("TextChannel") then
		return
	end
	local color = Palette.Rarity[rarity] or Color3.new(1, 1, 1)
	local hex = color:ToHex()
	local mutationWord = if mutation and mutation ~= "Normal" then `{mutation} ` else ""
	local odds = if oneIn and oneIn >= 50 then ` (1 in {comma(oneIn)})` else ""
	pcall(function()
		(general :: TextChannel):DisplaySystemMessage(
			`<font color="#{hex}"><b>{name} hatched a {rarity} {mutationWord}{speciesName}!</b></font>{odds}`)
	end)
end

local function beacon(rarity: string, at: Vector3)
	local camera = Workspace.CurrentCamera
	if not camera or (camera.CFrame.Position - at).Magnitude > BEACON_RANGE then
		return
	end
	local tier = Juice.tier(rarity)
	local color = Palette.Rarity[rarity] or Color3.new(1, 1, 1)
	Juice.pillar(at, color, 50 + tier * 15, 1.4 + tier * 0.2)
	Juice.ring(at, color, 16 + tier * 4, 0.7)
	Juice.burst(at + Vector3.new(0, 3, 0), color, { count = 30 + tier * 10, size = 1.4, light = 1, gravity = 8 })
end

function SharedMoments.start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local event = remotes:WaitForChild("RareHatch", 30)
	if not event or not event:IsA("RemoteEvent") then
		return
	end
	(event :: RemoteEvent).OnClientEvent:Connect(function(userId, displayName, species, rarity, mutation, oneIn, at)
		if type(rarity) ~= "string" or type(species) ~= "string" then
			return
		end
		local config = AnimalConfig.get(species)
		local speciesName = if config then config.name else species
		local name = if type(displayName) == "string" then displayName else "Someone"
		local mine = userId == player.UserId
		chatLine(if mine then "You" else name, speciesName, rarity, mutation, oneIn)
		-- Your own find already has its hatch and card; the banner and the
		-- beacon are for everyone else's.
		if mine then
			return
		end
		if typeof(at) == "Vector3" then
			beacon(rarity, at)
		end
		table.insert(queue, function()
			banner(name, speciesName, rarity, mutation, oneIn)
		end)
		pump()
	end)
end

-- For previews and tests: show a banner as if someone else hatched it.
function SharedMoments.preview(name: string, species: string, rarity: string, mutation: string?, oneIn: number?)
	local config = AnimalConfig.get(species)
	table.insert(queue, function()
		banner(name, if config then config.name else species, rarity, mutation, oneIn)
	end)
	pump()
end

return SharedMoments
