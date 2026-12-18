# Animal Collection — 50-animal expansion
Links: [[Animal Model Style]] · [[Economy]] · [[Game Mechanics]] · [[Faceted Modelling in Roblox]] · [Reference sheets](Reference%20Images/Animal%20Style/)
_Status 2026-12-18: **PROPOSED, waiting for the user's approval.** Nothing is built or changed in the place yet. Numbers come from an exact replica of `AnimalService` / `EconomyConfig`, checked against the live odds (all four zones match to 0.001%). They are re-verified through the real Luau code when the configs change._

## Audit of the live place (v128)
- **20 species in 6 tiers** (Common → Mythical), all procedural box models from `AnimalBuilder` with 3 body plans. There are no animal assets in `ServerStorage.AssetLibrary`.
- **Mutations:** Normal 94, Golden 4 (×3), Crystal 1.5 (×5), Rainbow 0.5 (×10). They are rolled independently of species, everywhere.
- **Odds pipeline:**
  1. base tier weights × zone multipliers;
  2. tiers below the ice's rarity floor are zeroed;
  3. remaining tiers × (1 + boost × tier index);
  4. species picked uniformly within the tier, from the zone pool.
- **The Deep Hollow** currently rolls *every* species, so it has no exclusives. There are no event animals and no event service.
- **Value** = base × weight (0.7–2.2) × mutation × ice multiplier (1 / 1.7 / 3.1 / 6.5 / 15).
- **Income** = value × 0.0045/s, soft-capped above 40/s.
- **Value, income and 1-in-N are recomputed from config on every load.** Changing a species' base value, tier, a mutation multiplier, or the number of species in a tier changes pets players already own.
- **Hazard:** a zone with no species of a rolled tier falls back to *every* species of that tier. Exclusives would leak through this, so it must be fixed.
- **Hazard:** toasts call the top two tier *indexes* "INCREDIBLE FIND!". Adding tiers silently changes that, so thresholds must use tier names.
- The Den and Golem areas hold no ice, so animals live in four zones: Meadow, Lake, Caves and Deep Hollow.

## Decisions already made (interview, 2026-12-18)
- The six sheets are the roster: 50 animals.
- Snowy Owl, Woolly Mammoth and Saber Tooth Cat remodel the existing three species. Claude adds 3 extra species: **Ptarmigan** (Meadow, Uncommon), **Shade Vole** (Deep Hollow, Uncommon) and **Hollow Sovereign** (Deep Hollow, Secret: an obsidian lion with a black-ice mane and crown, the dark twin of Crown of Winter).
- Ancient Tundra and Enchanted animals are spread by tier across the zones. Enchanted creatures form the Mythical–Secret top of each zone, with rare chances in early zones.
- All 70 animals move to the faceted style ([[Animal Model Style]]).

## Rarity ladder (proposed: the 6 existing tiers kept, 3 added on top)
| Tier | Colour | Model and effects | Size | Reveal / announce |
|---|---|---|---|---|
| Common | grey | natural animal, no effects | small band | toast |
| Uncommon | green | natural, one signature marking | small–medium | toast |
| Rare | blue | bigger, crisp markings | medium | toast |
| Epic | purple | special variant, static crystal or glow accent | medium–large | toast with sparkle |
| Legendary | gold | crystal growths or an iconic beast, slow glow pulse | large | drumroll, "RARE FIND" |
| Mythical | crimson-magenta (existing pink) | runes plus orbiting sparkles | large | drumroll, server message if mutated Diamond/Celestial/Black Ice |
| **Celestial** | animated cyan ↔ violet | halo or star ring, shimmer | +10% size potential | special reveal, server-wide |
| **Ancient** | enchanted gold + deep blue | colossal silhouette (dragon, behemoth, leviathan), gold runes | huge band | special reveal, server-wide |
| **Secret** | obsidian with iridescent edge plates | unique crowned silhouette | +15% size potential | unique reveal and sound, server-wide |

