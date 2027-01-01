"""Closed allowlist for release-ready derivatives. Never extract a supplied ZIP wholesale."""
import hashlib
import io
import json
import os
import re
import urllib.parse
import urllib.request
import zipfile


class Failure(Exception):
    """Only static diagnostics (no remote responses, secrets or private paths)."""


def require(condition, message):
    if not condition:
        raise Failure(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def canonical(obj):
    return (json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=False) + "\n").encode()


def setting(name):
    value = os.getenv(name)
    require(value, "Set " + name)
    return value


def identifier(value):
    require(isinstance(value, str) and re.fullmatch(r"[a-zA-Z0-9_-]{8,200}", value), "Invalid Drive ID")
    return value


def archive(files):
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w", compression=zipfile.ZIP_STORED) as target:
        for path, data in sorted(files.items()):
            info = zipfile.ZipInfo(path, (1980, 1, 1, 0, 0, 0))
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            target.writestr(info, data)
    return out.getvalue()


PLANET = r"private/planets/playswap/(?:map|detail)/[a-z0-9-]+-(?:(?:colour|normal|emission|orm)\.jpg|clouds\.webp|ring\.png)"
POI = r"private/poi/playswap/(?:catalog\.cfg|(?:map|dossier)/(?:[a-z_0-9]+\.(?:gltf|bin)|textures/[A-Za-z0-9_-][A-Za-z0-9_. -]*\.(?:jpg|jpeg|png|webp)))"
BANK = r"private/(?:space|ground|starfront|ui)_sfx/\d\d-\d\d\d\.ogg"
PREVIEW = r"private/music_preview/(?:alkakrab_0[1238]|torone_explore_03|torone_action_0[12]|torone_boss|zhanko_rescue)\.ogg"
NOTICE = "alpha-attribution.txt"


ARCHIVE_MAX = 256 * 1024 * 1024
MEMBER_MAX = 32 * 1024 * 1024
EXPANDED_MAX = 512 * 1024 * 1024
MAX_ARCHIVE_ENTRIES = 8192
MAX_EXPANSION_RATIO = 250


def runtime_path(path):
    return any(re.fullmatch(pattern, path) for pattern in (PLANET, POI, BANK, PREVIEW))


def safe_member(path):
    # Reject paths whose normalization could change their meaning on any target.
    parts = path.split("/")
    return (path and len(path) <= 512 and all(ord(c) >= 32 and c not in '\\:*?"<>|' for c in path)
            and all(part not in ("", ".", "..") and part.rstrip(". ") == part
                    and not re.fullmatch(r"(?i)(con|prn|aux|nul|com[1-9]|lpt[1-9])", part.split(".")[0])
                    for part in parts))


def archive_specs(bundle):
    specs = bundle.get("archives", {})
    require(isinstance(specs, dict) and len(specs) <= 16, "Invalid source archives")
    filenames = set()
    for key, spec in specs.items():
        require(re.fullmatch(r"[a-z][a-z0-9_-]{0,63}", key)
                and isinstance(spec, dict) and set(spec) == {"filename", "source_version", "sha256"},
                "Invalid source archive")
        name = spec["filename"]
        require(re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9 ._()-]{0,180}\.zip", name)
                and safe_member(name) and name.casefold() not in filenames, "Unsafe or duplicate archive filename")
        filenames.add(name.casefold())
        require((spec["source_version"] is None or (isinstance(spec["source_version"], str) and re.fullmatch(r"[1-9][0-9]*", spec["source_version"])))
                and re.fullmatch("[0-9a-f]{64}", spec["sha256"]), "Missing archive source pin")
    return specs


def require_archive_versions(bundle):
    require(all(spec["source_version"] is not None for spec in archive_specs(bundle).values()),
            "Online archive preparation requires verified Drive versions")


