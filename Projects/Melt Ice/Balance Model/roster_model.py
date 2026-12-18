"""Exact replica of AnimalService.rarityWeightsFor / speciesFor / rollWeight and
EconomyConfig.sellValue, applied to the PROPOSED roster. Analytic odds plus a
Monte Carlo for value. Prints markdown tables."""
import random, math, json, sys

ORDER = ["Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical", "Celestial", "Ancient", "Secret"]
BASE = {"Common": 50, "Uncommon": 28, "Rare": 15, "Epic": 5.5, "Legendary": 1.4, "Mythical": 0.1,
        "Celestial": 0.025, "Ancient": 0.008, "Secret": 0.002}
ICE = {  # health, rarityBoost, floor, valueMultiplier
    "Small": (30, 0.0, None, 1), "Medium": (80, 0.06, None, 1.7), "Large": (200, 0.16, "Uncommon", 3.1),
    "Ancient": (500, 0.38, "Rare", 6.5), "Golden": (1000, 0.70, "Epic", 15)}
ZONES = {
    "SnowyMeadow": dict(ice={"Small": 70, "Medium": 30},
        mult=dict(Common=1.3, Uncommon=1.0, Rare=0.6, Epic=0.25, Legendary=0.1, Mythical=0.05, Celestial=0.03, Ancient=0, Secret=0.01)),
    "FrozenLake": dict(ice={"Medium": 55, "Large": 38, "Ancient": 7},
        mult=dict(Common=0.7, Uncommon=1.3, Rare=1.2, Epic=0.7, Legendary=0.35, Mythical=0.2, Celestial=0.12, Ancient=0.06, Secret=0.03)),
    "GlacierCaves": dict(ice={"Large": 55, "Ancient": 38, "Golden": 7},
        mult=dict(Common=0.25, Uncommon=0.6, Rare=1.4, Epic=1.8, Legendary=1.6, Mythical=1.2, Celestial=1.0, Ancient=0.8, Secret=0.5)),
    "DeepHollow": dict(ice={"Ancient": 54, "Golden": 32, "Large": 14},
        mult=dict(Common=0.05, Uncommon=0.2, Rare=0.9, Epic=2.2, Legendary=3.0, Mythical=3.4, Celestial=3.4, Ancient=3.0, Secret=2.0)),
}
MUT = [("Normal", 92.6, 1), ("Golden", 4, 3), ("Crystal", 1.5, 5), ("Shadow", 1.0, 4), ("Rainbow", 0.5, 10),
       ("Aurora", 0.25, 15), ("Diamond", 0.1, 25), ("Celestial", 0.01, 100)]  # Black Ice: Deep Hollow only, below
MUT_DH_EXTRA = ("BlackIce", 0.05, 40)

# id, name, tier, baseValue, wmin, wmax, zones(list), spawnWeight, existing?
S = []
def sp(i, n, t, v, a, b, z, w=1.0, old=False):
    S.append(dict(id=i, name=n, tier=t, base=v, wmin=a, wmax=b, zones=z, w=w, old=old))
