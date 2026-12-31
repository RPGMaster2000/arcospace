import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from run_regressions import userdata_for
from run_rendered_regressions import COMPATIBILITY, MOBILE, SUITES, command, main, shared_shaders


class RenderedSelectionTests(unittest.TestCase):
    def test_every_selected_script_exists_and_is_unique(self):
        project = Path(__file__).resolve().parents[1]
        for suite in SUITES.values():
            self.assertEqual(len(suite), len(set(suite)))
            for name in suite:
                self.assertTrue((project / "tests" / (name + ".gd")).is_file(), name)

    def test_new_foundation_checks_are_recurring(self):
        for name in ["star_system_lighting_test", "solar_render_test", "solar_entry_test", "unified_hud_test", "tactical_focus_test", "compact_poi_focus_test",
                     "tactical_resize_test", "hud_ownership_test", "star_system_render_smoke_test", "layout_invalidation_test"]:
            self.assertIn(name, COMPATIBILITY)
        self.assertIn("star_system_render_smoke_test", MOBILE)
        self.assertIn("solar_render_test", MOBILE)
        self.assertIn("star_system_lighting_test", MOBILE)

    def test_world_presentation_coverage(self):
        self.assertIn("world_presentation_test", COMPATIBILITY)
        self.assertNotIn("world_presentation_test", SUITES["mobile"])
        for name in ("world_stations_test", "world_environment_test", "world_preview_test", "world_preview_hangar_test"):
            self.assertIn(name, SUITES["mobile"])

    @unittest.skipUnless(sys.platform == "linux", "Godot XDG layout")
    def test_only_shaders_shared_and_links_removed_even_on_failure(self):
        with tempfile.TemporaryDirectory() as directory:
            cache = Path(directory) / "compiled"
            cache.mkdir()
            for name in ("first", "second"):
                log = Path(directory) / (name + ".log")
                profile = userdata_for(log) / "godot/app_userdata/Arcospace"
                shaders = profile / "shader_cache"
                with self.assertRaisesRegex(RuntimeError, "test failed"), shared_shaders(log, cache):
                    self.assertFalse((profile / "save").exists())
                    (profile / "save").touch()
                    self.assertEqual((shaders / "compiled").exists(), name == "second")
                    (shaders / "compiled").touch()
                    raise RuntimeError("test failed")
                self.assertFalse(shaders.is_symlink())
                self.assertTrue((profile / "save").exists())
            shaders.mkdir()
            with shared_shaders(log, cache):
                self.assertFalse((shaders / "compiled").exists())
            self.assertTrue(shaders.is_dir())

    def test_mobile_camera_selection_runs_all_groups_even_on_failure(self):
        names = {"command_camera_test", "command_camera_multi_hit_mobile",
                 "command_camera_premium_mobile", "command_camera_interruptions_mobile"}
        self.assertTrue(names <= set(SUITES["mobile"]))
        self.assertEqual(names.intersection(COMPATIBILITY), {"command_camera_test"})
        self.assertNotIn("--split-camera", command("godot", Path("."), "gl_compatibility", "command_camera_test"))

        def run(args, log, timeout, completion_pattern):
            self.assertEqual(timeout, 120)
            self.assertEqual("--split-camera" in args, log.stem == "command_camera_test")
            log.write_text("fixture")
            status = "failed" if log.stem == "command_camera_premium_mobile" else "passed"
            return dict(name=log.stem, status=status, seconds=1, log=str(log))

        with tempfile.TemporaryDirectory() as directory, patch("run_rendered_regressions.run_process", run):
            with patch("builtins.print"):
                self.assertEqual(main(["--skip-import", "--renderer", "mobile", "--results", directory,
                                       "--script", "command_camera_test"]), 1)
            summary = json.loads((Path(directory) / "summary.json").read_text())
            self.assertCountEqual([row["name"] for row in summary["runs"]], names)

    def test_mobile_angle_selection_preserves_all_groups_and_failure(self):
        names = {"starfront_angle_entrance_test", "starfront_angle_rear_mobile", "starfront_angle_controls_mobile"}
        self.assertTrue(names <= set(SUITES["mobile"]))
        self.assertEqual(names.intersection(COMPATIBILITY), {"starfront_angle_entrance_test"})
        self.assertNotIn("--split-angle", command("godot", Path("."), "gl_compatibility", "starfront_angle_entrance_test"))

        def run(args, log, timeout, completion_pattern):
            self.assertEqual(timeout, 240)
            self.assertEqual("--split-angle" in args, log.stem == "starfront_angle_entrance_test")
            self.assertEqual(completion_pattern, r"\b0 failures\b")
            log.write_text("fixture")
            status = "failed" if log.stem == "starfront_angle_rear_mobile" else "passed"
            return dict(name=log.stem, status=status, seconds=1, log=str(log))

        with tempfile.TemporaryDirectory() as directory, patch("run_rendered_regressions.run_process", run):
            with patch("builtins.print"):
                self.assertEqual(main(["--skip-import", "--renderer", "mobile", "--results", directory,
                                       "--script", "starfront_angle_entrance_test"]), 1)
            summary = json.loads((Path(directory) / "summary.json").read_text())
            self.assertCountEqual([row["name"] for row in summary["runs"]], names)

    def test_starfront_presentation_budget_preserves_failure_contract(self):
        def run(args, log, timeout, completion_pattern):
            self.assertEqual(timeout, 240)
            self.assertEqual(completion_pattern, r"\b0 failures\b")
            self.assertIn("res://tests/starfront_presentation_test.gd", args)
            log.write_text("fixture timed out before completion")
            return dict(name=log.stem, status="failed", seconds=240, log=str(log))

        with tempfile.TemporaryDirectory() as directory, patch("run_rendered_regressions.run_process", run):
            with patch("builtins.print"):
                self.assertEqual(main(["--skip-import", "--renderer", "mobile", "--results", directory,
                                       "--script", "starfront_presentation_test"]), 1)
            summary = json.loads((Path(directory) / "summary.json").read_text())
            self.assertEqual([row["status"] for row in summary["runs"]], ["failed"])

    def test_liberation_budget_preserves_failure_contract(self):
        def run(args, log, timeout, completion_pattern):
            self.assertEqual(timeout, 180)
            self.assertEqual(completion_pattern, r"\b0 failures\b")
            self.assertIn("res://tests/starfront_liberation_test.gd", args)
            log.write_text("fixture timed out before completion")
            return dict(name=log.stem, status="failed", seconds=180, log=str(log))

        with tempfile.TemporaryDirectory() as directory, patch("run_rendered_regressions.run_process", run):
            with patch("builtins.print"):
                self.assertEqual(main(["--skip-import", "--renderer", "mobile", "--results", directory,
                                       "--script", "starfront_liberation_test"]), 1)
            summary = json.loads((Path(directory) / "summary.json").read_text())
            self.assertEqual([row["status"] for row in summary["runs"]], ["failed"])

    def test_guided_budget_preserves_failure_contract(self):
        def run(args, log, timeout, completion_pattern):
            self.assertEqual(timeout, 360)
            self.assertEqual(completion_pattern, r"\b0 failures\b")
            self.assertIn("res://tests/guided_expedition_test.gd", args)
            log.write_text("280 checks, 0 failures; process did not exit")
            return dict(name=log.stem, status="failed", seconds=360, log=str(log))

        with tempfile.TemporaryDirectory() as directory, patch("run_rendered_regressions.run_process", run):
            with patch("builtins.print"):
                self.assertEqual(main(["--skip-import", "--renderer", "mobile", "--results", directory,
                                       "--script", "guided_expedition_test"]), 1)
            summary = json.loads((Path(directory) / "summary.json").read_text())
            self.assertEqual([row["status"] for row in summary["runs"]], ["failed"])

    def test_gl_environment_selection_preserves_all_sizes_and_failure(self):
        names = {"battlefield_environments_test", "battlefield_environments_wide_gl",
                 "battlefield_environments_compact_gl"}
        self.assertTrue(names <= set(SUITES["gl_compatibility"]))
        self.assertFalse(names.intersection(SUITES["mobile"]))

        def run(args, log, timeout, completion_pattern):
            self.assertEqual(timeout, 120)
            self.assertEqual("--split-environments" in args, log.stem == "battlefield_environments_test")
            self.assertEqual(completion_pattern, r"\b0 failures\b")
            log.write_text("fixture")
            status = "failed" if log.stem == "battlefield_environments_wide_gl" else "passed"
            return dict(name=log.stem, status=status, seconds=1, log=str(log))

        with tempfile.TemporaryDirectory() as directory, patch("run_rendered_regressions.run_process", run):
            with patch("builtins.print"):
                self.assertEqual(main(["--skip-import", "--renderer", "gl_compatibility", "--results", directory,
                                       "--script", "battlefield_environments_test"]), 1)
            summary = json.loads((Path(directory) / "summary.json").read_text())
            self.assertCountEqual([row["name"] for row in summary["runs"]], names)

    def test_mobile_command_requests_mobile_not_compatibility(self):
        args = command("godot", Path("project"), "mobile", "star_system_render_smoke_test")
        self.assertEqual(args[args.index("--rendering-method") + 1], "mobile")
        self.assertEqual(args[args.index("--rendering-driver") + 1], "vulkan")
        self.assertIn("space_parallax_test", MOBILE)
        self.assertEqual(args[-1], "mobile")
        self.assertNotIn("--headless", args)


if __name__ == "__main__":
    unittest.main()
