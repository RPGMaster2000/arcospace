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
from unittest.mock import Mock, patch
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

    def test_gdc_sound_effect_requires_positive_approval(self):
        for status in ("owner-only", "unverified"):
            self.bundle["files"][1]["status"] = status
            with self.assertRaises(assets.Failure):
                assets.inventory("alpha", self.bundle)
        self.bundle["files"][1]["status"] = "approved"
        self.assertIn(TAKE, assets.inventory("alpha", self.bundle))
        blob, _, _ = assets.assemble("alpha", self.bundle, self.files)
        self.bundle["sha256"] = assets.digest(blob)
        self.assertEqual(assets.unpack("alpha", self.bundle, blob)[TAKE], self.files[TAKE])

    def test_reviewed_alpha_has_only_mapped_or_explicitly_retired_gdc_and_cleared_music(self):
        rows = assets.inventory("alpha", self.spec["bundles"]["alpha"])
        mapped = set()
        import re
        for bank in ("space", "ground", "ui", "starfront"):
            script = "interface" if bank == "ui" else bank
            source = (release.ROOT / f"scripts/audio/{script}_bank.gd").read_text()
            source = "\n".join(line for line in source.splitlines() if not line.lstrip().startswith("#"))
            for take in re.findall(r"\b\d\d-\d\d\d\b", source):
                mapped.add(f"private/{bank}_sfx/{take}.ogg")
        # The approved v3 payload is immutable for existing owner installations.
        # This single retired collapse take remains pinned for compatibility,
        # but must no longer appear in any live bank mapping. Do not admit
        # arbitrary unmapped files or change the archive hash for this cue swap.
        retired = "private/space_sfx/18-011.ogg"
        self.assertEqual(self.spec["bundles"]["alpha"]["version"], "3")
        self.assertNotIn(retired, mapped)
        self.assertEqual(rows[retired]["status"], "approved")
        self.assertEqual(rows[retired]["sha256"], "3db19f885fc91510e218eaf72e4604cde7dc03a5c336cb9f5232027788c68b1b")
        self.assertEqual({path for path in rows if re.fullmatch(assets.BANK, path)}, mapped | {retired})
        music = {path for path in rows if re.fullmatch(assets.PREVIEW, path)}
        expected = {f"private/music_preview/{name}.ogg" for name in (
            "alkakrab_01", "alkakrab_02", "alkakrab_03", "alkakrab_08",
            "torone_action_01", "torone_action_02", "torone_explore_03", "zhanko_rescue")}
        self.assertEqual(music, expected)
        self.assertTrue(all(rows[path]["status"] == "approved" for path in music))
        self.assertTrue(all("https://" in rows[path]["license"] for path in music))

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

    def archive_bundle(self, files=None):
        files = self.files if files is None else files
        blob = assets.archive({**files, "INSTALL.txt": b"metadata", "private/.gdignore": b""})
        bundle = dict(version="3", sha256="", archives={"owner_art": {
            "filename": "Owner overlay (test).zip", "source_version": "4", "sha256": assets.digest(blob)}},
            files=[dict(archive="owner_art", member=path, path=path, sha256=assets.digest(data),
                        status="owner-only", license="test only", attribution="fixture")
                   for path, data in files.items()])
        return blob, bundle

    def test_archive_inputs_offline_prepare_and_canonical_manifest(self):
        blob, bundle = self.archive_bundle()
        source = self.work / "archives"
        source.mkdir()
        (source / bundle["archives"]["owner_art"]["filename"]).write_bytes(blob)
        self.spec["bundles"]["audition"] = bundle
        args = argparse.Namespace(source=None, source_archives=source, profile="audition")
        report = {}
        release.prepare(args, self.spec, report, self.work, None)
        first = (self.work / "arcospace-audition-assets-v3.zip").read_bytes()
        manifest = json.loads((self.work / "arcospace-audition-assets-v3.json").read_bytes())
        self.assertEqual(manifest["archives"], bundle["archives"])
        self.assertEqual(assets.digest(first), report["bundle_sha256"])
        self.assertEqual(set(zipfile.ZipFile(io.BytesIO(first)).namelist()),
                         {*self.files, assets.NOTICE, "manifest.json"})
        bundle["sha256"] = report["bundle_sha256"]
        self.assertEqual(assets.unpack("audition", bundle, first),
                         {**self.files, assets.NOTICE: b"test only\nfixture\n"})
        bundle["files"].reverse()
        self.assertEqual(assets.assemble("audition", bundle, self.files)[0], first)
        bundle["archives"]["owner_art"]["source_version"] = "5"
        with self.assertRaises(assets.Failure):
            assets.unpack("audition", bundle, first)

    def test_archive_inputs_online_download_once_and_validate_both_hashes(self):
        blob, bundle = self.archive_bundle()
        rows = assets.inventory("audition", bundle)
        drive = Mock()
        drive.download.return_value = blob
        with patch.dict(os.environ, {"ARC_ARCHIVE_IDS": '{"owner_art":"private_archive_id"}'}, clear=True):
            self.assertEqual(assets.archive_files(bundle, rows, drive=drive), self.files)
            drive.download.assert_called_once_with("private_archive_id", assets.digest(blob), "4",
                                                   max_bytes=assets.ARCHIVE_MAX)
            drive.download.return_value = blob + b"bad"
            with self.assertRaisesRegex(assets.Failure, "archive hash mismatch"):
                assets.archive_files(bundle, rows, drive=drive)
            drive.download.return_value = blob
            rows[PLANET]["sha256"] = "0" * 64
            with self.assertRaisesRegex(assets.Failure, "member checksum mismatch"):
                assets.archive_files(bundle, rows, drive=drive)
        with patch.dict(os.environ, {}, clear=True), self.assertRaises(assets.Failure):
            assets.archive_files(bundle, rows, drive=drive)

    def test_archive_input_approval_path_and_source_constraints(self):
        _, bundle = self.archive_bundle()
        for update in (dict(member="../outside"), dict(member=TAKE), dict(archive="missing"),
                       dict(status="unreviewed"), dict(license=""), dict(attribution="")):
            edited = copy.deepcopy(bundle)
            edited["files"][0].update(update)
            with self.assertRaises(assets.Failure, msg=repr(update)):
                assets.inventory("audition", edited)
        edited = copy.deepcopy(bundle)
        edited["archives"]["unused"] = dict(edited["archives"]["owner_art"], filename="Unused.zip")
        with self.assertRaises(assets.Failure):
            assets.inventory("audition", edited)
        edited = copy.deepcopy(bundle)
        edited["archives"]["owner_art"]["filename"] = "../unsafe.zip"
        with self.assertRaises(assets.Failure):
            assets.inventory("audition", edited)
        edited = copy.deepcopy(bundle)
        for row in edited["files"]:
            row["status"] = "owner-only"
        with self.assertRaises(assets.Failure):
            assets.inventory("alpha", edited)
        for row in edited["files"]:
            row["status"] = "approved"
        self.assertIn(TAKE, assets.inventory("alpha", edited))

    def test_mixed_direct_and_archive_offline_inputs(self):
        blob, bundle = self.archive_bundle({PLANET: self.files[PLANET]})
        bundle["files"].append(approved(TAKE, self.files[TAKE], status="owner-only"))
        source = self.work / "archive"
        source.mkdir()
        (source / bundle["archives"]["owner_art"]["filename"]).write_bytes(blob)
        direct = self.work / "direct"
        (direct / TAKE).parent.mkdir(parents=True)
        (direct / TAKE).write_bytes(self.files[TAKE])
        self.spec["bundles"]["audition"] = bundle
        args = argparse.Namespace(source=direct, source_archives=source, profile="audition")
        release.prepare(args, self.spec, {}, self.work, None)
        args.source = None
        with self.assertRaises(assets.Failure):
            release.prepare(args, self.spec, {}, self.work, None)

    def test_archive_rejects_malicious_names_and_duplicate_members(self):
        for name in ("../outside", "/absolute", "C:/drive", "back\\slash", "a/./b", "a//b",
                     "a/../b", "name.", "reserved/CON.txt", PLANET.upper()):
            blob = assets.archive({PLANET: b"x", name: b"bad"})
            with self.assertRaises(assets.Failure, msg=name):
                assets.read_source_archive(blob, [PLANET])
        for names in ((PLANET, PLANET), ("Private/a", "private/b"), ("a", "a/b")):
            out = io.BytesIO()
            with zipfile.ZipFile(out, "w") as archive:
                import warnings
                with warnings.catch_warnings():
                    warnings.simplefilter("ignore", UserWarning)
                    for name in names:
                        archive.writestr(name, b"x")
            with self.assertRaises(assets.Failure):
                assets.read_source_archive(out.getvalue(), [])

    def test_archive_rejects_symlink_encryption_and_unsupported_compression(self):
        out = io.BytesIO()
        with zipfile.ZipFile(out, "w") as archive:
            link = zipfile.ZipInfo("link")
            link.create_system = 3
            link.external_attr = 0o120777 << 16
            archive.writestr(link, b"/etc/passwd")
        with self.assertRaises(assets.Failure):
            assets.read_source_archive(out.getvalue(), [])
        blob = assets.archive({PLANET: b"x"})
        for offset, value in ((8, 1), (10, 99)):
            changed = bytearray(blob)
            central = changed.index(b"PK\x01\x02")
            changed[central + offset:central + offset + 2] = value.to_bytes(2, "little")
            with self.assertRaises(assets.Failure):
                assets.read_source_archive(bytes(changed), [])
        changed = blob.replace(PLANET.encode(), PLANET[:-1].encode() + b"\0")
        with self.assertRaises(assets.Failure):
            assets.read_source_archive(changed, [])

    def test_archive_rejects_size_ratio_and_missing_members(self):
        blob = assets.archive({PLANET: b"123456789"})
        with patch.object(assets, "ARCHIVE_MAX", len(blob) - 1), self.assertRaises(assets.Failure):
            assets.read_source_archive(blob, [PLANET])
        with patch.object(assets, "MEMBER_MAX", 8), self.assertRaises(assets.Failure):
            assets.read_source_archive(blob, [PLANET])
        with patch.object(assets, "EXPANDED_MAX", 8), self.assertRaises(assets.Failure):
            assets.read_source_archive(blob, [PLANET])
        out = io.BytesIO()
        with zipfile.ZipFile(out, "w", compression=zipfile.ZIP_DEFLATED) as archive:
            archive.writestr(PLANET, b"x" * 10000)
        with patch.object(assets, "MAX_EXPANSION_RATIO", 2), self.assertRaises(assets.Failure):
            assets.read_source_archive(out.getvalue(), [PLANET])
        with self.assertRaises(assets.Failure):
            assets.read_source_archive(blob, [TAKE])

    def test_archive_candidate_inventory_never_assigns_approval(self):
        blob, bundle = self.archive_bundle()
        path = self.work / bundle["archives"]["owner_art"]["filename"]
        path.write_bytes(blob)
        candidate = assets.candidate_inventory(path, "4")
        self.assertEqual(candidate["sha256"], assets.digest(blob))
        self.assertEqual({row["member"] for row in candidate["files"]}, set(self.files))
        self.assertTrue(all(row["status"] == "unreviewed" and not row["license"]
                            and not row["attribution"] for row in candidate["files"]))

    def test_archive_aggregate_selected_budget_and_id_collision(self):
        blob, bundle = self.archive_bundle()
        rows = assets.inventory("audition", bundle)
        drive = Mock()
        drive.download.return_value = blob
        with patch.dict(os.environ, {"ARC_ARCHIVE_IDS": '{"owner_art":"private_archive_id"}'}, clear=True):
            with self.assertRaisesRegex(assets.Failure, "aggregate limit"):
                assets.archive_files(bundle, rows, drive=drive, budget=len(self.files[PLANET]))
        with patch.dict(os.environ, {"ARC_ARCHIVE_IDS": '{"owner_art":"private_archive_id"}'}, clear=True):
            rows["other"] = {"id": "private_archive_id"}
            drive.reset_mock()
            with self.assertRaises(assets.Failure):
                assets.archive_files(bundle, rows, drive=drive)
            drive.download.assert_not_called()

    def test_public_never_reads_source_archives(self):
        with patch.object(sys, "argv", ["alpha_release", "prepare", "--source-archives", "owner"]), \
                patch.object(release, "Drive") as drive, self.assertRaises(assets.Failure):
            release.main()
        drive.assert_not_called()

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
        for name in (TAKE, "PRIVATE/poi/sneak.cfg", "release/contract.json", "Release.cmd", "release.sh", "owner.jks", "source.zip",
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


    def test_explicit_silent_contract_and_surprise_mp3_rejected(self):
        approval = self.spec["soundtrack"]
        self.assertEqual(approval["status"], "none")
        empty = assets.digest(assets.canonical({}))
        self.assertEqual(approval["sha256"], empty)
        for profile in ("public", "audition", "alpha"):
            self.assertEqual(release.soundtrack(self.work, approval, profile), empty)
        (self.work / "unexpected.MP3").write_bytes(b"fixture")
        for profile in ("public", "audition", "alpha"):
            with self.assertRaises(assets.Failure):
                release.soundtrack(self.work, approval, profile)
        self.assertFalse(any(path.is_file() for path in (release.ROOT / "assets/sound").glob("*.mp3*")))

    def test_unknown_archive_version_is_offline_only(self):
        blob, bundle = self.archive_bundle()
        source = self.work / "archives"
        source.mkdir()
        (source / bundle["archives"]["owner_art"]["filename"]).write_bytes(blob)
        bundle["archives"]["owner_art"]["source_version"] = None
        rows = assets.inventory("audition", bundle)
        self.assertEqual(assets.archive_files(bundle, rows, directory=source), self.files)
        packed, _, payload = assets.assemble("audition", bundle, self.files)
        bundle["sha256"] = assets.digest(packed)
        self.assertEqual(assets.unpack("audition", bundle, packed), payload)
        drive = Mock()
        with patch.dict(os.environ, {"ARC_ARCHIVE_IDS": '{"owner_art":"private_archive_id"}'}, clear=True):
            with self.assertRaisesRegex(assets.Failure, "verified Drive versions"):
                assets.archive_files(bundle, rows, drive=drive)
        drive.download.assert_not_called()
        self.spec["bundles"]["audition"] = bundle
        args = argparse.Namespace(source=None, source_archives=None, profile="audition")
        with patch.object(release, "Drive") as connector, self.assertRaisesRegex(assets.Failure, "verified Drive versions"):
            release.prepare(args, self.spec, {}, self.work, None)
        connector.assert_not_called()
        self.bundle["files"][0]["source_version"] = None
        with self.assertRaises(assets.Failure):
            assets.inventory("audition", self.bundle)

    def test_secret_free_child_environment(self):
        args = argparse.Namespace(profile="alpha", target="android")
        with patch.dict(os.environ, {"ARC_REFRESH_TOKEN": "secret", "ARC_PASSWORD": "private"}):
            b = release.Build(args, self.work, self.work, {}, self.spec)
            self.assertNotIn("ARC_REFRESH_TOKEN", b.env)
            self.assertNotIn("ARC_PASSWORD", b.env)
            b.run("redaction", sys.executable, "-c", "print('private-filename')")
            self.assertNotIn("private-filename", b.log.read_text())
