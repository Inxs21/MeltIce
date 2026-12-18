import importlib.util
spec = importlib.util.spec_from_file_location("v2", "v2.py"); v2 = importlib.util.module_from_spec(spec); spec.loader.exec_module(v2); t = v2.t; rm = t.rm
# New species at their tier's existing average (Common 10, Unc 40, Rare 142, Epic 540, Leg 2750, Myth 15000), small spread.
par = dict(SnowshoeHare=10, Ermine=10, RedSquirrel=9, HarpSeal=11, Puffin=10,
           ArcticHare=40, ReindeerCalf=42, RingedSeal=38, EmperorPenguin=42, GlacierBat=40, FrostSalamander=38, Ptarmigan=40, ShadeVole=40,
           WinterLynx=140, SeaOtter=135, Beluga=150, CrystalFox=145, AmethystRam=140, ObsidianFox=142, VoidPenguin=140,
           WhiteMoose=540, OrcaCalf=560, Narwhal=560, IcehornYak=530, GlacierBear=550, DireWolf=540, AncientMuskOx=520, HollowMoth=540, BlackIceWolf=560,
           FrostAntlerDeer=2800, IcebackTurtle=2750, QuartzLynx=2800, CrystalScorpion=2850, WoollyRhino=2700, GiantSloth=2700, ShadowAntlerStag=2750,
           MoonHare=14500, RuneTortoise=15500, FrostElk=15000, EclipseRaven=15000)
for s in rm.S:
    if s["id"] in par: s["base"] = par[s["id"]]
    if s["id"] == "CrownOfWinter": s["zones"] = ["GlacierCaves"]
rm.ZONES["SnowyMeadow"]["mult"].update(Celestial=0.25, Secret=0)
rm.ZONES["FrozenLake"]["mult"].update(Celestial=0.2, Ancient=0.3, Secret=0)
rm.ZONES["DeepHollow"]["mult"].update(Celestial=2.4, Ancient=2.0, Secret=1.5)
if __name__ == "__main__":
    t.report("proposed v3")
    for z in rm.ZONES:
        o = rm.zone_tier_odds(z)
        print(z, " ".join(f"{k[:3]} 1/{1/v:,.0f}" for k, v in o.items() if v > 0 and k in ("Legendary","Mythical","Celestial","Ancient","Secret")))