Base tier weights: the existing six are unchanged, then Celestial 0.012, Ancient 0.003, Secret 0.0006.
Zone multipliers for the new tiers (Celestial / Ancient / Secret):
- Meadow 0.25 / 0 / 0;
- Lake 0.2 / 0.3 / 0;
- Caves 1.0 / 0.8 / 0.5;
- Deep Hollow 2.4 / 2.0 / 1.5.

**Combined chance per melt, by zone:**
| Tier | Species (new + old) | Meadow | Lake | Caves | Deep Hollow |
|---|---|---|---|---|---|
| Common | 5 + 5 | 62.2% | 19.5% | — | — |
| Uncommon | 8 + 4 | 27.3% | 43.6% | 16.3% | 1.8% |
| Rare | 7 + 4 | 8.9% | 29.0% | 45.1% | 25.9% |
| Epic | 9 + 3 | 1.4% | 6.9% | 30.2% | 49.6% |
| Legendary | 7 + 2 | 1/697 | 1/103 | 7.9% | 20.5% |
| Mythical | 4 + 2 | 1/19,191 | 1/2,317 | 1/208 | 1.9% |
| Celestial | 4 + 0 | 1/31,475 | 1/17,806 | 1/1,854 | 1/538 |
| Ancient | 4 + 0 | — | 1/44,062 | 1/8,373 | 1/2,302 |
| Secret | 2 + 0 | — | — | 1/61,069 | 1/13,847 |

## Mutations (separate from tier; existing ids and multipliers kept)
| Mutation | Weight | Value | Where | Look |
|---|---|---|---|---|
| Normal | 93.316 | ×1 | all | — |
| Golden | 4 | ×3 | all | gold body plates, glints |
| Crystal | 1.5 | ×5 | all | pale glass body |
| **Shadow** (new) | 0.5 | ×4 | all | slate-violet body, violet rim |
| Rainbow (kept for saved pets) | 0.5 | ×10 | all | hue-stepped plates |
| **Aurora** (new) | 0.15 | ×12 | all | green-teal-violet banded plates, slow shimmer |
| **Diamond** (new) | 0.03 | ×20 | all | white-ice glass, sparkle glints |
| **Celestial** (new) | 0.004 | ×50 | all | navy body with star specks, gold rim |
| **Black Ice** (new) | 0.04 | ×25 | Deep Hollow only | obsidian glass with cyan veins |
The average mutation multiplier goes from 1.185 to 1.224 (+3.3%). Mutations recolour body plates only; eyes, crystals and runes keep their colours.

