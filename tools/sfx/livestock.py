"""Texas zone 2's talking livestock (2026-12-28): the gourmet pig's grunts, spit,
burp and chewing, the chicken rep's squawks and the cow chair's moo, plus the
dish set down on a china plate. The lost chicks' peeps followed on 2026-12-29. Source-filter voices (voice.py) with the
animals' own pitch and vocal-tract resonances; no recorded samples.

The pig's grunt onsets and the spit's lip burst are timed here and used by the
pig's head motion in scripts/texas_fair_livestock.gd (TALK_BEATS, SPIT_AT):
change both together.

    python livestock.py            # every sound into out/livestock/ and livestock_sheet_*.png
    python livestock.py pig_spit   # one sound
"""
import numpy as np
import sfx
import voice
import sauce
from sfx import SR, n_of, t_of, rng_of, place

OUT = "out/livestock/"

# Onsets of each grunt in the pig's two talking clips (seconds). The pig nods on
# each of them; scripts/texas_fair_livestock.gd keeps a copy (TALK_BEATS).
GRUNTS_A = [0.0, 0.31]
GRUNTS_B = [0.0, 0.24, 0.5]
SPIT_AT = 0.28


def contour(length, points, rng, wobble=0.0, rate=5.0):
    """A pitch track through (time, Hz) points, with slow natural drift."""
    n = n_of(length)
    tt = t_of(n)
    f = np.interp(tt, [p[0] for p in points], [p[1] for p in points])
    if wobble:
        f *= 1 + wobble * sfx.smooth_random(n, rng, rate, -1, 1)
    return f


def voiced(f0, formants, rng, bw=1.0, oq=0.62, jitter=0.02, shimmer=0.1, breath=0.1, skew=0.7):
    """Glottal pulses through time-varying formants. `formants`: (time, (F1..F5))."""
    n = len(f0)
    src = voice.glottal(n, f0, rng, oq=oq, skew=skew, jitter=jitter, shimmer=shimmer, breath=breath)
    ft = voice.frame_times(n)
    F = voice.track(ft, formants)
    B = np.tile(np.array(voice.BANDWIDTHS, float) * bw, (len(ft), 1))
    y = voice.shape(src, F, B)
    return y / (np.std(y) + 1e-9)


def env(n, points):
    tt = t_of(n)
    return np.interp(tt, [p[0] for p in points], [p[1] for p in points])


def trim(x, floor_db=-45.0, tail=0.05):
    """Cut the reverb tail where it has fallen below the floor, then fade."""
    level = np.convolve(np.abs(x), np.ones(n_of(0.01)) / n_of(0.01), mode="same")
    loud = np.nonzero(level > level.max() * 10 ** (floor_db / 20))[0]
    end = min(len(x), loud[-1] + n_of(tail)) if len(loud) else len(x)
    return sfx.fade(x[:end], 0.0005, tail)


def distant(x, cutoff=4500, mix=0.2, decay=0.45, seed=7):
    """Heard across the fairground: the highs soften and the barns and stalls
    give back a short, open-air reflection (no hall: it is outdoors)."""
    y = sfx.lp(x, cutoff, 2)
    y = sfx.room(y, size=0.8, decay=decay, mix=mix, seed=seed, damp=2600)
    return sfx.hp(y, 70, 2)


