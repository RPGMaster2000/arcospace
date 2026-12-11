"""Bake Stage 03 source textures. Requires Pillow and NumPy for authoring only."""

import argparse
import io
from pathlib import Path
from zipfile import ZipFile

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
SIZE = 1024


def pixels(image):
    return np.asarray(image, dtype=np.float32) / 255.0


def image(values):
    return Image.fromarray(np.rint(np.clip(values, 0, 1) * 255).astype(np.uint8))


def blur(channel, radius):
    return pixels(image(channel).filter(ImageFilter.GaussianBlur(radius)))


def ramp(low, high, value):
    return np.clip((value - low) / (high - low), 0, 1)


def normal(height, strength):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    length = np.sqrt(dx * dx + dy * dy + 1)
    return np.stack((-dx / length, dy / length, 1 / length), -1) * 0.5 + 0.5


def endeavour(target):
    atlas = Image.open(ROOT / "third_party/quaternius_endeavour/Insurgent_Blue.png").convert("RGB")
    full = pixels(atlas)
    luminance = full @ [0.2126, 0.7152, 0.0722]
    blue = ramp(0.026, 0.14, full[:, :, 2] - full[:, :, 0]) * ramp(0.10, 0.25, luminance)
    # Keep the signage and UV islands. Grade neutral paint toward alloy and lift
    # the blue livery independently of the vents and bare metal below it.
    tonal = 0.88 + 0.28 * ramp(0.18, 0.55, luminance)
    graded = full * tonal[:, :, None] * [0.98, 1.02, 1.08]
    graded += blue[:, :, None] * [-0.045, 0.014, 0.114]
    image(graded).save(target / "endeavour_colour.webp", quality=94, method=6)

    surface = pixels(atlas.resize((SIZE, SIZE), Image.Resampling.LANCZOS))
    gray = surface @ [0.2126, 0.7152, 0.0722]
    paint = ramp(0.24, 0.52, gray)
    pigment = ramp(0.025, 0.14, surface[:, :, 2] - surface[:, :, 0])
    paint = np.maximum(paint, pigment * 0.9)
    detail = blur(gray, 1.3) - blur(gray, 6)
    outline = np.clip(detail, -0.14, 0.11)
    rough = 0.43 + 0.12 * paint - 0.24 * ramp(0.015, 0.12, outline)
    metal = 0.72 - 0.51 * paint - 0.14 * pigment
    cavity = 1 - 0.31 * ramp(0.018, 0.14, -outline)
    image(np.stack((cavity, rough, metal), -1)).save(target / "endeavour_orm.webp", lossless=True)
    image(normal(outline * (0.50 + paint * 0.65), 2.8)).save(target / "endeavour_normal.webp", lossless=True)
    emitter = pigment * ramp(0.15, 0.36, gray) * 0.85
    image(emitter).convert("RGB").save(target / "endeavour_emit.webp", lossless=True)


