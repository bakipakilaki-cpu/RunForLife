#!/usr/bin/env python3
"""Synthesise every sound effect and music loop of RunForLife I from scratch.

Pure Python DSP (no third-party packages) + ffmpeg for convolution reverb and
encoding.  Sound effects -> assets/audio/<name>.wav (mono),
music -> assets/audio/<name>.ogg (stereo, seamless loops).

    python3 tools/make_audio.py            # everything
    python3 tools/make_audio.py ghoul_alert menu   # only these
"""
import array, math, os, random, subprocess, sys, tempfile, wave
from multiprocessing import Pool

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "audio")
TMP = os.path.join(tempfile.gettempdir(), "rfl_audio")
SR = 44100
SRM = 32000
TAU = 2 * math.pi
sin, cos, exp, tanh = math.sin, math.cos, math.exp, math.tanh
rnd = random.random


# ------------------------------------------------------------------ basics
def n_of(d, sr=SR):
    return max(1, int(d * sr))


def zeros(n):
    return [0.0] * n


def noise(n):
    return [rnd() * 2 - 1 for _ in range(n)]


def mix_in(dst, src, at=0, g=1.0, wrap=False):
    n = len(dst)
    if wrap:
        for i, v in enumerate(src):
            dst[(at + i) % n] += v * g
    else:
        for i in range(max(0, -at), min(len(src), n - at)):
            dst[at + i] += src[i] * g
    return dst


def scale(x, g):
    return [v * g for v in x]


def mul(x, env):
    return [a * b for a, b in zip(x, env)]


def env_ad(n, a, d, sr=SR, hold=0.0):
    na = max(1, int(a * sr))
    nh = int(hold * sr)
    out = [0.0] * n
    for i in range(n):
        if i < na:
            out[i] = i / na
        elif i < na + nh:
            out[i] = 1.0
        else:
            out[i] = exp(-(i - na - nh) / (d * sr))
    return out


def env_asr(n, a, r, sr=SR):
    na, nr = max(1, int(a * sr)), max(1, int(r * sr))
    out = [1.0] * n
    for i in range(min(na, n)):
        out[i] = (i / na) ** 1.5
    for i in range(max(0, n - nr), n):
        out[i] *= ((n - i) / nr) ** 1.5
    return out


def env_bell(n, p=2.0):
    return [sin(math.pi * i / n) ** p for i in range(n)]


def fade(x, fin=0.002, fout=0.01, sr=SR):
    n = len(x)
    a, b = n_of(fin, sr), n_of(fout, sr)
    x = list(x)
    for i in range(min(a, n)):
        x[i] *= i / a
    for i in range(min(b, n)):
        x[n - 1 - i] *= i / b
    return x


def dist(x, drive):
    k = tanh(drive)
    return [tanh(v * drive) / k for v in x]


def norm(x, peak=0.89):
    m = max(1e-9, max(abs(v) for v in x))
    return [v * peak / m for v in x]


def lp(x, fc, sr=SR):
    a = 1 - exp(-TAU * fc / sr)
    y = 0.0
    out = [0.0] * len(x)
    for i, v in enumerate(x):
        y += a * (v - y)
        out[i] = y
    return out


def hp(x, fc, sr=SR):
    l = lp(x, fc, sr)
    return [a - b for a, b in zip(x, l)]


def lp_sweep(x, fcf, sr=SR, block=64):
    y = 0.0
    out = [0.0] * len(x)
    for s in range(0, len(x), block):
        a = 1 - exp(-TAU * max(5.0, fcf(s / sr)) / sr)
        for i in range(s, min(s + block, len(x))):
            y += a * (x[i] - y)
            out[i] = y
    return out


def _bq(x, coef, sr, block):
    y1 = y2 = x1 = x2 = 0.0
    out = [0.0] * len(x)
    for s in range(0, len(x), block):
        b0, b1, b2, a1, a2 = coef(s / sr)
        for i in range(s, min(s + block, len(x))):
            v = x[i]
            y = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2, x1, y2, y1 = x1, v, y1, y
            out[i] = y
    return out


def _bp_coef(f, q, sr):
    w = TAU * min(max(f, 10.0), sr * 0.45) / sr
    al = sin(w) / (2 * q)
    a0 = 1 + al
    return (al / a0, 0.0, -al / a0, -2 * cos(w) / a0, (1 - al) / a0)


def _lp_coef(f, q, sr):
    w = TAU * min(max(f, 10.0), sr * 0.45) / sr
    cw, al = cos(w), sin(w) / (2 * q)
    a0 = 1 + al
    b1 = (1 - cw) / a0
    return (b1 / 2, b1, b1 / 2, -2 * cw / a0, (1 - al) / a0)


def bp(x, f, q, sr=SR):
    c = _bp_coef(f, q, sr)
    return _bq(x, lambda t: c, sr, 1 << 30)


def bp_sweep(x, ff, q, sr=SR, block=32):
    return _bq(x, lambda t: _bp_coef(ff(t), q, sr), sr, block)


def lpq(x, f, q=0.9, sr=SR):
    c = _lp_coef(f, q, sr)
    return _bq(x, lambda t: c, sr, 1 << 30)


def lpq_sweep(x, ff, q=0.9, sr=SR, block=64):
    return _bq(x, lambda t: _lp_coef(ff(t), q, sr), sr, block)


def osc(n, freq, shape="sin", sr=SR, ph=0.0):
    out = [0.0] * n
    fc = callable(freq)
    for i in range(n):
        f = freq(i / sr) if fc else freq
        ph += f / sr
        ph -= int(ph)
        if shape == "sin":
            out[i] = sin(TAU * ph)
        elif shape == "saw":
            out[i] = 2 * ph - 1
        elif shape == "tri":
            out[i] = 4 * abs(ph - 0.5) - 1
        else:
            out[i] = 1.0 if ph < 0.5 else -1.0
    return out


def glide(f0, f1, tau):
    return lambda t: f1 + (f0 - f1) * exp(-t / tau)


def lin(f0, f1, d):
    return lambda t: f0 + (f1 - f0) * min(1.0, t / d)


def thump(d, f0, f1, tau, decay, sr=SR):
    n = n_of(d, sr)
    return mul(osc(n, glide(f0, f1, tau), "sin", sr), env_ad(n, 0.002, decay, sr))


def crackle(n, density, sr=SR):
    out = [0.0] * n
    for i in range(n):
        if rnd() < density:
            out[i] = (rnd() * 2 - 1)
    return out


def bell(d, f, decay=1.6, parts=((1, 1.0), (2.0, 0.5), (2.76, 0.35), (5.4, 0.18), (8.93, 0.08)), sr=SR, detune=0.0):
    n = n_of(d, sr)
    out = [0.0] * n
    for ratio, g in parts:
        fr = f * ratio * (1 + detune * (rnd() - 0.5))
        dc = decay / (ratio ** 0.6)
        ph = rnd()
        for i in range(n):
            t = i / sr
            out[i] += g * sin(TAU * (fr * t + ph)) * exp(-t / dc)
    return mul(out, env_ad(n, 0.004, 1e9, sr))


def metal(d, freqs, decay=0.8, sr=SR, transient=0.3):
    n = n_of(d, sr)
    out = [0.0] * n
    for k, f in enumerate(freqs):
        dc = decay / (1 + k * 0.35)
        ph = rnd()
        g = 1.0 / (1 + k * 0.5)
        for i in range(n):
            t = i / sr
            out[i] += g * sin(TAU * (f * t + ph)) * exp(-t / dc)
    tr = mul(bp(noise(n), 3500, 0.8, sr), env_ad(n, 0.0005, 0.012, sr))
    return mix_in(out, tr, 0, transient * 4)


def whoosh(d, f0, f1, q=1.4, sr=SR):
    n = n_of(d, sr)
    mid = lambda t: f0 + (f1 - f0) * sin(math.pi * min(1, t / d)) if f1 > f0 else f0 + (f1 - f0) * (t / d)
    return mul(bp_sweep(noise(n), mid, q, sr), env_bell(n, 1.6))


# ------------------------------------------------------------------ voice synth (source + formants)
VOW = {
    "a": ((800, 1.0), (1150, 0.55), (2900, 0.25)),
    "o": ((480, 1.0), (820, 0.45), (2830, 0.12)),
    "u": ((330, 1.0), (720, 0.30), (2530, 0.06)),
    "e": ((420, 1.0), (1900, 0.45), (2600, 0.30)),
    "i": ((270, 1.0), (2100, 0.30), (3000, 0.20)),
    "ae": ((680, 1.0), (1650, 0.50), (2450, 0.30)),
}


