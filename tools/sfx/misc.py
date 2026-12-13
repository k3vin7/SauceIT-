"""Mechanical, coin, kitchen and impact sounds."""
import numpy as np
import sfx
import sauce
from sfx import SR, n_of, t_of, rng_of, place, place_wrap

OUT = "out/"

COIN_RATIOS = np.array([1.0, 1.73, 2.33, 3.91, 4.11, 5.2])  # free circular plate


def coin_hit(rng, f1, strength=1.0, damp=1.0, dur=0.6):
    """One coin struck: a contact tick and the coin ringing at its plate modes."""
    base = f1 * COIN_RATIOS * (1 + 0.01 * rng.standard_normal(len(COIN_RATIOS)))
    fs = np.concatenate([base, base * (1 + rng.uniform(0.002, 0.006, len(base)))])
    taus = np.tile(np.array([0.30, 0.22, 0.16, 0.10, 0.09, 0.06]) / damp, 2)
    amps = np.tile(np.array([1.0, 0.8, 0.7, 0.5, 0.45, 0.35]), 2) * rng.uniform(0.4, 1.0, len(fs))
    keep = fs < SR * 0.45
    ring = sfx.modal(fs[keep], taus[keep], amps[keep], dur, rng)
    tick = sfx.click(0.35, rng, 2500, 15000)
    out = np.zeros(len(ring))
    place(out, tick * 0.5, 0.0)
    out += ring * 0.6
    return strength * out


def win_small(seed=3):
    """Coin collected: two coins meeting, and the little bounce after."""
    rng = rng_of(seed)
    n = n_of(0.5)
    out = np.zeros(n)
    place(out, coin_hit(rng, 3650, 1.0, 1.4, 0.48), 0.0)
    place(out, coin_hit(rng, 4280, 0.8, 1.6, 0.48), 0.0012)
    place(out, coin_hit(rng, 3650, 0.32, 2.2, 0.4), 0.072)
    place(out, coin_hit(rng, 4280, 0.16, 2.6, 0.35), 0.118)
    out = sfx.hp(out, 600, 2)
    return sfx.fade(out, 0.0002, 0.08)


def jackpot(seed=4, length=3.1):
    """A big payout: a pour of coins clattering down into a pile."""
    rng = rng_of(seed)
    n = n_of(length)
    out = np.zeros(n)
    tt_events = list(np.sort(rng.uniform(0.0, 0.06, 4)))
    t = 0.06
    while t < length - 0.35:
        rate = 75 * np.exp(-max(0, t - 0.9) / 0.9) + 4
        t += rng.exponential(1 / rate)
        tt_events.append(t)
    for at in tt_events:
        if at >= length - 0.3:
            break
        pile = min(1, at / 1.6)  # later coins land on coins, not on the tray
        f1 = rng.uniform(3000, 4800)
        s = rng.uniform(0.25, 1.0) * (1.0 if rng.random() > 0.2 else 0.4)
        hit = coin_hit(rng, f1, s, damp=1.0 + 2.5 * pile, dur=0.5)
        place(out, hit, at)
        if rng.random() < 0.35:  # a dull knock of coins shifting in the pile
            place(out, sfx.modal([1400, 2300, 3700], [0.015, 0.01, 0.007], [1, 0.6, 0.3], 0.05, rng) * s * 0.4,
                  at + rng.uniform(0.002, 0.02))
    # the tray under the first coins
    place(out, sfx.modal(sfx.plate_modes(420, 14, rng), np.full(14, 0.12), rng.uniform(0.3, 1, 14), 0.6, rng),
          0.0, 0.15)
    out = sfx.room(out, size=0.3, decay=0.35, mix=0.1, seed=12)[:n]
    out = sfx.hp(out, 300, 2)
    return sfx.fade(out, 0.0002, 0.3)


