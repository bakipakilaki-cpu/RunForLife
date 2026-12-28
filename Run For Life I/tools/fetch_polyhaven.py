"""Downloads the CC0 Poly Haven textures and models RunForLife I uses.

Run: python3 tools/fetch_polyhaven.py
Everything lands in assets/polyhaven/. Files that already exist are skipped.
"""
import json
import os
import subprocess
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "assets", "polyhaven")

TEXTURES = [
    "rock_face_03", "dark_rock", "rock_ground_02", "mossy_rock",
    "wood_planks_dirt", "rough_wood", "rusty_metal_02",
    "brown_leather", "rough_linen", "caban", "hessian_230",
]
# texture maps: Poly Haven key -> our file name
MAPS = {"Diffuse": "diff", "nor_gl": "nor", "arm": "arm"}

MODELS = {
    "rock_face_01": "1k", "rock_face_02": "1k", "rock_07": "1k", "rock_09": "1k",
    "coast_rocks_01": "1k", "coast_land_rocks_03": "1k", "rock_moss_set_01": "1k",
    "root_cluster_01": "1k", "wooden_lantern_01": "1k", "barrel_03": "1k",
    "wooden_crate_01": "1k", "wooden_ladder": "1k", "wooden_bucket_01": "1k",
}

UA = {"User-Agent": "RunForLife-asset-fetch/1.0"}


def curl(url, out=None):
    cmd = ["curl", "-sSfL", "--retry", "3", "-A", UA["User-Agent"], url]
    if out:
        cmd += ["-o", out]
    return subprocess.run(cmd, check=True, capture_output=out is None).stdout


def get_json(url):
    return json.loads(curl(url))


def download(url, path):
    if os.path.exists(path) and os.path.getsize(path) > 0:
        return 0
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".part"
    curl(url, tmp)
    os.replace(tmp, path)
    return os.path.getsize(path)


def main():
    total = 0
    for tid in TEXTURES:
        files = get_json(f"https://api.polyhaven.com/files/{tid}")
        for key, short in MAPS.items():
            entry = files.get(key, {}).get("2k", {}).get("jpg")
            if not entry:
                print(f"  ! {tid}: no {key}")
                continue
            total += download(entry["url"], os.path.join(OUT, "textures", tid, f"{short}.jpg"))
        print(f"texture {tid} ok ({total/1e6:.0f} MB so far)")
    for mid, res in MODELS.items():
        files = get_json(f"https://api.polyhaven.com/files/{mid}")
        g = files.get("gltf", {}).get(res, {}).get("gltf")
        if not g:
            print(f"  ! {mid}: no gltf {res}")
            continue
        base = os.path.join(OUT, "models", mid)
        total += download(g["url"], os.path.join(base, os.path.basename(g["url"])))
        for rel, inc in g.get("include", {}).items():
            total += download(inc["url"], os.path.join(base, rel))
        print(f"model {mid} ok ({total/1e6:.0f} MB so far)")
    print(f"done, downloaded {total/1e6:.1f} MB")


if __name__ == "__main__":
    sys.exit(main())
