"""Run the explicit rendered suites with the headless runner's timeout/error contract.

Run under an existing display, e.g. xvfb-run -a python3 tools/run_rendered_regressions.py.
The renderer must be selected explicitly in CI; Mobile uses Vulkan, never GL fallback.
"""
import argparse
import os
import sys
import time
from contextlib import contextmanager, nullcontext
from pathlib import Path
from tempfile import TemporaryDirectory

from run_regressions import positive_seconds, run_process, userdata_for
from regression_support import completion_for, markdown, select_shard, write_summary

# One selection shared by local verification and CI. These are presentation checks,
# rather than all rule simulations running a second time through a renderer.
COMPATIBILITY = (
    "desktop_display_test",
    "warzone_presentation_test",
    "warzone_lattice_presentation_test", "strategic_time_overview_test",
    "card_motifs_test", "card_upgrade_ui_test", "card_management_test",
    "enemy_identity_test",
    "atmospheric_accents_render_test",
    "modifier_environment_test",
    "system_variety_render_test", "starfront_environment_render_test", "extreme_weather_render_test", "starfront_convoy_render_test", "holographic_skin_test", "persistent_effects_presentation_test", "reactive_trap_hand_test", "hand_tactics_presentation_test", "battle_telemetry_test", "battle_interface_motion_test",
    "beam_depth_test",
    "battlefield_depth_test", "timed_battle_fx_test","habitation_windows_test", "strategic_pulses_test",
    "battle_cinematic_test", "battle_departure_test",
    "defense_hud_layout_test",
    "faction_expansion_visual_test",
    "faction_presentation_test",
    "card_theme_test", "minimal_card_layout_test", "minimal_card_hand_test",
    "result_upgrade_input_test", "result_animation_test",
    "weekend_homeworld_test", "weekend_results_test", "weekend_locator_test",
    "tactical_decoy_test",
    "defense_poi_presentation_test", "starfront_port_test", "starfront_assessment_test", "starfront_combat_handoff_test", "starfront_angle_entrance_test", "starfront_player_pursuit_test",
    "starfront_v2_test", "starfront_liberation_test",
    "star_system_expansion_test",
    "temporal_rift_test",
    "space_storm_test",
    "starfront_pressure_turrets_test",
    "stellar_shafts_render_test", "stellar_shafts_prototype_test",
    "star_system_lighting_test", "space_parallax_test",
    "asteroid_render_test", "asteroid_entry_test", "solar_render_test", "solar_entry_test",
    "starfront_touch_gesture_test", "starfront_inspection_test", "starfront_presentation_test", "stage09d_ui_test",
    "cinematic_visual_test", "cinematic_touch_test", "cinematic_launch_test",
    "expedition_resume_test", "systems_failure_test", "battle_layout_test",
    "shield_shatter_test", "alpha_visual_test", "power_allocation_test",
    "expedition_milestones_test", "star_map_test", "battlefield_environments_test",
    "field_repairs_ui_test", "outpost_screen_test", "repair_selection_test",
    "six_ship_profiles_test", "chasedown_ui_test", "deck_replacement_ui_test",
    "card_inspection_test", "enemy_models_visual_test", "ship_models_test",
    "developer_launch_test", "settings_menu_test", "sound_test_test", "game_reference_test", "playtest_readiness_ii_test", "startup_flow_test", "unified_hud_test",
    "tactical_focus_test", "tactical_card_selection_test", "ui_foundation_progression_test", "command_center_test",
    "guided_expedition_test", "guided_context_test", "compact_poi_focus_test", "tactical_resize_test",
    "hud_ownership_test", "star_system_render_smoke_test", "star_system_lens_effects_test", "imported_combat_vfx_test", "combat_beam_test", "combat_feedback_test", "developer_workbench_test", "world_presentation_test", "card_vfx_timing_test", "layout_invalidation_test",
    "star_map_navigation_test", "metagame_ui_test", "spatial_interface_test", "interface_convergence_test", "tactical_polish_test", "combat_weapon_profiles_test",
    "battlefield_console_test", "command_presentation_test", "trap_choreography_test", "semantic_choreography_test", "weapon_choreography_test", "command_camera_test",
    "starfront_poi_navigation_test",
    "starfront_chart_labels_test",
    "planetary_valley_render_test",
    "battlefield_environments_wide_gl", "battlefield_environments_compact_gl",
)
# Navigation assertions run headless and in rendered GL. Under Mesa software Vulkan the
# navigation script reports 26/26 passes but can hang during engine teardown.
# Mobile still tests actual Vulkan initialization, tactical resize, HUD and metagame.
# World presentation isolates hangar, station rebuild and other world fixtures on
# Vulkan after reproducible shutdown timeouts. All original assertions remain required;
# Compatibility and the combined headless fixture still exercise the full sequence.
MOBILE = ("sound_test_test", "desktop_display_test", "playtest_readiness_ii_test", "game_reference_test", "strategic_time_overview_test", "developer_launch_test", "warzone_presentation_test", "warzone_lattice_presentation_test", "battle_layout_test", "card_motifs_test","card_upgrade_ui_test","card_management_test","enemy_identity_test","atmospheric_accents_render_test","modifier_environment_test","system_variety_render_test","starfront_environment_render_test", "extreme_weather_render_test", "starfront_convoy_render_test", "holographic_skin_test", "persistent_effects_presentation_test", "reactive_trap_hand_test", "hand_tactics_presentation_test", "battle_telemetry_test", "battle_interface_motion_test","beam_depth_test","battlefield_depth_test","timed_battle_fx_test","habitation_windows_test", "strategic_pulses_test","battle_cinematic_test", "battle_departure_test","defense_hud_layout_test","faction_expansion_visual_test","faction_presentation_test","card_theme_test", "minimal_card_layout_test", "minimal_card_hand_test", "card_inspection_test","result_upgrade_input_test", "result_animation_test", "weekend_homeworld_test", "weekend_results_test", "weekend_locator_test", "tactical_decoy_test", "defense_poi_presentation_test", "starfront_port_test","starfront_assessment_test","starfront_combat_handoff_test","starfront_angle_entrance_test","starfront_player_pursuit_test","starfront_v2_test","starfront_liberation_test", "star_system_expansion_test", "temporal_rift_test", "space_storm_test", "starfront_pressure_turrets_test", "stellar_shafts_render_test", "stellar_shafts_prototype_test", "star_system_lighting_test", "space_parallax_test", "solar_render_test", "asteroid_render_test", "starfront_touch_gesture_test", "starfront_inspection_test", "starfront_presentation_test", "stage09d_ui_test", "star_system_render_smoke_test", "star_system_lens_effects_test", "imported_combat_vfx_test", "combat_beam_test", "combat_feedback_test", "developer_workbench_test", "card_vfx_timing_test", "tactical_resize_test", "hud_ownership_test", "metagame_ui_test")
# Separate processes bound expensive software-Vulkan camera exchanges. Keep
# the original combined fixture on GL and headless, including all RNG comparisons.
CAMERA_PARTS = ("command_camera_multi_hit_mobile", "command_camera_premium_mobile",
                "command_camera_interruptions_mobile")