## The 50 new animals
Chance = 1 in N melts in that zone (any mutation). Value range = base × weight multiplier, before the ice and mutation multipliers. Income = base value at ×1 weight from Small ice; it scales with the real value, soft-capped. New species are priced **at their tier's existing average**, so old pets keep their worth.
| # | Animal | Tier | Zones (chance per melt) | Weight kg | Base value | Value range ×weight | Base income/s |
|---|---|---|---|---|---|---|---|
| 1 | Ermine | Common | Meadow 1/13 | 0.1–0.35 | 10 | 7–22 | 0.04 |
| 2 | Red Squirrel | Common | Meadow 1/13 | 0.25–0.4 | 9 | 6–20 | 0.04 |
| 3 | Snowshoe Hare | Common | Meadow 1/13 | 1.2–2.5 | 10 | 7–22 | 0.04 |
| 4 | Harp Seal | Common | Lake 1/26 | 8–30 | 11 | 8–24 | 0.05 |
| 5 | Puffin | Common | Lake 1/26 | 0.3–0.6 | 10 | 7–22 | 0.04 |
| 6 | Arctic Hare | Uncommon | Meadow 1/22 | 3–5.5 | 40 | 28–88 | 0.18 |
| 7 | Ptarmigan | Uncommon | Meadow 1/22 | 0.4–0.7 | 40 | 28–88 | 0.18 |
| 8 | Reindeer Calf | Uncommon | Meadow 1/22 | 10–40 | 42 | 29–92 | 0.19 |
| 9 | Emperor Penguin | Uncommon | Lake 1/14 | 22–45 | 42 | 29–92 | 0.19 |
| 10 | Frost Salamander | Uncommon | Caves 1/31 | 0.5–2 | 38 | 27–84 | 0.17 |
| 11 | Glacier Bat | Uncommon | Caves 1/31 | 0.02–0.06 | 40 | 28–88 | 0.18 |
| 12 | Ringed Seal | Uncommon | Lake 1/14 · Caves 1/31 | 50–90 | 38 | 27–84 | 0.17 |
| 13 | Shade Vole | Uncommon | Deep Hollow 1/55 | 0.05–0.2 | 40 | 28–88 | 0.18 |
| 14 | Winter Lynx | Rare | Meadow 1/34 · Lake 1/24 | 8–30 | 140 | 98–308 | 0.63 |
| 15 | Amethyst Ram | Rare | Caves 1/11 | 70–140 | 140 | 98–308 | 0.63 |
| 16 | Beluga | Rare | Lake 1/24 | 700–1600 | 150 | 105–330 | 0.67 |
| 17 | Crystal Fox | Rare | Caves 1/11 | 4–10 | 145 | 102–319 | 0.65 |
| 18 | Obsidian Fox | Rare | Deep Hollow 1/8 | 4–10 | 142 | 99–312 | 0.64 |
| 19 | Sea Otter | Rare | Lake 1/24 | 14–45 | 135 | 94–297 | 0.61 |
| 20 | Void Penguin | Rare | Deep Hollow 1/8 | 20–45 | 140 | 98–308 | 0.63 |
| 21 | White Moose | Epic | Meadow 1/144 | 300–700 | 540 | 378–1,188 | 2.43 |
| 22 | Ancient Musk Ox | Epic | Lake 1/98 | 200–450 | 520 | 364–1,144 | 2.34 |
| 23 | Black Ice Wolf | Epic | Deep Hollow 1/4 | 60–110 | 560 | 392–1,232 | 2.52 |
| 24 | Dire Wolf | Epic | Lake 1/98 · Caves 1/20 | 50–80 | 540 | 378–1,188 | 2.43 |
| 25 | Glacier Bear | Epic | Caves 1/20 | 250–800 | 550 | 385–1,210 | 2.47 |
| 26 | Hollow Moth | Epic | Deep Hollow 1/4 | 0.5–2 | 540 | 378–1,188 | 2.43 |
| 27 | Icehorn Yak | Epic | Caves 1/20 | 300–1000 | 530 | 371–1,166 | 2.38 |
| 28 | Narwhal | Epic | Lake 1/123 | 800–1600 | 560 | 392–1,232 | 2.52 |
| 29 | Orca Calf | Epic | Lake 1/98 | 180–500 | 560 | 392–1,232 | 2.52 |
| 30 | Frost Antler Deer | Legendary | Meadow 1/1,568 | 40–120 | 2,800 | 1,960–6,160 | 12.60 |
| 31 | Crystal Scorpion | Legendary | Caves 1/92 | 2–8 | 2,850 | 1,995–6,270 | 12.82 |
| 32 | Ice Age Giant Sloth | Legendary | Caves 1/73 | 1000–4000 | 2,700 | 1,890–5,940 | 12.15 |
| 33 | Iceback Turtle | Legendary | Lake 1/310 | 150–500 | 2,750 | 1,925–6,050 | 12.37 |
| 34 | Quartz Lynx | Legendary | Caves 1/73 | 15–40 | 2,800 | 1,960–6,160 | 12.60 |
| 35 | Shadow Antler Stag | Legendary | Deep Hollow 1/5 | 150–350 | 2,750 | 1,925–6,050 | 12.37 |
| 36 | Woolly Rhino | Legendary | Caves 1/73 | 1500–3000 | 2,700 | 1,890–5,940 | 12.15 |
| 37 | Moon Hare | Mythical | Meadow 1/38,382 · Lake 1/9,267 | 2–6 | 14,500 | 10,150–31,900 | 45.91 |
| 38 | Eclipse Raven | Mythical | Deep Hollow 1/52 | 2–6 | 15,000 | 10,500–33,000 | 46.19 |
| 39 | Frost Elk | Mythical | Lake 1/9,267 · Caves 1/831 | 350–700 | 15,000 | 10,500–33,000 | 46.19 |
| 40 | Rune Tortoise | Mythical | Caves 1/831 | 200–600 | 15,500 | 10,850–34,100 | 46.46 |
| 41 | Celestial Owl | Celestial | Meadow 1/31,475 | 3–8 | 42,000 | 29,400–92,400 | 55.68 |
| 42 | Abyssal Serpent | Celestial | Deep Hollow 1/538 | 500–1500 | 50,000 | 35,000–110,000 | 57.66 |
| 43 | Aurora Stag | Celestial | Lake 1/17,806 · Caves 1/3,708 | 120–300 | 45,000 | 31,500–99,000 | 56.44 |
| 44 | Frost Phoenix | Celestial | Caves 1/3,708 | 8–20 | 48,000 | 33,600–105,600 | 57.18 |
| 45 | Black Ice Colossus | Ancient | Deep Hollow 1/2,302 | 8000–20000 | 150,000 | 105,000–330,000 | 74.80 |
| 46 | Glacial Behemoth | Ancient | Caves 1/16,745 | 6000–15000 | 140,000 | 98,000–308,000 | 73.42 |
| 47 | Snow Dragon | Ancient | Caves 1/16,745 | 800–2400 | 150,000 | 105,000–330,000 | 74.80 |
| 48 | Starfin Leviathan | Ancient | Lake 1/44,062 | 20000–60000 | 130,000 | 91,000–286,000 | 71.99 |
| 49 | Crown of Winter | Secret | Caves 1/61,069 | 6–18 | 450,000 | 315,000–990,000 | 105.13 |
| 50 | Hollow Sovereign | Secret | Deep Hollow 1/13,847 | 250–600 | 480,000 | 336,000–1,056,000 | 107.53 |

