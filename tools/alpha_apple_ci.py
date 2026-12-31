"""Provision a GitHub ephemeral Mac for a local signed IPA; never publish to TestFlight."""
import base64
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import platform
import plistlib
import re
import secrets
import shlex
import subprocess
import sys
import tempfile

from alpha_assets import Failure, require, setting
from alpha_release import ROOT, clean_commit

REPO = "RPGMaster2000/arcospace"
APPLE_SECRETS = frozenset({"ARC_APPLE_CERT_P12", "ARC_APPLE_CERT_PASSWORD",
                           "ARC_APPLE_PROVISION_PROFILE", "ARC_APPLE_TEAM"})


def apple_device_selected(names):
    """No Apple secrets = simulator. Partial configuration never silently falls back."""
    present = APPLE_SECRETS & set(names)
    require(not present or present == APPLE_SECRETS,
            "Incomplete Apple signing configuration. Configure all four protected Apple secrets, or remove the partial configuration.")
    return bool(present)


def verify_context(env, host):
    owner = REPO.split("/")[0].casefold()
    require(host == "Darwin" and env.get("GITHUB_ACTIONS") == "true"
            and env.get("GITHUB_EVENT_NAME") == "workflow_dispatch"
            and env.get("GITHUB_REPOSITORY") == REPO
            and env.get("GITHUB_REF") == "refs/heads/main"
            and env.get("GITHUB_ACTOR", "").casefold() == owner
            and env.get("GITHUB_TRIGGERING_ACTOR", "").casefold() == owner
            and env.get("PROFILE") == "alpha" and env.get("TARGET") == "device",
            "Signed cloud iOS requires the repository owner's protected main dispatch")


def validate_profile(profile, team, bundle_id, now=None):
    """Accept only explicit App Store distribution profiles for this app and team."""
    require(re.fullmatch(r"[A-Z0-9]{10}", team), "Invalid Apple team identifier")
    uuid = profile.get("UUID", "")
    require(re.fullmatch(r"[A-Fa-f0-9-]{36}", uuid), "Invalid provisioning profile UUID")
    require(isinstance(profile.get("Name"), str) and 0 < len(profile["Name"]) <= 512,
            "Provisioning profile has no usable name")
    entitlements = profile.get("Entitlements", {})
    require(team in profile.get("TeamIdentifier", [])
            and entitlements.get("com.apple.developer.team-identifier") == team
            and entitlements.get("application-identifier") == team + "." + bundle_id,
            "Provisioning profile does not match the reviewed app and team")
    require("iOS" in profile.get("Platform", [])
            and entitlements.get("get-task-allow") is False
            and not profile.get("ProvisionedDevices") and not profile.get("ProvisionsAllDevices"),
            "Require an App Store distribution profile, not development/ad hoc/enterprise")
    expiry = profile.get("ExpirationDate")
    require(isinstance(expiry, datetime), "Provisioning profile has no expiry")
    expiry = expiry.replace(tzinfo=timezone.utc) if expiry.tzinfo is None else expiry
    require(expiry > (now or datetime.now(timezone.utc)), "Provisioning profile has expired")
    certificates = profile.get("DeveloperCertificates", [])
    require(certificates and all(isinstance(cert, bytes) and cert for cert in certificates),
            "Provisioning profile has no signing certificate")
    return uuid, certificates


def matching_certificate(identities, certificates):
    """Keychain reports SHA-1 identity IDs; bind that identity back to exact DER SHA-256."""
    matches = re.findall(r'(?m)^\s*\d+\)\s+([a-fA-F0-9]{40})\s+"Apple Distribution:[^"\n]+"', identities)
    require(len(matches) == 1, "Require exactly one valid Apple Distribution identity in the ephemeral keychain")
    chosen = [der for der in certificates
              if hashlib.sha1(der, usedforsecurity=False).hexdigest() == matches[0].lower()]
    require(len(chosen) == 1, "Imported certificate is not allowed by the provisioning profile")
    return hashlib.sha256(chosen[0]).hexdigest()


