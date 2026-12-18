# Server Authority Checklist
Links: [[Architecture]] · [[Game Mechanics]]

For every remote:
- Validate type, finiteness (reject NaN), integer-ness and range of every argument.
- Re-derive identity from `player` (e.g. their own plot) — never take a target owner from the client.
- Check proximity on the server (HRP distance) for physical actions.
- Rate-limit; make rewards idempotent (claim once, record id).
- Never accept prices, damage, attributes, balances or outcomes from the client.
- Session-only state (carried pet) should never be persisted, so it can't be duplicated.
- Test rejections explicitly: too far, occupied, out of range, wrong type, repeat request.
