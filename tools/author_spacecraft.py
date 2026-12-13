"""Export the hand-authored Stage 11 assemblies and their shared PBR atlas.

The resulting OBJ groups are static scene inputs. The game never runs this tool.
Run with the original Fertile Soil CC0 archive as the sole external source.
"""

import argparse
import hashlib
import json
import math
import struct
import zipfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "assets/spacecraft/stage11"
FITTINGS = {
    "vent": "Spacestation_Structure_Fuselage_Straight_Horizontal_Vented.obj",
    "rib": "Spacestation_Structure_Ribbed_Straight.obj",
    "throat": "Spacestation_Propulsion_Thruster_Single_Small_Housing_Front.obj",
    "cannon": "Spacestation_Weapon_Flush_Mount_Cannon.obj",
}
# Atlas tiles are fixed material roles. Each entry is (colour, roughness, metallic).
SURFACES = {
    "navy": ((47, 66, 83), .56, .22), "navy_light": ((77, 104, 119), .52, .26),
    "pale": ((123, 141, 146), .49, .39), "alloy": ((108, 116, 121), .39, .74),
    "black": ((31, 39, 43), .52, .69), "gasket": ((18, 22, 24), .76, .13),
    "ceramic": ((54, 60, 63), .61, .26), "glass": ((24, 52, 65), .23, .42),
    "oxide": ((145, 67, 39), .54, .33), "ochre": ((162, 117, 52), .55, .25),
    "scrap": ((87, 94, 92), .57, .61), "copper": ((121, 78, 64), .43, .69),
    "stripe": ((183, 142, 71), .53, .25), "navy_mark": ((66, 94, 111), .49, .29),
    "warning": ((82, 72, 53), .57, .3), "rust_mark": ((120, 67, 48), .59, .25),
}
TILE = 256
GRID = 4
PLATING = {"navy", "navy_light", "pale", "oxide", "ochre", "scrap", "navy_mark", "rust_mark"}


