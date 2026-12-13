"""Sauce bottle sounds: squeeze start, stream loop, stream-on-body loop, release,
first-contact accent, hit splats, monster defeat, low-sauce air sputters."""
import numpy as np
import sfx
from sfx import SR, n_of, t_of, rng_of, place, place_wrap

OUT = "out/"


def wet_texture(n, rng, centres, spreads, q, rates, depth, slope=-3.0):
    """Noise through a few band-passes whose centres wander: the moving little
    cavities of a thick liquid. Each band also flutters in level."""
    out = np.zeros(n)
    for c, s, r in zip(centres, spreads, rates):
        src = sfx.colored(n, rng, slope)
        fc = c * np.exp(sfx.smooth_random(n, rng, r, -1, 1) * np.log(1 + s / c))
        band = sfx.svf(src, fc, q, "bp")
        am = sfx.smooth_random(n, rng, r * 2.2, 1 - depth, 1.0) ** 1.6
        out += band * am
    return out / len(centres)


def sputter_pops(rng, count, gap_ms, f_lo, f_hi, snap=0.35):
    """Air bursting through sauce at the nozzle: a few irregular wet pops."""
    total = 0.0
    events = []
    for _ in range(count):
        events.append(total)
        total += rng.uniform(*gap_ms) / 1000
    n = n_of(total + 0.08)
    out = np.zeros(n)
    for i, at in enumerate(events):
        a = rng.uniform(0.6, 1.0) * (1 - 0.12 * i)
        f = np.exp(rng.uniform(np.log(f_lo), np.log(f_hi)))
        place(out, sfx.bubble(f, a, xi=0.35, damp_scale=2.6), at)
        place(out, sfx.click(1.2, rng, 600, 6000) * snap * a, at)
        # the lip of the nozzle flapping: a couple of low cycles
        k = n_of(rng.uniform(0.006, 0.014))
        flap = np.sin(np.linspace(0, np.pi * rng.integers(2, 4), k)) * np.hanning(k)
        place(out, sfx.bp(np.concatenate([flap, np.zeros(200)]), 90, 1400) * 0.5 * a, at)
    return out


# ------------------------------------------------------------------ loops
def spray_loop(seed=11, seconds=3.0):
    rng = rng_of(seed)
    xf = 0.5
    n = n_of(seconds + xf)
    hiss = sfx.lp(sfx.bp(sfx.colored(n, rng, -2.0), 1200, 6000, 2), 6500, 2)
    hiss = sfx.biquad(hiss, "peak", 2200, 1.2, 3)
    hiss *= sfx.smooth_random(n, rng, 9, 0.72, 1.0)
    body = wet_texture(n, rng, [420, 900, 1600], [150, 280, 450], 3.0, [5.5, 8.0, 11.0], 0.55)
    gurgle = sfx.bubbles_field(n, rng, 34, 170, 900, damp_scale=2.0, xi=0.15, rough=0.6)
    fizz = sfx.bubbles_field(n, rng, 170, 1800, 6000, damp_scale=1.5, xi=0.1)
    rumble = sfx.lp(sfx.colored(n, rng, -6.0), 260, 2) * sfx.smooth_random(n, rng, 6, 0.4, 1.0)
    sput = np.zeros(n)
    for at in rng.uniform(0.2, seconds + xf - 0.2, 3):
        place(sput, sputter_pops(rng, rng.integers(2, 4), (9, 22), 160, 420, 0.25), at, 0.5)
    surge = sfx.smooth_random(n, rng, 1.3, 0.82, 1.0)
    x = (0.12 * hiss + 1.00 * body + 0.30 * gurgle + 0.035 * fizz
         + 0.10 * rumble + 0.35 * sput) * surge
    x = sfx.hp(x, 70, 2)
    return sfx.make_loop(x, xf)


