"""Dedicated sounds for the events that used to share one 220 Hz beep or one
white-noise burst: weapon reports, monster wind-ups, boss moves, breaches,
rubble, hoses, cheese threads, the tutorial set pieces."""
import numpy as np
import sfx
import voice
import sauce
import intro
import misc
from sfx import SR, n_of, t_of, rng_of, place

OUT = "out/"


# ------------------------------------------------------------------ pieces
def whoosh(rng, length, f_from, f_to, q=1.2, slope=-2.0, peak_at=0.5):
    n = n_of(length)
    tt = t_of(n) / length
    fc = f_from * (f_to / f_from) ** tt
    x = sfx.svf(sfx.colored(n, rng, slope), fc, q, "bp")
    env = np.where(tt < peak_at, (tt / peak_at) ** 1.5, ((1 - tt) / (1 - peak_at)) ** 1.2)
    return x * env


def rock_hit(rng, size=1.0):
    """A stone or chunk of masonry striking: crack plus a few damped stony modes."""
    f1 = rng.uniform(380, 700) / size ** 0.6
    fs = f1 * np.array([1.0, 1.58, 2.31, 3.2, 4.4]) * rng.uniform(0.95, 1.05, 5)
    out = sfx.modal(fs, 0.012 * size ** 0.5 * (f1 / fs) ** 0.5, rng.uniform(0.3, 1, 5), 0.08 * size + 0.04, rng)
    k = sfx.click(rng.uniform(0.5, 1.5) * size ** 0.5, rng, 250, 9000)
    m = np.zeros(max(len(out), len(k)))
    m[:len(out)] += out
    m[:len(k)] += 0.8 * k
    return m


def debris(rng, length, count, size=(0.2, 0.8), decay=0.4):
    """Bits landing over `length` seconds, thinning out."""
    n = n_of(length + 0.2)
    out = np.zeros(n)
    for _ in range(count):
        at = rng.exponential(decay)
        if at > length:
            continue
        s = rng.uniform(*size)
        place(out, rock_hit(rng, s) * s * rng.uniform(0.3, 1.0) * np.exp(-at / (length + 0.01)), at)
    return out


def sheet_hit(rng, f1=110.0, strength=1.0, damp=1.0, count=24, buzz=0.3):
    """A thin steel sheet (shutter, van side, container door) struck."""
    modes = sfx.plate_modes(f1, count, rng, aspect=rng.uniform(1.2, 2.2))
    taus = 0.12 / damp * (f1 / modes) ** 0.4
    amps = rng.uniform(0.3, 1.0, count) * (f1 / modes) ** 0.25
    ring = sfx.modal(modes, taus, amps, 0.6 / damp + 0.1, rng)
    n = len(ring)
    out = ring / (np.std(ring) + 1e-9) * 0.25
    place(out, sfx.click(1.2, rng, 300, 9000), 0.0, 0.9)
    place(out, sfx.thud(f1 * 3, 0.015, 0.1, rng, tone=0.2, f_tone=f1), 0.0, 0.6)
    if buzz > 0:  # a loose edge chattering against its frame
        m = n_of(0.12)
        b = sfx.crackle(m, rng, 700, 900, 5000, env=np.exp(-t_of(m) / 0.04), ping_q=4)
        place(out, b, 0.003, buzz * 0.4)
    return strength * out


def cloth(rng, length, density=900, level=1.0):
    n = n_of(length)
    tt = t_of(n)
    env = np.sin(np.pi * np.clip(tt / length, 0, 1)) ** 0.8 * sfx.smooth_random(n, rng, 18, 0.3, 1.0)
    fibres = sfx.crackle(n, rng, density, 1500, 9000, env=env, ping_q=2, amp_spread=2.5)
    brush = sfx.bp(sfx.colored(n, rng, -1.0), 800, 7000) * env
    return level * (0.5 * fibres / (np.std(fibres) + 1e-9) + 0.6 * brush / (np.std(brush) + 1e-9))


def snort(rng, length=0.35, big=1.0):
    """A big animal blowing out through the nose."""
    n = n_of(length)
    tt = t_of(n)
    src = sfx.colored(n, rng, -2.0)
    flutter = 1 + 0.6 * np.sin(2 * np.pi * rng.uniform(28, 40) / big * tt) * np.exp(-tt / 0.12)
    ft = voice.frame_times(n)
    F = np.tile(np.array([300, 1100, 2400, 3400]) / big ** 0.5, (len(ft), 1))
    B = np.tile([180, 300, 400, 600], (len(ft), 1)).astype(float)
    y = voice.shape(src * flutter, F, B)
    env = np.minimum(1, tt / 0.015) * np.exp(-np.clip(tt - 0.015, 0, None) / (length * 0.35))
    return y / (np.std(y) + 1e-9) * env


def scrape(rng, length, f_lo=600, f_hi=5000, grit=1.0):
    """Something heavy dragged across cobbles."""
    n = n_of(length)
    tt = t_of(n)
    env = np.sin(np.pi * tt / length) ** 0.6 * sfx.smooth_random(n, rng, 30, 0.2, 1.0)
    noise = sfx.bp(sfx.colored(n, rng, -1.5), f_lo, f_hi) * env
    bits = sfx.crackle(n, rng, 500 * grit, 900, 6000, env=env, ping_q=3)
    return noise / (np.std(noise) + 1e-9) * 0.6 + bits / (np.std(bits) + 1e-9) * 0.4


def big_growl(seed, length, low=40.0, high=62.0, rasp=0.6, wet=0.5):
    """A larger, longer relative of the intro growl (the boss)."""
    rng = rng_of(seed)
    n = n_of(length)
    tt = t_of(n)
    contour = np.interp(tt, [0, 0.15 * length, 0.4 * length, 0.8 * length, length],
                        [low, high * 0.9, high, high * 0.85, low * 0.9])
    src = voice.glottal(n, contour, rng, oq=0.8, jitter=0.06, shimmer=0.45, breath=0.4)
    src = src + 0.7 * voice.glottal(n, contour * 0.5, rng, oq=0.7, jitter=0.08, shimmer=0.5, breath=0.1)
    ft = voice.frame_times(n)
    F = voice.track(ft, [(0.0, (330, 600, 1350, 2100)), (0.4 * length, (470, 820, 1600, 2400)),
                         (length, (320, 580, 1300, 2050))])
    B = np.tile([150, 190, 250, 320], (len(ft), 1)).astype(float)
    y = voice.shape(src, F, B)
    y /= np.std(y) + 1e-9
    phase = np.cumsum(contour) / SR
    pulsed = (np.cos(2 * np.pi * phase) * 0.5 + 0.5) ** 3
    r = sfx.bp(rng.standard_normal(n), 700, 2800, 2) * pulsed
    y = y + rasp * r / (np.std(r) + 1e-9)
    g = sfx.bubbles_field(n, rng, 45, 80, 380, damp_scale=2.4, xi=0.3, rough=0.7, pinch=0.4)
    y = y + wet * g / (np.std(g) + 1e-9)
    env = np.minimum(1, tt / (0.12 * length)) ** 1.4 * np.clip((length - tt) / (0.3 * length), 0, 1) ** 1.3
    env *= sfx.smooth_random(n, rng, 9, 0.7, 1.0)
    y = sfx.soft_clip(y * env * 0.5, 2.5)
    return y


# ------------------------------------------------------------------ bottle parts
def sauce_jet(seed, length, pitch, bass, pockets):
    """A pressurised squeeze, a sustained wet stream and a gulp as the lip closes."""
    rng = rng_of(seed)
    n = n_of(length)
    u = t_of(n) / length
    # Use the same moving liquid resonances as the continuous spray.
    liquid = sauce.wet_texture(n, rng, np.array([420, 900, 1600]) * pitch,
                               [145, 330, 570], 3.4, [28, 37, 49], 0.70)
    pressure = sfx.env_ad(n, 0.006, length * 0.20, hold=length * 0.38)
    flow = sfx.smooth_random(n, rng, 47, 0.45, 1.0)
    out = liquid / np.std(liquid) * pressure * flow * 0.19
    # Air rushing through the valve falls in pitch, then rises as it pinches shut.
    lip = (680 + 2200 * np.exp(-u * 6) + 2000 * u ** 3) * pitch
    jet = sfx.svf(sfx.colored(n, rng, -1.5), lip, 3.2)
    out += jet / np.std(jet) * pressure * 0.19
    mist = sfx.bp(sfx.colored(n, rng, -1), 1450 * pitch, 5600)
    out += mist / np.std(mist) * sfx.env_ad(n, 0.004, length * 0.32, hold=0.008) * 0.13
    # Put the weight under the first glob, a few milliseconds into the squeeze.
    decay = min(0.058, length * 0.16)
    weight = sfx.thump(bass * 2.4, bass, decay, length, glide_tau=decay * 0.4)
    place(out, weight, 0.004, 0.87)
    with sfx.own_bubbles(seed):
        for at, hz, gain in pockets:
            glob = sfx.bubble(hz, gain, xi=0.47, damp_scale=0.97, rough=0.50, pinch=0.06)
            place(out, glob, at)
            place(out, sfx.bubble(hz * 1.7, gain * 0.43, xi=0.35, rough=0.4, pinch=0.1), at + 0.006)
        beads = sfx.bubbles_field(n, rng, 225, 490 * pitch, 2350 * pitch, xi=0.35,
                                  damp_scale=1.1, rough=0.26, pinch=0.07)
        out += beads * pressure * 0.42
        place(out, sfx.bubble(370 * pitch, 0.56, xi=0.44, rough=0.24, pinch=0.06), length * 0.72)
        place(out, sfx.bubble(660 * pitch, 0.25, xi=0.38, pinch=0.08), length * 0.83)
    return sfx.fade(out, 0.002, length * 0.16)


