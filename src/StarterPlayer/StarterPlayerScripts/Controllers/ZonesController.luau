--!strict
-- ZonesController
-- The Zones window: every zone in ZoneConfig.Order, with its picture, name,
-- open/locked state and either a Teleport button or what it still takes to
-- open it. Also owns the frost-covered trip itself (zones and Sanctuary):
-- the client only asks; TravelService decides, and answers on TravelResult.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ZoneConfig = require(Shared.Config.ZoneConfig)
local GuardianConfig = require(Shared.Config.GuardianConfig)
local Format = require(Shared.Util.Format)
local Types = require(Shared.Types)

local UITheme = require(script.Parent.UITheme)
local Windows = require(script.Parent.Windows)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local ZonesController = {}

local W, H = 860, 600
local CARD_H = 118

local holder: Frame
local profile: Types.ProfileView? = nil
local notify: (string, string?) -> () = function() end

type Card = {
	frame: ImageButton,
	thumb: ImageLabel,
	chip: Frame,
	badge: Frame,
	chipText: TextLabel,
	padlock: ImageLabel,
	teleport: TextButton,
	reqTitle: TextLabel,
	reqLine: TextLabel,
}
local cards: { [string]: Card } = {}

local function isOpen(zoneId: string): boolean
	return profile ~= nil and profile.unlockedZones[zoneId] == true
end

-- What it still takes to open a zone, in two short lines.
local function requirement(zone: ZoneConfig.Zone): (string, string, Color3)
	if zone.requires and not isOpen(zone.requires) then
		local prev = ZoneConfig.get(zone.requires)
		return `Open {if prev then prev.name else zone.requires} first`, "", UITheme.CYAN
	end
	if zone.guardianId then
		local g = GuardianConfig.get(zone.guardianId)
		if g then
			local denOpen = profile ~= nil and profile.unlockedDens ~= nil and profile.unlockedDens[g.id] == true
			if denOpen then
				return `Defeat {g.name} in {g.denName}`, "Den gate is open — step inside to battle!", UITheme.CYAN
			end
			local coins = if profile then profile.coins else 0
			local title = `Open {g.denName} ({Format.coins(g.denGatePrice)} coins) & beat {g.name}`
			if coins >= g.denGatePrice then
				return title, "You can afford the Den gate!", UITheme.INCOME
			end
			return title, `{Format.coins(g.denGatePrice - coins)} more coins for Den gate`, Color3.fromRGB(255, 214, 90)
		end
	end
	local where = if zone.deep then "Open at the village portal" else "Open at its gate"
	local title = `{where}: {Format.coins(zone.unlockPrice)} coins`
	local coins = if profile then profile.coins else 0
	if coins >= zone.unlockPrice then
		return title, "You can afford it now!", UITheme.INCOME
	end
	return title, `{Format.coins(zone.unlockPrice - coins)} more coins needed`, Color3.fromRGB(255, 214, 90)
end

local function paint(zoneId: string)
	local card = cards[zoneId]
	local zone = ZoneConfig.get(zoneId)
	if not card or not zone then
		return
	end
	local open = isOpen(zoneId)
	card.frame.ImageColor3 = if open then UITheme.WHITE else Color3.fromRGB(130, 140, 174)
	local frameGrad = card.frame:FindFirstChild("Tint") :: UIGradient?
	if frameGrad then
		frameGrad.Enabled = open
	end
	card.thumb.ImageColor3 = if open then UITheme.WHITE else Color3.fromRGB(120, 126, 152)
	local stroke = card.thumb:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = if open then UITheme.CYAN else Color3.fromRGB(110, 124, 156)
	end
	-- Concept-style rounded status pill: vivid dark-emerald + lime border when unlocked,
	-- cool slate + steel border when locked.
	card.chip.BackgroundColor3 = if open then Color3.fromRGB(8, 56, 28) else Color3.fromRGB(38, 52, 82)
	local chipStroke = card.chip:FindFirstChildOfClass("UIStroke")
	if chipStroke then
		chipStroke.Color = if open then UITheme.INCOME else Color3.fromRGB(148, 170, 208)
	end
	card.badge.Visible = open
	card.chipText.Text = if open then "UNLOCKED" else "LOCKED"
	card.chipText.TextColor3 = if open then UITheme.INCOME else UITheme.WHITE
	card.padlock.Visible = not open
	card.teleport.Visible = open
	card.reqTitle.Visible = not open
	card.reqLine.Visible = not open
	if not open then
		local title, line, colour = requirement(zone)
		card.reqTitle.Text = title
		card.reqLine.Text = line
		card.reqLine.TextColor3 = colour
	end