def toaster_lever(seed=8):
    """Pressing a toaster's lever down until it catches."""
    rng = rng_of(seed)
    n = n_of(0.42)
    out = np.zeros(n)
    place(out, sfx.click(0.4, rng, 1500, 9000) * 0.25, 0.0)
    m = n_of(0.085)
    tt = t_of(m)
    scrape = sfx.bp(rng.standard_normal(m), 1800, 6500) * sfx.smooth_random(m, rng, 120, 0.15, 1.0)
    scrape *= np.sin(np.pi * tt / (0.085)) ** 0.5
    place(out, scrape, 0.006, 0.18)
    # the spring stretching as the carriage goes down: a rising, buzzy coil
    spring = sfx.svf(sfx.colored(m, rng, -1.0), 600 + 500 * tt / 0.085, 14, "bp")
    place(out, spring * np.sin(np.pi * tt / 0.085), 0.006, 0.25)
    # carriage bottoms out and the latch catches
    place(out, sfx.click(1.0, rng, 800, 10000), 0.092, 0.7)
    place(out, sfx.modal(2350 * sfx.BEAM_RATIOS[:4], [0.015, 0.01, 0.007, 0.005], [1, 0.6, 0.4, 0.25], 0.06, rng),
          0.092, 0.3)
    body = sfx.plate_modes(520, 16, rng)
    place(out, sfx.modal(body, 0.022 * (520 / body) ** 0.4, rng.uniform(0.4, 1.0, 16), 0.15, rng), 0.093, 0.3)
    place(out, sfx.thud(600, 0.008, 0.05, rng, tone=0.2, f_tone=260), 0.092, 0.35)
    # spring settling
    m = n_of(0.3)
    tt = t_of(m)
    twang = (np.sin(2 * np.pi * 820 * tt) + 0.8 * np.sin(2 * np.pi * 846 * tt)) * np.exp(-tt / 0.07)
    place(out, twang, 0.094, 0.06)
    out = sfx.room(out, size=0.3, decay=0.25, mix=0.12, seed=14)[:n]
    out = sfx.hp(out, 150, 2)
    return sfx.fade(out, 0.0002, 0.05)


def toast_pop(seed=9):
    """A toaster letting go: the latch snaps, the carriage slams into its stop,
    the spring rings and the toast flips out."""
    rng = rng_of(seed)
    n = n_of(0.55)
    out = np.zeros(n)
    place(out, sfx.click(0.8, rng, 1000, 12000), 0.0, 0.5)
    place(out, sfx.modal(2900 * sfx.BEAM_RATIOS[:4], [0.02, 0.012, 0.008, 0.005], [1, 0.6, 0.3, 0.2], 0.05, rng),
          0.0, 0.25)
    # carriage hitting the top stop
    place(out, sfx.click(1.2, rng, 500, 9000), 0.028, 0.9)
    body = sfx.plate_modes(480, 18, rng)
    place(out, sfx.modal(body, 0.035 * (480 / body) ** 0.4, rng.uniform(0.4, 1, 18), 0.25, rng), 0.028, 0.45)
    place(out, sfx.thud(400, 0.012, 0.08, rng, tone=0.2, f_tone=180), 0.028, 0.4)
    m = n_of(0.35)
    tt = t_of(m)
    f = 760 * (1 - 0.06 * (1 - np.exp(-tt / 0.05)))
    spring = (np.sin(2 * np.pi * np.cumsum(f) / SR) + 0.7 * np.sin(2 * np.pi * np.cumsum(f * 1.031) / SR))
    place(out, spring * np.exp(-tt / 0.09) * (1 + 0.3 * np.sin(2 * np.pi * 23 * tt)), 0.03, 0.12)
    # the toast leaving the slot
    m = n_of(0.12)
    tt = t_of(m)
    whoosh = sfx.svf(sfx.colored(m, rng, -2.0), 900 + 2600 * tt / 0.12, 1.5, "bp") * np.sin(np.pi * tt / 0.12) ** 2
    place(out, whoosh, 0.03, 0.22)
    out = sfx.room(out, size=0.3, decay=0.3, mix=0.12, seed=15)[:n]
    out = sfx.hp(out, 120, 2)
    return sfx.fade(out, 0.0002, 0.06)


