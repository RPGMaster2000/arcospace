"""Build the private Planetary Assault Vorbis bank from curated GDC masters.

Supply original catalogues/masters and the installed v2 space bank. Shared
interface/repair takes are copied byte-for-byte; ground kinetics and impacts
have separate edits. The generated originals/provenance remain private.
"""
import argparse
import csv
import json
from pathlib import Path
import re
import shutil
import zlib

import soundfile as sf
import prepare_space_sfx as shared

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "private/ground_sfx"
SPACE = ROOT / "private/space_sfx"
EDITS = {
    # Measured 100ms envelope windows. Retain the report, not long silent tails.
    "15-053": (0.0, 0.70), "15-056": (0.0, 0.85), "15-060": (0.0, 0.85),
    "15-164": (0.0, 0.80), "16-022": (0.06, 1.20), "16-023": (0.08, 1.70),
    "16-051": (0.0, 0.98), "17-023": (0.24, 1.25), "17-025": (0.08, 1.46),
    "17-056": (0.0, 2.65), "17-057": (0.0, 2.70), "17-059": (0.0, 2.30),
    "17-175": (0.06, 0.73), "17-177": (0.0, 0.82), "18-003": (0.32, 1.97),
    "18-008": (0.0, 1.10), "19-020": (0.0, 1.25), "19-028": (0.08, 1.04),
}

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="Local licensed catalogue and master directory")
    args = parser.parse_args()
    folder = args.folder
    ledger = folder / "index.json"
    index = json.loads(ledger.read_text(encoding="utf-8-sig")) if ledger.exists() else shared.catalogues(folder)
    slots = sorted(set(re.findall(r"\d\d-\d\d\d", (ROOT / "scripts/audio/ground_bank.gd").read_text())))
    with (SPACE / "sources.csv").open(newline="", encoding="utf-8-sig") as src:
        copied = {row["slot"]: row for row in csv.DictReader(src)}
    OUT.mkdir(exist_ok=True, parents=True)
    (OUT / ".gdignore").touch()
    rows = []
    shared.EDITS = EDITS
    total = 0
    for slot in slots:
        dest = OUT / (slot + ".ogg")
        if slot in EDITS:
            ref = index[slot]
            path = folder / "masters" / (slot + ".wav")
            if not path.exists():
                path, = (folder / ("20" + slot[:2])).rglob(Path(ref["file"]).name)
            if path.stat().st_size != ref["size"] or (
                    ref["crc"] and zlib.crc32(path.read_bytes()) != int(ref["crc"], 16)):
                raise ValueError(f"Master mismatch for {slot}")
            samples, start = shared.edit(path, slot)
            sf.write(dest, samples, shared.RATE, subtype="VORBIS")
            row = [slot, ref["source"], ref["orig"], ref["file"], ref["url"], start,
                   round(len(samples) / shared.RATE, 3), dest.stat().st_size, ref["crc"], "ground edit"]
        else:
            src = SPACE / dest.name
            row = copied[slot]
            if src.stat().st_size != int(row["bytes"]):
                raise ValueError(f"Shared take mismatch for {slot}")
            shutil.copyfile(src, dest)
            row = [row[k] for k in ("slot","library","original","drive_name","url","start_s","length_s","bytes","master_crc")] + ["unchanged space v2"]
        info = sf.info(dest)
        size = dest.stat().st_size
        total += size
        if size > 192 * 1024 or total > 6 * 1024 * 1024 or info.duration > 5.2:
            raise ValueError(f"Audio budget exceeded at {slot}")
        rows.append(row)
    with (OUT / "sources.csv").open("w", newline="", encoding="utf-8-sig") as out:
        writer = csv.writer(out)
        writer.writerow("slot library original drive_name url start_s length_s bytes master_crc edit".split())
        writer.writerows(rows)
    print(f"{len(rows)} takes, {len(EDITS)} dedicated ground edits, {total} bytes")

if __name__ == "__main__":
    main()
