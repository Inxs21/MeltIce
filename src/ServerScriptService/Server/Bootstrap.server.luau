--!strict
-- Bootstrap
-- The only Script on the server. Everything else is a module it starts, in a
-- fixed order, so a dependency is never half-built when something uses it.

local RemoteManager = require(script.Parent.RemoteManager)
local MapBuilder = require(script.Parent.Map.MapBuilder)

local Services = script.Parent.Services
local PlayerDataService = require(Services.PlayerDataService)
local EquipmentService = require(Services.EquipmentService)
local InventoryService = require(Services.InventoryService)
local IndexService = require(Services.IndexService)
local IceService = require(Services.IceService)
local SanctuaryService = require(Services.SanctuaryService)
local SanctuaryBorderService = require(Services.SanctuaryBorderService)
local ZoneService = require(Services.ZoneService)
local TravelService = require(Services.TravelService)
local TutorialService = require(Services.TutorialService)
local FrostSkateService = require(Services.FrostSkateService)
local GuardianService = require(Services.GuardianService)

local started = os.clock()

-- 1. Remotes first: every service below connects handlers to them.
RemoteManager.build()

-- 2. The world. ensure() is a no-op when the saved place already holds a map
-- built by this version, so a live server does not rebuild on every start.
MapBuilder.ensure()

-- 3. Data before anything that reads a profile.
PlayerDataService.start()

-- 4. Gameplay services.
EquipmentService.start()
InventoryService.start()
IndexService.start()
SanctuaryBorderService.start()
SanctuaryService.start()
ZoneService.start()
TravelService.start()
IceService.start()
TutorialService.start()
FrostSkateService.start()
GuardianService.start()

print(string.format("[Melt Ice] server ready in %.2fs", os.clock() - started))