# ------------------------------------------------------------------ cow
def cow_moo(seed=301, length=1.75, low=1.0):
    """A long moo: a closed-mouth hum that opens into a low 'ooo', rough at the
    top, closing again as it sags. A cow's long tract puts every resonance well
    below a person's 'oo'."""
    rng = rng_of(seed)
    L = length
    f0 = contour(L, [(0, 88 * low), (0.14 * L, 112 * low), (0.3 * L, 136 * low), (0.55 * L, 131 * low),
                     (0.8 * L, 110 * low), (L, 80 * low)], rng, 0.015, 4.0)
    f0 *= 1 + 0.012 * np.sin(2 * np.pi * 4.6 * t_of(len(f0)))
    hum = (220, 760, 1650, 2450, 3300)
    open_ = (470, 930, 1800, 2550, 3450)
    close = (320, 720, 1700, 2450, 3300)
    y = voiced(f0, [(0, hum), (0.12 * L, hum), (0.32 * L, open_), (0.62 * L, open_), (0.88 * L, close),
                    (L, close)], rng, bw=1.1, oq=0.62, jitter=0.025, shimmer=0.14, breath=0.14)
    # The rasp of a big larynx near its loudest: every other pulse a little weaker.
    n = len(y)
    phase = np.cumsum(f0) / SR
    rough = 1 - 0.22 * env(n, [(0, 0), (0.25 * L, 1), (0.6 * L, 1), (0.8 * L, 0), (L, 0)]) \
        * (0.5 + 0.5 * np.cos(np.pi * phase))
    y = y * rough
    y *= env(n, [(0, 0), (0.06 * L, 0.35), (0.14 * L, 0.5), (0.34 * L, 1.0), (0.66 * L, 0.95),
                 (0.88 * L, 0.45), (L, 0)])
    nose = sfx.lp(sfx.colored(n, rng, -3.0), 900, 2)
    y += 0.05 * nose / (np.std(nose) + 1e-9) * env(n, [(0, 0), (0.1 * L, 1), (0.9 * L, 1), (L, 0)])
    y = sfx.biquad(y, "peak", 180, 1.0, 3.0)
    y = sfx.biquad(y, "highshelf", 1200, 0.7, 6.0)  # the open mouth's upper harmonics
    return sfx.fade(distant(y, 4500, 0.22, 0.5, seed), 0.01, 0.25)


# ------------------------------------------------------------------ pig
def grunt(rng, length, f_from, f_to, level=1.0, nasal=1.0):
    """One pig grunt: a burst of rough, pulsed voicing through a snout. The pulses
    come in groups (the pig's 'oink' is a run of short throat pulses), with the
    nose adding its low resonance and a breathy snort at the start."""
    n = n_of(length)
    tt = t_of(n)
    f0 = f_to + (f_from - f_to) * np.exp(-tt / (length * 0.35))
    f0 *= 1 + 0.06 * sfx.smooth_random(n, rng, 30, -1, 1)
    y = voiced(f0, [(0, (420, 1250, 2350, 3300, 4200)), (length, (360, 1100, 2250, 3250, 4200))],
               rng, bw=1.6, oq=0.55, jitter=0.12, shimmer=0.45, breath=0.55, skew=0.6)
    pulse = 0.55 + 0.45 * np.abs(np.sin(np.pi * np.cumsum(np.full(n, rng.uniform(26, 34))) / SR))
    y = y * pulse
    y = sfx.biquad(y, "peak", 260, 1.2, 4.0 * nasal)
    y = sfx.biquad(y, "notch", 720, 3.0)
    snort = sfx.lp(sfx.svf(sfx.colored(n, rng, -2.0), 1100, 1.5, "bp"), 2200, 2)
    snort *= np.minimum(1, tt / 0.01) * np.exp(-tt / 0.035)
    y = y + 0.45 * snort / (np.std(snort) + 1e-9)
    e = np.minimum(1, tt / 0.02) ** 2 * np.clip((length - tt) / (length * 0.55), 0, 1) ** 1.4
    return sfx.lp(sfx.soft_clip(level * y * e * 0.35, 1.4), 4500, 2)


def pig_talk(seed, onsets, shapes):
    rng = rng_of(seed)
    end = onsets[-1] + shapes[-1][0] + 0.15
    out = np.zeros(n_of(end))
    for at, (length, f_from, f_to, level) in zip(onsets, shapes):
        place(out, grunt(rng, length, f_from, f_to, level), at)
    out = sfx.room(out, size=0.3, decay=0.3, mix=0.12, seed=seed)
    return sfx.fade(sfx.hp(out, 60, 2), 0.002, 0.05)


