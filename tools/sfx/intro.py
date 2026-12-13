"""Tomatina intro and street sounds: festival crowd, water hose, Bongo truck engine,
truck door latch, tomato monster growl, panicked breathing."""
import numpy as np
import sfx
import voice
import sauce
from sfx import SR, n_of, t_of, rng_of, place, place_wrap

OUT = "out/"


def circular(fn, x):
    """Run a causal filter over a periodic signal without a seam."""
    n = len(x)
    return fn(np.concatenate([x, x, x]))[n:2 * n]


# ------------------------------------------------------------------ crowd
def babble_voice(dur, rng, kind, excited=0.0):
    n = n_of(dur)
    base = {"m": rng.uniform(100, 145), "f": rng.uniform(185, 245), "c": rng.uniform(250, 320)}[kind]
    fscale = {"m": 1.0, "f": 1.17, "c": 1.3}[kind]
    t = rng.uniform(0, 0.6)
    sylls = []
    while t < dur:
        if rng.random() < 0.1:
            t += rng.uniform(0.25, 0.9)
            continue
        length = rng.uniform(0.10, 0.24)
        sylls.append((t, length, rng.choice(list(voice.VOWELS)), rng.uniform(0.55, 1.0)))
        t += length + rng.uniform(0.02, 0.08)
    amp = np.zeros(n)
    f0 = np.full(n, base)
    pts = []
    for s, length, v, a in sylls:
        i0, i1 = n_of(s), min(n, n_of(s + length))
        if i0 >= n - 8:
            break
        m = i1 - i0
        amp[i0:i1] = np.maximum(amp[i0:i1], np.sin(np.linspace(0, np.pi, m)) ** 0.6 * a)
        f0[i0:i1] *= 1 + (a - 0.75) * 0.18 * np.sin(np.linspace(0, np.pi, m))
        pts.append((s + length * 0.5, tuple(np.array(voice.VOWELS[v]) * fscale * rng.uniform(0.94, 1.06, 5))))
    f0 *= (1 + 0.07 * sfx.smooth_random(n, rng, 1.4, -1, 1)) * (1 + 0.3 * excited)
    src = voice.glottal(n, f0, rng, breath=0.09) * amp
    cons = np.zeros(n)
    for s, length, v, a in sylls:
        if rng.random() < 0.5 and s > 0.05:
            k = n_of(rng.uniform(0.03, 0.08))
            fr = rng.standard_normal(k) * np.hanning(k)
            fr = sfx.hp(fr, 3800) if rng.random() < 0.6 else sfx.bp(fr, 1400, 5200)
            place(cons, fr * a * 0.7, s - k / SR * 0.85)
    ft = voice.frame_times(n)
    if not pts:
        pts = [(0.0, voice.VOWELS["a"])]
    F = voice.track(ft, pts)
    B = np.tile(np.array(voice.BANDWIDTHS, float) * fscale, (len(ft), 1))
    return voice.shape(src, F, B) + cons


def shout(rng, kind, vowel, length, rise=1.35):
    """A cheer: one long vowel that climbs and wavers ("¡eeeh!", "¡ooo!")."""
    n = n_of(length)
    base = {"m": rng.uniform(150, 200), "f": rng.uniform(260, 330)}[kind]
    fscale = {"m": 1.0, "f": 1.17}[kind]
    tt = t_of(n)
    contour = 1 + (rise - 1) * np.sin(np.pi * np.clip(tt / length * 1.3, 0, 1) / 2)
    vib = 1 + 0.025 * np.sin(2 * np.pi * rng.uniform(5, 6.5) * tt)
    src = voice.glottal(n, base * contour * vib, rng, breath=0.12, shimmer=0.08)
    env = np.minimum(1, tt / 0.06) * np.minimum(1, (length - tt) / 0.18) ** 1.5
    ft = voice.frame_times(n)
    F = np.tile(np.array(voice.VOWELS[vowel], float) * fscale * 1.04, (len(ft), 1))
    B = np.tile(np.array(voice.BANDWIDTHS, float) * fscale, (len(ft), 1))
    return voice.shape(src * env, F, B)