Species pick within a tier is weighted (`spawnWeight`, default 1). Frost Antler Deer, Narwhal and Crystal Scorpion are 0.8, so they read as the chase animal of their tier.

**Zone pools:**
- **Meadow** adds Ermine, Red Squirrel, Snowshoe Hare, Arctic Hare, Ptarmigan, Reindeer Calf, Winter Lynx, White Moose, Frost Antler Deer, Moon Hare and Celestial Owl. White Moose, Frost Antler Deer and Celestial Owl are **Meadow-only**: the reason to come back.
- **Lake** adds Harp Seal, Puffin, Ringed Seal, Emperor Penguin, Sea Otter, Beluga, Winter Lynx, Orca Calf, Narwhal, Musk Ox, Dire Wolf, Iceback Turtle, Moon Hare, Frost Elk, Aurora Stag and Starfin Leviathan.
- **Caves** adds Glacier Bat, Frost Salamander, Ringed Seal, Crystal Fox, Amethyst Ram, Icehorn Yak, Glacier Bear, Dire Wolf, Quartz Lynx, Crystal Scorpion, Woolly Rhino, Giant Sloth, Frost Elk, Rune Tortoise, Aurora Stag, Frost Phoenix, Snow Dragon, Glacial Behemoth and Crown of Winter.
- **Deep Hollow** holds **only its 10 exclusives**, which cannot drop anywhere else.
- Existing species keep their current zones.

## Economy report
Expected coins per melt, live → proposed:
- Meadow 64 → 69 (+8%);
- Lake 525 → 568 (+8%);
- Caves 4,333 → 4,941 (+14%);
- Deep Hollow 18,325 → 22,375 (+22%, thaw bonus included).

Where the increase comes from:
- the new top tiers: Caves 9%, Deep Hollow 15% of zone EV;
- the new mutations: +3%.

New species in the old tiers are priced at par, so they add nothing. Tool prices, zone prices, slot prices and every formula are unchanged. Equipment stays the main lever: Caves earns about 6.7× more per hour with the Industrial Melter than with the Hair Dryer.