def burst(seed=81):
    """A single short squirt for each 100 ms valve cycle."""
    out = sauce_jet(seed, 0.096, 1.24, 138, [
        (0.004, 335, 1.0), (0.016, 485, 0.70), (0.036, 268, 0.61)
    ])
    return sfx.fade(sfx.hp(out, 76), 0.001, 0.006)


def sniper(seed=82):
    """A heavy plug of sauce forced through a narrow nozzle in one pulse."""
    rng = rng_of(seed + 1)
    out = np.zeros(n_of(0.34))
    squeeze = sauce_jet(seed, 0.198, 0.98, 82, [
        (0.004, 264, 1.13), (0.012, 188, 1.05), (0.027, 458, 0.71), (0.056, 330, 0.54)
    ])
    place(out, squeeze, 0.0)
    # A short pressure drop with harmonics that carry through smaller speakers.
    body = sfx.thump(230, 83, 0.055, 0.31, glide_tau=0.017)
    place(out, np.tanh(1.65 * body), 0.004, 0.95)
    place(out, sfx.thud(285, 0.043, 0.26, rng_of(seed + 2), tone=0.12), 0.006, 0.72)
    with sfx.own_bubbles(seed + 3):
        place(out, sfx.bubble(148, 0.87, xi=0.37, damp_scale=0.91, rough=0.62, pinch=0.05), 0.034)
    # One continuous pitch sweep from the narrow opening to the trailing spray.
    t = t_of(len(out))
    bore = 670 + 2950 * np.exp(-t / 0.080)
    hiss = sfx.svf(sfx.colored(len(t), rng, -1.8), bore, 5.0)
    out += hiss / np.std(hiss) * sfx.env_ad(len(t), 0.014, 0.067, hold=0.029) * 0.235
    with sfx.own_bubbles(seed + 1):
        droplets = sfx.bubbles_field(len(t), rng, 170, 740, 2700, xi=0.32, rough=0.30, pinch=0.04)
        out += droplets * sfx.env_ad(len(t), 0.052, 0.066) * 0.45
        place(out, sfx.bubble(368, 0.39, xi=0.47, damp_scale=1.13, rough=0.3, pinch=0.07), 0.168)
        place(out, sfx.bubble(702, 0.16, xi=0.36, pinch=0.04), 0.181)
    return sfx.fade(sfx.hp(out, 43), 0.001, 0.05)


def cannon(seed=51):
    """The cannon part: two heavy globs of sauce leave in one squeeze."""
    rng = rng_of(seed)
    n = n_of(0.49)
    out = np.zeros(n)
    place(out, sfx.click(2.5, rng, 150, 8000), 0.0, 0.03)
    place(out, sfx.thud(240, 0.07, 0.6, rng, tone=0.45, f_tone=62), 0.0, 1.2)
    m = n_of(0.5)
    tt = t_of(m)
    air = sfx.lp(sfx.colored(m, rng, -2.0), 1800, 2) * sfx.env_ad(m, 0.002, 0.07)
    place(out, air, 0.002, 0.6)
    barrel = sfx.modal([310, 760, 1290, 1940], [0.05, 0.035, 0.025, 0.018], [1, 0.6, 0.4, 0.25], 0.25, rng)
    place(out, barrel, 0.0, 0.18)
    slop = sfx.svf(sfx.colored(m, rng, -4.0), 520 - 260 * (1 - np.exp(-tt / 0.05)), 3.0, "bp")
    place(out, slop * sfx.env_ad(m, 0.004, 0.09), 0.006, 0.7)
    for at in np.sort(rng.uniform(0.01, 0.12, 5)):
        place(out, sfx.bubble(np.exp(rng.uniform(np.log(140), np.log(480))), rng.uniform(0.3, 0.6),
                              xi=0.3, damp_scale=2.2, rough=0.5), at)
    # Keep the original five shared bubble draws for the rest of the sound bank.
    out *= 0.14
    place(out, sauce_jet(seed, 0.445, 0.70, 64, [
        (0.005, 218, 1.23), (0.021, 315, 0.79), (0.046, 174, 0.84),
        (0.083, 270, 0.94), (0.104, 402, 0.70), (0.151, 167, 0.75),
        (0.193, 480, 0.44), (0.237, 245, 0.65)
    ]), 0.0)
    place(out, sfx.thump(126, 60, 0.051, 0.32), 0.079, 0.53)
    return sfx.fade(sfx.hp(out, 35), 0.003, 0.06)


def mortar(seed=52):
    """A round hollow gulp followed by a rising spray."""
    out = sauce_jet(seed, 0.345, 0.94, 95, [
        (0.005, 245, 1.13), (0.028, 375, 0.86), (0.054, 228, 0.73),
        (0.078, 405, 0.63), (0.123, 540, 0.58), (0.164, 315, 0.45)
    ])
    rng = rng_of(seed + 1)
    tube = sfx.modal([164, 492, 820], [0.048, 0.028, 0.016], [1, 0.36, 0.18], 0.25, rng)
    place(out, tube, 0.009, 0.41)
    trail = whoosh(rng, 0.285, 490, 2710, q=4.3, peak_at=0.34)
    place(out, trail / np.std(trail), 0.04, 0.15)
    return sfx.fade(sfx.hp(out, 49), 0.001, 0.034)


# ------------------------------------------------------------------ street monsters
def overripe_fuse(seed=53, fuse=0.65):
    """An overripe tomato swelling until it goes: skin creaking tighter, juice
    fizzing out of splits, then the burst right on the fuse."""
    rng = rng_of(seed)
    n = n_of(fuse + 0.8)
    out = np.zeros(n)
    m = n_of(fuse)
    tt = t_of(m)
    grow = (tt / fuse) ** 1.5
    creak = intro.creak(rng, fuse, 120, 380, 1.0)
    place(out, creak * (0.3 + 0.7 * grow), 0.0, 0.28)
    fizz = sfx.bp(sfx.colored(m, rng, -1.0), 2000, 8000) * grow * sfx.smooth_random(m, rng, 25, 0.3, 1.0)
    place(out, fizz / (np.std(fizz) + 1e-9), 0.0, 0.08)
    env = 0.2 + 0.8 * grow
    bub = sfx.bubbles_field(m, rng, 40, 180, 900, damp_scale=1.8, xi=0.25, rough=0.5, env=env)
    place(out, bub / (np.std(bub) + 1e-9), 0.0, 0.18)
    burst = misc.tomato_blast(seed + 1)
    place(out, burst, fuse, 1.0)
    out = sfx.hp(out, 45, 2)
    return sfx.fade(out, 0.002, 0.08)


def spawn_pop(seed=54):
    """A tomato monster squeezing up out of a pile: a wet schlup and a plop."""
    rng = rng_of(seed)
    n = n_of(0.28)
    out = np.zeros(n)
    m = n_of(0.12)
    tt = t_of(m)
    suck = sfx.svf(sfx.colored(m, rng, -3.0), 300 + 900 * (tt / 0.12) ** 1.5, 4.0, "bp")
    place(out, suck * np.sin(np.pi * tt / 0.12) ** 1.5, 0.0, 0.7)
    place(out, sfx.bubble(260, 0.8, xi=0.5, damp_scale=1.6, rough=0.4, pinch=0.6), 0.1)
    place(out, sauce.splat(int(rng.integers(1, 10 ** 6)), weight=0.6, length=0.14), 0.11, 0.5)
    out = sfx.hp(out, 60, 2)
    return sfx.fade(out, 0.002, 0.04)


