"""Small synthesis kit for Sauce IT! sound effects.

Everything is mono float64 at SR. Physical models used:
- bubbles: van den Doel (2005) "Physically based models for liquid sounds":
  p(t) = a sin(2 pi f(t) t) e^(-d t), f(t) = f0 (1 + xi d t), d = 0.13 f0 + 0.0072 f0^1.5
- impacts: modal synthesis (decaying sinusoids) plus a filtered contact pulse
- turbulence: shaped noise with slow random amplitude/filter motion
"""
from contextlib import contextmanager

import numpy as np
from scipy import signal
import soundfile as sf

SR = 44100


def n_of(sec):
    return int(round(sec * SR))


def t_of(n):
    return np.arange(n) / SR


def rng_of(seed):
    return np.random.default_rng(seed)


# ---------------------------------------------------------------- noise
def white(n, rng):
    return rng.standard_normal(n)


def colored(n, rng, slope_db_per_oct=-3.0, lo=20.0, hi=None):
    """Gaussian noise with a power slope (pink = -3 dB/oct, brown = -6)."""
    m = max(n, 2)
    spec = np.fft.rfft(rng.standard_normal(m))
    f = np.fft.rfftfreq(m, 1.0 / SR)
    f[0] = f[1]
    gain = (f / 1000.0) ** (slope_db_per_oct / 6.0206)
    gain[f < lo] *= (f[f < lo] / lo) ** 2
    if hi is not None:
        gain[f > hi] *= (hi / f[f > hi]) ** 4
    x = np.fft.irfft(spec * gain, m)[:n]
    return x / (np.std(x) + 1e-12)


def smooth_random(n, rng, rate_hz, lo=0.0, hi=1.0):
    """Band-limited random control signal in [lo, hi] (cubic-ish interpolation)."""
    pts = max(4, int(n / SR * rate_hz) + 4)
    knots = rng.uniform(0, 1, pts)
    xs = np.linspace(0, n, pts)
    from scipy.interpolate import CubicSpline
    cs = CubicSpline(xs, knots)
    y = np.clip(cs(np.arange(n)), 0, 1)
    return lo + (hi - lo) * y


# ---------------------------------------------------------------- filters
def _sos(kind, f, order=2):
    nyq = SR / 2
    if kind in ("band", "bandpass"):
        lo, hi = f
        hi = min(hi, nyq * 0.98)
        return signal.butter(order, [lo, hi], btype="band", fs=SR, output="sos")
    f = min(f, nyq * 0.98)
    return signal.butter(order, f, btype=kind, fs=SR, output="sos")


def lp(x, f, order=2):
    return signal.sosfilt(_sos("low", f, order), x)


def hp(x, f, order=2):
    return signal.sosfilt(_sos("high", f, order), x)


def bp(x, lo, hi, order=2):
    return signal.sosfilt(_sos("band", (lo, hi), order), x)


