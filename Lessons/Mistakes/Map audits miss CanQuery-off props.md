# Map audits miss props that have CanQuery off
_2026-12-18, v124 refinement pass_

**Mistake:** The path-clutter audit used raycasts and `GetPartBoundsInBox`. Neither one sees parts with `CanQuery = false`, and in Melt Ice that's most decoration (about 18,800 parts). The audit reported the Lake stairs as clear while big snow-cliff chunks stood on the steps.

**Fix:** Do the geometry yourself.
1. Turn each part's sampled corner points into the path part's object space with `PointToObjectSpace`.
2. Test them against the walk zone: from the surface up to +6 studs, staying inside the edges.
3. Sample at least 5×3×5 points per part; a 3×3×3 grid missed several overhangs.

Moving a cliff straight out from one ramp can push it onto a neighbouring switchback ramp. Try 24 directions and keep the shortest move that clears every ramp.

**Related:** `Recipes.Colliders` gives each solid prop one invisible collider with CanQuery and CanTouch off. Those colliders block walking only, never the melt beam or clicks. Walk-test results: thin posts let the character slide round them (normal), and props on sea ledges can't be tested because the character falls.

## Also learned in the Meadow pass (v125–v128)
- **Imported hill meshes can be plateaus.** Measure the profile with downward raycasts before using one as walkable ground. SNOW_16_HillMedium has near-vertical sides up to 75% of its height; bury it to 72%.
- **Walk tests that teleport the character need about 1.2 s to settle** before `MoveTo`. With 0.5 s, the character was still landing and the test reported false "blocked" results.
- **Modules required in Studio's plugin VM are cached between runs.** Run edited recipes from a fresh `:Clone()`, or you get the old code's results.
