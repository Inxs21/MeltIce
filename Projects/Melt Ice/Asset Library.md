# Asset Library
Links: [[Importing 3D Packs into Roblox]] · [[Art Direction]]

## Packs and licences (confirmed)
| Pack | Role | Licence notes |
|---|---|---|
| LowPoly Winter Holiday Pack v1.1 | style anchor: bright, cohesive | must never be uploaded to a store/marketplace or used to train AI |
| Cenji LowPoly Winter Nature Pack (FREE) | nature props | no redistribution |
| LowPolyWinterStarter v1.0 | starter props | check its licence file before reuse elsewhere |
| Stylized Nature MegaKit (Quaternius) | meadow flora | CC0; imported ×100, grey — repainted flat |
| Kenney Modular Cave Kit | architecture (gate, corridor pieces) | CC0 |
| Rocks_100 | 55 rock models, textures kept, for the caves | see pack licence |
Source packs are in the user's Downloads folder; keep licence files with them.

## In the place
`ServerStorage.AssetLibrary/<Category>` (Trees, Rocks, Terrain, Ice, Lighting, Props, Buildings, Fences, Architecture, Rocks100, _Unused). Each model: pivot at bottom centre, attributes `NativeHeight`, `SourcePack`, `Licence`. Helper modules there: Importer, Repair, ImportColours, ImportIds, ImportParts.

## Placement convention
`put(name, at, facing, height)`: clone, `ScaleTo(source:GetScale() * height / NativeHeight)`, pivot `CFrame.new(at) * Angles(0, facing + π, 0)` (facing 0 → front looks +Z), paint-only (no collide/query/touch). Mostly-used heroes: HERO_01_AncientSnowyPine, TREE_01/09, ROCK_12/15 cliffs, SM_Ice_Crystal, SM_Icicles, PROP_10_LanternPost, PROP_01_FenceStraightSnowy, FROST_0x clusters.