def decode_secret(name, limit):
    value = setting(name)
    require(len(value) <= 4 * ((limit + 2) // 3), "Apple signing input too large")
    try:
        data = base64.b64decode(value, validate=True)
    except (ValueError, TypeError):
        raise Failure("Invalid Apple signing input encoding") from None
    require(0 < len(data) <= limit, "Invalid Apple signing input")
    return data


def security_env():
    return {k: v for k, v in os.environ.items() if not k.upper().startswith(("ARC_", "GODOT_ANDROID_KEYSTORE_"))}


def security(*args):
    # No command echo or raw child output: import may contain credentials, and
    # profiles/identity listings contain owner information.
    result = subprocess.run(["security", *map(str, args)], env=security_env(),
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=120)
    require(result.returncode == 0, "Apple keychain or provisioning operation failed")
    return result.stdout


def install_profile(home, uuid, content, created):
    # Xcode 16+ and earlier recognized locations. Never overwrite an installed profile.
    for directory in (home / "Library/Developer/Xcode/UserData/Provisioning Profiles",
                      home / "Library/MobileDevice/Provisioning Profiles"):
        directory.mkdir(parents=True, exist_ok=True)
        path = directory / (uuid + ".mobileprovision")
        require(not path.exists() and not path.is_symlink(), "Provisioning profile already installed; refuse overwrite")
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        created.append(path)
        with os.fdopen(fd, "wb") as stream:
            stream.write(content)


def build():
    verify_context(os.environ, platform.system())
    require(apple_device_selected(k for k in APPLE_SECRETS if os.getenv(k)),
            "Apple signing secrets are required for an IPA; simulator is a separate test-only option")
    commit = clean_commit()
    spec = json.loads(subprocess.check_output(["git", "show", commit + ":release/contract.json"],
                                              cwd=ROOT, stderr=subprocess.PIPE))
    team = setting("ARC_APPLE_TEAM")
    cert = decode_secret("ARC_APPLE_CERT_P12", 1024 * 1024)
    profile_bytes = decode_secret("ARC_APPLE_PROVISION_PROFILE", 4 * 1024 * 1024)
    # This password protects only a temporary keychain, not a new signing key.
    password = secrets.token_urlsafe(32)
    previous = shlex.split(security("list-keychains", "-d", "user").decode())
    created = []
    with tempfile.TemporaryDirectory(prefix="arc-apple-") as directory:
        work = Path(directory)
        keychain = work / "signing.keychain-db"
        p12 = work / "certificate.p12"
        mobileprovision = work / "profile.mobileprovision"
        p12.write_bytes(cert)
        p12.chmod(0o600)
        mobileprovision.write_bytes(profile_bytes)
        mobileprovision.chmod(0o600)
        profile = plistlib.loads(security("cms", "-D", "-i", mobileprovision))
        uuid, certificates = validate_profile(profile, team, spec["ios_id"])
        made_keychain = False
        changed_search = False
        try:
            security("create-keychain", "-p", password, keychain)
            made_keychain = True
            security("set-keychain-settings", "-lut", "7200", keychain)
            security("unlock-keychain", "-p", password, keychain)
            # security import requires -P. The secret reaches only this ephemeral
            # runner process; never log command arguments, output or exceptions.
            security("import", p12, "-k", keychain, "-P", setting("ARC_APPLE_CERT_PASSWORD"),
                     "-T", "/usr/bin/codesign", "-T", "/usr/bin/security")
            security("set-key-partition-list", "-S", "apple-tool:,apple:", "-s", "-k", password, keychain)
            p12.unlink()
            cert = b""
            changed_search = True
            security("list-keychains", "-d", "user", "-s", keychain)
            expected_cert = matching_certificate(security("find-identity", "-v", "-p", "codesigning", keychain).decode(),
                                                 certificates)
            install_profile(Path.home(), uuid, profile_bytes, created)
            # The packaging subprocess only needs the selected local identities
            # and Drive authorization; never pass source p12/profile/password.
            env = {k: v for k, v in os.environ.items() if k not in APPLE_SECRETS}
            env.update(ARC_APPLE_TEAM=team, ARC_APPLE_PROFILE=profile["Name"],
                       ARC_APPLE_EXPECTED_PROFILE_UUID=uuid,
                       ARC_APPLE_EXPECTED_CERT_SHA256=expected_cert)
            result = subprocess.run([sys.executable, str(ROOT / "tools/alpha_release.py"), "build", "--profile",
                                     "alpha", "--target", "device", "--upload"], cwd=ROOT, env=env)
            require(result.returncode == 0, "Signed IPA build or owner-private delivery failed")
        finally:
            # Try every cleanup operation even if one fails. The runner is
            # ephemeral, but restore its prior search list and remove all inputs.
            failures = False
            for path in created:
                try:
                    path.unlink()
                except OSError:
                    failures = True
            if changed_search:
                try:
                    security("list-keychains", "-d", "user", "-s", *previous)
                except (Failure, OSError, subprocess.SubprocessError):
                    failures = True
            if made_keychain:
                try:
                    security("delete-keychain", keychain)
                except (Failure, OSError, subprocess.SubprocessError):
                    failures = True
            require(not failures, "Ephemeral Apple signing cleanup failed; runner will be discarded")


if __name__ == "__main__":
    try:
        build()
    except Failure as error:
        sys.exit(str(error))
    except Exception:
        # Never render an exception that may embed an owner credential.
        sys.exit("Signed iOS build failed; check the provisioned Apple inputs and last pipeline stage")
