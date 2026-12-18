---
name: learn
description: Review the current session and record durable lessons in the project's Obsidian knowledge base — user feedback, approved and rejected approaches, verified fixes, mistakes, preferences and progress. Use when the user types /learn or asks Claude to remember what was learned, update the knowledge base, or reflect on the session.
---

# /learn — turn this session into durable knowledge

The knowledge base is an Obsidian vault named in the project's CLAUDE.md ("Knowledge base:" line). For Melt Ice it is `C:\Users\aavik\OneDrive\Documents\Melt Ice`. If no vault is named, ask once where to write, then stop.

## Steps
1. **Gather** what happened this session: the user's requests and corrections, what was built, what was tested (pass/fail), what was left untested, place/file versions. Use the conversation; don't re-read raw transcripts unless something is unclear.
2. **Sort each candidate lesson** into exactly one home, and drop it if it is trivial, one-off, or already recorded:
   - user feedback about how to work → `Preferences/User Preferences.md` or `Development Preferences.md`
   - taste → `Preferences/Visual Preferences.md` (general) or the project's `Art Direction.md` (project-specific)
   - a decision the user made → project `Design Decisions.md` (date, **decided**, reason)
   - something that broke and the rule now → `Lessons/Mistakes/Mistakes Index.md` (one line; a separate note only if it needs more)
   - a technique verified to work → the matching `Knowledge/...` note, plus one line in `Lessons/Proven Solutions/Proven Solutions Index.md`
   - a tried-and-compared approach → `Lessons/Experiments/`
   - status → project `Current Progress.md`, `Known Bugs.md`, `Roadmap.md`
3. **Read the target note before editing.** Update lines in place. If the new fact contradicts an old one, replace the old line and add `(changed YYYY-MM-DD)`; mark superseded ideas **outdated** rather than deleting knowledge that might matter.
4. **Label certainty**: confirmed (seen in code/tests), decided (user said), assumed. Never present an assumption as confirmed.
5. **Session log**: add one short note `Session Logs/YYYY-MM-DD <topic>.md` (≤ 15 lines: goal, outcome, versions, open items, links) and a line in `Session Logs/Session Log Index.md`. Skip for trivial sessions.
6. **Memory**: if a lesson should shape every future session (a rule, not a fact), also add/update a file in the project's auto-memory directory and its MEMORY.md index. Keep memory to rules and pointers; details live in the vault.
7. **Skills**: note whether an existing skill failed or a recurring task deserves a new skill. Don't edit skills here — list the proposal and suggest `/skill-improve`.
8. **Report** to the user: a short list of notes changed (with links), lessons added, conflicts found, skill proposals.

## Never
- Store secrets, credentials, account ids beyond what's needed, personal details, or raw conversation text. The vault syncs to OneDrive.
- Create empty or duplicate notes. Prefer editing an existing note.
- Record a lesson from one data point as a firm rule — mark it "seen once".