ANGLE_PARTS = ("starfront_angle_rear_mobile", "starfront_angle_controls_mobile")
# All 27 arena/viewport combinations remain required, but llvmpipe intermittently
# exhausts the 120s process budget on the combined fixture.
ENVIRONMENT_PARTS = ("battlefield_environments_wide_gl", "battlefield_environments_compact_gl")
SUITES = {"gl_compatibility": COMPATIBILITY, "mobile": MOBILE + CAMERA_PARTS + ANGLE_PARTS + (
    "starfront_chart_labels_test",
    "planetary_valley_render_test",
    "starfront_poi_navigation_test",
    "tactical_card_selection_test", "ui_foundation_progression_test", "command_center_test", "guided_expedition_test", "guided_context_test",
    "cinematic_visual_test", "cinematic_launch_test", "spatial_interface_test", "interface_convergence_test", "tactical_polish_test", "combat_weapon_profiles_test",
    "world_stations_test", "world_environment_test", "world_preview_test", "world_preview_hangar_test",
    "battlefield_console_test", "command_presentation_test", "trap_choreography_test", "semantic_choreography_test", "weapon_choreography_test", "command_camera_test")}
# The HUD matrix renders 24 settling frames across four sizes and every enemy/
# modifier preview. Allow software GL to finish the full matrix with global dust.
# Full real-input upgrade transactions render three production expeditions.
# Keep every assertion; allow measured software-Vulkan frame/render overhead.
# The card-motif suite performs 1,880 checks; software Vulkan can exhaust 180s
# despite reporting zero assertion failures. Allow render/teardown overhead
# without relaxing any assertions, exit-code checks, or completion checks.
# The fleet case renders eleven combat assemblies plus four viewport/input cases.

