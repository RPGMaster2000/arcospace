"""Generate lightweight top-down engineering blueprints from the existing hull OBJ assets.

No runtime viewport/model or shader is required. The Quaternius fleet assets
are CC0; Endeavour uses the repository's authored stage11 components.
"""
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets/ui/skill_blueprints"
SIZE = (768, 384)


def mesh(path):
    vertices, faces = [], []
    for line in path.read_text().splitlines():
        terms = line.split()
        if not terms:
            continue
        if terms[0] == "v":
            x, _, z = map(float, terms[1:4])
            vertices.append((x, z))
        elif terms[0] == "f":
            faces.append([int(item.split("/")[0]) - 1 for item in terms[1:]])
    return vertices, faces


def blueprint(files, name):
    parts = [mesh(f) for f in files]
    pts = [p for vertices, _ in parts for p in vertices]
    x0, x1 = min(p[0] for p in pts), max(p[0] for p in pts)
    y0, y1 = min(p[1] for p in pts), max(p[1] for p in pts)
    scale = min((SIZE[0] - 48) / (x1 - x0), (SIZE[1] - 48) / (y1 - y0))
    def screen(p):
        return ((p[0]-(x0+x1)/2)*scale+SIZE[0]/2,
                (p[1]-(y0+y1)/2)*scale+SIZE[1]/2)
    total = Image.new("L", SIZE)
    outlines = Image.new("L", SIZE)
    for vertices, faces in parts:
        mask = Image.new("L", SIZE)
        draw = ImageDraw.Draw(mask)
        for f in faces:
            draw.polygon([screen(vertices[i]) for i in f], fill=255)
        total = ImageChops.lighter(total, mask)
        edge = ImageChops.subtract(mask.filter(ImageFilter.MaxFilter(3)), mask.filter(ImageFilter.MinFilter(3)))
        outlines = ImageChops.lighter(outlines, edge.point(lambda n: int(n*.45)))
    rim = ImageChops.subtract(total.filter(ImageFilter.MaxFilter(5)), total.filter(ImageFilter.MinFilter(5)))
    alpha = ImageChops.lighter(total.point(lambda n: int(n*.12)), outlines)
    alpha = ImageChops.lighter(alpha, rim.point(lambda n: int(n*.90)))
    image = Image.new("RGBA", SIZE, "white")
    image.putalpha(alpha)
    image.save(OUT / f"{name}.png", optimize=True)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name in ("endeavour", "thunderbolt", "titania", "ganymede", "callisto", "orion"):
        files = sorted((ROOT / "assets/spacecraft/stage11").glob("endeavour_*.obj")) if name == "endeavour" else sorted((ROOT / "third_party/quaternius_player_fleet" / name).glob("*.obj"))
        blueprint(files, name)


if __name__ == "__main__":
    main()
