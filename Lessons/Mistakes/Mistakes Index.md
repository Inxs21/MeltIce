# Mistakes Index
Links: [[Home]] · [[Lessons/Proven Solutions/Proven Solutions Index|Proven Solutions Index]]
Each entry: what went wrong → the rule now. Detail notes only when a lesson needs more than two lines.

- Assumed a landmark's facing and flipped the Frosty arch onto the ramp (props floated 35 studs up) → **confirm orientation conventions with a probe before building on them.**
- Imported model scaled with an absolute factor → a 7,000-stud gate → **scale relative to `source:GetScale()`.**
- Ground raycasts hit invisible boxes or the valley floor → floating props → **restrict raycast include lists; use an on-top check.**
- Built a hero waterfall that rim cliffs and pines hid from the arena → **screenshot hero features from the player's position right after placing.**
- Concluded "broken" from bad test setups (character drifting, cooldown triggered by the test itself) → **validate the test before the code.** See [[Testing in Studio Playtests]].
- Stopped a playtest the user had started → **only stop your own playtests; say so if you must.**
- Bonus written to a field the sale recomputes, then a bonus that compounded across trips → **trace a reward to where it is actually paid.**
- Full UI rebuild on every income tick → scroll resets → see [[Roblox GUI Patterns]].
- A rock with no ground under it fell back to the valley floor and grew to 150 studs, blocking the view of the Golem gate (v110) → **cap a placed model's height when its ground lookup fails; check sightlines from the approach.**
- Rocks sized only by height came out 1.3–1.6× as wide and swallowed a ramp and the waterfalls → **plan by footprint (`sizeOf`) against lanes, spawn points and features, not by height.**
- Map recipe called twice (duplicate layers, 33k parts) → **every recipe destroys its own old output first.**
