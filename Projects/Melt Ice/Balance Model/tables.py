import importlib.util, math
spec = importlib.util.spec_from_file_location("v3", "v3.py"); v3 = importlib.util.module_from_spec(spec); spec.loader.exec_module(v3); t = v3.t; rm = t.rm
ZN = {"SnowyMeadow": "Meadow", "FrozenLake": "Lake", "GlacierCaves": "Caves", "DeepHollow": "Deep Hollow"}
odds = {z: rm.species_odds(z) for z in rm.ZONES}
def fmt(n): return f"{n:,.0f}"
def oneinf(p): return "1/" + fmt(1 / p)
out = []
out.append("| # | Animal | Tier | Zones (chance per melt) | Weight kg | Base value | Value range ×weight | Base income/s |")
out.append("|---|---|---|---|---|---|---|---|")
new = [s for s in rm.S if not s["old"]]
new.sort(key=lambda s: (rm.ORDER.index(s["tier"]), s["zones"][0] != "SnowyMeadow", s["name"]))
for i, s in enumerate(new, 1):
    zs = " · ".join(f"{ZN[z]} {oneinf(odds[z][s['id']])}" for z in s["zones"] if odds[z].get(s["id"]))
    inc = rm.income(s["base"])
    out.append(f"| {i} | {s['name']} | {s['tier']} | {zs} | {s['wmin']:g}–{s['wmax']:g} | {fmt(s['base'])} | {fmt(s['base']*0.7)}–{fmt(s['base']*2.2)} | {inc:.2f} |")
open("roster_table.md", "w", encoding="utf-8").write("\n".join(out) + "\n")
# tier hierarchy summary
lines = ["| Tier | Species (new + old) | Meadow | Lake | Caves | Deep Hollow |", "|---|---|---|---|---|---|"]
for tier in rm.ORDER:
    n_new = sum(1 for s in rm.S if s["tier"] == tier and not s["old"]); n_old = sum(1 for s in rm.S if s["tier"] == tier and s["old"])
    cells = []
    for z in rm.ZONES:
        p = rm.zone_tier_odds(z)[tier]
        cells.append("—" if p == 0 else (f"{p*100:.1f}%" if p > 0.01 else oneinf(p)))
    lines.append(f"| {tier} | {n_new} + {n_old} | " + " | ".join(cells) + " |")
open("tier_table.md", "w", encoding="utf-8").write("\n".join(lines) + "\n")
# play-length projections
TOOLS = [("Hair Dryer", 10), ("Heat Gun", 60), ("Thermal Blower", 140), ("Industrial Melter", 900)]
pl = ["| Zone | Tool | Melts/hour | Coins/hour | Legendary+ /h | Mythical+ /h | Celestial+ /h | Hours to 1st Celestial+ |", "|---|---|---|---|---|---|---|---|"]
for z in rm.ZONES:
    bt, _ = t.analytic_ev(z); ev = sum(bt.values()) * (1.25 if z == "DeepHollow" else 1)
    hp = sum(w * rm.ICE[i][0] for i, w in rm.ZONES[z]["ice"].items()) / sum(rm.ZONES[z]["ice"].values())
    o = rm.zone_tier_odds(z)
    leg = sum(o[x] for x in rm.ORDER[4:]); myt = sum(o[x] for x in rm.ORDER[5:]); cel = sum(o[x] for x in rm.ORDER[6:])
    for name, mps in TOOLS:
        mph = 3600 / (hp / mps + 6)
        pl.append(f"| {ZN[z]} | {name} | {mph:,.0f} | {ev*mph:,.0f} | {leg*mph:.2f} | {myt*mph:.3f} | {cel*mph:.4f} | {1/(cel*mph):,.0f} |")
open("playtime_table.md", "w", encoding="utf-8").write("\n".join(pl) + "\n")
print(open("tier_table.md").read()); print(open("playtime_table.md").read())