M, L, C, D = "SnowyMeadow", "FrozenLake", "GlacierCaves", "DeepHollow"
# --- existing 20 (values/tiers unchanged; pools as live, DH removed) ---
sp("Penguin","Penguin","Common",12,4,18,[M,L,C],old=True); sp("Rabbit","Rabbit","Common",10,1,5,[M],old=True)
sp("Mouse","Mouse","Common",8,0.1,0.6,[M,L,C],old=True); sp("Duck","Duck","Common",11,0.8,3.5,[M,L],old=True)
sp("Squirrel","Squirrel","Common",9,0.3,1.2,[M],old=True)
sp("Seal","Seal","Uncommon",34,40,160,[L,C],old=True); sp("ArcticFox","Arctic Fox","Uncommon",42,2.5,9,[M,L],old=True)
sp("SnowyOwl","Snowy Owl","Uncommon",46,1.5,3,[M,L],old=True); sp("Raccoon","Raccoon","Uncommon",38,4,12,[M,L,C],old=True)
sp("ArcticWolf","Arctic Wolf","Rare",120,25,70,[M,L,C],old=True); sp("PolarBear","Polar Bear","Rare",165,200,700,[L,C],old=True)
sp("Reindeer","Reindeer","Rare",135,60,210,[M,L],old=True); sp("Moose","Moose","Rare",150,200,600,[L,C],old=True)
sp("SnowLeopard","Snow Leopard","Epic",520,25,75,[M,L,C],old=True); sp("WhiteTiger","White Tiger","Epic",620,90,320,[L,C],old=True)
sp("Walrus","Walrus","Epic",480,400,1500,[L,C],old=True)
sp("Mammoth","Mammoth","Legendary",2600,3000,8000,[M,L,C],old=True); sp("SaberToothedTiger","Saber-toothed Tiger","Legendary",2900,160,480,[L,C],old=True)
sp("GiantPenguin","Giant Penguin","Mythical",14000,300,900,[M,L,C],old=True); sp("AncientPolarBear","Ancient Polar Bear","Mythical",16000,900,2400,[L,C],old=True)
# --- 50 new ---
# Snowy Meadow sheet
sp("SnowshoeHare","Snowshoe Hare","Common",10,1.2,2.5,[M]); sp("Ermine","Ermine","Common",11,0.1,0.35,[M])
sp("RedSquirrel","Red Squirrel","Common",9,0.25,0.4,[M]); sp("ArcticHare","Arctic Hare","Uncommon",40,3,5.5,[M])
sp("ReindeerCalf","Reindeer Calf","Uncommon",44,10,40,[M]); sp("WinterLynx","Winter Lynx","Rare",140,8,30,[M,L])
sp("WhiteMoose","White Moose","Epic",560,300,700,[M]); sp("FrostAntlerDeer","Frost Antler Deer","Legendary",3100,40,120,[M], w=0.8)
# Frozen Lake sheet
sp("HarpSeal","Harp Seal","Common",12,8,30,[L]); sp("Puffin","Puffin","Common",11,0.3,0.6,[L])
sp("RingedSeal","Ringed Seal","Uncommon",40,50,90,[L,C]); sp("EmperorPenguin","Emperor Penguin","Uncommon",45,22,45,[L])
sp("SeaOtter","Sea Otter","Rare",130,14,45,[L]); sp("Beluga","Beluga","Rare",160,700,1600,[L])
sp("OrcaCalf","Orca Calf","Epic",600,180,500,[L]); sp("Narwhal","Narwhal","Epic",640,800,1600,[L], w=0.8)
sp("IcebackTurtle","Iceback Turtle","Legendary",3000,150,500,[L])
# Glacier Caves sheet
sp("GlacierBat","Glacier Bat","Uncommon",42,0.02,0.06,[C]); sp("FrostSalamander","Frost Salamander","Uncommon",38,0.5,2,[C])
sp("CrystalFox","Crystal Fox","Rare",150,4,10,[C]); sp("AmethystRam","Amethyst Ram","Rare",145,70,140,[C])
sp("IcehornYak","Icehorn Yak","Epic",580,300,1000,[C]); sp("GlacierBear","Glacier Bear","Epic",620,250,800,[C])
sp("QuartzLynx","Quartz Lynx","Legendary",3200,15,40,[C]); sp("CrystalScorpion","Crystal Scorpion","Legendary",3400,2,8,[C], w=0.8)
# Ancient Tundra sheet (Woolly Mammoth + Saber Tooth Cat = remodels of existing)
sp("DireWolf","Dire Wolf","Epic",600,50,80,[L,C]); sp("AncientMuskOx","Ancient Musk Ox","Epic",540,200,450,[L])
sp("WoollyRhino","Woolly Rhino","Legendary",3000,1500,3000,[C]); sp("GiantSloth","Ice Age Giant Sloth","Legendary",3100,1000,4000,[C])
sp("FrostElk","Frost Elk","Mythical",15000,350,700,[L,C]); sp("GlacialBehemoth","Glacial Behemoth","Ancient",220000,6000,15000,[C])
# Enchanted Creatures sheet
sp("MoonHare","Moon Hare","Mythical",13000,2,6,[M,L]); sp("RuneTortoise","Rune Tortoise","Mythical",16000,200,600,[C])
sp("CelestialOwl","Celestial Owl","Celestial",60000,3,8,[M]); sp("AuroraStag","Aurora Stag","Celestial",65000,120,300,[L,C])
sp("FrostPhoenix","Frost Phoenix","Celestial",70000,8,20,[C]); sp("StarfinLeviathan","Starfin Leviathan","Ancient",200000,20000,60000,[L])
sp("SnowDragon","Snow Dragon","Ancient",240000,800,2400,[C]); sp("CrownOfWinter","Crown of Winter","Secret",800000,6,18,[M,L,C])
# Deep Hollow exclusives (+2 extras: Shade Vole, Hollow Sovereign)
sp("ShadeVole","Shade Vole","Uncommon",48,0.05,0.2,[D]); sp("ObsidianFox","Obsidian Fox","Rare",170,4,10,[D])
sp("VoidPenguin","Void Penguin","Rare",160,20,45,[D]); sp("HollowMoth","Hollow Moth","Epic",650,0.5,2,[D])
sp("BlackIceWolf","Black Ice Wolf","Epic",700,60,110,[D]); sp("ShadowAntlerStag","Shadow Antler Stag","Legendary",3500,150,350,[D])
sp("EclipseRaven","Eclipse Raven","Mythical",18000,2,6,[D]); sp("AbyssalSerpent","Abyssal Serpent","Celestial",75000,500,1500,[D])
sp("BlackIceColossus","Black Ice Colossus","Ancient",260000,8000,20000,[D]); sp("HollowSovereign","Hollow Sovereign","Secret",900000,250,600,[D])
# extra 3rd: Ptarmigan
sp("Ptarmigan","Ptarmigan","Uncommon",40,0.4,0.7,[M])