**Projection by zone and tool.** This assumes 6 s of walking and aiming per block and ignores sell trips and Deep Hollow satchel trips. The Deep Hollow rows are therefore about 3× too optimistic: with 6-melt trips at about 90 s per round trip, an Industrial Melter gives about 166 melts/h and about 0.4 Celestial+/h.
| Zone | Tool | Melts/hour | Coins/hour | Legendary+ /h | Mythical+ /h | Celestial+ /h | Hours to 1st Celestial+ |
|---|---|---|---|---|---|---|---|
| Meadow | Hair Dryer | 343 | 23,496 | 0.52 | 0.029 | 0.0109 | 92 |
| Meadow | Heat Gun | 533 | 36,549 | 0.81 | 0.045 | 0.0169 | 59 |
| Meadow | Thermal Blower | 569 | 39,027 | 0.87 | 0.048 | 0.0181 | 55 |
| Meadow | Industrial Melter | 595 | 40,778 | 0.90 | 0.050 | 0.0189 | 53 |
| Lake | Hair Dryer | 167 | 95,085 | 1.71 | 0.085 | 0.0132 | 76 |
| Lake | Heat Gun | 419 | 238,174 | 4.28 | 0.214 | 0.0331 | 30 |
| Lake | Thermal Blower | 507 | 287,645 | 5.16 | 0.259 | 0.0399 | 25 |
| Lake | Industrial Melter | 583 | 331,215 | 5.95 | 0.298 | 0.0460 | 22 |
| Caves | Hair Dryer | 84 | 413,657 | 7.08 | 0.460 | 0.0565 | 18 |
| Caves | Heat Gun | 296 | 1,461,966 | 25.03 | 1.625 | 0.1998 | 5 |
| Caves | Thermal Blower | 417 | 2,058,029 | 35.23 | 2.287 | 0.2812 | 4 |
| Caves | Industrial Melter | 562 | 2,774,442 | 47.50 | 3.083 | 0.3791 | 3 |
| Deep Hollow | Hair Dryer | 53 | 1,188,072 | 12.04 | 1.149 | 0.1256 | 8 |
| Deep Hollow | Heat Gun | 221 | 4,941,797 | 50.07 | 4.779 | 0.5224 | 2 |
| Deep Hollow | Thermal Blower | 346 | 7,734,692 | 78.37 | 7.479 | 0.8176 | 1 |
| Deep Hollow | Industrial Melter | 538 | 12,046,555 | 122.06 | 11.649 | 1.2733 | 1 |

Reading the projection:
- A new player in the Meadow with the Hair Dryer: about 0.5 Legendary per hour and 1 Mythical+ in about 35 hours.
- A Caves player with the Industrial Melter: about 3 Mythical+ per hour, a Celestial+ every 2–3 hours, a Secret about every 100 hours.
- Deep Hollow (satchel-adjusted): a Secret about every 80 hours.

**Risks and flags:**
1. The game has almost no coin sinks above about 500K (the last tool is 125K, the Deep Hollow 150K, slots about 127K). Late-game coins already pile up today. This is not caused by the expansion, and it needs its own economy pass.
2. Existing pets' **1-in-N** numbers will grow, because each tier gains species. For example, Penguin goes from 1/11 to about 1/22. This is honest, but players will notice.
3. Changing Normal's weight from 94 to 93.3 shifts existing mutated pets' 1-in-N by under 1%. Values do not change.

## Integration plan (shared config, no per-animal code)
- **AnimalConfig:**
  - 9 tiers;
  - species gain `zones`, `exclusive`, `spawnWeight`, `model` (template name), `mutations` (allowed list, default all) and `discovery` (effect preset, default by tier);
  - the 50 entries;
  - the mutation table gains a `zones` field.
- **ZoneConfig:** pools are derived from `species.zones`, one source of truth. Rarity multipliers are added for the 3 new tiers.
- **AnimalService:**
  - weighted species pick;
  - exclusive species are never picked outside their zone;
  - an empty tier falls back to the next lower tier *in the same zone*;
  - mutations are filtered by zone;
  - 1-in-N uses species weight.
- **AnimalBuilder:** clones `ReplicatedStorage.AnimalModels.<id>` when the template exists, otherwise uses the old box builder. Mutation repaint goes by each part's `Paint` and `Tone`.
- **Palette:** the 3 tier colours and the mutation palettes.
- **Client:**
  - a `PetEffects` controller (halo spin, pulse, sparkles; distance LOD; low-effects off);
  - Toasts and RevealDrumroll thresholds by tier name;
  - a special reveal for Celestial+.
