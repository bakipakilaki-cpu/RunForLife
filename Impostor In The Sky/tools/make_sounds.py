#!/usr/bin/env python3
"""Makes every sound and the music of Impostor In The Sky from nothing: no recordings, no downloads, nothing to pay.

Uses the sound maths of Run For Life I (tools/make_audio.py) and ffmpeg.
Short sounds -> assets/sound/<name>.wav, loops and music -> assets/sound/<name>.ogg

    python3 tools/make_sounds.py              # everything
    python3 tools/make_sounds.py bell menu    # only these
"""
import math, os, random, subprocess, sys
from multiprocessing import Pool

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(HERE)), "Run For Life I", "tools"))
import make_audio as A
from make_audio import (SR, TAU, n_of, zeros, noise, mix_in, scale, mul, env_ad, env_asr, env_bell, lp, hp, bp, bp_sweep, lpq,
                        lpq_sweep, lp_sweep, osc, thump, crackle, metal, whoosh, norm, dist, glide, lin, rnd)

A.OUT = os.path.join(os.path.dirname(HERE), "assets", "sound")
exp, sin = math.exp, math.sin
LR = 32000                              # loops and music


def join(d, *parts):
    """[(sound, second, loudness), ...] in one sound of d seconds."""
    out = zeros(n_of(d))
    for x, at, g in parts:
        mix_in(out, x, int(at * SR), g)
    return out


def burst(d, f, q, a, dec):             # a short piece of colored noise
    n = n_of(d)
    return mul(bp(noise(n), f, q), env_ad(n, a, dec))


def tones(d, f, parts, a=0.003, sr=SR):  # parts: (times f, loudness, seconds until quiet)
    n = n_of(d, sr)
    out = zeros(n)
    for r, g, dec in parts:
        w, ph, k, v = TAU * f * r / sr, rnd() * TAU, exp(-1.0 / (dec * sr)), g
        for i in range(n):
            out[i] += v * sin(w * i + ph)
            v *= k
    na, end = int(a * sr), int(n * 0.35)
    for i in range(min(na, n)):
        out[i] *= i / na
    for i in range(end):                 # never stops suddenly
        out[n - 1 - i] *= (i / end) ** 1.5
    return out


def pluck(d, f, sr=SR, soft=0.5, ring=0.996):
    """A plucked string (Karplus and Strong)."""
    n, p = n_of(d, sr), sr / f - 0.5     # the soft filter below takes half a step itself
    size = int(p)
    frac = p - size
    line = lp(noise(size + 1), 900 + 5200 * (1 - soft), sr)
    m = sum(line) / len(line)
    line = [v - m for v in line]
    out = zeros(n)
    prev = 0.0
    for i in range(n):
        k = i % (size + 1)
        a, b = line[k], line[(k + 1) % (size + 1)]
        v = a * frac + b * (1 - frac)
        line[k] = ring * (0.5 * v + 0.5 * prev)
        prev = v
        out[i] = v
    return mul(norm(out), env_ad(n, 0.001, d * 0.45, sr))


# ------------------------------------------------------------------ steps
def step_stone():
    f = random.uniform(0.9, 1.12)
    heel = join(0.2, (thump(0.12, 150 * f, 70, 0.012, 0.022), 0, 0.9), (burst(0.05, 1500 * f, 0.7, 0.0008, 0.010), 0, 1.6))
    toe = burst(0.08, 2300 * f, 0.6, 0.002, 0.016)
    grit = mul(hp(crackle(n_of(0.13), 0.02), 1800), env_ad(n_of(0.13), 0.01, 0.035))
    return join(0.26, (lp(heel, 4200), 0, 1.0), (toe, random.uniform(0.045, 0.07), 0.55), (grit, 0.02, 0.35))


