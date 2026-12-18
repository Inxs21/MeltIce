# Melt Ice — Technical Implementation Plan

Place: `GfxInxs's Place: 12162026_1` (placeId 119563474392188, universe 10788721221)

## 0. Decisions made up front

| Decision | Choice | Why |
|---|---|---|
| Authority model | Classic server-authoritative services over RemoteEvents. **Not** `Workspace.AuthorityMode = Server`. | Server Authority exists for movement prediction / rollback. It forces StreamingEnabled, Deferred signals, UseFixedSimulation, and bans `Destroy`, unseeded `math.random`, `Sound:Play`, and RemoteEvents inside simulation callbacks. The melt loop is a validated request, not a predicted physics mechanic. Revisit at Phase 7 (heat-gun PvP) as an explicit decision. |
| Input | Input Action System (`InputContext` / `InputAction` / `InputBinding`) in ReplicatedStorage. | `ContextActionService` is being sunset. One `Melt` action with keyboard + gamepad + touch bindings gives PC/mobile/console from one handler. |
| Device UI | `UserInputService.PreferredInput` + `GetPropertyChangedSignal`. | Replaces `TouchEnabled` guessing; correct on hybrid devices. |
| Ice state replication | **Attributes on the ice model**, not remotes. | `CurrentHealth` / `MaxHealth` / `IceType` replicate automatically, cost no bandwidth budget of ours, and the client health bar just reads them. Server stays the only writer. |
| Melt traffic | `MeltStart(target)` / `MeltStop()` only. Server ticks heat at a fixed 10 Hz and re-validates every tick. | No per-frame remote spam, so rate limiting is trivial and an exploiter gains nothing by spamming. |
| Data store keys | `User_{UserId}` | Required pattern for automated right-to-be-forgotten deletion; `userIds` passed to `SetAsync`/returned from `UpdateAsync`. |
| Art pipeline | Every piece of the map and every animal is a **recipe module** that builds and paints itself from numbers, on a 4-stud grid, from plain boxes. | Matches the stated build principles: rerunnable, fixable, no baked assets, no generated textures. |

## 1. Final project structure

```text
ReplicatedStorage
  Shared
    Config
      Palette          -- one colour family per material, flat + strokes
      GridConfig       -- grid size, zone origins, plot layout
      AnimalConfig     -- 20 species, rarity table, mutation table
      IceConfig        -- 5 ice types, spawn weights, respawn delays
      ToolConfig       -- 6 heating tools, melt dps, range, PvP stats
      ZoneConfig       -- 3 zones, unlock prices, pools
      EconomyConfig    -- value formula coefficients, passive income
      EventConfig      -- event defs + eligibility (Phase 6 stub)
    Types              -- strict Luau type exports
    Util
      Weighted         -- weighted pick, seeded RNG
      Build            -- box/paint primitives, grid snapping
      Format           -- number abbreviation, weight strings
    Input
      GameInput        -- InputContext + InputActions template
  Remotes              -- created at boot by RemoteManager

ServerScriptService
  Server
    Bootstrap                -- Script, the only non-module server script
    RemoteManager
    Services
      PlayerDataService      -- profile, session lock, autosave, BindToClose
      EconomyService         -- currency, authoritative sell price
      InventoryService       -- animal records, lock/favourite
      AnimalService          -- RNG rolls: species, weight, mutation
      IceService             -- spawn, melt ticks, ownership, respawn
      EquipmentService       -- ownership, equip, purchase
      SanctuaryService       -- Phase 4
      ZoneService            -- Phase 5
      ActivityService        -- Phase 6
      EventService           -- Phase 6
    Map
      MapBuilder             -- orchestrates recipes, idempotent rebuild
      Recipes
        Island, Plaza, Buildings, Props, Sanctuary, IceSpawns, Skybox
      AnimalBuilder          -- builds a species model from its spec

ServerStorage
  Generated                  -- cached built models (animals, ice)

StarterPlayer/StarterPlayerScripts
  ClientBootstrap            -- LocalScript
  Controllers
    InputController, MeltController, UIController,
    InventoryController, EffectsController

StarterGui
  HUD, AnimalReveal, Inventory (Phase 3), EventInvitation (Phase 6)

Workspace
  Map
    Zones/{SnowyMeadow,FrozenLake,GlacierCaves}
    Village, EventArena, SanctuaryPlots, IceSpawnPoints
  ActiveIce                  -- live ice models
```

## 2. Map grid

4-stud grid. Island origins, matching the concept art:

| Area | Origin (x, z) | Footprint |
|---|---|---|
| Village / plaza / arena | 0, 0 | 240 x 240 |
| Sanctuary plot ring | radius 96 | 20 plots, 28 x 28 each |
| Snowy Meadow (Zone 1) | -300, -80 | 200 x 180 |
| Frozen Lake (Zone 2) | +300, -80 | 200 x 180 |
| Glacier Caves (Zone 3) | 0, +300 | 220 x 180 |

Bridges connect each zone to the plaza. A ring wall + painted backdrop hides the edge of the world; everything outside is sea plane.

## 3. Phase order and exit criteria

| Phase | Exit criterion |
|---|---|
| 1 | Place rebuilds from scripts; configs load; data profile saves and reloads. |
| 2 | **Vertical slice:** walk up to ice, hold to melt, ice cracks and shatters, animal reveals with rarity/weight/mutation, lands in inventory. |
| 3 | Sell for coins, buy the next heat gun, see it change melt speed. |
| 4 | Place animal in sanctuary, passive coins tick. |
| 5 | Unlock Zone 2 and 3; full HUD. |
| 6 | Activity tracking, invitation UI, Big Ice Drop. |
| 7 | Temperature combat, Ice Rush. |
| 8 | Steal the Frozen Egg, The Black Ice Incident. |
| 9 | Persistence hardening, exploit pass, mobile, perf. |

## 4. Exploit surface tracked from Phase 1

- Client never sends damage, price, animal identity, or currency. It sends only "I am aiming at this model".
- Server re-validates per tick: tool owned, tool equipped, target is a live ice model, within `range + 4` slack, line of sight, zone unlocked, ownership not held by another player.
- Ownership released on: disconnect, character death, 3 s without a melt tick, or distance break.
- Reward delivery is idempotent, keyed on the ice model's unique id, so a duplicated shatter cannot pay twice.
- Sell price is recomputed server-side from the stored record, never read from the request.
