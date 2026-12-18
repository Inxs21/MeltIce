# Known Bugs and Unverified Items
Links: [[Current Progress]] · [[Testing in Studio Playtests]]
_Remove an entry once verified fixed; note the version._

## Unverified (built, not yet tested)
- Real phone/tablet: UI only checked by layout maths (windows scale ≈0.47 on phones; small text may be hard to read). Den/map navigation on touch not tried.
- Second player: placing on another player's plot is impossible by design (server uses only `plotOf[player]`) but never tested with two clients.
- Melting after the "must hold the melter" change (v98) not exercised end-to-end.
- Place-spot ProximityPrompt triggered by key press not tested (mouse click is).
- Your Plot marker final size (12×4.4 studs) not screenshotted.
- Frosty's Den (v106): waterfall glow was dimmed after the last playtest screenshots; performance on low-end devices not measured (Den adds ~1,550 parts, 42 lights).

- Glacier Caves (v110): not checked on a phone or low-end device; adds ~2,550 parts and 36 lights (mostly paving, roof facets, icicles).

- UI v116 on phones: menus are height-limited (~0.46 scale at 812x375) so text is small; a compact phone layout would fix it. Not tested on a device.
- Locked-zone teleport refusal was verified by code and bad-id tests only; the test profile has every zone open.

- Refinement pass (v117–v124), not yet verified:
  - Satchel HUD "Almost full" / "FULL" states (only 0/6 was seen in the Hollow; the hide outside the Hollow was confirmed);
  - a real animal toast from melting (the layout was previewed with sample data);
  - the first hover after entering a new zone;
  - SellMany exploit paths (a test against the real profile was blocked; the code was reviewed);
  - phones and controllers.
- Path clutter fixes (v124) were made on the live map only. `Recipes.LakeArt`, `Recipes.Meadow` and `Recipes.Hub` would put the cliffs, sled, shelter, campfire and plaza snowbank back if the map were rebuilt from recipes. The moved originals are in `ServerStorage.MapBackups.PathClutter_v122`.
- Meadow v128: the hill mesh (SNOW_16) is a plateau with vertical sides, so hills are buried to 72% and show only a 3.5–7 stud dome; elevation reads as gentle, not dramatic. The centre of the field stays flat because the ice grid needs it. Seven spawn points had no free spot, so the hill over them was removed instead.
- Lamp posts on stair edges (26, the report's `onPaths`) get no collider, so they stay walk-through.

## Known weak spots
- ~~Ice spawn `Spawn_1` (GlacierCaves) inside IcePillar1's collision box~~ — **fixed 2026-12-18, v111**: `Recipes.Caves` steps any spawn point inside a pillar 12 studs out (now (-343,117,-679), attribute `MovedBy`). Verified ice spawns there with a clear line of sight.
- The Golem-side frozen waterfall behind Frosty's arena is mostly hidden from the arena floor by rim cliffs and pines; visible from the Lake side and from above.
- Robux-related Open Cloud permissions on the experience were left in an unusual state in an earlier session (asset:read/write off, several risky scopes on). The user manages these; see [[Roblox Studio MCP]].