def step_wood():
    f = random.uniform(0.88, 1.14)
    knock = tones(0.24, 172 * f, ((1, 1.0, 0.035), (1.58, 0.6, 0.026), (2.41, 0.35, 0.018), (4.1, 0.15, 0.010)), 0.001)
    return join(0.3, (knock, 0, 1.0), (burst(0.05, 900 * f, 0.7, 0.001, 0.012), 0, 1.1), (scale(knock, 0.45), random.uniform(0.05, 0.075), 0.7),
                (burst(0.06, 1900, 0.6, 0.002, 0.014), 0.055, 0.35))


# ------------------------------------------------------------------ the town
def strike(d=6.0, f=392.0, g=1.0):
    """A bronze bell: hum, prime, a minor third, fifth and octave, each with its own slow beat."""
    p = []
    for r, v, dec in ((0.5, 0.55, 3.6), (1, 0.7, 2.6), (1.19, 0.6, 1.9), (1.5, 0.3, 1.3), (2, 1.0, 1.5), (2.52, 0.35, 0.8), (3.01, 0.42, 0.6), (4.07, 0.32, 0.38), (5.32, 0.2, 0.22), (6.9, 0.12, 0.12)):
        p += [(r * 0.9992, v * 0.6, dec), (r * 1.0011, v * 0.4, dec)]
    return join(d, (tones(d, f, p, 0.0015), 0, g), (burst(0.06, 2600, 0.6, 0.0005, 0.008), 0, 1.2 * g))


def bell():
    return join(7.0, (strike(), 0, 1.0), (strike(5.6), 1.15, 0.85))


def alarm():                            # somebody found a scarf: quick strokes of the same bell
    s = strike(3.4, 440.0)
    return join(4.6, *[(s, 0.27 * i, 0.9 - 0.06 * i) for i in range(5)])


def thunder(d=6.5, near=1.0):
    n = n_of(d)
    env = zeros(n)
    t = 0.05
    while t < d * 0.72:                 # many claps, one after the other
        a, dec, g = int(t * SR), random.uniform(0.12, 0.7), random.uniform(0.25, 1.0) * exp(-t / (d * 0.34))
        k, v = exp(-1.0 / (dec * SR)), g
        for i in range(a, min(n, a + int(dec * 5 * SR))):
            env[i] += v * min(1.0, (i - a) / 700.0)
            v *= k
        t += random.uniform(0.08, 0.55)
    low = mul(lp(lp(noise(n), 170), 260), env)
    mid = mul(lp_sweep(noise(n), lambda s: 260 + 2600 * near * exp(-s / 0.35)), env)
    crack = mul(hp(crackle(n, 0.05), 900), env_ad(n, 0.002, 0.10))
    return dist(join(d, (norm(low), 0, 1.0), (norm(mid), 0, 0.55), (crack, 0.04, 0.45 * near)), 1.6)


def gust(d=2.6):
    n = n_of(d)
    x = bp_sweep(noise(n), lambda t: 260 + 620 * sin(math.pi * min(1.0, t / d)) ** 2, 1.1)
    y = bp_sweep(noise(n), lambda t: 700 + 900 * sin(math.pi * min(1.0, t / d)) ** 2, 5.0)
    return mul(join(d, (norm(x), 0, 1.0), (norm(y), 0, 0.22)), env_bell(n, 1.5))


def storm_comes():
    return join(7.0, (gust(3.6), 0, 0.8), (norm(thunder(5.6)), 0.8, 1.0))


def puff():                             # a player turns into a cloud: soft air, a little sparkle, nothing scary
    n = n_of(0.9)
    air = mul(lp_sweep(noise(n), lambda t: 500 + 3800 * exp(-t / 0.16)), env_ad(n, 0.012, 0.17))
    return join(1.2, (norm(air), 0, 1.0), (thump(0.4, 210, 60, 0.05, 0.09), 0, 0.7), (tones(0.9, 1320, ((1, 0.5, 0.18), (1.5, 0.3, 0.14), (2.01, 0.2, 0.10)), 0.02), 0.07, 0.12))


