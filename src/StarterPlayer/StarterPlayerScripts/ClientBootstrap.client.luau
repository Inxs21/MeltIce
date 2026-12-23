--!strict
-- ClientBootstrap
-- The only LocalScript. It starts the controllers and wires the four remotes
-- the server pushes to the client.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Controllers = script.Parent:WaitForChild("Controllers")
local UIController = require(Controllers.UIController)
local MeltController = require(Controllers.MeltController)
local GateController = require(Controllers.GateController)
local PlotController = require(Controllers.PlotController)
local ShatterFX = require(Controllers.ShatterFX)
local SanctuaryLife = require(Controllers.SanctuaryLife)
local SanctuaryBorderFX = require(Controllers.SanctuaryBorderFX)
local TutorialController = require(Controllers.TutorialController)
local FrostSkateController = require(Controllers.FrostSkateController)
local GuardianController = require(Controllers.GuardianController)
local SharedMoments = require(Controllers.SharedMoments)

local remotes = ReplicatedStorage:WaitForChild("Remotes")

UIController.start()
GateController.start()
PlotController.start()
SanctuaryLife.start()
SanctuaryBorderFX.start()
TutorialController.start()
FrostSkateController.start()
GuardianController.start()
task.spawn(SharedMoments.start)

-- Ask for the profile once, then follow pushes. Asking first avoids a race
-- where the server replicated before this script was listening.
task.spawn(function()
	local requestProfile = remotes:WaitForChild("RequestProfile") :: RemoteFunction
	for _ = 1, 40 do
		local ok, view = pcall(function()
			return requestProfile:InvokeServer()
		end)
		if ok and view then
			UIController.applyProfile(view)
			GateController.setProfile(view)
			PlotController.setProfile(view)
			TutorialController.setProfile(view)
			GuardianController.setProfile(view)
			return
		end
		task.wait(0.25)
	end
	warn("[Melt Ice] profile never arrived")
end)

;(remotes:WaitForChild("ProfileChanged") :: RemoteEvent).OnClientEvent:Connect(function(view)
	UIController.applyProfile(view)
	GateController.setProfile(view)
	PlotController.setProfile(view)
	TutorialController.setProfile(view)
	GuardianController.setProfile(view)
end)

;(remotes:WaitForChild("CoinsEarned") :: RemoteEvent).OnClientEvent:Connect(function(amount, reason)
	-- Every coin the server grants throws a number off the purse, whatever it
	-- came from: a sale, a plot payout, an event. The point is that the
	-- balance never changes without the player seeing it change.
	UIController.showGain(amount)
	TutorialController.onCoinsEarned(amount, reason)
end)

;(remotes:WaitForChild("AnimalRevealed") :: RemoteEvent).OnClientEvent:Connect(function(record, iceType, at, discovery)
	-- The break lands instantly; the egg hatches out of it, then the card.
	local where = if typeof(at) == "Vector3" then at else nil
	local ok, err = pcall(ShatterFX.play, record, iceType, where)
	if not ok then
		warn(`[ClientBootstrap] shatter fx failed: {err}`)
	end
	UIController.reveal(record, iceType, where, discovery)
end)

;(remotes:WaitForChild("Notify") :: RemoteEvent).OnClientEvent:Connect(function(message, kind)
	UIController.notify(message, kind)
end)

;(remotes:WaitForChild("MeltFeedback") :: RemoteEvent).OnClientEvent:Connect(function(ok, reason)
	-- Only surface refusals that a player can act on. "gone" and "out of range"
	-- happen constantly in normal play and would be pure noise.
	if not ok and (reason == "zone locked" or reason == "someone else is melting this"
		or reason == "blocked" or reason == "satchel full" or reason == "bag full") then
		UIController.notify(reason, "warn")
	end
end)

MeltController.start()
