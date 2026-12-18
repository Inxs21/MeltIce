# Design Decisions
Links: [[Overview]] · [[Art Direction]] · [[Game Mechanics]]
Status key: **decided** = user said so. Newest first. When a decision is reversed, strike it and add the new one.

- 2026-12-18 **decided** (user brief) UI: no snow/icicle trim; nav Bag/Shop/Sell/Zones/Sanctuary; My Plot renamed Sanctuary (player-facing only); Zones menu teleports only to unlocked zones, server-validated, 3 s cooldown, free. Claude's calls (pending review): Deep Hollow card teleports to the village portal (its real entrance) and travel is refused inside the Hollow; `TravelBlocked` attribute as the hook for future combat/events.

- 2026-12-18 **decided** Glacier Caves = open grotto under an overhanging rock roof that rests on the existing ice arches (arches kept, not freestanding); scale should come from cliffs and landmarks, not a bigger playable map. Golem gate reduced from 128 to 64 studs to fit the brief's 4–6 player-height guide and sit *inside* taller cliffs (proposed by Claude; pending the user's approval of v110).

- 2026-12-18 **decided** Frosty's Den follows the four-angle sheet, but the climbs stay smooth ramps (steps are paint) for phone players; the Frozen Lake *lock* stays at the arena edge, the stone "Frozen Lake" gate at the top is decoration.
- 2026-12-17 **decided** Pets are placed by physically carrying them to your plot (Equip → carry → click a glowing spot). Reason: give players a reason to return to the sanctuary and see others' collections.
- 2026-12-17 **decided** Melter is not in hand on spawn; it sits in the hotbar.
- 2026-12-17 **decided** UI is a bespoke "enchanted ice" kit (faceted ice borders, glacier glass, gem buttons), not a generic simulator UI. No concept-sheet headings in real UI. My Plot is a teleport, never a menu. Example numbers in concept art are placeholders — never overwrite balance from art.
- 2026-12-17 **decided** Visibility over enclosure: players must see future zones from spawn; no boxes around Glacier Caves; remove trees/mountains blocking sightlines.
- 2026-12-17 **decided** Gates very tall, arenas roomy ("small in a world of big monsters").
- 2026-12-17 **decided** World is one continuous ascending mountain, linear: Hub → Meadow → Frosty → Lake → Golem → Caves. Not hub-and-spoke.
- 2026-12-17 **decided** Work zone by zone; stop for approval before the next zone.
- 2026-12-16 **decided** Map built as recipes from config (grid, box map underneath, paint on top), rebuildable.
- 2026-12-16 **decided** Bigger ice tiers must give better pets on average (strict value ladder). Income shown per second. Bag has a capacity limit to push selling. Reveal "drumroll" (1 in N stages) for ice bigger than Large.
- 2026-12-16 **decided** Animals wander in plots; no physical slot pads visible (spots appear only while carrying).