def vocal(d, f0, vowel="a", vowel2=None, breath=0.2, jitter=0.02, growl=0.0, fscale=1.0, q=5.0,
          vib=(0.0, 0.0), sr=SR):
    n = n_of(d, sr)
    src = [0.0] * n
    ph = ph2 = j = 0.0
    fcall = callable(f0)
    vr, vd = vib
    for i in range(n):
        t = i / sr
        f = f0(t) if fcall else f0
        if vd:
            f *= 1 + vd * sin(TAU * vr * t)
        if i % 96 == 0:
            j = (rnd() - 0.5) * jitter
        f *= 1 + j
        ph += f / sr
        ph -= int(ph)
        ph2 += f * 0.5 / sr
        ph2 -= int(ph2)
        g = 1.0 - 2.0 * ph
        s = g * (1 - breath) + (rnd() * 2 - 1) * breath
        if growl:
            s *= 1.0 + growl * (0.5 if ph2 < 0.5 else -0.5)
        src[i] = s
    out = [0.0] * n
    v1 = VOW[vowel]
    v2 = VOW[vowel2] if vowel2 else v1
    for k in range(3):
        fa, ga = v1[k]
        fb, gb = v2[k]
        ff = (lambda t, fa=fa, fb=fb: (fa + (fb - fa) * min(1.0, t / d)) * fscale)
        y = bp_sweep(src, ff, q * (1 + k * 0.5), sr)
        g = (ga + gb) * 0.5
        for i in range(n):
            out[i] += y[i] * g
    return out


def gurgle(x, rate=24.0, depth=0.7, sr=SR):
    out = list(x)
    ph = 0.0
    r = rate
    for i in range(len(out)):
        if i % 400 == 0:
            r = rate * (0.6 + rnd() * 0.8)
        ph += r / sr
        out[i] *= 1 - depth * (0.5 + 0.5 * sin(TAU * ph))
    return out


# ------------------------------------------------------------------ files
def write_wav(path, chans, sr):
    a = array.array("h")
    if len(chans) == 1:
        a.extend(int(max(-1.0, min(1.0, v)) * 32767) for v in chans[0])
    else:
        L, R = chans
        for i in range(len(L)):
            a.append(int(max(-1.0, min(1.0, L[i])) * 32767))
            a.append(int(max(-1.0, min(1.0, R[i])) * 32767))
    with wave.open(path, "wb") as w:
        w.setnchannels(len(chans))
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(a.tobytes())


def read_wav(path):
    with wave.open(path, "rb") as w:
        ch, sr, n = w.getnchannels(), w.getframerate(), w.getnframes()
        a = array.array("h")
        a.frombytes(w.readframes(n))
    chans = [[a[i] / 32768.0 for i in range(c, len(a), ch)] for c in range(ch)]
    return chans, sr


def make_ir(path, secs, sr, stereo, bright=4500.0, dark=900.0, pre=0.012):
    n = n_of(secs, sr)
    chans = []
    for c in range(2 if stereo else 1):
        x = noise(n)
        y = 0.0
        out = [0.0] * n
        for i in range(n):
            t = i / sr
            fc = dark + (bright - dark) * exp(-t / (secs * 0.18))
            a = 1 - exp(-TAU * fc / sr)
            y += a * (x[i] - y)
            out[i] = y * exp(-t * 6.9 / secs) * (0 if t < pre else 1)
        # a few early reflections
        for k in range(6):
            p = int((pre + rnd() * 0.06) * sr)
            out[p] += (0.6 - k * 0.07) * (1 if rnd() < 0.5 else -1)
        chans.append(norm(out, 0.9))
    write_wav(path, chans, sr)


def ir_paths():
    os.makedirs(TMP, exist_ok=True)
    room = os.path.join(TMP, "ir_room.wav")
    cave = os.path.join(TMP, "ir_cave.wav")
    hall = os.path.join(TMP, "ir_hall.wav")
    random.seed(7)
    if not os.path.exists(room):
        make_ir(room, 0.9, SR, False, 5000, 1200)
    if not os.path.exists(cave):
        make_ir(cave, 2.6, SR, False, 4200, 700)
    if not os.path.exists(hall):
        make_ir(hall, 4.2, SRM, True, 3800, 600, 0.025)
    return room, cave, hall


_IR_RMS = {}


def ir_gain(path):
    """1/sqrt(energy) of an impulse response, so the convolved signal keeps the input loudness."""
    if path not in _IR_RMS:
        chans, _ = read_wav(path)
        e = sum(v * v for v in chans[0])
        _IR_RMS[path] = 1.0 / math.sqrt(max(e, 1e-9))
    return _IR_RMS[path]


def save_sfx(name, x, wet=0.0, space="room"):
    os.makedirs(OUT, exist_ok=True)
    x = norm(fade(x), 0.89)
    dst = os.path.join(OUT, name + ".wav")
    if wet <= 0:
        write_wav(dst, [x], SR)
        return dst
    room, cave, _ = ir_paths()
    ir = room if space == "room" else cave
    tail = 1.0 if space == "room" else 2.6
    tmp_in = os.path.join(TMP, name + "_dry.wav")
    tmp_out = os.path.join(TMP, name + "_wet.wav")
    write_wav(tmp_in, [x], SR)
    fc = (f"[0:a]apad=pad_dur={tail},asplit[d][w];[w][1:a]afir=irnorm=-1:gtype=-1,volume={ir_gain(ir):.4f}[r];"
          f"[d][r]amix=inputs=2:weights=1 {wet}:normalize=0")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", tmp_in, "-i", ir, "-filter_complex", fc,
                    "-ac", "1", "-ar", str(SR), tmp_out], check=True)
    (y,), _ = read_wav(tmp_out)
    # trim the silent end
    thr = 0.0015 * max(abs(v) for v in y)
    end = len(y)
    while end > 1 and abs(y[end - 1]) < thr:
        end -= 1
    write_wav(dst, [norm(fade(y[:end], 0.001, 0.05), 0.89)], SR)
    return dst


# ------------------------------------------------------------------ hero & world effects
def s_step():
    n = n_of(0.22)
    g = mul(bp(crackle(n, 0.08), 2600, 0.7), env_ad(n, 0.002, 0.05))
    body = mul(lp(noise(n), 700), env_ad(n, 0.003, 0.035))
    th = thump(0.22, 120, 60, 0.02, 0.03)
    return mix_in(mix_in(g, body, 0, 1.4), th, 0, 0.6)


def s_jump():
    n = n_of(0.35)
    breath = mul(vocal(0.25, 125, "u", breath=0.75, fscale=0.95), env_ad(n_of(0.25), 0.02, 0.08))
    scuff = mul(bp(noise(n), 1800, 0.7), env_ad(n, 0.004, 0.06))
    return mix_in(scuff, breath, 0, 0.8)


def s_climb():
    """A hand grabbing rock and roots: grit, a dull knock and a short effort breath."""
    n = n_of(0.45)
    grit = mul(bp(crackle(n, 0.12), 3200, 0.8), env_ad(n, 0.003, 0.09))
    scrape = mul(bp(noise(n), 1400, 1.1), env_ad(n, 0.01, 0.12))
    knock = thump(0.45, 160, 80, 0.015, 0.04)
    breath = mul(vocal(0.3, 118, "a", breath=0.85, fscale=0.95), env_ad(n_of(0.3), 0.03, 0.12))
    out = mix_in(mix_in(grit, scrape, 0, 0.7), knock, 0, 0.5)
    return mix_in(out, breath, int(0.08 * SR), 0.35)


def s_swing():
    return whoosh(0.32, 350, 1900, 1.6)


def s_swing_heavy():
    w = whoosh(0.5, 220, 1100, 1.3)
    rum = mul(lp(noise(len(w)), 160), env_bell(len(w), 1.2))
    return mix_in(w, rum, 0, 1.6)


def _impact(d, f0, crunch, wetness, crack=0.0):
    n = n_of(d)
    th = thump(d, f0, f0 * 0.45, 0.03, d * 0.25)
    cr = mul(bp(noise(n), 2200, 0.8), env_ad(n, 0.0005, 0.03))
    sq = mul(gurgle(lp(noise(n), 900), 38, 0.9), env_ad(n, 0.005, 0.09))
    out = mix_in(mix_in(th, cr, 0, crunch), sq, 0, wetness)
    if crack:
        ck = mul(hp(crackle(n, 0.02), 1500), env_ad(n, 0.0005, 0.04))
        mix_in(out, ck, n_of(0.008), crack)
    return dist(out, 1.6)


def s_hit():
    return _impact(0.35, 110, 0.9, 1.1)


