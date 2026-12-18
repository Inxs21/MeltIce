import importlib.util
spec = importlib.util.spec_from_file_location("t", "tune.py"); t = importlib.util.module_from_spec(spec); spec.loader.exec_module(t); rm = t.rm
rm.BASE.update(Celestial=0.012, Ancient=0.003, Secret=0.0006)
rm.MUT[:] = [("Normal", 93.316, 1), ("Golden", 4, 3), ("Crystal", 1.5, 5), ("Shadow", 0.5, 4), ("Rainbow", 0.5, 10),
             ("Aurora", 0.15, 12), ("Diamond", 0.03, 20), ("Celestial", 0.004, 50)]
rm.MUT_DH_EXTRA = ("BlackIce", 0.04, 25)
vals = dict(CelestialOwl=42000, AuroraStag=45000, FrostPhoenix=48000, AbyssalSerpent=50000,
            StarfinLeviathan=130000, SnowDragon=150000, GlacialBehemoth=140000, BlackIceColossus=150000,
            CrownOfWinter=450000, HollowSovereign=480000,
            ShadeVole=42, ObsidianFox=145, VoidPenguin=140, HollowMoth=560, BlackIceWolf=620,
            ShadowAntlerStag=2900, EclipseRaven=15500)
for s in rm.S:
    if s["id"] in vals: s["base"] = vals[s["id"]]
if __name__ == "__main__":
    t.report("proposed v2")
    for z in rm.ZONES:
        o = rm.zone_tier_odds(z)
        print(z, " ".join(f"{k[:3]} 1/{1/v:,.0f}" for k, v in o.items() if v > 0 and k in ("Legendary","Mythical","Celestial","Ancient","Secret")))