- **Server-wide announcements:** a new `Announce` remote fired by IceService when the tier is Celestial+, or when the mutation is Diamond, Celestial or Black Ice on an Epic+ animal. Limited to one every 10 s per server, with a queue.
- **No change** to the profile schema, selling, locking, the bag, Sanctuary placement, satchel or persistence. The new species are just new ids.

## Phases (each ends with player-view screenshots and a stop)
_Proposal approved by the user on 2026-12-18 ("start phase 1"). The two open questions below are still unanswered._

1. **Pipeline proof. Done in v134 (2026-12-18), waiting for the user's review.** See "Phase 1 result" below.
   - Faceted builder plus 3 test animals: Snowshoe Hare (Common), Narwhal (Epic), Frost Phoenix (Celestial).
   - A crowd test with 240 pets on the Sanctuary plots: measure frame time and piece counts.
2. **Configs and rolls.**
   - All 50 ids live, falling back to box models.
   - Odds verified through the real Luau code (100k+ rolls per zone).
   - Exclusivity, persistence, sell/lock/equip/place and satchel tested on a scratch profile, never the user's.
3–8. **Model batches by sheet**, each with its old-species remodels: Meadow, Lake, Caves, Ancient Tundra, Enchanted, Deep Hollow.
9. **Reveals, toasts, announcements and Sanctuary effects;** final balance check; vault update.

## Phase 1 result (v134, 2026-12-18)
- **Built:** `ServerStorage.AnimalForge` holds Facet (solid modelling), Forge (recipe → template), Kit (placement helpers) and `Recipes/<SpeciesId>`. Templates go to `ReplicatedStorage.AnimalModels`. Source is in git under `src/ServerStorage/AnimalForge/`.
- **Nothing in the game uses the templates yet.** AnimalConfig, AnimalBuilder, rolls and profiles are unchanged; wiring them in is Phase 2.
- **The 3 test animals:**

| Animal | Recipe | Merged meshes | Triangles | Build time | Size (studs) |
|---|---|---|---|---|---|
| Snowshoe Hare | v2 | 11 | ~1.9k | 1.9 s | 1.2 × 2.9 × 2.1 |
| Narwhal | v2 | 11 | ~1.2k | 1.4 s | 3.6 × 3.2 × 7.1 |
| Frost Phoenix | v3 | 18 | ~3.5k | 3.2 s | 5.8 × 4.9 × 4.8 |

- **Mutations:** a Golden repaint of only the Body, Belly and Marking parts (keeping each part's tone step) kept the eyes, nose and crystals. It was checked by eye in the Meadow.
- **Crowd test** (a playtest in Studio on the dev PC, 240 pets in a 16 × 15 grid, the same pinned camera each run, 5 s averages):

| Scene | Render CPU | Render GPU | Triangles | Draw calls |
|---|---|---|---|---|
| Empty | 8.67 ms | 10.50 ms | 294k | 237 |
| 240 old box pets | 8.96 ms | 11.62 ms | 346k | 252 |
| 240 new, mixed (every 9th Golden) | 9.76 ms | 12.22 ms | 853k | 237 |
| 240 Frost Phoenix (worst case) | 10.17 ms | 12.02 ms | 1.21M | 237 |

  - Draw calls didn't rise, because identical meshes batch.
  - The cost is triangles: about +1 ms per frame on this PC at 240 pets.
  - **Not tested on a phone.** Before the top tiers (130-piece budget) ship, add a distance level of detail for Sanctuary pets (for example, swap to the old box model past ~120 studs) or cap triangles per tier.
- **Screenshots:** `Reference Images/Animal Style/phase1/` (sheet crops, 3× detail views, a Meadow player view, both crowds).

## Open questions for the user
- Tier name **"Ancient"** collides with Ancient Ice and the Ancient Polar Bear. Keep it, or rename it (for example "Primordial")?
- Deep Hollow **exclusives-only**: ordinary species would no longer drop there. OK?
- Approve the roster, ladder and economy above.