def laugh(rng, kind):
    pulses = int(rng.integers(4, 7))
    n = n_of(pulses * 0.14 + 0.2)
    base = {"m": rng.uniform(120, 160), "f": rng.uniform(220, 290)}[kind]
    out = np.zeros(n)
    for i in range(pulses):
        m = n_of(0.085)
        tt = t_of(m)
        f0 = base * (1.15 - 0.05 * i) * (1 - 0.08 * tt / 0.085)
        src = voice.glottal(m, f0, rng, breath=0.35, shimmer=0.1)
        env = np.sin(np.pi * tt / 0.085) ** 0.8
        place(out, src * env * (1 - 0.1 * i), i * 0.14)
    ft = voice.frame_times(n)
    F = np.tile(np.array(voice.VOWELS["a"], float) * (1.0 if kind == "m" else 1.17), (len(ft), 1))
    B = np.tile(np.array(voice.BANDWIDTHS, float) * 1.3, (len(ft), 1))
    return voice.shape(out, F, B)


def crowd(seconds=8.0, seed=5):
    rng = rng_of(seed)
    xf = 1.0
    dur = seconds + xf
    n = n_of(dur)
    mix = np.zeros(n)
    for _ in range(48):
        kind = rng.choice(["m", "f", "c"], p=[0.48, 0.42, 0.10])
        v = babble_voice(dur, rng, kind, excited=rng.uniform(0.0, 0.6))
        dist = rng.uniform(3, 32)
        v = sfx.lp(v, 9500 / (1 + dist / 10), 2)
        mix += v / (np.std(v) + 1e-9) / dist
    near = np.std(mix)
    for _ in range(7):
        kind = rng.choice(["m", "f"])
        s = shout(rng, kind, rng.choice(["e", "o", "a"]), rng.uniform(0.45, 1.0))
        dist = rng.uniform(5, 18)
        s = sfx.lp(s, 9000 / (1 + dist / 12), 2)
        place(mix, s / (np.std(s) + 1e-9) / dist * 1.6, rng.uniform(0.2, dur - 1.2))
    for _ in range(4):
        lg = laugh(rng, rng.choice(["m", "f"]))
        dist = rng.uniform(4, 14)
        place(mix, sfx.lp(lg, 7000, 2) / (np.std(lg) + 1e-9) / dist * 1.2, rng.uniform(0.2, dur - 1.2))
    # tomatoes landing round the square
    for _ in range(int(dur * 2.5)):
        s = sauce.splat(int(rng.integers(1, 10 ** 6)), weight=0.8, length=0.16)
        dist = rng.uniform(4, 25)
        place(mix, sfx.lp(s, 5000 / (1 + dist / 15), 2) * near * 1.4 / dist * 4, rng.uniform(0, dur - 0.3))
    bed = sfx.lp(sfx.colored(n, rng, -3.0), 1800, 2) * near * 0.25
    mix = mix + bed
    mix = sfx.room(mix, size=0.6, decay=1.2, mix=0.32, seed=8, damp=4200)[:n]
    mix = sfx.hp(mix, 90, 2)
    mix = sfx.biquad(mix, "highshelf", 1500, 0.7, 6.0)
    return sfx.make_loop(mix, xf)


# ------------------------------------------------------------------ hose
def hose(seconds=4.0, seed=9):
    rng = rng_of(seed)
    xf = 0.6
    n = n_of(seconds + xf)
    dur = n / SR
    sweep = sfx.smooth_random(n, rng, 0.6, 0.55, 1.0)
    jet = sfx.lp(sfx.bp(sfx.colored(n, rng, -2.0), 1200, 8000, 2), 7000, 2)
    jet = sfx.biquad(jet, "peak", 2800, 1.0, 2) * sfx.smooth_random(n, rng, 7, 0.82, 1.0)
    spl = np.zeros(n)
    for _ in range(rng.poisson(420 * dur)):
        at = rng.uniform(0, dur)
        a = min(rng.pareto(3.0) + 0.3, 3.0)
        place(spl, sfx.click(rng.uniform(0.3, 0.9), rng, 700, 6000) * a * 0.18, at)
        place(spl, sfx.bubble(np.exp(rng.uniform(np.log(500), np.log(3500))), a * 0.3,
                              xi=0.1, damp_scale=1.3, pinch=0.1), at + 0.0005)
    body = sauce.wet_texture(n, rng, [600, 1300, 2500], [200, 400, 650], 2.0, [9, 12, 15], 0.6, slope=-2.0)
    puddle = sfx.bubbles_field(n, rng, 70, 300, 1600, damp_scale=1.2, xi=0.1)
    x = (0.18 * jet + 0.5 * spl + 1.0 * body + 0.25 * puddle) * sweep
    x = sfx.room(x, size=0.5, decay=0.7, mix=0.18, seed=10, damp=5000)[:n]
    x = sfx.hp(x, 120, 2)
    return sfx.make_loop(x, xf)


