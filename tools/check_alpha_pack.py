"""Exercise all supported overlay types with public stand-ins, without owner access."""
import argparse
import json
from pathlib import Path
import shutil
import tempfile

import alpha_assets as assets
from alpha_release import Build, ROOT, configure, read_pck


def fixtures():
    poi = "private/poi/playswap/"
    source = ROOT / "third_party/quaternius_canyon"
    scene = json.loads((source / "Column_Pipes.gltf").read_bytes())
    files = {
        "private/planets/playswap/map/terra-colour.jpg": (ROOT / "docs/images/shield-uniformity.jpg").read_bytes(),
        "private/space_sfx/16-065.ogg": (ROOT / "third_party/combat_vfx/kenney/laser_pulse.ogg").read_bytes(),
        "private/music_preview/alkakrab_01.ogg": (ROOT / "tests/fixtures/music_preview/silence.ogg").read_bytes(),
        poi + "catalog.cfg": b'[sensor_relay]\nmap_scene="res://private/poi/playswap/map/sensor_relay.gltf"\n',
    }
    for item in scene["buffers"] + scene["images"]:
        path = source / item["uri"]
        item["uri"] = "sensor_relay.bin" if path.suffix == ".bin" else "textures/" + path.name
        files[poi + "map/" + item["uri"]] = path.read_bytes()
    files[poi + "map/sensor_relay.gltf"] = assets.canonical(scene)
    bundle = dict(version="1", files=[
        dict(id="fixture_" + str(i), source_version="1", status="owner-only", path=k,
             sha256=assets.digest(v), license="fixture", attribution="local test")
        for i, (k, v) in enumerate(files.items())])
    blob, _, _ = assets.assemble("audition", bundle, files)
    bundle["sha256"] = assets.digest(blob)
    return assets.unpack("audition", bundle, blob)


def check(work, args):
    args.target, args.profile = "windows", "public"
    spec = json.loads((ROOT / "release/contract.json").read_bytes())
    b = Build(args, work, work, {}, spec)
    b.payload = fixtures()
    for path in ["LICENSE.txt", "assets/fonts/OFL.txt", "scripts/audio/space_bank.gd", "scripts/audio/music_preview.gd",
                 "scripts/presentation/star_system/licensed_planets.gd", "export_presets.cfg",
                 "tools/alpha_resources.gd.in"]:
        (b.project / path).parent.mkdir(exist_ok=True, parents=True)
        shutil.copyfile(ROOT / path, b.project / path)
    (b.project / "scripts/.gdignore").touch()
    (b.project / "project.godot").write_text(
        'config_version=5\n[application]\nconfig/name="Fixture"\nconfig/version="1"\nconfig/playtest_revision=""\n')
    configure(b.project, spec, "0" * 40, "windows", b.payload)
    b.install()
    b.godot("Import", "--editor", "--import", "--quit")
    pack = work / "test.pck"
    b.godot("Pack", "--export-pack", "Windows Desktop", pack)
    with pack.open("rb") as stream:
        read_pck(stream, b.payload)
    b.verify_resources(pack)
    print("Public planet, PoI and audio fixtures passed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--templates", type=Path)
    parser.add_argument("--editor", type=Path)
    with tempfile.TemporaryDirectory() as root:
        check(Path(root), parser.parse_args())
