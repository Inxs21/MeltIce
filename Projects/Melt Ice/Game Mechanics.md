# Game Mechanics
Links: [[Economy]] · [[Architecture]] · [[Guardians]]

## Ice and melting (confirmed)
- Ice tiers Small / Medium / Large / Ancient / Golden, configurable in IceConfig; respawn with random delay.
- One player claims a block when they start melting; released on leave/idle/disconnect.
- Server validates tool ownership, range, permission, rate, and **line of sight: the ice must be the first thing hit** (checked from three heights) — fixed after players could melt through trees.
- Melting requires the melter **in hand** (v98); the hint tells players how to take it out.

## Animals (confirmed)
- 20 species, Common → Mythical; weight, size and mutation rolled by the server.
- Bigger ice → strictly better average value (value ladder test passed).
- Reveal drumroll for ice above Large: stages "1 in 5 → 27 → 137 → … → 1 in N" using base-rarity odds of the animal (not per-ice odds, which made rare ice feel deflating).

## Sanctuary (confirmed, v98)
- 20 plots in one neighbourhood south of the plaza; animals wander inside the yard.
- Bag → **Equip** → the player carries the pet (visible, welded model) → at own plot, free slots glow (client-only rings with ClickDetector + ProximityPrompt) → server `place(slot)` checks own plot, slot free and in range, within 30 studs, record valid. Income starts only after placement. Carried pets can't be sold. Taking out the melter, dying or leaving puts the pet away.

## Zones and travel (confirmed)
- Gates are coin unlocks (Frozen Lake 2.5K, Glacier Caves 25K), server-checked, only near the gate. Barrier shows "LOCKED – cost".
- Teleports (My Plot, Shop, Sell, Tokens) land outside doors; 2 s cooldown. Conveyors on bridges. Walk speed raised.
- Portal Point → Deep Hollow map for rarer ice, with a reason to return home (thaw bonus on banked animals).
