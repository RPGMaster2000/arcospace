"""Credential-free launcher planning tests. No subprocess performs a real release."""
import base64
import contextlib
import io
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import Mock, patch

import alpha_assets as assets
import alpha_launcher as launcher

COMMIT = "a" * 40
PLANET = "private/planets/playswap/map/terra-colour.jpg"


def bundle_for(blob, archive=None):
    row = dict(path=PLANET, sha256=assets.digest(b"texture"), status="approved",
               license="fixture", attribution="fixture")
    if archive is None:
        row.update(id="fixture_texture", source_version="1")
        return {"version": "1", "sha256": assets.digest(blob), "files": [row]}
    row.update(archive="planet", member=PLANET)
    return {"version": "1", "sha256": assets.digest(blob), "files": [row],
            "archives": {"planet": {"filename": "Planet overlay.zip", "source_version": None,
                                    "sha256": assets.digest(archive)}}}


class LauncherTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.home = Path(self.temp.name).resolve()
        self.downloads = self.home / "Downloads"
        self.downloads.mkdir()
        self.out = self.home / "Arcospace-builds"
        self.out.mkdir()
        self.blob = b"pinned fixture bundle"
        self.bundle = bundle_for(self.blob)
        self.spec = {"version": "0.1.0", "build": 300, "bundles": {"alpha": self.bundle},
                     "android_certificate_sha256": "a" * 64}
        self.bundle_path = self.downloads / "arcospace-alpha-assets-v1.zip"

    def test_platform_menus_and_safe_command_plan(self):
        self.assertEqual(launcher.plans("Windows")["3"][1:], ("alpha", ("windows", "android")))
        self.assertEqual(launcher.plans("Darwin")["2"][1:], ("alpha", ("device",)))
        self.assertEqual(launcher.plans("Windows")["4"][1], "audition")
        for host in ("Windows", "Darwin", "Linux"):
            for _, (_, profile, targets) in launcher.plans(host).items():
                if targets == ("ci",):
                    self.assertIn(profile, ("public", "alpha"))
                    continue
                for target in targets:
                    bundle = None if profile == "public" else self.bundle_path
                    args = launcher.build_command(profile, target, self.out, bundle)
                    self.assertEqual(args[2], "build")
                    self.assertNotIn("--upload", args)
                    self.assertNotIn("--serial", args)
                    self.assertNotIn("publish", args)
        with self.assertRaises(assets.Failure):
            launcher.build_command("audition", "device", self.out, self.bundle_path)
        with self.assertRaises(assets.Failure):
            launcher.build_command("public", "windows", self.out, self.bundle_path)
        with self.assertRaises(assets.Failure):
            launcher.build_command("alpha", "windows", self.out)

    def test_bundle_search_checks_exact_name_and_hash(self):
        self.bundle_path.write_bytes(b"wrong")
        result = self.out / "previous"
        result.mkdir()
        pinned = result / self.bundle_path.name
        pinned.write_bytes(self.blob)
        self.assertEqual(launcher.find_bundle("alpha", self.bundle, self.downloads, self.out), pinned)
        pinned.rename(result / "renamed.zip")
        self.assertIsNone(launcher.find_bundle("alpha", self.bundle, self.downloads, self.out))
        self.assertFalse(launcher.verify_bundle(result / "renamed.zip", "alpha", self.bundle))

    def test_local_prepare_uses_exact_existing_archive_once(self):
        archive = assets.archive({PLANET: b"texture"})
        bundle = bundle_for(self.blob, archive)
        (self.downloads / "Planet overlay.zip").write_bytes(archive)
        self.assertTrue(launcher.source_archives_ok(self.downloads, bundle))

        def prepare(args, env):
            self.assertEqual(args[2], "prepare")
            self.assertIn("--source-archives", args)
            self.assertIn(str(self.downloads), args)
            self.assertNotIn("--upload", args)
            self.assertNotIn("ARC_PASSWORD", env)
            generated = self.out / "prepared"
            generated.mkdir()
            (generated / self.bundle_path.name).write_bytes(self.blob)

        run = Mock(side_effect=prepare)
        with patch.object(launcher, "check_commit"):
            result = launcher.obtain_bundle("alpha", bundle, self.downloads, self.out, COMMIT,
                                            ask=Mock(side_effect=AssertionError("unexpected prompt")), run=run)
        self.assertEqual(result, self.out / "prepared" / self.bundle_path.name)
        run.assert_called_once()
        (self.downloads / "Planet overlay.zip").write_bytes(b"wrong")
        self.assertFalse(launcher.source_archives_ok(self.downloads, bundle))

    def test_bad_selected_bundle_rejected_before_pipeline(self):
        self.bundle_path.write_bytes(b"wrong")
        run = Mock()
        with self.assertRaisesRegex(assets.Failure, "SHA-256"):
            launcher.obtain_bundle("alpha", self.bundle, self.downloads, self.out, COMMIT,
                                   ask=lambda _: str(self.bundle_path), run=run)
        run.assert_not_called()

    def test_dirty_or_moved_commit_rejected(self):
        with patch.object(launcher, "clean_commit", return_value="b" * 40), self.assertRaisesRegex(assets.Failure, "Checkout changed"):
            launcher.check_commit(COMMIT)
        with patch.object(launcher, "clean_commit", side_effect=assets.Failure("dirty")):
            with self.assertRaises(assets.Failure):
                launcher.run_local("alpha", ("windows",), self.spec, COMMIT, home=self.home, host="Windows")
        self.assertFalse(self.bundle_path.exists())

    def test_android_tools_and_signing_prerequisites(self):
        sdk = self.home / "sdk"
        for component in ("build-tools/36.1.0", "platforms/android-36", "platform-tools"):
            (sdk / component).mkdir(parents=True)
        java = self.home / "jdk"
        java.mkdir()
        env = {"ANDROID_HOME": str(sdk), "JAVA_HOME": str(java)}
        actual = launcher.android_tools(env, self.home, "Windows", probe_java=lambda p, _: p == java)
        self.assertEqual(actual, {"ANDROID_HOME": str(sdk), "JAVA_HOME": str(java)})
        with self.assertRaises(assets.Failure):
            launcher.signing_key(self.spec, self.home)
        key = self.home / "Arcospace-signing" / "arcospace-alpha.jks"
        key.parent.mkdir()
        key.write_bytes(b"fixture key")
        self.assertEqual(launcher.signing_key(self.spec, self.home), key)
        child = launcher.android_signing_env(key, lambda: "fixture-password")
        self.assertEqual(child["ARC_ALIAS"], "arcospace-alpha")
        self.assertEqual(base64.b64decode(child["ARC_KEYSTORE"]), b"fixture key")
        self.assertEqual(child["ARC_PASSWORD"], "fixture-password")
        inherited = launcher.local_env({"ARC_PASSWORD": "secret", "arc_keystore": "secret", "PATH": "fixture"})
        self.assertEqual(inherited, {"PATH": "fixture"})

    def test_keystore_verification_uses_child_only_env_and_pinned_certificate(self):
        java = self.home / "java"
        (java / "bin").mkdir(parents=True)
        (java / "bin" / "keytool.exe").touch()
        secret = "sample-secret"
        expected = "a" * 64
        result = Mock(returncode=0, stdout="SHA256: " + ":".join(["AA"] * 32))
        original = dict(os.environ)
        captured = {}

        def verify(args, env, **kwargs):
            self.assertNotIn(secret, args)
            self.assertIn("-storepass:env", args)
            self.assertEqual(env["ARC_PASSWORD"], secret)
            captured.update(env)
            if "-certreq" in args:
                self.assertIn("-keypass:env", args)
                Path(args[args.index("-file") + 1]).write_text("mock CSR", encoding="ascii")
            return result
        with patch.object(launcher.subprocess, "run", side_effect=verify):
            launcher.verify_signing_key(self.home / "key.jks", secret, str(java), expected, "Windows")
            result.stdout = "SHA256: " + ":".join(["BB"] * 32)
            with self.assertRaisesRegex(assets.Failure, "certificate"):
                launcher.verify_signing_key(self.home / "key.jks", secret, str(java), expected, "Windows")
            result.stdout = "SHA256: " + ":".join(["AA"] * 32)
            with patch.object(launcher.subprocess, "run", side_effect=[result, Mock(returncode=1)]):
                with self.assertRaisesRegex(assets.Failure, "same password"):
                    launcher.verify_signing_key(self.home / "key.jks", secret, str(java), expected, "Windows")
        self.assertEqual(os.environ, original)
        self.assertEqual(captured["ARC_PASSWORD"], secret)

    def test_paired_build_same_commit_bundle_and_secrets_only_android(self):
        self.bundle_path.write_bytes(self.blob)
        expected_hash = assets.digest(assets.canonical(self.spec))
        snapshots = []
        password = "test-do-not-print"

        def run(args, env):
            target = args[args.index("--target") + 1]
            snapshots.append((args, dict(env)))
            folder = self.out / target
            folder.mkdir()
            package = folder / ("Arcospace-test.zip" if target == "windows" else "Arcospace-test.apk")
            package.write_bytes(b"mock package")
            sha = launcher.file_hash(package)
            report = dict(success=True, commit=COMMIT, profile="alpha", platform=target,
                          bundle_sha256=self.bundle["sha256"], contract_sha256=expected_hash, sha256=sha)
            (folder / "report.json").write_text(json.dumps(report), encoding="utf-8")
            (folder / "SHA256SUMS").write_text(f"{sha}  {package.name}\n", encoding="ascii")

        text = io.StringIO()
        with patch.object(launcher, "check_commit") as check, \
                patch.object(launcher, "android_tools", return_value={"ANDROID_HOME": "sdk", "JAVA_HOME": "java"}), \
                patch.object(launcher, "signing_key", return_value=self.home / "key.jks"), \
                patch.object(launcher, "android_signing_env", return_value={"ARC_PASSWORD": password,
                    "ARC_KEYSTORE": "test-key", "ARC_ALIAS": launcher.SIGNING_ALIAS}), \
                patch.object(launcher, "verify_signing_key"), contextlib.redirect_stdout(text):
            packages = launcher.run_local("alpha", ("windows", "android"), self.spec, COMMIT,
                                          home=self.home, host="Windows", run=run)
        self.assertEqual([path.suffix for path in packages], [".zip", ".apk"])
        self.assertNotIn(password, text.getvalue())
        self.assertNotIn("test-key", text.getvalue())
        self.assertGreaterEqual(check.call_count, 4)
        self.assertTrue(all(call.args == (COMMIT,) for call in check.call_args_list))
        self.assertNotIn("ARC_PASSWORD", snapshots[0][1])
        self.assertEqual(snapshots[1][1]["ARC_PASSWORD"], password)
        for args, _ in snapshots:
            self.assertEqual(args[args.index("--bundle") + 1], str(self.bundle_path))
            self.assertNotIn(password, args)

    def test_package_report_rejects_modified_output(self):
        folder = self.out / "built"
        folder.mkdir()
        package = folder / "Arcospace-test.zip"
        package.write_bytes(b"original")
        sha = launcher.file_hash(package)
        report = dict(success=True, commit=COMMIT, profile="alpha", platform="windows",
                      bundle_sha256=self.bundle["sha256"], contract_sha256="contract", sha256=sha)
        (folder / "report.json").write_text(json.dumps(report), encoding="utf-8")
        (folder / "SHA256SUMS").write_text(f"{sha}  {package.name}\n", encoding="ascii")
        self.assertEqual(launcher.checked_report(self.out, set(), COMMIT, "alpha", "windows", "contract",
                                                self.bundle["sha256"]), package)
        package.write_bytes(b"modified")
        with self.assertRaisesRegex(assets.Failure, "checksum"):
            launcher.checked_report(self.out, set(), COMMIT, "alpha", "windows", "contract", self.bundle["sha256"])

    def test_ci_pins_exact_commit_and_never_dispatches_audition(self):
        args = launcher.ci_command("gh", COMMIT, COMMIT)
        self.assertIn("profile=public", args)
        self.assertIn("expected_commit=" + COMMIT, args)
        self.assertIn("ios_device=false", args)
        self.assertNotIn("release", args)
        self.assertNotIn("profile=alpha", args)
        alpha = launcher.ci_command("gh", COMMIT, COMMIT, "alpha")
        self.assertIn("profile=alpha", alpha)
        self.assertIn("expected_commit=" + COMMIT, alpha)
        self.assertIn("ios_device=false", alpha)
        signed = launcher.ci_command("gh", COMMIT, COMMIT, "alpha", ios_device=True)
        self.assertIn("ios_device=true", signed)
        with self.assertRaises(assets.Failure):
            launcher.ci_command("gh", COMMIT, COMMIT, "public", ios_device=True)
        with self.assertRaises(assets.Failure):
            launcher.ci_command("gh", "b" * 40, COMMIT)
        with self.assertRaises(assets.Failure):
            launcher.ci_command("gh", COMMIT, COMMIT, "audition")

    def test_cloud_owner_checks_identity_and_secret_names_only(self):
        names = "\n".join(["ARC_CLIENT_ID", "ARC_CLIENT_SECRET", "ARC_REFRESH_TOKEN", "ARC_DRIVE_FOLDER",
                           "ARC_KEYSTORE", "ARC_ALIAS", "ARC_PASSWORD"])
        with patch.object(launcher.subprocess, "run", side_effect=[Mock(returncode=0, stdout="RPGMaster2000\n"),
                                                                    Mock(returncode=0, stdout=names)]) as run:
            self.assertFalse(launcher.check_cloud_owner("gh", {}))
            self.assertIn("--env", run.call_args.args[0])
            self.assertIn("alpha-owner", run.call_args.args[0])
        with patch.object(launcher.subprocess, "run", return_value=Mock(returncode=0, stdout="other-user\n")):
            with self.assertRaisesRegex(assets.Failure, "repository owner"):
                launcher.check_cloud_owner("gh", {})
        with patch.object(launcher.subprocess, "run", side_effect=[Mock(returncode=0, stdout="RPGMaster2000\n"),
                                                                    Mock(returncode=0, stdout="ARC_ALIAS")]):
            with self.assertRaisesRegex(assets.Failure, "environment secrets"):
                launcher.check_cloud_owner("gh", {})

    def test_cloud_owner_complete_apple_configuration_and_partial_failure(self):
        from alpha_apple_ci import APPLE_SECRETS
        needed = {"ARC_CLIENT_ID", "ARC_CLIENT_SECRET", "ARC_REFRESH_TOKEN", "ARC_DRIVE_FOLDER",
                  "ARC_KEYSTORE", "ARC_ALIAS", "ARC_PASSWORD"}
        for configured, expected in ((set(), False), (APPLE_SECRETS, True)):
            with patch.object(launcher.subprocess, "run", side_effect=[
                    Mock(returncode=0, stdout="RPGMaster2000\n"),
                    Mock(returncode=0, stdout="\n".join(sorted(needed | configured)))]):
                self.assertEqual(launcher.check_cloud_owner("gh", {}), expected)
        with patch.object(launcher.subprocess, "run", side_effect=[
                Mock(returncode=0, stdout="RPGMaster2000\n"),
                Mock(returncode=0, stdout="\n".join(sorted(needed | {"ARC_APPLE_TEAM"})))]):
            with self.assertRaisesRegex(assets.Failure, "Incomplete Apple signing"):
                launcher.check_cloud_owner("gh", {})

    def test_cloud_dispatch_selects_simulator_or_device_without_publishing(self):
        for signed in (False, True):
            with patch.object(launcher, "check_commit"), patch.object(launcher.shutil, "which", return_value="gh"), \
                    patch.object(launcher, "check_cloud_owner", return_value=signed), \
                    patch.object(launcher.subprocess, "run", side_effect=[
                        Mock(returncode=0, stdout=COMMIT), Mock(returncode=0)]) as run, \
                    contextlib.redirect_stdout(io.StringIO()) as output:
                launcher.dispatch_cloud(COMMIT, "alpha")
            args = run.call_args.args[0]
            self.assertIn("profile=alpha", args)
            self.assertIn("ios_device=" + ("true" if signed else "false"), args)
            self.assertIn("expected_commit=" + COMMIT, args)
            self.assertNotIn("release", args)
            self.assertIn("signed iOS IPA" if signed else "not installable on iPhone", output.getvalue())

    def test_release_cmd_defaults_to_cloud_alpha_only(self):
        with patch.object(launcher.sys, "version_info", (3, 13)), \
                patch.object(launcher.sys, "argv", ["alpha_launcher", "--cloud-alpha"]), \
                patch.object(launcher, "clean_commit", return_value=COMMIT), \
                patch.object(launcher, "read_contract", return_value=self.spec), \
                patch.object(launcher, "dispatch_cloud") as dispatch:
            self.assertEqual(launcher.main(), 0)
        dispatch.assert_called_once_with(COMMIT, "alpha")
        cmd = (launcher.ROOT / "Release.cmd").read_text()
        self.assertIn('set "MODE=--cloud-alpha"', cmd)
        self.assertIn('"/menu"', cmd)
