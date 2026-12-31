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
    require(re.fullmatch(r"[a-zA-Z0-9_-]{8,200}", value), "Invalid Drive ID")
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


def inventory(profile, bundle):
    require(profile in ("alpha", "audition") and re.fullmatch(r"[1-9]\d*", bundle["version"]),
            "Invalid bundle profile or version")
    rows = {}
    seen = set()
    for row in bundle["files"]:
        require(set(row) == {"id", "source_version", "path", "sha256", "status", "license", "attribution"},
                "Invalid approval fields")
        path = row["path"]
        audio = re.fullmatch(BANK, path) or re.fullmatch(PREVIEW, path)
        require(audio or re.fullmatch(PLANET, path) or re.fullmatch(POI, path), "Unsupported asset destination")
        require(not any(re.fullmatch(r"(?i)(con|prn|aux|nul|com[1-9]|lpt[1-9])", part.split(".")[0]) for part in path.split("/")), "Reserved asset path")
        require(row["status"] == "approved" or (profile == "audition" and row["status"] == "owner-only"),
                "Missing license approval")
        require(not audio or (profile == "audition" and row["status"] == "owner-only"),
                "Developer bank is audition-only")
        require(row["license"].strip() and row["attribution"].strip(), "Missing license or attribution")
        require(re.fullmatch("[0-9a-f]{64}", row["sha256"]) and re.fullmatch("[1-9][0-9]*", row["source_version"]),
                "Missing source version or hash")
        keys = {path.casefold(), identifier(row["id"])}
        require(not keys.intersection(seen), "Duplicate destination or source")
        seen.update(keys)
        rows[path] = row
    require(rows, "No approved derivatives in this profile")
    return rows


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
        require(files[path] and digest(files[path]) == row["sha256"], "Source checksum mismatch")
    dependencies(files)
    notice = "\n\n".join(sorted({r["license"] + "\n" + r["attribution"] for r in rows.values()})) + "\n"
    payload = {**files, NOTICE: notice.encode()}
    manifest = dict(profile=profile, version=bundle["version"], files=[rows[p] for p in sorted(rows)],
                    attribution_sha256=digest(payload[NOTICE]))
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
    require(root.is_dir() and not root.is_symlink(), "Invalid offline tree")
    files = {}
    for p in root.rglob("*"):
        require(not p.is_symlink() and not (hasattr(p, "is_junction") and p.is_junction()), "Linked offline file")
        if not p.is_dir():
            files[p.relative_to(root).as_posix()] = p.read_bytes()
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

    def download(self, key, sha, version=None):
        info = self.info(key)
        require(info.get("sha256Checksum") == sha and (version is None or info["version"] == version),
                "Drive source version or checksum changed")
        with self.request(self.API + "/" + key + "?alt=media") as response:
            result = response.read()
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
