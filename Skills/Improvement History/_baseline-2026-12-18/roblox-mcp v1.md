---
name: roblox-mcp
description: Operating procedure for working on a Roblox place through the Roblox Studio MCP tools — connecting, building with execute_luau, editing scripts, playtesting, walk tests, screenshots and saving — including the verified error fixes. Use for any Roblox Studio task done through mcp__Roblox_Studio__ tools.
---

# Roblox Studio through MCP

Full field guide (tools table, errors, permissions): vault note `Knowledge/Roblox Development/Roblox Studio MCP.md` in `C:\Users\aavik\OneDrive\Documents\Melt Ice`. Read the section you need.

## Every session
1. Load the tools you need with ToolSearch (`select:mcp__Roblox_Studio__...`).
2. `list_roblox_studios`; pick the instance by place name. Ids change between sessions — never reuse an old id.
3. Inspect the real state (script_read / execute_luau probes) before changing anything. Notes may be stale.

## While building
- Back up folders you are about to replace (ServerStorage backups) before major changes.
- Big edits: yield inside loops, parent in chunks.
- Re-run a recipe module: clone it, require the clone, run, destroy the clone.
- Paint-only decoration; add invisible collision deliberately.

## Testing
- Start your own playtest; never stop one the user started without telling them.
- Restart play after client-script edits. Walk-test with character_navigation; measure from the Server.
- Check `get_console_output`; screenshots from player height (Client) plus one overview.

## Finish
- Stop play, `save_place` once at the end of the requested change, report the version and what was not tested.

## Known fixes
- "studio_id not connected" → re-list. Blank screenshot → bring Studio to front. Upload scope errors → the user fixes experience permissions; never enable risky scopes.
