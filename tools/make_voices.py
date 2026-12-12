#!/usr/bin/env python3
"""Pre-render every spoken line of the game (father, son, narrator) to MP3.

Finds the dialogue in the GDScript sources and speaks each line with the
Kokoro neural voice model (natural, offline), then shapes it lightly with
ffmpeg. Without Kokoro it falls back to the macOS `say` voices.
The game looks the files up by  <who>_<md5(who|text)[:12]>.mp3  and falls back
to live text-to-speech for any line that has no file.

    ~/.cache/runforlife_tts/venv/bin/python tools/make_voices.py           # missing lines only
    ~/.cache/runforlife_tts/venv/bin/python tools/make_voices.py --force   # re-render all

Kokoro setup (one time): a venv with  pip install kokoro-onnx soundfile  and the
model files kokoro-v1.0.onnx + voices-v1.0.bin (github.com/thewh1teagle/kokoro-onnx
releases) in ~/.cache/runforlife_tts/models  (or set RFL_KOKORO_DIR).
"""
import hashlib, os, re, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "audio", "vo")
SPEAKERS = {"Vuk", "Stefan", "Luka", "Narrator"}
KOKORO_DIR = os.environ.get("RFL_KOKORO_DIR", os.path.expanduser("~/.cache/runforlife_tts/models"))

# Kokoro: voice mix {name: weight}, speed, pitch/formant factor, ffmpeg filter
KOKORO = {
    "Vuk":      ({"am_onyx": 0.75, "am_fenrir": 0.25}, 0.92, 1.00, "highpass=f=60,lowshelf=f=150:g=2"),
    "Stefan":   ({"am_michael": 0.7, "bm_lewis": 0.3}, 0.95, 1.00, "highpass=f=70,lowshelf=f=170:g=1"),
    "Luka":     ({"af_sky": 0.8, "am_puck": 0.2},      1.00, 1.14, "highpass=f=140,highshelf=f=7000:g=-2"),
    "Narrator": ({"bm_george": 1.0},                   0.88, 0.97, "highpass=f=60,lowshelf=f=180:g=2"),
}
# fallback: macOS voice, words per minute, pitch factor, extra ffmpeg filter
VOICES = {
    "Vuk":      ("Daniel",   150, 0.80, "lowshelf=f=180:g=4,highshelf=f=5000:g=-3"),
    "Stefan":   ("Daniel",   160, 0.90, "lowshelf=f=200:g=2,highshelf=f=5200:g=-2"),
    "Luka":     ("Samantha", 178, 1.07, "highpass=f=170,highshelf=f=6000:g=-2"),
    "Narrator": ("Moira",    138, 0.88, "lowshelf=f=200:g=3,highshelf=f=6000:g=-4"),
}
FORCE = "--force" in sys.argv
_kok = None


def kokoro():
    global _kok
    if _kok is None:
        try:
            from kokoro_onnx import Kokoro
            _kok = Kokoro(os.path.join(KOKORO_DIR, "kokoro-v1.0.onnx"), os.path.join(KOKORO_DIR, "voices-v1.0.bin"))
        except Exception as e:  # noqa: BLE001
            print("Kokoro not available, using macOS voices:", e)
            _kok = False
    return _kok


def unescape(s: str) -> str:
    return s.replace('\\"', '"').replace("\\n", " ").replace("\\'", "'")


def collect() -> set:
    lines = set()
    pair = re.compile(r'\[\s*"(Vuk|Stefan|Luka|Narrator|Dad)"\s*,\s*"((?:[^"\\]|\\.)*)"\s*\]')
    sayc = re.compile(r'\bsay\(\s*(.+)$')
    strs = re.compile(r'"((?:[^"\\]|\\.)*)"')
    for dp, _, fs in os.walk(os.path.join(ROOT, "scripts")):
        for f in fs:
            if not f.endswith(".gd"):
                continue
            src = open(os.path.join(dp, f), encoding="utf-8").read().split("\n")
            in_idle = False
            for ln in src:
                for who, text in pair.findall(ln):
                    lines.add((who, unescape(text)))
                if "func son_idle_line" in ln:
                    in_idle = True
                elif ln.startswith("func "):
                    in_idle = False
                if in_idle:
                    m = re.match(r'\s*\[\s*"((?:[^"\\]|\\.)*)"\s*,\s*"((?:[^"\\]|\\.)*)"\s*\]', ln)
                    if m:
                        lines.add(("Luka", unescape(m.group(1))))
                        lines.add(("Dad", unescape(m.group(2))))
                m = sayc.search(ln)
                if m and "func say" not in ln:
                    args = m.group(1)
                    first = args.split(",", 1)[0].strip()
                    fm = re.fullmatch(r'"(\w+)"', first)
                    who = fm.group(1) if fm else "Dad"
                    anyone = (not fm) and "hero_name()" in first and "dad" not in first
                    if fm and who not in SPEAKERS and who != "Dad":
                        continue
                    rest = args.split(",", 1)[1] if "," in args else ""
                    for t in strs.findall(rest):
                        t = unescape(t)
                        if len(t.split()) >= 2 or t.endswith(("!", "?", ".")):
                            lines.add((who, t))
                            if anyone:
                                lines.add(("Luka", t))
    out = set()
    for who, text in lines:
        if len(text.split()) < 2 and not text.endswith(("!", "?", ".")):
            continue
        if who in ("Dad", "Vuk"):          # Vuk's lines are spoken by Stefan when he is chosen
            out.add(("Vuk", text))
            out.add(("Stefan", text))
        else:
            out.add((who, text))
    return out