# ------------------------------------------------------------------ engine
def engine(seconds=2.0, seed=13, rpm=1500.0):
    """Kia Bongo style 4-cylinder turbo diesel, heard from the cargo bed. Every
    component repeats exactly over the loop, so the loop has no seam."""
    rng = rng_of(seed)
    n = n_of(seconds)
    fire_hz = rpm / 60.0 * 2.0
    count = int(round(seconds * fire_hz))
    period = seconds / count
    cyl = [1.0, 0.84, 1.1, 0.93]
    exhaust = np.zeros(n)
    knock = np.zeros(n)
    for k in range(count):
        at = k * period + rng.normal(0, 0.0002)
        g = cyl[k % 4] * (1 + 0.07 * rng.standard_normal())
        m = n_of(0.016)
        tt = t_of(m)
        pulse = np.where(tt < 0.0045, np.sin(np.pi * tt / 0.0045), 0.0)
        pulse += 0.35 * rng.standard_normal(m) * np.exp(-tt / 0.003)
        place_wrap(exhaust, pulse * g, at)
        place_wrap(knock, sfx.click(0.7, rng, 1400, 7000) * g * rng.uniform(0.55, 1.0), at + 0.0007)
    ex = circular(lambda s: sfx.lp(sfx.biquad(sfx.biquad(s, "peak", 105, 2.0, 9), "peak", 235, 3.0, 5),
                                   480, 2), exhaust)
    kn = circular(lambda s: sfx.biquad(sfx.bp(s, 900, 7000, 2), "peak", 2700, 2.0, 6), knock)
    # valve train and injectors: fine ticking at 8 per crank turn
    valves = np.zeros(n)
    vcount = int(round(seconds * rpm / 60.0 * 8))
    for k in range(vcount):
        place_wrap(valves, sfx.click(0.4, rng, 3000, 10000) * rng.uniform(0.3, 1.0), k * seconds / vcount)
    crank = rpm / 60.0
    tt = t_of(n)
    hum = sum(a * np.sin(2 * np.pi * crank * h * tt + rng.uniform(0, 6.28))
              for h, a in [(2, 1.0), (4, 0.5), (6, 0.35), (8, 0.2), (12, 0.12), (16, 0.08)])
    turbo_f = round(3150 * seconds) / seconds
    turbo = np.sin(2 * np.pi * turbo_f * tt + 0.3 * np.sin(2 * np.pi * (1 / seconds) * tt))
    road_src = sfx.colored(n, rng, -4.0)
    road = circular(lambda s: sfx.lp(s, 520, 2), road_src)
    rattle = np.zeros(n)
    for k in range(0, count, 2):
        if rng.random() < 0.45:
            place_wrap(rattle, sfx.crackle(n_of(0.01), rng, 900, 1800, 5500), k * period + 0.004)
    x = (1.0 * ex / (np.std(ex) + 1e-9) + 0.16 * kn / (np.std(kn) + 1e-9)
         + 0.10 * hum / (np.std(hum) + 1e-9) + 0.012 * turbo + 0.30 * road
         + 0.05 * valves / (np.std(valves) + 1e-9) + 0.06 * rattle / (np.std(rattle) + 1e-9))
    x = circular(lambda s: sfx.hp(s, 30, 2), x)
    return x