def poplote_pull(seed=526):
    """Packed earth gives way, the root pops free, then dirt patters down."""
    rng = rng_of(seed)
    out = np.zeros(n_of(0.64))
    # The bottom of the cob clears the ground about halfway through the 0.32 s rise.
    release = 0.148
    n = n_of(release)
    u = t_of(n) / release
    grit = sfx.crackle(n, rng, 790, 410, 5100, ping_q=3.0)
    tear = sfx.bp(sfx.colored(n, rng, -3), 130, 2400)
    place(out, (0.164 * grit + 0.67 * tear) * (0.24 + 0.76 * u), 0.)
    place(out, whoosh(rng, release, 155, 920, 3.9, -2.4, .84), 0., 1.6)
    for at in (.018, .048, .084, .109, .124):
        place(out, sfx.thud(520, .009, .048, rng, .18), at, rng.uniform(.22, .45))
        place(out, sfx.click(1.7, rng, 600, 4900), at, .45)

    # A rounded, upward-bending cork pop with a short hollow low resonance.
    t = t_of(n_of(.145))
    freq = 162 + 301 * (1 - np.exp(-t / .014)) ** 1.65
    phase = 2 * np.pi * np.cumsum(freq) / SR
    pop = np.sin(phase) + .33 * np.sin(phase * 1.96) * np.exp(-t / .024)
    place(out, pop * sfx.env_ad(len(t), .0015, .026), release, 2.08)
    place(out, sfx.thump(202, 87, .038, .18, .014), release, 1.46)
    place(out, sfx.click(2., rng, 420, 6700), release, .92)
    place(out, sfx.modal([390, 735, 1340], [.018, .011, .005], [.6, .29, .18], .12, rng), release)

    # A soft landing under the loose earth, well before the first popcorn fires.
    place(out, whoosh(rng, .21, 1900, 420, .85, -1.5, .2), release, .41)
    place(out, sfx.thud(195, .029, .19, rng, .3), .316, .54)
    for at in sorted(rng.uniform(.23, .54, 23)):
        gain = rng.uniform(.09, .4) * (1. - at / .61)
        place(out, sfx.thud(rng.uniform(400, 1150), .008, .05, rng, .08), at, gain)
        place(out, sfx.click(2.5, rng, 750, 5400), at, gain)
    x = sfx.room(sfx.hp(out, 55), size=.24, decay=.16, mix=.075, seed=seed)[:len(out)]
    return sfx.fade(x, .002, .05)


def popcorn(hits, seed):
    """Hot kernels snapping open, followed by steam and light flakes."""
    rng = rng_of(seed)
    t = t_of(n_of(.095))
    out = np.zeros(n_of(hits[-1][0] + .11))
    # Soft, papery hiss between nearby bursts.
    paper = sfx.bp(sfx.colored(len(out), rng, -2), 2700, 11000)
    out += paper * sfx.env_ad(len(out), .005, .026, hold=hits[-1][0]) * .04
    for at, size, strength in hits:
        # Sudden asymmetric pressure pulse through the split hull.
        w = t / (.00086 * size)
        snap = (1. - 2. * w ** 2) * np.exp(-w ** 2)
        hit = sfx.hp(snap, 95) * .9
        air = (t / (.0029 * size)) ** 2
        hit += .86 * (1. - 2. * air) * np.exp(-air)
        # Ragged midrange and brief, overlapping reflections from the expanding flake.
        puff = sfx.bp(rng.standard_normal(len(t)), 215, 1520 / size)
        hit += puff / np.std(puff) * sfx.env_ad(len(t), .0003, .0036 * size) * .37
        body = sfx.thud(430 / size, .0054, .064, rng, .0)
        place(hit, body, .0006, .54)
        # A second burst of air escapes as the flake unfolds.
        place(hit, sfx.thud(870 / size, .004, .04, rng, .0), rng.uniform(.006, .016), .22)
        steam = sfx.bp(sfx.colored(len(t), rng, -1), 1300, 10600)
        hit += steam * sfx.env_ad(len(t), .00012, .008 * size) * .177
        for delay in (0., rng.uniform(.0004, .0014), rng.uniform(.002, .004)):
            place(hit, sfx.click(.64, rng, 1100, 10500), delay, .40)
        for delay in rng.uniform(.004, .043, 10):
            place(hit, sfx.click(rng.uniform(.4, 1.8), rng, 2100, 9900), delay, .29 * np.exp(-delay / .028))
        # Clusters of tiny, inharmonic resonances in the opening hull.
        hull = sfx.modal([1260, 2180, 2520, 3060], [.005, .002, .003, .0025],
                         [.26, .12, .20, .14], .034, rng, .11)
        place(hit, hull, .0003)
        place(hit, hull, rng.uniform(.003, .009), .46)
        hit = np.tanh(hit * .85)
        place(out, hit, at, strength)
        place(out, hit, at + rng.uniform(.012, .023), strength * .07)
    tail = sfx.room(sfx.hp(out, 78), size=.4, decay=.13, mix=.13, seed=seed)
    return sfx.fade(tail[:len(out)], .0002, .016)


def corn_rustle(seed=143):
    rng = rng_of(seed)
    out = np.zeros(n_of(.107))
    for at in [0., .018, .025, .059]:
        place(out, sfx.thud(2450, .003, .032, rng, .0), at, .42 * np.exp(-at / .051))
        place(out, sfx.click(2., rng, 3100, 9800), at, .46 * np.exp(-at / .051))
    return sfx.fade(sfx.hp(out, 980), .0003, .006)


# (seconds, size, strength) within each four-frame throw.
POPCORN_TAKES = [
    [(.003, 1.05, 1.), (.026, .71, .28), (.081, .93, .83), (.108, 1.2, .29)],
    [(.006, .82, .4), (.051, 1.16, 1.), (.074, .77, .25), (.118, .87, .68)],
    [(.002, .85, .28), (.023, 1.18, .89), (.07, 1., .45), (.116, 1.09, 1.)],
    [(.004, 1., .87), (.042, .78, .26), (.059, 1.03, 1.), (.112, .76, .29)],
]


def shove(seed=55):
    """Shoving a few tomato bodies out of the way: soft wet shoulder-blows."""
    rng = rng_of(seed)
    n = n_of(0.45)
    out = np.zeros(n)
    for i, at in enumerate([0.0, 0.06, 0.13]):
        place(out, sfx.thud(320, 0.025, 0.15, rng, tone=0.25, f_tone=110), at, 1.0 - 0.2 * i)
        m = n_of(0.1)
        tt = t_of(m)
        sq = sfx.svf(sfx.colored(m, rng, -3.5), 650 - 250 * (1 - np.exp(-tt / 0.02)), 3.5, "bp")
        place(out, sq * sfx.env_ad(m, 0.002, 0.025), at + 0.002, 0.6 - 0.1 * i)
    place(out, scrape(rng, 0.22, 700, 4500, 0.6), 0.02, 0.2)
    place(out, cloth(rng, 0.2, 700, 0.25), 0.0)
    out = sfx.hp(out, 60, 2)
    return sfx.fade(out, 0.002, 0.05)


def revive_grab(seed=56):
    """Grabbing a downed teammate under the arms: clothes bunching, a body shifted."""
    rng = rng_of(seed)
    n = n_of(0.45)
    out = np.zeros(n)
    # heavy jacket cloth: duller than a shirt brush, most of it under 4 kHz
    place(out, sfx.lp(cloth(rng, 0.32, 1100, 1.0), 3800), 0.0)
    place(out, sfx.thud(260, 0.03, 0.2, rng, tone=0.2, f_tone=95), 0.08, 0.9)
    place(out, sfx.thud(420, 0.02, 0.12, rng, tone=0.1, f_tone=140), 0.22, 0.45)
    place(out, scrape(rng, 0.18, 400, 2500, 0.3), 0.14, 0.18)
    out = sfx.hp(out, 70, 2)
    return sfx.fade(out, 0.003, 0.06)


def brute_windup(seed=57):
    """A tomato brute getting ready to charge: snort, hooves of feet scraping, a low rumble."""
    rng = rng_of(seed)
    n = n_of(0.75)
    out = np.zeros(n)
    place(out, snort(rng, 0.3, 1.4), 0.0, 0.9)
    place(out, scrape(rng, 0.2, 500, 4500), 0.18, 0.45)
    place(out, scrape(rng, 0.18, 500, 4500), 0.42, 0.4)
    place(out, big_growl(seed + 1, 0.6, 48, 64, rasp=0.5) * 0.6, 0.12)
    out = sfx.room(out, size=0.5, decay=0.4, mix=0.12, seed=34)[:n]
    out = sfx.hp(out, 40, 2)
    return sfx.fade(out, 0.002, 0.08)


