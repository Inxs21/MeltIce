# Roblox Studio MCP — field guide
Links: [[Testing in Studio Playtests]] · [[Importing 3D Packs into Roblox]] · [[Building Environments in Roblox]]
_Verified across the Melt Ice sessions (Dec 2026). Tools are deferred: load with ToolSearch `select:mcp__Roblox_Studio__<name>` before calling._

## Connection
- Provided by the Claude desktop app / Roblox Studio plugin, **not** by `~/.claude.json`. Don't recreate it.
- `~/.claude/settings.json` holds Roblox's StudioMCPHook hooks (PostToolUse, UserPromptSubmit, Stop, PostToolUseFailure). Leave them alone.
- **The studio id changes** whenever Studio reconnects (it happened every session). On "studio_id is not connected": call `list_roblox_studios` and pick by place name.
- Blank/dark `screen_capture` = Studio not in front or minimised. Bring it forward (computer-use `open_application("Roblox Studio")`) and retry.

## Tools used and how
| Tool | Use |
|---|---|
| list_roblox_studios / get_studio_state | find id, Edit vs Play mode |
| execute_luau (Edit / Server / Client) | inspect and build; Edit changes persist, Play changes don't. Yield (`task.wait()`) in big loops; parent big subtrees in chunks |
| script_read / script_grep / multi_edit | read and edit scripts; `multi_edit` with empty old_string + className creates a script. Edit datamodel only — works even during a playtest |
| screen_capture (Edit / Client) | review visuals; pass camera_position + look_at_position for exact views |
| start_stop_play | playtests. Client script changes need a restart to take effect |
| character_navigation (Client) | walk tests: path the character to a point; check position after |
| user_mouse_input | real clicks in GUI space (y excludes the 58 px top-bar inset; viewport y = mouse y + 58) |
| get_console_output | check errors after a playtest |
| save_place | creates a new place version (Team Create). Save at the end of a requested change, not after every edit |
| open_cloud_invoke / upload_image / get_permissions | Open Cloud uploads; depends on experience permissions |

## Workflows that work
- **Rebuild one map recipe from Edit without restarting**: clone the ModuleScript, `require` the clone, call `build(workspace.Map)`, destroy the clone. (Plain `require` returns the cached old version.)
- **Before big changes**: clone affected folders into `ServerStorage.MapBackups/<Name_vNN>` or `UIBackups`.
- **Walk test**: Server `PivotTo` the character to a start, `character_navigation` to targets, read HumanoidRootPart position. For collision tests, MoveTo through the barrier and read where it stopped.
- **Measurements from Server, not Client**, for anything the server owns (WalkSpeed, anchoring). Client-side changes don't reach the server.
- `execute_luau` can't reach live module instances in Play; drive the UI with `user_mouse_input`, read PlayerGui, or fire remotes.
- DataStore writes only work from the Server datamodel during Play (Edit gets "502 Access forbidden").

## Errors seen and fixes
- "Edit datamodel is not available in Play mode" (older behaviour) → use Edit-capable tools or stop *your own* playtest. Never stop a playtest the user started without saying so.
- `GetBoundingBox is not a valid member of Folder` → map groups are Folders; compute extents from descendant BaseParts.
- "Request timeout" on huge execute_luau → split work, yield per chunk.
- Luau pattern errors in ad-hoc scripts ("invalid pattern capture") → use `string.find(s, x, 1, true)`.
- Parts parented under the Camera can't be clicked; CanQuery=false parts let clicks pass through.
- Upload refused "not inside a directory approved for uploads" → the user adds an upload directory in Studio's MCP settings.
- Upload refused "Scope 'asset:read' has not been granted" → experience-level Open Cloud permissions (`has_own_permissions: true` means edit *that experience's* page, not the default). `request_permission_change` returns ELICITATION_UNSUPPORTED here, so the user must change it. Never enable risky scopes yourself.
- `game:GetObjects("rbxassetid://ID")` works in Edit for Model assets; "Invalid XML" means the id is a Mesh, not a Model.

## Permissions stance
Never enable spend-Robux, publish, datastore-delete or secret scopes. If `get_permissions` shows risky scopes on, tell the user rather than using or changing them.

## Exporting scripts to git (verified 2026-12-18)
`execute_luau` output is cut at 100,000 characters, and anything over Claude Code's token limit is saved to a tool-results file instead of entering context. So: collect every non-backup script into a JSON array (`{path, kind, source}`), base64 it in Luau (bit32), keep it in `_G` (the Edit VM persists between calls), and return it in 95,000-character slices prefixed `S01:`…`S12:`. Base64 is token-dense, so each slice is saved to a file rather than shown. A Python script (`python -I`) joins the slices, decodes and writes Rojo-style files into `src/`. Check one or two file sizes against `#script.Source`. 756 KB of source = 12 slices.