def caught():
    return join(2.4, (gust(1.5), 0, 0.7), (norm(puff()), 0.35, 1.0), (tones(1.8, 220, ((1, 0.6, 0.6), (1.189, 0.5, 0.6), (1.498, 0.3, 0.5)), 0.05), 0.35, 0.18))


def engine_beat(sr=SR):                 # one push of the big engine
    n = n_of(0.42, sr)
    return mix_in(mix_in(mul(osc(n, glide(92, 46, 0.03), "sin", sr), env_ad(n, 0.004, 0.10, sr)), mul(bp(noise(n), 420, 0.8, sr), env_ad(n, 0.01, 0.06, sr)), 0, 0.9),
                  mul(hp(noise(n), 2600, sr), env_ad(n, 0.05, 0.05, sr)), int(0.10 * sr), 0.10)


def engine_stop():
    b = norm(engine_beat())
    parts, t, gap, g = [], 0.0, 0.17, 1.0
    while gap < 0.75:                   # slower and slower
        parts.append((b, t, g))
        t += gap
        gap *= 1.2
        g *= 0.9
    hiss = mul(bp(noise(n_of(2.0)), 3300, 0.7), env_ad(n_of(2.0), 0.08, 0.5))
    clank = metal(0.9, (310, 497, 823, 1310), 0.22)
    return join(5.2, *parts, (norm(clank), t - 0.1, 0.6), (norm(hiss), t + 0.05, 0.4))


def engine_start():
    b = norm(engine_beat())
    parts, t, gap, g = [], 0.35, 0.5, 0.4
    while t < 3.2:
        parts.append((b, t, g))
        t += gap
        gap = max(0.16, gap * 0.84)
        g = min(1.0, g * 1.12)
    ratchet = join(0.4, *[(burst(0.03, 2100, 1.5, 0.0005, 0.006), 0.05 * i, 1.0) for i in range(7)])
    return join(3.7, (norm(ratchet), 0, 0.45), *parts)


def gate(close):
    chain = join(0.95, *[(metal(0.14, (random.uniform(1500, 2100), random.uniform(2500, 3500), random.uniform(4200, 5200)), 0.03, transient=0.5), 0.055 * i + random.uniform(0, 0.02), random.uniform(0.35, 0.8)) for i in range(15)])
    slam = join(1.1, (metal(1.1, (118, 187, 263, 431, 702), 0.26), 0, 1.0), (thump(0.5, 120, 48, 0.03, 0.12), 0, 1.4), (burst(0.1, 900, 0.6, 0.001, 0.02), 0, 1.2))
    return join(2.2, (norm(chain), 0, 0.5), (norm(slam), 0.85, 1.0)) if close else join(1.9, (scale(norm(slam), 0.55), 0, 1.0), (norm(chain[::-1]), 0.12, 0.6))


def groan():                            # the town sinks: old wood and iron under a big weight
    d = 3.2
    n = n_of(d)
    f = lambda t: 62 + 16 * sin(1.9 * t) + 7 * sin(5.3 * t + 1)
    src = osc(n, f, "saw")
    grain = lp([1.0 if rnd() < 0.006 else 0.0 for _ in range(n)], 220)
    x = mul(src, [0.25 + 9.0 * v for v in grain])
    y = join(d, (norm(bp(x, 210, 3)), 0, 1.0), (norm(bp(x, 540, 5)), 0, 0.6), (norm(bp(x, 1150, 6)), 0, 0.25))
    return mul(y, env_bell(n, 1.2))


def slide():                            # the ghost wind pushes a box
    n = n_of(1.1)
    return join(1.5, (mul(norm(bp(mul(noise(n), [0.5 + 0.5 * abs(sin(TAU * 13 * i / SR)) for i in range(n)]), 480, 0.8)), env_bell(n, 0.8)), 0.1, 1.0), (norm(gust(1.3)), 0, 0.6))


