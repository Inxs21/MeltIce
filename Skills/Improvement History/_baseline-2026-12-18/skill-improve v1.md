---
name: skill-improve
description: Evaluate and improve one of Claude's existing skills based on recurring weaknesses, user feedback and past mistakes — preserving the old version, testing the revision against representative tasks, and adopting it only if it is measurably better. Use when the user types /skill-improve, or when /learn proposes a skill change.
---

# /skill-improve — evidence-based skill revisions

Skills live in `~/.claude/skills/<name>/SKILL.md` (general) or `<project>/.claude/skills/<name>/SKILL.md` (project). Their documentation and history live in the vault's `Skills/` folder (vault path: project CLAUDE.md).

## Steps
1. **Pick one skill and one weakness.** Evidence required: a mistake note, user correction, or repeated rework. No evidence → stop and say so.
2. **Preserve** the current version: copy SKILL.md to `Skills/Improvement History/<skill>/<YYYY-MM-DD>-v<N>.md` in the vault (front matter keeps the skill name).
3. **Propose** a targeted change (smallest edit that addresses the weakness). Prefer removing or sharpening instructions over adding more.
4. **Test**: write 2–4 representative task prompts (including one where the old version failed). Use the Skill Creator skill (`skill-creator` plugin or `anthropic-skills:skill-creator`, whichever is available) to run old vs new and compare; if it is unavailable, compare by reasoning through each prompt with both versions and say that's what was done.
5. **Score** each version on: functionality (did it do the job), quality, consistency, time/steps, unnecessary tokens. Record in `Skills/Evaluation Results/<skill> <date>.md`.
6. **Adopt only if clearly better** on the weakness without regressing others. Otherwise keep the old version and record why.
7. **Update** `Skills/Skill Index.md` (version, date, one-line change) and tell the user what changed.

Never bulk-append instructions after a session. Never change a skill without saving the previous version.
