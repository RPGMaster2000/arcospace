"""Platform tools run only after the common contract, isolated stage and Godot import."""
import base64
import json
import os
from pathlib import Path
import platform
import plistlib
import re
import time
import xml.etree.ElementTree as ET

from alpha_assets import digest, require, setting
from alpha_pack import read_android, read_pck


def configure_android(b):
    sdk, java = Path(setting("ANDROID_HOME")), Path(setting("JAVA_HOME"))
    require((sdk / "build-tools/36.1.0").is_dir() and (java / "bin").is_dir(), "Android SDK or JDK missing")
    if platform.system() == "Windows":
        cfg = b.work / "roaming/Godot"
    elif platform.system() == "Darwin":
        cfg = b.work / "Library/Application Support/Godot"
    else:
        cfg = b.work / ".config/godot"
    cfg.mkdir(parents=True, exist_ok=True)
    (cfg / "editor_settings-4.7.tres").write_text(
        '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
        f'export/android/android_sdk_path = "{sdk.as_posix()}"\n'
        f'export/android/java_sdk_path = "{java.as_posix()}"\n', encoding="utf-8")


def android(b):
    aab = b.args.target == "aab"
    tools = Path(setting("ANDROID_HOME")) / "build-tools/36.1.0"
    windows = platform.system() == "Windows"
    package = b.work / ("Arcospace.aab" if aab else "Arcospace.apk")
    options = ["--install-android-build-template"] if aab else []
    env = b.env.copy()
    key = b.work / "owner.keystore"
    signed = b.args.profile != "public"
    try:
        if signed:
            require(re.fullmatch("[0-9a-f]{64}", b.spec["android_certificate_sha256"]),
                    "Pin the owner Android certificate SHA-256")
            key.write_bytes(base64.b64decode(setting("ARC_KEYSTORE"), validate=True))
            env.update(GODOT_ANDROID_KEYSTORE_RELEASE_PATH=str(key),
                       GODOT_ANDROID_KEYSTORE_RELEASE_USER=setting("ARC_ALIAS"),
                       GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=setting("ARC_PASSWORD"))
        b.godot("Export ARM64", *options, "--export-release", "Android", package, env=env)
    finally:
        key.unlink(missing_ok=True)
    b.report["step"] = "Check Android package"
    read_android(package, b.payload)
    b.report["pack_verified"] = True
    if aab:
        java = Path(setting("JAVA_HOME")) / "bin"
        jar = Path(setting("ARC_BUNDLETOOL"))
        require(digest(jar.read_bytes()) == "a099cfa1543f55593bc2ed16a70a7c67fe54b1747bb7301f37fdfd6d91028e29",
                "Expected bundletool-all-1.18.3.jar")
        xml = b.run("Check AAB identity", java / "java", "-jar", jar.resolve(), "dump", "manifest",
                    "--bundle=" + str(package))
        manifest = ET.fromstring(xml)
        ns = "{http://schemas.android.com/apk/res/android}"
        require(manifest.get("package") == b.spec["android_id"]
                and manifest.get(ns + "versionCode") == str(b.spec["build"])
                and manifest.get(ns + "versionName") == b.spec["version"], "AAB identity mismatch")
        result = b.run("Verify JAR signature", java / "jarsigner", "-J-Duser.language=en", "-verify", package)
        require("jar verified." in result, "Invalid AAB signature")
        cert = b.run("Check AAB certificate", java / "keytool", "-printcert", "-jarfile", package)
        match = re.search(r"SHA256:\s*([0-9A-F:]+)", cert)
    else:
        xml = b.run("Check APK identity", tools / ("aapt.exe" if windows else "aapt"), "dump", "xmltree",
                    package, "AndroidManifest.xml")
        require(f'package="{b.spec["android_id"]}"' in xml
                and re.search(r'android:versionName[^=]*="' + re.escape(b.spec["version"]) + '"', xml)
                and re.search(r'android:versionCode.*0x0*' + format(b.spec["build"], "x") + r'\s*$', xml, re.M),
                "Android ID, version or build mismatch")
        if not signed:
            return package
        cert = b.run("Verify APK certificate", tools / ("apksigner.bat" if windows else "apksigner"),
                     "verify", "--verbose", "--print-certs", package)
        match = re.search(r"Signer #1 certificate SHA-256 digest: ([0-9a-fA-F]+)", cert)
    require(match and match[1].replace(":", "").lower() == b.spec["android_certificate_sha256"],
            "Unexpected Android signing identity")
    b.report["signing"] = "verified owner certificate"
    if b.args.serial:
        def adb(*args):
            return b.run("Android device smoke", Path(setting("ANDROID_HOME")) / "platform-tools/adb",
                         "-s", b.args.serial, *args)
        app = b.spec["android_id"]
        require("Success" in adb("install", "-r", package), "APK update rejected")
        adb("shell", "am", "force-stop", app)
        adb("shell", "monkey", "-p", app, "-c", "android.intent.category.LAUNCHER", "1")
        time.sleep(20)
        require(adb("shell", "pidof", app) and any(app in line and "ResumedActivity" in line
                for line in adb("shell", "dumpsys", "activity", "activities").splitlines()), "APK failed to resume")
        b.report["startup"] = "Android activity resumed"
    return package


