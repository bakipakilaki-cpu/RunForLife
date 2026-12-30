#!/usr/bin/env python3
"""Is every text of the game there in Serbian, with the same %s and %d in the same order?   python3 tools/check_texts.py"""
import glob, os, re, sys

os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
STR = r'"((?:[^"\\]|\\.)*)"'
words = open("scripts/autoload/words.gd", encoding="utf-8").read()
pairs = re.findall(STR + r"\s*:\s*" + STR, words[words.index("const SR"):words.index("static func setup")])
sr, bad = dict(pairs), []
if len(sr) != len(pairs):
    seen = set()
    bad += ["twice: " + k for k, _ in pairs if k in seen or seen.add(k)]

need = set()
code = {f: open(f, encoding="utf-8").read() for f in glob.glob("scripts/**/*.gd", recursive=True) if "/test/" not in f and "/bake/" not in f}
for f, s in code.items():
    if not f.endswith("words.gd"):
        need |= set(re.findall(r"\btr\(" + STR + r"\)", s))
        need |= set(re.findall(r'TranslationServer\.translate\(' + STR, s))


def table(f, name, end, take=STR):
    s = code[f]
    a = s.index("const " + name)
    return set(re.findall(take, s[a:s.index(end, a)]))


need |= table("scripts/round/logic.gd", "PHRASES", "No.\"]") | {"No."}
need |= table("scripts/ui/job.gd", "TITLES", "}", r':\s*' + STR) | table("scripts/ui/job.gd", "HELP", 'button."}', r':\s*' + STR)
need |= table("scripts/world/figure.gd", "COLOR_NAMES", "]") | table("scripts/world/harbor.gd", "BRIDGE_TO", "]") | table("scripts/ui/settings.gd", "TEXTS", "]")
need |= table("scripts/world/harbor.gd", "ISLANDS", "}", STR + r"\s*:") | table("scripts/world/harbor.gd", "RIDES", "]]", r'\[' + STR)
need |= table("scripts/ui/setup.gd", "QUICK", "\n}", r'\n\t' + STR) | table("scripts/autoload/keys.gd", "LIST", "]]", r'\["\w+", ' + STR)
need |= table("scripts/autoload/keys.gd", "MOUSE", "}", r':\s*' + STR) | {x for x in table("scripts/autoload/keys.gd", "BUTTONS", "}", r':\s*' + STR) if x.startswith("D-pad")}
extra = {"Space", "Up", "Down", "Left", "Right"}          # names of keys, from Godot

bad += ["missing: " + k for k in sorted(need - set(sr))] + ["not used: " + k for k in sorted(set(sr) - need - extra)]
sign = lambda t: re.findall(r"%[sd]|\{\w+\}", t)
bad += ["other signs: %s -> %s" % (k, v) for k, v in sr.items() if sign(k) != sign(v)]
print("\n".join(bad) or "OK: %d texts" % len(sr))
sys.exit(bool(bad))
