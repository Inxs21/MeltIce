# Testing in Studio Playtests
Links: [[Roblox Studio MCP]] · [[Lessons/Mistakes/Mistakes Index|Mistakes Index]]

- A measurement can lie. Before trusting "it doesn't work", check the test: the character may be walking on its own (Studio input leaks), a cooldown your test triggered may block the next call, the conveyor may already have moved you off the lane.
- Freeze the test character from the **Server** (WalkSpeed 0, JumpPower 0, AutoRotate false).
- Restart the playtest after client script edits.
- Screenshot loops: animations torn down before capture → loop the effect in a background thread while capturing.
- End every phase with: walk test of each leg, gate/collision checks, console check (only `[Melt Ice] server ready`), player-height screenshots, save.
