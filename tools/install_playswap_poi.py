"""Build the owner's licensed PoI visual overrides using Blender 4.3+.

blender --background --python tools/install_playswap_poi.py -- /path/to/extracted/space-pack
No network, no source files copied into tracked paths, no gameplay edits.
"""
import argparse
import json
import math
import shutil
import sys
import tempfile
from pathlib import Path

import bpy
from mathutils import Vector

PROJECT = Path(__file__).resolve().parents[1]
# Each tuple: imported model, longest dimension, offset in Blender coordinates,
# yaw about vertical. Map and dossier use the same silhouette and layout.
SITES = {
    "trading_outpost": [("station/station-trade", 1.0, (0, 0, 0), 0)],
    "research_station": [("station/lab", 1.1, (0, 0, 0), 0),
                         ("station/solar-wing", .85, (.48, 0, 0), 90),
                         ("station/antenna", .42, (0, 0, .35), 0)],
    "fuel_depot": [("station/fuel-tanks", 1.2, (0, 0, 0), 0),
                   ("station/reactor", .52, (-.52, 0, 0), 0)],
    "sensor_relay": [("gear/satellite-relay", 1.1, (0, 0, 0), 15),
                     ("gear/satellite-spy", .33, (.52, .45, .05), -30)],
    "mining_operation": [("asteroids/asteroid-crystal-1", 1.25, (-.42, 0, -.16), 32),
                         ("gear/mining-drill", .85, (.48, .0, .20), 0),
                         ("gear/ore-container", .52, (.52, .48, -.12), 5),
                         ("gear/mining-drone", .3, (-.38, .52, .55), -30)],
    "ancient_navigation_array": [("gear/warp-gate", 1.0, (0, 0, 0), 0)],
    "quarantined_colony": [("station/habitat", 1.05, (0, 0, 0), 0),
                          ("station/greenhouse", .72, (.7, 0, -.02), 0)],
    "raider_cache": [("station/cargo-bay", 1.0, (0, 0, 0), 0),
                     ("station/command-tower", .62, (-.52, .2, .18), 90)],
    "distress_signal": [("gear/escape-pod", .95, (0, 0, 0), 30),
                        ("wrecks/scrap-1", .38, (.66, .22, .02), -40)],
    "pirate_debris_field": [("wrecks/wreck-engine", .90, (0, 0, 0), 42),
                           ("wrecks/wreck-girder", .72, (.7, .45, .15), -55),
                           ("wrecks/scrap-1", .45, (-.66, -.36, .12), 12)],
    "derelict_starship": [("wrecks/wreck-bow", 1.0, (-.30, 0, 0), 10),
                          ("wrecks/wreck-stern", 1.0, (.53, .16, -.09), -7),
                          ("wrecks/wreck-girder", .5, (.10, -.25, -.18), 30)],
    # Astronomical gas giant mesh and atmosphere must never be replaced.
    # This entry is the *local* Atmospheric Harvester dossier only.
    "gas_giant": [("gear/ore-collector", 1.15, (0, 0, 0), 0),
                  ("station/fuel-tanks", .64, (.55, 0, -.1), 90),
                  ("station/antenna", .32, (-.25, 0, .44), 0)],
}

MAP_LIMIT = 3000
DETAIL_LIMIT = 18000
MAP_SIZE = 2.45
DETAIL_SIZE = 2.4
STAGE_SIZE = {"trading_outpost": 4.5, "derelict_starship": 2.6}


def bounds(objects):
    bpy.context.view_layer.update()
    corners = [o.matrix_world @ Vector(c) for o in objects for c in o.bound_box]
    if not corners:
        raise ValueError("No mesh bounds")
    low = Vector(tuple(min(c[i] for c in corners) for i in range(3)))
    high = Vector(tuple(max(c[i] for c in corners) for i in range(3)))
    return (low + high) / 2, high - low


def meshes():
    return [o for o in bpy.context.scene.objects if o.type == "MESH"]


def clear():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    # Avoid accumulating images and stale names across exports.
    for block in (bpy.data.meshes, bpy.data.materials, bpy.data.images):
        for item in list(block):
            if item.users == 0:
                block.remove(item)


def import_piece(source, item):
    relative, size, offset, yaw = item
    previous = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(source / "models" / (relative + ".glb")))
    added = set(bpy.context.scene.objects) - previous
    parts = sorted((o for o in added if o.type == "MESH"), key=lambda o: o.name)
    if not parts:
        raise ValueError(f"No mesh in {relative}")
    # Bake the vendor's hierarchy and transforms before normalizing.
    for obj in parts:
        matrix = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world = matrix
    for obj in added - set(parts):
        bpy.data.objects.remove(obj, do_unlink=True)
    center, extent = bounds(parts)
    factor = size / max(extent)
    from mathutils import Matrix
    transform = (Matrix.Translation(Vector(offset)) @
                 Matrix.Rotation(math.radians(yaw), 4, "Z") @
                 Matrix.Scale(factor, 4) @ Matrix.Translation(-center))
    for obj in parts:
        obj.matrix_world = transform @ obj.matrix_world
        obj.animation_data_clear()
    return parts


def triangles(obj):
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def simplify(parts, limit):
    count = sum(triangles(o) for o in parts)
    for _ in range(4):
        if count <= limit:
            break
        ratio = max(.01, limit * .88 / count)
        for obj in parts:
            bpy.context.view_layer.objects.active = obj
            modifier = obj.modifiers.new("Mobile silhouette", "DECIMATE")
            modifier.ratio = ratio
            bpy.ops.object.modifier_apply(modifier=modifier.name)
        count = sum(triangles(o) for o in parts)
    if count > limit or count < 10:
        raise ValueError(f"Geometry budget not met: {count} / {limit}")
    return count