def inventory(profile, bundle):
    require(profile in ("alpha", "audition") and re.fullmatch(r"[1-9]\d*", bundle["version"]),
            "Invalid bundle profile or version")
    specs = archive_specs(bundle)
    rows = {}
    seen_paths, seen_ids, seen_members, used = set(), set(), set(), set()
    common = {"path", "sha256", "status", "license", "attribution"}
    for row in bundle["files"]:
        direct = set(row) == common | {"id", "source_version"}
        packed = set(row) == common | {"archive", "member"}
        require(direct or packed, "Invalid approval fields")
        path = row["path"]
        music = re.fullmatch(PREVIEW, path)
        require(runtime_path(path) and safe_member(path), "Unsupported asset destination")
        require(path.casefold() not in seen_paths, "Duplicate destination")
        seen_paths.add(path.casefold())
        require(row["status"] == "approved" or (profile == "audition" and row["status"] == "owner-only"),
                "Missing license approval")
        require(not music or (profile == "audition" and row["status"] == "owner-only")
                or (profile == "alpha" and row["status"] == "approved"
                    and not path.endswith("/torone_boss.ogg")),
                "Separate boss music remains audition-only")
        require(row["license"].strip() and row["attribution"].strip(), "Missing license or attribution")
        require(re.fullmatch("[0-9a-f]{64}", row["sha256"]), "Missing source hash")
        if direct:
            key = identifier(row["id"])
            require(isinstance(row["source_version"], str) and re.fullmatch("[1-9][0-9]*", row["source_version"]) and key not in seen_ids,
                    "Missing source version or duplicate source")
            seen_ids.add(key)
        else:
            key = row["archive"]
            member = row["member"]
            require(key in specs and member == path, "Unknown archive or changed member path")
            require((key, member.casefold()) not in seen_members, "Duplicate archive member")
            seen_members.add((key, member.casefold()))
            used.add(key)
        rows[path] = row
    require(rows and used == specs.keys(), "No approved derivatives or unused archive source")
    return rows


def member_limit(path):
    if re.fullmatch(PREVIEW, path):
        return 8 * 1024 * 1024
    if re.fullmatch(BANK, path):
        return 192 * 1024
    return MEMBER_MAX


def checked_members(z):
    infos = z.infolist()
    require(len(infos) <= MAX_ARCHIVE_ENTRIES, "Archive entry limit exceeded")
    seen, files, directories = {}, {}, {}
    expanded = 0
    for info in infos:
        is_dir = info.is_dir()
        name = info.orig_filename[:-1] if is_dir else info.orig_filename
        require(info.orig_filename == info.filename and safe_member(name), "Unsafe archive member")
        key = name.casefold()
        require(key not in seen, "Duplicate archive member")
        require(key not in directories or directories[key] == name, "Conflicting archive parent")
        seen[key] = name
        mode = (info.external_attr >> 16) & 0o170000
        require(mode in (0, 0o040000 if is_dir else 0o100000), "Nonregular archive member")
        require(not (info.flag_bits & 1) and info.compress_type in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED),
                "Unsupported or encrypted archive member")
        require(0 <= info.file_size <= member_limit(name) and 0 <= info.compress_size <= ARCHIVE_MAX
                and info.file_size <= max(1, info.compress_size) * MAX_EXPANSION_RATIO,
                "Archive member size or expansion limit exceeded")
        expanded += info.file_size
        require(expanded <= EXPANDED_MAX, "Archive expansion limit exceeded")
        if is_dir:
            require(info.file_size == 0, "Invalid archive directory")
            directories[key] = name
        else:
            files[name] = info
        for parent in range(1, len(name.split("/"))):
            directory = "/".join(name.split("/")[:parent])
            folded = directory.casefold()
            require((folded not in seen or seen[folded] == directory)
                    and (folded not in directories or directories[folded] == directory), "Conflicting archive parent")
            directories[folded] = directory
    require(not set(directories).intersection(path.casefold() for path in files), "Archive file/directory collision")
    return files


