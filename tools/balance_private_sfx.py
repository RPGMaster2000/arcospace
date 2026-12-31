"""Refine a private four-bank preview installation without publishing audio.

Give an untouched pre-mix overlay (or freshly prepared original banks) and a
separate output directory. Copies new cue variants from other licensed banks,
softens UI clicks, and matches short-window weighted RMS while retaining cue
gain, impact dynamics, and conservative peak headroom. Never run twice on
the same material. Both input/output and their provenance remain private.
"""
import argparse
import csv
from pathlib import Path
import re

import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parents[1]
BANKS = {"space_sfx": "space_bank.gd", "ground_sfx": "ground_bank.gd",
         "ui_sfx": "interface_bank.gd", "starfront_sfx": "starfront_bank.gd"}
TARGET = 10 ** (-21 / 20)
CEILING = .55
MAX_GAIN = 10 ** (8 / 20)
SOFT_UI = {"15-080", "15-085", "19-049", "19-054", "19-060",
           "18-026", "18-043", "19-059"}
FIELDS = "slot library original drive_name url start_s length_s bytes master_crc edit".split()


def fft_filter(x, rate, response):
    # Zero-pad to prevent the end of one-shot from wrapping into its onset.
    n = 2 ** int(np.ceil(np.log2(len(x) + rate // 10)))
    f = np.fft.rfftfreq(n, 1 / rate)
    return np.fft.irfft(np.fft.rfft(x, n) * response(f), n)[:len(x)]


def level(x, rate):
    # A phone-oriented, broad weighting: discount sub-bass, mildly emphasize
    # upper mids. This is a relative short-event meter, not certified LUFS.
    weighted = fft_filter(x, rate, lambda f:
        (f / np.sqrt(f ** 2 + 120 ** 2)) *
        (1 + .35 * f ** 2 / (f ** 2 + 1800 ** 2)))
    width = max(1, min(len(x), round(.10 * rate)))
    hop = max(1, width // 4)
    starts = list(range(0, len(x) - width + 1, hop))
    starts.append(len(x) - width)
    return max(1e-8, max(float(np.sqrt(np.mean(weighted[i:i+width] ** 2))) for i in starts))


def balance(x, rate, softer=False):
    if softer:
        x = fft_filter(x, rate, lambda f: 1 / np.sqrt(1 + (f / 3800) ** 4))
        fade = min(round(rate * .004), len(x) // 4)
        x[:fade] *= np.linspace(0, 1, fade)
        x[-fade:] *= np.linspace(1, 0, fade)
    x = x * min(MAX_GAIN, TARGET / level(x, rate))
    # A gentle knee only when necessary; not hard clipping, and unchanged
    # sub-knee samples preserve explosion attack and tails.
    knee = .38
    amp = np.abs(x)
    x = np.sign(x) * np.where(amp <= knee, amp,
                              knee + (CEILING-knee)*np.tanh((amp-knee)/(CEILING-knee)))
    return x


def db(x):
    return round(20 * np.log10(max(1e-8, x)), 2)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="Pre-mix directory containing four bank folders")
    parser.add_argument("output", type=Path, help="Separate private directory for refined banks")
    args = parser.parse_args()
    if args.source.resolve() == args.output.resolve():
        raise ValueError("Keep the original overlay untouched")
    ledgers = {}
    for bank in BANKS:
        with (args.source / bank / "sources.csv").open(newline="", encoding="utf-8-sig") as file:
            ledgers[bank] = {row["slot"]: row for row in csv.DictReader(file)}
    output = args.output
    output.mkdir(parents=True, exist_ok=True)
    stats = []
    for bank, script in BANKS.items():
        dest = output / bank
        dest.mkdir(parents=True, exist_ok=True)
        (dest / ".gdignore").touch()
        slots = sorted(set(re.findall(r"\d\d-\d\d\d", (ROOT/"scripts/audio"/script).read_text())))
        rows = []
        total = 0
        for slot in slots:
            source = next(b for b in [bank, *BANKS] if slot in ledgers[b])
            row = ledgers[source][slot].copy()
            if "mix v5" in row.get("edit", ""):
                raise ValueError("Use the original, unmixed input")
            src = args.source / source / (slot + ".ogg")
            if src.stat().st_size != int(row["bytes"]):
                raise ValueError(f"Incorrect take {bank} {slot}")
            x, rate = sf.read(src)
            if x.ndim != 1 or rate != 32000 or not np.isfinite(x).all():
                raise ValueError(f"Unexpected source format {bank} {slot}")
            before = level(x, rate)
            y = balance(x, rate, bank == "ui_sfx" and slot in SOFT_UI)
            path = dest / src.name
            sf.write(path, y, rate, subtype="VORBIS")
            z, zr = sf.read(path)
            after = level(z, zr)
            peak = np.max(np.abs(z))
            size = path.stat().st_size
            total += size
            if peak > .70 or size > 192*1024 or len(z)/zr > 5.2 or total > 6*1024*1024:
                raise ValueError(f"Peak/duration/size budget at {bank} {slot}")
            row.update(bytes=size, length_s=round(len(z)/zr, 3),
                       edit=f"{row.get('edit','source edit')}; mix v5 from {source}")
            rows.append({k: row[k] for k in FIELDS})
            stats.append([bank, slot, db(before), db(after), db(peak), size])
        with (dest/"sources.csv").open("w", newline="", encoding="utf-8-sig") as file:
            writer = csv.DictWriter(file, FIELDS)
            writer.writeheader()
            writer.writerows(rows)
        print(f"{bank}: {len(rows)} takes, {total} bytes")
    with (output/"space_sfx"/"mix_measurements.csv").open("w", newline="", encoding="utf-8") as file:
        writer = csv.writer(file)
        writer.writerow(["bank", "slot", "before_weighted_dbfs", "after_weighted_dbfs", "peak_dbfs", "bytes"])
        writer.writerows(stats)


if __name__ == "__main__":
    main()
