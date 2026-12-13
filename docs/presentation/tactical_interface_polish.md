# Stage 09C — Typography, tactical UI and shield identity

The Stage 09C baseline is merged Stage 09B at `ceda9f8`. The reference guided the larger italic ship names, higher-contrast resource telemetry, compact unboxed defense information and the hand's receding upper edge. The reference's footer treatment informed composition. Discard Mode remains the production recovery path. [ARCOspace render target](https://drive.google.com/file/d/1_x44I_CljDzRJcK9FNgAQBdk8LxpcRsm/view)

## Tactical composition

- The tactical type roles use authored Exo 2 ExtraBold Italic for identity, Bold Italic for the turn banner, upright Bold with tabular figures for telemetry, and ExtraBold for costs. Barlow Semi Condensed Bold and SemiBold cover held-card headings and copy. UI fonts retain the existing fallback stack. The reference-based comparison in the Lab offers Barlow or Exo card headings, plus the full Stage 09B treatment.
- The ship subtitles now appear in their existing tactical drawers. The corner gradients are separate native canvas layers behind the foreground labels and icons. They fade from the actual window corners. The brighter resource text and its own outline remain visible in planetary and dark scenes.
- Boons has a permanent position in the lower-left dock. The muted empty state explains how Major Boons are acquired. Owned Boons opens the tactical drawer and uses its existing Overdrive controls. A ready Overdrive highlights the icon. Payment, activation checks and turn progression remain with the existing combat owners.
- The existing hand uses larger Barlow copy, compact family artwork, consistent insets and a full content area when resting. The shared renderer still uses the original full description and inspection paths. Discard Mode retains the real refund and is flat while choosing an action.
- The 8° resting lean is a native canvas vertex projection about each card's lower edge. The same inverse projection maps the local pointer or touch back to the face. The existing card decision layer remains flat. Reduced Motion also uses flat cards. The implementation uses each card's existing canvas commands and glyph atlases. [Godot canvas shader coordinate spaces](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/canvas_item_shader.html)
- The integrated Hull and Shield layout is about 25–30% shorter than the Stage 09B layout before considering removal of much of the backing. The compact strip fits the values beside each other with the Hull segments underneath. Both preserve the original meter movement and shield numbers. Leader lines route from the outside edge, retire on invalid anchors and continue tracking the hull while the labels keep their stable slots. Cinematic Drift retains the existing speed, phase, settings and scripted-camera ownership.

## Shield identity authoring

`ShieldIdentity` consumes an existing fitted shield surface and an array of local module transforms. It has no dependency on combat rules. A host supplies the online state through `set_operational()` and may call `contact()` and `restoration()` from its existing event pipeline. Ship scenes can place `ShieldEmitter*` markers below `Body` to author the orientation, position and scale. The standard ship fallback seats the two housings on the local hull geometry. Their mesh batches never enter the stored hull mesh list or shield-fitting inputs.

The emitted blue and red signals use shared module geometry with a material per host and no extra lights. The online sweep runs for 0.91 seconds on an eight-second cadence with staggered ship phases. It uses a narrow band and an echo inside the fitted shield envelope, only while the operational sweep is active. Weapon impacts and the existing full restoration/collapse own their established effects. Zero Shields stops the sweep and changes the LED to a restrained red warning. Under Reduced Motion the two output states use steady light levels.

In the Presentation Lab use **Combat Bench → Interface** for combined HUD, typography, compact callout, padding and lean auditions. Select the **Shields** controls in the standalone Lab to preview emitters, operational and depleted states, restoration, contact, cadence, color and mounting height. These hosts apply local settings to their previews.

## Asset provenance

- The Drive archive `Barlow,Barlow_Semi_Condensed,Chakra_Petch,Exo_2,Oxanium.zip` in Unsorted was retrieved with SHA-256 `7f2b101024856a3e191277cdb39d7abba9f0180fc261c34611d04613a37ac9f2`. The imported Exo 2 and Barlow Semi Condensed faces are the original static TTFs. Their creators' original notices are packaged alongside the fonts. Chakra Petch, Oxanium and regular Barlow were present with OFL notices and remain in the source archive. [Drive font archive](https://drive.google.com/file/d/1T29adXPbpX27Jz3J8XdrFEsF9-_UCGcY/view) · [Exo 2 notice](../../assets/fonts/ui/tactical/Exo_2/OFL.txt) · [Barlow notice](../../assets/fonts/ui/tactical/Barlow_Semi_Condensed/OFL.txt)
- The retrieved Designersoup archive had SHA-256 `084fc794c6689fcff5c6fd46aa52cee8d7fa0711a3dbdf007981a89a17b637c5`. It supplied detailed vent covers and machinery in FBX. The smaller Fertile Soil fuselage section provided the needed mechanical housing with 136 triangles and a two-material OBJ. Designs remain compatible with richer components in a future fleet pass. [Designersoup CC BY 4.0 kit](https://designersoup.itch.io/free-kitbash-parts) · [Selected housing and CC0 provenance](../../third_party/fertile_soil_shield/ATTRIBUTION.md)
- Aureline's giant retains the archived band texture. Its material angles the incoming sunlight behind the planet for a crescent with a dim blue limb. The new terminator parameters are specific to its material. Spacecraft key lights retain their authored intensity and positions.

## Native comparisons

The original screenshots were captured on merged Stage 09B before the production edits. Endeavour versus Rustjack uses Aureline Orbit and Callisto versus Marauder uses Tarantula Reach. Both fixtures use seed 4702. The bright-planet Stage 09C frame restores the original material parameters in the capture harness so header readability can be compared under identical illumination. The compact landscape comparison uses a 686×384 desktop window.

| Comparison | Evidence |
|---|---|
| Old HUD, revised HUD under matching bright light and the final crescent | [Aureline lighting and HUD](stage09c_evidence/planet-compare.webp) |
| Dark nebula, ultrawide and mobile landscape | [Matched native layouts](stage09c_evidence/layout-compare.webp) |
| Barlow vs Exo headings and integrated vs compact telemetry | [Native typography auditions](stage09c_evidence/typography-and-callouts.webp) |
| Long card, selection, discard, EMP, empty and owned Boons | [Interaction states](stage09c_evidence/interface-states.webp) |
| Sweep, depleted and restored shields and reactive contact | [Native shield states](stage09c_evidence/shield-states.webp) |
| Operative blue, depleted red and blue restoration on Endeavour's housing | [Native hull detail crops](stage09c_evidence/shield-housings-detail.webp) |
| Interface Lab | [Native workbench](stage09c_evidence/interface-workbench.webp) |
| Drift, card selection, close view of shield states and camera restoration | [Native recording](stage09c_evidence/drift-and-shields.mp4) |

Barlow Semi Condensed is the production choice for card headings. At ordinary battle size, its condensed letterforms hold more of long titles on one line and leave clearer space for costs. Upright Exo makes the changing digits feel consistent with the italic header. The corner gradients read most clearly where the bright planet crosses the enemy lane. Modules are small and ship-local. Their operational color reads best in closer shots, with the brief shield sweep providing the larger cue.

## Performance and validation

Matched Godot 4.7.2 runs used Windows, an RTX 3080, the production Confrontation camera, the same crescent and 2.0× 3D sampling. Each condition sampled 48 frames. The worksheet records both passes of the ABBA toggle plus a forced single-ship sweep. GPU timings are for the battle SubViewport. Texture memory is the engine-wide reported value after warming both treatments.

| Renderer and window | Median GPU time, 09B → 09C → sweep | Frame p95, 09B → 09C → sweep |
|---|---:|---:|
| Mobile Vulkan, 1280×720 | 0.214 → 0.215 → 0.218 ms | 45.42 → 45.30 → 45.52 ms |
| Mobile Vulkan, 2560×1080 | 0.298 → 0.299 → 0.305 ms | 45.66 → 45.22 → 45.23 ms |
| Compatibility GL, 1280×720 | 1.603 → 1.833 → 1.702 ms | 16.70 → 16.70 → 16.73 ms |
| Compatibility GL, 2560×1080 | 1.700 → 1.754 → 1.762 ms | 16.69 → 16.69 → 16.69 ms |

The housing passes increase visible 3D draws, with about four to seven added draws in the sampled settled scenes. The active sweep may add another draw. Window frame pacing on this host varied substantially under Vulkan. These timings characterize this desktop fixture. Physical Android frame time, cutouts and touch, along with browser gameplay, remain open. [Vulkan samples](stage09c_evidence/benchmark-mobile.csv) · [Compatibility samples](stage09c_evidence/benchmark-gl_compatibility.csv)

The tactical regression fixture checks the authored type roles, header render order, persistent Boons states, projective hit bounds, selection restoration, shield emissions and containment, reduced motion and combat snapshot parity. The existing camera, shield-fit, shatter, card catalog and gameplay suites retain their assertion and process-exit gates.

## Reproduce the comparisons

The existing convergence capture harness takes an absolute output directory. With `revised --planet` it uses Endeavour versus Rustjack. Add `--bright` to restore the baseline planet material, `--stage09b` to compare the previous HUD, `--exo-titles` to swap the card headings, or `--strip` to select the alternate telemetry layout.

```powershell
godot --rendering-method mobile --rendering-driver vulkan --audio-driver Dummy --script res://tools/capture_interface_convergence.gd -- C:/captures/stage09c revised --planet --polish-benchmark
godot --rendering-method mobile --rendering-driver vulkan --audio-driver Dummy --write-movie C:/captures/stage09c.avi --fixed-fps 30 --script res://tools/capture_interface_convergence.gd -- C:/captures/stage09c revised --planet --polish-motion
```