def bowler_windup(seed=58):
    """A tomato curling up and spinning on the spot before it rolls."""
    rng = rng_of(seed)
    n = n_of(0.85)
    out = np.zeros(n)
    m = n_of(0.15)
    tt = t_of(m)
    squash = sfx.svf(sfx.colored(m, rng, -3.5), 500 - 200 * (tt / 0.15), 3.0, "bp") * np.sin(np.pi * tt / 0.15)
    place(out, squash, 0.0, 0.6)
    m = n_of(0.7)
    tt = t_of(m)
    rate = 6 + 22 * (tt / 0.7) ** 1.3
    ph = np.cumsum(rate) / SR
    knocks = (0.5 + 0.5 * np.cos(2 * np.pi * ph)) ** 6
    roll = sfx.bp(sfx.colored(m, rng, -2.5), 150, 1800) * (0.35 + 0.65 * knocks)
    grit = sfx.crackle(m, rng, 300, 900, 5000, env=(tt / 0.7), ping_q=3)
    env = (tt / 0.7) ** 0.8
    place(out, (roll / (np.std(roll) + 1e-9) + 0.4 * grit / (np.std(grit) + 1e-9)) * env, 0.12, 0.6)
    out = sfx.hp(out, 60, 2)
    return sfx.fade(out, 0.002, 0.06)


def creature_windup(seed=59):
    """Fair creatures winding up (their pitch is set per kind in the game): a
    quick drawn breath and a rising snarl."""
    rng = rng_of(seed)
    n = n_of(0.65)
    out = np.zeros(n)
    place(out, intro.breath_event(rng, "in", 0.22, 0.0) * 0.5, 0.0)
    rng2 = rng_of(seed + 7)
    m = n_of(0.45)
    tt = t_of(m)
    contour = np.interp(tt, [0, 0.3, 0.45], [110, 150, 135])
    src = voice.glottal(m, contour, rng2, oq=0.75, jitter=0.05, shimmer=0.35, breath=0.35)
    ft = voice.frame_times(m)
    F = np.tile([600, 1300, 2500, 3500], (len(ft), 1)).astype(float)
    B = np.tile([160, 200, 260, 350], (len(ft), 1)).astype(float)
    y = voice.shape(src, F, B)
    y = y / (np.std(y) + 1e-9) * np.minimum(1, tt / 0.08) * np.clip((0.45 - tt) / 0.12, 0, 1)
    place(out, sfx.soft_clip(y * 0.6, 2.0), 0.16, 0.9)
    out = sfx.hp(out, 70, 2)
    return sfx.fade(out, 0.002, 0.05)


# ------------------------------------------------------------------ hoses
def hose_open(seed=60):
    """A plaza fire hose opened: the valve wheel's clank, water slamming into
    the hose, the hose stiffening, and the jet coming out."""
    rng = rng_of(seed)
    n = n_of(1.5)
    out = np.zeros(n)
    place(out, sfx.modal(1450 * sfx.BEAM_RATIOS[:4], [0.05, 0.03, 0.02, 0.012], [1, 0.6, 0.4, 0.2], 0.25, rng),
          0.0, 0.35)
    place(out, sfx.click(1.0, rng, 400, 9000), 0.0, 0.5)
    place(out, intro.creak(rng, 0.18, 300, 420, 0.25), 0.02)
    m = n_of(1.2)
    tt = t_of(m)
    rush = sfx.svf(sfx.colored(m, rng, -3.0), 250 + 1800 * (1 - np.exp(-tt / 0.18)), 1.2, "bp")
    env = np.minimum(1, tt / 0.12) * np.exp(-np.clip(tt - 0.25, 0, None) / 0.45)
    place(out, rush * env, 0.12, 0.8)
    place(out, sfx.thud(220, 0.05, 0.3, rng, tone=0.3, f_tone=70), 0.2, 0.7)
    place(out, intro.creak(rng, 0.25, 90, 130, 0.2), 0.22)
    jet = intro.hose(seconds=1.0, seed=seed)
    jn = len(jet)
    jenv = np.minimum(1, t_of(jn) / 0.2) * np.exp(-np.clip(t_of(jn) - 0.35, 0, None) / 0.35)
    place(out, jet * jenv * 1.2, 0.3)
    out = sfx.room(out, size=0.6, decay=0.6, mix=0.15, seed=35)[:n]
    out = sfx.hp(out, 40, 2)
    return sfx.fade(out, 0.002, 0.2)


def hose_close(seed=61):
    """Valve shut: the wheel clanks, the water hammers to a stop, a few drips."""
    rng = rng_of(seed)
    n = n_of(0.75)
    out = np.zeros(n)
    place(out, sfx.modal(1380 * sfx.BEAM_RATIOS[:4], [0.05, 0.03, 0.02, 0.012], [1, 0.6, 0.4, 0.2], 0.25, rng),
          0.0, 0.35)
    place(out, sfx.click(1.0, rng, 400, 9000), 0.0, 0.5)
    jet = intro.hose(seconds=0.6, seed=seed)
    jn = len(jet)
    place(out, jet * np.exp(-t_of(jn) / 0.05), 0.0, 0.7)
    place(out, sfx.thud(180, 0.04, 0.3, rng, tone=0.35, f_tone=65), 0.05, 0.9)
    place(out, sfx.modal([160, 390, 720], [0.08, 0.05, 0.03], [1, 0.5, 0.3], 0.3, rng), 0.05, 0.25)
    for at in [0.28, 0.43, 0.61]:
        place(out, sfx.bubble(rng.uniform(900, 1500), 0.12, xi=0.1, damp_scale=1.4), at)
        place(out, sfx.click(0.6, rng, 1200, 8000) * 0.05, at)
    out = sfx.room(out, size=0.6, decay=0.5, mix=0.14, seed=36)[:n]
    out = sfx.hp(out, 40, 2)
    return sfx.fade(out, 0.002, 0.08)


def hose_jet_loop(seconds=3.0, seed=62):
    """A plaza fire hose running, heard at the nozzle in your hands: the jet
    tearing out of the tip, water rushing through the nozzle bore, the stream
    breaking up into droplets, the hose shuddering with the pump pressure.
    Seamless loop: every part is noise or a field of events, so the crossfade
    at the seam has nothing periodic to beat against."""
    rng = rng_of(seed)
    xf = 0.5
    n = n_of(seconds + xf)
    dur = n / SR
    # the pressure wanders a little, and the hands holding the nozzle shake
    pressure = sfx.smooth_random(n, rng, 1.1, 0.86, 1.0) * sfx.smooth_random(n, rng, 6.0, 0.94, 1.0)
    # 1) the jet: water shearing through air, a broad hump around 2 kHz
    jet = sfx.bp(sfx.colored(n, rng, -1.0), 600, 9000, 2)
    jet = sfx.lp(sfx.biquad(jet, "peak", 2100, 0.7, 4.0), 7000, 2)
    jet = jet * sfx.smooth_random(n, rng, 14, 0.8, 1.0)
    # 2) the stream breaking up: a dense fizz of tiny droplets leaving the jet
    drops = sfx.crackle(n, rng, 2200, 2200, 8500, ping_q=3, amp_spread=2.0)
    fizz = sfx.bubbles_field(n, rng, 700, 1400, 5000, damp_scale=1.6, xi=0.12, pinch=0.1)
    # 3) water rushing through the nozzle bore: wandering wet cavities lower down
    bore = sauce.wet_texture(n, rng, [360, 780, 1450], [110, 240, 420], 2.0, [5, 7, 10], 0.45, slope=-2.0)
    # 4) the hose shuddering: a low body rumble (not sub-bass), pulsing a little
    #    with the pump
    rumble = sfx.hp(sfx.lp(sfx.colored(n, rng, -6.0), 240, 2), 55, 2)
    rumble = rumble * (1 + 0.3 * sfx.smooth_random(n, rng, 24, -1, 1))
    parts = [(jet, 0.55), (drops, 0.22), (fizz, 0.28), (bore, 0.5), (rumble, 0.28)]
    x = sum(w * p / (np.std(p) + 1e-9) for p, w in parts) * pressure
    x = sfx.hp(x, 45, 2)
    return sfx.make_loop(x, xf)