def balloon():                          # the balloon goes up: a burner, then air
    n = n_of(1.7)
    fire = mul(lp(noise(n), 900), [min(1.0, i / 3500) * (0.75 + 0.25 * sin(TAU * 21 * i / SR)) * (1 if i < n * 0.72 else max(0.0, 1 - (i - n * 0.72) / (n * 0.2))) for i in range(n)])
    up = tones(2.2, 392, ((1, 0.5, 0.9), (1.5, 0.35, 0.8), (2, 0.25, 0.6)), 0.12)
    return join(3.6, (norm(fire), 0, 1.0), (norm(gust(2.2)), 1.2, 0.45), (norm(up), 1.35, 0.16))


def bird():
    parts, t = [], 0.0
    for _ in range(random.randint(3, 6)):
        d, f = random.uniform(0.06, 0.13), random.uniform(2700, 3900)
        n = n_of(d)
        parts.append((mul(osc(n, lin(f, f * random.uniform(0.72, 1.3), d)), env_bell(n, 1.3)), t, random.uniform(0.5, 1.0)))
        t += d + random.uniform(0.03, 0.12)
    return join(t + 0.1, *parts)


# ------------------------------------------------------------------ small jobs
def valve():
    n = n_of(0.5)
    squeak = mul(bp(mul(osc(n, lambda t: 640 + 130 * sin(9 * t), "saw"), [0.6 + 0.4 * sin(TAU * 38 * i / SR) for i in range(n)]), 1500, 3), env_bell(n, 1.0))
    return join(0.8, (norm(squeak), 0, 0.35), (norm(metal(0.4, (520, 911, 1433), 0.08)), 0.36, 0.9))


def flap():
    return join(0.55, *[(burst(0.16, random.uniform(420, 900), 0.7, 0.004, 0.035), 0.075 * i + random.uniform(0, 0.02), 1.0 - 0.13 * i) for i in range(5)])


def spark():
    n = n_of(0.35)
    x = mul(hp(crackle(n, 0.10), 2200), env_ad(n, 0.001, 0.07))
    hum = mul(osc(n, 100, "saw"), env_ad(n, 0.002, 0.05))
    return join(0.4, (norm(x), 0, 1.0), (norm(bp(hum, 900, 1)), 0, 0.5), (norm(metal(0.2, (1900, 3100), 0.03)), 0, 0.4))


def shovel():
    n = n_of(0.4)
    scrape = mul(bp_sweep(mul(noise(n), [0.4 + 0.6 * rnd() for _ in range(n)]), lin(1500, 3000, 0.35), 0.9), env_bell(n, 1.0))
    coal = join(0.6, *[(burst(0.05, random.uniform(500, 1600), 1.2, 0.001, 0.010), random.uniform(0, 0.28), random.uniform(0.4, 1.0)) for _ in range(16)])
    fire = mul(lp(noise(n_of(0.9)), 420), env_ad(n_of(0.9), 0.08, 0.2))
    return join(1.3, (norm(scrape), 0, 0.5), (norm(coal), 0.26, 0.9), (norm(fire), 0.42, 0.7))


def wipe():
    n = n_of(0.3)
    cloth = mul(bp(noise(n), 2400, 0.8), env_bell(n, 1.0))
    glass = mul(osc(n, lin(1250, 1720, 0.3)), env_bell(n, 2.0))
    return join(0.32, (norm(cloth), 0, 0.8), (norm(glass), 0, 0.14))


def rope():
    n = n_of(0.26)
    x = mul(bp(mul(crackle(n, 0.12), env_bell(n, 0.8)), 950, 1.2), env_bell(n, 0.8))
    return join(0.34, (norm(x), 0, 0.9), (thump(0.2, 130, 75, 0.02, 0.03), 0.16, 0.8))


def good():
    return join(0.5, (tones(0.45, 1174.7, ((1, 1.0, 0.10), (2.76, 0.25, 0.04)), 0.002), 0, 1.0))


