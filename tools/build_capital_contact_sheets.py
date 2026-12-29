"""Package the opt-in Godot shot-study captures as self-contained contact sheets."""
import base64
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs/angle_entrances/capital-pass"
ANGLE = ROOT / ".godot/testlogs/angle-entrances"
PURSUIT = ROOT / ".godot/testlogs/player-pursuit"
TIMES = ["0000", "1623", "2378", "3000", "3663", "4428", "6000"]
REAR_TIMES = ["0000", "1020", "2040", "3000", "4020", "5040", "6000"]


def make_sheet(name, frames):
    width, height = 480, 270
    rows = (len(frames) + 2) // 3
    svg = [f'<svg xmlns="http://www.w3.org/2000/svg" width="1440" height="{rows * 305}" viewBox="0 0 1440 {rows * 305}">',
           f'<rect width="1440" height="{rows * 305}" fill="#0a101a"/>']
    for i, (path, label) in enumerate(frames):
        data = base64.b64encode(path.read_bytes()).decode("ascii")
        x, y = (i % 3) * width, (i // 3) * 305
        svg.append(f'<image x="{x}" y="{y}" width="{width}" height="{height}" href="data:image/webp;base64,{data}"/>')
        svg.append(f'<text x="{x + 12}" y="{y + 292}" fill="white" font-family="sans-serif" font-size="19">{label}</text>')
    svg.append("</svg>")
    (OUT / f"{name}.svg").write_text("\n".join(svg), encoding="utf-8")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name in ("front", "flank-right", "flank-left"):
        frames = [(ANGLE / f"{name}-study-{t}ms.webp", f"{int(t) / 1000:.3f} s") for t in TIMES]
        frames.append((ANGLE / f"{name}-combat.webp", "Combat handoff"))
        make_sheet(name, frames)
    frames = [(PURSUIT / f"study-{t}ms.webp", f"{int(t) / 1000:.3f} s") for t in REAR_TIMES]
    frames.append((PURSUIT / "combat.webp", "Combat handoff"))
    make_sheet("player-rear", frames)
    logs = [(ROOT / ".godot/shot-study-final/starfront_angle_entrance_test.log", ("front", "flank-right", "flank-left")),
            (ROOT / ".godot/pursuit-study-final3/starfront_player_pursuit_test.log", ("player_rear",))]
    lines = ["# Capture transforms", "", "Godot Transform3D columns X, Y, Z and origin O, in board-local coordinates for ships and world coordinates for the camera. The initial (0) and authored final (1) samples are recorded for each shot; FOV is in degrees.", "", "```text"]
    for path, names in logs:
        for line in path.read_text(encoding="utf-8").splitlines():
            if any(line.startswith(f"SHOT {name} {t}") for name in names for t in ("0.000 ", "1.000 ")):
                lines.append(line)
    lines.extend(["```", ""])
    (OUT / "transforms.md").write_text("\n".join(lines), encoding="utf-8")


if __name__ == "__main__":
    main()