def bake_atlas():
    rng = np.random.default_rng(4702)
    source = ROOT / "third_party/ambientcg/metalplates017a/panel_colour.webp"
    alloy = np.asarray(Image.open(source).convert("L").resize((TILE, TILE)), dtype=float)
    alloy = (alloy - np.median(alloy)) / 255.0
    yy, xx = np.mgrid[:TILE, :TILE]
    channels = [Image.new("RGB", (TILE * GRID, TILE * GRID)) for _ in range(3)]
    for i, (role, (rgb, rough, metallic)) in enumerate(SURFACES.items()):
        noise = rng.normal(0, .009, (TILE, TILE))
        brushed = rng.normal(0, .013, (TILE, 1))
        manufactured = (noise + brushed + alloy * (.046 if role in PLATING else .11))
        relief = noise * .12 + brushed * .08
        shade = np.ones_like(alloy)
        if role in PLATING:
            recessed = ((xx > 154) & (xx < 232) & (yy > 35) & (yy < 220))
            seam = (((xx == 154) | (xx == 232)) & (yy >= 35) & (yy <= 220)) | (
                ((yy == 35) | (yy == 220)) & (xx >= 154) & (xx <= 232))
            relief[seam] -= .28
            shade[seam] -= .40
            shade[recessed] -= .067
            narrow_edge = ((xx == 155) & (yy > 35) & (yy < 220)) | (
                (yy == 36) & (xx > 154) & (xx < 232))
            relief[narrow_edge] += .16
            shade[narrow_edge] += .19
            for x in (27, 145, 159, 225):
                for y in (28, 227):
                    mark = (xx - x) ** 2 + (yy - y) ** 2 < 7
                    relief[mark] -= .11
                    shade[mark] -= .27
        tint = shade[..., None] * np.asarray(rgb) + manufactured[..., None] * 255
        if role == "warning":
            tint[(xx + yy) % 46 < 18] *= .52
        colour = Image.fromarray(np.uint8(np.clip(tint, 0, 255)))
        if role in {"navy_mark", "rust_mark"}:
            ink = ImageDraw.Draw(colour)
            label = "E / 01" if role == "navy_mark" else "RJ / 09"
            font = ImageFont.load_default(size=31)
            ink.text((37, 89), label, font=font, fill=(177, 174, 158))
            ink.line((39, 129, 128, 129), fill=(144, 153, 150), width=2)
            for offset in range(4):
                ink.rectangle((42 + offset * 10, 136, 47 + offset * 10, 139), fill=(157, 151, 129))
        dy, dx = np.gradient(relief)
        normals = np.stack((-dx, dy, np.ones_like(dx)), axis=-1)
        normals /= np.linalg.norm(normals, axis=-1, keepdims=True)
        normals = Image.fromarray(np.uint8((normals * .5 + .5) * 255))
        orm = Image.fromarray(np.uint8(np.clip(np.stack((shade, rough + noise, np.full_like(shade, metallic)), axis=-1) * 255, 0, 255)))
        # Prevent colour bleeding between neighbouring material roles at lower mips.
        inset = 12
        for atlas, tile in zip(channels, (colour, normals, orm), strict=True):
            tile = Image.fromarray(np.pad(np.array(tile)[inset:-inset, inset:-inset], ((inset, inset), (inset, inset), (0, 0)), mode="edge"))
            atlas.paste(tile, ((i % GRID) * TILE, (i // GRID) * TILE))
    for channel, suffix in zip(channels, ("colour", "normal", "orm"), strict=True):
        channel.save(OUTPUT / f"naval_{suffix}.webp", lossless=True, method=6)


class Geometry:
    """One opaque draw and one potential destruction fragment."""

    def __init__(self):
        self.triangles = []

    def face(self, points, role, uvs=None):
        points = np.asarray(points, dtype=float)
        normal = np.cross(points[1] - points[0], points[2] - points[0])
        length = np.linalg.norm(normal)
        if length < 1e-8:
            return
        normal /= length
        if uvs is None:
            a, b = [axis for axis in (0, 2, 1) if axis != np.argmax(abs(normal))]
            planar = points[:, [a, b]]
            uvs = (planar - planar.min(axis=0)) / np.maximum(np.ptp(planar, axis=0), 1e-6)
        tile = tuple(SURFACES).index(role)
        for i in range(1, len(points) - 1):
            self.triangles.append([
                (points[index], normal, ((tile % GRID + .08 + uvs[index][0] * .84) / GRID,
                                         1 - (tile // GRID + .08 + (1 - uvs[index][1]) * .84) / GRID))
                for index in (0, i, i + 1)
            ])

    def loft(self, stations, role, bevel, faces=None, close=True):
        """Chamfered octagonal frames along +X. Tuples are x, y, z, half-height, half-width."""
        rings = []
        for x, y, z, height, width in stations:
            h, w = height * (1 - bevel), width * (1 - bevel)
            rings.append([(x, y + dy, z + dz) for dy, dz in (
                (-h, -width), (-height, -w), (-height, w), (-h, width),
                (h, width), (height, w), (height, -w), (h, -width))])
        for i, (rear, front) in enumerate(zip(rings, rings[1:])):
            for j in range(len(rear)):
                k = (j + 1) % len(rear)
                self.face([rear[k], rear[j], front[j], front[k]], (faces or {}).get((i, j), role))
        if close:
            self.face(rings[0], role)
            self.face(rings[-1][::-1], role)

    def housing(self, centre, span, role, bevel=.24, cap=.20, faces=None):
        x, y, z = centre
        length, height, width = (axis / 2 for axis in span)
        self.loft([
            (x - length, y, z, height * .74, width * .75),
            (x - length * (1 - cap), y, z, height, width),
            (x + length * (1 - cap), y, z, height, width),
            (x + length, y, z, height * .74, width * .75),
        ], role, bevel, faces)

    def radial(self, y, z, profile, roles, sides=16, reverse=False):
        """Continuous annular profile, including real recessed nozzle or barrel walls."""
        rings = [[(x, y + radius * math.sin(i * math.tau / sides),
                   z + radius * math.cos(i * math.tau / sides)) for i in range(sides)]
                 for x, radius in profile]
        for index, (start, end) in enumerate(zip(rings, rings[1:])):
            for i in range(sides):
                j = (i + 1) % sides
                points = [start[i], start[j], end[j], end[i]]
                self.face(points[::-1] if reverse else points, roles[index])

    def disk(self, x, y, z, radius, role, reverse=False, sides=16):
        points = [(x, y + radius * math.sin(i * math.tau / sides),
                   z + radius * math.cos(i * math.tau / sides)) for i in range(sides)]
        # Emit a centred fan so the non-emissive bevel and the core have distinct faces.
        for i in range(sides):
            tri = [(x, y, z), points[i], points[(i + 1) % sides]]
            self.face(tri if reverse else tri[::-1], role)

    def asset(self, polygons, centre, span, role, axes=(0, 1, 2), signs=(1, 1, 1)):
        vertices = np.vstack(polygons)[:, axes] * signs
        lo, hi = vertices.min(axis=0), vertices.max(axis=0)
        size = np.maximum(hi - lo, 1e-6)
        reverse = np.linalg.det(np.eye(3)[:, axes] * signs) < 0
        for face in polygons:
            points = ((np.asarray(face)[:, axes] * signs - (lo + hi) / 2) / size) * span + centre
            self.face(points[::-1] if reverse else points, role)

    def save(self, path):
        indices = [{}, {}, {}]
        lines = ["# Authored with tools/author_spacecraft.py"]
        faces = []
        for triangle in self.triangles:
            corners = []
            for point, normal, uv in triangle:
                attributes = []
                for table, command, value in zip(indices, ("v", "vt", "vn"), (point, uv, normal), strict=True):
                    key = " ".join(f"{float(component):.6f}" for component in value)
                    if key not in table:
                        table[key] = len(table) + 1
                        lines.append(f"{command} {key}")
                    attributes.append(str(table[key]))
                corners.append("/".join(attributes))
            faces.append("f " + " ".join(corners))
        path.write_text("\n".join(lines + faces) + "\n", encoding="ascii", newline="\n")
        print(f"{path.relative_to(ROOT)}: {len(faces)} tris")


def obj_faces(text):
    vertices, faces = [], []
    for line in text.splitlines():
        fields = line.split()
        if fields and fields[0] == "v":
            vertices.append([float(value) for value in fields[1:4]])
        if fields and fields[0] == "f":
            faces.append([vertices[int(index.split("/")[0]) - 1] for index in fields[1:]])
    return faces


def glb_faces(path):
    data = path.read_bytes()
    size = struct.unpack_from("<I", data, 12)[0]
    metadata = json.loads(data[20:20 + size])
    binary = memoryview(data)[28 + size:]
    shape = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}

    def accessor(index):
        entry = metadata["accessors"][index]
        view = metadata["bufferViews"][entry["bufferView"]]
        return np.frombuffer(binary, dtype=shape[entry["componentType"]],
                             offset=view.get("byteOffset", 0) + entry.get("byteOffset", 0),
                             count=entry["count"] * (3 if entry["type"] == "VEC3" else 1))

    primitive = metadata["meshes"][0]["primitives"][0]
    positions = accessor(primitive["attributes"]["POSITION"]).reshape(-1, 3)
    return positions[accessor(primitive["indices"]).reshape(-1, 3)]


def endeavour_a():
    parts = ROOT / "third_party/kenney_station_details"
    panel = glb_faces(parts / "structure-panel.glb")
    pipe = glb_faces(parts / "pipe-bend.glb")
    fittings = Geometry()
    for side in (-1, 1):
        fittings.asset(panel, (-.72, .18, side * .54), (.26, .07, .19), "alloy")
        fittings.asset(pipe, (-.94, .08, side * .52), (.21, .10, .09), "alloy", signs=(1, 1, side))
    return {"fittings": fittings}


def drive(shell, core, y, z, mouth, radius, armour, throat="ceramic"):
    profile = [(mouth + .30, radius * 1.03), (mouth + .22, radius * 1.28),
               (mouth + .05, radius * 1.34), (mouth, radius * 1.22),
               (mouth, radius * .84), (mouth + .08, radius * .69),
               (mouth + .145, radius * .60)]
    shell.radial(y, z, profile, [armour, "black", "alloy", throat, "alloy", "gasket"])
    core.radial(y, z, [(mouth + .145, radius * .61), (mouth + .151, radius * .54)], ["pale"])
    core.disk(mouth + .152, y, z, radius * .54, "pale", reverse=True)


def muzzle(geometry, x, y, z, radius):
    geometry.radial(y, z, [(x - .19, radius * 1.36), (x - .06, radius * 1.42),
                           (x, radius), (x, radius * .66), (x - .05, radius * .57)],
                    ["black", "alloy", "alloy", "ceramic"], sides=12, reverse=True)
    geometry.disk(x - .05, y, z, radius * .57, "gasket", sides=12)


def intake(geometry, centre, length, width, role, ribs=7):
    x, y, z = centre
    geometry.housing((x, y, z), (length + .027, .035, width + .035), role)
    geometry.housing((x, y + .014, z), (length, .016, width), "gasket")
    for i in range(ribs):
        offset = length * ((i + .5) / ribs - .5)
        geometry.housing((x + offset, y + .027, z), (.012, .023, width * .83), "alloy")


def endeavour_b(parts):
    hull, armour, machinery, port_core, starboard_core = (Geometry() for _ in range(5))
    hull.loft([
        (-1.43, -.021, 0, .12, .23), (-1.29, -.022, 0, .215, .34),
        (-.89, -.025, 0, .238, .418), (-.38, -.025, 0, .207, .377),
        (.23, -.024, 0, .14, .265), (.94, -.039, 0, .123, .213),
        (1.35, -.044, 0, .101, .19), (1.47, -.061, 0, .071, .127),
    ], "navy", .34, {(1, 1): "black", (2, 3): "black", (2, 7): "black",
                     (4, 3): "alloy", (4, 7): "alloy", (5, 1): "ceramic"})
    # Long split prow, braided dark keel and raised command blister.
    armour.loft([
        (-1.18, -.247, 0, .063, .183), (-.86, -.252, 0, .086, .24),
        (.18, -.168, 0, .073, .223), (1.02, -.145, 0, .047, .165),
        (1.37, -.127, 0, .024, .128)
    ], "ceramic", .42, {(1, 0): "alloy", (2, 2): "navy_light"})
    armour.loft([
        (-.99, .187, 0, .04, .173), (-.88, .22, 0, .077, .212),
        (-.58, .253, 0, .098, .208), (-.31, .224, 0, .064, .14), (-.22, .176, 0, .035, .084),
    ], "navy_light", .41, {(2, 5): "pale", (2, 4): "glass", (2, 6): "glass", (3, 5): "glass"})
    armour.housing((-.64, .341, 0), (.337, .078, .233), "navy", .40, faces={(1, 5): "navy_mark"})
    armour.housing((-.23, .171, 0), (.39, .061, .148), "black", .40)
    armour.loft([
        (-1.432, -.028, 0, .136, .216), (-1.365, -.038, 0, .160, .243),
        (-1.252, -.034, 0, .164, .274), (-1.122, -.013, 0, .153, .313),
    ], "black", .34, {(0, 5): "alloy", (1, 3): "alloy", (1, 7): "alloy"})
    intake(machinery, (-1.274, .118, 0), .254, .253, "navy", 7)
    for z in (-.097, .097):
        armour.radial(-.052, z, [(-1.39, .061), (-1.432, .063), (-1.44, .047),
                                  (-1.44, .030), (-1.409, .025)], ["black", "alloy", "ceramic", "gasket"], sides=12)
        armour.disk(-1.409, -.052, z, .025, "gasket", reverse=True, sides=12)
    for side in (-1, 1):
        z = side
        armour.loft([
            (-1.285, -.097, z * .492, .115, .165), (-1.06, -.082, z * .481, .155, .232),
            (-.784, -.067, z * .466, .167, .275), (-.51, -.045, z * .442, .137, .261),
            (-.22, -.016, z * .360, .087, .162), (.14, .008, z * .280, .052, .083),
        ], "navy_light", .38, {(1, 5): "navy", (1, 6): "alloy", (1, 4): "alloy",
                               (2, 5): "pale", (3, 5): "navy", (4, 5): "ceramic"})
        armour.loft([
            (-.32, .105, z * .215, .065, .104), (.14, .111, z * .222, .079, .112),
            (.51, .109, z * .191, .059, .091), (1.02, .087, z * .178, .052, .091),
            (1.39, .055, z * .145, .044, .079), (1.46, .034, z * .127, .031, .056),
        ], "navy", .42, {(1, 5): "navy_mark", (2, 5): "pale", (3, 5): "navy_light",
                         (2, 3): "black", (2, 7): "black"})
        # A continuous black recess sits between the upper gunwale and the keel.
        armour.loft([
            (-.81, -.137, z * .388, .075, .035), (-.55, -.128, z * .359, .093, .045),
            (.005, -.112, z * .298, .072, .042), (.37, -.113, z * .255, .064, .041),
            (.86, -.102, z * .227, .065, .038), (1.29, -.107, z * .190, .046, .031),
        ], "gasket", .33, {(2, 0): "alloy", (3, 0): "alloy", (4, 0): "alloy"})
        for x, y, lateral, length in [
                (-.544, -.130, .381, .195), (-.109, -.110, .329, .394),
                (.384, -.103, .278, .307), (.803, -.097, .252, .315),
                (1.148, -.105, .229, .184)]:
            armour.housing((x, y, z * lateral), (length, .104, .064), "navy_light", .36,
                           faces={(1, 5): "alloy", (1, 0): "black"})
        armour.housing((-.992, .055, z * .57), (.522, .125, .28), "navy", .34,
                       faces={(1, 5): "pale", (1, 4): "alloy", (1, 6): "alloy"})
        armour.housing((-.873, -.242, z * .541), (.63, .112, .241), "ceramic", .31,
                       faces={(1, 0): "alloy"})
        # Broad shoulders have hardware below the overhanging rail.
        machinery.asset(parts["vent"], (-.66, .117, z * .506), (.35, .065, .17), "black")
        machinery.asset(parts["rib"], (-.956, -.004, z * .686), (.36, .116, .072), "alloy")
        machinery.asset(parts["throat"], (-1.10, -.128, z * .586), (.21, .211, .21), "ceramic")
        intake(machinery, (-.34, .081, z * .389), .23, .092, "navy", 6)
        core = port_core if side < 0 else starboard_core
        drive(armour, core, -.128, z * .577, -1.392, .115, "navy")
        muzzle(armour, 1.455, -.022, z * .161, .043)
        for i in range(3):
            machinery.housing((-.18 + i * .05, .221, z * .168), (.024, .025, .049),
                               "glass", .35)
        machinery.housing((.495, .133, z * .23), (.21, .033, .115), "ceramic", .34)
        for x, y, lateral in ((-.81, .137, .64), (-.70, .149, .62), (-.58, .133, .60)):
            machinery.housing((x, y, z * lateral), (.061, .036, .107), "navy_light", .41)
    return {"hull": hull, "armour": armour, "mechanical": machinery,
            "port_core": port_core, "starboard_core": starboard_core}


def rustjack(parts):
    hull, armour, machinery, main_core, auxiliary = (Geometry() for _ in range(5))
    hull.loft([
        (-1.53, -.012, .075, .197, .265), (-1.35, -.014, .08, .257, .386),
        (-.94, .012, .077, .302, .475), (-.41, -.002, .047, .293, .455),
        (.24, -.038, .074, .254, .366), (.81, -.018, .133, .298, .448),
        (1.24, .005, .092, .314, .436), (1.47, -.033, .097, .226, .342),
    ], "oxide", .28, {(1, 0): "scrap", (2, 3): "black", (2, 7): "black",
                      (3, 5): "rust_mark", (4, 3): "alloy", (4, 7): "ceramic",
                      (6, 5): "ochre", (6, 1): "black"})
    # Port salvaged pod rides high. Starboard carries a thin exposed outrigger.
    armour.loft([
        (-1.61, .095, .85, .153, .19), (-1.36, .116, .845, .199, .232),
        (-.84, .139, .785, .221, .253), (-.41, .166, .752, .255, .243),
        (.07, .139, .716, .172, .223), (.35, .02, .601, .103, .144),
    ], "scrap", .32, {(0, 3): "black", (1, 5): "oxide", (2, 5): "ochre", (3, 5): "rust_mark",
                       (3, 4): "warning", (3, 6): "alloy"})
    armour.loft([
        (-1.27, -.12, -.77, .086, .17), (-.91, -.13, -.86, .115, .234),
        (.02, -.086, -.839, .112, .246), (.77, -.067, -.726, .103, .197),
        (1.21, -.018, -.527, .091, .124),
    ], "oxide", .29, {(1, 5): "scrap", (2, 5): "warning", (2, 6): "alloy"})
    for x, y, z, width in [(-.98, -.13, -.48, .53), (.65, -.095, -.41, .44), (-.69, .128, .48, .55)]:
        armour.housing((x, y, z), (.19, .16, width), "black", .31, faces={(1, 5): "alloy"})
    armour.loft([
        (-.69, .253, -.012, .10, .183), (-.52, .31, .024, .142, .198),
        (-.19, .297, .028, .131, .166), (.062, .259, .014, .091, .145),
        (.29, .226, .044, .069, .112),
    ], "oxide", .37, {(1, 5): "ochre", (2, 5): "glass", (2, 4): "glass", (2, 6): "glass"})
    for x, z in ((.93, -.231), (1.03, .379)):
        armour.housing((x, .205, z), (.89, .229, .313), "oxide", .37, faces={(1, 5): "rust_mark"})
        muzzle(armour, x + .466, .095, z, .068)
    muzzle(armour, 1.20, -.035, -.595, .054)
    drive(armour, main_core, -.048, .073, -1.653, .191, "oxide")
    drive(armour, auxiliary, .117, .866, -1.624, .125, "scrap")
    for i in range(8):
        x = -.96 + i * .109
        armour.radial(.118, -.247, [(x, .164), (x + .023, .204), (x + .052, .204),
                                    (x + .071, .164)], ["black", "copper", "black"], sides=12, reverse=True)
    machinery.asset(parts["rib"], (-.58, .271, -.236), (.78, .075, .18), "copper")
    machinery.asset(parts["vent"], (-.57, .342, .80), (.45, .087, .27), "black")
    machinery.asset(parts["cannon"], (.64, -.037, -.692), (.53, .14, .23), "scrap", axes=(2, 1, 0))
    intake(machinery, (.38, .197, .35), .41, .158, "scrap", 7)
    intake(machinery, (-.56, -.037, -.834), .59, .22, "black", 9)
    for x, z in ((.39, .105), (-.31, .697)):
        machinery.housing((x, .270, z), (.159, .05, .131), "gasket")
    return {"hull": hull, "armour": armour, "mechanical": machinery, "port_core": main_core,
            "starboard_core": auxiliary}


def reclaimer(parts):
    hull, armour, machinery, main_core, auxiliary = (Geometry() for _ in range(5))
    # Industrial spine, elevated bridge and a wide cargo cradle below centreline.
    hull.loft([
        (-1.13, -.065, -.061, .197, .237), (-.98, -.045, -.06, .232, .297),
        (-.75, -.026, -.058, .287, .347), (.159, -.028, -.055, .301, .347),
        (.64, -.078, -.026, .254, .311), (.94, -.109, -.02, .21, .235),
        (1.08, -.107, -.028, .142, .154),
    ], "ochre", .31, {(1, 4): "black", (1, 6): "black", (2, 5): "scrap",
                      (2, 3): "ceramic", (2, 7): "ceramic", (3, 5): "pale"})
    armour.loft([
        (-.73, .228, -.125, .087, .212), (-.57, .321, -.139, .152, .209),
        (-.36, .405, -.167, .149, .191), (-.08, .38, -.144, .173, .186),
        (.20, .274, -.084, .087, .128), (.32, .21, -.066, .052, .083),
    ], "pale", .37, {(2, 5): "scrap", (2, 4): "glass", (2, 6): "glass", (3, 5): "glass"})
    armour.housing((-.35, .498, -.23), (.293, .145, .087), "alloy")
    armour.housing((-.40, -.322, .014), (1.205, .153, .473), "scrap", .30)
    # Forked salvage tines, mounted below the cockpit sill rather than mirrored engines.
    for side in (-1, 1):
        inner = side * .353
        outer = side * (.64 if side > 0 else .548)
        armour.loft([
            (-.81, -.159, inner, .074, .141), (-.49, -.21, outer, .089, .106),
            (.30, -.252, outer, .094, .087), (.88, -.21, outer * .91, .08, .074),
            (1.095, -.12, outer * .64, .061, .051), (1.18, -.071, outer * .47, .061, .049),
        ], "scrap", .32, {(1, 5): "ochre", (2, 5): "ceramic", (3, 5): "warning", (4, 5): "alloy"})
        armour.housing((-.526, -.05, inner), (.17, .18, .45), "black")
        for i in range(3):
            x = -.187 + i * .241
            armour.housing((x, -.257, inner), (.107, .135, .539), "black", .39)
    armour.loft([
        (-1.12, .027, .29, .102, .16), (-.91, .071, .465, .162, .204),
        (-.62, .106, .476, .189, .229), (-.20, .094, .474, .143, .208),
        (.10, .02, .434, .109, .157), (.23, -.038, .381, .081, .101),
    ], "ochre", .31, {(1, 5): "warning", (2, 5): "scrap", (3, 3): "alloy"})
    drive(armour, main_core, -.062, -.093, -1.219, .173, "scrap")
    drive(armour, auxiliary, .048, .462, -1.142, .111, "ochre")
    muzzle(armour, 1.087, -.043, -.129, .052)
    muzzle(armour, 1.114, -.172, .169, .045)
    machinery.asset(parts["rib"], (-.621, .298, .499), (.58, .11, .234), "alloy")
    machinery.asset(parts["vent"], (.416, .146, -.169), (.35, .065, .24), "black")
    machinery.asset(parts["throat"], (-.883, -.062, -.112), (.25, .261, .27), "ceramic")
    intake(machinery, (-.16, -.12, .555), .49, .141, "ochre")
    intake(machinery, (-.758, .195, -.199), .34, .114, "ceramic")
    return {"hull": hull, "armour": armour, "mechanical": machinery, "port_core": main_core,
            "starboard_core": auxiliary}


def marauder(parts):
    hull, armour, machinery, port_core, starboard_core = (Geometry() for _ in range(5))
    hull.loft([
        (-1.24, -.040, 0, .13, .333), (-1.12, -.038, 0, .203, .422),
        (-.53, -.007, 0, .212, .439), (.19, -.029, 0, .161, .28),
        (.77, -.052, 0, .118, .175), (.99, -.062, 0, .087, .108),
    ], "oxide", .37, {(1, 5): "rust_mark", (2, 5): "black", (3, 5): "scrap", (4, 5): "glass"})
    armour.loft([
        (-.60, .166, 0, .066, .163), (-.34, .204, .028, .105, .174),
        (-.09, .189, .05, .092, .119), (.23, .095, .03, .057, .093),
    ], "scrap", .32, {(1, 5): "ochre", (1, 4): "glass", (2, 5): "glass"})
    for sign, core in ((-1, port_core), (1, starboard_core)):
        armour.loft([
            (-1.14, -.096, sign * .504, .087, .126), (-.69, -.104, sign * .55, .152, .158),
            (-.13, -.087, sign * .562, .114, .176), (.32, -.072, sign * .488, .133, .143),
            (.82, -.085, sign * .305, .106, .103), (1.19, -.063, sign * .248, .072, .077),
        ], "oxide" if sign < 0 else "scrap", .40, {(1, 5): "warning", (2, 5): "scrap",
                                                 (2, 6): "alloy", (3, 5): "black", (4, 5): "copper"})
        armour.housing((-.35, -.105, sign * .344), (.21, .182, .346), "black", .34)
        muzzle(armour, 1.21, -.071, sign * .244, .053)
        drive(armour, core, -.088, sign * .475, -1.244, .106, "oxide")
        machinery.asset(parts["vent"], (-.665, .086, sign * .485), (.31, .07, .19), "scrap")
        intake(machinery, (.07, .025, sign * .529), .29, .145, "black", 6)
    return {"hull": hull, "armour": armour, "mechanical": machinery, "port_core": port_core,
            "starboard_core": starboard_core}


def sentinel(parts):
    hull, armour, machinery, port_core, starboard_core = (Geometry() for _ in range(5))
    hull.loft([
        (-1.21, -.036, 0, .193, .315), (-1.03, -.049, 0, .245, .433),
        (-.51, -.07, 0, .236, .443), (.07, -.043, 0, .277, .469),
        (.61, -.001, 0, .284, .425), (1.08, .027, 0, .228, .334), (1.22, .051, 0, .14, .25),
    ], "navy", .38, {(1, 5): "black", (2, 3): "black", (2, 7): "black",
                     (3, 5): "pale", (4, 5): "navy_light", (5, 5): "alloy"})
    armour.loft([
        (-.79, .139, 0, .08, .243), (-.49, .212, 0, .088, .316),
        (.01, .28, 0, .144, .242), (.46, .271, 0, .13, .171), (.56, .223, 0, .07, .142),
    ], "navy_light", .42, {(2, 5): "navy", (2, 4): "alloy", (2, 6): "alloy", (3, 5): "glass"})
    armour.housing((.658, -.206, 0), (1.02, .226, .42), "ceramic", .33, faces={(1, 0): "alloy"})
    for sign, core in ((-1, port_core), (1, starboard_core)):
        armour.loft([
            (-1.154, -.095, sign * .412, .121, .137), (-.92, -.070, sign * .459, .171, .18),
            (-.42, -.005, sign * .493, .216, .197), (.17, .044, sign * .481, .236, .209),
            (.83, .029, sign * .456, .217, .184), (1.15, .026, sign * .391, .156, .157),
        ], "navy_light", .32, {(1, 5): "ceramic", (2, 5): "navy", (3, 5): "pale",
                                (3, 4): "alloy", (3, 6): "alloy", (4, 5): "navy"})
        armour.housing((.54, .23, sign * .426), (.69, .14, .241), "pale", .40,
                       faces={(1, 5): "navy", (1, 4): "alloy", (1, 6): "alloy"})
        armour.housing((.39, -.023, sign * .609), (.87, .194, .173), "ceramic", .32)
        drive(armour, core, -.095, sign * .418, -1.268, .113, "navy")
        muzzle(armour, 1.208, .08, sign * .398, .059)
        machinery.asset(parts["rib"], (-.558, .192, sign * .469), (.52, .064, .22), "alloy")
        intake(machinery, (-.01, .271, sign * .557), .35, .168, "ceramic")
    return {"hull": hull, "armour": armour, "mechanical": machinery, "port_core": port_core,
            "starboard_core": starboard_core}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path, help="Fertile Soil spaceship_blocks_collection.zip")
    pilots = {"endeavour": endeavour_b, "rustjack": rustjack, "reclaimer": reclaimer,
              "marauder": marauder, "sentinel": sentinel}
    parser.add_argument("--model", default="endeavour", choices=[*pilots, "endeavour_a"])
    args = parser.parse_args()
    assert args.archive.is_file(), args.archive
    with zipfile.ZipFile(args.archive) as source:
        parts = {key: obj_faces(source.read(filename).decode()) for key, filename in FITTINGS.items()}
    print("Fertile Soil archive SHA256:", hashlib.sha256(args.archive.read_bytes()).hexdigest())
    OUTPUT.mkdir(parents=True, exist_ok=True)
    if args.model == "endeavour_a":
        batches = endeavour_a()
    else:
        batches = pilots[args.model](parts)
    for name, geometry in batches.items():
        geometry.save(OUTPUT / f"{args.model}_{name}.obj")
    bake_atlas()


if __name__ == "__main__":
    main()
