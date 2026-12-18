# Balance model (Python)
Exact replica of `AnimalService` odds and `EconomyConfig.sellValue`, used for the 50-animal proposal (2026-12-18). It matched the live odds for all four zones.
Layers: `roster_model.py` (proposal v1) → `tune.py` (analytic EV by tier) → `v2.py` → `v3.py` (the proposed numbers) → `tables.py` (markdown tables). Run with `python -I tables.py` from this folder.
Once the configs change in the place, the Luau code is the source of truth: re-verify there, and update this model if the formulas change.
