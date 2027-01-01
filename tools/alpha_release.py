"""Single entry point for owner preparation, offline releases and workflow_dispatch."""
import argparse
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
import urllib.error
import urllib.request
import zipfile

from alpha_assets import (Drive, Failure, NOTICE, EXPANDED_MAX, archive_files, assemble, canonical, digest, inventory,
                          member_limit, offline, require, require_archive_versions, setting, unpack)
from alpha_pack import read_pck

ROOT = Path(__file__).resolve().parents[1]
EDITORS = {"Windows": "win64.exe.zip", "Linux": "linux.x86_64.zip", "Darwin": "macos.universal.zip"}
PRESETS = {"windows": "Windows Desktop", "android": "Android", "aab": "Android",
           "simulator": "iOS", "device": "iOS"}


def clean_commit():
    def git(*args):
        return subprocess.check_output(["git", *args], cwd=ROOT, text=True, stderr=subprocess.PIPE).strip()
    require(not git("status", "--porcelain", "--untracked-files=all"), "Release requires a clean working tree")
    sha = git("rev-parse", "HEAD")
    require(os.getenv("GITHUB_SHA", sha) == sha, "Workflow checkout mismatch")
    return sha


def checkout(sha, work):
    path = work / "source.zip"
    subprocess.run(["git", "-c", "core.autocrlf=false", "archive", "--format=zip", "-0", "-o", path, sha],
                   cwd=ROOT, check=True, stderr=subprocess.PIPE)
    with zipfile.ZipFile(path) as z:
        require(not any(n.lower().startswith(("private/", ".godot/")) for n in z.namelist()),
                "Tracked private or imported files")
        z.extractall(work / "project")
    path.unlink()


def soundtrack(project, approval, profile):
    files = {path.relative_to(project).as_posix(): digest(path.read_bytes())
             for path in project.rglob("*") if path.is_file() and path.suffix.casefold() == ".mp3"}
    fingerprint = digest(canonical(files))
    if approval.get("status") == "none":
        require(not files and approval["sha256"] == fingerprint and not approval["attribution"],
                "Silent soundtrack contract forbids tracked MP3s")
    elif profile == "alpha":
        require(files and approval["status"] == "approved" and approval["sha256"] == fingerprint
                and approval["attribution"].strip(), "Tracked soundtrack requires review and approval")
    return fingerprint


def configure(project, spec, sha, target, payload):
    (project / ".arcospace-release-staged").touch()
    def patch(file, changes):
        path = project / file
        text = path.read_text(encoding="utf-8")
        for key, value in changes.items():
            text, count = re.subn("^" + re.escape(key) + "=.*$", key + "=" + json.dumps(value), text, flags=re.M)
            require(count == 1, "Missing or duplicate export setting " + key)
        path.write_text(text, encoding="utf-8", newline="\n")

    changes = {"config/version": spec["version"], "config/playtest_revision": sha[:8]}
    if target == "simulator":
        changes["renderer/rendering_method"] = "gl_compatibility"
    patch("project.godot", changes)
    settings = {"version/name": spec["version"], "version/code": spec["build"],
                "architectures/armeabi-v7a": False, "package/unique_name": spec["android_id"],
                "application/short_version": spec["version"], "application/version": str(spec["build"]),
                "application/bundle_identifier": spec["ios_id"]}
    if target == "android" and not payload:
        settings["package/signed"] = False
    if target == "aab":
        settings.update({"gradle_build/use_gradle_build": True, "gradle_build/export_format": 1})
    if target in ("simulator", "device"):
        settings["application/app_store_team_id"] = "SIMULATOR0" if target == "simulator" else setting("ARC_APPLE_TEAM")
    patch("export_presets.cfg", settings)
    extra = ["LICENSE.txt"]
    for path, data in payload.items():
        dest = project / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(data)
        if path.endswith(".ogg"):
            bank, take = dest.parent.name.removesuffix("_sfx"), dest.stem
            if bank == "ui":
                bank = "interface"
            script = "music_preview.gd" if bank == "music_preview" else f"{bank}_bank.gd"
            require(take in (project / "scripts/audio" / script).read_text(encoding="utf-8"),
                    "Unreferenced developer take")
            Path(str(dest) + ".import").write_text('[remap]\n\nimporter="keep"\n', encoding="utf-8")
            extra.append(path)
        if path.startswith("private/planets/"):
            skin = dest.name.rsplit("-", 1)[0]
            require('"' + skin + '"' in (project / "scripts/presentation/star_system/licensed_planets.gd").read_text(),
                    "Unknown planet skin")
    if payload:
        extra.append(NOTICE)
    presets = project / "export_presets.cfg"
    text = presets.read_text(encoding="utf-8").replace('include_filter="', 'include_filter="' + ", ".join(extra) + ", ")
    # Only byte-verified staged bank files are present. Normal editor exports
    # instead use the pinned GDC export plugin without changing the source ZIPs.
    for bank in ("space", "ground", "ui", "starfront"):
        if any(path.startswith(f"private/{bank}_sfx/") for path in payload):
            text = text.replace(f", private/{bank}_sfx/*", "")
    # Only the reviewed soundtrack rows (or explicit owner audition) are staged.
    if any(path.startswith("private/music_preview/") for path in payload):
        text = text.replace(", private/music_preview/*", "")
    presets.write_text(text, encoding="utf-8", newline="\n")
    if target == "simulator":
        from alpha_mobile import simulator_probe
        simulator_probe(project, payload)


