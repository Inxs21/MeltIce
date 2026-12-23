# Melt Ice — exported place scripts

A read-only mirror of every script in the Roblox place "GfxInxs's Place: 12162026_1" (placeId 119563474392188). **The live place in Studio is the source of truth**; these files exist so changes can be versioned and reviewed on GitHub.

- Layout follows the place: `ReplicatedStorage/`, `ServerScriptService/`, `StarterPlayer/`, `ServerStorage/AssetLibrary/`, `ServerStorage/AnimalForge/` (edit-time animal model builder and recipes; never runs in game).
- File names use Rojo's convention: `.luau` = ModuleScript, `.server.luau` = Script, `.client.luau` = LocalScript; a script with children is a folder with an `init` file.
- Left out on purpose: `ServerStorage.MapBackups`, `ServerStorage.UIBackups` (old copies) and `ServerStorage.ImportStaging` (third-party free models).
- Refreshed after each phase by exporting through the Studio MCP connection (method: `Knowledge/Roblox Development/Roblox Studio MCP.md`, section "Exporting scripts to git").

Last export: 2026-12-22, 99 scripts. Synced 23 scripts changed or added in Studio since the 2026-12-21 sync (guardian fights, Golem den, map audit, phone and tutorial fixes); lengths and checksums matched Studio. `ServerStorage/AnimalForge/ToolRecipes/` holds the held-tool recipes; their built models live in `ReplicatedStorage.ToolModels` (models, not scripts).

Previous: 2026-12-18, place v151, 83 scripts, full mirror.

Earlier: 2026-12-18, place v128, 61 scripts. `ServerStorage/AnimalForge/` (6 modules) added at v134; written here first and copied into Studio, sources checked to match.