def biquad(x, kind, f0, q=0.707, gain_db=0.0):
    """RBJ cookbook biquad: 'peak', 'bp' (0 dB peak), 'lowshelf', 'highshelf', 'notch'."""
    a_ = 10 ** (gain_db / 40)
    w0 = 2 * np.pi * min(f0, SR * 0.49) / SR
    cw, sw = np.cos(w0), np.sin(w0)
    alpha = sw / (2 * q)
    if kind == "peak":
        b = [1 + alpha * a_, -2 * cw, 1 - alpha * a_]
        a = [1 + alpha / a_, -2 * cw, 1 - alpha / a_]
    elif kind == "bp":
        b = [alpha, 0, -alpha]
        a = [1 + alpha, -2 * cw, 1 - alpha]
    elif kind == "notch":
        b = [1, -2 * cw, 1]
        a = [1 + alpha, -2 * cw, 1 - alpha]
    elif kind == "lowshelf":
        sa = 2 * np.sqrt(a_) * alpha
        b = [a_ * ((a_ + 1) - (a_ - 1) * cw + sa), 2 * a_ * ((a_ - 1) - (a_ + 1) * cw),
             a_ * ((a_ + 1) - (a_ - 1) * cw - sa)]
        a = [(a_ + 1) + (a_ - 1) * cw + sa, -2 * ((a_ - 1) + (a_ + 1) * cw),
             (a_ + 1) + (a_ - 1) * cw - sa]
    elif kind == "highshelf":
        sa = 2 * np.sqrt(a_) * alpha
        b = [a_ * ((a_ + 1) + (a_ - 1) * cw + sa), -2 * a_ * ((a_ - 1) + (a_ + 1) * cw),
             a_ * ((a_ + 1) + (a_ - 1) * cw - sa)]
        a = [(a_ + 1) - (a_ - 1) * cw + sa, 2 * ((a_ - 1) - (a_ + 1) * cw),
             (a_ + 1) - (a_ - 1) * cw - sa]
    else:
        raise ValueError(kind)
    return signal.lfilter(np.array(b) / a[0], np.array(a) / a[0], x)


def svf(x, fc, q, mode="bp"):
    """Time-varying TPT state-variable filter. fc may be an array (Hz) per sample."""
    n = len(x)
    fc = np.broadcast_to(np.asarray(fc, dtype=float), (n,))
    g = np.tan(np.pi * np.clip(fc, 10, SR * 0.45) / SR)
    k = 1.0 / q
    a1 = 1.0 / (1.0 + g * (g + k))
    a2 = g * a1
    a3 = g * a2
    ic1 = ic2 = 0.0
    out = np.empty(n)
    xs = x.tolist(); a1l = a1.tolist(); a2l = a2.tolist(); a3l = a3.tolist()
    m = {"lp": 0, "bp": 1, "hp": 2}[mode]
    for i in range(n):
        v0 = xs[i]
        v3 = v0 - ic2
        v1 = a1l[i] * ic1 + a2l[i] * v3
        v2 = ic2 + a2l[i] * ic1 + a3l[i] * v3
        ic1 = 2 * v1 - ic1
        ic2 = 2 * v2 - ic2
        if m == 0:
            out[i] = v2
        elif m == 1:
            out[i] = v1 * k  # unity peak gain band-pass
        else:
            out[i] = v0 - k * v1 - v2
    return out


# ---------------------------------------------------------------- envelopes
def env_ad(n, attack, decay_tau, hold=0.0):
    t = t_of(n)
    e = np.where(t < attack, (t / max(attack, 1e-6)), 1.0)
    after = np.clip(t - attack - hold, 0, None)
    return e * np.exp(-after / decay_tau)


def fade(x, fin=0.002, fout=0.01):
    y = x.copy()
    a, b = n_of(fin), n_of(fout)
    if a > 0:
        y[:a] *= np.sin(np.linspace(0, np.pi / 2, a)) ** 2
    if b > 0:
        y[-b:] *= np.cos(np.linspace(0, np.pi / 2, b)) ** 2
    return y


def place(out, clip, at_sec, gain=1.0):
    i = n_of(at_sec)
    if i >= len(out):
        return out
    if i < 0:
        clip = clip[-i:]
        i = 0
    m = min(len(clip), len(out) - i)
    out[i:i + m] += gain * clip[:m]
    return out


def place_wrap(out, clip, at_sec, gain=1.0):
    """Add clip at a time, wrapping round the end (for seamless loops)."""
    n = len(out)
    i = n_of(at_sec) % n
    idx = (np.arange(len(clip)) + i) % n
    np.add.at(out, idx, gain * clip)
    return out


