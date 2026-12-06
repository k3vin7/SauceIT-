"""Economy check (tools/economy_sim.py: python3 tools/economy_sim.py): current game (v0, coins) against the proposed dollar economy.

Run model, per stage clear (failed runs pay nothing and are not modelled):
  bank = base + leftover in-stage cash + sold luxury items (all appraised and sold)
In-stage cash (Tomatina): corpse searches, 3 refuge survivor gifts, Ines, boss bounty,
minus what the team spends at refuge shops. Texas has no shop, gifts, Ines or bounty.
"""
import random, statistics as st, sys

TRIALS = 20000
LUX = {  # weight, genuine chance, genuine low, genuine high, fake price
    "bag":      (0.15, 0.30, 2000, 4000, 30),
    "necklace": (0.12, 0.30, 1500, 3000, 20),
    "earrings": (0.15, 0.35, 800, 1600, 20),
    "shoes":    (0.18, 0.40, 600, 1200, 30),
    "clothes":  (0.18, 0.25, 800, 1600, 50),
    "wallet":   (0.22, 0.50, 300, 600, 20),
}


def roll_item(rng):
    r, acc = rng.random(), 0.0
    for w, g, lo, hi, fake in LUX.values():
        acc += w
        if r < acc:
            break
    return round(rng.uniform(lo, hi) / 10) * 10 if rng.random() < g else fake


def body(rng, p):
    """One corpse search: (cash, item value or None)."""
    if rng.random() < p["empty"]:
        return 0, None
    if rng.random() < p["lux"]:
        return 0, roll_item(rng)
    steps, jackpot, jp = p["cash"]
    return (jackpot if rng.random() < jp else rng.choice(steps)), None


def one_run(rng, p, searched):
    cash, items = 0, []
    for _ in range(searched):
        c, it = body(rng, p)
        cash += c
        if it is not None:
            items.append(it)
    for _ in range(p.get("gifts", 0)):
        if rng.random() < 0.85:
            cash += rng.randint(*p["gift"]) * p.get("gift_scale", 1)
    if rng.random() < 0.7:
        cash += p.get("ines", 0)
    cash += p.get("bounty", 0)
    bank = p["base"] + p.get("tomato_bonus", 0) + max(0, cash - p.get("spend", 0)) + sum(items)
    return bank, items


def pct(xs, q):
    xs = sorted(xs)
    return xs[int(q * (len(xs) - 1))]


V0 = {  # current game on tomatina-spawner, in coins
    "stage_1":  dict(base=40, tomato_bonus=8, empty=1.0, lux=0, cash=([0], 0, 0)),
    "tomatina": dict(base=40, tomato_bonus=8, empty=0.0, lux=0.0, cash=([1, 2, 3, 4, 5], 10, 0.05),
                     gifts=3, gift=(10, 30), ines=25, bounty=20, spend=30),
    "texas":    dict(base=40, tomato_bonus=8, empty=0.40, lux=0.0, cash=([1, 2, 3, 4, 5], 10, 0.05)),
}
FINAL = {  # proposed, in dollars
    "stage_1":  dict(base=500, empty=1.0, lux=0, cash=([0], 0, 0)),
    "tomatina": dict(base=500, empty=0.0, lux=0.07, cash=([10, 20, 30, 40, 50], 100, 0.05),
                     gifts=3, gift=(10, 30), gift_scale=10, ines=250, bounty=200, spend=300),
    "texas":    dict(base=1500, empty=0.40, lux=0.024, cash=([5, 10, 15], 40, 0.05)),
}
PLANS = {
    "tomatina x18": [("tomatina", 18)],
    "texas x80": [("texas", 80)],
    "alternate": [("tomatina", 18), ("texas", 80)],
    "texas sweep": [("texas", 317)],
    "stage1 only": [("stage_1", 0)],
}


def runs_until(ver, plan, rng, goal, trials=4000):
    out = []
    for _ in range(trials):
        total = n = 0
        while total < goal:
            stage, searched = plan[n % len(plan)]
            total += one_run(rng, ver[stage], searched)[0]
            n += 1
        out.append(n)
    return st.median(out), pct(out, .1), pct(out, .9)


def report(name, ver, parts, unit):
    rng = random.Random(3)
    print(f"===== {name}  (parts total {unit}{sum(parts):,}, first {unit}{parts[0]:,})")
    for stage, searched in (("tomatina", 10), ("tomatina", 18), ("tomatina", 25),
                            ("texas", 40), ("texas", 80), ("texas", 160), ("texas", 317), ("stage_1", 0)):
        banks, lux, counts, big = [], [], [], 0
        for _ in range(TRIALS):
            b, items = one_run(rng, ver[stage], searched)
            banks.append(b); lux.append(sum(items)); counts.append(len(items))
            big += any(v >= 2000 for v in items)
        share = st.mean(lux) / st.mean(banks)
        first_ok = sum(b >= parts[0] for b in banks) / TRIALS
        print(f"  {stage:8s} x{searched:3d}: avg {unit}{st.mean(banks):7,.0f}  p10 {unit}{pct(banks,.1):7,.0f}"
              f"  p90 {unit}{pct(banks,.9):7,.0f} | lux share {share:4.0%} items {st.mean(counts):4.2f}"
              f" big-hit {big/TRIALS:5.1%} | 1st part after 1 run {first_ok:4.0%}")
    for label, plan in PLANS.items():
        med, lo, hi = runs_until(ver, plan, rng, sum(parts))
        print(f"  all parts via {label:13s}: median {med:4.1f} runs (p10 {lo}, p90 {hi})")


report("v0 current (coins)", V0, [100, 100, 100, 120, 120, 120], "c")
report("final (dollars)", FINAL, [1500, 1500, 2500, 3500, 4000, 4000], "$")
