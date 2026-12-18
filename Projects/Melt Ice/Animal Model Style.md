# Animal Model Style — faceted low-poly method
Links: [[Art Direction]] · [[Animal Collection]] · [[Faceted Modelling in Roblox]] · [Reference sheets](Reference%20Images/Animal%20Style/)
_Written 2026-12-18 from the user's brief, six reference sheets and a style interview. Status: **method agreed, not yet proven on a real animal** (Phase 1 builds the first test animals for review)._

## The user's rules (their words, paraphrased)
- Never round curves or spheres. Make curves out of angled plates and shapes.
- No harsh corners or blunt cut-offs unless asked. Carve and angle shapes, but keep a blocky feel.
- Goal: "many different faces of non-curved shapes", balancing a realistic read against the pixelated, cubic look of voxel models.

## Reference sheets (the targets)
Six sheets in `Reference Images/Animal Style/`, 50 animals: Snowy Meadow (9), Frozen Lake (9), Glacier Caves (8), Ancient Tundra (8), Enchanted Creatures (8), Deep Hollow Exclusives (8).
Interview decisions, 2026-12-18:
- **Each sheet animal is the target for its species**: same silhouette, colours and key features. Not a loose mood board.
- What the user values most: **bevelled block edges**, **facets that suggest curves**, **crystals and glows that mark magic**. Eyes stay as drawn on the sheets.
- Colours are copied from the sheets as they are, then checked under the game's night lighting.
- Faces (eyes, highlights, noses, mouths, whiskers) are thin flat parts, never decals.
- The style applies to all 70 animals: the existing 20 get remodelled too. Saved pets keep their species, and only their look changes.
- Snowy Owl, Woolly Mammoth and Saber Tooth Cat become the new models for the existing Snowy Owl, Mammoth and Saber-toothed Tiger. Claude designs 3 extra animals in this style to keep 50 genuinely new species, and shows them before building.
- Effects use gentle motion: crystals pulse, halos and orbiting stars turn slowly, a few sparkles. The amount grows with rarity, and effects are reduced in crowds and under the low-effects setting.
- Pets keep gliding for now. Rigged animations are a later phase.
- Mutations recolour body plates and keep features (eyes, crystals, runes), and add a mutation effect.
- Sizes use a compressed range: big animals are about 3–4× a hare, not real scale.

## What the sheets do (observed, applied to every model)
1. **Every mass is a bevelled block.** Corners are cut at roughly 45°. The bevel is about 12–20% of the block's smallest side, deeper on heads and haunches and shallower on legs.
2. **Curves are stepped chamfers.** A round owl head is an octagon in front view, a seal or whale body is two or three tapered bevelled segments, and a curled ram horn is a chain of angled blocks. There are no spheres, cylinders or tori anywhere.
3. **Fur and feathers are sawtooth plates.** Chest ruffs, cheek tufts, manes, tail tips and wing edges are rows of triangular wedges, not flat surfaces.
4. **Proportions are chunky and friendly.** Small animals have heads about 45–55% of their body height. Big beasts have relatively smaller heads (about 30%) and heavy shoulders. Legs are short, thick and squared, ending in a feet/hoof cap of a darker or lighter tone.
5. **Faces** have large dark eyes (a bevelled vertical rectangle) with a white square highlight high and outer. The eyes are set low and wide on the head. The nose is a small wedge (pink, brown or dark). Marine animals get an open mouth with a pink plate inside, and whiskers are thin dark bars.
6. **Colour** uses 2–3 body colours plus one accent. Markings (spots, rings, patches) are inset plates a step off the body colour. Natural animals are soft pastels. Feet are a darker step.
7. **Magic markers by family:**
   - Crystal growths are hexagonal prisms with angled tips, in clusters of 3–7 and pale cyan or amethyst. They grow from the back, tail, antlers and shoulders.
   - Glows are thin Neon plates shaped as runes, spirals, moons, diamonds or constellations, set into the body.
   - Halos are segmented rings of short plates (never a torus), with small four-point stars.
   - Floating sparkles are small diamonds that hover near the animal.
8. **Zone palettes:**
   - Meadow: natural pastels.
   - Lake: whites, greys and soft blues, with orange beaks and feet.
   - Caves: ice blue and lavender, with cyan and amethyst crystals.
   - Ancient Tundra: warm browns and ochre, with ivory tusks and horns.
   - Enchanted: lavender and periwinkle, with cyan crystals and gold stars.
   - Deep Hollow: obsidian slate-violet, with glowing violet and cyan "black ice".

## Build method (technique)
Proven in a probe on 2026-12-18 (`Reference Images/Animal Style/probes/`):
- A bevelled block is made with Studio solid modelling. Intersect the block with three copies rotated 45° about X, Y and Z, each sized so its faces cut the edges at the bevel depth (formula in [[Faceted Modelling in Roblox]]). Each one takes 15–35 ms in Edit.
- **A single-colour bevelled block reads as a rounded blob under the blue-hour lighting.** The facets disappear because the ambient light is soft.
- **Tone-stepping fixes it.** Split each bevelled mass into three bands, then colour each band:
  - top band (top face and upper bevels): +1 step, lighter and slightly less saturated;
  - sides: base colour;
  - under band: −1 step, darker.
  After this the shapes read as crisp, faceted blocks in the same lighting. The sheets get the same effect from a strong key light. Here it is baked into colour, so it works in any lighting and inside ViewportFrames.