def hose_splash_loop(seconds=3.0, seed=63):
    """Where the hose water comes down: a heavy stream drumming on paving and
    bodies, slugs of water slapping, spray flying off, the run-off bubbling
    away. Seamless loop, like the jet."""
    rng = rng_of(seed)
    xf = 0.5
    n = n_of(seconds + xf)
    dur = n / SR
    surge = sfx.smooth_random(n, rng, 2.2, 0.78, 1.0)
    # 1) the stream hammering down: a dense low-mid roar of water on water
    pound = sauce.wet_texture(n, rng, [170, 400, 880], [60, 140, 300], 1.5, [6, 9, 13], 0.5, slope=-3.0)
    # 2) splatter: droplets and little splashes landing all around the spot
    spl = np.zeros(n)
    for _ in range(rng.poisson(650 * dur)):
        at = rng.uniform(0, dur)
        a = min(rng.pareto(2.5) + 0.25, 3.0)
        place(spl, sfx.click(rng.uniform(0.2, 0.6), rng, 900, 9000) * a * 0.24, at)
        place(spl, sfx.bubble(np.exp(rng.uniform(np.log(700), np.log(4500))), a * 0.25,
                              xi=0.1, damp_scale=1.4, pinch=0.1), at + 0.0004)
    # 3) slugs of water slapping down every so often
    slaps = np.zeros(n)
    at = rng.exponential(0.09)
    while at < dur:
        g = rng.uniform(0.3, 1.0)
        place(slaps, sfx.thud(rng.uniform(320, 750), 0.012, 0.07, rng, tone=0.1), at, g)
        place(slaps, sfx.click(rng.uniform(1.0, 2.5), rng, 300, 4000), at, 0.35 * g)
        at += rng.exponential(0.09)
    # 4) fine spray hissing off the impact
    mist = sfx.bp(sfx.colored(n, rng, -2.0), 1500, 8000, 2) * sfx.smooth_random(n, rng, 9, 0.6, 1.0)
    # 5) the run-off: bigger, slower bubbles in the water spreading out
    puddle = sfx.bubbles_field(n, rng, 90, 240, 1300, damp_scale=1.2, xi=0.1)
    parts = [(pound, 0.45), (spl, 0.6), (slaps, 0.35), (mist, 0.4), (puddle, 0.25)]
    x = sum(w * p / (np.std(p) + 1e-9) for p, w in parts) * surge
    x = sfx.room(x, size=0.5, decay=0.6, mix=0.15, seed=64, damp=5000)[:n]
    x = sfx.hp(x, 60, 2)
    return sfx.make_loop(x, xf)


def chili_sizzle(seed=731):
    """One hot puddle, from impact through its three-second lifetime."""
    rng = rng_of(seed)
    n = n_of(3.0)
    t = t_of(n)
    # A wet 'ch' opens quickly into escaping steam, then cools and darkens.
    heat = 1.0 + 1.15 * np.exp(-t / 0.19) - 0.2 * t
    flutter = sfx.smooth_random(n, rng, 7, 0.74, 1.0) * sfx.smooth_random(n, rng, 56, 0.7, 1.0)
    center = 4200 - 2450 * np.exp(-t / 0.023) - 430 * t
    hiss = sfx.svf(sfx.colored(n, rng, -1.5), center * sfx.smooth_random(n, rng, 4, 0.9, 1.1), 0.88)
    out = hiss / np.std(hiss) * heat * flutter * 0.15
    place(out, sfx.thud(350, 0.033, 0.22, rng, tone=0.15), 0.0, 0.24)

    # Fat spits in tiny, uneven clusters above the hiss. A much larger bubble
    # breaking through the sauce sends up a second little spray of steam.
    ticks = sfx.crackle(n, rng, 420, 1800, 8700, ping_q=3.4, amp_spread=2.0)
    out += sfx.soft_clip(ticks * 0.24) * heat * sfx.smooth_random(n, rng, 17, 0.12, 0.55)
    with sfx.own_bubbles(seed + 1):
        out += sfx.bubbles_field(n, rng, 145, 390, 2200, xi=0.28, damp_scale=1.7,
                                 rough=0.38, pinch=0.11) * 0.2
        at = 0.012
        while at < 2.83:
            gain = rng.uniform(0.25, 0.58)
            pop = sfx.bubble(rng.uniform(145, 390), xi=0.48, damp_scale=1.65, rough=0.58, pinch=0.21)
            place(out, pop, at, gain)
            spray = sfx.bp(sfx.white(n_of(0.115), rng), 1800, 9500)
            spray *= sfx.env_ad(len(spray), 0.0006, rng.uniform(0.007, 0.021))
            place(out, spray, at + 0.006, gain * 0.62)
            at += rng.uniform(0.07, 0.26)
    out = sfx.room(sfx.bp(out, 85, 9900), size=0.23, decay=0.16, mix=0.09, seed=seed + 2)[:n]
    return sfx.fade(out, 0.002, 0.32)


# ------------------------------------------------------------------ cheese
def stretch_squeak(rng, length, f_from, f_to, level=1.0):
    n = n_of(length)
    tt = t_of(n)
    f = f_from * (f_to / f_from) ** (tt / length)
    p = sfx.pulse_train(n, f * (1 + 0.04 * sfx.smooth_random(n, rng, 12, -1, 1)), rng, jitter=0.03,
                        shimmer=0.25, width=0.4)
    p = sfx.biquad(sfx.biquad(p, "peak", 1400, 3, 8), "peak", 2900, 4, 6)
    p = sfx.bp(p, 250, 6000)
    env = np.sin(np.pi * tt / length) ** 0.8
    return level * p / (np.std(p) + 1e-9) * env


def tacky(rng, length, rate=1400, level=1.0):
    """Sticky stuff peeling: a dense crackle of tiny wet detachments."""
    n = n_of(length)
    tt = t_of(n)
    env = np.sin(np.pi * tt / length) ** 0.7
    c = sfx.crackle(n, rng, rate, 600, 4500, env=env, ping_q=2.5, amp_spread=2.0)
    return level * c / (np.std(c) + 1e-9)


def cheese_cast(seed=62):
    """A mozzarella thread being stretched taut across the road."""
    rng = rng_of(seed)
    n = n_of(0.85)
    out = np.zeros(n)
    place(out, tacky(rng, 0.25, 1600), 0.0, 0.35)
    place(out, stretch_squeak(rng, 0.6, 260, 620, 1.0), 0.08, 0.5)
    m = n_of(0.5)
    tt = t_of(m)
    goo = sfx.svf(sfx.colored(m, rng, -4.0), 380 + 300 * tt / 0.5, 4, "bp") * np.sin(np.pi * tt / 0.5)
    place(out, goo, 0.05, 0.6)
    # pulled taut: the strand settles with a last tacky crackle
    place(out, tacky(rng, 0.18, 900), 0.6, 0.2)
    out = sfx.hp(out, 80, 2)
    return sfx.fade(out, 0.003, 0.06)


def cheese_snag(seed=63):
    """Running into the cheese thread: it catches the shin, stretches, snaps back."""
    rng = rng_of(seed)
    n = n_of(0.5)
    out = np.zeros(n)
    place(out, sfx.thud(400, 0.015, 0.1, rng, tone=0.2, f_tone=150), 0.0, 0.5)
    place(out, stretch_squeak(rng, 0.2, 520, 300, 1.0), 0.01, 0.5)
    place(out, tacky(rng, 0.18, 2000), 0.02, 0.35)
    m = n_of(0.2)
    tt = t_of(m)
    snap = sfx.svf(sfx.colored(m, rng, -3.0), 300 + 1500 * np.exp(-tt / 0.02), 3, "bp") * sfx.env_ad(m, 0.001, 0.03)
    place(out, snap, 0.2, 0.6)
    place(out, scrape(rng, 0.16, 600, 4000, 0.5), 0.24, 0.25)
    out = sfx.hp(out, 80, 2)
    return sfx.fade(out, 0.002, 0.05)


# ------------------------------------------------------------------ boss
def boss_roar(seed=64):
    rng = rng_of(seed)
    length = 1.8
    y = big_growl(seed, length, 36, 58, rasp=0.7, wet=0.6)
    n = len(y) + n_of(0.6)
    out = np.zeros(n)
    place(out, y, 0.0)
    place(out, sfx.lp(sfx.colored(len(y), rng, -6.0), 120, 2) * np.sin(np.pi * t_of(len(y)) / length) * 0.15, 0.0)
    out = sfx.room(out, size=0.9, decay=1.2, mix=0.28, seed=37, damp=3000)[:n]
    out = sfx.hp(out, 30, 2)
    return sfx.fade(out, 0.004, 0.3)


def boss_step(rng, strength=1.0):
    out = np.zeros(n_of(0.7))
    place(out, sfx.thud(130, 0.09, 0.6, rng, tone=0.45, f_tone=42), 0.0, 1.0 * strength)
    place(out, sfx.thud(480, 0.03, 0.2, rng, tone=0.2, f_tone=140), 0.0, 0.6 * strength)
    place(out, debris(rng, 0.5, 10, (0.1, 0.4), 0.2), 0.02, 0.25 * strength)
    return out