end

local function paintAll()
	for id in pairs(cards) do
		paint(id)
	end
end

---------------------------------------------------------------------------
-- Travel
---------------------------------------------------------------------------

local busy = false
local answered = Instance.new("BindableEvent")

-- Frost the screen, ask the server, thaw when it answers. Returns whether the
-- trip happened. Zone trips close the Zones window on success.
function ZonesController.travel(destination: string): boolean
	if busy then
		return false
	end
	busy = true
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	task.wait(UITheme.frostCover())
	local ok = false
	local got = false
	local conn = answered.Event:Connect(function(result: boolean, dest: string)
		if dest == destination then
			ok = result
			got = true
		end
	end)
	;(remotes:WaitForChild("TravelTo") :: RemoteEvent):FireServer(destination)
	local started = os.clock()
	while not got and os.clock() - started < 3 do
		task.wait()
	end
	conn:Disconnect()
	if ok then
		-- Swing the camera round behind the player, so they arrive looking
		-- the way they face (at the ice), not back at a wall.
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local camera = workspace.CurrentCamera
		if root and camera then
			task.wait()
			local look = root.CFrame.LookVector
			local focus = root.Position + Vector3.new(0, 2, 0)
			camera.CFrame = CFrame.lookAt(focus - look * 16 + Vector3.new(0, 6, 0), focus + look * 8)
		end
	end
	if ok and destination:sub(1, 5) == "zone:" then
		Windows.close("Zones")
	end
	UITheme.frostReveal()
	busy = false
	return ok
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