def read_source_archive(blob, selected=None, budget=None):
    """Read only allowlisted members after validating the entire ZIP directory.

    Passing no selection is an inventory-only candidate scan, not approval.
    """
    require(0 < len(blob) <= ARCHIVE_MAX, "Source archive exceeds byte limit")
    budget = EXPANDED_MAX if budget is None else min(budget, EXPANDED_MAX)
    try:
        with zipfile.ZipFile(io.BytesIO(blob)) as z:
            infos = checked_members(z)
            names = ({name for name in infos if runtime_path(name)} if selected is None else set(selected))
            require(names <= infos.keys() and all(runtime_path(name) for name in names), "Missing or unsupported archive member")
            require(sum(infos[name].file_size for name in names) <= budget, "Selected archive bytes exceed aggregate limit")
            result = {}
            total = 0
            for name in sorted(names):
                with z.open(infos[name]) as stream:
                    data = stream.read(member_limit(name) + 1)
                require(len(data) == infos[name].file_size and len(data) <= member_limit(name),
                        "Archive member size mismatch")
                total += len(data)
                require(total <= budget, "Selected archive bytes exceed limit")
                result[name] = data
            return result
    except (zipfile.BadZipFile, RuntimeError, NotImplementedError, ValueError, OSError):
        raise Failure("Invalid source ZIP encoding or checksum") from None


def read_local_archive(directory, filename):
    require(directory.is_dir() and not directory.is_symlink()
            and not (hasattr(directory, "is_junction") and directory.is_junction()), "Invalid offline archive directory")
    path = directory / filename
    require(path.is_file() and not path.is_symlink()
            and not (hasattr(path, "is_junction") and path.is_junction()), "Missing or linked source archive")
    require(path.stat().st_size <= ARCHIVE_MAX, "Source archive exceeds byte limit")
    with path.open("rb") as stream:
        return stream.read(ARCHIVE_MAX + 1)


def archive_files(bundle, rows, directory=None, drive=None, budget=None):
    specs = archive_specs(bundle)
    budget = EXPANDED_MAX if budget is None else min(budget, EXPANDED_MAX)
    require(budget >= 0, "Selected asset size limit exceeded")
    if not specs:
        return {}
    if directory is None:
        require_archive_versions(bundle)
        try:
            mapping = json.loads(setting("ARC_ARCHIVE_IDS"))
        except (ValueError, TypeError):
            raise Failure("Invalid protected archive mapping") from None
        require(isinstance(mapping, dict) and specs.keys() <= mapping.keys(), "Missing protected archive ID")
        ids = {key: identifier(mapping[key]) for key in specs}
        require(len(set(ids.values())) == len(ids)
                and not set(ids.values()).intersection(row["id"] for row in rows.values() if "id" in row),
                "Duplicate archive or direct source")
        require(drive is not None, "Source archive requires Drive")
    result = {}
    total = 0
    for key, spec in sorted(specs.items()):
        blob = (read_local_archive(directory, spec["filename"]) if directory is not None else
                drive.download(ids[key], spec["sha256"], spec["source_version"], max_bytes=ARCHIVE_MAX))
        require(digest(blob) == spec["sha256"], "Source archive hash mismatch")
        selected = {path for path, row in rows.items() if row.get("archive") == key}
        files = read_source_archive(blob, selected, budget=budget - total)
        for path, data in files.items():
            require(digest(data) == rows[path]["sha256"], "Source archive member checksum mismatch")
            total += len(data)
            require(total <= budget, "Selected archive bytes exceed aggregate limit")
            result[path] = data
    return result


def candidate_inventory(path, version):
    require(version is None or re.fullmatch(r"[1-9][0-9]*", version), "Invalid source version")
    require(re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9 ._()-]{0,180}\.zip", path.name), "Unsafe archive filename")
    blob = read_local_archive(path.parent, path.name)
    files = read_source_archive(blob)
    return dict(filename=path.name, source_version=version, sha256=digest(blob),
                files=[dict(member=name, path=name, sha256=digest(data), status="unreviewed",
                            license="", attribution="") for name, data in sorted(files.items())])