def bad():
    return join(0.4, (lp(tones(0.3, 185, ((1, 1.0, 0.08), (1.06, 0.8, 0.08), (2, 0.4, 0.04)), 0.004), 1600), 0, 1.0), (burst(0.04, 500, 0.8, 0.001, 0.01), 0, 0.8))


def job_done():
    return join(1.5, *[(tones(1.2, f, ((1, 1.0, 0.35), (2.0, 0.35, 0.18), (3.01, 0.15, 0.08)), 0.003), 0.10 * i, 0.7) for i, f in enumerate((587.3, 740.0, 880.0))])


# ------------------------------------------------------------------ menus and meetings
def click():                            # a brass switch on a wooden board
    return join(0.12, (burst(0.02, 3000, 0.9, 0.0004, 0.0035), 0, 1.0), (tones(0.09, 330, ((1, 1.0, 0.014), (2.3, 0.4, 0.008)), 0.001), 0.004, 0.8))


def move():
    return join(0.06, (tones(0.05, 720, ((1, 1.0, 0.007), (2.1, 0.3, 0.004)), 0.001), 0, 1.0))


def no():
    return join(0.4, (scale(bad(), 0.8), 0, 1.0), (bad(), 0.12, 1.0))


def say():
    return join(0.2, (tones(0.14, 880, ((1, 1.0, 0.03), (1.5, 0.4, 0.02)), 0.004), 0, 0.8), (burst(0.03, 1400, 0.8, 0.001, 0.006), 0, 0.4))


def stamp():
    return join(0.4, (thump(0.25, 170, 70, 0.012, 0.04), 0, 1.0), (burst(0.08, 750, 0.7, 0.001, 0.014), 0, 1.4), (burst(0.12, 2600, 0.6, 0.002, 0.02), 0.03, 0.3))


def tick():
    return join(0.1, (tones(0.08, 1900, ((1, 1.0, 0.006), (1.7, 0.6, 0.004)), 0.0005), 0, 1.0), (burst(0.02, 4200, 1.0, 0.0003, 0.003), 0, 0.7))


def chord(notes, gap, d, soft=0.4):
    return join(d, *[(pluck(d - gap * i, 440 * 2 ** ((m - 69) / 12), soft=soft), gap * i, 0.75) for i, m in enumerate(notes)])


def reveal():                           # the same for everybody, so nobody hears who the Impostor is
    return join(4.4, (norm(gust(2.4)), 0, 0.4), (norm(chord((50, 57, 62, 65, 69), 0.11, 3.6)), 0.7, 0.9), (strike(3.4, 293.7), 0.7, 0.10))


def win():
    p = [(tones(2.4, 440 * 2 ** ((m - 69) / 12), ((1, 1.0, 0.7), (2, 0.4, 0.35), (3.01, 0.15, 0.15)), 0.004), t, 0.35) for m, t in ((74, 0.0), (78, 0.16), (81, 0.32), (86, 0.5), (90, 0.95))]
    return join(5.0, (norm(chord((50, 57, 62, 66, 69, 74), 0.05, 4.4)), 0.5, 0.9), (norm(chord((50, 57, 62, 66), 0.03, 1.0)), 0, 0.5), *p)


def lose():
    return join(5.6, (norm(chord((50, 57, 62, 65), 0.16, 2.6, 0.6)), 0, 0.8), (norm(chord((46, 53, 58, 62), 0.16, 2.6, 0.6)), 1.25, 0.8), (norm(chord((38, 45, 50, 53), 0.18, 2.9, 0.7)), 2.5, 1.0), (norm(thunder(3.4, 0.3)), 2.0, 0.35))


# ------------------------------------------------------------------ loops: the end flows into the beginning
def ring(make, d, over=2.0, sr=LR):
    """make(seconds) -> [left, right]. The last piece fades into the first one."""
    n, k = n_of(d, sr), n_of(over, sr)
    out = []
    for c in make(d + over):
        x = c[:n]
        for i in range(k):
            a = i / k
            x[i] = c[i] * math.sqrt(a) + c[n + i] * math.sqrt(1 - a)
        out.append(x)
    return out