# ------------------------------------------------------------------ latch
def creak(rng, length, f_from, f_to, level=1.0):
    n = n_of(length)
    tt = t_of(n)
    f = f_from + (f_to - f_from) * (tt / length)
    f *= 1 + 0.12 * sfx.smooth_random(n, rng, 9, -1, 1)
    p = sfx.pulse_train(n, f, rng, jitter=0.06, shimmer=0.35, width=0.25)
    p = sfx.biquad(sfx.biquad(sfx.biquad(p, "peak", 1150, 6, 12), "peak", 2350, 8, 10), "peak", 3600, 6, 6)
    p = sfx.bp(p, 400, 6000, 2)
    env = np.sin(np.pi * tt / length) ** 0.7 * sfx.smooth_random(n, rng, 14, 0.35, 1.0)
    return level * p * env / (np.std(p) + 1e-9)


def latch(seed=17):
    """Cargo door of a small truck: hand on the handle, the lever swung, the bolt
    clacks free, the panel booms, the latch rattles, the hinge creaks open."""
    rng = rng_of(seed)
    n = n_of(0.74)
    out = np.zeros(n)
    place(out, sfx.modal([2100, 5300, 8700], [0.012, 0.008, 0.005], [0.5, 0.35, 0.2], 0.05, rng), 0.0, 0.25)
    m = n_of(0.07)
    scrape = sfx.bp(rng.standard_normal(m), 1000, 4500) * sfx.smooth_random(m, rng, 60, 0.2, 1.0)
    scrape *= np.sin(np.linspace(0, np.pi, m))
    place(out, scrape, 0.02, 0.12)
    place(out, sfx.click(1.5, rng, 300, 9000), 0.10, 0.8)
    bolt = 1180 * sfx.BEAM_RATIOS[:5]
    place(out, sfx.modal(bolt, 0.05 / (1 + 0.6 * np.arange(5)), 1 / (1 + 0.7 * np.arange(5)),
                         0.3, rng, detune=0.01), 0.10, 0.5)
    panel = sfx.plate_modes(88, 26, rng)
    ptau = 0.09 * (88 / panel) ** 0.45
    pamp = rng.uniform(0.4, 1.0, 26) * (88 / panel) ** 0.35
    place(out, sfx.modal(panel, ptau, pamp, 0.5, rng), 0.102, 0.35)
    place(out, sfx.thud(320, 0.018, 0.12, rng, tone=0.2, f_tone=120), 0.10, 0.5)
    for i, at in enumerate([0.155, 0.188, 0.212, 0.229]):
        place(out, sfx.modal([1250, 3100, 5000], [0.02, 0.012, 0.008], [1, 0.5, 0.3], 0.06, rng, detune=0.03),
              at, 0.3 * (0.75 ** i))
    place(out, creak(rng, 0.36, 170, 245, 0.16), 0.30)
    out = sfx.room(out, size=0.4, decay=0.3, mix=0.12, seed=4)[:n]
    out = sfx.hp(out, 50, 2)
    return sfx.fade(out, 0.0003, 0.05)


# ------------------------------------------------------------------ growl
def growl(seed=19, length=1.16):
    """A tomato monster's growl: a rough, low voice with a wet throat."""
    rng = rng_of(seed)
    n = n_of(length)
    tt = t_of(n)
    contour = np.interp(tt, [0, 0.12, 0.38, 0.8, length], [52, 66, 80, 70, 50])
    src = voice.glottal(n, contour, rng, oq=0.78, jitter=0.05, shimmer=0.4, breath=0.35)
    sub = voice.glottal(n, contour * 0.5, rng, oq=0.7, jitter=0.07, shimmer=0.5, breath=0.1)
    src = src + 0.55 * sub
    ft = voice.frame_times(n)
    F = voice.track(ft, [(0.0, (420, 760, 1700, 2500)), (0.35, (560, 960, 1850, 2650)),
                         (0.8, (520, 820, 1750, 2550)), (length, (380, 700, 1650, 2450))])
    B = np.tile([140, 170, 220, 300], (len(ft), 1)).astype(float)
    y = voice.shape(src, F, B)
    y /= np.std(y) + 1e-9
    phase = np.cumsum(contour) / SR
    pulsed = (np.cos(2 * np.pi * phase) * 0.5 + 0.5) ** 3
    rasp = sfx.bp(rng.standard_normal(n), 900, 3200, 2) * pulsed
    y = y + 0.45 * rasp / (np.std(rasp) + 1e-9)
    gurgle = sfx.bubbles_field(n, rng, 55, 110, 520, damp_scale=2.4, xi=0.3, rough=0.7, pinch=0.4)
    y = y + 2.5 * gurgle / (np.std(gurgle) + 1e-9) * 0.3
    env = np.minimum(1, tt / 0.12) ** 1.5 * np.clip((length - tt) / 0.32, 0, 1) ** 1.3
    env *= sfx.smooth_random(n, rng, 11, 0.75, 1.0)
    y = sfx.soft_clip(y * env * 0.6, 2.2)
    y = sfx.room(y, size=0.4, decay=0.45, mix=0.12, seed=6)[:n]
    y = sfx.hp(y, 40, 2)
    return sfx.fade(y, 0.002, 0.04)