def s_hit_heavy():
    return _impact(0.6, 85, 1.2, 1.4, 1.4)


def s_claw_hit():
    n = n_of(0.4)
    tear = mul(bp_sweep(noise(n), lin(4200, 900, 0.18), 2.0), env_ad(n, 0.001, 0.07))
    return mix_in(tear, _impact(0.4, 140, 0.4, 1.2), 0, 0.8)


def s_slam():
    n = n_of(1.6)
    boom = thump(1.6, 75, 28, 0.08, 0.45)
    deb = mul(lp(noise(n), 1400), env_ad(n, 0.002, 0.35))
    rocks = mul(bp(crackle(n, 0.012), 2400, 0.8), env_ad(n, 0.05, 0.5))
    return dist(mix_in(mix_in(boom, deb, 0, 0.7), rocks, 0, 1.2), 1.8)


def s_rock_impact():
    out = s_slam()
    n = len(out)
    crunch = mul(bp(noise(n), 900, 0.6), env_ad(n, 0.001, 0.12))
    return mix_in(out, crunch, 0, 0.9)


def s_dodge():
    n = n_of(0.42)
    cloth = whoosh(0.3, 500, 1400, 0.9)
    slide = mul(bp(noise(n), 1500, 0.6), env_ad(n, 0.05, 0.12))
    grav = mul(bp(crackle(n, 0.05), 3000, 0.8), env_ad(n, 0.06, 0.1))
    return mix_in(mix_in(slide, cloth, 0, 1.0), grav, 0, 0.8)


def s_block():
    return metal(0.9, [523, 1307, 2150, 3311, 4870], 0.35, transient=0.6)


def s_parry():
    m = metal(2.2, [880, 2210, 3420, 5150, 7020], 0.9, transient=0.7)
    sh = mul(osc(len(m), 2637, "sin"), env_ad(len(m), 0.001, 0.8))
    return mix_in(m, sh, 0, 0.25)


def s_hurt_dad():
    v = vocal(0.34, glide(150, 95, 0.12), "a", "u", breath=0.35, growl=0.25, jitter=0.06, fscale=0.92)
    return dist(mul(v, env_ad(len(v), 0.008, 0.11)), 1.4)


def s_hurt_son():
    v = vocal(0.32, glide(390, 290, 0.1), "a", "ae", breath=0.3, jitter=0.04, fscale=1.25)
    return mul(v, env_ad(len(v), 0.006, 0.1))


def s_luka_scream():
    f = lambda t: 640 + 220 * min(1, t / 0.25) - 90 * max(0, t - 0.8)
    v = vocal(1.25, f, "a", "ae", breath=0.28, jitter=0.03, fscale=1.25, vib=(6.5, 0.025))
    return dist(mul(v, env_asr(len(v), 0.05, 0.35)), 1.5)


def s_sling():
    n = n_of(0.55)
    whirl = mul(bp(noise(n), 900, 1.2), [0.5 + 0.5 * sin(TAU * 7 * i / SR) for i in range(n)])
    whirl = mul(whirl, env_ad(n, 0.15, 0.12))
    snap = mul(hp(noise(n_of(0.05)), 2500), env_ad(n_of(0.05), 0.0005, 0.008))
    return mix_in(whirl, snap, n_of(0.38), 2.0)


def s_stone_hit():
    n = n_of(0.3)
    k = mul(bp(noise(n), 1250, 6), env_ad(n, 0.0005, 0.05))
    c = mul(hp(noise(n), 2500), env_ad(n, 0.0005, 0.01))
    return mix_in(k, c, 0, 0.5)


def s_coin():
    a = metal(0.6, [2490, 3710, 5120, 6830], 0.25, transient=0.2)
    out = zeros(n_of(0.75))
    mix_in(out, a, 0, 1)
    return mix_in(out, metal(0.6, [2650, 3980, 5390], 0.22, transient=0.15), n_of(0.09), 0.7)


def s_burrow():
    n = n_of(1.3)
    earth = mul(lp(noise(n), 380), env_bell(n, 0.8))
    grains = mul(bp(crackle(n, 0.03), 1800, 0.7), env_bell(n, 1.0))
    rum = mul(osc(n, 38, "sin"), env_bell(n, 1.0))
    return mix_in(mix_in(earth, grains, 0, 0.9), rum, 0, 0.6)


def s_chain(d=1.3):
    n = n_of(d)
    out = zeros(n)
    t = 0.0
    while t < d - 0.15:
        link = metal(0.18, [random.uniform(2400, 3800), random.uniform(4200, 6500)], 0.05, transient=0.5)
        mix_in(out, link, n_of(t), random.uniform(0.4, 1.0))
        t += random.uniform(0.02, 0.09)
    return mul(out, env_asr(n, 0.05, 0.3))


def s_gate():
    n = n_of(3.0)
    grind = mul(bp(osc(n, lambda t: 42 + 6 * sin(TAU * 0.7 * t), "saw"), 180, 1.2), env_asr(n, 0.3, 0.6))
    scrape = mul(bp_sweep(noise(n), lambda t: 700 + 300 * sin(TAU * 0.33 * t), 3.0), env_asr(n, 0.2, 0.6))
    out = mix_in(grind, scrape, 0, 0.6)
    mix_in(out, s_chain(2.6), n_of(0.15), 0.35)
    return dist(out, 1.3)


def s_gate_slam():
    n = n_of(2.2)
    out = metal(2.2, [96, 231, 412, 633, 1180], 1.1, transient=0.8)
    mix_in(out, thump(2.0, 70, 32, 0.05, 0.35), 0, 1.2)
    mix_in(out, s_chain(0.9), n_of(0.05), 0.4)
    return out


def s_shrine():
    n = n_of(3.6)
    out = zeros(n)
    for k, m in enumerate([57, 64, 69, 71, 76]):
        f = 440 * 2 ** ((m - 69) / 12)
        mix_in(out, bell(3.4, f, 2.2, ((1, 1.0), (2.0, 0.35), (3.0, 0.15))), n_of(k * 0.11), 0.7)
    pad = mul(osc(n, 220, "tri"), env_bell(n, 1.0))
    return mix_in(out, lp(pad, 900), 0, 0.25)


def s_upgrade():
    n = n_of(1.6)
    out = zeros(n)
    for k, m in enumerate([69, 73, 76, 81]):
        mix_in(out, bell(1.3, 440 * 2 ** ((m - 69) / 12), 0.8), n_of(k * 0.07), 0.7)
    return out


def s_ignite():
    n = n_of(1.3)
    roar = mul(lp_sweep(noise(n), lambda t: 300 + 2600 * min(1, t / 0.35)), env_ad(n, 0.25, 0.45))
    crk = mul(hp(crackle(n, 0.02), 2000), env_ad(n, 0.2, 0.6))
    return mix_in(roar, crk, 0, 0.8)


def s_rune():
    n = n_of(2.4)
    hum = mul(osc(n, lambda t: 110 + 4 * sin(TAU * 5 * t), "tri"), env_asr(n, 0.3, 1.0))
    ping = bell(2.2, 1318.5, 1.1, ((1, 1.0), (2.4, 0.3), (4.1, 0.1)))
    gl = mul(osc(n, lambda t: 660 + 660 * min(1, t / 1.6), "sin"), env_bell(n, 2))
    return mix_in(mix_in(lp(hum, 600), ping, n_of(0.1), 0.8), gl, 0, 0.15)


def s_stone_turn():
    n = n_of(1.6)
    g = mul(lp(noise(n), 500), [0.6 + 0.4 * sin(TAU * 13 * i / SR + rnd() * 0.3) for i in range(n)])
    g = mul(g, env_asr(n, 0.15, 0.35))
    grit = mul(bp(crackle(n, 0.04), 1500, 0.7), env_asr(n, 0.15, 0.35))
    rum = mul(osc(n, 46, "sin"), env_asr(n, 0.2, 0.4))
    return mix_in(mix_in(g, grit, 0, 0.8), rum, 0, 0.5)


def s_portal():
    n = n_of(4.5)
    sw = bp_sweep(noise(n), lambda t: 500 + 400 * sin(TAU * 0.9 * t) + 200 * t, 2.5)
    sw = mul(sw, env_asr(n, 1.2, 1.5))
    tone = mul(osc(n, lambda t: 55 + 30 * t, "saw"), env_asr(n, 1.5, 1.5))
    sh = mul(osc(n, lambda t: 880 + 40 * sin(TAU * 6 * t), "sin"), env_asr(n, 2.0, 1.2))
    return mix_in(mix_in(sw, lp(tone, 500), 0, 0.7), sh, 0, 0.08)