def slow(n, sr, seed, lo, hi, per):     # a value that wanders between lo and hi
    r = random.Random(seed)
    pts = [r.uniform(lo, hi) for _ in range(int(n / sr / per) + 3)]
    def at(t):
        k = t / per
        i = int(k)
        s = k - i
        s = s * s * (3 - 2 * s)
        return pts[i] * (1 - s) + pts[i + 1] * s
    return at


def l_wind():
    def make(d):
        out = []
        for c in range(2):
            n = n_of(d, LR)
            f, g, w = slow(n, LR, 11 + c, 240, 620, 2.6), slow(n, LR, 21 + c, 0.35, 1.0, 3.1), slow(n, LR, 31 + c, 0.0, 1.0, 4.3)
            low = lp(noise(n), 260, LR)
            mid = bp_sweep(noise(n), f, 0.9, LR)
            whis = bp_sweep(noise(n), lambda t: 780 + f(t) * 0.8, 9.0, LR)
            out.append(_mix3(low, mid, whis, g, w))
        return out
    return ring(make, 26.0)


def _mix3(low, mid, high, g, w, a=0.5, b=1.0, c=0.35):
    low, mid, high = norm(low), norm(mid), norm(high)
    out = zeros(len(low))
    for s in range(0, len(low), 64):
        gg, ww = g(s / LR), w(s / LR)
        for i in range(s, min(s + 64, len(low))):
            out[i] = low[i] * a + mid[i] * b * gg + high[i] * c * ww
    return out


def l_storm():
    def make(d):
        out = []
        for c in range(2):
            n = n_of(d, LR)
            f, g, w = slow(n, LR, 41 + c, 330, 980, 1.5), slow(n, LR, 51 + c, 0.45, 1.0, 1.7), slow(n, LR, 61 + c, 0.2, 1.0, 2.2)
            low = lp(lp(noise(n), 130, LR), 200, LR)
            mid = bp_sweep(noise(n), f, 1.0, LR)
            whis = bp_sweep(noise(n), lambda t: 900 + f(t), 8.0, LR)
            x = _mix3(low, mid, whis, g, w, 0.8, 1.0, 0.5)
            rain = norm(hp(lp(noise(n), 6500, LR), 1900, LR))
            drops = norm(bp(crackle(n, 0.004, LR), 3400, 1.2, LR))
            out.append([a + r * 0.22 + p * 0.3 for a, r, p in zip(x, rain, drops)])
        return out
    return ring(make, 22.0)


def l_engine():
    d, gap = 5.44, 0.17                 # 32 pushes
    n = n_of(d, LR)
    b = norm(engine_beat(LR))
    out = zeros(n)
    for i in range(32):
        mix_in(out, b, int(i * gap * LR), (1.0, 0.72, 0.85, 0.66)[i % 4], wrap=True)
    hum = [0.10 * sin(TAU * round(52 * d) / d * i / LR) + 0.05 * sin(TAU * round(104 * d) / d * i / LR) for i in range(n)]
    x = [a + h for a, h in zip(out, hum)]
    return [x]


def l_ride():                           # a wheel on a rope, and wood
    d = 6.0
    n = n_of(d, LR)
    roll = ring(lambda s: [bp(noise(n_of(s, LR)), 330, 1.2, LR)], d, 1.0)[0]
    out = [v * 0.7 for v in norm(roll)]
    for i in range(20):
        mix_in(out, norm(metal(0.12, (640, 1090), 0.02, LR)), int(i * d / 20 * LR), 0.16 if i % 2 else 0.10, wrap=True)
    for t in (1.1, 3.9):
        m = n_of(0.7, LR)
        c = mul(bp(mul(osc(m, lambda s: 150 + 60 * s, "saw", LR), lp([1.0 if rnd() < 0.01 else 0.0 for _ in range(m)], 260, LR)), 620, 4, LR), env_bell(m, 1.0))
        mix_in(out, norm(c), int(t * LR), 0.3, wrap=True)
    return [out]


