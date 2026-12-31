"""Build the developer-only Vorbis bank from locally licensed WAV masters."""
import argparse
import csv
import json
from pathlib import Path
import re
import zlib

import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "private/space_sfx"
RATE = 32000
# Seconds from original start, maximum length. Keep transients on the beat.
EDITS = {
    "15-003": (.38, .48), "15-007": (.48, .68), "15-010": (.06, .63),
    "15-013": (.02, 1.53), "15-034": (.11, .52), "15-036": (.12, .62),
    "15-033": (0, .39), "17-067": (.36, .51), "16-044": (0, .58),
    "15-037": (0, .79), "15-044": (.28, .81), "15-060": (0, .42),
    "15-080": (0, .21), "15-085": (.05, .25), "15-087": (0, .46),
    "15-092": (.06, .42), "15-119": (0, .64), "15-122": (.1, .63),
    "16-006": (.13, .86), "16-011": (.04, .58), "16-022": (.55, 1.12),
    "16-023": (.08, 2.45), "16-026": (.08, .68), "16-027": (.13, 1.1),
    "16-031": (2, 2.85), "16-032": (.13, .86), "16-033": (.08, 1.23),
    "16-034": (0, 2.08), "16-035": (0, 1.96), "16-039": (0, .9),
    "16-040": (.49, .9), "16-046": (1.16, .79), "16-047": (.05, .42),
    "16-053": (.04, .21), "16-056": (.02, .22), "16-065": (0, .26),
    "16-079": (0, .23), "16-086": (.15, .41), "16-090": (1.15, 2.35),
    "16-091": (1.48, 1.22), "16-092": (.44, .68), "16-100": (.19, .82),
    "16-110": (.07, .46), "16-112": (.64, 2.83), "17-008": (0, 3.25),
    "17-023": (0, .7), "17-057": (0, 2.55), "17-059": (0, 1.09),
    "17-061": (.75, .77), "17-063": (2.39, .87), "17-070": (.13, .44),
    "17-073": (0, 1.25), "17-075": (.07, .68), "17-094": (.02, .76),
    "17-112": (0, 1.86),
    "15-091": (0, 1.35),
    "18-011": (0, 1.4),
    "18-012": (0, 1.1),
    "18-013": (0, 0.8),
    "18-014": (0, 1.25),
    "18-023": (0.1, 2.25),
    "18-035": (1.45, 1.7),
    "18-040": (0, 1.2),
    "18-045": (0, 1.3),
    "18-049": (0, 1.9),
    "19-012": (0, 1.6),
    "19-017": (0, 1.75),
    "19-018": (0, 1.4),
    "19-019": (0, 1.4),
    "19-021": (0, 1.5),
    "19-022": (0.05, 1.6),
    "19-032": (0.025, 1.85),
    "19-036": (0.025, 1.9),
    "19-045": (0.2, 1.1),
    "19-049": (0.15, 1.3),
    "19-050": (0, 1.4),
    "19-052": (0, 1.36),
    "19-056": (0, 2.075),
    "19-057": (0.1, 1.6),
    "19-069": (1.68, 1.6),
}


def catalogues(folder):
    index = {}
    for year, count in [(15, 166), (16, 140), (17, 191), (18, 63), (19, 91)]:
        with (folder / f"20{year}.csv").open(encoding="utf-8-sig", newline="") as src:
            rows = list(csv.reader(src))[1:]
        if len(rows) != count:
            raise ValueError(f"Check catalogue order and row count for {year}")
        for i, row in enumerate(rows, 1):
            slot = f"{year}-{i:03}"
            if year >= 18:
                index[slot] = dict(source=row[2], orig=row[1], file=row[1], url=row[10],
                                   size=int(row[5]), crc=row[9])
            else:
                index[slot] = dict(source=row[1], orig=row[2], file=row[3], url=row[-2],
                                   size=int(row[5 if year == 15 else 7]),
                                   crc="" if year == 15 else row[8])
    return index


def edit(path, slot):
    start, length = EDITS.get(slot, (0, .31 if "15-07" in slot else .83))
    with sf.SoundFile(path) as src:
        rate = src.samplerate
        src.seek(round(start * rate))
        x = src.read(round(length * rate), always_2d=True).mean(axis=1)
    if len(x) < rate * .035 or np.max(np.abs(x)) < 1e-5:
        raise ValueError(f"Check onset for {slot}")
    x -= x.mean()
    # Band-limit before downsampling. Roll off subsonic energy below ~40 Hz.
    if rate > RATE:
        n = np.arange(-64, 65)
        kernel = np.sinc(n * .86 * RATE / rate) * np.hanning(len(n))
        x = np.convolve(x, kernel / kernel.sum(), "same")
    x = np.interp(np.arange(0, len(x), rate / RATE), np.arange(len(x)), x)
    x -= np.convolve(x, np.ones(401) / 401, "same")
    attack = int(.002 * RATE)
    tail = min(len(x) // 5, int(.12 * RATE))
    x[:attack] *= np.linspace(0, 1, attack)
    x[-tail:] *= np.linspace(1, 0, tail)
    x *= min(.48 / np.max(np.abs(x)), .115 / np.sqrt(np.mean(x ** 2)))
    return x, start


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="Local catalogue and master directory")
    args = parser.parse_args()
    folder = args.folder
    ledger = folder / "index.json"
    index = json.loads(ledger.read_text(encoding="utf-8-sig")) if ledger.exists() else catalogues(folder)
    source = (ROOT / "scripts/audio/space_bank.gd").read_text()
    slots = sorted(set(re.findall(r"\d\d-\d\d\d", source)))
    OUT.mkdir(exist_ok=True, parents=True)
    (OUT / ".gdignore").touch()
    total = 0
    rows = []
    for slot in slots:
        ref = index[slot]
        path = folder / "masters" / (slot + ".wav")
        if not path.exists():
            path, = (folder / ("20" + slot[:2])).rglob(Path(ref["file"]).name)
        if path.stat().st_size != ref["size"] or (
                ref["crc"] and zlib.crc32(path.read_bytes()) != int(ref["crc"], 16)):
            raise ValueError(f"Master mismatch for {slot}")
        samples, start = edit(path, slot)
        dest = OUT / (slot + ".ogg")
        sf.write(dest, samples, RATE, subtype="VORBIS")
        size = dest.stat().st_size
        total += size
        if size > 192 * 1024 or total > 6 * 1024 * 1024:
            raise ValueError(f"Audio budget exceeded at {slot}")
        rows.append([slot, ref["source"], ref["orig"], ref["file"], ref["url"], start,
                     round(len(samples) / RATE, 3), size, ref["crc"]])
    with (OUT / "sources.csv").open("w", newline="", encoding="utf-8-sig") as out:
        writer = csv.writer(out)
        writer.writerow("slot library original drive_name url start_s length_s bytes master_crc".split())
        writer.writerows(rows)
    print(f"{len(rows)} takes, {total} bytes, largest {max(r[7] for r in rows)} bytes")


if __name__ == "__main__":
    main()