assert len(S) == 70, len(S)
assert sum(1 for s in S if not s["old"]) == 50

def tier_weights(z, ice):
    zone = ZONES[z]; hp, boost, floor, vm = ICE[ice]
    w = {t: BASE[t] * zone["mult"].get(t, 1) for t in ORDER}
    fi = ORDER.index(floor) if floor else 0
    for i, t in enumerate(ORDER):
        w[t] = 0 if i < fi else w[t] * (1 + boost * i)
    tot = sum(w.values())
    return {t: w[t] / tot for t in ORDER}

def pool(z, t):
    return [s for s in S if s["tier"] == t and z in s["zones"]]

def zone_tier_odds(z):
    zone = ZONES[z]; it = sum(zone["ice"].values()); comb = {t: 0 for t in ORDER}
    for ice, iw in zone["ice"].items():
        for t, p in tier_weights(z, ice).items():
            comb[t] += p * iw / it
    return comb

def species_odds(z):
    out = {}
    for t, p in zone_tier_odds(z).items():
        pl = pool(z, t)
        if p > 0 and not pl:
            out[f"!!EMPTY {t}"] = p
            continue
        tw = sum(s["w"] for s in pl)
        for s in pl:
            out[s["id"]] = p * s["w"] / tw
    return out

def weight_mult(s, wt):
    span = s["wmax"] - s["wmin"]; f = 0.5 if span <= 0 else min(1, max(0, (wt - s["wmin"]) / span))
    return 0.70 + 1.5 * f ** 1.6

def mut_table(z):
    m = list(MUT)
    if z == D: m.append(MUT_DH_EXTRA)
    return m

def income(v):
    raw = v * 0.0045
    return raw if raw <= 40 else 40 + (raw - 40) ** 0.55

def mc(z, n=200000, seed=1):
    rng = random.Random(seed); zone = ZONES[z]
    ices = list(zone["ice"].items()); it = sum(w for _, w in ices)
    muts = mut_table(z); mt = sum(w for _, w, _ in muts)
    ev = 0; hp = 0; tw_cache = {ice: tier_weights(z, ice) for ice, _ in ices}
    for _ in range(n):
        r = rng.random() * it; acc = 0
        for ice, w in ices:
            acc += w
            if r <= acc: break
        hp += ICE[ice][0]
        r = rng.random(); acc = 0
        for t in ORDER:
            acc += tw_cache[ice][t]
            if r <= acc: break
        pl = pool(z, t); tws = sum(s["w"] for s in pl); r = rng.random() * tws; acc = 0
        for s in pl:
            acc += s["w"]
            if r <= acc: break
        wt = s["wmin"] + (s["wmax"] - s["wmin"]) * rng.random() ** 1.85
        r = rng.random() * mt; acc = 0
        for mid, w, mul in muts:
            acc += w
            if r <= acc: break
        ev += s["base"] * weight_mult(s, wt) * mul * ICE[ice][3]
    return ev / n, hp / n

if __name__ == "__main__":
    TOOLS = [("Hair Dryer", 10), ("Portable Heater", 25), ("Heat Gun", 60), ("Thermal Blower", 140), ("Heat Blaster", 350), ("Industrial Melter", 900)]
    res = {"tiers": {}, "species": {}, "ev": {}}
    for z in ZONES:
        res["tiers"][z] = zone_tier_odds(z)
        res["species"][z] = species_odds(z)
        ev, hp = mc(z)
        dh = 1.25 if z == D else 1
        res["ev"][z] = dict(ev=ev * dh, hp=hp, permin={n: ev * dh / (hp / mps + 6) * 60 for n, mps in TOOLS},
                            melts_per_hour={n: 3600 / (hp / mps + 6) for n, mps in TOOLS})
    # mutation share
    json.dump(res, open(sys.argv[1], "w"), indent=1)
    for z in ZONES:
        print(z, " ".join(f"{t[:3]}={v*100:.4f}%" for t, v in res["tiers"][z].items()))
        e = res["ev"][z]; print("   EV/melt %.0f  hp %.0f  " % (e["ev"], e["hp"]) + ", ".join(f"{k} {v:,.0f}/min" for k, v in e["permin"].items()))
        empties = [k for k in res["species"][z] if k.startswith("!!")]
        if empties: print("   EMPTY:", empties)
