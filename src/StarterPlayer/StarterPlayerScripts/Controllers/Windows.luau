--!strict
-- Windows
-- Only one window is open at a time. Bag, Shop and Sell register here; the
-- navigation buttons listen to Changed to show which one is up.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Windows = {}

local modals: { [string]: boolean } = {}
local blockedChanged = Instance.new("BindableEvent")
Windows.BlockedChanged = blockedChanged.Event

local function syncPlayContext(blocked: boolean)
	local inputs = ReplicatedStorage:FindFirstChild("Inputs")
	local playCtx = inputs and inputs:FindFirstChild("PlayContext")
	if playCtx and playCtx:IsA("InputContext") then
		playCtx.Enabled = not blocked
	end
end

local function hasActiveModal(): boolean
	for _, active in pairs(modals) do
		if active then
			return true
		end
	end
	return false
end

-- Roblox's tool hotbar sits at the bottom centre and drew over the bottom of
-- every big menu. While a menu is open it is hidden; closing the menu brings
-- it back. Hiding it does not unequip the melter (checked in playtest), and
-- nothing else in the game touches the Backpack core GUI.
local function setHotbar(visible: boolean)
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, visible)
	end)
end

type Entry = { show: (any?) -> (), hide: () -> () }
local registry: { [string]: Entry } = {}
local current: string? = nil
local changed = Instance.new("BindableEvent")
Windows.Changed = changed.Event

function Windows.register(name: string, show: (any?) -> (), hide: () -> ())
	registry[name] = { show = show, hide = hide }
end

local function updateBlockedState()
	local blocked = current ~= nil or hasActiveModal()
	syncPlayContext(blocked)
	blockedChanged:Fire(blocked)
end

function Windows.open(name: string, arg: any?)
	local entry = registry[name]
	if not entry then
		return
	end
	if current and current ~= name and registry[current] then
		registry[current].hide()
	end
	current = name
	setHotbar(false)
	entry.show(arg)
	changed:Fire(current)
	updateBlockedState()
end

function Windows.close(name: string?)
	local target = name or current
	if target and current == target then
		registry[target].hide()
		current = nil
		setHotbar(true)
		changed:Fire(nil)
		updateBlockedState()
	end
end

function Windows.setModal(id: string, active: boolean)
	local prev = modals[id] == true
	if prev == active then
		return
	end
	modals[id] = if active then true else nil
	updateBlockedState()
end

function Windows.isBlocked(): boolean
	return current ~= nil or hasActiveModal()
end

function Windows.toggle(name: string)
	if current == name then
		Windows.close(name)
	else
		Windows.open(name)
	end
end

function Windows.current(): string?
	return current
end

return Windows
