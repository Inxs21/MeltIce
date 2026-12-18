# 2026-12-18 — UI overhaul and zone teleport
Links: [[Session Log Index]] · [[UI Design]] · [[Architecture]]
- New nav (5 wide ice buttons), icons/thumbnails cut from the concept, generated nine-slice frames; snow trim removed; windows centred right of the nav and larger; Zones menu + `TravelTo("zone:<id>")` with server unlock check, safe arrival, cooldown, frost transition; Sanctuary rename. Saved v116. Backup `ServerStorage.UIBackups.BeforeUIOverhaul_v111`.
- Tests: all zone teleports and Sanctuary in playtest, cooldown, invalid ids, TravelBlocked; locked UI via fake-profile preview; console clean.
- Open: user review; phone layout small; real locked-profile test.
