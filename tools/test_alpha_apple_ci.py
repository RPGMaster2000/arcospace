"""Synthetic Apple signing gate tests; no keychain operation, credentials or Xcode used."""
from datetime import datetime, timedelta, timezone
import hashlib
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import alpha_apple_ci as apple
from alpha_assets import Failure

TEAM = "ABCD123456"
APP = "com.example.arcospace"
UUID = "12345678-9abc-4def-8123-456789abcdef"
CERT = b"synthetic distribution certificate"


def profile():
    return dict(UUID=UUID, Name="Fixture distribution profile", TeamIdentifier=[TEAM],
                Platform=["iOS"], ExpirationDate=datetime.now(timezone.utc) + timedelta(days=1),
                Entitlements={"application-identifier": TEAM + "." + APP,
                              "com.apple.developer.team-identifier": TEAM, "get-task-allow": False},
                DeveloperCertificates=[CERT])


def context():
    return dict(GITHUB_ACTIONS="true", GITHUB_EVENT_NAME="workflow_dispatch", GITHUB_REPOSITORY=apple.REPO,
                GITHUB_REF="refs/heads/main", GITHUB_ACTOR="RPGMaster2000",
                GITHUB_TRIGGERING_ACTOR="RPGMaster2000", PROFILE="alpha", TARGET="device")


class AppleCloudTests(unittest.TestCase):
    def test_empty_complete_and_partial_secrets(self):
        self.assertFalse(apple.apple_device_selected(set()))
        self.assertTrue(apple.apple_device_selected(apple.APPLE_SECRETS))
        for name in apple.APPLE_SECRETS:
            with self.assertRaises(Failure):
                apple.apple_device_selected(apple.APPLE_SECRETS - {name})

    def test_only_protected_owner_main_alpha_dispatch(self):
        apple.verify_context(context(), "Darwin")
        for key, value in (("GITHUB_REF", "refs/heads/another"), ("GITHUB_TRIGGERING_ACTOR", "other"),
                           ("GITHUB_ACTOR", "other"), ("GITHUB_REPOSITORY", "other/arcospace"),
                           ("GITHUB_EVENT_NAME", "pull_request"), ("PROFILE", "audition"),
                           ("PROFILE", "public"), ("TARGET", "simulator"), ("GITHUB_ACTIONS", "false")):
            with self.assertRaises(Failure, msg=key):
                apple.verify_context({**context(), key: value}, "Darwin")
        with self.assertRaises(Failure):
            apple.verify_context(context(), "Windows")

    def test_profile_requires_exact_team_app_distribution_and_expiry(self):
        self.assertEqual(apple.validate_profile(profile(), TEAM, APP), (UUID, [CERT]))
        for changes in (dict(TeamIdentifier=["OTHER"]), dict(Platform=["macOS"]), dict(ProvisionedDevices=["device"]),
                        dict(ProvisionsAllDevices=True), dict(ExpirationDate=datetime.now(timezone.utc) - timedelta(days=1)),
                        dict(UUID="../bad"), dict(Name=""), dict(DeveloperCertificates=[])):
            with self.assertRaises(Failure, msg=repr(changes)):
                apple.validate_profile({**profile(), **changes}, TEAM, APP)
        for key, value in (("application-identifier", TEAM + ".*"),
                           ("com.apple.developer.team-identifier", "OTHER"), ("get-task-allow", True)):
            candidate = profile()
            candidate["Entitlements"][key] = value
            with self.assertRaises(Failure):
                apple.validate_profile(candidate, TEAM, APP)

    def test_identity_matches_profile_der_and_rejects_mismatch(self):
        sha1 = hashlib.sha1(CERT, usedforsecurity=False).hexdigest().upper()
        lines = '  1) ' + sha1 + ' "Apple Distribution: Fixture (' + TEAM + ')"\n     1 valid identities found'
        self.assertEqual(apple.matching_certificate(lines, [CERT]), hashlib.sha256(CERT).hexdigest())
        with self.assertRaises(Failure):
            apple.matching_certificate(lines, [b"different"])
        with self.assertRaises(Failure):
            apple.matching_certificate(lines + "\n" + lines, [CERT])
        with self.assertRaises(Failure):
            apple.matching_certificate(lines.replace("Apple Distribution", "Apple Development"), [CERT])

    def test_profile_install_never_overwrites(self):
        with tempfile.TemporaryDirectory() as work:
            created = []
            apple.install_profile(Path(work), UUID, b"profile", created)
            self.assertEqual(len(created), 2)
            self.assertTrue(all(path.read_bytes() == b"profile" for path in created))
            with self.assertRaises(Failure):
                apple.install_profile(Path(work), UUID, b"changed", [])
            self.assertTrue(all(path.read_bytes() == b"profile" for path in created))

    def test_missing_secrets_fail_before_any_keychain_or_git_operation(self):
        with patch.dict(apple.os.environ, context(), clear=True), \
                patch.object(apple.platform, "system", return_value="Darwin"), \
                patch.object(apple, "security") as security, patch.object(apple, "clean_commit") as git:
            with self.assertRaises(Failure):
                apple.build()
        security.assert_not_called()
        git.assert_not_called()
