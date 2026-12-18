# Roblox GUI Patterns (verified)
Links: [[UI Design]] · [[Luau Gotchas]]

- **Lists that update often** (inventory with income ticks): build the ScrollingFrame once; keep `cards[uid] = {button, key}` where key = every displayed field; rebuild only cards whose key changed; reset scroll only on tab/sort change. Rebuilding everything on each profile tick resets scroll and restarts previews.
- Keep a selected card stable: record its AbsolutePosition, refresh, then after one RenderStepped adjust CanvasPosition (CanvasPosition is in real pixels, not UIScale units).
- Animate "pop" with a child UIScale, never Size, so layouts don't shift. One UIScale per object.
- Centre windows with AnchorPoint (0.5,0.5) + scale Position; compute a scale that keeps clear of HUD/nav; clamp.
- ViewportFrame preview: work out the model's front (average of "Eye" parts vs body), pose facing camera, spin at constant rate, frame by FOV + bounding radius.
- Glyphs ✕ ▾ and emoji render unreliably in Roblox fonts → plain text.
- Aspect-ratio constraints can hide icons; use DominantAxis/ScaleWithParentSize.
