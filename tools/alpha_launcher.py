"""Interactive, local-only release front end. All packaging/validation stays in alpha_release."""
import base64
import getpass
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys
import tempfile
import warnings

from alpha_assets import ARCHIVE_MAX, EXPANDED_MAX, Failure, archive_specs, canonical, digest, inventory, require
from alpha_release import ROOT, bundle_name, clean_commit
from alpha_apple_ci import apple_device_selected

REPO = "RPGMaster2000/arcospace"
SIGNING_ALIAS = "arcospace-alpha"


def plans(host):
    """Menu entries (description, profile, targets). CI never publishes to testers."""
    common = {
        "7": ("GitHub public smoke matrix (build checks only)", "public", ("ci",)),
        "8": ("GitHub closed alpha matrix (deliver to owner-private Drive ONLY)", "alpha", ("ci",)),
    }
    if host == "Windows":
        return {
            "1": ("Windows closed alpha ZIP", "alpha", ("windows",)),
            "2": ("Android closed alpha APK", "alpha", ("android",)),
            "3": ("Windows + Android closed alpha (same commit and bundle)", "alpha", ("windows", "android")),
            "4": ("Windows owner music audition ONLY", "audition", ("windows",)),
            "5": ("Android owner music audition ONLY", "audition", ("android",)),
            "6": ("Public Windows smoke (no private assets)", "public", ("windows",)),
            **common,
        }
    if host == "Darwin":
        return {
            "1": ("iPhone simulator closed alpha (test only)", "alpha", ("simulator",)),
            "2": ("Signed local iOS IPA (no TestFlight upload)", "alpha", ("device",)),
            "3": ("Android closed alpha APK", "alpha", ("android",)),
            "4": ("iPhone simulator owner music audition ONLY", "audition", ("simulator",)),
            "5": ("Android owner music audition ONLY", "audition", ("android",)),
            "6": ("Public iPhone simulator smoke (no private assets)", "public", ("simulator",)),
            **common,
        }
    return {
        "1": ("Android closed alpha APK", "alpha", ("android",)),
        "5": ("Android owner music audition ONLY", "audition", ("android",)),
        "6": ("Public Android smoke (unsigned)", "public", ("android",)),
        **common,
    }