def stew(seconds=6.0, seed=10):
    """A big pot of stew at a slow simmer: thick bubbles plopping at the surface."""
    rng = rng_of(seed)
    xf = 0.8
    n = n_of(seconds + xf)
    dur = n / SR
    out = np.zeros(n)
    t = 0.0
    while t < dur:
        t += rng.exponential(1 / 4.5)
        f = np.exp(rng.uniform(np.log(90), np.log(320)))
        a = rng.uniform(0.4, 1.0)
        place(out, sfx.bubble(f, a, xi=0.5, damp_scale=3.0, rough=0.8, pinch=0.6), t)
        # the skin of the stew breaking: a soft wet pop
        place(out, sfx.click(1.5, rng, 200, 1800) * a * 0.08, t + 0.004)
        place(out, sauce.splat(int(rng.integers(1, 10 ** 6)), weight=0.35, length=0.08) * a * 0.12, t + 0.006)
    small = sfx.bubbles_field(n, rng, 18, 300, 1100, damp_scale=2.2, xi=0.25, rough=0.6, pinch=0.3)
    hiss = sfx.lp(sfx.hp(sfx.colored(n, rng, -1.0), 1500, 2), 6000, 2) * sfx.smooth_random(n, rng, 2, 0.5, 1.0)
    burner = sfx.lp(sfx.colored(n, rng, -6.0), 180, 2)
    x = 1.0 * out + 0.35 * small + 0.03 * hiss + 0.05 * burner
    x = sfx.room(x, size=0.4, decay=0.4, mix=0.1, seed=16)[:n]
    x = sfx.hp(x, 60, 2)
    return sfx.make_loop(x, xf)


# ------------------------------------------------------------------ tutorial
def stomp(seed=21):
    """A giant hamburger's foot coming down behind you: a deep, soft, heavy blow,
    the ground shuddering, grit pattering after."""
    rng = rng_of(seed)
    n = n_of(0.9)
    out = np.zeros(n)
    place(out, sfx.thud(110, 0.09, 0.8, rng, tone=0.45, f_tone=52), 0.0, 0.8)
    place(out, sfx.thud(520, 0.035, 0.25, rng, tone=0.2, f_tone=150), 0.0, 0.9)
    place(out, sfx.crackle(n_of(0.05), rng, 900, 700, 5000, env=np.exp(-t_of(n_of(0.05)) / 0.015), ping_q=3),
          0.0, 0.12)
    m = n_of(0.7)
    rumble = sfx.lp(sfx.colored(m, rng, -6.0), 90, 2) * sfx.env_ad(m, 0.02, 0.22)
    place(out, rumble, 0.0, 0.5)
    squish = sfx.svf(sfx.colored(n_of(0.25), rng, -4.0), 380 - 150 * (1 - np.exp(-t_of(n_of(0.25)) / 0.05)), 3, "bp")
    place(out, squish * sfx.env_ad(n_of(0.25), 0.004, 0.06), 0.004, 0.35)
    grit = sfx.crackle(n_of(0.6), rng, 90, 1200, 6000, env=np.exp(-t_of(n_of(0.6)) / 0.18), ping_q=3)
    place(out, grit, 0.04, 0.05)
    out = sfx.room(out, size=0.6, decay=0.6, mix=0.18, seed=17)[:n]
    out = sfx.hp(out, 28, 2)
    return sfx.fade(out, 0.0005, 0.15)


def wood_break(rng, strength=1.0):
    """Wood cracking: a sharp splintering burst over a hollow knock."""
    n = n_of(0.35)
    out = np.zeros(n)
    m = n_of(0.06)
    env = np.exp(-t_of(m) / 0.015)
    place(out, sfx.crackle(m, rng, 2600, 700, 7000, env=env, ping_q=3, amp_spread=1.2), 0.0, 0.18)
    modes = sfx.plate_modes(rng.uniform(180, 260), 14, rng, aspect=4.0)
    place(out, sfx.modal(modes, 0.03 * (200 / modes) ** 0.5, rng.uniform(0.3, 1, 14), 0.3, rng), 0.0, 0.6)
    place(out, sfx.click(2.0, rng, 200, 8000), 0.0, 0.8)
    return strength * out