def s_whisper():
    n = n_of(3.2)
    out = zeros(n)
    for k in range(5):
        d = random.uniform(0.5, 1.1)
        v = vocal(d, 160, random.choice(["e", "i", "u", "a"]), random.choice(["u", "i", "o"]), breath=1.0, q=7)
        v = mul(hp(v, 900), env_bell(len(v), 1.5))
        mix_in(out, v, n_of(random.uniform(0, 3.2 - d)), random.uniform(0.5, 1.0))
    return out


def s_heartbeat():
    period = 0.92
    n = n_of(period)
    out = zeros(n)
    mix_in(out, thump(0.3, 70, 42, 0.03, 0.06), 0, 1.0, wrap=True)
    mix_in(out, thump(0.3, 62, 40, 0.03, 0.05), n_of(0.24), 0.7, wrap=True)
    return lp(out, 220)


def s_death_sting():
    n = n_of(4.0)
    out = zeros(n)
    for f in [73.4, 77.8, 110, 155.6, 164.8]:
        layer = lp_sweep(osc(n, f * (1 + (rnd() - 0.5) * 0.01), "saw"), lambda t: 2500 * exp(-t / 0.8) + 200)
        mix_in(out, mul(layer, env_ad(n, 0.01, 1.2)), 0, 0.3)
    mix_in(out, thump(3.0, 60, 26, 0.1, 0.8), 0, 1.4)
    scr = mul(bp(noise(n), 3200, 6), env_ad(n, 0.05, 1.0))
    return dist(mix_in(out, scr, 0, 0.4), 1.5)


def s_ui_click():
    n = n_of(0.12)
    k = mul(bp(noise(n), 1800, 4), env_ad(n, 0.0005, 0.012))
    return mix_in(k, mul(osc(n, 140, "sin"), env_ad(n, 0.001, 0.02)), 0, 0.5)


def s_ui_move():
    n = n_of(0.08)
    return mul(bp(noise(n), 2600, 5), env_ad(n, 0.0005, 0.008))


def s_ui_error():
    out = zeros(n_of(0.35))
    mix_in(out, thump(0.15, 110, 80, 0.02, 0.04), 0)
    return mix_in(out, thump(0.15, 95, 70, 0.02, 0.04), n_of(0.13))


# ------------------------------------------------------------------ monsters
def _mon(d, f, v1, v2, breath, growl, jit, fs, drive, env, vib=(0.0, 0.0), q=5.0):
    v = vocal(d, f, v1, v2, breath=breath, growl=growl, jitter=jit, fscale=fs, vib=vib, q=q)
    return dist(mul(v, env(len(v))), drive)


def s_ghoul_idle():
    d = 1.8
    n = n_of(d)
    v = vocal(d, lambda t: 62 + 9 * sin(TAU * 1.1 * t), "u", "o", breath=0.6, growl=0.9, jitter=0.15, fscale=0.8)
    env = [max(0.0, sin(math.pi * (i / n) * 2)) ** 1.5 * (0.45 if i < n / 2 else 1.0) for i in range(n)]
    return dist(mul(v, env), 2.2)


def s_ghoul_alert():
    f = lambda t: 95 + 210 * sin(math.pi * min(1, t / 1.05)) ** 0.7
    v = _mon(1.15, f, "a", "ae", 0.35, 0.6, 0.09, 0.85, 3.0, lambda n: env_asr(n, 0.04, 0.4))
    hi = _mon(1.15, lambda t: f(t) * 3.1, "i", "e", 0.4, 0.0, 0.05, 1.0, 1.5, lambda n: env_asr(n, 0.1, 0.4))
    return mix_in(v, hi, 0, 0.3)


def s_ghoul_attack():
    return _mon(0.6, glide(190, 85, 0.25), "a", "o", 0.3, 0.9, 0.1, 0.85, 4.0, lambda n: env_ad(n, 0.01, 0.2))


def s_ghoul_hurt():
    return _mon(0.45, glide(330, 190, 0.15), "ae", "a", 0.3, 0.3, 0.08, 0.9, 2.2, lambda n: env_ad(n, 0.005, 0.13))


def s_ghoul_death():
    v = _mon(2.4, glide(200, 42, 0.7), "a", "u", 0.45, 0.7, 0.14, 0.82, 2.5, lambda n: env_asr(n, 0.02, 1.0))
    return gurgle(v, 22, 0.75)


def _clicks(d, rate, f=3200):
    n = n_of(d)
    out = zeros(n)
    t = 0.0
    while t < d - 0.02:
        burst = mul(bp(noise(n_of(0.012)), f * random.uniform(0.8, 1.25), 3), env_ad(n_of(0.012), 0.0003, 0.002))
        mix_in(out, burst, n_of(t), random.uniform(0.5, 1.0))
        t += 1.0 / (rate * random.uniform(0.6, 1.4))
    return out


def s_crawler_idle():
    d = 1.5
    out = _clicks(d, 26)
    n = len(out)
    hiss = mul(hp(noise(n), 3000), env_bell(n, 2))
    return mul(mix_in(out, hiss, 0, 0.15), env_asr(n, 0.1, 0.4))


def s_crawler_alert():
    sc = _mon(0.95, lin(620, 980, 0.5), "i", "ae", 0.5, 0.3, 0.08, 1.35, 2.0, lambda n: env_asr(n, 0.03, 0.3),
              vib=(23, 0.05))
    n = len(sc)
    hiss = mul(hp(noise(n), 2600), env_ad(n, 0.01, 0.4))
    return mix_in(mix_in(sc, hiss, 0, 0.6), _clicks(0.95, 40), 0, 0.5)


def s_crawler_attack():
    n = n_of(0.55)
    lunge = mul(bp_sweep(noise(n), lin(1800, 5200, 0.3), 1.5), env_ad(n, 0.01, 0.15))
    return mix_in(lunge, _clicks(0.4, 55), 0, 0.6)


def s_crawler_hurt():
    return _mon(0.35, glide(1050, 720, 0.1), "i", "e", 0.35, 0.2, 0.06, 1.4, 1.8, lambda n: env_ad(n, 0.004, 0.1),
                vib=(28, 0.06))


def s_crawler_death():
    sq = _mon(1.4, glide(900, 300, 0.5), "i", "u", 0.4, 0.3, 0.1, 1.35, 1.6, lambda n: env_asr(n, 0.01, 0.8))
    return mix_in(sq, mul(_clicks(1.4, 18), env_ad(n_of(1.4), 0.01, 0.5)), 0, 0.7)


def _bubbles(d, rate):
    n = n_of(d)
    out = zeros(n)
    t = 0.0
    while t < d - 0.06:
        f = random.uniform(180, 420)
        b = mul(osc(n_of(0.05), glide(f * 1.8, f, 0.012), "sin"), env_ad(n_of(0.05), 0.002, 0.015))
        mix_in(out, b, n_of(t), random.uniform(0.3, 1.0))
        t += 1.0 / (rate * random.uniform(0.5, 1.5))
    return out


def s_drip_idle():
    d = 1.6
    moan = _mon(d, lambda t: 82 + 6 * sin(TAU * 0.7 * t), "o", "u", 0.6, 0.4, 0.1, 0.9, 1.4,
                lambda n: env_bell(n, 1.2))
    return mix_in(_bubbles(d, 11), moan, 0, 0.6)


def s_drip_alert():
    r = _mon(1.1, lin(105, 170, 0.6), "o", "a", 0.4, 0.8, 0.12, 0.9, 2.5, lambda n: env_asr(n, 0.05, 0.4))
    return mix_in(gurgle(r, 30, 0.6), _bubbles(1.1, 22), 0, 0.7)


def s_drip_attack():
    n = n_of(0.6)
    splat = mul(lp(noise(n), 1100), env_ad(n, 0.001, 0.06))
    return mix_in(mix_in(splat, thump(0.6, 120, 60, 0.02, 0.08), 0, 0.8), _bubbles(0.6, 30), 0, 0.6)


def s_drip_hurt():
    m = _mon(0.4, glide(170, 110, 0.15), "o", "u", 0.4, 0.5, 0.1, 0.9, 2.0, lambda n: env_ad(n, 0.005, 0.12))
    return mix_in(m, _bubbles(0.4, 30), 0, 0.5)


def s_drip_death():
    n = n_of(1.8)
    sp = mul(lp(noise(n), 900), env_ad(n, 0.001, 0.18))
    mix_in(sp, thump(1.0, 90, 40, 0.05, 0.2), 0, 0.9)
    return mix_in(sp, mul(_bubbles(1.8, 26), env_ad(n, 0.02, 0.6)), 0, 0.8)