local function buildCard(list: ScrollingFrame, zone: ZoneConfig.Zone, order: number)
	local k = CARD_H / 170
	local frame = Instance.new("ImageButton")
	frame.Name = zone.id
	frame.LayoutOrder = order
	frame.AutoButtonColor = false
	frame.BackgroundTransparency = 1
	frame.Image = UITheme.IMG.ZoneCard
	frame.ScaleType = Enum.ScaleType.Slice
	frame.SliceCenter = Rect.new(36, 36, 564, 134)
	frame.SliceScale = k
	frame.Size = UDim2.new(1, -6, 0, CARD_H)
	frame.Parent = list
	local cardGrad = Instance.new("UIGradient")
	cardGrad.Name = "Tint"
	cardGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(116, 230, 255)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(36, 154, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 92, 224)),
	})
	cardGrad.Rotation = 90
	cardGrad.Parent = frame

	local thumb = UITheme.icon(frame, "Thumb", UITheme.IMG.Thumb[zone.id] or UITheme.IMG.Thumb.SnowyMeadow,
		UDim2.fromOffset((CARD_H - 22) * 2.6, CARD_H - 22), UDim2.fromOffset(11, 11))
	thumb.ScaleType = Enum.ScaleType.Crop
	thumb.ZIndex = 2
	UITheme.corner(thumb, 10)
	UITheme.stroke(thumb, 2.8, UITheme.CYAN)
	local textX = 11 + (CARD_H - 22) * 2.6 + 22

	local name = UITheme.label(frame, "ZoneName", zone.name, 36, UITheme.WHITE, 3.6)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Position = UDim2.fromOffset(textX, 10)
	name.Size = UDim2.new(1, -textX - 256, 0, 46)
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.ZIndex = 3

	-- Concept-style rounded status pill: crisp border + icon + uppercase label.
	local chip = Instance.new("Frame")
	chip.Name = "Status"
	chip.BackgroundColor3 = Color3.fromRGB(8, 56, 28)
	chip.BackgroundTransparency = 0.08
	chip.BorderSizePixel = 0
	chip.Position = UDim2.fromOffset(textX, 62)
	chip.Size = UDim2.fromOffset(178, 38)
	chip.ZIndex = 3
	chip.Parent = frame
	UITheme.corner(chip, 19)
	UITheme.stroke(chip, 2.4, UITheme.INCOME)
	local badge = Instance.new("Frame")
	badge.Name = "Check"
	badge.BackgroundColor3 = Color3.fromRGB(28, 218, 72)
	badge.Position = UDim2.fromOffset(8, 6)
	badge.Size = UDim2.fromOffset(26, 26)
	badge.ZIndex = 4
	badge.Parent = chip
	UITheme.corner(badge, 13)
	local tick = UITheme.label(badge, "Tick", "✓", 18, UITheme.WHITE, 0)
	tick.Size = UDim2.fromScale(1, 1)
	tick.ZIndex = 5
	local chipText = UITheme.label(chip, "Text", "UNLOCKED", 21, UITheme.INCOME, 2)
	chipText.TextXAlignment = Enum.TextXAlignment.Left
	chipText.Position = UDim2.fromOffset(42, 0)
	chipText.Size = UDim2.new(1, -48, 1, 0)
	chipText.ZIndex = 4
	local padlock = UITheme.icon(chip, "Padlock", UITheme.IMG.Padlock, UDim2.fromOffset(26, 26), UDim2.fromOffset(10, 6))
	padlock.ZIndex = 4

	local teleport, teleportLabel = UITheme.glossy(frame, "Teleport", if zone.deep then "TO PORTAL" else "TELEPORT", "Green", UDim2.fromOffset(236, 70), 28)
	teleport.AnchorPoint = Vector2.new(1, 0.5)
	teleport.Position = UDim2.new(1, -20, 0.5, 0)
	teleport.ZIndex = 3
	local arrow = UITheme.label(teleport, "Arrow", "⇧", 34, UITheme.WHITE, 3)
	arrow.Position = UDim2.fromOffset(14, -2)
	arrow.Size = UDim2.fromOffset(40, 70)
	arrow.ZIndex = 4
	teleportLabel.Position = UDim2.fromOffset(46, 0)
	teleportLabel.Size = UDim2.new(1, -54, 1, -2)
	for _, d in ipairs(teleport:GetDescendants()) do
		if d:IsA("GuiObject") then
			d.ZIndex += 3
		end
	end

	local reqX = textX + 200
	local reqTitle = UITheme.label(frame, "Requirement", "", 24, Color3.fromRGB(226, 236, 255), 2.2)
	reqTitle.TextXAlignment = Enum.TextXAlignment.Left
	reqTitle.TextWrapped = true
	reqTitle.Position = UDim2.fromOffset(reqX, 52)
	reqTitle.Size = UDim2.new(1, -reqX - 16, 0, 30)
	reqTitle.ZIndex = 3
	local reqLine = UITheme.label(frame, "Remaining", "", 22, UITheme.INCOME, 2.2)
	reqLine.TextXAlignment = Enum.TextXAlignment.Left
	reqLine.Position = UDim2.fromOffset(reqX, 82)
	reqLine.Size = UDim2.new(1, -reqX - 16, 0, 26)
	reqLine.ZIndex = 3

	cards[zone.id] = {
		frame = frame, thumb = thumb, chip = chip, badge = badge, chipText = chipText, padlock = padlock,
		teleport = teleport, reqTitle = reqTitle, reqLine = reqLine,
	}

	teleport.Activated:Connect(function()
		if isOpen(zone.id) then
			ZonesController.travel("zone:" .. zone.id)
		end
	end)
	frame.Activated:Connect(function()
		if not isOpen(zone.id) then
			local title = requirement(zone)
			notify(`{zone.name} is locked. {title}.`, "warn")
		end
	end)
	paint(zone.id)
end

local function show()
	paintAll()
	holder.Visible = true
	UITheme.popIn(holder)
end

local function hide()
	holder.Visible = false
end

function ZonesController.setProfile(view: Types.ProfileView)
	profile = view
	paintAll()
end

function ZonesController.start(notifier: ((string, string?) -> ())?)
	if notifier then
		notify = notifier
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "Zones"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 8
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local body, close
	holder, body, close = UITheme.glossWindow(gui, "ZonesWindow", "ZONES", W, H)
	holder.Visible = false
	close.Activated:Connect(function()
		Windows.close("Zones")
	end)

	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(0, 8)
	list.Size = UDim2.new(1, 0, 1, -8)
	list.ScrollBarThickness = 8
	list.ScrollBarImageColor3 = Color3.fromRGB(150, 200, 255)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.Parent = body
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = list
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 2)
	pad.PaddingBottom = UDim.new(0, 4)
	pad.Parent = list

	for i, id in ipairs(ZoneConfig.Order) do
		local zone = ZoneConfig.get(id)
		if zone then
			buildCard(list, zone, i)
		end
	end

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	;(remotes:WaitForChild("TravelResult") :: RemoteEvent).OnClientEvent:Connect(function(ok: boolean, dest: string)
		answered:Fire(ok == true, dest)
	end)

	Windows.register("Zones", show, hide)
end

return ZonesController