# ------------------------------------------------------------------ breathing
def breath_event(rng, kind, length, voiced=0.0, f0=180.0):
    n = n_of(length)
    tt = t_of(n)
    if kind == "in":
        F, B = (560, 1550, 2650, 4300), (260, 320, 420, 900)
        rise = np.sin(np.pi / 2 * np.clip(tt / (length * 0.72), 0, 1)) ** 1.4
        fall = np.cos(np.pi / 2 * np.clip((tt - length * 0.72) / (length * 0.28), 0, 1)) ** 1.2
        env = np.where(tt < length * 0.72, rise, fall)
    else:
        F, B = (760, 1250, 2500, 3800), (220, 260, 360, 700)
        env = np.minimum(1, tt / 0.03) * np.exp(-np.clip(tt - 0.03, 0, None) / (length * 0.45))
    src = sfx.colored(n, rng, -1.0)
    if voiced > 0:
        src = src + voiced * voice.glottal(n, f0 * (1 - 0.1 * tt / length), rng, breath=0.4, shimmer=0.15)
    ft = voice.frame_times(n)
    y = voice.shape(src, np.tile(F, (len(ft), 1)), np.tile(B, (len(ft), 1)))
    teeth = sfx.lp(sfx.hp(sfx.colored(n, rng, 0.0), 4500, 2), 9000, 2) * (0.12 if kind == "in" else 0.05)
    return (y / (np.std(y) + 1e-9) + teeth) * env


def panic_breath(seed=29, length=4.4):
    rng = rng_of(seed)
    n = n_of(length)
    out = np.zeros(n)
    t = 0.04
    k = 0
    while t < length - 0.25:
        speed = 1.0 - 0.12 * t / length
        li = rng.uniform(0.24, 0.32) * speed
        voiced_in = 0.12 if rng.random() < 0.3 else 0.0
        place(out, breath_event(rng, "in", li, voiced_in, rng.uniform(260, 320)), t, 0.8)
        t += li + rng.uniform(0.015, 0.04)
        le = rng.uniform(0.2, 0.28) * speed
        place(out, breath_event(rng, "out", le, rng.uniform(0.15, 0.4), rng.uniform(165, 200)), t, 1.0)
        t += le + rng.uniform(0.02, 0.06)
        k += 1
    out = sfx.room(out, size=0.2, decay=0.18, mix=0.06, seed=2)[:n]
    out = sfx.hp(out, 80, 2)
    return sfx.fade(out, 0.01, 0.1)


if __name__ == "__main__":
    import os
    os.makedirs(OUT, exist_ok=True)
    made = {
        "crowd": (crowd(), -24.0),
        "hose": (hose(), -18.5),
        "bongo_engine": (engine(), -18.4),
        "bongo_latch": (latch(), -18.5),
        "tomato_growl": (growl(), -17.5),
        "panic_breath": (panic_breath(), -20.0),
    }
    items = []
    for name, (x, target) in made.items():
        y = sfx.match_loudness(x, target, -1.5)
        sfx.write(OUT + name + ".wav", y)
        seam = f" seam {sfx.loop_seam(y):.2f}" if name in ("crowd", "hose", "bongo_engine") else ""
        print(sfx.report(name, y) + seam)
        items.append((name, y))
    sfx.sheet("intro_sheet.png", items)