def check_log(text):
    require(not re.search(r"(?m)^(SCRIPT ERROR|ERROR):", text), "Godot reported errors")


class Build:
    def __init__(self, args, work, out, report, spec):
        self.args, self.work, self.out, self.report, self.spec = args, work, out, report, spec
        self.project = work / "project"
        self.env = {k: v for k, v in os.environ.items()
                    if k.upper() in ("PATH", "SYSTEMROOT", "WINDIR", "COMSPEC", "PATHEXT", "TEMP", "TMP",
                                     "TMPDIR", "LANG", "JAVA_HOME", "ANDROID_HOME", "DEVELOPER_DIR", "USER", "USERNAME")}
        self.env.update(HOME=str(work), USERPROFILE=str(work), APPDATA=str(work / "roaming"),
                        LOCALAPPDATA=str(work / "local"), GRADLE_USER_HOME=str(work / "gradle"))
        for key in ("APPDATA", "LOCALAPPDATA"):
            Path(self.env[key]).mkdir()
        self.payload = {}
        self.log = out / "build.log"

    def run(self, step, *args, cwd=None, env=None, godot=False, timeout=1200):
        self.report["step"] = step
        print(step, flush=True)
        with self.log.open("a", encoding="utf-8") as log:
            print(step, file=log, flush=True)
            result = subprocess.run(args, cwd=cwd or self.work, env=env or self.env, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, timeout=timeout, encoding="utf-8", errors="replace")
            print("exit", result.returncode, file=log)
            if self.args.profile == "public" and self.args.target != "device":
                print(result.stdout, file=log)
            require(result.returncode == 0, f"{step} exited {result.returncode}")
            if godot:
                check_log(result.stdout)
            return result.stdout.strip()

    def download(self, suffix, local):
        name = "Godot_v" + self.spec["godot"] + "_" + suffix
        path = local or self.work / name
        if not local:
            url = "https://github.com/godotengine/godot-builds/releases/download/" + self.spec["godot"] + "/" + name
            with urllib.request.urlopen(url, timeout=300) as response, path.open("wb") as target:
                shutil.copyfileobj(response, target)
        with path.open("rb") as f:
            require(hashlib.file_digest(f, "sha256").hexdigest() == self.spec["downloads"][suffix],
                    "Godot checksum mismatch")
        return path.resolve()

    def install(self):
        system = platform.system()
        self.report["step"] = "Verify engine and templates"
        editor = self.download(EDITORS[system], self.args.editor)
        tpz = self.download("export_templates.tpz", self.args.templates)
        if system == "Darwin":
            self.run("Unpack macOS editor", "ditto", "-x", "-k", editor, self.work)
            self.engine = self.work / "Godot.app/Contents/MacOS/Godot"
            data = self.work / "Library/Application Support/Godot"
        else:
            with zipfile.ZipFile(editor) as z:
                z.extractall(self.work)
            if system == "Windows":
                self.engine = next(self.work.glob("*_console.exe"))
                data = self.work / "roaming/Godot"
            else:
                self.engine = next(self.work.glob("*linux.x86_64"))
                self.engine.chmod(0o755)
                data = self.work / ".local/share/godot"
        version = self.spec["godot"].replace("-", ".")
        dest = data / "export_templates" / version
        dest.mkdir(parents=True)
        prefix = {"Windows Desktop": "windows_", "Android": "android_", "iOS": "ios."}[PRESETS[self.args.target]]
        with zipfile.ZipFile(tpz) as z:
            for name in z.namelist():
                if name.startswith("templates/" + prefix):
                    (dest / Path(name).name).write_bytes(z.read(name))
        self.report["engine"] = self.run("Verify Godot", self.engine, "--version")
        require(self.report["engine"].startswith(version + ".official."), "Godot version mismatch")

    def godot(self, step, *args, env=None):
        return self.run(step, self.engine, "--headless", "--path", self.project, *args, env=env, godot=True)

    def windows(self):
        folder = self.work / "portable"
        folder.mkdir()
        self.godot("Export Windows", "--export-release", "Windows Desktop", folder / "Arcospace.exe")
        for name in ["LICENSE.txt"] + ([NOTICE] if self.payload else []):
            shutil.copyfile(self.project / name, folder / name)
        self.report["step"] = "Verify portable ZIP"
        require(all(p.is_file() and (p.name in ("Arcospace.exe", "Arcospace.pck", "LICENSE.txt", NOTICE)
                    or p.suffix.lower() == ".dll") for p in folder.iterdir()), "Unexpected portable file")
        package = self.work / "portable.zip"
        shutil.make_archive(str(package.with_suffix("")), "zip", folder)
        installed = self.work / "installed"
        with zipfile.ZipFile(package) as z:
            z.extractall(installed)
        pack = installed / "Arcospace.pck"
        with pack.open("rb") as stream:
            read_pck(stream, self.payload)
        self.report["pack_verified"] = True
        log = self.work / "launch.log"
        # Empty user profile, installed files only. No project, editor, or --main-pack override.
        runtime = dict(self.env, APPDATA=str(self.work / "fresh"))
        Path(runtime["APPDATA"]).mkdir()
        self.run("Launch portable EXE", installed / "Arcospace.exe", "--headless", "--audio-driver", "Dummy",
                 "--log-file", log, "--quit-after", "60", env=runtime, cwd=installed, timeout=120)
        output = log.read_text(encoding="utf-8")
        if self.args.profile == "public":
            (self.out / "startup.log").write_text(output, encoding="utf-8")
        check_log(output)
        require("Godot Engine" in output, "No startup marker")
        self.report["startup"] = "portable headless"
        self.verify_resources(pack)
        output = self.run("Packed Starfront and Continue", self.engine, "--main-pack", pack, "--headless",
                          "--audio-driver", "Dummy", "--script", self.project / "tests/startup_flow_test.gd",
                          "--", "--playtest", "--verify-continue", "--verify-pack", cwd=installed, godot=True)
        require(re.search(r"Startup flow: \d+ checks, 0 failures", output), "Missing packed startup result")
        self.report["continue_verified"] = True
        return package

    def verify_resources(self, pack):
        if self.payload:
            probe = self.work / "resources.gd"
            probe.write_text((self.project / "tools/alpha_resources.gd.in").read_text().replace(
                "@FILES@", json.dumps(sorted(self.payload))), encoding="utf-8")
            output = self.run("Load private runtime resources", self.engine, "--main-pack", pack, "--headless",
                              "--script", probe, cwd=pack.parent, godot=True)
            require("OVERLAYS_OK" in output, "Private resource verification failed")

    def build(self, drive):
        args, report = self.args, self.report
        target = args.target
        require(target != "windows" or platform.system() == "Windows", "Windows smoke requires Windows")
        require(target not in ("simulator", "device") or platform.system() == "Darwin", "iOS requires macOS and Xcode")
        require(target != "device" or args.profile == "alpha", "Signed iOS requires approved alpha profile")
        require(target != "aab" or args.profile != "public", "AAB requires private profile")
        if args.profile != "public":
            if target in ("android", "aab"):
                for name in ("ARC_KEYSTORE", "ARC_ALIAS", "ARC_PASSWORD"):
                    setting(name)
            report["step"] = "Validate private bundle"
            bundle = self.spec["bundles"][args.profile]
            inventory(args.profile, bundle)
            require(re.fullmatch("[0-9a-f]{64}", bundle["sha256"]), "Commit the prepared bundle SHA-256 first")
            if args.bundle:
                blob = args.bundle.read_bytes()
            else:
                source = drive or Drive()
                key = source.find(bundle_name(args.profile, bundle) + ".zip")
                require(key, "Pinned Drive bundle missing")
                blob = source.download(key, bundle["sha256"])
            self.payload = unpack(args.profile, bundle, blob)
            report.update(bundle_version=bundle["version"], bundle_sha256=digest(blob))
        report["step"] = "Stage clean commit"
        checkout(report["commit"], self.work)
        report["soundtrack_sha256"] = soundtrack(self.project, self.spec["soundtrack"], args.profile)
        if args.profile == "alpha" and self.spec["soundtrack"]["status"] == "approved":
            self.payload[NOTICE] += ("\n" + self.spec["soundtrack"]["attribution"] + "\n").encode()
        configure(self.project, self.spec, report["commit"], target, self.payload)
        self.install()
        if target in ("android", "aab"):
            from alpha_mobile import android, configure_android
            configure_android(self)
        self.godot("Import project", "--editor", "--import", "--quit")
        if target == "windows":
            return self.windows()
        if target in ("android", "aab"):
            return android(self)
        from alpha_mobile import apple
        return apple(self)