def contact_loop(seed=23, seconds=3.0):
    """줄기가 몸에 꽂히는 동안(2026-12-14): 철벅철벅. 소스 덩이가 잇달아 철벅 부딪히고(`slosh`), 그 밑에서
    몸을 타고 흘러내리는 소스가 출렁인다. 전에는 1초에 140번 튀는 작은 물방울이라 "치이익"으로 들렸다.
    게임은 이 소리를 0.7~0.94배 높이로 튼다(`on_target_pitch`): 그만큼 높고 빠르게 만든다."""
    rng = rng_of(seed)
    xf = 0.5
    n = n_of(seconds + xf)
    # 몸을 타고 흐르는 소스: 낮게 출렁이는 바닥 소리
    bed = wet_texture(n, rng, [320, 760, 1400], [120, 240, 400], 2.4, [7.0, 10.0, 14.0], 0.75)
    churn = sfx.bp(sfx.colored(n, rng, -4.0), 130, 520, 2) * sfx.smooth_random(n, rng, 16, 0.15, 1.0) ** 2
    gurgle = sfx.bubbles_field(n, rng, 30, 180, 650, damp_scale=1.6, xi=0.35, rough=0.5)
    hiss = sfx.bp(sfx.colored(n, rng, -2.0), 1800, 6500, 2) * sfx.smooth_random(n, rng, 9, 0.5, 1.0)
    under = 0.55 * bed + 0.5 * churn + 0.3 * gurgle + 0.05 * hiss
    under = sfx.make_loop(sfx.hp(under, 70, 2), xf)
    # 그 위로 덩이들이 철벅, 철벅: 루프 길이 안에서 돌려 놓아 이음매가 없다. 간격과 크기를 흔들어
    # 기계처럼 고르게 두드리지 않게 하고, 가끔 두 덩이가 겹쳐 떨어진다
    m = len(under)
    hits = np.zeros(m)
    at = 0.0
    while at < seconds - 0.02:
        w = rng.uniform(0.4, 1.0)
        s = slosh(int(rng.integers(1, 10 ** 6)), weight=w, length=0.2, pocket=(230, 330))
        place_wrap(hits, s, at, rng.uniform(0.45, 1.0))
        if rng.uniform() < 0.2:
            s2 = slosh(int(rng.integers(1, 10 ** 6)), weight=w * 0.6, length=0.16, pocket=(260, 360))
            place_wrap(hits, s2, at + rng.uniform(0.025, 0.05), 0.5)
        at += rng.uniform(0.085, 0.17)
    hits = sfx.hp(hits, 70, 2)
    return under / (np.std(under) + 1e-9) * 0.5 + hits / (np.std(hits) + 1e-9)


# ------------------------------------------------------------------ one-shots
def start(seed=31):
    rng = rng_of(seed)
    n = n_of(0.24)
    out = np.zeros(n)
    # bottle wall giving under the hand
    env = np.exp(-t_of(n) / 0.012)
    place(out, sfx.crackle(n_of(0.035), rng, 420, 1800, 6000, env=env[:n_of(0.035)]), 0.0, 0.05)
    place(out, sfx.thump(300, 210, 0.012, 0.05), 0.0, 0.18)
    # air ahead of the sauce: the first sputter
    place(out, sputter_pops(rng, 3, (7, 13), 200, 480, 0.3), 0.006, 0.55)
    # the stream breaking out of the nozzle: "pssht", resonance falling as it settles
    m = n_of(0.20)
    tt = t_of(m)
    src = sfx.colored(m, rng, -2.0)
    fc = 1100 + 2300 * np.exp(-tt / 0.035)
    burst = sfx.svf(src, fc, 2.4, "bp") * sfx.env_ad(m, 0.004, 0.05)
    place(out, burst, 0.012, 0.85)
    squelch = sfx.svf(sfx.colored(m, rng, -4.0), 700 - 300 * (1 - np.exp(-tt / 0.03)), 5.0, "bp")
    place(out, squelch * sfx.env_ad(m, 0.003, 0.03), 0.014, 0.6)
    for at in np.sort(rng.uniform(0.02, 0.11, 5)):
        place(out, sfx.bubble(np.exp(rng.uniform(np.log(260), np.log(1100))), rng.uniform(0.15, 0.35),
                              xi=0.15, damp_scale=1.8), at)
    out = sfx.hp(out, 60, 2)
    return sfx.fade(out, 0.0005, 0.04)