def pig_grunt_a(seed=311):
    """'Hrnk, hrrnk.' A statement: the second grunt longer and lower."""
    return pig_talk(seed, GRUNTS_A, [(0.17, 165, 118, 1.0), (0.26, 150, 96, 0.9)])


def pig_grunt_b(seed=312):
    """'Hnk, hnk, hrNK?' Three grunts, the last one pushed up at the end."""
    return pig_talk(seed, GRUNTS_B, [(0.13, 170, 125, 0.9), (0.15, 160, 120, 0.85), (0.24, 135, 185, 1.0)])


def pig_burp(seed=313):
    """'Kkeo-eok.' A deep, gurgling belch after the meal: very low, irregular
    voicing in an open throat, the stomach gas bubbling through it."""
    rng = rng_of(seed)
    L = 0.8
    n = n_of(L)
    tt = t_of(n)
    f0 = contour(L, [(0, 78), (0.15, 66), (0.5, 58), (L, 46)], rng, 0.12, 22)
    y = voiced(f0, [(0, (560, 1150, 2250, 3200, 4100)), (L, (480, 1000, 2150, 3100, 4000))],
               rng, bw=1.7, oq=0.45, jitter=0.16, shimmer=0.55, breath=0.3, skew=0.5)
    gurgle = sfx.bubbles_field(n, rng, 70, 110, 420, amp_exp=1.0, xi=0.3, damp_scale=1.4, rough=0.6)
    y = y + 1.4 * gurgle / (np.std(gurgle) + 1e-9)
    y *= np.minimum(1, tt / 0.03) * np.clip((L - tt) / 0.3, 0, 1) * (1 - 0.35 * np.clip((tt - 0.1) / 0.6, 0, 1))
    hic = sfx.click(1.5, rng, 200, 3000)
    out = np.zeros(n_of(L + 0.25))
    place(out, hic, 0.0, 0.3)
    place(out, sfx.soft_clip(y * 0.4, 1.6), 0.02)
    out = sfx.room(out, size=0.3, decay=0.3, mix=0.12, seed=seed)
    return sfx.fade(sfx.hp(out, 45, 2), 0.002, 0.08)


def pig_spit(seed=314):
    """The pig refuses a plate: a short indignant grunt, then 'ptoo' (lips
    burst, a jet of air and spray) and the spat gob landing on the dirt."""
    rng = rng_of(seed)
    out = np.zeros(n_of(1.0))
    place(out, grunt(rng, 0.17, 150, 105, 0.8, 1.2), 0.0)
    at = SPIT_AT
    # The lips part under pressure.
    place(out, sfx.click(1.0, rng, 300, 7000), at, 0.8)
    place(out, sfx.thud(420, 0.006, 0.05, rng, tone=0.3, f_tone=160), at, 0.6)
    m = n_of(0.2)
    tt = t_of(m)
    blow = sfx.svf(sfx.colored(m, rng, -1.0), 2600 - 1700 * (1 - np.exp(-tt / 0.06)), 1.3, "bp")
    blow *= np.minimum(1, tt / 0.003) * np.exp(-tt / 0.055)
    place(out, blow / (np.std(blow) + 1e-9), at + 0.002, 0.45)
    # Spray: a dense crackle of droplets leaving the snout.
    drops = sfx.crackle(m, rng, 900, 2500, 9000, env=np.exp(-tt / 0.04))
    place(out, drops / (np.std(drops) + 1e-9), at + 0.004, 0.18)
    for when in np.sort(rng.uniform(0.0, 0.08, 6)):
        place(out, sfx.bubble(np.exp(rng.uniform(np.log(900), np.log(2600))), rng.uniform(0.1, 0.25),
                              xi=0.3, damp_scale=1.8, rough=0.3), at + 0.01 + when)
    place(out, sauce.splat(int(rng.integers(1, 10 ** 6)), weight=0.35, length=0.16), at + 0.36, 0.42)
    out = sfx.room(out, size=0.3, decay=0.3, mix=0.12, seed=seed)
    return sfx.fade(sfx.hp(out, 60, 2), 0.002, 0.06)


