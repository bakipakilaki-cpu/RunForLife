#!/usr/bin/env python3
"""Expressive, human-sounding voices for every spoken line (Chatterbox, Resemble AI, MIT licence).

Each character has his own made-up voice: a short reference clip rendered once with Kokoro
(no real person's voice). Chatterbox copies the timbre of that clip and speaks each line with
emotion (fear, urgency, whispering) instead of a flat text-to-speech reading.

    ~/.cache/runforlife_tts/venv/bin/python    tools/make_voices.py --refs          # 1. reference clips (Kokoro)
    ~/.cache/runforlife_tts/cb_venv/bin/python tools/make_voices_chatterbox.py      # 2. every line not yet done by Chatterbox
    ~/.cache/runforlife_tts/cb_venv/bin/python tools/make_voices_chatterbox.py --force  # redo all of them

It can be stopped at any time: the next run carries on where it stopped (done lines are listed in DONE).
At the end Godot re-imports the new files, so the game uses them.
"""
import os, sys, tempfile, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_voices as mv  # noqa: E402  (line collection, file names, ffmpeg shaping)

REFS = os.path.expanduser("~/.cache/runforlife_tts/refs")
DONE = os.path.expanduser("~/.cache/runforlife_tts/cb_done.txt")
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# exaggeration (emotion), cfg weight (lower = slower, more deliberate), temperature
STYLE = {
    "Vuk":      (0.55, 0.45, 0.75),
    "Stefan":   (0.50, 0.45, 0.75),
    "Luka":     (0.65, 0.40, 0.80),
    "Narrator": (0.40, 0.30, 0.70),
}
EQ = {
    "Vuk": "highpass=f=60,lowshelf=f=150:g=1.5", "Stefan": "highpass=f=70,lowshelf=f=170:g=1",
    "Luka": "highpass=f=130,highshelf=f=7500:g=-1.5", "Narrator": "highpass=f=60,lowshelf=f=180:g=1.5",
}


def main():
    import torch, perth
    if getattr(perth, "PerthImplicitWatermarker", None) is None:
        perth.PerthImplicitWatermarker = perth.DummyWatermarker      # the watermark module fails to import on macOS
    import torchaudio as ta
    from chatterbox.tts import ChatterboxTTS
    force = "--force" in sys.argv
    done = set()
    if os.path.exists(DONE) and not force:
        done = set(open(DONE).read().split())
    jobs = sorted(mv.collect())
    todo = [j for j in jobs if mv.key(*j) not in done]
    print(f"{len(jobs)} lines, {len(todo)} to render", flush=True)
    if not todo:
        _import()
        return
    dev = "mps" if torch.backends.mps.is_available() else "cpu"
    model = ChatterboxTTS.from_pretrained(device=dev)
    conds = {}
    tmp = tempfile.mkdtemp()
    t0 = time.time()
    for n, (who, text) in enumerate(todo):
        if who not in conds:
            model.prepare_conditionals(os.path.join(REFS, who + ".wav"), exaggeration=STYLE[who][0])
            conds[who] = model.conds
        model.conds = conds[who]
        ex, cfg, temp = STYLE[who]
        if text.endswith("!"):
            ex = min(ex + 0.15, 0.9)
        if "..." in text:
            cfg = 0.3
        words = len(text.split())
        want = 0.24 * words + 0.3              # anything much shorter was cut off
        best = None
        for attempt in range(3):
            torch.manual_seed(1000 + n * 7 + attempt)
            wav = model.generate(text, exaggeration=ex, cfg_weight=cfg, temperature=temp)
            dur = wav.shape[-1] / model.sr
            if best is None or dur > best[1]:
                best = (wav, dur)
            if dur >= want:
                break
        raw = os.path.join(tmp, f"{n}.wav")
        ta.save(raw, best[0].cpu(), model.sr)
        mv.shape(raw, os.path.join(mv.OUT, mv.key(who, text) + ".mp3"), 1.0, EQ[who], model.sr, False)
        with open(DONE, "a") as f:
            f.write(mv.key(who, text) + "\n")
        print(f"  {n + 1}/{len(todo)} {who}: {text[:50]}  ({best[1]:.1f}s)  {time.time() - t0:.0f}s", flush=True)
    print("all lines done", flush=True)
    _import()


def _import():
    """Let Godot pick up the new voice files."""
    import shutil, subprocess
    godot = shutil.which("godot") or "/opt/homebrew/bin/godot"
    print("Godot import...", flush=True)
    subprocess.run([godot, "--headless", "--path", ROOT, "--import"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    print("done. Start the game: the new voices are in.", flush=True)


if __name__ == "__main__":
    main()
