# Importing 3D Packs into Roblox
Links: [[Asset Library]] · [[Roblox Studio MCP]]

1. **Evaluate first**: list files, read licences, view previews, scan GLB triangles/sizes/colours. Pick one pack as the style anchor; exclude clashing ones (e.g. realistic thin-branch trees). Roblox mesh limit 20,000 triangles.
2. **Import**: the user bulk-imports files in Studio (Assets tab / 3D importer). Uploading via Open Cloud depends on permissions that were often missing.
3. **Expect**: grey MeshParts (one per glTF primitive), 1 m = 1 stud, top model named "Scene"; glTF (x,y,z) → (−x, y, −z). Quaternius FBX came in ×100.
4. **Repair colours**: match MeshParts to glTF primitives by size/position (greedy, cheapest first) and apply `baseColorFactor` converted linear → sRGB; Neon for emissive, SmoothPlastic otherwise.
5. **Promote** into `ServerStorage.AssetLibrary/<Category>`: pivot bottom centre, front −Z, attributes NativeHeight / SourcePack / Licence. Remove scripts that came with imports.
6. Don't import both FBX and GLB of the same model. Keep source textures and licence info.