def _crunch(rng, length, level=1.0):
    """Fried batter or a crust cracking between molars."""
    m = n_of(length)
    tt = t_of(m)
    e = np.exp(-tt / (length * 0.4))
    c = sfx.crackle(m, rng, 700, 1200, 5500, env=e, ping_q=4.0)
    c = c / (np.std(c) + 1e-9)
    body = sfx.thud(260, 0.014, length, rng, tone=0.35, f_tone=150)
    return level * (0.6 * c * e + 0.5 * body)


def _smack(rng, level=1.0):
    """Wet lips and tongue on a mouthful."""
    m = n_of(0.09)
    out = np.zeros(m)
    place(out, sfx.click(1.6, rng, 500, 3500), 0.0, 0.4)
    for when in np.sort(rng.uniform(0.0, 0.05, int(rng.integers(3, 6)))):
        place(out, sfx.bubble(np.exp(rng.uniform(np.log(450), np.log(1500))), rng.uniform(0.15, 0.45),
                              xi=0.25, damp_scale=1.6, rough=0.5), when)
    return level * out


def pig_chew(seed=315):
    """Two big bites, a gulp, open-mouthed chewing and a pleased grunt. The clip
    starts on the first bite; the pig's head reaches the plate then."""
    rng = rng_of(seed)
    out = np.zeros(n_of(2.25))
    for at, level in [(0.0, 1.0), (0.45, 0.85)]:
        place(out, _crunch(rng, 0.11, level), at)
        place(out, _smack(rng, 0.7), at + 0.06)
    # The swallow as the head comes up: a deep gulp in the throat.
    place(out, sfx.click(1.5, rng, 200, 2500), 0.64, 0.25)
    place(out, sfx.bubble(190, 0.9, xi=-0.3, damp_scale=0.7, rough=0.3, pinch=0.1), 0.65)
    chews = np.arange(0.78, 1.72, 0.3) + rng.uniform(-0.02, 0.02, 4)
    for i, at in enumerate(chews):
        fall = 1 - i / len(chews) * 0.5
        place(out, _smack(rng, 0.8 * fall), at)
        place(out, _crunch(rng, 0.06, 0.35 * fall), at + 0.03)
        place(out, sfx.thud(320, 0.008, 0.05, rng, tone=0.4, f_tone=190), at + 0.05, 0.25 * fall)
    place(out, grunt(rng, 0.2, 120, 100, 0.5, 1.4), 1.86)
    out = sfx.lp(sfx.room(out, size=0.3, decay=0.25, mix=0.1, seed=seed), 6500, 2)
    return sfx.fade(sfx.hp(out, 60, 2), 0.002, 0.05)


# ------------------------------------------------------------------ chicken
HEN = (950, 1900, 3000, 3900, 4800)
HEN_OPEN = (1150, 2100, 3200, 4100, 5000)


def cluck(rng, length, f_from, f_to, level=1.0):
    """A hen's short 'buk': a tick of the bill and a clipped, bright note."""
    n = n_of(length)
    tt = t_of(n)
    f0 = f_to + (f_from - f_to) * np.exp(-tt / (length * 0.4))
    y = voiced(f0, [(0, HEN), (length, HEN)], rng, bw=1.4, oq=0.5, jitter=0.03, shimmer=0.2, breath=0.2)
    y = y * np.minimum(1, tt / 0.004) * np.clip((length - tt) / (length * 0.6), 0, 1) ** 1.2
    out = np.zeros(n + n_of(0.02))
    place(out, sfx.click(0.8, rng, 1500, 8000), 0.0, 0.25)
    place(out, sfx.soft_clip(y * 0.5 * level, 1.6), 0.001)
    return out


