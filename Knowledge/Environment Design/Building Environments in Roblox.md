# Building Environments in Roblox
Links: [[Art Direction]] · [[Asset Library]] · [[Roblox Studio MCP]] · [[Frozen Waterfall Approaches]]

## Method that worked (Melt Ice)
1. Plan on a grid in a config module (all coordinates in one place).
2. Build a **box map** (simple collidable parts) first; test walking with bots/navigation.
3. Paint with imported models on top as **paint-only** (CanCollide/CanQuery/CanTouch false). Add invisible collision only where needed (gate pillars, arena fences).
4. Every area is a **recipe** module with `build(parent)` that destroys its own old folder first → re-runnable, deterministic (seeded `Random`).
5. Screenshot from player height and from above; iterate.

## Rules learned
- Ramps: keep under ~15°; use switchbacks; fit ramp ends to real ground with raycasts. Visual stairs = paving rows + step lips painted on a smooth ramp (phone-friendly).
- Ground checks: raycast against the box map only (`Include` Islands/Ascent). Use `onTop` (|hit − surface| < 2.5) so props don't pass over drops and float.
- Never trust a landmark's orientation by assumption — confirm which way LookVector points (Frosty's landmark looks *into* the arena).
- Rim cliffs and pines easily hide features: after placing a hero feature (waterfall), screenshot from the arena floor and clear the line of sight.
- Lights: dozens are fine; hundreds overexpose. PointLights ~13–22 range, 0.6–1.8 brightness. Dedupe.
- Imports: `ScaleTo(source:GetScale() * factor)` — an absolute factor once produced a 7,000-stud gate.
- Cave roofs: overlapping slabs tipped ±0.2 rad read as faceted rock from below; leave them CanQuery=true so the default camera pops under the roof instead of hiding the player. Cover the slab edges with rock models or they read as boxes from afar.
- Waterfalls: snow ledges on every tier make a fall read as a banded pillar — ledge only on the top tier.
- Before placing decoration on a gameplay floor, guard with a spawn-point/lane clearance check.
- Masonry from parts: stone courses with 0.34-stud gaps over a dark mortar core; voussoirs at angle `a − π/2`; a proud keystone.
