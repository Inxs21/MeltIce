# Faceted Modelling in Roblox
Links: [[Animal Model Style]] · [[Importing 3D Packs into Roblox]] · [[Roblox Studio MCP]]
_Reusable technique for bevelled, low-poly shapes without spheres or uploads. Verified in Studio on 2026-12-18._

## Bevelled (chamfered) block
For a block of size (a, b, c) and bevel depth d, at CFrame `cf`, intersect it (`GeometryService:IntersectAsync(base, cutters)`) with three cutters:
- Rotated 45° about Z: size `(w, w, big)`, where `w = (a/2 + b/2 − d)·√2`. This cuts the four edges parallel to Z.
- Rotated 45° about X: size `(big, wx, wx)`, where `wx = (b/2 + c/2 − d)·√2`.
- Rotated 45° about Y: size `(wy, big, wy)`, where `wy = (a/2 + c/2 − d)·√2`.
`big` is any length beyond the block, for example 2 × its largest side. Each call takes about 15–35 ms in Edit and returns an `IntersectOperation` with `SmoothingAngle` 0 (flat shaded).

## Make facets read: tone bands
Flat shading alone barely separates faces under soft ambient light (night or blue-hour scenes), so a bevelled block looks like a rounded blob. After bevelling, **intersect the result again** with three slabs:
- top: above `b/2 − d`;
- middle: between ±`(b/2 − d)`;
- bottom: below `−(b/2 − d)`.
Colour them +1 / 0 / −1 tone steps. In HSV this is about V ×1.15 and S ×0.8 for the top band, and V ×0.75 and S ×1.1 for the bottom band.
Gotcha: passing the base, the three bevel cutters **and** a slab to one `IntersectAsync` call gave a wrong result (a full box with z-fighting). Do it in two steps: bevel first, then intersect the bevelled result with each slab.

## Painting regions on a solid
To give one solid two colours, for example a patch or a belly, split it by a plane instead of adding a block:
- `IntersectAsync(solid, {halfSpaceCube})` gives the painted side;
- `SubtractAsync(solid, {halfSpaceCube})` gives the rest.
A half-space cube is a big cube with one face on the plane. **Build its CFrame with `CFrame.fromMatrix` from any basis that has one axis along the plane normal.** `CFrame.lookAt(c, c + n)` breaks when n is vertical.

## Gotchas (verified 2026-12-18)
- **Slivers break unions.** A tone-band edge that lands exactly on a region edge leaves a solid about 0.001 thick. `UnionAsync` with that sliver gave a merged mesh whose bounds were 951 studs tall, and the model scaled down to dust. Drop any piece whose smallest side is under 0.02 before merging.
- **Merge per colour:** union every part that shares (paint, colour, tone) into one mesh, then set `UsePartColor = true`. An animal ends up with 11–18 meshes. 240 clones added no draw calls (identical meshes batch); the cost is triangles.
- Unparented parts work as GeometryService inputs and outputs, so there's no need to parent scratch geometry.

## Rules
- Build in Edit and save as templates. Clone at runtime and never run solid modelling while the game is running.
- Curves are stepped chamfers, or chains of short angled blocks (horns, tails, serpents).
- Fur and feather edges are rows of wedges.
- Thin flat parts for eyes and faces; no decals. They survive recolours and cost almost nothing.
