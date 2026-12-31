"""Build private UI and Starfront banks without modifying either combat bank."""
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
EDITS = {
    # Trim to detected onset and preserve purposeful transition/notification tails.
    "16-066": (0.0, .35), "16-068": (.17, 1.75), "17-100": (0.0, .28),
    "18-016": (.03, .62), "18-017": (0.0, .66), "18-019": (0.0, 1.10),
    "18-021": (0.0, .44), "18-024": (.145, .22), "18-025": (.13, 1.45),
    "18-026": (.14, 1.05), "18-034": (0.0, .20), "18-043": (.26, .50),
    "19-034": (.07, 1.20), "19-039": (0.0, 1.95), "19-042": (0.0, 1.35),
    "19-048": (0.0, .28), "19-051": (0.0, .22), "19-054": (.025, .38),
    "19-059": (.15, .32), "19-060": (.24, 1.05), "19-061": (.25, .82),
}

def generate(folder, index, script, out, copied_banks):
    slots = sorted(set(re.findall(r"\d\d-\d\d\d", (ROOT / "scripts/audio" / script).read_text())))
    out.mkdir(exist_ok=True, parents=True)
    (out / ".gdignore").touch()
    shared.EDITS = EDITS
    total, new_count = 0, 0
    rows = []
    for slot in slots:
        dest = out / (slot + ".ogg")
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
                   round(len(samples) / shared.RATE, 3), dest.stat().st_size, ref["crc"], "interaction edit"]
            new_count += 1
        else:
            bank, ledger = next((b, d) for b, d in copied_banks if slot in d)
            src = bank / dest.name
            row = ledger[slot]
            if src.stat().st_size != int(row["bytes"]):
                raise ValueError(f"Shared take mismatch for {slot}")
            shutil.copyfile(src, dest)
            row = [row[k] for k in ("slot","library","original","drive_name","url","start_s","length_s","bytes","master_crc")] + [f"unchanged {bank.name}"]
        info = sf.info(dest)
        size = dest.stat().st_size
        total += size
        if size > 192 * 1024 or total > 6 * 1024 * 1024 or info.duration > 5.2:
            raise ValueError(f"Audio budget exceeded at {slot}")
        rows.append(row)
    with (out / "sources.csv").open("w", newline="", encoding="utf-8-sig") as file:
        writer = csv.writer(file)
        writer.writerow("slot library original drive_name url start_s length_s bytes master_crc edit".split())
        writer.writerows(rows)
    print(f"{out.name}: {len(rows)} takes, {new_count} new edits, {total} bytes")

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="Local licensed catalogue and master directory")
    folder = parser.parse_args().folder
    ledger = folder / "index.json"
    index = json.loads(ledger.read_text(encoding="utf-8-sig")) if ledger.exists() else shared.catalogues(folder)
    copied = []
    for bank in [ROOT / "private/ground_sfx", ROOT / "private/space_sfx"]:
        with (bank / "sources.csv").open(newline="", encoding="utf-8-sig") as file:
            copied.append((bank, {row["slot"]: row for row in csv.DictReader(file)}))
    generate(folder, index, "interface_bank.gd", ROOT / "private/ui_sfx", copied[::-1])
    generate(folder, index, "starfront_bank.gd", ROOT / "private/starfront_sfx", copied)

if __name__ == "__main__":
    main()