# ---------------------------------------------------------------- sources
# 거품의 떨림과 터짐 잡음은 한 스크립트 안의 모든 소리가 이 난수 하나를 이어서 쓴다. 그래서 거품을 쓰는
# 소리 하나를 고치면 그 뒤에 만드는 소리의 거품까지 조금씩 달라진다. 고친 소리는 `own_bubbles` 안에서 만든다.
BUBBLE_SEED = 1234
_bubble_rng = np.random.default_rng(BUBBLE_SEED)


@contextmanager
def own_bubbles(seed=BUBBLE_SEED):
    """이 안에서 만드는 거품은 `seed`로 새로 시작한 난수를 쓰고, 공용 난수는 건드리지 않는다(2026-12-14).
    한 소리를 고쳐도 다른 소리가 바뀌지 않게 한다: 그대로인 소리는 다시 만들어도 같은 파일이 나온다."""
    global _bubble_rng
    shared = _bubble_rng
    _bubble_rng = np.random.default_rng(seed)
    try:
        yield
    finally:
        _bubble_rng = shared


def bubble(f0, amp=1.0, xi=0.1, dur=None, damp_scale=1.0, pinch=0.25, rough=0.0):
    """One bubble: rising-pitch damped sine (van den Doel), plus the small broadband
    pinch-off at its birth. `rough` adds a noisy amplitude flutter, which thick
    liquids give a bubble as it squeezes out instead of ringing clean."""
    d = (0.13 * f0 + 0.0072 * f0 ** 1.5) * damp_scale
    if dur is None:
        dur = min(6.0 / d, 0.5)
    n = max(8, n_of(dur))
    t = t_of(n)
    sigma = xi * d
    phase = 2 * np.pi * f0 * (t + 0.5 * sigma * t * t)
    y = np.sin(phase) * np.exp(-d * t)
    if rough > 0:
        flutter = _bubble_rng.standard_normal(n)
        flutter = np.convolve(flutter, np.ones(24) / 24, mode="same")
        y *= 1 + rough * flutter / (np.std(flutter) + 1e-9) * 0.5
    if pinch > 0:
        k = min(len(y), max(6, n_of(0.0012)))
        burst = _bubble_rng.standard_normal(k + 4)
        burst = np.convolve(burst, np.ones(4) / 2.0, mode="valid")[:k] * np.hanning(k)
        y[:k] += pinch * burst
    return amp * y


def bubbles_field(n, rng, rate, f_lo, f_hi, amp_exp=1.2, xi=0.1, damp_scale=1.0,
                  wrap=False, env=None, amp=1.0, rough=0.0, pinch=0.25):
    """Poisson cloud of bubbles; radius distribution ~ power law, small ones quieter."""
    out = np.zeros(n)
    dur = n / SR
    count = rng.poisson(rate * dur)
    for _ in range(count):
        at = rng.uniform(0, dur)
        # log-uniform frequency (radius) draw
        f0 = np.exp(rng.uniform(np.log(f_lo), np.log(f_hi)))
        a = (f_lo / f0) ** (amp_exp * 0.5) * rng.uniform(0.3, 1.0)
        if env is not None:
            a *= env[min(n - 1, n_of(at))]
        b = bubble(f0, a * amp, xi=xi, damp_scale=damp_scale, rough=rough, pinch=pinch)
        if wrap:
            place_wrap(out, b, at)
        else:
            place(out, b, at)
    return out


def click(n_ms=2.0, rng=None, lo=300, hi=9000):
    """Short contact pulse: a few ms of shaped noise."""
    rng = rng or rng_of(0)
    n = max(8, n_of(n_ms / 1000))
    x = rng.standard_normal(n) * np.hanning(n)
    return bp(np.concatenate([x, np.zeros(n_of(0.01))]), lo, hi, 2)


