"""Public fixture: exercise the exact normal editor export with ignored Oggs."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from alpha_pack import read_pck

ROOT = Path(__file__).resolve().parents[1]
NOTE = ("Sound effects: Sonniss GDC bundle. Licensed for synchronized game use; "
        "no standalone distribution.\nhttps://sonniss.com/gdc-bundle-license/\n").encode()


def check(godot):
    with tempfile.TemporaryDirectory() as work:
        work = Path(work)
        project = work / "project"
        project.mkdir()
        (project / "release").mkdir()
        shutil.copytree(ROOT / "addons/arcospace_audio_export", project / "addons/arcospace_audio_export")
        for path in ["LICENSE.txt", "assets/fonts/OFL.txt"]:
            dest = project / path
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(b"fixture notice")
        (project / "project.godot").write_text(
            'config_version=5\n[application]\nconfig/name="GDC fixture"\n'
            'run/main_scene="res://main.tscn"\n[rendering]\n'
            'renderer/rendering_method="gl_compatibility"\n[editor_plugins]\n'
            'enabled=PackedStringArray("res://addons/arcospace_audio_export/plugin.cfg")\n')
        (project / "main.tscn").write_text('[gd_scene format=3]\n[node name="Main" type="Node"]\n')
        # Take the real Windows preset's exclusions so an accidental filter
        # change, even when a private directory loses .gdignore, is detectable.
        preset = (ROOT / "export_presets.cfg").read_text()
        filters = next(line for line in preset.splitlines() if line.startswith("exclude_filter="))
        (project / "export_presets.cfg").write_text(
            '[preset.0]\nname="Windows Desktop"\nplatform="Windows Desktop"\nrunnable=true\n'
            'export_filter="all_resources"\ninclude_filter="LICENSE.txt, assets/fonts/OFL.txt"\n'
            + filters + '\n[preset.0.options]\napplication/modify_resources=false\n')
        sample = (ROOT / "tests/fixtures/music_preview/silence.ogg").read_bytes()
        pin = hashlib.sha256(sample).hexdigest()
        approved = "private/space_sfx/16-065.ogg"
        changed = "private/ground_sfx/16-045.ogg"
        extra = "private/ui_sfx/19-049.ogg"
        music = "private/music_preview/alkakrab_01.ogg"
        boss = "private/music_preview/torone_boss.ogg"
        mutated_music = "private/music_preview/torone_action_01.ogg"
        missing = "private/starfront_sfx/19-049.ogg"
        for path in [approved, changed, extra, music, boss, mutated_music]:
            dest = project / path
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(sample)
            # Deliberately leave UI folder unignored: unapproved audio must not leak.
            if path != extra:
                (dest.parent / ".gdignore").touch()
        rows = [{"path": p, "sha256": h, "status": status}
                for p, h, status in [(approved, pin, "approved"),
                                     (changed, "0" * 64, "approved"),
                                     (missing, pin, "approved"),
                                     (extra, pin, "owner-only"),
                                     (music, pin, "approved"),
                                     (boss, pin, "approved"),
                                     (mutated_music, "0" * 64, "approved")]]
        for row in rows:
            row.update(license="fixture license", attribution="fixture credit")
        (project / "release/contract.json").write_text(json.dumps({"bundles": {"alpha": {"files": rows}}}))
        env = dict(os.environ, HOME=str(work), XDG_DATA_HOME=str(work / "data"),
                   XDG_CONFIG_HOME=str(work / "config"), XDG_CACHE_HOME=str(work / "cache"))
        def run(*args):
            logs = subprocess.run([godot, "--headless", "--path", str(project), *args],
                                  env=env, capture_output=True, text=True, timeout=90)
            if logs.returncode or "SCRIPT ERROR:" in logs.stdout + logs.stderr or "ERROR:" in logs.stdout + logs.stderr:
                raise RuntimeError(logs.stdout + logs.stderr)
            return logs.stdout + logs.stderr
        run("--editor", "--import", "--quit")
        pack = work / "normal.pck"
        logs = run("--export-pack", "Windows Desktop", str(pack))
        assert "GDC export: 1 approved sound takes included." in logs, logs
        assert "Soundtrack export: 1 approved music takes included." in logs
        assert "rejected changed or invalid take" in logs
        with pack.open("rb") as stream:
            read_pck(stream, {approved: sample, music: sample, "alpha-attribution.txt": NOTE + b"\nfixture license\nfixture credit\n"})
        print("GDC normal editor export: approved sound and music present; changed/unknown/owner-only and boss absent.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    check(parser.parse_args().godot)
