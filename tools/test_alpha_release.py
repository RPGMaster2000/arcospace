"""Credential-free alpha release contract regressions for the normal unittest job."""
import argparse
import copy
import io
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import alpha_assets as assets
import alpha_release as release
import alpha_pack as pack

PLANET = "private/planets/playswap/map/terra-colour.jpg"
TAKE = "private/space_sfx/16-065.ogg"
BASE = {"project.binary": b"project", "assets/fonts/OFL.txt": b"font", "LICENSE.txt": b"notice"}


def approved(path, data, key="approved_asset", status="approved"):
    return dict(id=key, path=path, sha256=assets.digest(data), source_version="3",
                status=status, license="test only", attribution="fixture")


class AlphaTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.work = Path(self.temp.name)
        self.spec = json.loads((release.ROOT / "release/contract.json").read_text())
        self.files = {PLANET: b"texture", TAKE: b"OggSvorbis"}
        self.bundle = dict(version="2", sha256="", files=[approved(PLANET, self.files[PLANET]),
                           approved(TAKE, self.files[TAKE], "audition_asset", "owner-only")])

    def test_exact_bytes_and_pin(self):
        first, manifest, payload = assets.assemble("audition", self.bundle, self.files)
        self.bundle["files"].reverse()
        self.bundle["sha256"] = assets.digest(first)
        self.assertEqual(self.bundle["sha256"], json.loads(manifest)["sha256"])
        second = assets.assemble("audition", self.bundle, dict(reversed(self.files.items())))
        self.assertEqual((first, manifest, payload), second)
        self.assertEqual(assets.unpack("audition", self.bundle, first), payload)
        with self.assertRaises(assets.Failure):
            assets.unpack("audition", self.bundle, first + b"trailer")
        self.bundle["version"] = "3"
        with self.assertRaises(assets.Failure):
            assets.unpack("audition", self.bundle, first)

    def test_reject_re_pinned_unexpected_zip_entries(self):
        blob, _, _ = assets.assemble("audition", self.bundle, self.files)
        out = io.BytesIO(blob)
        with zipfile.ZipFile(out, "a") as z:
            z.writestr("../outside", b"secret")
        self.bundle["sha256"] = assets.digest(out.getvalue())
        with self.assertRaises(assets.Failure):
            assets.unpack("audition", self.bundle, out.getvalue())

    def test_missing_extra_and_corrupt_files(self):
        for files in ({}, {**self.files, "ledger.txt": b"test"}, {**self.files, TAKE: b"changed"}):
            with self.assertRaises(assets.Failure):
                assets.assemble("audition", self.bundle, files)

    def test_no_developer_audio_even_if_relabelled(self):
        for status in ("owner-only", "approved", "unverified"):
            self.bundle["files"][1]["status"] = status
            with self.assertRaises(assets.Failure):
                assets.inventory("alpha", self.bundle)

    def test_preview_remains_audition_only(self):
        item = self.bundle["files"][1]
        item["path"] = "private/music_preview/torone_boss.ogg"
        assets.inventory("audition", self.bundle)
        for status in ("owner-only", "approved"):
            item["status"] = status
            with self.assertRaises(assets.Failure):
                assets.inventory("alpha", self.bundle)
        presets = (release.ROOT / "export_presets.cfg").read_text()
        self.assertEqual(presets.count("private/music_preview/*"), presets.count("exclude_filter="))

    def test_approval_is_positive_and_path_scoped(self):
        for update in (dict(path="../game.gd"), dict(path="private/music/song.ogg"),
                       dict(path="private/poi/playswap/map/textures/../bad.jpg"),
                       dict(path="private/planets/playswap/map/terra-colour.jpg.import"),
                       dict(path="private/poi/playswap/map/con.bin"),
                       dict(license=""), dict(attribution=""), dict(status="unknown"),
                       dict(source_version=""), dict(id="https://invalid"), dict(sha256="invalid")):
            bundle = copy.deepcopy(self.bundle)
            bundle["files"][0].update(update)
            with self.assertRaises(assets.Failure, msg=repr(update)):
                assets.inventory("audition", bundle)
        self.bundle["files"].append(self.bundle["files"][0])
        with self.assertRaises(assets.Failure):
            assets.inventory("audition", self.bundle)

    def test_only_complete_poi_closure(self):
        root = "private/poi/playswap/"
        catalog = root + "catalog.cfg"
        scene = root + "map/sensor_relay.gltf"
        files = {catalog: ('[sensor_relay]\nmap_scene="res://' + scene + '"\n').encode(),
                 scene: b'{"buffers":[{"uri":"sensor_relay.bin"}]}'}
        with self.assertRaises(assets.Failure):
            assets.dependencies(files)
        files[root + "map/sensor_relay.bin"] = b"buffer"
        assets.dependencies(files)
        with self.assertRaises(assets.Failure):
            assets.dependencies({**files, root + "map/unused.bin": b"unused"})

    def test_offline_roundtrip_and_audience_binding(self):
        root = self.work / "input"
        (root / PLANET).parent.mkdir(parents=True)
        (root / PLANET).write_bytes(self.files[PLANET])
        self.bundle["files"].pop()
        self.spec["bundles"]["alpha"] = self.bundle
        args = argparse.Namespace(source=root, profile="alpha")
        report = {}
        release.prepare(args, self.spec, report, self.work, None)
        blob = (self.work / "arcospace-alpha-assets-v2.zip").read_bytes()
        self.bundle["sha256"] = report["bundle_sha256"]
        self.assertIn(PLANET, assets.unpack("alpha", self.bundle, blob))
        with self.assertRaises(assets.Failure):
            assets.unpack("audition", self.bundle, blob)

    def test_prepared_drive_version_is_never_replaced(self):
        drive = object.__new__(assets.Drive)
        drive.find = lambda _: "existing"
        drive.info = lambda _: {"sha256Checksum": assets.digest(b"old")}
        drive.put("v1.zip", b"old")
        with self.assertRaises(assets.Failure):
            drive.put("v1.zip", b"new")

    def test_fallback_staging_and_simulator_isolation(self):
        outputs = []
        for i, target in enumerate(("windows", "windows", "android", "simulator", "device")):
            root = self.work / str(i)
            root.mkdir()
            for path in ("project.godot", "export_presets.cfg", "tools/alpha_simulator.gd.in"):
                (root / path).parent.mkdir(exist_ok=True)
                shutil.copyfile(release.ROOT / path, root / path)
            with patch.dict(os.environ, {"ARC_APPLE_TEAM": "TEST"} if target == "device" else {}, clear=True):
                release.configure(root, self.spec, "abcdef12" * 5, target, {})
            cfg = (root / "project.godot").read_text()
            presets = (root / "export_presets.cfg").read_text()
            self.assertEqual("gl_compatibility" in cfg, target == "simulator")
            self.assertEqual((root / "alpha_smoke.gd").exists(), target == "simulator")
            self.assertIn('config/playtest_revision="abcdef12"', cfg)
            self.assertIn("architectures/armeabi-v7a=false", presets)
            self.assertEqual("package/signed=false" in presets, target == "android")
            self.assertFalse((root / "private").exists())
            outputs.append((cfg, presets))
        self.assertEqual(outputs[0], outputs[1])

    def test_public_never_fetches_private_assets(self):
        with patch.object(sys, "argv", ["alpha_release", "build", "--bundle", "owner.zip"]), \
                patch.object(release, "Drive") as drive, self.assertRaises(assets.Failure):
            release.main()
        drive.assert_not_called()
        self.assertTrue((release.ROOT / "release/.gdignore").exists())

    def test_pack_leaks_and_missing_raw_files(self):
        for name in (TAKE, "PRIVATE/poi/sneak.cfg", "release/contract.json", "owner.jks", "source.zip",
                     "tests/test.gd", ".godot/imported/hidden.ogg-deadbeef.oggvorbisstr"):
            with self.assertRaises(assets.Failure):
                pack.verify(set(BASE) | {name}, BASE.get, {})
        with self.assertRaises(assets.Failure):
            pack.verify(BASE.keys(), BASE.get, {TAKE: self.files[TAKE]})
        expected = {**BASE, TAKE: self.files[TAKE]}
        pack.verify(expected.keys(), expected.get, {TAKE: self.files[TAKE]})

    def test_android_abi_and_content(self):
        apk = self.work / "test.apk"
        with zipfile.ZipFile(apk, "w") as z:
            z.writestr("lib/arm64-v8a/game.so", b"a")
            for name, data in BASE.items():
                z.writestr("assets/" + name, data)
        pack.read_android(apk, {})
        with zipfile.ZipFile(apk, "a") as z:
            z.writestr("lib/armeabi-v7a/game.so", b"b")
        with self.assertRaises(assets.Failure):
            pack.read_android(apk, {})

    def test_soundtrack_approval_expires_on_change(self):
        track = self.work / "fixture.mp3"
        track.write_bytes(b"fixture")
        pin = release.soundtrack(self.work, {}, "public")
        approval = dict(status="approved", sha256=pin, attribution="fixture")
        self.assertEqual(release.soundtrack(self.work, approval, "alpha"), pin)
        track.write_bytes(b"changed")
        with self.assertRaises(assets.Failure):
            release.soundtrack(self.work, approval, "alpha")

    def test_secret_free_child_environment(self):
        args = argparse.Namespace(profile="alpha", target="android")
        with patch.dict(os.environ, {"ARC_REFRESH_TOKEN": "secret", "ARC_PASSWORD": "private"}):
            b = release.Build(args, self.work, self.work, {}, self.spec)
            self.assertNotIn("ARC_REFRESH_TOKEN", b.env)
            self.assertNotIn("ARC_PASSWORD", b.env)
            b.run("redaction", sys.executable, "-c", "print('private-filename')")
            self.assertNotIn("private-filename", b.log.read_text())
