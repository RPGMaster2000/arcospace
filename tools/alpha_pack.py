"""Inspect the actual Godot 4.7 pack or Android assets, including remapped resources."""
import hashlib
from pathlib import Path
import re
import struct
import zipfile

from alpha_assets import require


def read_pck(stream, payload):
    magic, version, major, minor, patch, flags, base, directory = struct.unpack("<4s5I2Q", stream.read(40))
    require(magic == b"GDPC" and version in (3, 4) and (major, minor, patch) == (4, 7, 2)
            and not flags & 1, "Wrong or encrypted PCK")
    stream.seek(directory)
    count, = struct.unpack("<I", stream.read(4))
    entries = {}
    for _ in range(count):
        size, = struct.unpack("<I", stream.read(4))
        name = stream.read(size).rstrip(b"\0").decode().removeprefix("res://")
        offset, length, _, flags = struct.unpack("<QQ16sI", stream.read(36))
        require(name not in entries and flags == 0, "Invalid PCK entry")
        entries[name] = (base + offset, length)

    def read(name):
        pos, size = entries[name]
        stream.seek(pos)
        return stream.read(size)

    verify(entries.keys(), read, payload)


def read_android(path, payload):
    prefix = "base/assets/" if path.suffix == ".aab" else "assets/"
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        require(len(names) == len(set(names)), "Duplicate Android entry")
        require({n.split("lib/", 1)[1].split("/")[0] for n in names
                 if re.match(r"(base/)?lib/[^/]+/.*\.so$", n)} == {"arm64-v8a"}, "Wrong Android ABI")
        require(not any("private/" in n.lower() and not n.startswith(prefix) for n in names),
                "Loose Android private asset")
        verify({n[len(prefix):] for n in names if n.startswith(prefix) and not n.endswith("/")},
               lambda n: z.read(prefix + n), payload)


def verify(names, read, payload):
    require({"project.binary", "assets/fonts/OFL.txt", "LICENSE.txt"} <= names, "Missing project or license")
    allowed = set()
    for path, data in payload.items():
        if path.endswith(".bin"):
            # External glTF buffers are baked into the imported scene, never copied raw.
            continue
        if path.endswith((".ogg", ".cfg", ".txt")):
            require(path in names and read(path) == data, "Missing or altered raw runtime file")
            allowed.add(path)
            continue
        metadata = path + ".import"
        require(metadata in names, "Missing private resource remap")
        targets = re.findall(rb'(?m)^path(?:\.[^=]+)?="res://([^"]+)"', read(metadata))
        require(targets, "Empty resource remap")
        token = hashlib.md5(("res://" + path).encode(), usedforsecurity=False).hexdigest()
        for target in targets:
            name = target.decode()
            require(name.startswith(".godot/imported/" + Path(path).name + "-" + token + ".")
                    and name in names and read(name), "Missing imported runtime resource")
        allowed.add(metadata)
    # Imported names lose their source directories. Link each back to a packaged
    # .import via Godot's source path token, including orphaned audio/textures.
    origins = {hashlib.md5(("res://" + n[:-7]).encode(), usedforsecurity=False).hexdigest()
               for n in names if n.endswith(".import")}
    for name in names:
        if name.startswith(".godot/imported/"):
            require(name.rsplit("-", 1)[-1].split(".")[0] in origins, "Orphan imported asset")
        lower = name.lower().replace("\\", "/")
        require(lower not in ("release.cmd", "release.sh")
                and not lower.startswith(("tools/", "tests/", "docs/", "release/"))
                and not lower.endswith((".keystore", ".jks", ".p12", ".zip", ".gdignore"))
                and ".." not in lower.split("/"), "Forbidden pack file")
        if "private" in lower.split("/") or name == "alpha-attribution.txt":
            require(name in allowed, "Unexpected private pack entry")
