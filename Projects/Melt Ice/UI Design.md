# UI Design
Links: [[Roblox GUI Patterns]] · [[Visual Preferences]] · [[Design Decisions]]

## v116 design system (2026-12-18, from the user's Zones/Bag concept; awaiting review)
- **No snow caps, snow piles, icicles, crystal clusters or plaque crowns on UI.** Ice reads from the frames: bevelled chamfered (octagon) frames, bright cyan bevel, deep-blue gradient pane, soft top sheen, navy outline.
- Generated nine-slice art (source + generator in `Reference Images/v116 UI overhaul/source art`, `gen.py`): `NavFrame` 400x124 chamfer 30, `NavGlow` (selected halo), `ZoneCard` 600x170. Icons (Bag, Shop, Sell, Zones, Sanctuary) and the four zone thumbnails are cut from the concept with transparent backgrounds (`seg.py` flood-fill mask). IDs live in `UITheme.IMG` / `UITheme.ICONS`.
- Nav: one left column, order **Bag, Shop, Sell, Zones, Sanctuary**; wide buttons 232x80 design units (icon standing over the left end, label right). `UITheme.navButton` (hover brighten, press squash, cyan halo when its window is open). Currency pills unchanged.
- Windows (`UITheme.glossWindow`): centred in the usable area **right of the nav column**; target up to 74% width / 84% height; scales everything inside with one UIScale (fonts, cards, buttons). Small screens where that leaves < 0.62 scale: window centres on the whole screen instead (modal). Bigger title plaque (92 tall, 58 px text).
- Zones window (`ZonesController`): cards per `ZoneConfig.Order` — thumbnail, name, UNLOCKED/LOCKED chip, Teleport (Deep Hollow: "TO PORTAL"), locked cards greyed with padlock and the real requirement ("Open at its gate: 25K coins", coins still needed / previous zone first). Updates in place on profile change.
- Frost transition: `UITheme.frostCover/frostReveal` (full-screen cyan-white gradient, 0.18 s in / 0.4 s out); camera swung behind the player on arrival.
- Pet cards: name 19 (scales down for long names), rarity 16, income 17; Bag cell stays 124 wide so two columns fit beside the selected-pet panel.
- Player-facing "plot" → **Sanctuary** everywhere (nav, marker, Bag notes, Shop slot, Sell note, server notices, plot signs "Empty Sanctuary"). Internal names (PlotController, SanctuaryPlots, `TravelTo("plot")`) unchanged.

## Visual language: "ice kit" (v94, superseded in part by v116: snow/icicle/crystal trim removed)
Faceted ice borders, translucent glacier glass, snow on panel edges, icicles, crystal corners, deep navy interiors with bright cyan borders, chunky white text with dark outlines, gem buttons, rarity-coloured frosted cards, golden glow on the selected pet, glowing ice pedestal under the 3D preview. Frames/buttons painted procedurally in the concept palette; only clean icons cut from the concept.

## Layout (v98, confirmed)
- Currency HUD top-left under Roblox's controls: Coins + Frost Tokens pills, income/s inside the coins pill. Gains animate a `UIScale` ("Pop") so nothing resizes or shifts.
- Nav: one vertical column — Bag, Shop, Sell, My Plot (teleport). Geometry in `UITheme.HUD`.
- Bag / Shop / Sell centred (AnchorPoint 0.5,0.5), scaled to clear the nav and pills; one window at a time; close button always on screen.
- Bag: Animals and Gear tabs; selected pet shows name, preview, rarity, mutation, weight, value, income; actions Equip / Put Away / Take Back, Sell, Lock, Favorite. Sell window: multi-select, total, confirmation, locked/placed/carried excluded.
- Pet preview: faces camera (front detected from the model's eyes), steady 360° every 9 s, auto-framed by FOV.

## Things that bit us → [[Roblox GUI Patterns]]
Full rebuilds on every profile tick reset scroll; glyphs ✕ ▾ and emoji render badly (use "X"); two UIScales on one object conflict.