def s_shade_idle():
    d = 2.2
    n = n_of(d)
    br = vocal(d, 150, "u", "o", breath=1.0, q=6)
    tone = osc(n, lambda t: 880 * (1 + 0.012 * sin(TAU * 5.5 * t)), "sin")
    return mul(mix_in(hp(br, 400), tone, 0, 0.05), env_bell(n, 1.3))


def s_shade_alert():
    v = _mon(1.6, lambda t: 720 + 380 * min(1, t / 0.4), "a", "o", 0.5, 0.0, 0.03, 1.1, 1.8,
             lambda n: env_asr(n, 0.05, 0.9), vib=(6.5, 0.035))
    n = len(v)
    return mix_in(v, mul(hp(noise(n), 1800), env_asr(n, 0.05, 0.9)), 0, 0.35)


def s_shade_attack():
    n = n_of(0.7)
    w = whoosh(0.7, 300, 2600, 1.1)
    hiss = mul(vocal(0.7, 200, "i", "u", breath=1.0, q=5), env_ad(n, 0.02, 0.25))
    return mix_in(w, hiss, 0, 0.8)


def s_shade_hurt():
    return _mon(0.4, glide(1300, 900, 0.1), "a", "ae", 0.45, 0.0, 0.05, 1.1, 2.6, lambda n: env_ad(n, 0.004, 0.12),
                vib=(9, 0.04))


def s_shade_death():
    v = _mon(2.6, glide(1100, 260, 0.9), "a", "u", 0.55, 0.0, 0.04, 1.1, 1.5, lambda n: env_asr(n, 0.02, 1.6),
             vib=(5.5, 0.04))
    return v


def s_foreman_idle():
    d = 2.0
    n = n_of(d)
    v = vocal(d, lambda t: 52 + 5 * sin(TAU * 0.8 * t), "o", "u", breath=0.55, growl=1.0, jitter=0.12, fscale=0.7)
    env = [max(0.0, sin(math.pi * (i / n) * 2)) ** 1.4 * (0.5 if i < n / 2 else 1.0) for i in range(n)]
    return dist(mul(v, env), 2.4)


def s_foreman_alert():
    f = lambda t: 62 + 60 * sin(math.pi * min(1, t / 1.9)) ** 0.8
    return _mon(2.1, f, "a", "o", 0.3, 1.0, 0.1, 0.68, 3.2, lambda n: env_asr(n, 0.08, 0.8))


def s_foreman_attack():
    return _mon(0.8, glide(130, 60, 0.3), "a", "o", 0.3, 1.0, 0.1, 0.7, 3.5, lambda n: env_ad(n, 0.01, 0.28))


def s_foreman_hurt():
    return _mon(0.8, glide(150, 85, 0.25), "ae", "a", 0.3, 0.9, 0.1, 0.72, 3.0, lambda n: env_ad(n, 0.008, 0.25))


def s_foreman_death():
    v = _mon(3.4, glide(140, 35, 1.2), "a", "u", 0.4, 1.0, 0.14, 0.68, 3.0, lambda n: env_asr(n, 0.03, 1.8))
    return mix_in(gurgle(v, 16, 0.6), thump(3.4, 60, 30, 0.2, 0.8), n_of(2.0), 0.8)


def _sob(f, d):
    return _mon(d, glide(f * 1.15, f, 0.05), "u", "o", 0.45, 0.0, 0.04, 1.05, 1.3, lambda n: env_ad(n, 0.01, d * 0.35))


def s_weeper_idle():
    out = zeros(n_of(1.8))
    t = 0.1
    for _ in range(4):
        mix_in(out, _sob(random.uniform(360, 430), 0.16), n_of(t), random.uniform(0.6, 1.0))
        t += random.uniform(0.22, 0.32)
    inh = mul(bp(noise(n_of(0.45)), 1600, 1.0), env_bell(n_of(0.45), 1.2))
    return mix_in(out, inh, n_of(t + 0.05), 0.35)


def s_weeper_cry():
    out = zeros(n_of(4.6))
    t = 0.05
    for _ in range(5):
        mix_in(out, _sob(random.uniform(380, 450), 0.17), n_of(t), random.uniform(0.6, 1.0))
        t += random.uniform(0.2, 0.3)
    inh = mul(bp(noise(n_of(0.5)), 1500, 1.0), env_bell(n_of(0.5), 1.2))
    mix_in(out, inh, n_of(t), 0.4)
    wail = _mon(2.6, lambda t: 470 - 120 * (t / 2.6) + 25 * sin(TAU * 0.9 * t), "o", "u", 0.4, 0.0, 0.03, 1.05, 1.4,
                lambda n: env_asr(n, 0.3, 1.2), vib=(5.2, 0.022))
    return mix_in(out, wail, n_of(t + 0.55), 1.0)


def s_weeper_alert():
    return _mon(1.6, lambda t: 430 + 110 * sin(math.pi * min(1, t / 1.5)), "o", "a", 0.42, 0.0, 0.03, 1.05, 1.6,
                lambda n: env_asr(n, 0.08, 0.7), vib=(5.0, 0.025))


def s_weeper_scream():
    f = lambda t: 950 + 300 * min(1, t / 0.5) - 120 * max(0.0, t - 1.6)
    a = _mon(2.6, f, "a", "ae", 0.3, 0.0, 0.03, 1.05, 1.6, lambda n: env_asr(n, 0.05, 1.0), vib=(7.0, 0.04))
    b = _mon(2.6, lambda t: f(t) * 0.5, "a", "o", 0.35, 0.0, 0.04, 1.0, 1.8, lambda n: env_asr(n, 0.05, 1.0),
             vib=(6.0, 0.03))
    return mix_in(a, b, 0, 0.5)


def s_weeper_attack():
    return _mon(0.7, lin(700, 1150, 0.3), "a", "ae", 0.35, 0.0, 0.04, 1.05, 2.2, lambda n: env_ad(n, 0.01, 0.25),
                vib=(8.0, 0.04))


def s_weeper_hurt():
    return _mon(0.55, glide(800, 520, 0.15), "ae", "o", 0.4, 0.0, 0.05, 1.05, 2.0, lambda n: env_ad(n, 0.005, 0.18))


def s_weeper_death():
    return _mon(3.8, glide(900, 240, 1.4), "a", "u", 0.45, 0.0, 0.04, 1.05, 1.5, lambda n: env_asr(n, 0.02, 2.2),
                vib=(5.0, 0.03))


def _dual(d, f, v1, v2, drive, env):
    a = _mon(d, f, v1, v2, 0.35, 1.0, 0.12, 0.6, drive, env)
    b = _mon(d, lambda t: f(t) * 1.49, v2, v1, 0.4, 0.6, 0.1, 0.75, drive, env)
    return mix_in(a, b, 0, 0.55)


def s_warden_idle():
    d = 2.4
    n = n_of(d)
    v = vocal(d, lambda t: 44 + 4 * sin(TAU * 0.6 * t), "o", "u", breath=0.6, growl=1.0, jitter=0.12, fscale=0.6)
    rum = osc(n, 31, "sin")
    return dist(mul(mix_in(v, rum, 0, 0.3), env_bell(n, 1.2)), 2.4)


def s_warden_alert():
    f = lambda t: 55 + 40 * sin(math.pi * min(1, t / 2.4)) ** 0.8
    return _dual(2.6, f, "a", "o", 3.4, lambda n: env_asr(n, 0.1, 1.0))


def s_warden_attack():
    return _dual(0.9, glide(110, 50, 0.35), "a", "o", 3.6, lambda n: env_ad(n, 0.01, 0.3))


def s_warden_hurt():
    return _dual(0.85, glide(125, 70, 0.3), "ae", "a", 3.0, lambda n: env_ad(n, 0.008, 0.28))


def s_warden_death():
    v = _dual(4.2, glide(120, 28, 1.6), "a", "u", 3.0, lambda n: env_asr(n, 0.03, 2.4))
    return mix_in(gurgle(v, 14, 0.5), thump(4.0, 50, 22, 0.4, 1.2), n_of(2.6), 1.0)