# Camera cases retain production-length shots and render three hull classes plus
# four real-input viewport sizes; budget for software-renderer frame overhead.
# Playtest II traverses three systems; its cold Mobile Vulkan run took 230s.
# Full guided journey on software Mobile reached its final 280/280 assertions
# at 299.335s in CI 53031998104 (previous green 293.335s). Allow teardown
# headroom within a fixed outer bound, still require normal exit and every
# assertion; no change to any gameplay or tutorial timing.
TIMEOUTS = {"starfront_chart_labels_test": 240, "starfront_angle_entrance_test": 240, "starfront_angle_controls_mobile": 240, "starfront_angle_rear_mobile": 240, "starfront_combat_handoff_test": 240, "starfront_assessment_test": 180, "developer_workbench_test": 300, "playtest_readiness_ii_test": 300, "card_management_test": 300,"battle_interface_motion_test": 240, "card_motifs_test": 360, "enemy_identity_test": 180,"atmospheric_accents_render_test": 240,"modifier_environment_test": 360,"system_variety_render_test": 300, "starfront_environment_render_test": 240, "extreme_weather_render_test": 360,"beam_depth_test": 240,"battlefield_depth_test": 240,"battle_cinematic_test": 360, "battle_departure_test": 240,"faction_expansion_visual_test": 240,"power_allocation_test": 300, "unified_hud_test": 300,
            "result_upgrade_input_test": 240, "result_animation_test": 180, "guided_expedition_test": 360, "guided_context_test": 180,
            # Five viewport sizes, three hulls each, plus title/launch PNG readbacks.
            # Allow software-renderer overhead without changing completion checks.
            "cinematic_visual_test": 300,
            # Four viewports, repeated input/settling and GPU screenshot readbacks.
            # Keep every layout assertion and completion check on slow software Vulkan.
            "battle_layout_test": 300,
            # World fixtures pass assertions but can spend longer retiring resources on software Vulkan.
            # Preserve the process-exit, completion and diagnostic checks.
            "world_presentation_test": 300,
            "world_stations_test": 180, "world_environment_test": 180, "world_preview_test": 180, "world_preview_hangar_test": 180,
            # Cold software Vulkan must compile the new terrain/architecture shaders.
            "planetary_valley_render_test": 240,
            # Both the pre-zoom main and its candidate hit 120s after spending
            # 54–62s on initial setup and three screenshot sizes (Mobile CI
            # 51949071036/51976913554). The rest exercises real travel, two or
            # three battles, FTL, defeat and PoI. Bound the total process as for
            # combat handoff, retaining all internal 20s waits, assertions,
            # completion marker and successful exit requirements.
            "starfront_presentation_test": 240,
            # Liberation now renders four result sizes, then checks all six
            # assault palettes and restores the chart. Mobile CI 53013580565
            # reached the last result capture but exceeded the default 120s
            # wall-clock limit (previous green run 100.9s). Keep all assertions,
            # internal waits, completion marker and process exit checks intact.
            "starfront_liberation_test": 180}


def command(godot, project, renderer, name):
    display_driver = "windows" if os.name == "nt" else "x11"
    args = [godot, "--display-driver", display_driver, "--rendering-method", renderer]
    if renderer == "mobile":
        args += ["--rendering-driver", "vulkan"]
    args += ["--audio-driver", "Dummy", "--path", str(project),
             "--script", "res://tests/" + name + ".gd", "--", renderer]
    if renderer == "gl_compatibility" and name == "battlefield_environments_test":
        args.append("--split-environments")
    if renderer == "mobile" and name == "command_camera_test":
        args.append("--split-camera")
    if renderer == "mobile" and name == "starfront_angle_entrance_test":
        args.append("--split-angle")
    return args


