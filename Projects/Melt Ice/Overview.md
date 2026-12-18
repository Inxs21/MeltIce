# Melt Ice — Overview
Links: [[Home]] · [[Current Progress]] · [[Architecture]] · [[Game Mechanics]]

**What it is:** a Roblox collection simulator. Players melt randomly spawned ice blocks with heat tools to rescue frozen animals, then sell them or place them in a personal sanctuary for passive income. Coins buy better tools, zone unlocks and sanctuary slots. Optional PvP server events were in the original brief (not built — see [[Server Events]]).

**Audience:** younger Roblox players (about 8–15). Mobile, PC and console.

**Identity:** cozy, enchanted, cartoony low-poly winter world; blue-hour sky, warm lanterns, cyan crystals. Original identity — inspired by the loop of Chop a Tree / Grow an Egg / Fisch-style sims, not copying them. See [[Art Direction]].

**World shape (decided):** one continuous ascending mountain, linear progression, each zone higher:
Hub (y 7) → Snowy Meadow (27) → Frosty's Den (42) → Frozen Lake (67) → Golem's Hall (87) → Glacier Caves (117). A portal from Portal Point leads to the Deep Hollow map for rarer ice.

**Where it lives**
- Roblox Studio, Team Create place "GfxInxs's Place: 12162026_1". Pick it by name from `list_roblox_studios` (the studio id changes every session).
- No local code repo: the source of truth is the place itself (scripts in ServerScriptService / ReplicatedStorage / StarterPlayer). Saves create place versions.
- This vault holds the knowledge; the game is not version-controlled outside Roblox's version history.

**Original brief highlights (decided, binding):** server-authoritative gameplay and secure persistence; no pay-to-win; no paid random rewards; no Robux purchases until economy/retention are tested; idempotent rewards; never overwrite a profile after a failed load.