def modal(freqs, taus, amps, dur, rng=None, detune=0.0):
    n = n_of(dur)
    t = t_of(n)
    out = np.zeros(n)
    rng = rng or rng_of(0)
    for f, tau, a in zip(freqs, taus, amps):
        f = f * (1 + detune * rng.uniform(-1, 1))
        ph = rng.uniform(0, 2 * np.pi)
        out += a * np.sin(2 * np.pi * f * t + ph) * np.exp(-t / tau)
    # soften the onset (a struck mode starts in a fraction of a millisecond)
    k = n_of(0.0008)
    out[:k] *= np.linspace(0, 1, k)
    return out


def plate_modes(f1, count, rng, aspect=1.4):
    """Mode frequencies of a thin rectangular plate (simply supported): f ~ m^2 + (n/aspect)^2."""
    fs = []
    for m in range(1, 9):
        for k in range(1, 9):
            fs.append((m * m + (k / aspect) ** 2))
    fs = np.sort(np.array(fs))
    fs = fs / fs[0] * f1
    fs = fs[:count] * (1 + 0.015 * rng.standard_normal(count))
    return fs


BEAM_RATIOS = np.array([1.0, 2.756, 5.404, 8.933, 13.34, 18.64])


def thump(f_start, f_end, tau, dur, glide_tau=0.03):
    """Low body thump: a sine that sags in pitch as it decays."""
    n = n_of(dur)
    t = t_of(n)
    f = f_end + (f_start - f_end) * np.exp(-t / glide_tau)
    ph = 2 * np.pi * np.cumsum(f) / SR
    e = np.exp(-t / tau)
    a = n_of(0.002)
    e[:a] *= np.linspace(0, 1, a)
    return np.sin(ph) * e


def thud(f_corner=180.0, tau=0.02, dur=0.15, rng=None, tone=0.35, f_tone=None):
    """A soft body taking a blow: low-passed noise burst with a little pitched sag,
    not a clean sine (a clean sine reads as a kick drum)."""
    rng = rng or rng_of(0)
    n = n_of(dur)
    t = t_of(n)
    e = np.exp(-t / tau)
    a = n_of(0.0015)
    e[:a] *= np.linspace(0, 1, a)
    noise = sfx_lp_noise(n, rng, f_corner)
    ft = f_tone or f_corner * 0.6
    body = thump(ft * 1.3, ft, tau * 0.8, dur)
    return (noise * e * (1 - tone) + body * tone)


def sfx_lp_noise(n, rng, f):
    x = lp(lp(rng.standard_normal(n), f, 2), f * 1.5, 2)
    return x / (np.std(x) + 1e-12)


def crackle(n, rng, rate, lo, hi, env=None, ping_q=6.0, amp_spread=1.5, wrap=False):
    """Sparse tiny ticks, each a short resonant ping (plastic/skin crinkle, crackle)."""
    out = np.zeros(n)
    dur = n / SR
    count = rng.poisson(rate * dur)
    for _ in range(count):
        at = rng.uniform(0, dur)
        f = np.exp(rng.uniform(np.log(lo), np.log(hi)))
        a = rng.pareto(amp_spread) + 0.2
        a = min(a, 6.0)
        if env is not None:
            a *= env[min(n - 1, n_of(at))]
        tau = ping_q / (np.pi * f)
        m = max(8, n_of(min(5 * tau, 0.03)))
        tt = t_of(m)
        ping = np.sin(2 * np.pi * f * tt + rng.uniform(0, 6.28)) * np.exp(-tt / tau)
        ping[:2] *= [0.3, 0.7]
        if wrap:
            place_wrap(out, a * ping, at)
        else:
            place(out, a * ping, at)
    return out


def pulse_train(n, f_of_t, rng, jitter=0.03, shimmer=0.2, width=0.5):
    """Quasi-periodic pulses (air through liquid, vocal folds, engine firing)."""
    f = np.broadcast_to(np.asarray(f_of_t, dtype=float), (n,))
    out = np.zeros(n)
    pos = 0.0
    while True:
        i = int(pos)
        if i >= n:
            break
        period = SR / max(f[i], 1.0) * (1 + jitter * rng.standard_normal())
        w = max(4, int(period * width))
        shape = np.sin(np.linspace(0, np.pi, w)) ** 2 * (1 + shimmer * rng.standard_normal())
        m = min(w, n - i)
        out[i:i + m] += shape[:m]
        pos += max(period, 4)
    return out - np.convolve(out, np.ones(n_of(0.01)) / n_of(0.01), mode="same")


