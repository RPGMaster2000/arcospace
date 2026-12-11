"""Author the Stage 04 cloud, star and gas-giant textures using Pillow and NumPy."""

import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from bake_stage03_assets import defocus, pixels, ramp, sample


ROOT = Path(__file__).resolve().parents[1]
IMAGES = ROOT / "third_party/esa_webb"
FOCUS = (0.18, 0.17, 0.40, 0.37)


def clean_clouds(source):
    despeckled = source.filter(ImageFilter.MedianFilter(3))
    return Image.blend(despeckled, despeckled.filter(ImageFilter.GaussianBlur(10)), 0.55)


def stars(size, seed):
    w, h = size
    rng = np.random.default_rng(seed)
    layer = Image.new("L", size)
    draw = ImageDraw.Draw(layer)
    for _ in range(3300):
        x, y = rng.uniform(0, w), rng.uniform(0, h)
        if rng.random() > (0.25 + 0.75 * np.sin(y * np.pi / h)):
            continue
        brightness = round(26 + 180 * rng.random() ** 3.2)
        radius = 0.50 + 0.95 * (brightness / 205) ** 2
        for offset in (-w, 0, w):
            at = x + offset
            draw.ellipse((at - radius, y - radius, at + radius, y + radius), fill=brightness)
        if brightness >= 202 and 0.13 * w < x < 0.87 * w:
            draw.line((x - 3, y, x + 3, y), fill=brightness // 3)
            draw.line((x, y - 3, x, y + 3), fill=brightness // 3)
    return layer.filter(ImageFilter.GaussianBlur(0.38))


def save_pyramid(colour, name, seed):
    colour = colour.convert("RGBA")
    colour.putalpha(stars(colour.size, seed))
    colour.save(IMAGES / f"{name}_4096.webp", quality=89, method=6, exact=True)
    small = colour.convert("RGB").resize((2048, 1024), Image.Resampling.LANCZOS).convert("RGBA")
    small.putalpha(colour.getchannel("A").resize(small.size, Image.Resampling.LANCZOS))
    small.save(IMAGES / f"{name}_2048.webp", quality=87, method=6, exact=True)


def tarantula():
    source = Image.open(IMAGES / "tarantula_4096.webp").convert("RGB")
    cloud = clean_clouds(source)
    save_pyramid(cloud, "tarantula_clouds", 4702)


def cliffs(path):
    width, height = 4096, 2048
    source = clean_clouds(Image.open(path).convert("RGB").resize((3200, 1854), Image.Resampling.LANCZOS))
    photo = pixels(source)
    texture_x = (np.arange(width) + 0.5) / width - 0.5
    texture_y = (np.arange(height) + 0.5) / height - 0.5
    yaw = defocus(texture_x, FOCUS[0], FOCUS[2])[None, :] * 2 * np.pi
    pitch = defocus(texture_y, FOCUS[1], FOCUS[3])[:, None] * np.pi
    data = np.empty((height, width, 3), dtype=np.uint8)
    for first in range(0, height, 48):
        rows = slice(first, first + 48)
        theta = pitch[rows]
        depth = np.cos(yaw) * np.cos(theta)
        x = np.sin(yaw) * np.cos(theta) / np.maximum(depth, 0.001)
        y = np.sin(theta) / np.maximum(depth, 0.001)
        # Put the rising wall of dust toward the upper-right of the tactical frame.
        u = (x - 0.16 - y * 0.28) / 1.36 + 0.5
        v = (y + 0.19 + x * 0.12) / 0.73 + 0.5
        edge = np.minimum(0.5 - np.abs(u - 0.5), 0.5 - np.abs(v - 0.5))
        patch = ramp(0, 0.21, edge) * (depth > 0)
        patch = (patch * patch * (3 - 2 * patch))[..., None]
        source_rgb = sample(photo, np.clip(u, 0, 1), v)
        # Keep the gold nebula's warm edges and give its dark lanes a violet cast.
        luminance = source_rgb @ [0.2126, 0.7152, 0.0722]
        cold = ramp(0.04, 0.46, 0.47 - luminance)
        shaped = source_rgb * (0.68 + 0.38 * luminance[..., None]) * [0.79, 0.73, 1.03]
        shaped += cold[..., None] * source_rgb ** 0.76 * [0.15, 0.18, 0.39]
        blue = np.exp(-((theta + 0.1 + 0.24 * np.sin(yaw * 2.0)) / 0.39) ** 2)
        base = np.array([0.010, 0.016, 0.036]) + blue[..., None] * [0.018, 0.025, 0.058]
        data[rows] = np.rint(np.clip(base * (1 - patch) + shaped * patch, 0, 1) * 255).astype(np.uint8)
    save_pyramid(Image.fromarray(data), "iris_clouds", 3324)


def gas_giant():
    width, height = 2048, 1024
    y, x = np.mgrid[0:height, 0:width].astype(np.float32)
    x *= 2 * np.pi / width
    y *= np.pi / height
    latitude = y + 0.038 * np.sin(3 * x + 7 * y) + 0.014 * np.cos(11 * x - 5 * y)
    bands = 0.52 + 0.21 * np.sin(latitude * 17) + 0.11 * np.sin(latitude * 39 + 0.9)
    bands += 0.072 * np.sin(latitude * 113 + 0.45 * np.sin(x * 10))
    shear = np.sin(13 * x + 26 * y) * np.sin(61 * y - 2.8 * np.cos(4 * x))
    pockets = np.clip(bands + shear * 0.05, 0, 1)
    basalt = np.array([0.17, 0.25, 0.33])
    amber = np.array([0.91, 0.68, 0.44])
    colour = basalt + pockets[..., None] * (amber - basalt)
    colour += (ramp(0.42, 0.78, bands) * 0.16)[..., None] * [1.0, 0.93, 0.81]
    result = Image.fromarray(np.rint(np.clip(colour, 0, 1) * 255).astype(np.uint8))
    result.save(ROOT / "assets/textures/stage04/aureline_bands.webp", quality=92, method=6)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cosmic_cliffs_jpeg", type=Path)
    args = parser.parse_args()
    tarantula()
    cliffs(args.cosmic_cliffs_jpeg)
    gas_giant()
