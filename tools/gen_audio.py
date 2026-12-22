#!/usr/bin/env python3
"""Generates all game sounds procedurally (no copyrighted samples). Run from the repo root: python3 tools/gen_audio.py"""
import numpy as np, wave, os

SR = 22050
rng = np.random.default_rng(7)
os.makedirs("audio", exist_ok=True)


def save(name, x, peak=0.85):
    x = np.asarray(x, dtype=np.float64)
    y = np.int16(np.clip(x / (np.max(np.abs(x)) + 1e-9) * peak, -1, 1) * 32767)
    with wave.open(f"audio/{name}.wav", "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(y.tobytes())
    print(f"{name}.wav  {len(y) / SR:.1f}s  {os.path.getsize(f'audio/{name}.wav') // 1024} KB")


def tt(sec):
    return np.arange(int(SR * sec)) / SR


def band_noise(n, lo, hi):
    """Periodic band-limited noise (FFT), loops seamlessly."""
    spec = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / SR)
    spec[(f < lo) | (f > hi)] = 0
    x = np.fft.irfft(spec, n)
    return x / (np.max(np.abs(x)) + 1e-9)


def buzz(t, f, harm=(1, 3, 5, 7, 9)):
    return sum(np.sin(2 * np.pi * f * k * t) / k for k in harm)


# ---------- horns (integer cycles per second -> seamless loops) ----------
t = tt(1.0)
car = (buzz(t, 400) + buzz(t, 500)) * (1 + 0.2 * np.sin(2 * np.pi * 100 * t))
save("horn_car", car)
bike = (buzz(t, 720, (1, 2, 3, 5)) + 0.7 * buzz(t, 960, (1, 2, 3))) * (1 + 0.15 * np.sin(2 * np.pi * 60 * t))
save("horn_bike", bike, 0.8)

# ---------- engine (2 s loop; pitch is changed in-game) ----------
t = tt(2.0)
eng = sum(np.sin(2 * np.pi * 45 * k * t + rng.uniform(0, 6.28)) / (k ** 0.9) for k in range(1, 14))
eng *= 1 + 0.5 * np.sin(2 * np.pi * 22.5 * t)
eng += 0.5 * band_noise(len(t), 60, 700)
eng = np.tanh(1.5 * eng / np.max(np.abs(eng)))
save("engine", eng, 0.7)

# ---------- formant voices (additive synthesis) ----------
VOW = {"a": (750, 1200, 2500), "e": (450, 1900, 2600), "i": (300, 2300, 3000), "o": (500, 900, 2500), "u": (320, 800, 2400)}


def voice(dur, f0a, f0b, va, vb, nharm=30, bw=130):
    n = int(SR * dur)
    t = np.arange(n) / SR
    f0 = np.linspace(f0a, f0b, n) * (1 + 0.012 * np.sin(2 * np.pi * 5.5 * t))
    ph = 2 * np.pi * np.cumsum(f0) / SR
    F = [np.linspace(a, b, n) for a, b in zip(VOW[va], VOW[vb])]
    out = np.zeros(n)
    for h in range(1, nharm + 1):
        fh = h * f0
        amp = sum(g * np.exp(-((fh - Fi) / bw) ** 2) for Fi, g in zip(F, (1.0, 0.7, 0.3)))
        out += amp * np.sin(h * ph) * (fh < SR * 0.45)
    out += 0.05 * rng.standard_normal(n) * np.exp(-((np.arange(n) / n - 0.5) ** 2) * 20)  # breath
    env = np.minimum(1, np.minimum(t / 0.04, (dur - t) / 0.07))
    return out * env / (np.max(np.abs(out)) + 1e-9)


def speaker_f0():
    r = rng.random()
    return rng.uniform(95, 140) if r < 0.5 else (rng.uniform(180, 250) if r < 0.85 else rng.uniform(270, 340))


def utterance(f0):
    parts = []
    for _ in range(rng.integers(2, 5)):
        va, vb = rng.choice(list(VOW), 2)
        d = rng.uniform(0.14, 0.26)
        fa = f0 * rng.uniform(0.9, 1.1)
        parts.append(voice(d, fa, fa * rng.uniform(0.85, 1.2), va, vb))
        parts.append(np.zeros(int(SR * rng.uniform(0.01, 0.07))))
    return np.concatenate(parts)