def key(who: str, text: str) -> str:
    return who + "_" + hashlib.md5((who + "|" + text).encode("utf-8")).hexdigest()[:12]


def shape(src: str, dst: str, pitch: float, eq: str, sr: int, tempo_fix: bool) -> None:
    af = f"aresample={sr},asetrate={sr}*{pitch:.3f},aresample=44100,"
    if tempo_fix and abs(pitch - 1.0) > 0.001:
        af += f"atempo={1.0 / pitch:.3f},"
    af += (f"{eq},acompressor=threshold=-20dB:ratio=2.5:attack=8:release=150,"
           f"aecho=0.9:0.6:31|53:0.07|0.04,"
           f"silenceremove=start_periods=1:start_threshold=-50dB,loudnorm=I=-17:TP=-2")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", src, "-af", af,
                    "-ac", "1", "-ar", "44100", "-c:a", "libmp3lame", "-q:a", "3", dst], check=True)


def synth(job, td):
    """Speak one line into a temp file; returns (path, sample rate, pitch, eq, needs tempo fix)."""
    who, text = job
    k = kokoro()
    if k:
        import numpy as np, soundfile as sf
        mix, speed, pitch, eq = KOKORO[who]
        style = sum(k.get_voice_style(v) * w for v, w in mix.items())
        a, sr = k.create(text, voice=style.astype(np.float32), speed=speed, lang="en-us")
        raw = os.path.join(td, "raw.wav")
        sf.write(raw, a, sr)
        return raw, sr, pitch, eq, True
    voice, rate, pitch, eq = VOICES[who]
    raw = os.path.join(td, "raw.aiff")
    subprocess.run(["say", "-v", voice, "-r", str(rate), "-o", raw, text], check=True)
    return raw, 22050, pitch, eq, True


REF_TEXT = {
    "Vuk": "Stay behind me. Whatever is down there, it will have to go through me first. We keep walking, slowly, and we do not stop.",
    "Stefan": "Listen to me, son. Breathe. We have been in worse places than this, and we always found the way out. Together.",
    "Luka": "Dad? Dad, I can hear something in the dark. It is breathing. I am scared, but I will stay close to you, I promise.",
    "Narrator": "Long ago, the miners dug too deep. The rock opened, and something on the other side was waiting for them.",
}


def make_refs():
    """Reference clips for Chatterbox: one made-up voice per character, spoken by Kokoro."""
    import numpy as np, soundfile as sf
    dst = os.path.expanduser("~/.cache/runforlife_tts/refs")
    os.makedirs(dst, exist_ok=True)
    k = kokoro()
    for who, text in REF_TEXT.items():
        mix, speed, pitch, eq = KOKORO[who]
        style = sum(k.get_voice_style(v) * w for v, w in mix.items())
        a, sr = k.create(text, voice=style.astype(np.float32), speed=speed, lang="en-us")
        raw = os.path.join(dst, who + "_raw.wav")
        sf.write(raw, a, sr)
        af = f"aresample={sr},asetrate={sr}*{pitch:.3f},aresample=24000"
        if abs(pitch - 1.0) > 0.001:
            af += f",atempo={1.0 / pitch:.3f}"
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", raw, "-af", af + ",loudnorm=I=-18",
                        "-ac", "1", os.path.join(dst, who + ".wav")], check=True)
        print("ref", who)


def main():
    if "--refs" in sys.argv:
        make_refs()
        return
    os.makedirs(OUT, exist_ok=True)
    jobs = sorted(collect())
    todo = [j for j in jobs if FORCE or not os.path.exists(os.path.join(OUT, key(*j) + ".mp3"))]
    print(f"{len(jobs)} voice lines, {len(todo)} to render")
    pool = ThreadPoolExecutor(max_workers=6)
    futs = []
    tmp = tempfile.TemporaryDirectory()
    for n, job in enumerate(todo):
        td = os.path.join(tmp.name, str(n))
        os.makedirs(td)
        raw, sr, pitch, eq, fix = synth(job, td)     # the model runs one line at a time
        dst = os.path.join(OUT, key(*job) + ".mp3")
        futs.append(pool.submit(shape, raw, dst, pitch, eq, sr, fix))
        if n % 10 == 0:
            print(f"  {n}/{len(todo)}  {job[0]}: {job[1][:60]}")
    for f in futs:
        f.result()
    pool.shutdown()
    tmp.cleanup()
    print(f"rendered {len(todo)} files into {OUT}")


if __name__ == "__main__":
    main()