SFX = {
    # name: (fn, wet, space)
    "step": (s_step, 0, "room"), "climb": (s_climb, 0.1, "room"), "jump": (s_jump, 0, "room"), "swing": (s_swing, 0, "room"),
    "swing_heavy": (s_swing_heavy, 0, "room"), "hit": (s_hit, 0.15, "room"), "hit_heavy": (s_hit_heavy, 0.2, "room"),
    "claw_hit": (s_claw_hit, 0.15, "room"), "slam": (s_slam, 0.35, "cave"), "rock_impact": (s_rock_impact, 0.35, "cave"),
    "dodge": (s_dodge, 0, "room"), "block": (s_block, 0.2, "room"), "parry": (s_parry, 0.3, "cave"),
    "hurt_dad": (s_hurt_dad, 0.1, "room"), "hurt_son": (s_hurt_son, 0.1, "room"),
    "luka_scream": (s_luka_scream, 0.35, "cave"), "sling": (s_sling, 0, "room"), "stone_hit": (s_stone_hit, 0.15, "room"),
    "coin": (s_coin, 0.15, "room"), "burrow": (s_burrow, 0.2, "cave"), "chain": (s_chain, 0.25, "cave"),
    "gate": (s_gate, 0.3, "cave"), "gate_slam": (s_gate_slam, 0.4, "cave"), "shrine": (s_shrine, 0.5, "cave"),
    "upgrade": (s_upgrade, 0.3, "cave"), "ignite": (s_ignite, 0.2, "cave"), "rune": (s_rune, 0.45, "cave"),
    "stone_turn": (s_stone_turn, 0.3, "cave"), "portal": (s_portal, 0.5, "cave"), "whisper": (s_whisper, 0.6, "cave"),
    "heartbeat": (s_heartbeat, 0, "room"), "death_sting": (s_death_sting, 0.6, "cave"),
    "ui_click": (s_ui_click, 0, "room"), "ui_move": (s_ui_move, 0, "room"), "ui_error": (s_ui_error, 0, "room"),
    "weeper_cry": (s_weeper_cry, 0.5, "cave"), "weeper_scream": (s_weeper_scream, 0.5, "cave"),
}
for _m in ["ghoul", "crawler", "drip", "shade", "foreman", "weeper", "warden"]:
    for _k in ["idle", "alert", "attack", "hurt", "death"]:
        _fn = globals()["s_%s_%s" % (_m, _k)]
        _wet = 0.45 if _m in ("shade", "weeper", "warden") else 0.2
        SFX["%s_%s" % (_m, _k)] = (_fn, _wet, "cave")


# ------------------------------------------------------------------ music
def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)


class Track:
    def __init__(self, secs, sr=SRM):
        self.sr = sr
        self.n = n_of(secs, sr)
        self.secs = self.n / sr
        self.L = zeros(self.n)
        self.R = zeros(self.n)

    def q(self, f):          # frequency with a whole number of cycles in the loop -> seamless
        return max(1, round(f * self.secs)) / self.secs

    def add(self, x, at=0.0, g=1.0, pan=0.0):
        a = n_of(at, self.sr) if at > 0 else 0
        gl, gr = g * math.sqrt(0.5 * (1 - pan)), g * math.sqrt(0.5 * (1 + pan))
        mix_in(self.L, x, a, gl, wrap=True)
        mix_in(self.R, x, a, gr, wrap=True)

    def loopfilt(self, fn, x):
        y = fn(x + x)
        return y[len(x):]


def m_drone(tr, freqs, cut=220.0, lfo=16.0, g=0.25, shape="saw", detune=0.004):
    for f in freqs:
        for k, dt in enumerate((-detune, 0.0, detune)):
            x = osc(tr.n, tr.q(f * (1 + dt)), shape, tr.sr, rnd())
            per = tr.secs / max(1, round(tr.secs / lfo))
            x = tr.loopfilt(lambda s: lpq_sweep(s, lambda t: cut * (1 + 0.45 * sin(TAU * t / per + k)), 0.8, tr.sr), x)
            tr.add(x, 0, g / 3, pan=(k - 1) * 0.5)


def m_pad_note(d, f, sr=SRM, a=2.5, r=3.0, bright=900.0, shape="tri"):
    n = n_of(d, sr)
    x = zeros(n)
    for dt in (-0.003, 0.0, 0.0035):
        mix_in(x, osc(n, lambda t, ff=f * (1 + dt): ff * (1 + 0.003 * sin(TAU * 4.8 * t)), shape, sr, rnd()), 0, 0.33)
    x = lpq(x, bright, 0.7, sr)
    return mul(x, env_asr(n, a, r, sr))


def m_bowed(d, f, sr=SRM, a=0.6, r=1.2, vib=0.006):
    n = n_of(d, sr)
    x = osc(n, lambda t: f * (1 + vib * min(1, t / 1.2) * sin(TAU * 5.2 * t)), "saw", sr, rnd())
    x = lpq(x, min(3200, f * 6), 0.8, sr)
    body = bp(x, 420, 1.5, sr)
    y = mix_in(list(x), body, 0, 0.8)
    return mul(y, env_asr(n, a, r, sr))


def m_choir(d, f, vowel="a", sr=SRM, voices=2):
    out = zeros(n_of(d, sr))
    for k in range(voices):
        v = vocal(d, f * (1 + (k - 0.5) * 0.006), vowel, None, breath=0.18, jitter=0.01, fscale=1.0 + 0.05 * k,
                  vib=(5.0 + k * 0.4, 0.008), sr=sr, q=6.0)
        mix_in(out, v, 0, 1.0 / voices)
    return mul(out, env_asr(len(out), 1.2, 1.8, sr))


def m_wind(tr, g=0.05, lo=250, hi=900, per=21.0):
    x = noise(tr.n)
    p = tr.secs / max(1, round(tr.secs / per))
    y = tr.loopfilt(lambda s: bp_sweep(s, lambda t: lo + (hi - lo) * (0.5 + 0.5 * sin(TAU * t / p)), 1.3, tr.sr), x)
    amp = [0.6 + 0.4 * sin(TAU * i / (tr.sr * p) + 1.3) for i in range(tr.n)]
    tr.add(mul(y, amp), 0, g, pan=-0.2)


def m_bells(tr, notes, count, g=0.07, decay=3.5, detune=-0.009):
    for _ in range(count):
        f = hz(random.choice(notes)) * (1 + detune)
        tr.add(bell(decay * 1.6, f, decay, sr=tr.sr, detune=0.002), rnd() * tr.secs, g * random.uniform(0.5, 1.0),
               pan=random.uniform(-0.7, 0.7))


CHORDS_DM = [[50, 53, 57, 64], [46, 53, 62, 69], [43, 50, 58, 65], [45, 52, 61, 70]]


def mu_menu(calm=False):
    random.seed(11 if not calm else 12)
    tr = Track(64.0)
    m_drone(tr, [hz(26), hz(33)], 160 if calm else 190, 16, 0.22 if calm else 0.3)
    for k in range(8):
        ch = CHORDS_DM[k % 4]
        for j, m in enumerate(ch):
            tr.add(m_pad_note(9.5, hz(m), tr.sr, 2.5, 3.5, 700 if calm else 950), k * 8.0, 0.11, pan=(j - 1.5) * 0.35)
    if not calm:
        mel = [(16, 69, 3), (19.5, 65, 2.5), (22.5, 64, 4.5), (32, 69, 2), (34.5, 70, 3), (38, 69, 2), (40.5, 65, 3.5),
               (48, 62, 3), (51.5, 64, 2.5), (54.5, 61, 6)]
        for at, m, d in mel:
            tr.add(m_bowed(d + 1.0, hz(m - 12), tr.sr), at, 0.16, pan=0.15)
    m_bells(tr, [74, 77, 81, 86], 9 if not calm else 12, 0.06)
    m_wind(tr, 0.035)
    return tr, 0.55


def mu_mine():
    random.seed(21)
    tr = Track(64.0)
    m_drone(tr, [hz(24), hz(25)], 150, 21, 0.33)
    for _ in range(7):   # creaking timbers
        d = random.uniform(1.0, 2.2)
        n = n_of(d, tr.sr)
        c = bp_sweep(noise(n), lambda t, a=random.uniform(250, 500), b=random.uniform(500, 1100): a + (b - a) * t / d, 14,
                     tr.sr)
        tr.add(mul(c, env_bell(n, 1.0)), rnd() * tr.secs, 0.08, pan=random.uniform(-0.8, 0.8))
    for _ in range(9):   # distant pick strikes
        tr.add(metal(1.4, [random.uniform(700, 900), random.uniform(1600, 2100), random.uniform(3100, 3500)], 0.4,
                     tr.sr, 0.4), rnd() * tr.secs, 0.05, pan=random.uniform(-0.9, 0.9))
    for at in (6, 22, 38, 54):   # slow low piano-like notes
        tr.add(bell(6, hz(random.choice([36, 37, 39, 42])), 2.4, ((1, 1.0), (2.0, 0.4), (3.0, 0.2), (4.1, 0.08)), tr.sr),
               at, 0.12)
    rum = tr.loopfilt(lambda s: lp(s, 55, tr.sr), noise(tr.n))
    tr.add(scale(rum, 4.0), 0, 0.12)
    m_wind(tr, 0.04, 200, 650)
    return tr, 0.65