def call(f0, long=False):
    """Vendor shout, e.g. 'aa-loo le-lo'."""
    seq = [("a", "a", 1.0), ("o", "u", 0.95), ("e", "e", 1.1), ("o", "o", 0.9)] if not long else [("a", "o", 1.0)]
    parts = []
    for va, vb, k in seq:
        d = 0.24 if not long else 1.1
        parts.append(voice(d, f0 * k * (1.0 if not long else 1.25), f0 * k * (1.18 if not long else 0.8), va, vb))
        parts.append(np.zeros(int(SR * 0.03)))
    return np.concatenate(parts)


def honk_two(f1, f2, dur):
    t = tt(dur)
    x = (buzz(t, f1, (1, 3, 5)) + buzz(t, f2, (1, 3, 5))) * np.minimum(1, np.minimum(t / 0.01, (dur - t) / 0.03))
    return x / np.max(np.abs(x))


def honk_bike(f, dur):
    t = tt(dur)
    x = buzz(t, f, (1, 2, 3)) * np.minimum(1, np.minimum(t / 0.008, (dur - t) / 0.02))
    return x / np.max(np.abs(x))


def rubber_horn(f):
    t = tt(0.28)
    x = np.sin(2 * np.pi * f * t * (1 + 0.15 * np.exp(-t * 20))) * np.exp(-t * 7)
    return x + 0.4 * np.sin(2 * np.pi * 2 * f * t) * np.exp(-t * 9)


# ---------- market ambience (14 s loop) ----------
L = 14.0
N = int(SR * L)
XF = int(SR * 0.6)
mix = np.zeros(N + XF)


def put(sig, at, amp):
    a = int(at * SR)
    b = min(len(mix), a + len(sig))
    if b > a:
        mix[a:b] += sig[: b - a] * amp


for _ in range(110):                       # babble of many people talking
    put(utterance(speaker_f0()), rng.uniform(0, L), rng.uniform(0.05, 0.14))
for k in range(9):                         # vendors calling out
    put(call(rng.uniform(120, 190), long=(k % 3 == 2)), rng.uniform(0.5, L - 2.0), rng.uniform(0.28, 0.42))
for _ in range(16):                        # far-away horns of all kinds
    kind = rng.integers(0, 4)
    at, amp = rng.uniform(0, L - 1), rng.uniform(0.10, 0.26)
    if kind == 0:
        b = rng.uniform(340, 520)
        put(honk_two(b, b * 1.26, rng.uniform(0.15, 0.6)), at, amp)
    elif kind == 1:
        b = rng.uniform(220, 290)
        put(honk_two(b, b * 1.25, rng.uniform(0.4, 0.9)), at, amp * 1.2)
    elif kind == 2:
        f = rng.uniform(700, 950)
        put(honk_bike(f, 0.11), at, amp)
        put(honk_bike(f, 0.11), at + 0.18, amp)
    else:
        put(rubber_horn(rng.uniform(380, 480)), at, amp)
        put(rubber_horn(rng.uniform(380, 480)), at + 0.3, amp)
mix[:N] += 0.10 * band_noise(N, 150, 2600)           # crowd hiss
mix[:N] += 0.30 * band_noise(N, 35, 180)             # traffic rumble
# make it loop: cross-fade the tail into the head
body = mix[:N].copy()
tail = mix[N:N + XF]
fade = np.linspace(0, 1, XF)
body[:XF] = body[:XF] * np.sqrt(fade) + tail * np.sqrt(1 - fade)
save("market", body, 0.8)

# ---------- accident thud + gasp ----------
t = tt(0.7)
thud = np.sin(2 * np.pi * 55 * t) * np.exp(-t * 9) + 0.8 * band_noise(len(t), 40, 600) * np.exp(-t * 14)
gasp = np.zeros_like(t)
g = voice(0.42, 360, 230, "a", "o")
gasp[int(0.03 * SR): int(0.03 * SR) + len(g)] = g * 0.45
save("thud", thud / np.max(np.abs(thud)) * 0.9 + gasp, 0.9)
