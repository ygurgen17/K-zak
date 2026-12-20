"""Oyun seslerini sentezler (telifsiz, tamamen kodla üretilir).

Kullanım: python3 tools/gen_sounds.py  ->  audio/*.wav
"""
import os
import wave

import numpy as np
from scipy import signal

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "audio")
rng = np.random.default_rng(7)


def t(sec):
    return np.arange(int(round(SR * sec))) / SR


def noise(sec):
    return rng.uniform(-1, 1, int(round(SR * sec)))


def lp(x, hz, order=2):
    b, a = signal.butter(order, hz / (SR / 2), "low")
    return signal.lfilter(b, a, x)


def hp(x, hz, order=2):
    b, a = signal.butter(order, hz / (SR / 2), "high")
    return signal.lfilter(b, a, x)


def bp(x, lo, hi, order=2):
    b, a = signal.butter(order, [lo / (SR / 2), hi / (SR / 2)], "band")
    return signal.lfilter(b, a, x)


def env(n, attack, release, curve=2.0):
    e = np.ones(n)
    a = max(1, int(SR * attack))
    r = max(1, int(SR * release))
    e[:a] = np.linspace(0, 1, a)
    e[-r:] *= np.linspace(1, 0, r) ** curve
    return e


def decay(n, sec):
    return np.exp(-np.arange(n) / (SR * sec))


def loopable(x, fade=0.25):
    """Başı ve sonu çapraz geçişle birleştirir (dikişsiz döngü)."""
    f = int(SR * fade)
    head = x[:f].copy()
    x = x[f:].copy()
    ramp = np.linspace(0, 1, f)
    x[-f:] = x[-f:] * (1 - ramp) + head * ramp
    return x


def norm(x, peak=0.9):
    m = np.max(np.abs(x))
    return x / m * peak if m > 0 else x


def save(name, x, peak=0.9):
    x = norm(x, peak)
    data = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


# --- Döngüler -------------------------------------------------------------
def wind():
    n = noise(6.25)
    x = lp(n, 700)
    gust = 0.55 + 0.45 * np.sin(2 * np.pi * t(6.25) * 0.23) * np.sin(2 * np.pi * t(6.25) * 0.11 + 1)
    whistle = bp(noise(6.25), 900, 1300) * 0.25 * (0.5 + 0.5 * np.sin(2 * np.pi * t(6.25) * 0.17))
    return loopable(x * gust + whistle)


def slide():
    x = bp(noise(2.25), 1800, 6500) * 0.7 + lp(noise(2.25), 400) * 0.5
    grain = 0.8 + 0.2 * lp(rng.uniform(-1, 1, len(x)), 30)
    return loopable(x * grain)


def fire():
    base = lp(noise(3.25), 500) * 0.6
    cr = np.zeros(int(round(SR * 3.25)))
    for _ in range(70):
        p = rng.integers(0, len(cr) - 800)
        k = rng.integers(60, 500)
        cr[p:p + k] += hp(rng.uniform(-1, 1, k), 2000) * decay(k, 0.002) * rng.uniform(0.4, 1.0)
    return loopable(base + cr * 1.4)


# --- Tek seferlik ---------------------------------------------------------
def coin():
    a = t(0.09)
    b = t(0.28)
    x1 = np.sin(2 * np.pi * 988 * a) * decay(len(a), 0.05)
    x2 = (np.sin(2 * np.pi * 1319 * b) + 0.3 * np.sin(2 * np.pi * 2638 * b)) * decay(len(b), 0.09)
    return np.concatenate([x1, x2])


def pickup():
    parts = []
    for f in (523, 659, 784, 1047):
        a = t(0.075)
        parts.append((np.sin(2 * np.pi * f * a) + 0.2 * np.sin(4 * np.pi * f * a)) * decay(len(a), 0.06))
    return np.concatenate(parts)


def jump():
    n = noise(0.28)
    return bp(n, 600, 3000) * env(len(n), 0.03, 0.2)


