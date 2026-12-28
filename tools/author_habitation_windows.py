"""Bake tiny deck-window quads against the six authored hull assemblies.

Run from repository root with Python + NumPy. No runtime geometry generation.
Coordinates are in the source meshes' common Body space (+X is forward).
Only visible, continuous side-facing hull/armour regions accept windows; other
assemblies occlude the probes but never acquire passenger windows.
"""
from pathlib import Path
import random

import numpy as np

OUT = Path("assets/spacecraft/habitation_windows")
# Rows are (relative height, x interval), tailored to the silhouettes.
DECKS = {
    "endeavour": [(0.50, .54, .91), (.56, .53, .88), (.64, .07, .37),
                  (.72, .20, .42), (.78, .23, .40), (.39, .44, .85)],
    "thunderbolt": [(.26,.26,.88),(.34,.32,.88),(.60,.17,.38),(.67,.18,.38),
                    (.74,.20,.37),(.56,.48,.90),(.63,.48,.82)],
    "titania": [(.27,.47,.79),(.34,.44,.81),(.41,.44,.83),(.48,.43,.85),
                (.55,.46,.88),(.68,.27,.39),(.75,.28,.43),(.82,.31,.43)],
    "ganymede": [(.45,.44,.83),(.53,.44,.92),(.60,.44,.79),
                 (.68,.42,.55),(.78,.02,.15),(.70,.02,.13)],
    "callisto": [(.35,.22,.46),(.41,.23,.49),(.46,.22,.78),(.51,.23,.70),
                 (.57,.22,.40),(.62,.24,.39)],
    "orion": [(.40,.16,.51),(.46,.16,.44),(.54,.06,.36),
              (.63,.04,.30),(.71,.02,.25),(.78,.08,.23)],
}

def read_obj(path):
    vertices, triangles = [], []
    for line in path.read_text().splitlines():
        fields = line.split()
        if not fields:
            continue
        if fields[0] == "v":
            vertices.append(tuple(map(float, fields[1:4])))
        elif fields[0] == "f":
            ids = [int(x.split("/")[0]) - 1 for x in fields[1:]]
            triangles.extend((ids[0], ids[i], ids[i+1]) for i in range(1, len(ids)-1))
    return np.array(vertices)[np.array(triangles)]

def assembly(name):
    files = (Path("assets/spacecraft/stage11").glob("endeavour*.obj") if name == "endeavour"
             else Path("third_party/quaternius_player_fleet", name).glob("*.obj"))
    geometry, groups = [], []
    for path in sorted(files):
        triangles = read_obj(path)
        geometry.append(triangles)
        groups.extend([path.stem] * len(triangles))
    return np.concatenate(geometry), np.array(groups)

def projector(triangles, side):
    a = triangles[:,0]
    b, c = triangles[:,1]-a, triangles[:,2]-a
    det = b[:,0]*c[:,1] - b[:,1]*c[:,0]
    valid = np.abs(det) > 1e-10
    inverse = np.divide(1, det, out=np.zeros_like(det), where=valid)
    normal = np.cross(b,c)
    length = np.linalg.norm(normal, axis=1)
    normal = np.divide(normal, length[:,None], out=np.zeros_like(normal), where=length[:,None]>1e-10)
    def sample(x, y):
        dx, dy = x-a[:,0], y-a[:,1]
        u = (dx*c[:,1] - dy*c[:,0]) * inverse
        v = (dy*b[:,0] - dx*b[:,1]) * inverse
        mask = valid & (u >= -1e-7) & (v >= -1e-7) & (u+v <= 1.0000001)
        if not mask.any():
            return None
        z = a[:,2] + u*b[:,2] + v*c[:,2]
        i = np.argmax(np.where(mask, z*side, -np.inf))
        n = normal[i] * np.sign(normal[i,2]) * side
        return np.array([x,y,z[i]]), n, i
    return sample

def bake(name, rows):
    triangles, parts = assembly(name)
    low = triangles.min(axis=(0,1))
    span = triangles.max(axis=(0,1)) - low
    # Overall physical length sets the window scale, never the number of polygons.
    length = span[0]
    rng = random.Random(12037 + sum(map(ord,name)))
    allowed = {"hull", "endeavour_hull", "endeavour_armour"}
    faces, uvs, vertices = [], [], []
    for side in (-1,1):
        ray = projector(triangles, side)
        for row, (height, start, stop) in enumerate(rows):
            x = start + (row % 2)*.007
            while x <= stop:
                cx, cy = low[:2] + span[:2]*[x,height]
                x += .021 if name != "titania" else .019
                # Stable gaps in inhabited blocks, not noise or flickering dots.
                if rng.random() < .18:
                    continue
                hw = length * rng.uniform(.0035,.0048)
                hh = length * rng.uniform(.0021,.0027)
                offsets = [(-hw,-hh),(hw,-hh),(hw,hh),(-hw,hh)]
                center = ray(cx,cy)
                samples = [ray(cx+dx,cy+dy) for dx,dy in offsets]
                samples += [ray(cx,cy+dy) for dy in (-hh,hh)]
                samples += [ray(cx+dx,cy) for dx in (-hw,hw)]
                if center is None or any(s is None for s in samples):
                    continue
                p,n,i = center
                if parts[i] not in allowed or abs(n[2]) < .42 or n[1] < -.60:
                    continue
                # Keep every corner and edge midpoint on the same visible surface.
                if any(parts[s[2]] != parts[i] or s[1]@n < .92 or
                       abs(s[0][2]-p[2]) > length*.015 or
                       abs((s[0]-p)@n) > length*.0007 for s in samples):
                    continue
                base = len(vertices)+1
                offset = np.array([0,0,side*length*.00065])
                for s in samples[:4]:
                    vertices.append(s[0]+offset)
                # Constant palette/brightness per window, with a tiny nondegenerate UV quad.
                hue = rng.uniform(.12,.32) if rng.random() < .36 else rng.uniform(.67,.91)
                shade = rng.uniform(.30,.72)
                if rng.random() < .12:
                    shade = rng.uniform(.04,.12)
                for dx,dy in [(-1,-1),(1,-1),(1,1),(-1,1)]:
                    uvs.append((hue+.001*dx,1-shade+.001*dy))
                # OBJ CCW outside, imported by Godot into its clockwise convention.
                order = (0,1,2,3) if side > 0 else (3,2,1,0)
                faces.append(tuple(base+j for j in order))
    if not 20 <= len(faces) <= 350:
        raise ValueError(f"{name}: unexpected window count {len(faces)}")
    lines = ["# Generated by tools/author_habitation_windows.py.",
             "# Original decorative geometry, aligned to repository ship assets.",
             "o HabitationWindows"]
    lines += ["v %.7f %.7f %.7f" % tuple(v) for v in vertices]
    lines += ["vt %.6f %.6f" % p for p in uvs]
    lines += ["f "+" ".join(f"{i}/{i}" for i in f) for f in faces]
    OUT.mkdir(parents=True,exist_ok=True)
    (OUT/f"{name}.obj").write_text("\n".join(lines)+"\n")
    print(f"{name}: {len(faces)} windows, one mesh")

if __name__ == "__main__":
    for ship, decks in DECKS.items():
        bake(ship,decks)
