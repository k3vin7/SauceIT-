"""Source-filter voice pieces: glottal source, formant shaping (STFT), breath."""
import numpy as np
from scipy import signal
import sfx
from sfx import SR, n_of, t_of

# Spanish vowels (La Tomatina is in Buñol), adult male formants F1..F3 in Hz.
VOWELS = {
    "a": (730, 1250, 2600, 3500, 4500),
    "e": (460, 1850, 2550, 3550, 4500),
    "i": (300, 2250, 2950, 3700, 4600),
    "o": (500, 900, 2450, 3450, 4400),
    "u": (330, 760, 2350, 3400, 4400),
}
BANDWIDTHS = (90, 110, 160, 250, 320)


def glottal(n, f0, rng, oq=0.62, skew=0.7, jitter=0.012, shimmer=0.06, breath=0.06):
    """Radiated glottal flow derivative (Rosenberg pulse) following f0 (Hz, array)."""
    f0 = np.broadcast_to(np.asarray(f0, float), (n,)).copy()
    f0 *= 1 + jitter * sfx.smooth_random(n, rng, 35, -1, 1)
    phase = np.cumsum(f0) / SR
    p = phase % 1.0
    rise = oq * skew
    g = np.where(p < rise, 0.5 * (1 - np.cos(np.pi * p / rise)),
                 np.where(p < oq, np.cos(0.5 * np.pi * (p - rise) / (oq - rise)), 0.0))
    cyc = np.floor(phase).astype(int)
    amps = np.clip(1 + shimmer * rng.standard_normal(cyc.max() + 2), 0.3, 2.0)
    g = g * amps[cyc]
    d = np.diff(g, prepend=0.0)
    d /= np.std(d) + 1e-12
    noise = sfx.hp(rng.standard_normal(n), 700) * (0.35 + 0.65 * (p < oq))
    return d + breath * noise / (np.std(noise) + 1e-12)


def formant_gain(freqs, F, B):
    H = np.ones_like(freqs)
    for fk, bk in zip(F, B):
        H = H * (fk * fk) / np.sqrt((fk * fk - freqs * freqs) ** 2 + (bk * freqs) ** 2 + 1e-9)
    return H


def shape(x, F_frames, B_frames, nper=1024, hop=256, extra=None):
    """Apply time-varying formants. F_frames/B_frames: (frames, K) sampled at the
    STFT frame times (use frame_times(len(x)))."""
    f, tt, Z = signal.stft(x, SR, nperseg=nper, noverlap=nper - hop)
    frames = Z.shape[1]
    F = np.asarray(F_frames)[:frames]
    B = np.asarray(B_frames)[:frames]
    H = np.ones((frames, len(f)))
    for k in range(F.shape[1]):
        fk = F[:, k:k + 1]
        bk = B[:, k:k + 1]
        H *= (fk * fk) / np.sqrt((fk * fk - f[None, :] ** 2) ** 2 + (bk * f[None, :]) ** 2 + 1e-9)
    if extra is not None:
        H *= extra(f)[None, :]
    Z = Z * H.T
    _, y = signal.istft(Z, SR, nperseg=nper, noverlap=nper - hop)
    y = y[:len(x)]
    if len(y) < len(x):
        y = np.concatenate([y, np.zeros(len(x) - len(y))])
    return y


def frame_times(n, nper=1024, hop=256):
    # scipy.signal.stft pads nper//2 each side by default: frame j is centred at j*hop
    frames = n // hop + 2
    return np.arange(frames) * hop / SR


def track(times, points):
    """points: list of (time, value tuple); returns (frames, K) linearly interpolated."""
    pts_t = np.array([p[0] for p in points])
    vals = np.array([p[1] for p in points], float)
    out = np.empty((len(times), vals.shape[1]))
    for k in range(vals.shape[1]):
        out[:, k] = np.interp(times, pts_t, vals[:, k])
    return out