def land():
    a = t(0.35)
    thump = np.sin(2 * np.pi * 70 * a) * decay(len(a), 0.06)
    crunch = bp(noise(0.35), 1500, 5000) * decay(len(a), 0.08)
    return thump * 1.2 + crunch * 0.7


def crash():
    a = t(0.7)
    thump = np.sin(2 * np.pi * 55 * a) * decay(len(a), 0.1)
    crunch = bp(noise(0.7), 800, 5000) * decay(len(a), 0.18)
    return thump * 1.3 + crunch


def howl():
    a = t(2.4)
    f = 420 + 240 * np.sin(np.pi * np.clip(a / 2.4, 0, 1)) ** 0.7 - 80 * (a / 2.4)
    f = f + 6 * np.sin(2 * np.pi * 5.5 * a)
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = np.sin(ph) + 0.35 * np.sin(2 * ph) + 0.12 * np.sin(3 * ph)
    breath = bp(noise(2.4), 500, 2000) * 0.08
    return (x + breath) * env(len(a), 0.35, 0.8)


def bite():
    a = t(0.45)
    growl = lp(noise(0.45), 350) * (0.6 + 0.4 * np.sin(2 * np.pi * 32 * a)) * env(len(a), 0.02, 0.2)
    snap = hp(noise(0.03), 1500) * decay(int(round(SR * 0.03)), 0.006)
    snap = np.pad(snap, (int(round(SR * 0.08)), len(a) - int(round(SR * 0.08)) - len(snap)))
    return growl + snap * 1.5


def roar():
    a = t(1.1)
    f = 110 - 25 * a
    ph = 2 * np.pi * np.cumsum(f) / SR
    tone = np.sign(np.sin(ph)) * 0.3 + np.sin(ph)
    rough = lp(noise(1.1), 900)
    return lp(tone * (0.5 + 0.5 * rough), 1200) * env(len(a), 0.08, 0.5) + rough * 0.4 * env(len(a), 0.08, 0.5)


def dig():
    a = t(0.4)
    crunch = bp(noise(0.4), 500, 4000) * env(len(a), 0.01, 0.3)
    swish = bp(noise(0.4), 2000, 6000) * env(len(a), 0.15, 0.2) * 0.3
    return crunch + swish


def chop():
    a = t(0.35)
    knock = np.sin(2 * np.pi * 180 * a) * decay(len(a), 0.05) + np.sin(2 * np.pi * 420 * a) * decay(len(a), 0.03) * 0.5
    click = hp(noise(0.35), 2500) * decay(len(a), 0.008)
    return knock + click * 0.8


def ignite():
    a = t(0.8)
    flick = hp(noise(0.05), 3000) * decay(int(round(SR * 0.05)), 0.008)
    flick = np.pad(flick, (0, len(a) - len(flick)))
    whoosh = lp(noise(0.8), 900) * env(len(a), 0.25, 0.4)
    return flick * 1.2 + whoosh


def buy():
    a = t(0.5)
    x = (np.sin(2 * np.pi * 1568 * a) + 0.5 * np.sin(2 * np.pi * 2093 * a)) * decay(len(a), 0.15)
    b = t(0.08)
    tick = hp(noise(0.08), 3000) * decay(len(b), 0.01)
    return np.concatenate([tick, x])


def click():
    a = t(0.05)
    return np.sin(2 * np.pi * 1200 * a) * decay(len(a), 0.01)


def eat():
    parts = []
    for i in range(3):
        k = 0.11
        parts.append(bp(noise(k), 700, 3500) * env(int(round(SR * k)), 0.005, 0.08))
        parts.append(np.zeros(int(round(SR * 0.05))))
    return np.concatenate(parts)


def shot():
    a = t(0.6)
    crack = hp(noise(0.6), 1200) * decay(len(a), 0.02)
    boom = lp(noise(0.6), 300) * decay(len(a), 0.12)
    return crack * 1.2 + boom