def simulator_probe(project, payload):
    config = project / "project.godot"
    config.write_text(config.read_text(encoding="utf-8").replace('[autoload]', '[autoload]\n'
                      'AlphaSmoke="*res://alpha_smoke.gd"'), encoding="utf-8")
    probe = (project / "tools/alpha_simulator.gd.in").read_text(encoding="utf-8")
    (project / "alpha_smoke.gd").write_text(probe.replace("@FILES@", json.dumps(sorted(payload))), encoding="utf-8")


def smoke(b, app, env):
    def sim(*args):
        return b.run("simctl " + args[0], "xcrun", "simctl", *args, env=env, timeout=240)

    devices = json.loads(sim("list", "devices", "available", "-j"))["devices"]
    phones = [device for runtime, items in sorted(devices.items(), reverse=True) if ".iOS-" in runtime
              for device in items if device["name"].startswith("iPhone") and device["state"] == "Shutdown"]
    require(phones, "Install an available iPhone simulator runtime")
    # Erase only the newly created clone so a previous install cannot satisfy this run.
    udid = sim("clone", phones[0]["udid"], "Arcospace-" + b.work.name)
    require(re.fullmatch("[A-Fa-f0-9-]{36}", udid), "Simulator clone failed")
    try:
        sim("erase", udid)
        sim("boot", udid)
        sim("bootstatus", udid, "-b")
        sim("install", udid, app)
        bundle = b.spec["ios_id"]
        container = Path(sim("get_app_container", udid, bundle, "data"))
        sim("launch", udid, bundle)
        b.report["step"] = "iPhone menu to Starfront smoke"
        for _ in range(120):
            for marker in container.rglob("alpha-smoke.txt"):
                if marker.read_text() == "menu -> expedition":
                    b.report["startup"] = "iPhone simulator Compatibility menu -> expedition"
                    return
            time.sleep(1)
        require(False, "iPhone smoke timed out")
    finally:
        previous = b.report["step"]
        try:
            sim("shutdown", udid)
        finally:
            sim("delete", udid)
            b.report["step"] = previous


def check_app(b, app):
    with (app / "Info.plist").open("rb") as stream:
        plist = plistlib.load(stream)
    require(plist["CFBundleIdentifier"] == b.spec["ios_id"]
            and plist["CFBundleShortVersionString"] == b.spec["version"]
            and plist["CFBundleVersion"] == str(b.spec["build"]), "iOS bundle identity mismatch")
    pack, = app.rglob("*.pck")
    with pack.open("rb") as stream:
        read_pck(stream, b.payload)
    b.report["pack_verified"] = True