def squawk(rng, length, points, level=1.0, rasp=2.6):
    """The 'BAWK': a long, strained note that breaks up as she pushes it."""
    n = n_of(length)
    tt = t_of(n)
    f0 = contour(length, points, rng, 0.03, 18)
    y = voiced(f0, [(0, HEN), (0.3 * length, HEN_OPEN), (length, HEN)], rng, bw=1.2, oq=0.45,
               jitter=0.06, shimmer=0.32, breath=0.28)
    y = sfx.soft_clip(y * 0.5, rasp)
    return level * y * np.minimum(1, tt / 0.01) * np.clip((length - tt) / 0.12, 0, 1)


def chicken_squawk(seed=321):
    """'Buk, buk, buk, ba-GAWK!' Outraged, from the next pen over."""
    rng = rng_of(seed)
    out = np.zeros(n_of(1.25))
    for at, f in [(0.0, 330), (0.13, 345), (0.25, 360)]:
        place(out, cluck(rng, 0.055, f * 1.15, f, 0.8), at)
    place(out, cluck(rng, 0.07, 450, 390, 0.9), 0.4)
    place(out, squawk(rng, 0.42, [(0, 540), (0.08, 820), (0.25, 760), (0.42, 560)]), 0.5)
    return sfx.fade(distant(out, 5000, 0.2, 0.45, seed), 0.002, 0.12)


def chicken_cry(seed=322):
    """'B-bawk…! BAAAWK!' Shocked: two stammered clucks and a long, falling,
    quavering wail."""
    rng = rng_of(seed)
    out = np.zeros(n_of(1.6))
    place(out, cluck(rng, 0.05, 420, 360, 0.7), 0.0)
    place(out, cluck(rng, 0.05, 430, 370, 0.75), 0.11)
    L = 0.95
    wail = squawk(rng, L, [(0, 640), (0.1, 930), (0.4, 860), (0.75, 690), (L, 520)], 1.0, 3.0)
    wail *= 1 + 0.18 * np.sin(2 * np.pi * 7.0 * t_of(len(wail)))
    place(out, wail, 0.3)
    return sfx.fade(distant(out, 5000, 0.2, 0.45, seed), 0.002, 0.15)


# ------------------------------------------------------------------ chicks
def peep(rng, length, points, level=1.0):
    """One chick peep: a nearly pure whistle from the syrinx, 3-4.5 kHz, with a
    weak second harmonic and a breath of air around it. `points`: (time, Hz)."""
    n = n_of(length)
    tt = t_of(n)
    f = contour(length, points, rng, 0.012, 30)
    phase = 2 * np.pi * np.cumsum(f) / SR
    y = np.sin(phase) + 0.12 * np.sin(2 * phase + 0.6) + 0.03 * np.sin(3 * phase)
    y *= 1 + 0.08 * sfx.smooth_random(n, rng, 40, -1, 1)
    air = sfx.bp(sfx.white(n, rng), 2600, 6500) * 0.05
    a = np.minimum(1, tt / 0.007) * np.clip((length - tt) / (length * 0.35), 0, 1) ** 1.5
    return level * (y + air) * a


def chick_peep(seed=341):
    """'Peep! peep! peep!' A lost chick's distress call: loud, descending
    whistles about five a second, each a little different."""
    rng = rng_of(seed)
    out = np.zeros(n_of(0.85))
    for k, at in enumerate([0.0, 0.2, 0.41]):
        top = rng.uniform(4300, 4700)
        end = rng.uniform(2700, 3100)
        length = rng.uniform(0.12, 0.15)
        place(out, peep(rng, length, [(0, top - 500), (0.018, top), (length, end)], 1.0 - 0.08 * k), at)
    out = sfx.room(out, size=0.2, decay=0.1, mix=0.05, seed=seed)
    return sfx.fade(sfx.hp(out, 1500, 2), 0.001, 0.05)


