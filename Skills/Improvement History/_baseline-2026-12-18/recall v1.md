---
name: recall
description: Retrieve only the knowledge relevant to the current task from the project's Obsidian knowledge base — past decisions, preferences, similar solved problems, known mistakes, and applicable skills — and present a short brief. Use when the user types /recall, at the start of substantial work, or when Claude needs project history it doesn't have in context.
---

# /recall — targeted retrieval, not a vault dump

Vault: named in the project's CLAUDE.md ("Knowledge base:"). For Melt Ice: `C:\Users\aavik\OneDrive\Documents\Melt Ice`.

## Steps
1. **Frame the query**: the task (from the user's words or the argument), the project, and 3–8 keywords plus synonyms (e.g. "waterfall, cascade, frozen fall, cliff").
2. **Always skim** (headings and the relevant section only): `Home.md`, the project's `Current Progress.md`.
3. **Search** with Grep (case-insensitive, `output_mode: files_with_matches` first) across the vault, excluding `.obsidian` and image files. Rank: project notes > Knowledge > Lessons > Session Logs.
4. **Read narrowly**: open the top 3–6 files, read only the matching sections (use offsets). Follow at most one hop of `[[links]]` when a note points to the real answer.
5. **Always check** `Lessons/Mistakes/Mistakes Index.md` and the relevant `Preferences/` lines for the task's area.
6. **Check skills**: `Skills/Skill Index.md` for a skill that fits the task.
7. **Flag staleness**: anything marked assumed/outdated, dated long ago, or contradicting the live project state. For live facts (code, Studio state), say they must be verified against the actual project before use.
8. **Brief** (≤ ~25 lines): relevant decisions · preferences to respect · prior solutions · mistakes to avoid · open bugs touching this area · skills to use · note paths cited.

Never load whole folders or the whole vault into context.