def mu_weep():
    random.seed(31)
    tr = Track(64.0)
    m_drone(tr, [hz(28)], 170, 16, 0.25)
    for _ in range(46):   # water drips
        f = random.uniform(1300, 2300)
        n = n_of(0.08, tr.sr)
        tr.add(mul(osc(n, glide(f * 1.6, f * 0.7, 0.012), "sin", tr.sr), env_ad(n, 0.001, 0.025, tr.sr)), rnd() * tr.secs,
               0.05, pan=random.uniform(-0.9, 0.9))
    for at, m in ((4, 76), (14, 77), (26, 76), (34, 75), (44, 77), (54, 76)):   # ghostly "oo" voices, minor seconds
        tr.add(m_choir(9.0, hz(m - 12), "u", tr.sr), at, 0.11, pan=random.uniform(-0.6, 0.6))
    stream = tr.loopfilt(lambda s: bp(s, 1200, 0.6, tr.sr), noise(tr.n))
    tr.add(stream, 0, 0.018, pan=0.4)
    m_bells(tr, [76, 79, 83], 5, 0.04)
    return tr, 0.7


def mu_bone():
    random.seed(41)
    tr = Track(64.0)
    m_drone(tr, [hz(33), hz(39)], 140, 32, 0.28)
    sub = osc(tr.n, tr.q(41.2), "sin", tr.sr)
    throb = [0.5 + 0.5 * sin(TAU * i / (tr.sr * 2.0)) ** 8 for i in range(tr.n)]
    tr.add(mul(sub, throb), 0, 0.3)
    for _ in range(14):   # bone rattles
        d = random.uniform(0.4, 1.0)
        n = n_of(d, tr.sr)
        tr.add(mul(bp(crackle(n, 0.05), random.uniform(1800, 3500), 1.0, tr.sr), env_bell(n, 1.0)), rnd() * tr.secs, 0.12,
               pan=random.uniform(-0.9, 0.9))
    for _ in range(5):   # scrapes
        d = random.uniform(1.5, 3.0)
        n = n_of(d, tr.sr)
        s = bp_sweep(noise(n), lambda t, a=random.uniform(600, 900): a + 300 * sin(TAU * 3 * t), 9, tr.sr)
        tr.add(mul(s, env_bell(n, 1.0)), rnd() * tr.secs, 0.06, pan=random.uniform(-0.8, 0.8))
    m_bells(tr, [63, 69, 75], 6, 0.05, 4.0, -0.02)
    return tr, 0.6


def mu_veil():
    random.seed(51)
    tr = Track(64.0)
    m_drone(tr, [hz(23)], 120, 32, 0.3, "sin")
    for m in (81, 82, 88, 93):   # shimmering high glass
        for k in range(2):
            x = osc(tr.n, tr.q(hz(m) * (1 + (k - 0.5) * 0.004)), "sin", tr.sr, rnd())
            per = tr.secs / random.choice([4, 8, 16])
            amp = [0.5 + 0.5 * sin(TAU * i / (tr.sr * per) + rnd() * 6) for i in range(tr.n)]
            tr.add(mul(x, amp), 0, 0.022, pan=(k - 0.5) * 1.2)
    for at in range(2, 64, 8):   # reversed swells
        d = 3.5
        n = n_of(d, tr.sr)
        sw = mul(bp(noise(n), random.uniform(500, 1400), 1.5, tr.sr), [(i / n) ** 3 for i in range(n)])
        tr.add(sw, at, 0.12, pan=random.uniform(-0.7, 0.7))
    for _ in range(6):   # whispery breaths
        d = random.uniform(1.5, 3.0)
        v = vocal(d, 150, random.choice(["u", "i", "e"]), random.choice(["o", "a"]), breath=1.0, sr=tr.sr, q=6)
        tr.add(mul(hp(v, 700, tr.sr), env_bell(len(v), 1.4)), rnd() * tr.secs, 0.1, pan=random.uniform(-0.9, 0.9))
    tr.add(m_choir(16, hz(57), "o", tr.sr), 8, 0.08)
    tr.add(m_choir(16, hz(58), "o", tr.sr), 40, 0.08)
    return tr, 0.8


def _drum(sr, big=1.0):
    d = 0.9 * big
    n = n_of(d, sr)
    t = thump(d, 85 * (1.1 - 0.15 * big), 44, 0.04, 0.22 * big, sr)
    sk = mul(lp(noise(n), 1200, sr), env_ad(n, 0.0008, 0.03, sr))
    return dist(mix_in(t, sk, 0, 0.35), 1.6)


def _hit(sr):
    n = n_of(0.35, sr)
    s = mul(bp(noise(n), 1600, 0.9, sr), env_ad(n, 0.001, 0.07, sr))
    m = metal(0.35, [410, 990, 1730], 0.12, sr, 0.2)
    return mix_in(s, m, 0, 0.4)


def mu_fight():
    random.seed(61)
    bpm = 100.0
    beat = 60.0 / bpm
    tr = Track(16 * 4 * beat)
    big, small, hit = _drum(tr.sr, 1.0), _drum(tr.sr, 0.7), _hit(tr.sr)
    bass = [38, 38, 41, 38, 39, 38, 36, 38]
    for bar in range(16):
        b0 = bar * 4 * beat
        for at, g, d in ((0, 1.0, big), (1.5, 0.6, small), (2, 0.85, big), (3.5, 0.6, small)):
            tr.add(d, b0 + at * beat, g * 0.95, pan=random.uniform(-0.15, 0.15))
        if bar % 2 == 1:
            tr.add(hit, b0 + 1 * beat, 0.18, 0.3)
            tr.add(hit, b0 + 3 * beat, 0.22, -0.3)
        for k in range(8):
            f = hz(bass[k])
            n = n_of(beat * 0.48, tr.sr)
            x = lpq(osc(n, f, "saw", tr.sr), 600, 1.2, tr.sr)
            tr.add(mul(x, env_ad(n, 0.004, 0.09, tr.sr)), b0 + k * beat * 0.5, 0.17)
        if bar % 4 == 0:
            for j, m in enumerate((50, 51, 57, 62)):
                tr.add(m_bowed(4 * beat * 2, hz(m), tr.sr, 0.8, 1.6), b0, 0.07, pan=(j - 1.5) * 0.4)
            for m in (38, 45, 50, 53):
                n = n_of(1.4, tr.sr)
                x = lpq_sweep(osc(n, hz(m), "saw", tr.sr), lambda t: 300 + 2200 * exp(-t / 0.3), 1.0, tr.sr)
                tr.add(dist(mul(x, env_ad(n, 0.01, 0.5, tr.sr)), 1.5), b0, 0.07)
    m_drone(tr, [hz(26)], 200, tr.secs / 2, 0.18)
    return tr, 0.35