def slam_windup(seed=65):
    """The Press King rearing up for a slam: its bulk creaking and squelching
    upward, a long dragged breath, a growl building."""
    rng = rng_of(seed)
    n = n_of(1.4)
    out = np.zeros(n)
    m = n_of(1.25)
    tt = t_of(m)
    lift = sfx.svf(sfx.colored(m, rng, -4.0), 220 + 380 * (tt / 1.25), 3.0, "bp") * np.sin(np.pi * tt / 1.25)
    place(out, lift, 0.0, 0.5)
    place(out, intro.creak(rng, 1.0, 60, 110, 0.5), 0.1)
    place(out, intro.breath_event(rng, "in", 0.6, 0.0) * 0.6, 0.05)
    g = big_growl(seed + 3, 0.9, 38, 50, rasp=0.5, wet=0.5)
    place(out, g * np.linspace(0.2, 1, len(g)) * 0.8, 0.45)
    out = sfx.room(out, size=0.9, decay=1.0, mix=0.22, seed=38, damp=3500)[:n]
    out = sfx.hp(out, 30, 2)
    return sfx.fade(out, 0.004, 0.08)


def boss_charge(seed=66):
    """The Press King lowering itself to charge: a huge snort and two heavy stamps."""
    rng = rng_of(seed)
    n = n_of(1.1)
    out = np.zeros(n)
    place(out, snort(rng, 0.45, 2.2), 0.0, 1.0)
    place(out, boss_step(rng, 0.9), 0.3)
    place(out, scrape(rng, 0.3, 300, 3500), 0.35, 0.35)
    place(out, boss_step(rng, 1.0), 0.62)
    out = sfx.room(out, size=0.9, decay=0.9, mix=0.2, seed=39, damp=3500)[:n]
    out = sfx.hp(out, 30, 2)
    return sfx.fade(out, 0.003, 0.1)


def boss_lob(seed=67):
    """The Press King heaving tomato bombs up: a grunt, the heave, bombs whistling away."""
    rng = rng_of(seed)
    n = n_of(1.5)
    out = np.zeros(n)
    g = big_growl(seed + 5, 0.4, 50, 70, rasp=0.6, wet=0.4)
    place(out, g * 0.7, 0.0)
    place(out, sfx.thud(200, 0.06, 0.5, rng, tone=0.35, f_tone=60), 0.25, 1.0)
    m = n_of(0.3)
    tt = t_of(m)
    slop = sfx.svf(sfx.colored(m, rng, -4.0), 480 - 200 * (1 - np.exp(-tt / 0.06)), 3, "bp") * sfx.env_ad(m, 0.003, 0.08)
    place(out, slop, 0.26, 0.6)
    for i in range(4):
        place(out, whoosh(rng, rng.uniform(0.7, 1.0), rng.uniform(380, 520), rng.uniform(1300, 1900),
                          q=2.5, peak_at=0.3), 0.28 + 0.07 * i, 0.3)
    out = sfx.room(out, size=0.9, decay=0.9, mix=0.2, seed=40, damp=4000)[:n]
    out = sfx.hp(out, 35, 2)
    return sfx.fade(out, 0.003, 0.15)


def boss_rise(seed=68, length=6.2):
    """The six seconds before the Press King appears: the ground starts to
    rumble, heavy footfalls come closer through the houses, timbers groan."""
    rng = rng_of(seed)
    n = n_of(length + 0.4)
    out = np.zeros(n)
    tt = t_of(n)
    swell = np.clip(tt / length, 0, 1) ** 1.6
    rumble = sfx.lp(sfx.colored(n, rng, -6.0), 110, 2) * swell * sfx.smooth_random(n, rng, 3, 0.6, 1.0)
    place(out, rumble / (np.std(rumble) + 1e-9), 0.0, 0.35)
    for k, at in enumerate(np.arange(0.6, length, 0.95)):
        s = 0.25 + 0.75 * (at / length) ** 1.3
        place(out, boss_step(rng, s), at, 1.0)
        place(out, sfx.thud(700, 0.03, 0.2, rng, tone=0.15, f_tone=220), at, 0.5 * s)
        place(out, debris(rng, 0.5, 14, (0.1, 0.4), 0.15), at + 0.02, 0.35 * s)
    for at in rng.uniform(1.5, length - 0.6, 4):
        place(out, intro.creak(rng, rng.uniform(0.4, 0.7), 80, 150, 0.45), at)
    out = sfx.room(out, size=0.9, decay=1.2, mix=0.25, seed=41, damp=2500)[:n]
    out = sfx.hp(out, 28, 2)
    return sfx.fade(out, 0.3, 0.3)


# ------------------------------------------------------------------ breaking things
def wall_break(seed, length=2.0, metal=0.0, wet=0.0):
    """A masonry wall smashed in: the blow, brick and plaster breaking, beams
    cracking, rubble raining down, dust settling."""
    rng = rng_of(seed)
    n = n_of(length)
    out = np.zeros(n)
    place(out, sfx.thud(160, 0.1, 0.8, rng, tone=0.4, f_tone=45), 0.0, 1.2)
    place(out, sfx.click(3.0, rng, 150, 9000), 0.0, 1.0)
    crack = sfx.crackle(n_of(0.12), rng, 3500, 500, 7000, env=np.exp(-t_of(n_of(0.12)) / 0.04), ping_q=2.5)
    place(out, crack / (np.std(crack) + 1e-9), 0.0, 0.35)
    for _ in range(5):
        place(out, rock_hit(rng, rng.uniform(1.0, 2.2)), rng.uniform(0.0, 0.08), rng.uniform(0.4, 0.8))
    for _ in range(2):
        place(out, misc.wood_break(rng, 0.7), rng.uniform(0.02, 0.12))
    place(out, debris(rng, length * 0.7, 90, (0.2, 1.2), 0.35), 0.05, 0.7)
    dust = sfx.bp(sfx.colored(n, rng, -2.0), 400, 4000) * np.exp(-t_of(n) / 0.6)
    place(out, dust / (np.std(dust) + 1e-9), 0.04, 0.08)
    if metal > 0:  # a truck front: bumper and grille crumpling
        place(out, sheet_hit(rng, 140, 1.0, 1.5, buzz=0.8), 0.0, metal)
        crunch = sfx.crackle(n_of(0.25), rng, 1800, 600, 6000, env=np.exp(-t_of(n_of(0.25)) / 0.08), ping_q=6)
        place(out, crunch / (np.std(crunch) + 1e-9), 0.01, 0.3 * metal)
    if wet > 0:
        place(out, misc.tomato_blast(seed + 9), 0.01, wet)
    out = sfx.room(out, size=0.8, decay=0.9, mix=0.22, seed=42, damp=3500)[:n]
    out = sfx.hp(out, 28, 2)
    return sfx.fade(out, 0.0003, 0.4)


def rubble_crack(seed=69):
    """A brute ramming the rubble heap: the slam, stones cracking, a few sliding off."""
    rng = rng_of(seed)
    n = n_of(1.0)
    out = np.zeros(n)
    place(out, sfx.thud(180, 0.07, 0.6, rng, tone=0.4, f_tone=55), 0.0, 1.0)
    for _ in range(4):
        place(out, rock_hit(rng, rng.uniform(1.0, 2.0)), rng.uniform(0.0, 0.05), rng.uniform(0.5, 0.9))
    place(out, debris(rng, 0.8, 26, (0.2, 0.9), 0.3), 0.08, 0.6)
    place(out, scrape(rng, 0.4, 300, 3000, 1.5), 0.15, 0.2)
    out = sfx.room(out, size=0.7, decay=0.7, mix=0.18, seed=43, damp=3500)[:n]
    out = sfx.hp(out, 30, 2)
    return sfx.fade(out, 0.0003, 0.2)


def rubble_collapse(seed=70):
    """The heap giving way: a long rumbling slide of stones and broken timber."""
    rng = rng_of(seed)
    n = n_of(2.4)
    out = np.zeros(n)
    tt = t_of(n)
    place(out, sfx.thud(150, 0.12, 0.9, rng, tone=0.4, f_tone=48), 0.0, 1.0)
    slide_env = np.minimum(1, tt / 0.15) * np.exp(-np.clip(tt - 0.4, 0, None) / 0.6)
    rumble = sfx.lp(sfx.colored(n, rng, -5.0), 160, 2) * slide_env
    place(out, rumble / (np.std(rumble) + 1e-9), 0.0, 0.5)
    grind = scrape(rng, 1.4, 250, 2500, 2.5)
    place(out, grind * np.exp(-t_of(len(grind)) / 0.6), 0.05, 0.35)
    place(out, debris(rng, 1.9, 160, (0.2, 1.4), 0.5), 0.02, 0.8)
    for _ in range(3):
        place(out, misc.wood_break(rng, 0.5), rng.uniform(0.05, 0.5))
    out = sfx.room(out, size=0.8, decay=0.9, mix=0.2, seed=44, damp=3000)[:n]
    out = sfx.hp(out, 28, 2)
    return sfx.fade(out, 0.0003, 0.5)


