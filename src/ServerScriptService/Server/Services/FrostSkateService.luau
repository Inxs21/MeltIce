--!strict
-- FrostSkateService
-- Server-authoritative speed boosts for the Enchanted Frost Courtyard:
--   Normal terrain / sanctuaries / other zones : 26 (1.0x)
--   Frozen Skating Courtyard                   : 52 (2.0x)
--   Enchanted Frost Paths                      : 65 (2.5x)
--
-- Strictly gated by FrostSurface.classify(hrp.Position), so boosts apply
-- automatically inside the courtyard and immediately reset to base speed
-- the instant a player leaves, teleports, or enters any guardian arena.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FrostSurface = require(Shared.Util.FrostSurface)

local FrostSkateService = {}

local CHECK_INTERVAL = 0.08 -- ~12.5 Hz server validation (zero raycast cost)
local accum = 0
local lastSurface: { [Player]: FrostSurface.SurfaceKind } = {}

local function updatePlayer(player: Player)
	local char = player.Character
	if not char then
		lastSurface[player] = nil
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not hrp or hum.Health <= 0 then
		return
	end
	if player:GetAttribute("InCutscene") == true then
		if hum.WalkSpeed > 0.1 then
			hum.WalkSpeed = 0
		end
		return
	end

	local kind = FrostSurface.classify(hrp.Position)
	local targetSpeed = FrostSurface.speedFor(kind)
	local chilledUntil = player:GetAttribute("ChilledUntil")
	if type(chilledUntil) == "number" and os.clock() < chilledUntil then
		targetSpeed = math.min(targetSpeed, 14)
	end

	if lastSurface[player] ~= kind then
		lastSurface[player] = kind
		char:SetAttribute("FrostSurface", kind)
	end
	if math.abs(hum.WalkSpeed - targetSpeed) > 0.1 then
		hum.WalkSpeed = targetSpeed
	end
end

function FrostSkateService.start()
	Players.PlayerRemoving:Connect(function(player)
		lastSurface[player] = nil
	end)

	RunService.Heartbeat:Connect(function(dt: number)
		accum += dt
		if accum < CHECK_INTERVAL then
			return
		end
		accum = 0
		for _, player in ipairs(Players:GetPlayers()) do
			updatePlayer(player)
		end
	end)
end

return FrostSkateService