def bow():
    a = t(0.3)
    twang = np.sin(2 * np.pi * 220 * a * (1 + 0.3 * np.exp(-a * 20))) * decay(len(a), 0.06)
    swish = bp(noise(0.3), 1500, 5000) * env(len(a), 0.02, 0.2) * 0.5
    return twang + swish


def _note(f, dur, kind="pad"):
    a = t(dur)
    if kind == "pad":
        x = np.sin(2 * np.pi * f * a) + 0.4 * np.sin(2 * np.pi * f * 2.003 * a) + 0.25 * np.sin(2 * np.pi * f * 0.5 * a)
        return x * env(len(a), dur * 0.35, dur * 0.45, 1.5)
    if kind == "pluck":
        x = np.sin(2 * np.pi * f * a) + 0.3 * np.sin(2 * np.pi * f * 3 * a)
        return x * decay(len(a), 0.35)
    if kind == "bass":
        x = np.sign(np.sin(2 * np.pi * f * a)) * 0.4 + np.sin(2 * np.pi * f * a)
        return lp(x, 600) * env(len(a), 0.01, 0.1)
    return np.zeros(len(a))


def _mix(track, start, x, gain):
    i = int(round(start * SR))
    j = min(len(track), i + len(x))
    track[i:j] += x[: j - i] * gain


def music_calm():
    # Am - F - C - G, yavaş pad + hafif arp (32 sn döngü)
    bpm_len = 32.0
    tr = np.zeros(int(SR * bpm_len))
    chords = [[220.0, 261.6, 329.6], [174.6, 220.0, 261.6], [130.8, 196.0, 261.6], [196.0, 246.9, 293.7]]
    for ci, ch in enumerate(chords):
        st = ci * 8.0
        for f in ch:
            _mix(tr, st, _note(f, 8.6), 0.22)
        for k in range(16):
            f = ch[k % 3] * 2
            _mix(tr, st + k * 0.5, _note(f, 0.9, "pluck"), 0.10)
    tr = lp(tr, 3000)
    return loopable(np.concatenate([tr, tr[: int(SR * 0.25)]]))


def music_chase():
    # Dm hızlı nabız: bas + gerilim pad (16 sn döngü)
    dur = 16.0
    tr = np.zeros(int(SR * dur))
    roots = [73.4, 73.4, 87.3, 65.4]
    for bi, r in enumerate(roots):
        st = bi * 4.0
        for k in range(16):
            _mix(tr, st + k * 0.25, _note(r, 0.22, "bass"), 0.5)
        for f in (r * 4, r * 4 * 1.189, r * 6):
            _mix(tr, st, _note(f, 4.3), 0.12)
        for k in range(8):
            _mix(tr, st + k * 0.5 + 0.25, hp(noise(0.05), 5000) * decay(int(round(SR * 0.05)), 0.01), 0.25)
    return loopable(np.concatenate([tr, tr[: int(SR * 0.25)]]))


def bark():
    # İki kısa havlama
    out = np.zeros(int(SR * 0.55))
    for st in (0.0, 0.26):
        a = t(0.16)
        f = 520 - 900 * a
        ph = 2 * np.pi * np.cumsum(f) / SR
        x = np.sin(ph) + 0.5 * np.sin(2 * ph) + 0.3 * np.sin(3 * ph)
        x = x + bp(noise(0.16), 600, 2500) * 0.5
        x = x * env(len(a), 0.008, 0.12)
        i = int(SR * st)
        out[i:i + len(x)] += x
    return out


SOUNDS = {
    "wind": wind, "slide": slide, "fire": fire,
    "coin": coin, "pickup": pickup, "jump": jump, "land": land, "crash": crash,
    "howl": howl, "bite": bite, "roar": roar, "dig": dig, "chop": chop,
    "ignite": ignite, "buy": buy, "click": click, "eat": eat, "shot": shot, "bow": bow,
    "music_calm": music_calm, "music_chase": music_chase, "bark": bark,
}

if __name__ == "__main__":
    import sys
    only = sys.argv[1:]
    for name, fn in SOUNDS.items():
        if only and name not in only:
            continue
        save(name, fn())
        print("ok", name)
