"""Install a private, size-bounded planet surface library from the purchased pack.

python tools/install_playswap_planets.py /path/to/extracted/space-pack
Requires Pillow. No network or public asset writes.
"""
import argparse
import json
import re
import shutil
import tempfile
from pathlib import Path
from PIL import Image

PROJECT = Path(__file__).resolve().parents[1]
SKINS = (
    "archipelago ash autumn canyon city colony coral crystal deep-ocean desert eyeball fungal "
    "gas-amber gas-azure gas-mint gas-violet ice irradiated jungle lava mercury red "
    "ringed-gold ringed-ice salt storm swamp terra toxic"
).split()

def install(source, target, replace):
    if target.exists() and not replace:
        raise ValueError(f"{target} already exists; use --replace for this generated directory only")
    for skin in SKINS:
        if not (source / "textures/worlds" / (skin + "-colour.jpg")).is_file():
            raise ValueError(f"Missing licensed texture: {skin}")
    if not (source / "LICENSE.txt").is_file():
        raise ValueError("Use the extracted purchased Space Pack folder")
    target.parent.mkdir(parents=True, exist_ok=True)
    samples = {}
    with tempfile.TemporaryDirectory(prefix="planets-", dir=target.parent) as temp:
        dest = Path(temp)
        for tier in ("map", "detail"):
            (dest / tier).mkdir()
            for skin in SKINS:
                samples.setdefault(skin, {})[tier] = {}
                for channel in (("colour", "clouds", "emission") if tier == "map" else ("colour", "clouds", "emission", "normal", "orm")):
                    path = source / "textures/worlds" / (skin + "-" + channel + (".png" if channel == "clouds" else ".jpg"))
                    if not path.is_file():
                        continue
                    out = dest / tier / (skin + "-" + channel + (".webp" if channel == "clouds" else ".jpg"))
                    with Image.open(path) as im:
                        cap = 1024 if tier == "map" and channel == "colour" else 512 if tier == "map" else 1024 if channel == "orm" else 2048
                        if channel == "clouds":
                            im = im.convert("RGBA")
                            im.thumbnail((cap, cap), Image.Resampling.LANCZOS)
                            im.save(out, "WEBP", quality=86, method=5)
                        elif im.width <= cap and im.height <= cap and tier == "detail":
                            shutil.copyfile(path, out)
                        else:
                            im = im.convert("RGB")
                            im.thumbnail((cap, cap), Image.Resampling.LANCZOS)
                            im.save(out, "JPEG", quality=91, optimize=False, subsampling=0)
                        samples[skin][tier][channel] = list(im.size)
        for skin in ("ringed-gold", "ringed-ice"):
            ring = source / "textures/worlds" / (skin + "-ring.png")
            if ring.is_file():
                shutil.copyfile(ring, dest / "detail" / ring.name)
        (dest / "build-report.json").write_text(json.dumps(samples, indent=2))
        shutil.copyfile(source / "LICENSE.txt", dest / "LICENSE.txt")
        if target.exists():
            shutil.rmtree(target)
        dest.rename(target)
    return samples

def tune_imports(target):
    """Call after the first Godot import, then reimport; never touch public files."""
    files = list(target.rglob("*.import"))
    if not files:
        raise ValueError("Open/import the private overlay in Godot first")
    for path in files:
        text = path.read_text()
        settings = {
            "compress/mode": "2",
            "compress/high_quality": "true" if path.parent.name == "detail" and "-colour." in path.name else "false",
            "compress/normal_map": "1" if "-normal." in path.name else "2",
            "mipmaps/generate": "true",
            "detect_3d/compress_to": "0",
        }
        for key, value in settings.items():
            text, count = re.subn(r"^" + re.escape(key) + r"=.*$", key + "=" + value, text, flags=re.MULTILINE)
            if count != 1:
                raise ValueError(f"{path}: missing import setting {key}")
        path.write_text(text)
    print(f"Tuned {len(files)} private texture imports for VRAM compression and mipmaps.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, nargs="?")
    parser.add_argument("--tune-imports", action="store_true")
    parser.add_argument("--replace", action="store_true")
    args = parser.parse_args()
    target = PROJECT / "private/planets/playswap"
    if args.tune_imports:
        tune_imports(target)
    else:
        if args.source is None:
            parser.error("Provide the extracted purchased source folder")
        report = install(args.source.resolve(), target, args.replace)
        print(f"Installed {len(report)} licensed planet surfaces, with compact map and detailed battle tiers.")