def end(seed=41):
    rng = rng_of(seed)
    n = n_of(0.27)
    out = np.zeros(n)
    m = n_of(0.08)
    # the stream cut off
    place(out, sfx.bp(sfx.colored(m, rng, -2.0), 800, 5000) * np.exp(-t_of(m) / 0.018), 0.0, 0.45)
    # bottle springing back and pulling air in through the nozzle: a rising "fssp"
    m = n_of(0.12)
    tt = t_of(m)
    fc = 700 * (2600 / 700) ** np.clip(tt / 0.07, 0, 1)
    suck = sfx.svf(sfx.colored(m, rng, -2.0), fc, 3.0, "bp") * sfx.env_ad(m, 0.016, 0.035)
    place(out, suck, 0.025, 0.7)
    place(out, sfx.crackle(n_of(0.07), rng, 260, 1500, 5000), 0.045, 0.035)
    # the air reaching the sauce inside: a clear gulp, then a smaller one
    place(out, sfx.bubble(430, 0.5, xi=0.25, damp_scale=1.7, rough=0.5, pinch=0.4), 0.105)
    place(out, sfx.bubble(690, 0.22, xi=0.2, damp_scale=1.8, rough=0.5, pinch=0.4), 0.15)
    # last drip off the tip
    place(out, sfx.click(0.8, rng, 1500, 8000) * 0.06, 0.19)
    place(out, sfx.bubble(1500, 0.06, xi=0.1, damp_scale=1.6), 0.1905)
    out = sfx.hp(out, 60, 2)
    return sfx.fade(out, 0.0005, 0.03)


def splat(seed, weight=1.0, length=0.24):
    """A gob of sauce landing on a soft body: contact tick, thump, a falling 'splt',
    a few squelch bubbles and the spray pattering down after it."""
    rng = rng_of(seed)
    n = n_of(length + 0.05 * weight)
    out = np.zeros(n)
    place(out, sfx.click(rng.uniform(1.0, 2.0), rng, 400, 8000), 0.0, 0.55)
    f0 = rng.uniform(150, 210) / weight ** 0.35
    place(out, sfx.thud(f0 * 1.6, 0.018 * weight ** 0.6, 0.15, rng, tone=0.3, f_tone=f0), 0.0,
          0.8 * weight ** 0.3)
    m = n_of(0.20)
    tt = t_of(m)
    fc = 650 + rng.uniform(1200, 1800) * np.exp(-tt / rng.uniform(0.04, 0.07))
    splash = sfx.svf(sfx.colored(m, rng, -2.5), fc, 1.8, "bp") * sfx.env_ad(m, 0.0015, 0.05 * weight ** 0.5)
    place(out, splash, 0.0005, 0.95)
    spray = sfx.hp(sfx.colored(m, rng, -1.0), 3000, 2) * sfx.env_ad(m, 0.001, 0.014)
    place(out, spray, 0.0, 0.15)
    squelch = sfx.svf(sfx.colored(m, rng, -4.0), 620 - 260 * (1 - np.exp(-tt / 0.03)), 4.5, "bp")
    place(out, squelch * sfx.env_ad(m, 0.002, 0.035 * weight ** 0.5), 0.003, 0.65)
    for at in np.sort(rng.uniform(0.004, 0.07, rng.integers(4, 8))):
        place(out, sfx.bubble(np.exp(rng.uniform(np.log(240), np.log(1000))), rng.uniform(0.15, 0.4),
                              xi=0.2, damp_scale=1.7, rough=0.4), at)
    k = int(rng.integers(5, 11) * weight)
    for i, at in enumerate(np.sort(rng.uniform(0.04, length - 0.03, k))):
        a = rng.uniform(0.05, 0.16) * (1 - at / length)
        place(out, sfx.click(0.6, rng, 1200, 8000) * a, at)
        place(out, sfx.bubble(np.exp(rng.uniform(np.log(1300), np.log(4200))), a * 0.8,
                              xi=0.1, damp_scale=1.4), at + 0.001)
    out = sfx.hp(out, 55, 2)
    return sfx.fade(out, 0.0003, 0.03)