def rustjack(target):
    rng = np.random.default_rng(4702)
    y, x = np.indices((SIZE, SIZE), dtype=np.float32)
    row = np.where(y < 310, 0, np.where(y < 682, 1, 2))
    start = np.take([0, 310, 682], row)
    depth = np.take([310, 372, 342], row)
    u = (x + np.take([35, 229, 402], row)) % 512 / 512
    v = (y - start) / depth
    column = (((x + np.take([35, 229, 402], row)) % SIZE) // 512).astype(int)
    edge_x, edge_y = np.minimum(u, 1 - u), np.minimum(v, 1 - v)
    chamfer = np.minimum.reduce([edge_x, edge_y, (edge_x + edge_y - 0.043) * 0.71])
    plate = ramp(0.004, 0.013, chamfer)
    lip = ramp(0.010, 0.016, chamfer) * (1 - ramp(0.021, 0.038, chamfer))
    grain = (rng.random((SIZE, SIZE)) - 0.5) * 0.035
    pitting = (blur(rng.random((SIZE, SIZE)), 2.3) - 0.5) * 4.1
    patina_source = image(rng.random((36, 36))).resize((SIZE, SIZE), Image.Resampling.BICUBIC)
    patina = (pixels(patina_source) - 0.5) * 0.19
    shade = np.array([[0.89, 0.70], [0.58, 0.86], [0.73, 0.93]])[row, column]
    bolts = np.zeros_like(plate)
    for bx, by in [(0.064, 0.082), (0.936, 0.082), (0.064, 0.918), (0.936, 0.918)]:
        bolts = np.maximum(bolts, 1 - ramp(0.008, 0.015, np.hypot(u - bx, (v - by) * 0.7)))

    access = ((column + row) % 2 == 0) & (u > 0.49) & (u < 0.88) & (v > 0.33) & (v < 0.69)
    inside = access & (u > 0.512) & (u < 0.858) & (v > 0.36) & (v < 0.66)
    vents = inside & ((u * 28) % 1 < 0.28)
    strap = (column == 1) & (row != 1) & (v > 0.20) & (v < 0.28) & (u < 0.40) & (u > 0.10)
    strap &= ((u - v * 0.28) * 19) % 1 < 0.57
    paint = 0.23 + plate * (shade - 0.23) + lip * 0.14 + patina + pitting * 0.23 + grain
    paint = np.where(access, 0.35, paint)
    paint = np.where(inside, 0.67 + pitting * 0.34, paint)
    paint = np.where(vents, 0.19, paint)
    paint = np.where(strap, paint * 0.37, paint)
    paint = np.where(bolts > 0.2, 0.40 + bolts * 0.22, paint)
    image(np.stack((paint, paint * 0.94, paint * 0.89), -1)).save(target / "rustjack_colour.webp", quality=92)

    height = plate * 0.38 + lip * 0.081 + bolts * 0.15 + pitting * 0.10
    height += np.where(access, -0.11, 0) + np.where(vents, -0.14, 0)
    image(normal(height, 2.5)).save(target / "rustjack_normal.webp", lossless=True)
    ao = 0.68 + plate * 0.32 - vents * 0.4
    rough = 0.36 + plate * 0.18 + patina - lip * 0.23 - inside * 0.11
    metal = 0.73 - plate * 0.44 + lip * 0.27 + bolts * 0.29 + inside * 0.23
    image(np.stack((ao, rough, metal), -1)).save(target / "rustjack_orm.webp", lossless=True)

    vy, vx = np.indices((256, 256), dtype=np.float32) / 256
    slit = ramp(0.17, 0.22, vx) * (1 - ramp(0.78, 0.83, vx))
    slit *= ramp(0.16, 0.22, vy % 0.5) * (1 - ramp(0.28, 0.34, vy % 0.5))
    slit *= 0.55 + 0.45 * (1 - np.abs(vx - 0.5) * 2)
    image(slit).convert("RGB").save(target / "rustjack_emit.webp", lossless=True)


def ambient_metal(archive_path):
    target = ROOT / "third_party/ambientcg/metalplates017a"
    with ZipFile(archive_path) as archive:
        corrupt = archive.testzip()
        if corrupt:
            raise ValueError(f"Corrupt ambientCG archive member {corrupt}")

        def load_channel(suffix, mode):
            name = f"MetalPlates017A_1K-JPG_{suffix}.jpg"
            source = Image.open(io.BytesIO(archive.read(name))).convert(mode)
            if source.size != (1024, 1024):
                raise ValueError(f"Unexpected ambientCG map size {source.size} for {name}")
            return source.resize((512, 512), Image.Resampling.LANCZOS)

        colour = load_channel("Color", "RGB")
        colour.save(target / "panel_colour.webp", quality=92)
        load_channel("NormalGL", "RGB").save(target / "panel_normal.webp", lossless=True)
        ao = pixels(load_channel("AmbientOcclusion", "L"))
        rough = pixels(load_channel("Roughness", "L"))
        metal = pixels(load_channel("Metalness", "L"))
        # The source is mostly coated tile. Expose a metal response on the ridges.
        edge = ramp(0.48, 0.66, pixels(colour).mean(-1))
        orm = np.stack((ao, np.clip(rough * 1.45 + 0.18 - edge * 0.21, 0.2, 0.82), np.maximum(metal, 0.48 + edge * 0.4)), -1)
        image(orm).save(target / "panel_orm.webp", lossless=True)


def sample(image_data, u, v):
    height, width = image_data.shape[:2]
    x, y = u * width - 0.5, np.clip(v * height - 0.5, 0, height - 1)
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    dx, dy = (x - x0)[..., None], (y - y0)[..., None]
    upper = image_data[y0, x0 % width] * (1 - dx) + image_data[y0, (x0 + 1) % width] * dx
    lower_y = np.minimum(y0 + 1, height - 1)
    lower = image_data[lower_y, x0 % width] * (1 - dx) + image_data[lower_y, (x0 + 1) % width] * dx
    return upper * (1 - dy) + lower * dy


def defocus(texture, angle_span, texture_span):
    distance = np.abs(texture)
    mapped = np.where(distance < texture_span, distance * angle_span / texture_span,
                      angle_span + (distance - texture_span) * (0.5 - angle_span) / (0.5 - texture_span))
    return np.sign(texture) * mapped


def nebula(path):
    source = Image.open(path).convert("RGB")
    if source.width < 3800:
        raise ValueError("The licensed publication source should be 4000 px wide")
    photo = pixels(source.filter(ImageFilter.UnsharpMask(radius=1, percent=38, threshold=5)))
    photo = np.clip(photo * [0.94, 1.03, 1.12], 0, 1).astype(np.float32) ** 2.2
    sky_path = ROOT / "third_party/willosuna_space/galaxy_spiral_blue/galaxy_spiral_blue_panorama_4096.jpg"
    sky = pixels(Image.open(sky_path).convert("RGB")) ** 2.2
    width, height = 4096, 2048
    # These spans match tarantula.tres. More texels fall within the forward
    # camera angles while the rest of the sphere remains continuous.
    yaw_u = defocus((np.arange(width) + 0.5) / width - 0.5, 0.18, 0.40)[None, :]
    pitch_v = defocus((np.arange(height) + 0.5) / height - 0.5, 0.17, 0.37)[:, None]
    yaw = yaw_u * np.pi * 2
    output = np.empty((height, width, 3), dtype=np.uint8)
    for first in range(0, height, 48):
        rows = slice(first, first + 48)
        pitch = pitch_v[rows] * np.pi
        front = np.cos(yaw) * np.cos(pitch)
        photo_u = ((np.sin(yaw) * np.cos(pitch) / np.maximum(front, 0.001)) + 0.09) / 1.30 + 0.5
        photo_v = (np.sin(pitch) / np.maximum(front, 0.001) + 0.035) / 0.64 + 0.5
        edge = np.minimum(0.5 - np.abs(photo_u - 0.5), 0.5 - np.abs(photo_v - 0.5))
        mask = ramp(0, 0.15, edge) * (front > 0)
        mask = (mask * mask * (3 - 2 * mask))[..., None]
        distant = sample(sky, yaw_u + 0.73, pitch_v[rows] + 0.50) * 0.33
        clouds = sample(photo, np.clip(photo_u, 0, 1), photo_v) * 0.36
        colour = np.clip(distant * (1 - mask) + clouds * mask, 0, 1) ** (1 / 2.2)
        output[rows] = np.rint(colour * 255).astype(np.uint8)
    Image.fromarray(output).save(ROOT / "third_party/esa_webb/tarantula_4096.webp", quality=93, method=6)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ambientcg_archive", type=Path)
    parser.add_argument("tarantula_publication_jpg", type=Path)
    arguments = parser.parse_args()
    generated = ROOT / "assets/textures/stage03"
    endeavour(generated)
    rustjack(generated)
    ambient_metal(arguments.ambientcg_archive)
    nebula(arguments.tarantula_publication_jpg)