def apple(b):
    folder = b.work / "ios"
    folder.mkdir()
    b.godot("Export iOS project", "--export-release", "iOS", folder / "Arcospace.ipa")
    env = dict(b.env, HOME=str(Path.home()))
    b.report["xcode"] = b.run("Check Xcode", "xcodebuild", "-version", env=env)
    command = ["xcodebuild", "-project", folder / "Arcospace.xcodeproj", "-scheme", "Arcospace",
               "-configuration", "Release", "-derivedDataPath", b.work / "derived"]
    if b.args.target == "simulator":
        products = b.work / "products"
        b.run("Build unsigned simulator", *command, "-sdk", "iphonesimulator", "-destination",
              "generic/platform=iOS Simulator", "CODE_SIGNING_ALLOWED=NO", "ARCHS=arm64",
              "CONFIGURATION_BUILD_DIR=" + str(products), "build", env=env)
        app, = products.glob("*.app")
        check_app(b, app)
        smoke(b, app, env)
        package = b.work / "simulator.zip"
        b.run("Package simulator", "ditto", "-c", "-k", "--keepParent", app, package, env=env)
        return package

    team = setting("ARC_APPLE_TEAM")
    profile = setting("ARC_APPLE_PROFILE")
    archive = b.work / "Arcospace.xcarchive"
    b.run("Archive provisioned iOS", *command, "-destination", "generic/platform=iOS", "-archivePath", archive,
          "DEVELOPMENT_TEAM=" + team, "CODE_SIGN_STYLE=Manual", "CODE_SIGN_IDENTITY=Apple Distribution",
          "PROVISIONING_PROFILE_SPECIFIER=" + profile, "archive", env=env)
    options = b.work / "ExportOptions.plist"
    options.write_bytes(plistlib.dumps(dict(method="app-store-connect", destination="export", teamID=team,
                        signingStyle="manual", manageAppVersionAndBuildNumber=False,
                        provisioningProfiles={b.spec["ios_id"]: profile})))
    b.run("Local IPA export", "xcodebuild", "-exportArchive", "-archivePath", archive,
          "-exportOptionsPlist", options, "-exportPath", b.work / "ipa", env=env)
    ipa, = (b.work / "ipa").glob("*.ipa")
    b.run("Inspect IPA", "ditto", "-x", "-k", ipa, b.work / "inspect", env=env)
    app, = (b.work / "inspect/Payload").glob("*.app")
    check_app(b, app)
    b.run("Verify iOS signature", "codesign", "--verify", "--deep", "--strict", app, env=env)
    expected_cert = os.getenv("ARC_APPLE_EXPECTED_CERT_SHA256")
    expected_uuid = os.getenv("ARC_APPLE_EXPECTED_PROFILE_UUID")
    require(bool(expected_cert) == bool(expected_uuid), "Incomplete expected Apple signing identity")
    if expected_cert:
        # The protected Mac wrapper binds the imported identity to the profile.
        # Verify the exported IPA still uses precisely that certificate/profile.
        require(re.fullmatch(r"[a-f0-9]{64}", expected_cert), "Invalid expected Apple signing certificate")
        certificate = b.work / "signed-certificate-"
        b.run("Inspect signing certificate", "codesign", "-d", "--extract-certificates=" + str(certificate), app, env=env)
        require(digest(Path(str(certificate) + "0").read_bytes()) == expected_cert,
                "Exported IPA signing certificate mismatch")
        profile_bytes = b.run("Inspect embedded provisioning profile", "security", "cms", "-D",
                              "-i", app / "embedded.mobileprovision", env=env).encode()
        from alpha_apple_ci import validate_profile
        actual_uuid, certificates = validate_profile(plistlib.loads(profile_bytes), team, b.spec["ios_id"])
        require(actual_uuid == expected_uuid
                and expected_cert in {digest(der) for der in certificates}, "Exported IPA profile mismatch")
        identity = b.run("Inspect signed application team", "codesign", "-dv", "--verbose=4", app, env=env)
        require(re.search(r"(?m)^TeamIdentifier=" + re.escape(team) + r"$", identity),
                "Exported IPA team mismatch")
        b.report["ios_certificate_sha256"] = expected_cert
    b.report["signing"] = "verified device archive"
    return ipa