def l_static():
    def make(d):
        n = n_of(d, LR)
        g = slow(n, LR, 71, 0.5, 1.0, 0.4)
        x = bp(noise(n), 1700, 0.6, LR)
        c = crackle(n, 0.002, LR)
        return [[a * g(i / LR) + b * 0.5 for i, (a, b) in enumerate(zip(norm(x), c))]]
    return ring(make, 6.0, 0.6)


# ------------------------------------------------------------------ music: a slow waltz, our own tune
BAR = 1.8
CHORDS = ((50, 57, 62, 66), (49, 57, 61, 64), (47, 54, 59, 62), (43, 55, 59, 62), (50, 57, 62, 66), (52, 55, 59, 64), (45, 57, 61, 64), (45, 55, 61, 64),
          (47, 54, 59, 62), (43, 55, 59, 62), (50, 57, 62, 66), (45, 57, 61, 64), (43, 55, 59, 62), (52, 55, 59, 64), (45, 57, 61, 64), (45, 55, 61, 64))
TUNE = (((78, 2), (81, 1)), ((79, 1), (78, 1), (76, 1)), ((74, 2), (78, 1)), ((71, 2), (74, 1)), ((81, 2), (78, 1)), ((83, 1), (79, 1), (76, 1)), ((73, 2), (76, 1)), ((76, 3),),
        ((78, 2), (83, 1)), ((81, 1), (79, 1), (74, 1)), ((78, 3),), ((76, 1.5), (78, 0.5), (76, 1)), ((74, 2), (71, 1)), ((76, 1), (79, 1), (83, 1)), ((81, 2), (79, 1)), ((76, 3),))


def hz(m):
    return 440 * 2 ** ((m - 69) / 12)


def reed(d, f):                         # a small squeeze box, far away
    n = n_of(d + 0.25, LR)
    x = zeros(n)
    for dt, g in ((0.9985, 0.5), (1.0018, 0.5)):
        mix_in(x, osc(n, f * dt, "saw", LR, rnd()), 0, g)
    x = lpq(x, 1500, 0.7, LR)
    return mul(x, env_asr(n, 0.09, 0.28, LR))


def l_menu():
    n = n_of(BAR * 32, LR)
    L, R = zeros(n), zeros(n)

    def put(x, t, g, pan):
        at = int(t * LR)
        mix_in(L, x, at, g * math.sqrt((1 - pan) / 2), wrap=True)
        mix_in(R, x, at, g * math.sqrt((1 + pan) / 2), wrap=True)
    for b in range(32):
        c = CHORDS[b % 16]
        t = b * BAR
        put(pluck(3.0, hz(c[0]), LR, 0.8), t, 0.55, -0.1)
        for k, m in enumerate((c[1], c[2], c[3], c[2], c[1])):
            put(pluck(1.9, hz(m + (12 if b >= 16 and k % 2 else 0)), LR, 0.6), t + BAR / 6 * (k + 1) + random.uniform(0, 0.012), random.uniform(0.17, 0.24), -0.45 + 0.2 * k)
        for m in c[1:]:                 # a warm bed under it
            put(A.m_pad_note(BAR + 1.4, hz(m), LR, a=0.9, r=1.4, bright=700), t, 0.05, random.uniform(-0.6, 0.6))
        at = t
        for m, beats in TUNE[b % 16]:
            d = beats * BAR / 3
            if b < 16:
                put(reed(d, hz(m - 12)), at + 0.02, 0.11, 0.2)
            else:
                put(tones(2.4, hz(m), ((1, 1.0, 0.7), (2.0, 0.3, 0.3), (3.01, 0.18, 0.12)), 0.004, LR), at + 0.01, 0.13, 0.25)
                if b >= 24:
                    put(reed(d, hz(m - 12)), at + 0.02, 0.06, -0.3)
            at += d
    return [L, R]