def dependencies(files):
    # Only the generated catalog subset is supported. Never import arbitrary scenes/scripts.
    poi = {p for p in files if p.startswith("private/poi/")}
    catalog = "private/poi/playswap/catalog.cfg"
    needed = set()
    if poi:
        require(catalog in poi, "Missing PoI catalog")
        needed.add(catalog)
        section = None
        for line in files[catalog].decode().splitlines():
            if not line or line.startswith(";"):
                continue
            if re.fullmatch(r"\[[a-z_0-9]+\]", line):
                section = line[1:-1]
            elif line.startswith(("map_scene=", "dossier_scene=")):
                tier = line.split("_")[0]
                scene = f"private/poi/playswap/{tier}/{section}.gltf"
                require(line == f'{tier}_scene="res://{scene}"' and scene in poi, "Invalid PoI scene reference")
                needed.add(scene)
                doc = json.loads(files[scene])
                for item in doc.get("images", []) + doc.get("buffers", []):
                    needed.add(scene.rsplit("/", 1)[0] + "/" + item["uri"])
            else:
                require(re.fullmatch(r"dossier_(authored_stage=true|(camera|marker|target)=Vector3\([-0-9., e]+\)|(fov|roll)=[0-9.-]+)", line),
                        "Unsupported PoI catalog entry")
        require(needed == poi and len(needed) > 1, "Missing or unused PoI dependency")
    for path, data in files.items():
        if path.startswith("private/planets/"):
            skin = path.split("/")[-1].rsplit("-", 1)[0]
            require(f"private/planets/playswap/map/{skin}-colour.jpg" in files, "Missing planet base map")
        if path.endswith(".ogg"):
            limit = 8 * 1024 * 1024 if re.fullmatch(PREVIEW, path) else 192 * 1024
            require(data.startswith(b"OggS") and b"vorbis" in data[:80] and len(data) <= limit,
                    "Invalid developer Vorbis take")


def assemble(profile, bundle, files):
    rows = inventory(profile, bundle)
    require(files.keys() == rows.keys(), "Missing or unexpected asset")
    for path, row in rows.items():
        require(files[path] and len(files[path]) <= member_limit(path) and digest(files[path]) == row["sha256"],
                "Source size or checksum mismatch")
    dependencies(files)
    notice = "\n\n".join(sorted({r["license"] + "\n" + r["attribution"] for r in rows.values()})) + "\n"
    require(sum(len(data) for data in files.values()) <= EXPANDED_MAX, "Selected assets exceed aggregate limit")
    payload = {**files, NOTICE: notice.encode()}
    manifest = dict(profile=profile, version=bundle["version"], files=[rows[p] for p in sorted(rows)],
                    attribution_sha256=digest(payload[NOTICE]))
    if bundle.get("archives"):
        manifest["archives"] = archive_specs(bundle)
    blob = archive({**payload, "manifest.json": canonical(manifest)})
    return blob, canonical(dict(manifest, sha256=digest(blob))), payload


def unpack(profile, bundle, blob):
    require(digest(blob) == bundle["sha256"], "Wrong bundle SHA-256")
    rows = inventory(profile, bundle)
    with zipfile.ZipFile(io.BytesIO(blob)) as z:
        require(sorted(z.namelist()) == sorted([*rows, NOTICE, "manifest.json"]), "Unexpected ZIP inventory")
        require(all(i.compress_type == zipfile.ZIP_STORED and i.file_size == i.compress_size
                    for i in z.infolist()), "Unsupported bundle encoding")
        files = {path: z.read(path) for path in rows}
    expected, _, payload = assemble(profile, bundle, files)
    require(blob == expected, "Noncanonical or stale bundle")
    return payload


def offline(root):
    require(root.is_dir() and not root.is_symlink()
            and not (hasattr(root, "is_junction") and root.is_junction()), "Invalid offline tree")
    files = {}
    total = 0
    for p in root.rglob("*"):
        require(not p.is_symlink() and not (hasattr(p, "is_junction") and p.is_junction()), "Linked offline file")
        if not p.is_dir():
            path = p.relative_to(root).as_posix()
            require(p.is_file() and runtime_path(path) and p.stat().st_size <= member_limit(path),
                    "Unexpected or oversized offline file")
            limit = min(member_limit(path), EXPANDED_MAX - total)
            require(p.stat().st_size <= limit, "Offline asset size limit exceeded")
            with p.open("rb") as stream:
                data = stream.read(limit + 1)
            total += len(data)
            require(len(data) <= member_limit(path) and total <= EXPANDED_MAX, "Offline asset size limit exceeded")
            files[path] = data
    return files


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args):
        raise Failure("Drive redirected a credentialed request")


