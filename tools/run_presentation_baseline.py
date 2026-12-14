"""Run existing native capture fixtures serially with isolated Godot preferences."""

import argparse
import json
import os
import subprocess
from pathlib import Path

from run_regressions import run_process


WORKBENCH = "capture_developer_workbench"
ROUTE = "capture_presentation_slice"
COMBAT = "capture_expanded_combat"
CASES = {
    "battle": (WORKBENCH, ["--spacecraft", "--enemy=marauder", "--console-compare"]),
    "compact": (WORKBENCH, ["--spacecraft", "--enemy=marauder", "--compact", "--size=686x384"]),
    "combat": (COMBAT, []),
    "combat-compact": (COMBAT, ["--compact"]),
    "starfront": ("capture_stage09d", ["--extended"]),
    "warzone": (ROUTE, ["--measure", "--warzone", "--battle-seed=1077239821"]),
    "lifecycle": (WORKBENCH, ["--spacecraft", "--enemy=marauder", "--lifecycle-only"]),
    "orbit": (WORKBENCH, ["--spacecraft", "--environment=1", "--enemy=sentinel", "--player=2", "--wide"]),
    "veil": (WORKBENCH, ["--spacecraft", "--environment=2", "--enemy=marauder"]),
    "belt": (WORKBENCH, ["--spacecraft", "--environment=3", "--enemy=marauder"]),
}
PRIMARY = ["battle", "compact", "combat", "starfront", "warzone", "lifecycle"]
COMPLETION = {
    WORKBENCH: "Spacecraft capture: 0 failures",
    ROUTE: "Presentation slice: 0 failures",
    COMBAT: "Expanded combat benchmark complete",
    "capture_stage09d": "Stage 09D captures: 0 failures",
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--results", type=Path, required=True)
    parser.add_argument("--renderer", choices=["mobile", "gl_compatibility"], action="append")
    parser.add_argument("--case", choices=CASES, action="append")
    parser.add_argument("--normal-pacing", action="store_true", help="Use project pacing in the spacecraft and route fixtures")
    parser.add_argument("--verbose", action="store_true", help="Include Godot shutdown object IDs and types")
    parser.add_argument("--sky-reference", type=Path, help="Compare a saved shader with production in spacecraft cases")
    args = parser.parse_args()
    if args.sky_reference:
        if not args.sky_reference.is_file():
            parser.error("--sky-reference must point to a readable shader file")
        if not args.case or any(CASES[case][0] != WORKBENCH or case == "lifecycle" for case in args.case):
            parser.error("--sky-reference requires spacecraft cases: battle, compact, orbit, veil, or belt")
    project = args.project.resolve()
    results = args.results.resolve()
    results.mkdir(parents=True, exist_ok=True)
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=project, text=True).strip()
    summary = {"revision": revision, "runs": []}
    for renderer in args.renderer or ["mobile", "gl_compatibility"]:
        for case in args.case or PRIMARY:
            script, options = CASES[case]
            folder = results / renderer / case
            folder.mkdir(parents=True, exist_ok=True)
            output = folder / "capture" if script in [WORKBENCH, COMBAT] else folder
            driver = "vulkan" if renderer == "mobile" else "opengl3"
            command = [args.godot, "--path", str(project), "--rendering-method", renderer,
                       "--rendering-driver", driver, "--audio-driver", "Dummy"]
            if os.name != "nt":
                command += ["--display-driver", "x11"]
            if args.verbose:
                command.append("--verbose")
            command += ["--script", f"res://tools/{script}.gd", "--", str(output), "--profile", *options]
            if args.normal_pacing:
                command.append("--normal-pacing")
            if args.sky_reference:
                command.append(f"--sky-reference={args.sky_reference.resolve()}")
            result = run_process(command, folder / "godot.log", 420, completion_pattern=COMPLETION[script])
            data = folder / ("capture-profile.jsonl" if script in [WORKBENCH, COMBAT] else "profile.jsonl")
            if result["status"] == "passed" and (not data.is_file() or not data.stat().st_size):
                result["status"] = "failed"
                result["error_lines"].append("Native capture exited without profiling data")
            result.update(case=case, renderer=renderer, profile=str(data.relative_to(results)))
            summary["runs"].append(result)
            (results / "summary.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
            print(f"{result['status'].upper()} {renderer}/{case} ({result['seconds']} s)", flush=True)
            if result["status"] != "passed":
                print("\n".join(result["error_lines"]), flush=True)
    return int(any(run["status"] != "passed" for run in summary["runs"]))


if __name__ == "__main__":
    raise SystemExit(main())