# ---------------------------------------------------------------- loops / space
def make_loop(x, xfade_sec):
    """Fold the tail onto the head with an equal-power crossfade; length shrinks by xfade."""
    k = n_of(xfade_sec)
    body = x[:-k].copy()
    tail = x[-k:]
    w = np.linspace(0, np.pi / 2, k)
    body[:k] = body[:k] * np.sin(w) + tail * np.cos(w)
    return body


def room(x, size=0.3, decay=0.25, mix=0.15, seed=3, damp=5000):
    """Tiny diffuse tail (exponentially decaying filtered noise convolution)."""
    rng = rng_of(seed)
    n = n_of(decay * 3)
    t = t_of(n)
    ir = rng.standard_normal(n) * np.exp(-t / (decay / 6.9 * 3))
    ir[: n_of(size * 0.01)] = 0
    ir = lp(ir, damp, 2)
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-12
    wet = signal.fftconvolve(x, ir)[: len(x) + n]
    wet = np.concatenate([wet, np.zeros(len(x) + n - len(wet))])
    dry = np.concatenate([x, np.zeros(n)])
    return dry + mix * wet


def soft_clip(x, drive=1.0):
    return np.tanh(drive * x) / np.tanh(drive)


# ---------------------------------------------------------------- loudness
def _k_weight(x):
    fs = SR
    G, Q, fc = 3.99984385397, 0.7071752369554193, 1681.9744509555319
    A = 10 ** (G / 40); w0 = 2 * np.pi * fc / fs; al = np.sin(w0) / (2 * Q); c = np.cos(w0)
    b = [A * ((A + 1) + (A - 1) * c + 2 * np.sqrt(A) * al), -2 * A * ((A - 1) + (A + 1) * c),
         A * ((A + 1) + (A - 1) * c - 2 * np.sqrt(A) * al)]
    a = [(A + 1) - (A - 1) * c + 2 * np.sqrt(A) * al, 2 * ((A - 1) - (A + 1) * c),
         (A + 1) - (A - 1) * c - 2 * np.sqrt(A) * al]
    y = signal.lfilter(np.array(b) / a[0], np.array(a) / a[0], x)
    Q2, fc2 = 0.5003270373253953, 38.13547087613982
    w0 = 2 * np.pi * fc2 / fs; al = np.sin(w0) / (2 * Q2); c = np.cos(w0)
    b = [(1 + c) / 2, -(1 + c), (1 + c) / 2]
    a = [1 + al, -2 * c, 1 - al]
    return signal.lfilter(np.array(b) / a[0], np.array(a) / a[0], y)


def loudness(x, sr=SR):
    """Loudness of the active part: K-weighted, 50 ms windows within 20 dB of the loudest."""
    if sr != SR:
        x = signal.resample_poly(x, SR, sr)
    y = _k_weight(x)
    w = n_of(0.05)
    if len(y) < w:
        y = np.concatenate([y, np.zeros(w - len(y))])
    frames = len(y) // w
    ms = np.array([np.mean(y[i * w:(i + 1) * w] ** 2) for i in range(frames)]) + 1e-12
    top = ms.max()
    sel = ms[ms > top * 0.01]
    return -0.691 + 10 * np.log10(sel.mean())


def peak_db(x):
    return 20 * np.log10(np.max(np.abs(x)) + 1e-12)