class Drive:
    """Owner OAuth. Use the private library as an append-only, content-checked store."""
    API = "https://www.googleapis.com/drive/v3/files"
    FIELDS = "id,name,version,trashed,ownedByMe,shared,sha256Checksum,mimeType,parents"

    def __init__(self):
        self.folder = identifier(setting("ARC_DRIVE_FOLDER"))
        self.http = urllib.request.build_opener(NoRedirect)
        data = urllib.parse.urlencode(dict(client_id=setting("ARC_CLIENT_ID"),
                                           client_secret=setting("ARC_CLIENT_SECRET"),
                                           refresh_token=setting("ARC_REFRESH_TOKEN"),
                                           grant_type="refresh_token")).encode()
        with self.http.open("https://oauth2.googleapis.com/token", data, timeout=60) as response:
            self.token = json.load(response)["access_token"]
        folder = self.info(self.folder)
        require(folder["mimeType"] == "application/vnd.google-apps.folder", "Invalid owner library")

    def request(self, url, data=None, method=None, **headers):
        request = urllib.request.Request(url, data, {"Authorization": "Bearer " + self.token, **headers}, method=method)
        return self.http.open(request, timeout=300)

    def info(self, key):
        with self.request(self.API + "/" + identifier(key) + "?fields=" + self.FIELDS) as response:
            info = json.load(response)
        require(info["ownedByMe"] and not info["shared"] and not info["trashed"], "Require owner-private Drive item")
        return info

    def download(self, key, sha, version=None, max_bytes=None):
        info = self.info(key)
        require(info.get("sha256Checksum") == sha and (version is None or info["version"] == version),
                "Drive source version or checksum changed")
        with self.request(self.API + "/" + key + "?alt=media") as response:
            result = response.read() if max_bytes is None else response.read(max_bytes + 1)
        require(max_bytes is None or len(result) <= max_bytes, "Download exceeds byte limit")
        require(digest(result) == sha, "Drive download checksum mismatch")
        return result

    def find(self, name):
        require(re.fullmatch(r"[A-Za-z0-9._-]+", name), "Invalid Drive object name")
        q = f"'{self.folder}' in parents and name='{name}' and trashed=false"
        with self.request(self.API + "?" + urllib.parse.urlencode({"q": q, "fields": "nextPageToken,files(id)"})) as response:
            result = json.load(response)
        require(len(result["files"]) <= 1 and not result.get("nextPageToken"), "Ambiguous Drive object")
        return result["files"][0]["id"] if result["files"] else None

    def put(self, name, data):
        key = self.find(name)
        if key:
            require(self.info(key).get("sha256Checksum") == digest(data), "Version already exists, bump version")
            return
        url = "https://www.googleapis.com/upload/drive/v3/files?uploadType=resumable"
        with self.request(url, canonical(dict(name=name, parents=[self.folder])),
                          **{"Content-Type": "application/json"}) as response:
            session = response.headers["Location"]
        require(session.startswith("https://www.googleapis.com/upload/drive/v3/files?"), "Invalid upload location")
        with self.request(session, data, "PUT", **{"Content-Type": "application/octet-stream"}) as response:
            key = json.load(response)["id"]
        require(self.info(key).get("sha256Checksum") == digest(data) and self.find(name) == key,
                "Drive upload verification failed")


if __name__ == "__main__":
    import argparse
    from pathlib import Path
    parser = argparse.ArgumentParser(description="Inventory an owner-private overlay ZIP; no license approvals")
    parser.add_argument("archive", type=Path)
    parser.add_argument("--version", help="Verified Drive version; omit for offline-only inventory")
    args = parser.parse_args()
    try:
        print(json.dumps(candidate_inventory(args.archive, args.version), indent=2))
    except Failure as error:
        parser.exit(1, str(error) + "\n")
