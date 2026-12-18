import importlib.util, sys
spec = importlib.util.spec_from_file_location("rm", "roster_model.py"); rm = importlib.util.module_from_spec(spec); spec.loader.exec_module(rm)

def analytic_ev(z):
    """Exact EV: E[weightMult] per species analytic via numeric integration over U^1.85."""
    zone = rm.ZONES[z]; it = sum(zone["ice"].values())
    muts = rm.mut_table(z); mt = sum(w for _, w, _ in muts); mutev = sum(w*m for _, w, m in muts) / mt
    by_tier = {t: 0.0 for t in rm.ORDER}
    N = 2000
    def ewm(s):
        acc = 0
        for k in range(N):
            u = (k + 0.5) / N
            wt = s["wmin"] + (s["wmax"] - s["wmin"]) * u ** 1.85
            acc += rm.weight_mult(s, wt)
        return acc / N
    cache = {}
    for ice, iw in zone["ice"].items():
        tw = rm.tier_weights(z, ice); vm = rm.ICE[ice][3]
        for t, p in tw.items():
            if p == 0: continue
            pl = rm.pool(z, t); ws = sum(s["w"] for s in pl)
            for s in pl:
                if s["id"] not in cache: cache[s["id"]] = ewm(s)
                by_tier[t] += iw / it * p * s["w"] / ws * s["base"] * cache[s["id"]] * vm * mutev
    return by_tier, mutev

def report(label):
    print("==", label)
    for z in rm.ZONES:
        bt, mev = analytic_ev(z)
        tot = sum(bt.values()) * (1.25 if z == "DeepHollow" else 1)
        print(f"{z:13s} EV {tot:9,.0f}  mutEV {mev:.3f}  " + " ".join(f"{t[:3]} {v/sum(bt.values())*100:4.1f}%" for t, v in bt.items() if v > 0))

if __name__ == "__main__":
    report("proposed v1")