def slosh(seed, weight=1.0, length=0.30, pocket=(160, 230)):
    """철벅(2026-12-14): 소스 한 덩이가 무르고 젖은 몸에 철썩 붙는 소리. 몬스터가 소스에 맞을 때 쓴다
    (처음 맞을 때 `contact`, 계속 맞는 동안 `splat_1..3`). 덩이가 닿는 납작한 "철", 둘레로 튀는 소스의
    "쏴", 덩이가 가둔 공기 주머니가 울리며 꺼지는 둥근 "벅", 그 뒤로 출렁이며 흘러내리고 떨어지는 방울."""
    rng = rng_of(seed)
    w = weight
    n = n_of(length + 0.08 * w)
    out = np.zeros(n)
    # 철: 덩이가 젖은 면에 납작하게 닿는 소리. 짧고 넓은 대역, 그 밑의 묵직한 무게
    m = n_of(0.04)
    slap = sfx.bp(sfx.colored(m, rng, -1.0), 350, 6500) * np.exp(-t_of(m) / (0.0035 + 0.002 * w))
    place(out, slap, 0.0, 0.75)
    place(out, sfx.thud(230 / w ** 0.3, 0.018 * w ** 0.5, 0.14, rng, tone=0.5, f_tone=120 / w ** 0.3),
          0.0, 0.85 * w ** 0.3)
    # 쏴: 둘레로 튀어 나가는 소스 막. 방울이 퍼지며 소리가 내려간다
    m = n_of(0.18 + 0.06 * w)
    tt = t_of(m)
    fc = 750 + 2300 * np.exp(-tt / (0.022 + 0.01 * w))
    spray = sfx.svf(sfx.colored(m, rng, -2.0), fc, 1.3, "bp") * sfx.env_ad(m, 0.002, 0.03 * w ** 0.5)
    place(out, spray, 0.002, 0.75)
    # 벅: 덩이 밑에 갇힌 공기 주머니가 짧게 울리며 꺼진다. 큰 것 하나, 작은 것 하나. 오래 맑게 울리며
    # 올라가면 만화의 물방울 "뽀잉"이 되므로 짧고 거칠게
    f_pocket = rng.uniform(*pocket) / w ** 0.35
    place(out, sfx.bubble(f_pocket, 1.0, xi=0.35, damp_scale=1.15, rough=0.6, pinch=0.0), 0.016 + 0.006 * w)
    place(out, sfx.bubble(f_pocket * rng.uniform(1.7, 2.2), 0.4, xi=0.3, damp_scale=1.4, rough=0.6),
          0.03 + 0.01 * w)
    # 출렁: 붙은 소스가 몸을 타고 미끄러지며 흔들린다. 덩어리지게(좁은 띠는 "웅" 하는 울림이 된다)
    m = n_of(length)
    tt = t_of(m)
    centre = 380 * np.exp(0.5 * sfx.smooth_random(m, rng, 18, -1, 1))
    wob = sfx.svf(sfx.colored(m, rng, -3.0), centre, 1.1, "bp")
    wob = wob * sfx.smooth_random(m, rng, 30, 0.0, 1.0) ** 3 * np.exp(-tt / (0.045 * w + 0.02))
    place(out, wob / (np.std(wob[:n_of(0.08)]) + 1e-9), 0.028, 0.3)
    for at in np.sort(rng.uniform(0.04, 0.16 + 0.05 * w, int(rng.integers(2, 4)))):
        place(out, sfx.bubble(np.exp(rng.uniform(np.log(150), np.log(420))), rng.uniform(0.15, 0.35),
                              xi=0.35, damp_scale=1.2, rough=0.5), at)
    # 떨어지는 방울들
    k = int(rng.integers(4, 8) * w)
    for at in np.sort(rng.uniform(0.05, length, k)):
        a = rng.uniform(0.04, 0.12) * (1 - at / (length + 0.05))
        place(out, sfx.click(0.5, rng, 1000, 7000) * a, at)
        place(out, sfx.bubble(np.exp(rng.uniform(np.log(900), np.log(3000))), a * 0.8, xi=0.2, damp_scale=1.5),
              at + 0.001)
    out = sfx.hp(out, 50, 2)
    return sfx.fade(out, 0.0003, 0.03)