@contextmanager
def shared_shaders(log_path, cache):
    """Only compiled shaders cross process boundaries in a sequential rendered run."""
    if cache is None:
        yield
        return
    link = userdata_for(log_path) / "godot" / "app_userdata" / "Arcospace" / "shader_cache"
    link.parent.mkdir(parents=True, exist_ok=True)
    try:
        link.symlink_to(cache, target_is_directory=True)
    except FileExistsError:
        # A previous local run may already own this path. Leave it alone.
        yield
        return
    try:
        yield
    finally:
        link.unlink()


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--renderer", choices=SUITES, default="gl_compatibility")
    parser.add_argument("--results", type=Path, default=Path("test-results/rendered"))
    parser.add_argument("--timeout", type=positive_seconds, default=120)
    parser.add_argument("--skip-import", action="store_true", help="Use an already imported checkout")
    parser.add_argument("--script", action="append", choices=sorted(set(COMPATIBILITY) | set(SUITES["mobile"])),
                        help="Optional focused subset of the same registered suite")
    parser.add_argument("--shard-index", type=int, default=1)
    parser.add_argument("--shard-count", type=int, default=1)
    args = parser.parse_args(argv)
    project = args.project.resolve()
    if args.script and set(args.script) - set(SUITES[args.renderer]):
        parser.error("focused tests must belong to the selected renderer")
    if args.renderer == "mobile" and args.script and "command_camera_test" in args.script:
        args.script.extend(part for part in CAMERA_PARTS if part not in args.script)
    if args.renderer == "mobile" and args.script and "starfront_angle_entrance_test" in args.script:
        args.script.extend(part for part in ANGLE_PARTS if part not in args.script)
    if args.renderer == "gl_compatibility" and args.script and "battlefield_environments_test" in args.script:
        args.script.extend(part for part in ENVIRONMENT_PARTS if part not in args.script)
    try:
        names = select_shard(args.script or SUITES[args.renderer], args.renderer, args.shard_index, args.shard_count)
    except ValueError as error:
        parser.error(str(error))
    for name in names:
        if not (project / "tests" / (name + ".gd")).is_file():
            parser.error("Missing rendered test: " + name)
    results = args.results.resolve()
    results.mkdir(parents=True, exist_ok=True)
    (project / ".godot" / "testlogs").mkdir(parents=True, exist_ok=True)
    started = time.monotonic()
    summary = {"suite": args.renderer, "renderer": args.renderer, "complete": False,
               "selected": names, "focused": bool(args.script), "shard_index": args.shard_index,
               "shard_count": args.shard_count, "setup_seconds": float(os.environ.get("REGRESSION_SETUP_SECONDS", 0)),
               "runs": [], "running": None}

    def save():
        write_summary(results / "summary.json", summary, started)
        (results / "timing.md").write_text(markdown(summary), encoding="utf-8")

    save()
    if not args.skip_import:
        summary["running"] = "import"
        save()
        imported = run_process([args.godot, "--headless", "--path", str(project),
                                "--editor", "--import", "--quit"], results / "import.log", 180)
        imported["name"] = "import"
        summary["runs"].append(imported)
        summary["running"] = None
        save()
        if imported["status"] != "passed":
            print((results / "import.log").read_text(encoding="utf-8", errors="replace"), flush=True)
            return 1
    # Cold on every invocation. Never persist driver data, user settings or saves
    # between tests. Linux Godot uses XDG_DATA_HOME for user://.
    reuse = sys.platform == "linux" and len(names) > 1
    shaders = TemporaryDirectory(prefix="arcospace-shaders-") if reuse else nullcontext()
    with shaders as cache:
        for name in names:
            summary["running"] = name
            save()
            log = results / (name + ".log")
            with shared_shaders(log, cache):
                result = run_process(command(args.godot, project, args.renderer, name), log,
                                     TIMEOUTS.get(name, args.timeout), completion_pattern=completion_for(name))
            result["name"] = name
            summary["runs"].append(result)
            summary["running"] = None
            save()
            print(f"{result['status'].upper()} {name} ({args.renderer}, {result['seconds']}s)", flush=True)
            if result["status"] != "passed":
                print(Path(result["log"]).read_text(encoding="utf-8", errors="replace"), flush=True)
    summary["complete"] = True
    save()
    return int(any(result["status"] != "passed" for result in summary["runs"]))


if __name__ == "__main__":
    raise SystemExit(main())
