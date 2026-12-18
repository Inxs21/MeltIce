# Architecture
Links: [[Overview]] · [[Game Mechanics]] · [[Server Authority Checklist]] · [[Building Environments in Roblox]]
_Confirmed from the place's scripts on 2026-12-18. Re-check with `script_read` before relying on line-level detail._

## Server (ServerScriptService.Server)
- **Bootstrap** — the only Script. Order: `RemoteManager.build()` → `MapBuilder.ensure()` → PlayerDataService → Equipment → Inventory → Sanctuary → Zone → Travel → Ice. Prints `[Melt Ice] server ready`.
- **RemoteManager** — creates every remote by name (e.g. EquipAnimal, PlaceAnimal, RemoveAnimal, SellMany, UnlockZone, UsePortal, TravelTo).
- **Services**: PlayerDataService (profiles, session lock, validation), AnimalService (rolls), EconomyService (coins, clamps at MAX_BALANCE, `CoinsEarned`), InventoryService (sell/sellAll/sellMany, bag cap), EquipmentService (tools; `applyToCharacter`), IceService (spawns, claim, melt validation, rewards), SanctuaryService (plots, placed pets, carry state, income), ZoneService (coin-unlocked gates), TravelService (teleports with cooldown; v116 adds `zone:<ZoneId>` destinations, see below).
- **Map** — `MapBuilder` runs recipe STAGES in order: World, Zones, Village, Ascent, Gates, Portal, Dressing, Meadow (also builds LakeArt), Den, Sightlines, Caves. `VERSION` (8) only matters to `ensure()`: bumping it makes the next server start rebuild the whole map. Recipes also run individually from Edit (clone the module, require the clone, call `build(workspace.Map)`).

## Shared (ReplicatedStorage.Shared)
- Config: GridConfig (all world coordinates, areas, ascent paths, sanctuary rows), AnimalConfig (20 species, rarities), IceConfig, ToolConfig, ZoneConfig, EconomyConfig, Palette.
- Util: Weighted, Build, Format, AnimalBuilder (procedural low-poly animals; all built facing **+Z**).

## Client (StarterPlayerScripts)
- ClientBootstrap → Controllers: UIController (HUD, nav, toasts), UITheme (ice kit, `UITheme.HUD` geometry, `place()` window scaling), BagController, ShopController, SellController, Windows (one window at a time), PetCard (cards + ViewportFrame preview), PlotController (Your Plot marker, carry spots, banner), MeltController, GateController, RevealDrumroll.

## Data rules (decided)
- Server owns currencies, inventory, RNG, purchases, melt damage, rewards. Never trust client values.
- Failed load never overwrites a saved profile; validate loaded data.
- Session-only state (e.g. carried pet) is not persisted.

## Storage
- `ServerStorage.AssetLibrary/<Category>` — curated imported models (see [[Asset Library]]).
- `ServerStorage.UIBackups`, `ServerStorage.MapBackups` — snapshots taken before big changes.

## Zone teleport (v116)
- Client `ZonesController.travel(dest)` frosts the screen, fires `TravelTo(dest)`, waits for `TravelResult(ok, dest)` (new server→client remote; every TravelTo is answered), thaws, closes the Zones window on success.
- Server `TravelService.travel`: 3 s cooldown (with notice); refuses if player attribute `TravelBlocked` is a string (hook for future guardian fights / competitive events — nothing sets it yet) or the player is inside the Deep Hollow (portal home banks the satchel). `zone:<id>` requires `profile.unlockedZones[id]` (saved data only; zones are still opened at gates with coins). Lands at `Map.ZoneArrivals.Arrival_<ZoneId>` (recipe `Recipes.Arrivals`, MapBuilder stage after Caves) via `safeSpot` (ground raycast, no collidable part, ice or player in the box, rings out to 18 studs).
- Arrival points: Meadow (-334,27,0); Lake (-300,67,-318); Caves (-372,117,-664) inside the mouth; Deep Hollow (0,11,-452) in front of the village portal.
- Gotcha: decoration has CanQuery=false, so raycasts/overlap queries can't see it — arrival spots were hand-checked against all visible parts (body box and camera line).