def defeat(seed=71):
    """A tomato-bodied monster giving way: the skin tears, it bursts, the bulk
    slops down and the juice rains round it."""
    rng = rng_of(seed)
    n = n_of(0.95)
    out = np.zeros(n)
    # skin stretched past its limit, then tearing
    tear_n = n_of(0.05)
    tear_env = np.linspace(0.2, 1.0, tear_n) ** 2
    place(out, sfx.crackle(tear_n, rng, 1400, 900, 5200, env=tear_env, ping_q=4), 0.0, 0.10)
    place(out, sfx.click(2.5, rng, 200, 7000), 0.045, 0.8)
    # the burst
    place(out, sfx.thud(260, 0.06, 0.5, rng, tone=0.35, f_tone=105), 0.045, 0.9)
    m = n_of(0.6)
    tt = t_of(m)
    fc = 650 + 2400 * np.exp(-tt / 0.09)
    gush = sfx.svf(sfx.colored(m, rng, -2.5), fc, 1.5, "bp") * sfx.env_ad(m, 0.002, 0.12)
    place(out, gush, 0.046, 1.0)
    place(out, sfx.hp(sfx.colored(m, rng, -1.0), 2800, 2) * sfx.env_ad(m, 0.001, 0.03), 0.045, 0.35)
    slop = sfx.svf(sfx.colored(m, rng, -4.5), 480 - 220 * (1 - np.exp(-tt / 0.08)), 3.5, "bp")
    place(out, slop * sfx.env_ad(m, 0.004, 0.1), 0.05, 0.8)
    # gloopy chunks sloshing down
    for at in np.sort(rng.uniform(0.07, 0.36, 7)):
        place(out, sfx.bubble(np.exp(rng.uniform(np.log(110), np.log(420))), rng.uniform(0.25, 0.55),
                              xi=0.3, damp_scale=2.0), at)
    # juice and bits landing around: small splats, thinning out
    for at in np.sort(rng.uniform(0.16, 0.85, 26)):
        w = (1 - (at - 0.16) / 0.75) ** 1.5
        s = splat(int(rng.integers(1, 10**6)), weight=0.45, length=0.12)
        place(out, s, at, rng.uniform(0.08, 0.28) * w + 0.02)
    out = sfx.hp(out, 45, 2)
    return sfx.fade(out, 0.0005, 0.08)


def air_puff(seed):
    """Low sauce: the bottle spits air through what is left at the nozzle."""
    rng = rng_of(seed)
    # The game coughs one of these every 0.12 s on the same player, so each stays
    # under 0.11 s and fades out on its own rather than being cut.
    pops = sputter_pops(rng, int(rng.integers(2, 4)), (8, 18), 170, 520, 0.4)
    n = n_of(0.105)
    out = np.zeros(n)
    place(out, pops, 0.0)
    hiss = sfx.bp(sfx.colored(n, rng, -1.5), 1200, 6500) * sfx.env_ad(n, 0.004, 0.03)
    place(out, hiss, 0.0, 0.22)
    out = sfx.hp(out, 70, 2)
    return sfx.fade(out, 0.0003, 0.035)


if __name__ == "__main__":
    import os
    os.makedirs(OUT, exist_ok=True)

    def built(fn, *args, **kwargs):
        # 소리마다 거품 난수를 처음부터 쓴다(2026-12-14): 한 소리를 고쳐도 다른 소리가 바뀌지 않는다
        with sfx.own_bubbles():
            return fn(*args, **kwargs)

    made = {
        "spray_loop": built(spray_loop),
        "contact_loop": built(contact_loop),
        "start": built(start),
        "end": built(end),
        "contact": built(slosh, 97, weight=1.5, length=0.36),
        "splat_1": built(slosh, 101),
        "splat_2": built(slosh, 202, weight=1.15),
        "splat_3": built(slosh, 303, weight=0.85),
        "defeat": built(defeat),
        "air_puff_1": built(air_puff, 5),
        "air_puff_2": built(air_puff, 6),
        "air_puff_3": built(air_puff, 7),
    }
    targets = {"spray_loop": -16.8, "contact_loop": -14.5, "start": -15.5, "end": -17.9,
               "contact": -15.2, "splat_1": -15.0, "splat_2": -15.0, "splat_3": -15.0,
               "defeat": -16.5, "air_puff_1": -18.0, "air_puff_2": -18.0, "air_puff_3": -18.0}
    items = []
    for name, x in made.items():
        y = sfx.match_loudness(x, targets[name], -1.5)
        sfx.write(OUT + name + ".wav", y)
        seam = f" seam {sfx.loop_seam(y):.2f}" if "loop" in name else ""
        print(sfx.report(name, y) + seam)
        items.append((name, y))
    sfx.sheet("sauce_sheet.png", items)