def mu_boss():
    random.seed(71)
    bpm = 120.0
    beat = 60.0 / bpm
    tr = Track(16 * 4 * beat)
    big, small, hit = _drum(tr.sr, 1.3), _drum(tr.sr, 0.8), _hit(tr.sr)
    chords = [[50, 53, 57], [46, 50, 53], [43, 46, 50], [45, 49, 52]]
    for bar in range(16):
        b0 = bar * 4 * beat
        for at, g, d in ((0, 1.0, big), (0.75, 0.5, small), (1.5, 0.7, small), (2, 1.0, big), (2.5, 0.6, small),
                         (3, 0.8, big), (3.5, 0.5, small), (3.75, 0.5, small)):
            tr.add(d, b0 + at * beat, g * 0.9, pan=random.uniform(-0.2, 0.2))
        tr.add(hit, b0 + 1 * beat, 0.2, 0.3)
        tr.add(hit, b0 + 3 * beat, 0.24, -0.3)
        trem = [62, 65, 69, 63][bar % 4]
        n = n_of(4 * beat, tr.sr)
        x = lpq(osc(n, hz(trem), "saw", tr.sr), 2500, 0.8, tr.sr)
        tr.add(mul(x, [0.55 + 0.45 * sin(TAU * 8 / beat * i / tr.sr) for i in range(n)]), b0, 0.05, 0.35)
        if bar % 4 == 0:
            ch = chords[(bar // 4) % 4]
            for j, m in enumerate(ch):
                tr.add(m_choir(4 * 4 * beat + 1.5, hz(m + 12), "a", tr.sr), b0, 0.12, pan=(j - 1) * 0.5)
            tr.add(thump(2.5, 55, 25, 0.15, 0.7, tr.sr), b0, 0.5)
    m_drone(tr, [hz(26), hz(32)], 220, tr.secs / 2, 0.2)
    return tr, 0.45


MUSIC = {"menu": lambda: mu_menu(False), "calm": lambda: mu_menu(True), "mine": mu_mine, "weep": mu_weep,
         "bone": mu_bone, "veil": mu_veil, "fight": mu_fight, "boss": mu_boss}


def save_music(name, tr, wet):
    _, _, hall = ir_paths()
    dry = os.path.join(TMP, name + "_dry.wav")
    wetp = os.path.join(TMP, name + "_wet.wav")
    peak = max(1e-9, max(max(abs(v) for v in tr.L), max(abs(v) for v in tr.R)))
    L = [v / peak * 0.7 for v in tr.L]
    R = [v / peak * 0.7 for v in tr.R]
    write_wav(dry, [L + L, R + R], tr.sr)          # doubled: the second copy carries the reverb tail of the first
    fc = (f"[0:a]asplit[d][w];[w][1:a]afir=irnorm=-1:gtype=-1,volume={ir_gain(hall):.4f}[r];"
          f"[d][r]amix=inputs=2:weights=1 {wet}:normalize=0")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", dry, "-i", hall, "-filter_complex", fc,
                    "-ar", str(tr.sr), wetp], check=True)
    (wl, wr), sr = read_wav(wetp)
    n = tr.n
    wl, wr = wl[n:2 * n], wr[n:2 * n]
    if len(wl) < n:
        wl += [0.0] * (n - len(wl))
        wr += [0.0] * (n - len(wr))
    pk = max(1e-9, max(max(abs(v) for v in wl), max(abs(v) for v in wr)))
    loopwav = os.path.join(TMP, name + "_loop.wav")
    write_wav(loopwav, [[v / pk * 0.85 for v in wl], [v / pk * 0.85 for v in wr]], sr)
    dst = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", loopwav, "-c:a", "vorbis", "-strict", "-2",
                    "-q:a", "6", dst], check=True)
    return dst


# ------------------------------------------------------------------ studio intro (a one-shot sting, not a loop)
INTRO_HIT = 1.5     # seconds: the logo appears here (scripts/ui/splash.gd uses the same time)


def mu_intro():
    """PB Studios logo sting: a rising shimmer, a deep hit with a bright chord when the logo pops in,
    a bell arpeggio while the name writes itself, then a soft glow that fades out."""
    sr = SRM
    secs = 8.0
    n = n_of(secs, sr)
    L, R = zeros(n), zeros(n)

    def put(x, at, g=1.0, pan=0.0):
        a = n_of(at, sr) if at > 0 else 0
        mix_in(L, x, a, g * math.sqrt(0.5 * (1 - pan)))
        mix_in(R, x, a, g * math.sqrt(0.5 * (1 + pan)))

    H = INTRO_HIT
    # 1. riser: airy noise sweeping up, a low swell under it and sparkles getting denser
    nr = n_of(H, sr)
    for side in (-0.6, 0.6):
        rz = bp_sweep(noise(nr), lambda t: 250 * (22 ** (t / H)), 1.1, sr)
        put(mul(rz, [(i / nr) ** 2.4 for i in range(nr)]), 0, 0.85, side)
    sw = osc(nr, lambda t: 55 + 55 * (t / H) ** 2, "sin", sr)
    put(mul(sw, [(i / nr) ** 2 for i in range(nr)]), 0, 0.5)
    for _ in range(26):
        t0 = H * (1 - rnd() ** 2) * 0.97
        put(bell(1.2, random.choice([2349, 2637, 2960, 3520, 3951]), 0.25, sr=sr), t0, 0.05 + 0.08 * t0 / H,
            random.uniform(-0.8, 0.8))
    # 2. the hit
    put(thump(3.5, 95, 31, 0.09, 1.2, sr), H, 1.5)
    nt = n_of(0.25, sr)
    put(mul(lp(noise(nt), 4200, sr), env_ad(nt, 0.0008, 0.045, sr)), H, 0.9)
    chord = [38, 45, 50, 54, 57, 64, 69]            # D add9, wide and open
    for k, m in enumerate(chord):
        f = hz(m)
        nd = n_of(5.5, sr)
        for dt, pan in ((-0.004, -0.5), (0.0, 0.0), (0.0045, 0.5)):
            x = osc(nd, f * (1 + dt), "saw", sr, rnd())
            x = lpq_sweep(x, lambda t: 650 + 5200 * exp(-t / 0.55), 0.8, sr)
            put(mul(x, env_ad(nd, 0.004, 1.9, sr, hold=0.08)), H, 0.12 * (1.3 if m < 50 else 1.0), pan * (0.4 + k * 0.08))
    for m, pan in ((74, -0.3), (81, 0.3), (90, 0.0)):
        put(bell(4.0, hz(m), 2.2, sr=sr, detune=0.002), H, 0.22, pan)
    # 3. a warm pad that swells under everything
    for m in (50, 57, 62, 66):
        put(m_pad_note(5.6, hz(m), sr, a=0.9, r=2.6, bright=1300), H + 0.1, 0.16, random.uniform(-0.5, 0.5))
    # 4. bells climbing while the name appears
    for i, m in enumerate([74, 76, 78, 81, 83, 86]):
        put(bell(2.5, hz(m), 1.3, sr=sr, detune=0.002), H + 0.55 + i * 0.16, 0.13, -0.5 + i * 0.2)
    # 5. final glow and a soft breath out as the logo fades
    for m, pan in ((86, -0.4), (93, 0.4)):
        put(bell(4.0, hz(m), 2.5, sr=sr), H + 2.0, 0.08, pan)
    no = n_of(1.6, sr)
    put(mul(bp_sweep(noise(no), lambda t: 2500 - 1500 * t / 1.6, 1.0, sr), env_bell(no, 1.5)), H + 3.9, 0.12)
    return L, R, sr


def save_sting(name, L, R, sr, wet):
    _, _, hall = ir_paths()
    dry = os.path.join(TMP, name + "_dry.wav")
    wetp = os.path.join(TMP, name + "_wet.wav")
    pk = max(1e-9, max(max(abs(v) for v in L), max(abs(v) for v in R)))
    write_wav(dry, [[v / pk * 0.7 for v in L], [v / pk * 0.7 for v in R]], sr)
    fc = (f"[0:a]apad=pad_dur=3,asplit[d][w];[w][1:a]afir=irnorm=-1:gtype=-1,volume={ir_gain(hall):.4f}[r];"
          f"[d][r]amix=inputs=2:weights=1 {wet}:normalize=0")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", dry, "-i", hall, "-filter_complex", fc,
                    "-ar", str(sr), wetp], check=True)
    (wl, wr), sr2 = read_wav(wetp)
    thr = 0.002 * max(max(abs(v) for v in wl), max(abs(v) for v in wr))
    end = len(wl)
    while end > 1 and abs(wl[end - 1]) < thr and abs(wr[end - 1]) < thr:
        end -= 1
    wl, wr = fade(wl[:end], 0.0005, 0.6, sr2), fade(wr[:end], 0.0005, 0.6, sr2)
    pk = max(1e-9, max(max(abs(v) for v in wl), max(abs(v) for v in wr)))
    out = os.path.join(TMP, name + "_final.wav")
    write_wav(out, [[v / pk * 0.89 for v in wl], [v / pk * 0.89 for v in wr]], sr2)
    dst = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", out, "-c:a", "vorbis", "-strict", "-2",
                    "-q:a", "7", dst], check=True)
    return dst


STINGS = {"intro": (mu_intro, 0.4)}


# ------------------------------------------------------------------ driver
def job(name):
    random.seed(sum(ord(c) * (i + 1) for i, c in enumerate(name)))
    try:
        if name in SFX:
            fn, wet, space = SFX[name]
            return save_sfx(name, fn(), wet, space)
        if name in STINGS:
            fn, wet = STINGS[name]
            L, R, sr = fn()
            return save_sting(name, L, R, sr, wet)
        tr, wet = MUSIC[name]()
        return save_music(name, tr, wet)
    except Exception as e:      # keep going, report at the end
        return "FAILED %s: %r" % (name, e)


def main():
    os.makedirs(OUT, exist_ok=True)
    ir_paths()
    names = sys.argv[1:] or (list(MUSIC) + list(STINGS) + list(SFX))
    names.sort(key=lambda s: 0 if s in MUSIC else 1)      # long jobs first
    with Pool(max(2, (os.cpu_count() or 4) - 1)) as p:
        for r in p.imap_unordered(job, names):
            print(r, flush=True)


if __name__ == "__main__":
    main()
