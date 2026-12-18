# Melt Ice — project instructions for Claude

This folder is both the **Obsidian knowledge base** and the Claude project folder for Melt Ice, a Roblox collection simulator built in Roblox Studio through the Roblox Studio MCP.

Knowledge base: `C:\Users\aavik\OneDrive\Documents\Melt Ice` (start at `Home.md`).
Project notes: `Projects/Melt Ice/` — Current Progress, Design Decisions, Architecture, Known Bugs, Roadmap.
Studio place: "GfxInxs's Place: 12162026_1" (Team Create). Get the studio id from `list_roblox_studios` every session.

## Before substantial work
1. Run /recall for the task (targeted search; never load the whole vault).
2. Check the live place before trusting notes about code or map state.
3. Use the `roblox-mcp` skill for Studio work, `visual-review` for anything built from references.

## Binding rules (from the user's briefs)
- Server-authoritative everything: currencies, inventory, RNG, purchases, damage, rewards, zone access. Never trust client values. Rewards idempotent. A failed data load never overwrites a profile.
- No pay-to-win, no paid random rewards, no Robux purchases until the economy is tested.
- Preserve working systems, player data, balance values and the ice UI style during redesigns. Back up before replacing major structures. Concept-art numbers are placeholders.
- Work phase by phase; stop for approval. Glacier Caves v110 was approved on 2026-12-18. Redesign one zone at a time and stop for review.
- Only original or properly licensed assets; respect pack licences (see `Projects/Melt Ice/Asset Library.md`).
- Don't reset or alter the user's test profile; restore anything a test changed.

## After work
- Verify (playtest, walk test, console, player-view screenshots), save the place, report what wasn't tested.
- Run /learn (or offer to) after meaningful sessions: update Current Progress, decisions, lessons.
- When a note is wrong, fix it in place and date the change; mark superseded facts outdated.

## Never store in the vault
Secrets, keys, tokens, passwords, Roblox credentials, account details, personal info, raw transcripts.
