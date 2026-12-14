# 11.5D · Lifecycle and export health

The rendering checkpoint landed in PR #216. This substage carries the Workbench fixes and export verification onto main at `631ad786553a0f24c351dc3071dbfe8b3f9b1b1f`, including PR #217's HUD, icon and camera changes.

## Audio and scene ownership

The original Compatibility lifecycle fixture reproduced one retained `AudioStreamMP3` and one retained `AudioStreamPlaybackMP3` at process exit. The Combat Bench created new ship-selection playback during teardown even when returning to no live host. The bench now remembers the host's track and restores it on an explicit return. Passive teardown leaves any successor soundtrack in control. Music clears its current stream following title fade-out or a losing result, and disposes both playback streams at exit. The standalone capture stops its soundtrack before retiring the Workbench and gives the engine frames to release audio resources.

The fixture rebuilds a production Board six times at seed 4702. It settles the board between iterations, disables the viewports before removal, and samples engine object counts after retirement. Both backends exited without the ObjectDB warning on the revised fixture. Verbose GL still shows engine StringName diagnostics. Other suites can still emit ObjectDB warnings, including resume and broad feedback tests. The Workbench result does not certify that every fixture is leak-free.

| Backend on the current baseline | Settled iteration 6 nodes / objects / resources | After Workbench removal | Returned texture allocation |
|---|---:|---:|---:|
| Mobile Vulkan | 2,054 / 9,383 / 1,303 | 20 nodes, 0 orphans | 204.99 MiB |
| Compatibility | 2,054 / 9,377 / 1,303 | 20 nodes, 0 orphans | 219.19 MiB |

Settled counts stayed flat through the measured rebuilds. Warm instantiation on the sixth rebuild took 128 ms on Vulkan and 122 ms on GL. The fixture still retains shared imported textures at retirement. These counters do not isolate cache lifetime or establish memory behavior for a suspended Android process. Leave the mounted strategic world and shared catalogue intact. The seeded production route and the final regression matrix supplement this local rebuild case.

## Export content

The broad presets now omit `tests/` and `tools/` on all three platforms. Docs and local capture data are already outside the runtime scan. Production-loaded scenes, dynamic catalogues, legacy previews, and the gated Developer Workbench keep their existing resource discovery. Source development builds keep access to the regression and capture scripts. The new exclusions avoid shipping compiled copies of those scripts along with their remaps.

Packed regressions invoke the same source fixtures by absolute path using the editor runner and the actual release pack. The mounted-pack runs start outside the source checkout. Startup checks resource exclusions and attribution, then exercises all six ship selections, strategic contact, encounter entry and saved expedition resume. The rendered verification of lens shaders still uses the Web PCK on each backend.

| Same-project package | Original filters | Revised filters | Saved |
|---|---:|---:|---:|
| Windows PCK | 136,699,596 B | 133,984,872 B | 2,714,724 B (1.99%) |
| Web PCK | 136,699,596 B | 133,984,872 B | 2,714,724 B (1.99%) |
| Signed Android debug APK | 192,698,107 B | 190,315,939 B | 2,382,168 B (1.24%) |

Windows and Web use the official Godot 4.7.2 release templates. Android uses the matching debug template, Temurin 17.0.16 and Build-Tools 36.1.0, with a temporary local debug signature. These are local uncompressed distribution files and do not compare directly with the earlier GitHub artifact ZIP sizes.

The exports now carry the current Exo 2 and Barlow Semi Condensed OFL files, Fertile Soil attribution, Kenney and Binbun license notices, and the retained QZForge provenance alongside the existing asset notices. Lucide's notice remains in all packs. The certification pass identified the standalone publisher grant for BeamFX and matched the bundled subset against the archive. [BeamFX provenance](../combat-vfx.md) · [Expanded VFX and provenance guide](../expanded_combat_vfx.md)

| Asset class | Locations and ownership |
|---|---|
| Production and shared presentation | `scenes/`, `scripts/`, authored `resources/presentation/`, `ships/`, `cards/`, sound, fonts, and renderer assets in `assets/`, `shaders/` and imported subsets of `third_party/`. Keep the script-loaded environment, music and ship catalogue paths in exports. |
| Quality variants and comparisons | Full and Compact panoramas, shader treatments, hull details, retained compatibility effects, and original Workbench comparison assets. These enter through existing profiles, load paths and developer gates. |
| Development and regression | `tools/` contains capture, audit and export-independent regression tools. `tests/` includes executable regressions and their fixture resources. Keep both in the source checkout. Run packed tests with an external fixture. |
| Sources, evidence and notices | Purchased source collections stay external. Repository provenance, authored asset derivative notes and captured evidence live in `third_party/` and `docs/`. Pack the specific license and attribution entries declared in the presets. |

The largest tracked runtime source files include the main starfield texture, shared spacecraft albedo inputs, environment panoramas and the existing MP3 catalogue. The import and environment bindings already select mipmapped/VRAM formats and Compact assets where authored. A texture reduction would require same-shot image review and physical memory evidence. The asset scan found a concrete packaging saving in regression and capture inputs, so the change targets those paths.

## Verification

Seven focused headless suites and the rendered Workbench test on each backend passed. The added checks cover explicit return, passive teardown after a successor starts its music, stream release, and unchanged saves. The Windows executable reached ordinary startup. The external startup fixture passed against the Windows and Web packs. Both native backends passed the packed Web lens test. Android archive inspection confirmed the omissions and bundled notices, and independent verification confirmed v2/v3 signing and the landscape manifest. Device startup and sustained Android performance require a physical device.

```text
python tools/run_presentation_baseline.py --godot <godot> --results test-results/stage11-5/lifecycle --case lifecycle
godot --headless --path . --export-pack Web <outside-source>/release.pck
godot --headless --main-pack <outside-source>/release.pck --script <absolute-test-path>/startup_flow_test.gd -- --playtest --verify-pack --verify-continue
```