def chick_happy(seed=342):
    """'Pi-pi-pi-pip.' Found and following: soft, quick, rising twitters, the
    pleasure call."""
    rng = rng_of(seed)
    out = np.zeros(n_of(0.55))
    for k, at in enumerate([0.0, 0.075, 0.15, 0.24]):
        low = rng.uniform(3000, 3300)
        length = rng.uniform(0.045, 0.055)
        place(out, peep(rng, length, [(0, low), (length, low + rng.uniform(700, 1000))], 0.7 + 0.08 * k), at)
    out = sfx.room(out, size=0.2, decay=0.08, mix=0.05, seed=seed)
    return sfx.fade(sfx.hp(out, 1500, 2), 0.001, 0.04)


# ------------------------------------------------------------------ plate
def dish_set(seed=331):
    """A dish put down on a china plate on the plank table: the food's soft
    landing, the china's short ring and a second, lighter tap as it settles."""
    rng = rng_of(seed)
    out = np.zeros(n_of(0.42))
    place(out, sfx.thud(300, 0.012, 0.12, rng, tone=0.35, f_tone=170), 0.0, 0.9)
    for at, level in [(0.004, 1.0), (0.041, 0.45), (0.066, 0.2)]:
        freqs = sfx.plate_modes(rng.uniform(1700, 1900), 9, rng, 1.0)
        taus = 0.045 * (freqs[0] / freqs) ** 0.9
        amps = rng.uniform(0.4, 1.0, len(freqs)) * (freqs[0] / freqs) ** 0.9
        place(out, sfx.modal(freqs, taus, amps, 0.35, rng) * 0.22, at, level)
        place(out, sfx.click(0.5, rng, 2000, 9000), at, 0.12 * level)
    wood = sfx.modal(np.array([210, 480, 860]) * rng.uniform(0.95, 1.05, 3), [0.03, 0.018, 0.01],
                     [1.0, 0.5, 0.3], 0.12, rng)
    place(out, wood, 0.0, 0.35)
    out = sfx.lp(sfx.room(out, size=0.3, decay=0.2, mix=0.1, seed=seed), 9000, 2)
    return sfx.fade(sfx.hp(out, 70, 2), 0.0005, 0.05)


SOUNDS = {
    "cow_moo": (cow_moo, -18.0),
    "cow_moo_short": (lambda: cow_moo(302, 1.15, 0.94), -18.0),
    "pig_grunt_a": (pig_grunt_a, -18.0),
    "pig_grunt_b": (pig_grunt_b, -18.0),
    "pig_burp": (pig_burp, -18.0),
    "pig_spit": (pig_spit, -17.5),
    "pig_chew": (pig_chew, -18.5),
    "chicken_squawk": (chicken_squawk, -18.0),
    "chicken_cry": (chicken_cry, -18.0),
    "dish_set": (dish_set, -19.0),
    "chick_peep": (chick_peep, -20.0),
    "chick_happy": (chick_happy, -22.0),
}


if __name__ == "__main__":
    import os
    import sys
    only = set(sys.argv[1:])
    unknown = only - set(SOUNDS)
    if unknown:
        sys.exit("SOUNDS에 없는 이름: " + ", ".join(sorted(unknown)))
    os.makedirs(OUT, exist_ok=True)
    items = []
    for name, (fn, target) in SOUNDS.items():
        if only and name not in only:
            continue
        y = sfx.match_loudness(trim(fn()), target, -2.0)
        sfx.write(OUT + name + ".wav", y)
        print(sfx.report(name, y))
        items.append((name, y))
    for k in range(0, len(items), 5):
        sfx.sheet(f"livestock_sheet_{k // 5}.png", items[k:k + 5])