def plank_clatter(rng, strength=1.0):
    """A loose plank landing and bouncing."""
    n = n_of(0.4)
    out = np.zeros(n)
    t = 0.0
    a = 1.0
    f1 = rng.uniform(220, 380)
    modes = sfx.plate_modes(f1, 10, rng, aspect=5.0)
    for _ in range(int(rng.integers(2, 4))):
        place(out, sfx.modal(modes, 0.025 * (f1 / modes) ** 0.5, rng.uniform(0.3, 1, 10), 0.12, rng) * a, t)
        place(out, sfx.click(1.0, rng, 300, 6000) * a * 0.5, t)
        t += rng.uniform(0.05, 0.12)
        a *= 0.45
    return strength * out


def barricade_smash(seed=22):
    """A wooden barricade of crates and planks smashed in by something huge."""
    rng = rng_of(seed)
    n = n_of(1.5)
    out = np.zeros(n)
    place(out, sfx.thud(160, 0.07, 0.6, rng, tone=0.35, f_tone=60), 0.0, 1.0)
    for i in range(4):
        place(out, wood_break(rng, rng.uniform(0.6, 1.0)), rng.uniform(0.0, 0.07))
    for _ in range(14):
        at = rng.uniform(0.15, 1.15)
        place(out, plank_clatter(rng, rng.uniform(0.2, 0.6) * (1.25 - at)), at)
    debris = sfx.crackle(n_of(1.2), rng, 60, 900, 5000, env=np.exp(-t_of(n_of(1.2)) / 0.4), ping_q=3)
    place(out, debris, 0.05, 0.08)
    out = sfx.room(out, size=0.6, decay=0.55, mix=0.18, seed=18)[:n]
    out = sfx.hp(out, 35, 2)
    return sfx.fade(out, 0.0003, 0.25)


def wedge_slam(seed=23):
    """The giant burger jamming itself into the gap: a huge soft slam, timber
    groaning under it, a crack, bits falling."""
    rng = rng_of(seed)
    n = n_of(1.3)
    out = np.zeros(n)
    place(out, sfx.thud(140, 0.11, 0.9, rng, tone=0.4, f_tone=45), 0.0, 1.0)
    m = n_of(0.4)
    squish = sfx.svf(sfx.colored(m, rng, -4.0), 450 - 230 * (1 - np.exp(-t_of(m) / 0.08)), 2.5, "bp")
    place(out, squish * sfx.env_ad(m, 0.006, 0.12), 0.0, 0.55)
    place(out, wood_break(rng, 0.7), 0.035)
    # the timbers taking the weight: a low groan
    import intro
    place(out, intro.creak(rng, 0.5, 70, 95, 0.35), 0.15)
    for _ in range(6):
        at = rng.uniform(0.25, 1.0)
        place(out, plank_clatter(rng, rng.uniform(0.1, 0.3)), at)
    out = sfx.room(out, size=0.6, decay=0.6, mix=0.2, seed=19)[:n]
    out = sfx.hp(out, 28, 2)
    return sfx.fade(out, 0.0003, 0.2)


