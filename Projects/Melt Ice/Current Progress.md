# Current Progress
Links: [[Home]] · [[Roadmap]] · [[Known Bugs]] · [[Session Logs/Session Log Index|Session Logs]]
_Last updated: 2026-12-18. Update this whenever a phase lands (place version + what was verified)._

## Done (confirmed by playtest unless noted)
| Phase | Place version | Notes |
|---|---|---|
| MVP systems: ice, melting, animals, inventory, sanctuary income, shop, gates, portal + Deep Hollow, reveal drumroll, conveyors/teleports | ≤ v39 | value ladder verified increasing by tier; persistence verified across restart |
| Hub redesign (village, plaza, shop street, sanctuary neighbourhood, lighting) | v61 | user approved and moved on |
| Ascending world graybox | v75 | walk test all legs; locked gates held 8/8 |
| Snowy Meadow + Frosty's entrance art pass | v81/v84 | |
| Frozen Lake + Golem entrance | v85 | |
| UI pass 1 (HUD, Bag, Shop, Sell) | v92 | |
| UI pass 2 — "ice kit" visual language | v94 | |
| Gameplay/UI refinements: Equip→carry→place pets, Your Plot marker, compact HUD, nav column, Bag scroll fix, centred windows, 360° pet preview, melter not equipped on spawn | v98 | see [[UI Design]], [[Game Mechanics]] |
| Frosty's Den rebuilt to four-angle sheet (masonry gate, fenced arena, layered waterfalls, stairs + Frozen Lake gate) | v106 | walk test + fence collision checked; not on a phone |
| UI overhaul: wide ice nav (Bag/Shop/Sell/Zones/Sanctuary), no snow trim, bigger centred menus, Zones teleport menu, secure zone teleports, My Plot → Sanctuary | v116 | playtest: all 4 zone teleports + Sanctuary, cooldown, bad ids, TravelBlocked; locked cards via fake-profile preview; console clean. Not tested: real phone/tablet, server-side locked-zone refusal with a real locked profile |
| Refinement pass, 2026-12-18. **Gameplay and UI:** Bag sort with 6 keys and a direction, multi-select selling with confirmation, standalone Sell button removed, hotbar hidden while menus are open, animal and purchase toasts, Zones status chips flattened, portal prompt lowered and ThawPad removed, Deep Hollow satchel HUD. **Fixes and map:** the "15K one-time purchase" was a Format.coins display bug (the real price is 150K, and the server never charged twice); hover stutter fixed (Highlight moved under the camera, plus a warm-up); Part aurora removed; `Recipes.Colliders` adds 1,217 invisible colliders; path clutter cleared. | v124 | Verified: walk tests (fences, rocks 7/7, trees and posts blocked where reachable), first-hover frame 42 ms (was 120–175), sort order, select and confirm with nothing sold, toasts (preview data), satchel at 0/6 and hidden outside, console clean. See [[Known Bugs]] for the untested items. The Meadow redesign followed in v128 (next row). |
| Snowy Meadow landscape (`Recipes.MeadowNature`, new MapBuilder stage after Meadow): 21 walkable snow rises (rim banks + knolls), stream rebuilt as a meander of varying width with banks, frozen stretches and a log crossing (footbridge kept), 44 full-crowned trees layered background/mid/foreground plus rocks, stumps, logs and bushes; 40 ice spawn points re-seated off the new features (count kept at 102) | v128 | Walk tests: trail 8/8, stream crossings 11/11, hills reached on top 20/21 (one stops at a crest tree); 64 live Meadow ice blocks, none on a hill, nearest prop collider 9.6 studs; console clean. Shots: `Reference Images/v125 Meadow`. Not tested: phone, low-end performance. **Awaiting the user's review.** |
| Animal expansion Phase 1: pipeline proof. `ServerStorage.AnimalForge` (Facet/Forge/Kit + recipes) builds faceted templates into `ReplicatedStorage.AnimalModels`: Snowshoe Hare, Narwhal, Frost Phoenix. **Not wired into gameplay yet** (Phase 2). | v134 | Screenshots in `Reference Images/Animal Style/phase1` (3× detail, Meadow player view, Golden repaint). Crowd test, 240 pets in a playtest: +1 ms render vs old pets, draw calls flat, 0.85–1.2M triangles. Console clean. Not tested: phone, reveal viewport, Sanctuary placement. **Awaiting the user's review.** See [[Animal Collection]]. |
| Glacier Caves + Glacier Golem gate + their climbs rebuilt to the concept (`Recipes.Caves`) | v110 | walk test lake→gate→arena→caves passed; locked Caves gate held (straight + jumping); console clean; ~60 FPS in Studio; not on a phone |

## Waiting on the user
- ~~Approval of Glacier Caves v110~~ — approved 2026-12-18.
- **Review of the Snowy Meadow redesign (v128)** before the next zone.
- ~~Approval of the 50-animal expansion proposal~~: approved 2026-12-18 ("start phase 1").
- **Review of animal Phase 1 (v134):** the 3 test models and crowd numbers. Then Phase 2 (configs and rolls). Still open: the "Ancient" tier name, and whether Deep Hollow drops only its exclusives.

## Not built (decided or open)
- Guardian combat (Frosty, Golem are stand-in figures only) — [[Guardians]]
- PvP server events — [[Server Events]]
- Robux purchases — deliberately deferred

## Untested / open checks → [[Known Bugs]]