def breakout_breach(seed=71):
    """A brute bursting out through a shop shutter or a cargo box side."""
    rng = rng_of(seed)
    n = n_of(1.2)
    out = np.zeros(n)
    place(out, sheet_hit(rng, 95, 1.2, 1.0, buzz=1.0), 0.0, 1.0)
    place(out, sheet_hit(rng, 130, 0.7, 1.4, buzz=0.8), 0.07, 0.8)
    tear = sfx.crackle(n_of(0.2), rng, 2200, 700, 6000, env=np.exp(-t_of(n_of(0.2)) / 0.06), ping_q=6)
    place(out, tear / (np.std(tear) + 1e-9), 0.01, 0.25)
    place(out, sfx.thud(200, 0.06, 0.5, rng, tone=0.35, f_tone=60), 0.0, 0.9)
    place(out, sheet_hit(rng, 120, 0.45, 2.0, buzz=0.6), 0.42, 0.7)  # the panel hitting the street
    place(out, big_growl(seed + 2, 0.5, 52, 70, rasp=0.6, wet=0.4) * 0.4, 0.05)
    out = sfx.room(out, size=0.7, decay=0.7, mix=0.18, seed=45, damp=4000)[:n]
    out = sfx.hp(out, 35, 2)
    return sfx.fade(out, 0.0003, 0.2)


def shutter_rattle(seed=72, length=0.55):
    """Something inside banging a metal shutter: fast, uneven blows that set it buzzing."""
    rng = rng_of(seed)
    n = n_of(length + 0.3)
    out = np.zeros(n)
    t = 0.0
    while t < length:
        place(out, sheet_hit(rng, rng.uniform(90, 120), rng.uniform(0.35, 1.0), 2.0, buzz=1.0), t)
        t += rng.uniform(0.07, 0.15)
    out = sfx.room(out, size=0.5, decay=0.5, mix=0.14, seed=46)[:n]
    out = sfx.hp(out, 50, 2)
    return sfx.fade(out, 0.0003, 0.15)


def crate_rattle(seed=73, length=0.65):
    """A crate or barrel lid jumping on its rim with something pushing underneath."""
    rng = rng_of(seed)
    n = n_of(length + 0.2)
    out = np.zeros(n)
    t = 0.0
    while t < length:
        f1 = rng.uniform(260, 340)
        modes = sfx.plate_modes(f1, 10, rng, aspect=3.0)
        hit = sfx.modal(modes, 0.02 * (f1 / modes) ** 0.5, rng.uniform(0.3, 1, 10), 0.1, rng)
        a = rng.uniform(0.4, 1.0)
        place(out, hit * a, t)
        place(out, sfx.click(0.8, rng, 400, 7000) * a * 0.5, t)
        t += rng.uniform(0.05, 0.11)
    out = sfx.room(out, size=0.4, decay=0.35, mix=0.12, seed=47)[:n]
    out = sfx.hp(out, 80, 2)
    return sfx.fade(out, 0.0003, 0.1)


# ------------------------------------------------------------------ finale
def generator_start(seed=74):
    """The finale's generator: starter motor cranking, the diesel catching and
    running up to speed."""
    rng = rng_of(seed)
    n = n_of(2.2)
    out = np.zeros(n)
    m = n_of(0.75)
    tt = t_of(m)
    whine = np.sin(2 * np.pi * np.cumsum(900 + 300 * np.minimum(1, tt / 0.2)) / SR)
    whine += 0.5 * np.sin(2 * np.pi * np.cumsum(1800 + 600 * np.minimum(1, tt / 0.2)) / SR)
    chug = 0.55 + 0.45 * np.cos(2 * np.pi * 7.5 * tt) ** 2
    starter = (sfx.bp(sfx.colored(m, rng, -2.0), 300, 3000) + 0.3 * whine) * chug
    place(out, starter * np.minimum(1, tt / 0.03) / (np.std(starter) + 1e-9), 0.0, 0.25)
    for at in np.arange(0.0, 0.75, 1 / 7.5):
        place(out, sfx.thud(260, 0.03, 0.15, rng, tone=0.3, f_tone=70), at + 0.05, 0.35)
    # caught: the engine runs up from 600 to 1800 rpm
    run = n_of(1.45)
    rpm = np.interp(t_of(run), [0, 0.35, 1.45], [600, 1950, 1800])
    fire_t = []
    t = 0.0
    while t < 1.45:
        fire_t.append(t)
        t += 60.0 / np.interp(t, [0, 0.35, 1.45], [600, 1950, 1800]) / 2 * (1 + 0.02 * rng.standard_normal())
    eng = np.zeros(run + n_of(0.05))
    for k, at in enumerate(fire_t):
        mm = n_of(0.016)
        tq = t_of(mm)
        pulse = np.where(tq < 0.0045, np.sin(np.pi * tq / 0.0045), 0.0) + 0.35 * rng.standard_normal(mm) * np.exp(-tq / 0.003)
        place(eng, pulse * [1.0, 0.85, 1.1, 0.92][k % 4], at)
        place(eng, sfx.click(0.7, rng, 1400, 7000) * 0.25 * rng.uniform(0.5, 1.0), at + 0.0007)
    eng = sfx.lp(sfx.biquad(sfx.biquad(eng, "peak", 105, 2.0, 9), "peak", 235, 3.0, 5), 900, 2)
    eng = eng / (np.std(eng) + 1e-9) * np.minimum(1, t_of(len(eng)) / 0.05)
    place(out, eng, 0.72, 0.6)
    out = sfx.room(out, size=0.6, decay=0.6, mix=0.15, seed=48)[:n]
    out = sfx.hp(out, 35, 2)
    return sfx.fade(out, 0.002, 0.3)


def horde_wave(seed=75, length=1.6):
    """A wave of tomato monsters pouring in at the edge of the plaza: dozens of
    wet footfalls and a ragged chorus of growls."""
    rng = rng_of(seed)
    n = n_of(length + 0.5)
    out = np.zeros(n)
    tt = t_of(n)
    swell = np.clip(tt / length, 0, 1) ** 0.7
    for _ in range(140):
        at = rng.uniform(0, length)
        s = 0.3 + 0.7 * swell[min(n - 1, n_of(at))]
        place(out, sfx.thud(rng.uniform(260, 420), 0.02, 0.1, rng, tone=0.2, f_tone=rng.uniform(90, 130)) * s
              * rng.uniform(0.3, 1.0), at, 0.25)
        if rng.random() < 0.5:
            place(out, sauce.splat(int(rng.integers(1, 10 ** 6)), weight=0.5, length=0.1) * s * 0.12, at)
    for i in range(6):
        g = intro.growl(seed=seed * 10 + i, length=rng.uniform(0.6, 1.0))
        place(out, g * rng.uniform(0.25, 0.5), rng.uniform(0.1, length - 0.5))
    rumble = sfx.lp(sfx.colored(n, rng, -5.0), 200, 2) * swell
    place(out, rumble / (np.std(rumble) + 1e-9), 0.0, 0.12)
    out = sfx.room(out, size=0.8, decay=0.9, mix=0.25, seed=49, damp=3500)[:n]
    out = sfx.hp(out, 35, 2)
    return sfx.fade(out, 0.15, 0.3)


# ------------------------------------------------------------------ tutorial set pieces
def plank_drop(seed=76):
    """A plank dropped across the gap: one end, the other, a small bounce."""
    rng = rng_of(seed)
    n = n_of(0.6)
    out = np.zeros(n)
    for i, (at, a) in enumerate([(0.0, 1.0), (0.045, 0.85), (0.16, 0.3), (0.21, 0.15)]):
        f1 = 240 if i % 2 == 0 else 270
        modes = sfx.plate_modes(f1, 12, rng, aspect=6.0)
        place(out, sfx.modal(modes, 0.035 * (f1 / modes) ** 0.5, rng.uniform(0.3, 1, 12), 0.25, rng) * a, at)
        place(out, sfx.thud(500, 0.015, 0.1, rng, tone=0.2, f_tone=140) * a, at, 0.6)
        place(out, sfx.click(1.0, rng, 300, 7000) * a * 0.5, at)
    out = sfx.room(out, size=0.5, decay=0.4, mix=0.12, seed=50)[:n]
    out = sfx.hp(out, 60, 2)
    return sfx.fade(out, 0.0003, 0.08)