def map_materials(parts):
    # Shared 512px color/emission/AO atlas; no normal or metallic/roughness maps.
    for materials in {slot.material for o in parts for slot in o.material_slots if slot.material}:
        if not materials.use_nodes:
            continue
        tree = materials.node_tree
        for node in tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                for name in ("Normal", "Metallic", "Roughness"):
                    socket = node.inputs.get(name)
                    if socket is not None:
                        for link in list(socket.links):
                            tree.links.remove(link)
                node.inputs["Metallic"].default_value = .18
                node.inputs["Roughness"].default_value = .8
            elif node.type == "TEX_IMAGE" and node.image and max(node.image.size) > 512:
                w, h = node.image.size
                factor = 512 / max(w, h)
                node.image.scale(max(1, round(w * factor)), max(1, round(h * factor)))


def build(source, destination, kind, tier, pieces):
    clear()
    parts = [obj for piece in pieces for obj in import_piece(source, piece)]
    center, extent = bounds(parts)
    size = MAP_SIZE if tier == "map" else STAGE_SIZE.get(kind, DETAIL_SIZE)
    factor = size / max(extent)
    from mathutils import Matrix
    for obj in parts:
        obj.matrix_world = Matrix.Scale(factor, 4) @ Matrix.Translation(-center) @ obj.matrix_world
    count = simplify(parts, MAP_LIMIT if tier == "map" else DETAIL_LIMIT)
    if tier == "map":
        map_materials(parts)
    # Join to reduce Godot node/draw overhead; keep original atlas materials.
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obj.name = kind
    target = destination / tier
    target.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(target / (kind + ".gltf")),
        export_format="GLTF_SEPARATE", export_texture_dir="textures",
        export_animations=False, export_cameras=False, export_lights=False,
        use_selection=True)
    # Exporter sometimes rewrites texture names, so audit its actual output.
    doc = json.loads((target / (kind + ".gltf")).read_text())
    for item in doc.get("images", []) + doc.get("buffers", []):
        if not (target / item["uri"]).is_file():
            raise ValueError(f"Missing dependency {item['uri']}")
    result = {"triangles": count, "size": size, "surfaces": len(doc["meshes"][0]["primitives"])}
    if tier == "dossier" and kind in STAGE_SIZE:
        # Ray toward the actual visible hull from the vignette camera. Keep the
        # marker near the nominal berth/rendezvous position but on the surface.
        from mathutils.bvhtree import BVHTree
        camera = Vector((3.2, -6.6, 2.4) if kind == "trading_outpost" else (1.9, -4.9, 1.6))
        desired = Vector((1.7, -.2, .1) if kind == "trading_outpost" else (.65, -.3, .1))
        tree = BVHTree.FromObject(obj, bpy.context.evaluated_depsgraph_get())
        direction = (desired - camera).normalized()
        hit, normal, _, _ = tree.ray_cast(camera, direction)
        if hit is None:
            hit, normal, _, _ = tree.find_nearest(desired)
        if hit is not None:
            point = hit + (camera - hit).normalized() * .035
            result["marker"] = [round(point.x, 4), round(point.z, 4), round(-point.y, 4)]
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--replace", action="store_true", help="Replace previously generated Playswap overrides only")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    source = args.source.resolve()
    target = PROJECT / "private/poi/playswap"
    if target.exists() and not args.replace:
        parser.error(f"{target} already exists; use --replace for this generated directory only")
    for pieces in SITES.values():
        for relative, *_ in pieces:
            if not (source / "models" / (relative + ".glb")).is_file():
                parser.error(f"Missing purchased source: {relative}.glb")
    if not (source / "LICENSE.txt").is_file():
        parser.error("Use your extracted, licensed Space Pack folder")
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="playswap-", dir=target.parent) as temp:
        destination = Path(temp)
        rows = []
        report = {}
        for kind, pieces in SITES.items():
            rows.append(f"[{kind}]")
            report[kind] = {}
            for tier in ("map", "dossier"):
                if kind == "gas_giant" and tier == "map":
                    continue
                report[kind][tier] = build(source, destination, kind, tier, pieces)
                rows.append(f'{tier}_scene="res://private/poi/playswap/{tier}/{kind}.gltf"')
            if kind in STAGE_SIZE:
                rows.append("dossier_authored_stage=true")
                if kind == "trading_outpost":
                    rows += ["dossier_camera=Vector3(3.2, 2.4, 6.6)", "dossier_target=Vector3(0, 0, 0)",
                             "dossier_fov=32.0"]
                else:
                    rows += ["dossier_camera=Vector3(1.9, 1.6, 4.9)", "dossier_target=Vector3(0, 0, 0)",
                             "dossier_fov=30.0", "dossier_roll=0.08"]
                marker = report[kind]["dossier"]["marker"]
                rows.append("dossier_marker=Vector3(%s, %s, %s)" % tuple(marker))
            rows.append("")
        (destination / "catalog.cfg").write_text("\n".join(rows), encoding="utf-8")
        (destination / "build-report.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
        # Replace only after every model was built successfully.
        if target.exists():
            shutil.rmtree(target)
        destination.rename(target)
    print(json.dumps(report, indent=2))
    print("Private overrides installed. Import the project in Godot before running or exporting.")


if __name__ == "__main__":
    main()
