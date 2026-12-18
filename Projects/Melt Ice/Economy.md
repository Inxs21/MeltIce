# Economy
Links: [[Game Mechanics]] · [[Collection Simulator Design Notes]]
_Values live in EconomyConfig / IceConfig / AnimalConfig. Read them before quoting numbers; these notes record rules, not balance._

- Currencies: Coins (earned) and Frost Tokens (separate shop). No Robux yet (decided: wait for economy/retention testing).
- Income is shown **per second** inside the coins pill (user preference).
- Animals sell for a value computed at the counter from species/weight/mutation; any bonus must be stored on the record (`record.bonus`) or it never reaches the sale.
- Sanctuary slot expansion has a visible price and current count (plot sign, prompt, bag header).
- Bag capacity limit pushes selling.
- Value ladder measured (4,000 rolls/tier, v≈27): Small avg 43 → Medium 84 → Large 361 → Ancient 1,764 → Golden 13,135.
- Concept-art numbers are placeholders; never copy them into balance.