def container_burst(seed=77):
    """The freezer container's doors forced open from inside: the lock bar
    gives, the steel doors swing and bang, cold air rushes out."""
    rng = rng_of(seed)
    n = n_of(1.6)
    out = np.zeros(n)
    place(out, sfx.thud(150, 0.08, 0.6, rng, tone=0.4, f_tone=50), 0.0, 1.0)
    place(out, sfx.modal(900 * sfx.BEAM_RATIOS[:5], [0.08, 0.05, 0.03, 0.02, 0.012],
                         [1, 0.6, 0.4, 0.25, 0.15], 0.4, rng), 0.0, 0.5)
    place(out, sheet_hit(rng, 70, 1.3, 0.7, buzz=0.6), 0.005, 1.0)
    place(out, intro.creak(rng, 0.4, 140, 90, 0.25), 0.12)
    place(out, sheet_hit(rng, 72, 0.9, 0.8, buzz=0.8), 0.55, 1.0)  # door hitting the side wall
    place(out, sheet_hit(rng, 78, 0.35, 1.2, buzz=0.5), 0.72, 1.0)
    place(out, whoosh(rng, 0.9, 1800, 600, q=0.8, slope=-1.5, peak_at=0.15), 0.05, 0.35)
    out = sfx.room(out, size=0.7, decay=0.8, mix=0.2, seed=51, damp=4000)[:n]
    out = sfx.hp(out, 35, 2)
    return sfx.fade(out, 0.0003, 0.25)


def stamp(seed=78):
    """A rubber stamp brought down on paper on a desk: PASS."""
    rng = rng_of(seed)
    n = n_of(0.35)
    out = np.zeros(n)
    place(out, cloth(rng, 0.06, 500, 0.15), 0.0)  # paper whisper as it lands
    place(out, sfx.thud(700, 0.012, 0.1, rng, tone=0.25, f_tone=210), 0.04, 1.0)
    desk = sfx.plate_modes(190, 14, rng, aspect=1.6)
    place(out, sfx.modal(desk, 0.03 * (190 / desk) ** 0.5, rng.uniform(0.3, 1, 14), 0.25, rng), 0.04, 0.35)
    place(out, sfx.click(1.5, rng, 200, 5000), 0.04, 0.5)
    m = n_of(0.05)
    peel = sfx.crackle(m, rng, 1500, 1500, 7000, env=np.sin(np.pi * t_of(m) / 0.05), ping_q=2)
    place(out, peel / (np.std(peel) + 1e-9), 0.19, 0.06)  # ink tacking as it lifts
    out = sfx.room(out, size=0.3, decay=0.25, mix=0.1, seed=52)[:n]
    out = sfx.hp(out, 80, 2)
    return sfx.fade(out, 0.0005, 0.05)


def trapped_cry(seed=79):
    """Someone shut in a van surrounded by monsters: fists on the steel side,
    muffled panicked cries."""
    rng = rng_of(seed)
    n = n_of(1.8)
    out = np.zeros(n)
    for at in [0.0, 0.17, 0.31, 0.95, 1.1]:
        place(out, sheet_hit(rng, rng.uniform(105, 125), rng.uniform(0.6, 1.0), 1.6, buzz=0.5), at, 0.9)
    for at, length, f0, vow in [(0.42, 0.22, 400, "a"), (0.66, 0.3, 440, "a"), (1.25, 0.45, 430, "e")]:
        m = n_of(length)
        tt = t_of(m)
        contour = f0 * np.interp(tt, [0, 0.06, 0.4 * length, length], [0.8, 1.08, 1.12, 0.85])
        contour *= 1 + 0.03 * sfx.smooth_random(m, rng, 9, -1, 1)
        src = voice.glottal(m, contour, rng, oq=0.5, jitter=0.06, shimmer=0.3, breath=0.55)
        ft = voice.frame_times(m)
        F = np.tile(np.array(voice.VOWELS[vow], float) * 1.2, (len(ft), 1))
        B = np.tile(np.array(voice.BANDWIDTHS, float) * 1.3, (len(ft), 1))
        y = voice.shape(src, F, B)
        y = y / (np.std(y) + 1e-9) * np.minimum(1, tt / 0.04) * np.clip((length - tt) / 0.15, 0, 1)
        y = sfx.lp(sfx.lp(y, 1100, 2), 1600, 2)  # through the van wall
        place(out, sfx.soft_clip(y * 0.7, 1.8), at, 0.6)
    out = sfx.room(out, size=0.4, decay=0.4, mix=0.15, seed=53)[:n]
    out = sfx.hp(out, 60, 2)
    return sfx.fade(out, 0.0003, 0.2)


SOUNDS = {
    "sauce/shot_burst": (burst, -15.0),
    "sauce/shot_sniper": (sniper, -14.0),
    "sauce/cannon": (cannon, -13.5),
    "sauce/mortar": (mortar, -14.5),
    "combat/overripe_fuse": (overripe_fuse, -15.0),
    "combat/spawn_pop": (spawn_pop, -16.0),
    "combat/poplote_pull": (poplote_pull, -15.5),
    "combat/popcorn_shake": (lambda: popcorn(POPCORN_TAKES[0], 527), -17.0),
    "combat/popcorn_return": (lambda: popcorn(POPCORN_TAKES[1], 528), -17.0),
    "combat/popcorn_scatter": (lambda: popcorn(POPCORN_TAKES[2], 529), -17.0),
    "combat/popcorn_flurry": (lambda: popcorn(POPCORN_TAKES[3], 530), -17.0),
    "combat/popcorn_kernel": (lambda: popcorn([(.003, 1.02, 1.)], 531), -17.0),
    "combat/popcorn_rustle": (corn_rustle, -20.0),
    "combat/shove": (shove, -15.0),
    "combat/revive_grab": (revive_grab, -17.0),
    "combat/brute_windup": (brute_windup, -15.0),
    "combat/bowler_windup": (bowler_windup, -16.0),
    "combat/creature_windup": (creature_windup, -16.0),
    "combat/hose_open": (hose_open, -15.5),
    "combat/hose_close": (hose_close, -16.0),
    "combat/hose_jet_loop": (hose_jet_loop, -17.0),
    "combat/hose_splash_loop": (hose_splash_loop, -16.0),
    "combat/chili_sizzle": (chili_sizzle, -17.0),
    "combat/cheese_cast": (cheese_cast, -16.5),
    "combat/cheese_snag": (cheese_snag, -16.0),
    "combat/breakout_breach": (breakout_breach, -13.5),
    "combat/shutter_rattle": (shutter_rattle, -15.0),
    "combat/crate_rattle": (crate_rattle, -16.0),
    "boss/roar": (boss_roar, -13.0),
    "boss/slam_windup": (slam_windup, -14.5),
    "boss/charge": (boss_charge, -14.0),
    "boss/lob": (boss_lob, -14.5),
    "boss/rise": (boss_rise, -17.0),
    "boss/wall_burst": (lambda: wall_break(91, 2.0, 0.0, 0.6), -13.0),
    "tomatina/wall_crash": (lambda: wall_break(92, 2.2, 1.0, 0.0), -13.0),
    "tomatina/rubble_crack": (rubble_crack, -14.0),
    "tomatina/rubble_collapse": (rubble_collapse, -14.0),
    "tomatina/generator_start": (generator_start, -15.5),
    "tomatina/horde_wave": (horde_wave, -15.0),
    "tomatina/trapped_cry": (trapped_cry, -15.5),
    "tutorial/plank_drop": (plank_drop, -16.0),
    "tutorial/container_burst": (container_burst, -14.0),
    "tutorial/stamp": (stamp, -17.0),
}


if __name__ == "__main__":
    import os, sys
    only = set(sys.argv[1:])
    unknown = only - set(SOUNDS)
    if unknown:
        sys.exit("SOUNDS에 없는 이름: " + ", ".join(sorted(unknown)))
    names = list(SOUNDS)
    # 거품 난수는 SOUNDS 순서대로 이어 쓴다(`sfx.own_bubbles`). 이름을 주어 몇 개만 만들 때도 그 앞의 소리를
    # 계산은 해서 난수를 같은 자리까지 보낸다: 그래야 통째로 만들 때와 같은 파일이 나온다. 전에는 호스 소리만
    # 따로 다시 만들어 넣은 탓에 그 뒤의 소리 여덟 개가 통째로 만들 때와 달라져 있었다(2026-12-14).
    last = max(names.index(name) for name in only) if only else len(names) - 1
    items = []
    for name in names[:last + 1]:
        fn, target = SOUNDS[name]
        x = fn()
        if only and name not in only:
            continue
        y = sfx.match_loudness(x, target, -1.5)
        os.makedirs(OUT + os.path.dirname(name), exist_ok=True)
        sfx.write(OUT + name + ".wav", y)
        print(sfx.report(name, y))
        items.append((name, y))
    for k in range(0, len(items), 12):
        sfx.sheet(f"combat_sheet_{k // 12}.png", items[k:k + 12])