def bundle_name(profile, bundle):
    return f"arcospace-{profile}-assets-v{bundle['version']}"


def prepare(args, spec, report, out, drive):
    bundle = spec["bundles"][args.profile]
    rows = inventory(args.profile, bundle)
    direct = {path: row for path, row in rows.items() if "id" in row}
    source_archives = getattr(args, "source_archives", None)
    if args.source or source_archives:
        require(not direct or args.source, "Mixed offline inputs require the direct source directory")
        require(not bundle.get("archives") or source_archives, "Offline archive sources require --source-archives")
        files = offline(args.source) if args.source else {}
        require(files.keys() == direct.keys(), "Unexpected or missing direct offline asset")
        files.update(archive_files(bundle, rows, directory=source_archives,
                                   budget=EXPANDED_MAX - sum(len(data) for data in files.values())))
    else:
        require_archive_versions(bundle)
        source = drive or Drive()
        files = {}
        remaining = EXPANDED_MAX
        for path, r in sorted(direct.items()):
            files[path] = source.download(r["id"], r["sha256"], r["source_version"],
                                          max_bytes=min(member_limit(path), remaining))
            remaining -= len(files[path])
        files.update(archive_files(bundle, rows, drive=source, budget=remaining))
    blob, sidecar, _ = assemble(args.profile, bundle, files)
    require(not bundle["sha256"] or digest(blob) == bundle["sha256"], "Pinned version changed")
    report.update(bundle_version=bundle["version"], bundle_sha256=digest(blob))
    name = bundle_name(args.profile, bundle)
    for ext, data in ((".zip", blob), (".json", sidecar)):
        if drive:
            drive.put(name + ext, data)
        else:
            (out / (name + ext)).write_bytes(data)
    print("Bundle SHA-256", digest(blob))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["prepare", "build"])
    parser.add_argument("--target", choices=PRESETS, default="windows")
    parser.add_argument("--profile", choices=["public", "alpha", "audition"], default="public")
    parser.add_argument("--serial", help="Explicitly install/update and smoke the APK on this adb device")
    parser.add_argument("--out", type=Path, default=Path.home() / "Arcospace-builds")
    parser.add_argument("--upload", action="store_true", help="Save private outputs to owner Drive")
    for option in ("source", "source-archives", "bundle", "editor", "templates"):
        parser.add_argument("--" + option, type=Path)
    args = parser.parse_args()
    require(args.profile != "public" or not (args.bundle or args.source or args.source_archives or args.upload or args.action == "prepare"),
            "Public fallback cannot access private assets or Drive")
    require(not ((args.source or args.source_archives) if args.action == "build" else args.bundle), "Wrong offline input for operation")
    require(not args.serial or (args.action == "build" and args.target == "android" and args.profile != "public"),
            "A device smoke requires a signed APK")
    sha = clean_commit()
    config = subprocess.check_output(["git", "show", sha + ":release/contract.json"], cwd=ROOT, stderr=subprocess.PIPE)
    spec = json.loads(config)
    require(spec["android_id"] == "com.example.arcospace", "Unexpected Android identity")
    require(re.fullmatch(r"\d+\.\d+\.\d+", spec["version"]) and 0 < spec["build"] <= 2100000000,
            "Invalid release version or build")
    out = args.out.resolve()
    require(not out.is_relative_to(ROOT), "Output must be outside the checkout")
    out.mkdir(parents=True, exist_ok=True)
    name = f"Arcospace-{spec['version']}-{spec['build']}-{sha[:12]}-{args.profile}-{args.target if args.action == 'build' else 'assets'}"
    out = Path(tempfile.mkdtemp(prefix=name + "-", dir=out))
    report = dict(commit=sha, contract_sha256=digest(canonical(spec)), version=spec["version"], build=spec["build"],
                  profile=args.profile, platform=args.target if args.action == "build" else None,
                  godot=spec["godot"], templates_sha256=spec["downloads"]["export_templates.tpz"],
                  signing="unsigned", startup="not run", pack_verified=False, success=False, step=args.action)
    print("Output", out, flush=True)
    try:
        if args.action == "prepare" and not args.source_archives:
            require_archive_versions(spec["bundles"][args.profile])
        drive = Drive() if args.upload else None
        if args.action == "prepare":
            prepare(args, spec, report, out, drive)
        else:
            with tempfile.TemporaryDirectory(prefix="arc-") as work:
                package = Build(args, Path(work), out, report, spec).build(drive)
                dest = out / (name + package.suffix)
                shutil.copyfile(package, dest)
                with dest.open("rb") as stream:
                    report["sha256"] = hashlib.file_digest(stream, "sha256").hexdigest()
                sums = out / "SHA256SUMS"
                sums.write_text(f"{report['sha256']}  {dest.name}\n", encoding="ascii")
                if drive:
                    report["step"] = "Private Drive delivery"
                    label = name + "-" + report["sha256"][:12]
                    drive.put(label + package.suffix, dest.read_bytes())
                    drive.put(label + ".sha256", f"{report['sha256']}  {label}{package.suffix}\n".encode())
                    drive.put(label + ".json", canonical(dict(report, success=True)))
        report["success"] = True
    finally:
        (out / "report.json").write_bytes(canonical(report))
        if not report["success"]:
            print("Failed during", report["step"], file=sys.stderr)


if __name__ == "__main__":
    try:
        main()
    except Failure as error:
        sys.exit(str(error))
    except urllib.error.HTTPError as error:
        sys.exit(f"Service returned HTTP {error.code}")
    except Exception as error:
        sys.exit("Release failed (" + type(error).__name__ + "). Check inputs and the last build step.")