def l_tune():                           # what the radio plays: the same tune through a very small speaker
    n = n_of(BAR * 0.7 * 8, LR)
    x = zeros(n)
    t = 0.0
    for b in range(8):
        for m, beats in TUNE[b]:
            d = beats * BAR * 0.7 / 3
            mix_in(x, reed(d, hz(m)), int(t * LR), 0.5, wrap=True)
            t += d
        for k in range(3):
            mix_in(x, pluck(0.6, hz(CHORDS[b][k + 1]), LR), int((b + k / 3) * BAR * 0.7 * LR), 0.5, wrap=True)
    return [dist(norm(hp(lp(x, 2600, LR), 420, LR)), 2.2)]


# name: (how, reverb, which reverb)
SHORT = {"bell": (bell, 0.25, "cave"), "alarm": (alarm, 0.25, "cave"), "thunder1": (thunder, 0.35, "cave"), "thunder2": (lambda: thunder(5.4, 0.4), 0.5, "cave"),
         "storm_comes": (storm_comes, 0.3, "cave"), "puff": (puff, 0.12, "room"), "caught": (caught, 0.3, "cave"), "engine_stop": (engine_stop, 0.15, "room"),
         "engine_start": (engine_start, 0.15, "room"), "gate_close": (lambda: gate(True), 0.2, "room"), "gate_open": (lambda: gate(False), 0.2, "room"),
         "groan": (groan, 0.4, "cave"), "slide": (slide, 0.1, "room"), "balloon": (balloon, 0.2, "cave"), "bird1": (bird, 0.3, "cave"), "bird2": (bird, 0.3, "cave"),
         "bird3": (bird, 0.3, "cave"), "valve": (valve, 0.1, "room"), "flap": (flap, 0.06, "room"), "spark": (spark, 0.05, "room"), "shovel": (shovel, 0.1, "room"),
         "wipe": (wipe, 0.05, "room"), "rope": (rope, 0.05, "room"), "good": (good, 0.12, "room"), "bad": (bad, 0.05, "room"), "job_done": (job_done, 0.25, "room"),
         "click": (click, 0.0, ""), "move": (move, 0.0, ""), "no": (no, 0.05, "room"), "say": (say, 0.08, "room"), "stamp": (stamp, 0.15, "room"), "tick": (tick, 0.06, "room"),
         "reveal": (reveal, 0.35, "cave"), "win": (win, 0.3, "cave"), "lose": (lose, 0.35, "cave")}
for _k in (1, 2, 3, 4):
    SHORT["stone%d" % _k] = (step_stone, 0.05, "room")
    SHORT["wood%d" % _k] = (step_wood, 0.08, "room")
LOOPS = {"wind": l_wind, "storm": l_storm, "engine": l_engine, "ride": l_ride, "static": l_static, "tune": l_tune, "menu": l_menu}


def make(name):
    random.seed(sum(ord(c) * (i + 1) for i, c in enumerate(name)))
    if name in SHORT:
        how, wet, space = SHORT[name]
        return A.save_sfx(name, how(), wet, space or "room")
    chans = LOOPS[name]()
    top = max(max(abs(v) for v in c) for c in chans)
    raw = os.path.join(A.TMP, "iits_" + name + ".wav")
    A.write_wav(raw, [scale(c, 0.8 / top) for c in chans], LR)
    dst = os.path.join(A.OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", raw, "-ac", "2", "-c:a", "vorbis", "-strict", "-2", "-q:a", "6", dst], check=True)
    return dst


def main():
    os.makedirs(A.OUT, exist_ok=True)
    A.ir_paths()
    names = sys.argv[1:] or list(LOOPS) + list(SHORT)
    with Pool(max(1, min(6, (os.cpu_count() or 4) - 3))) as p:
        for r in p.imap_unordered(make, names):
            print(os.path.basename(r), flush=True)


if __name__ == "__main__":
    main()