- **The tool (built in Phase 1, v134):** `ServerStorage.AnimalForge`.
  - `Facet` turns piece specs into solids. A spec can set `size`, `at`, `rot`, `bevel`, `taper`, `tip`, `vtip`, `hex`/`hexTip`, `cuts`, `regions`, `split`, `stripes`, `mirror`, `paint` and `color`.
  - `Forge.build(id)` builds a recipe, merges the parts into one mesh per (paint, colour, tone), then sets feet at the origin, adds an invisible `Root` PrimaryPart, scales to the recipe's `height` and writes the template.
  - `Kit` places feathers, blades and gems by CFrame.
  - A recipe is a palette (colours sampled from the sheet) plus a list of pieces.
  - To run it: clone Forge, `require(clone).build("Narwhal")`, destroy the clone. It takes 1–4 s per animal.
- **Patches are painted, not stuck on.** `regions` split a solid by a plane and colour one side, for example the hare's brown saddle and cheek patches or the narwhal's pale chin. This keeps the silhouette clean and the piece count low.
- **Merged mesh count is about the number of distinct colours × 3 tones,** so about 11–18 meshes per animal. That is far under the piece budgets below, which now really limit *solids before merging*.
- Models are **built once in Edit** by a recipe and saved as templates, for example `ReplicatedStorage.AnimalModels.<SpeciesId>`. The game clones a template and never runs solid modelling at runtime. `AnimalBuilder.build` falls back to the old box builder for any species without a template, so the migration can be done zone by zone.
- Each part is tagged with:
  - `Paint` = Body / Belly / Accent / Marking / Feature / Eye / Crystal / Glow;
  - `Tone` = −1 / 0 / +1.
  Mutations repaint only Body, Belly, Accent and Marking, and keep each part's tone step. Features, eyes, crystals and glows keep their own colours.
- Every part is anchored, with no collision, query or touch (as now). Small parts don't cast shadows. The template's PrimaryPart is the body, it faces +Z and its feet sit at the origin.
- Motion (halos turning, crystals pulsing, sparkles) runs **client-side only**, within about 80 studs of the camera. It is turned off by the low-effects setting and thinned out when a plot is crowded. The server builds static models.

## Budgets (parts after solid modelling, including effects)
| Tier | Max pieces | Effects |
|---|---|---|
| Common | 30 | none |
| Uncommon | 40 | none |
| Rare | 55 | none, or one static accent |
| Epic | 70 | static crystals/glow |
| Legendary | 90 | glow plus slow pulse |
| Mythical | 110 | pulse plus orbiting sparkles |
| Celestial / Ancient / Secret | 130 | full set; one ParticleEmitter at most |
240 pets on a full server (20 plots × 12 slots) works out to about 15–20k pieces at the expected tier mix. ~~This must be measured in Phase 1.~~ **Measured 2026-12-18:**
- 240 new pets cost about +1 ms render time over 240 old box pets on the dev PC, with no rise in draw calls.
- Triangles are the real cost: about 1.2–3.5k per animal.
- Keep Common–Epic under ~2k triangles and the top tiers under ~5k, and plan a distance level of detail before mobile. Full numbers are in [[Animal Collection]] under "Phase 1 result".

## Size bands (player ≈ 5–6 studs tall)
- Small (hare, ermine, puffin): 1.6–2.4 studs.
- Medium (fox, seal, lynx): 2.4–3.4.
- Large (moose, bear, yak): 3.4–5.
- Huge (mammoth, leviathan, colossus, dragon): 5–7.5, capped.
Weight still scales a pet by about ±25% within its band (`record.scale`).

## Lessons from the first three (2026-12-18)
- **Size by overall height including ears and wings, then check against an old pet.** The hare at 2.3 studs looked smaller than the Penguin. 2.9 matched the sheet's chunkiness.
- **Birds:** keep legs short and tuck the thighs under the body. Long lavender thighs read as trousers. Wing feathers need a squarer tip (`tip` ≈ 0.22 × length, `taper` 0.75), or the fan reads as spikes.
- **Eyes:** put them square on the face (no yaw) and big. A 0.9 × 1.15 plate on a 3.4-wide head matched the sheet.
- **Bodies of sea animals:** use stepped masses that get smaller and rise toward the tail (head → mid → rear → stalk). One box reads as a brick.
- **The preview stage is not the judge.** Its flat lavender light washes out tone bands. Judge the final look in a real zone at player height.

## Review loop for every animal
1. Crop the sheet image of the animal.
2. Build it. Screenshot a 3/4 front view in the reveal viewport and in a Sanctuary yard at night, next to the crop.
3. Check it against the list below, fix, and shoot again.
4. Show the user a whole zone batch, then stop for approval.

**Checklist:**
- The silhouette matches the sheet at thumbnail size.
- No sphere, cylinder or torus. No unbevelled body corner. No flat blunt cut-off.
- Three tone bands are visible at night.
- Both eyes and their highlights read from the front 3/4 view.
- Colours were sampled from the sheet and recorded in the config.
- Magic markers follow the tier rules.
- Within the piece budget.
- Faces +Z, feet at the origin, attributes set.
- Golden and Shadow mutation previews keep the features.