def tomato_blast(seed=24):
    """A thrown tomato bursting: a fat wet pop and juice slapping the ground round it."""
    rng = rng_of(seed)
    n = n_of(0.8)
    out = np.zeros(n)
    place(out, sfx.click(2.0, rng, 300, 9000), 0.0, 0.9)
    place(out, sfx.thud(300, 0.05, 0.4, rng, tone=0.3, f_tone=95), 0.0, 1.1)
    m = n_of(0.5)
    tt = t_of(m)
    fc = 550 + 1900 * np.exp(-tt / 0.07)
    place(out, sfx.svf(sfx.colored(m, rng, -2.5), fc, 1.4, "bp") * sfx.env_ad(m, 0.0015, 0.09), 0.0, 1.0)
    place(out, sfx.hp(sfx.colored(m, rng, -1.0), 2500, 2) * sfx.env_ad(m, 0.001, 0.025), 0.0, 0.25)
    slop = sfx.svf(sfx.colored(m, rng, -4.5), 460 - 200 * (1 - np.exp(-tt / 0.07)), 3.0, "bp")
    place(out, slop * sfx.env_ad(m, 0.003, 0.09), 0.002, 0.8)
    for at in np.sort(rng.uniform(0.005, 0.08, 7)):
        place(out, sfx.bubble(np.exp(rng.uniform(np.log(160), np.log(700))), rng.uniform(0.2, 0.5),
                              xi=0.3, damp_scale=2.0, rough=0.5), at)
    for at in np.sort(rng.uniform(0.08, 0.7, 22)):
        w = (1 - (at - 0.08) / 0.62) ** 1.3
        place(out, sauce.splat(int(rng.integers(1, 10 ** 6)), weight=0.5, length=0.12),
              at, rng.uniform(0.08, 0.25) * w + 0.02)
    out = sfx.room(out, size=0.5, decay=0.4, mix=0.14, seed=20)[:n]
    out = sfx.hp(out, 45, 2)
    return sfx.fade(out, 0.0003, 0.08)


def truck_horn(seed=25, length=0.45):
    """A small truck's dual electric horn: two buzzy discs a minor third apart."""
    rng = rng_of(seed)
    n = n_of(length + 0.25)
    tt = t_of(n)
    gate = np.zeros(n)
    for start, dur in [(0.0, 0.17), (0.26, 0.19)]:
        g = np.clip((tt - start) / 0.012, 0, 1) * np.clip((start + dur - tt) / 0.025, 0, 1)
        gate = np.maximum(gate, g)
    out = np.zeros(n)
    for f, a in [(415.0, 1.0), (494.0, 0.85)]:
        wob = 1 + 0.004 * sfx.smooth_random(n, rng, 18, -1, 1)
        sag = 1 - 0.03 * np.exp(-tt / 0.02)  # the disc pulls in as it starts
        ph = np.cumsum(f * wob * sag) / SR
        p = ph % 1
        wave = np.where(p < 0.28, 1.0, -0.39)  # narrow pulse: buzzy, odd and even partials
        wave = wave - np.mean(wave)
        out += a * wave
    out = sfx.lp(out, 5000, 2)
    for f0, q, g in [(1250, 2.0, 6), (2600, 2.5, 8), (3700, 3.0, 4)]:
        out = sfx.biquad(out, "peak", f0, q, g)
    out = sfx.soft_clip(out * gate * 0.5, 1.5)
    out = sfx.room(out, size=0.8, decay=0.7, mix=0.2, seed=21)[:n]
    out = sfx.hp(out, 200, 2)
    return sfx.fade(out, 0.0005, 0.08)


if __name__ == "__main__":
    import os
    os.makedirs(OUT, exist_ok=True)
    made = {
        "lever": (toaster_lever(), -16.7),
        "win_small": (win_small(), -17.6),
        "jackpot": (jackpot(), -14.2),
        "stew_simmer": (stew(), -21.0),
        "tutorial_stomp": (stomp(), -15.0),
        "tutorial_wedge": (wedge_slam(), -15.0),
        "barricade_smash": (barricade_smash(), -14.5),
        "toast_pop": (toast_pop(), -16.0),
        "tomato_blast": (tomato_blast(), -15.0),
        "truck_horn": (truck_horn(), -16.0),
    }
    items = []
    for name, (x, target) in made.items():
        y = sfx.match_loudness(x, target, -1.5)
        sfx.write(OUT + name + ".wav", y)
        seam = f" seam {sfx.loop_seam(y):.2f}" if name == "stew_simmer" else ""
        print(sfx.report(name, y) + seam)
        items.append((name, y))
    sfx.sheet("misc_sheet.png", items)