def match_loudness(x, target_lufs, ceiling_db=-1.0):
    g = 10 ** ((target_lufs - loudness(x)) / 20)
    y = x * g
    pk = np.max(np.abs(y))
    lim = 10 ** (ceiling_db / 20)
    if pk > lim:
        # gentle limiter: soft-knee tanh on the peaks only
        y = np.where(np.abs(y) > lim * 0.7,
                     np.sign(y) * (lim * 0.7 + (lim * 0.3) * np.tanh((np.abs(y) - lim * 0.7) / (lim * 0.3))),
                     y)
    return y


# ---------------------------------------------------------------- io / checks
def read(path):
    x, sr = sf.read(path, always_2d=False)
    if x.ndim > 1:
        x = x.mean(axis=1)
    return x, sr


def write(path, x, sr=SR):
    x = np.clip(x, -1.0, 1.0)
    sf.write(path, x, sr, subtype="PCM_16")


def report(name, x):
    dc = np.mean(x)
    return (f"{name:28s} {len(x)/SR:6.3f}s peak {peak_db(x):6.1f}dB "
            f"loud {loudness(x):6.1f}LUFS dc {dc:+.4f} "
            f"edges {abs(x[0]):.4f}/{abs(x[-1]):.4f} centroid {centroid(x):5.0f}Hz")


def loop_seam(x):
    """How big the jump at the wrap is, against typical sample-to-sample steps."""
    d = np.abs(np.diff(x))
    return abs(x[0] - x[-1]) / (np.percentile(d, 99) + 1e-12)


def third_octave(x):
    """Long-term level per 1/3 octave band (dB, relative to the loudest band)."""
    centres = 1000 * 2 ** (np.arange(-16, 14) / 3)
    centres = centres[(centres > 30) & (centres < 18000)]
    spec = np.abs(np.fft.rfft(x * np.hanning(len(x)))) ** 2
    f = np.fft.rfftfreq(len(x), 1 / SR)
    levels = []
    for c in centres:
        lo, hi = c / 2 ** (1 / 6), c * 2 ** (1 / 6)
        levels.append(10 * np.log10(spec[(f >= lo) & (f < hi)].sum() + 1e-20))
    levels = np.array(levels)
    return centres, levels - levels.max()


def centroid(x):
    spec = np.abs(np.fft.rfft(x)) ** 2
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return float((f * spec).sum() / (spec.sum() + 1e-20))


def sheet(path, items):
    """Waveform, spectrogram and 1/3-octave balance for each (name, x)."""
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    rows = len(items)
    fig, axes = plt.subplots(rows, 3, figsize=(18, 2.6 * rows), squeeze=False,
                             gridspec_kw={"width_ratios": [3, 4, 2]})
    for r, (name, x) in enumerate(items):
        t = t_of(len(x))
        ax = axes[r][0]
        ax.plot(t, x, lw=0.4)
        ax.set_ylim(-1, 1)
        ax.set_title(f"{name}  {len(x)/SR:.2f}s  pk {peak_db(x):.1f}dB  L {loudness(x):.1f}  "
                     f"centroid {centroid(x):.0f}Hz", fontsize=9)
        ax.tick_params(labelsize=7)
        ax = axes[r][1]
        seg = 256 if len(x) < SR * 0.6 else 1024
        f, tt, S = signal.spectrogram(x, SR, nperseg=seg, noverlap=int(seg * 0.85), scaling="spectrum")
        S = 10 * np.log10(S + 1e-14)
        ax.pcolormesh(tt, f, S, shading="auto", vmin=S.max() - 75, vmax=S.max(), cmap="magma")
        ax.set_yscale("log")
        ax.set_ylim(50, SR / 2)
        ax.tick_params(labelsize=7)
        ax = axes[r][2]
        c, lv = third_octave(x)
        ax.semilogx(c, lv, marker=".")
        ax.set_ylim(-50, 2)
        ax.grid(True, which="both", lw=0.3)
        ax.tick_params(labelsize=7)
    fig.tight_layout()
    fig.savefig(path, dpi=60)
    plt.close(fig)