def file_hash(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def regular_file(path):
    return path.is_file() and not path.is_symlink() and not (
        hasattr(path, "is_junction") and path.is_junction()
    )


def read_contract(commit):
    blob = subprocess.check_output(["git", "show", commit + ":release/contract.json"], cwd=ROOT, stderr=subprocess.PIPE)
    return json.loads(blob)


def check_commit(commit):
    require(clean_commit() == commit, "Checkout changed; start a new release session")


def bundle_spec(spec, profile):
    row = spec["bundles"][profile]
    inventory(profile, row)
    require(re.fullmatch(r"[a-f0-9]{64}", row["sha256"]), "The selected profile has no reviewed bundle pin")
    return row


def verify_bundle(path, profile, bundle):
    return (path.name == bundle_name(profile, bundle) + ".zip"
            and regular_file(path) and path.stat().st_size <= EXPANDED_MAX + 32 * 1024 * 1024
            and file_hash(path) == bundle["sha256"])


def candidate_paths(name, downloads, out):
    # Existing builds create a new immediate child directory under out.
    return [downloads / name, out / name, *sorted(out.glob("*/" + name))]


def find_bundle(profile, bundle, downloads, out):
    for path in candidate_paths(bundle_name(profile, bundle) + ".zip", downloads, out):
        if verify_bundle(path, profile, bundle):
            return path.resolve()
    return None


def source_archives_ok(directory, bundle):
    if not directory.is_dir() or directory.is_symlink():
        return False
    if not bundle.get("archives") or any("id" in row for row in bundle["files"]):
        return False  # Mixed individual assets require the explicit operator command.
    return all(regular_file(directory / spec["filename"])
               and (directory / spec["filename"]).stat().st_size <= ARCHIVE_MAX
               and file_hash(directory / spec["filename"]) == spec["sha256"]
               for spec in archive_specs(bundle).values())


def local_env(source=None):
    """Never pass inherited ARC owner secrets into unrelated builds."""
    return {key: value for key, value in (os.environ if source is None else source).items()
            if not key.upper().startswith(("ARC_", "GODOT_ANDROID_KEYSTORE_"))}


def prepare_command(profile, folder, out):
    require(profile in ("alpha", "audition"), "Cannot prepare a public bundle")
    return [sys.executable, str(ROOT / "tools/alpha_release.py"), "prepare", "--profile", profile,
            "--source-archives", str(folder), "--out", str(out)]


def build_command(profile, target, out, bundle=None):
    require(profile in ("public", "alpha", "audition")
            and target in ("windows", "android", "simulator", "device"), "Unsupported local build")
    require((profile == "public") == (bundle is None), "Private build requires exactly one pinned bundle")
    require(target != "device" or profile == "alpha", "Signed iOS requires the approved alpha profile")
    args = [sys.executable, str(ROOT / "tools/alpha_release.py"), "build", "--profile", profile,
            "--target", target, "--out", str(out)]
    if bundle is not None:
        args += ["--bundle", str(bundle)]
    return args


def run_pipeline(args, env):
    # The child prints sanitized phase progress; never print args, env or exception details.
    result = subprocess.run(args, cwd=ROOT, env=env)
    require(result.returncode == 0, "Pipeline stopped; inspect its last step and build report")


def obtain_bundle(profile, bundle, downloads, out, commit, ask=input, run=run_pipeline):
    pinned = find_bundle(profile, bundle, downloads, out)
    if pinned:
        return pinned
    name = bundle_name(profile, bundle) + ".zip"
    # Exact source filenames and checksums, never guessed or fetched.
    selected = downloads if source_archives_ok(downloads, bundle) else None
    if selected is None:
        print("No matching pinned bundle found. Expected:", name)
        if bundle.get("archives"):
            print("Alternatively select the directory containing these exact source ZIPs:")
            for spec in archive_specs(bundle).values():
                print("  " + spec["filename"])
        raw = ask("Pinned ZIP path or source ZIP directory (blank cancels): ").strip().strip('"')
        require(raw, "Cancelled before building")
        path = Path(raw).expanduser()
        if path.is_file():
            require(verify_bundle(path, profile, bundle), "Selected ZIP filename or SHA-256 does not match the reviewed pin")
            return path.resolve()
        pinned = path / name
        if verify_bundle(pinned, profile, bundle):
            return pinned.resolve()
        require(source_archives_ok(path, bundle), "Missing or mismatched source archives; use the operator guide for mixed sources")
        selected = path.resolve()
    print("Preparing the pinned bundle from verified local source ZIPs.")
    check_commit(commit)
    run(prepare_command(profile, selected, out), local_env())
    check_commit(commit)
    pinned = find_bundle(profile, bundle, downloads, out)
    require(pinned is not None, "Prepare did not produce the reviewed bundle")
    return pinned


def android_sdk_candidates(env, home):
    roots = [env.get("ANDROID_HOME"), env.get("ANDROID_SDK_ROOT")]
    if env.get("LOCALAPPDATA"):
        roots.append(str(Path(env["LOCALAPPDATA"]) / "Android" / "Sdk"))
    return [Path(p).expanduser() for p in roots if p] + [
        home / "Android" / "Sdk", home / "Library" / "Android" / "sdk"]


def java_candidates(env, host):
    candidates = [Path(env["JAVA_HOME"]).expanduser()] if env.get("JAVA_HOME") else []
    if host == "Windows":
        root = Path(env.get("ProgramFiles", r"C:\Program Files"))
        for vendor, glob in (("Eclipse Adoptium", "jdk-17*"), ("Microsoft", "jdk-17*"),
                             ("Java", "jdk-17*"), ("Zulu", "zulu-17*")):
            candidates.extend(sorted((root / vendor).glob(glob), reverse=True))
    elif host == "Darwin":
        candidates.extend(p / "Contents" / "Home" for p in
                          sorted(Path("/Library/Java/JavaVirtualMachines").glob("*17*.jdk"), reverse=True))
    else:
        candidates.extend(sorted(Path("/usr/lib/jvm").glob("java-17*"), reverse=True))
    return candidates


def java17(path, host):
    java = path / "bin" / ("java.exe" if host == "Windows" else "java")
    if not java.is_file():
        return False
    try:
        result = subprocess.run([str(java), "-version"], capture_output=True, text=True, timeout=15)
        return result.returncode == 0 and bool(re.search(r'\bversion\s+"17(?:[.\-+"]|$)', result.stderr + result.stdout))
    except (OSError, subprocess.SubprocessError):
        return False


def sdk_ready(path):
    return all((path / component).is_dir() for component in (
        "build-tools/36.1.0", "platforms/android-36", "platform-tools"))


def android_tools(env, home, host, probe_java=java17):
    sdk = next((p.resolve() for p in android_sdk_candidates(env, home) if sdk_ready(p)), None)
    java = next((p.resolve() for p in java_candidates(env, host) if probe_java(p, host)), None)
    require(sdk is not None, "Android SDK 36, platform-tools and build-tools 36.1.0 required; set ANDROID_HOME")
    require(java is not None, "JDK 17 required; set JAVA_HOME")
    return {"ANDROID_HOME": str(sdk), "JAVA_HOME": str(java)}


def signing_key(spec, home):
    require(re.fullmatch(r"[0-9a-f]{64}", spec["android_certificate_sha256"]), "Android certificate must be pinned first")
    key = home / "Arcospace-signing" / "arcospace-alpha.jks"
    require(regular_file(key) and 0 < key.stat().st_size <= 1024 * 1024,
            "Existing local Android key missing: ~/Arcospace-signing/arcospace-alpha.jks")
    return key


def hidden_password():
    # A getpass fallback might echo in redirected terminals; fail closed instead.
    with warnings.catch_warnings():
        warnings.simplefilter("error", getpass.GetPassWarning)
        try:
            password = getpass.getpass("Android keystore password (not saved): ")
        except getpass.GetPassWarning:
            raise Failure("Open an interactive terminal for password entry") from None
    require(password, "Android keystore password is required")
    return password


def android_signing_env(key, get_secret=hidden_password):
    with key.open("rb") as stream:
        data = stream.read(1024 * 1024 + 1)
    require(0 < len(data) <= 1024 * 1024, "Existing key file is invalid")
    return {"ARC_KEYSTORE": base64.b64encode(data).decode("ascii"),
            "ARC_ALIAS": SIGNING_ALIAS, "ARC_PASSWORD": get_secret()}


def verify_signing_key(key, password, java_home, expected, host):
    """Check exact alias/certificate before spending time on packaging."""
    keytool = Path(java_home) / "bin" / ("keytool.exe" if host == "Windows" else "keytool")
    require(keytool.is_file(), "JDK keytool is missing")
    env = local_env()
    env["ARC_PASSWORD"] = password
    try:
        # JDK reads the password from the child environment, never command-line arguments.
        result = subprocess.run([str(keytool), "-J-Duser.language=en", "-J-Duser.country=US",
                                 "-list", "-v", "-keystore", str(key), "-alias", SIGNING_ALIAS,
                                 "-storepass:env", "ARC_PASSWORD"],
                                env=env, capture_output=True, text=True, timeout=30)
        require(result.returncode == 0, "Android key password or alias rejected")
        match = re.search(r"SHA256:\s*([A-Fa-f0-9:]+)", result.stdout)
        require(match and match[1].replace(":", "").lower() == expected, "Android key certificate does not match the reviewed pin")
        # Listing the public certificate only authenticates the store. A
        # local, discarded CSR proves the same password also unlocks the key.
        with tempfile.TemporaryDirectory(prefix="arc-signing-check-") as temporary:
            request = Path(temporary) / "check.csr"
            proof = subprocess.run([str(keytool), "-certreq", "-keystore", str(key),
                                    "-alias", SIGNING_ALIAS, "-storepass:env", "ARC_PASSWORD",
                                    "-keypass:env", "ARC_PASSWORD", "-file", str(request)],
                                   env=env, capture_output=True, text=True, timeout=30)
            require(proof.returncode == 0 and request.is_file() and request.stat().st_size > 0,
                    "Android private key must use the same password as its keystore")
    finally:
        env.pop("ARC_PASSWORD", None)


def checked_report(out, before, commit, profile, target, contract_hash, bundle_hash):
    reports = []
    for path in out.iterdir():
        if path in before or not path.is_dir() or path.is_symlink():
            continue
        try:
            report = json.loads((path / "report.json").read_text(encoding="utf-8"))
        except (OSError, ValueError):
            continue
        if (report.get("success") is True and report.get("commit") == commit
                and report.get("profile") == profile and report.get("platform") == target
                and report.get("contract_sha256") == contract_hash
                and report.get("bundle_sha256") == bundle_hash):
            reports.append((path, report))
    require(len(reports) == 1, "Could not identify exactly one matching successful build report")
    folder, report = reports[0]
    suffix = {"windows": ".zip", "android": ".apk", "simulator": ".zip", "device": ".ipa"}[target]
    packages = list(folder.glob("Arcospace-*" + suffix))
    require(len(packages) == 1 and regular_file(packages[0])
            and (folder / "SHA256SUMS").is_file(), "Build report has no corresponding package or checksum")
    package = packages[0]
    sha = file_hash(package)
    require(report.get("sha256") == sha
            and (folder / "SHA256SUMS").read_text(encoding="ascii").strip() == f"{sha}  {package.name}",
            "Built package bytes do not match the report and checksum file")
    return package


def run_local(profile, targets, spec, commit, home=None, host=None, run=run_pipeline):
    home = Path.home() if home is None else home
    host = platform.system() if host is None else host
    require(all(t != "windows" or host == "Windows" for t in targets), "Windows target requires Windows")
    require(all(t not in ("simulator", "device") or host == "Darwin" for t in targets), "iOS requires Mac and Xcode")
    require(targets and "ci" not in targets, "Invalid local target")
    require(profile != "audition" or "device" not in targets, "No owner audition signed iOS distribution")
    check_commit(commit)
    if any(t in ("simulator", "device") for t in targets):
        require(shutil.which("xcodebuild") and shutil.which("xcrun"), "Install and select Xcode before iOS builds")
    out = home / "Arcospace-builds"
    require(not out.resolve().is_relative_to(ROOT), "Output must remain outside the repository")
    out.mkdir(parents=True, exist_ok=True)
    env = local_env()
    # Preflight the entire selection before spending time on the first platform.
    android = android_tools(env, home, host) if "android" in targets else {}
    key = signing_key(spec, home) if "android" in targets and profile != "public" else None
    apple = {}
    if "device" in targets:
        for variable in ("ARC_APPLE_TEAM", "ARC_APPLE_PROFILE"):
            require(os.getenv(variable), "Set " + variable + " for the already provisioned owner Mac")
            apple[variable] = os.environ[variable]
    bundle = None
    bundle_hash = None
    pinned = None
    if profile != "public":
        pinned = bundle_spec(spec, profile)
        bundle = obtain_bundle(profile, pinned, home / "Downloads", out, commit, run=run)
        bundle_hash = pinned["sha256"]
    contract_hash = digest(canonical(spec))
    if profile == "audition":
        print("OWNER AUDITION ONLY. Do not distribute any resulting package.")
    signing = {}
    packages = []
    try:
        if key is not None:
            signing = android_signing_env(key)
            verify_signing_key(key, signing["ARC_PASSWORD"], android["JAVA_HOME"],
                               spec["android_certificate_sha256"], host)
        for target in targets:
            check_commit(commit)
            if pinned:
                require(verify_bundle(bundle, profile, pinned), "Pinned bundle changed; stop this release")
            child_env = dict(env)
            if target == "android":
                child_env.update(android)
                child_env.update(signing)
            if target == "device":
                child_env.update(apple)
            before = set(out.iterdir())
            try:
                run(build_command(profile, target, out, bundle), child_env)
            finally:
                # Remove Android credentials even on failure. Never mutate os.environ.
                for variable in ("ARC_KEYSTORE", "ARC_ALIAS", "ARC_PASSWORD"):
                    child_env.pop(variable, None)
            check_commit(commit)
            package = checked_report(out, before, commit, profile, target, contract_hash, bundle_hash)
            packages.append(package)
            print("Verified local package:", package)
    finally:
        signing.clear()
    print("Builds complete. Reports and checksums are beside each package; no upload or invitation sent.")
    return packages


def ci_command(gh, remote_commit, commit, profile="public", ios_device=False):
    require(remote_commit == commit, "Local HEAD must match reviewed GitHub main exactly")
    require(profile in ("public", "alpha"), "Unsupported cloud build profile")
    require(not ios_device or profile == "alpha", "Signed iOS requires the private alpha profile")
    return [gh, "workflow", "run", "closed-alpha.yml", "--repo", REPO,
            "--ref", "main", "-f", "profile=" + profile, "-f", "expected_commit=" + commit, "-f", "ios_device=" + ("true" if ios_device else "false")]


def check_cloud_owner(gh, env):
    login = subprocess.run([gh, "api", "user", "--jq", ".login"], capture_output=True,
                           text=True, env=env, cwd=ROOT)
    require(login.returncode == 0 and login.stdout.strip().casefold() == REPO.split("/")[0].casefold(),
            "Private build must be dispatched by the repository owner")
    result = subprocess.run([gh, "secret", "list", "--repo", REPO, "--env", "alpha-owner",
                             "--json", "name", "--jq", ".[].name"],
                            capture_output=True, text=True, env=env, cwd=ROOT)
    needed = {"ARC_CLIENT_ID", "ARC_CLIENT_SECRET", "ARC_REFRESH_TOKEN", "ARC_DRIVE_FOLDER",
              "ARC_KEYSTORE", "ARC_ALIAS", "ARC_PASSWORD"}
    names = set(result.stdout.splitlines())
    require(result.returncode == 0 and needed <= names,
            "Configure the protected alpha-owner environment secrets before cloud builds")
    return apple_device_selected(names)


def dispatch_cloud(commit, profile):
    check_commit(commit)
    gh = shutil.which("gh")
    require(gh, "GitHub CLI (gh) must already be installed and authenticated")
    env = local_env()
    result = subprocess.run([gh, "api", "repos/" + REPO + "/commits/main", "--jq", ".sha"],
                            capture_output=True, text=True, env=env, cwd=ROOT)
    require(result.returncode == 0, "GitHub access unavailable; authenticate gh separately")
    require(result.stdout.strip() == commit, "Local HEAD must match reviewed GitHub main exactly")
    ios_device = check_cloud_owner(gh, env) if profile == "alpha" else False
    args = ci_command(gh, result.stdout.strip(), commit, profile, ios_device=ios_device)
    check_commit(commit)
    require(subprocess.run(args, cwd=ROOT, env=env).returncode == 0, "GitHub build dispatch failed")
    if profile == "alpha":
        print("Closed-alpha build dispatched: Windows ZIP, Android APK and "
              + ("signed iOS IPA." if ios_device else "unsigned iPhone simulator ZIP (test only; not installable on iPhone)."))
        print("Packages go only to the configured owner-private Drive. No tester invitations or publishing.")
        if not ios_device:
            print("Signed iOS remains blocked until all four protected Apple signing secrets are configured.")
    else:
        print("Public smoke dispatched. Check GitHub Actions for the run; no private assets or release upload.")


def main():
    require(sys.version_info >= (3, 13), "Python 3.13 or newer required")
    if sys.argv[1:] == ["--cloud-alpha"]:
        commit = clean_commit()
        spec = read_contract(commit)
        bundle_spec(spec, "alpha")
        dispatch_cloud(commit, "alpha")
        return 0
    require(not sys.argv[1:], "Use --cloud-alpha or start the interactive menu without arguments")
    menu = plans(platform.system())
    while True:
        commit = clean_commit()
        spec = read_contract(commit)
        print("\nArcospace release •", spec["version"], "build", spec["build"], "commit", commit[:12])
        for number, (label, _, _) in menu.items():
            print(f"{number}. {label}")
        print("0. Exit")
        option = input("Choose: ").strip()
        if not option or option == "0":
            return 0
        if option not in menu:
            print("Unknown menu option")
            continue
        _, profile, targets = menu[option]
        try:
            if targets == ("ci",):
                dispatch_cloud(commit, profile)
            else:
                run_local(profile, targets, spec, commit)
        except Failure as error:
            print("Stopped:", error)
        except (OSError, ValueError, subprocess.SubprocessError):
            print("Stopped: local prerequisites or pipeline unavailable; check the operator guide.")


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Failure as error:
        sys.exit(str(error))
    except (KeyboardInterrupt, EOFError):
        sys.exit("Cancelled")
