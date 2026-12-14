# 11.5C · Rendering and VFX

The rendering comparison starts at `cd6bed0509c8cabd75cdbbf6c26cb042c77cb621`, the merge of PR #214. The preceding baseline measured the Low Telephoto cost of angular detail at 0.119 ms of Mobile Vulkan viewport GPU time on an RTX 3080. Resting shield fields added a further 0.009 ms. The shader was the first target.

The panorama shader now skips star placement and shading for cells whose energy is below the existing minimum brightness. Both the star core and its halo contribute zero in those cells. The branch preserves their distribution, colour, anti-aliasing, opacity and camera-relative coverage. Dust, haze and panorama grading use the original sampling. The change needs no new texture, shader variant, material, draw or viewport.

## Same-process comparison

The existing spacecraft Workbench fixture accepts a saved reference shader. It copies the production shader parameters to a separate material, freezes model motion and samples each camera in baseline, revised, revised, baseline order. Each pass warms up for 36 frames and samples 120. The comparison runs in the standard Endeavour versus Marauder encounter at seed 4702. The Aureline case uses the existing wider Titania/Sentinel fixture. Match each row within its renderer, environment, camera and profile. The time is scoped to the measured battlefield viewport.

```powershell
git show cd6bed0:shaders/battle_space_sky.gdshader | Set-Content -Encoding utf8 test-results/stage11-5/reference.gdshader
python tools/run_presentation_baseline.py --godot <godot> --results test-results/stage11-5/sky `
  --case battle --case compact --case orbit --case veil --case belt `
  --sky-reference test-results/stage11-5/reference.gdshader
```

See the baseline for hardware, pacing and renderer notes. The native screenshots show the production UI and battlefield. Small frame-to-frame differences can come from timed ship lights, shield accents and image compression.

| Backend and scene | Classic | Low Telephoto | Close Pursuit |
|---|---:|---:|---:|
| Mobile, Tarantula Full | 0.264 → 0.240 | 0.276 → 0.255 | 0.270 → 0.248 |
| Mobile, Tarantula Compact | 0.140 → 0.128 | 0.148 → 0.136 | 0.143 → 0.132 |
| Mobile, Aureline Full | 0.323 → 0.344 | 0.368 → 0.341 | 0.346 → 0.347 |
| Mobile, Iris Veil Full | 0.258 → 0.233 | 0.269 → 0.247 | 0.262 → 0.240 |
| Mobile, Umber Belt Full | 0.262 → 0.241 | 0.269 → 0.249 | 0.265 → 0.244 |
| Compatibility, Tarantula Full | 1.477 → 1.457 | 1.484 → 1.491 | 1.447 → 1.481 |
| Compatibility, Tarantula Compact | 1.492 → 1.480 | 1.552 → 1.551 | 1.557 → 1.592 |
| Compatibility, Aureline Full | 1.586 → 1.585 | 1.649 → 1.674 | 1.612 → 1.550 |
| Compatibility, Iris Veil Full | 1.471 → 1.480 | 1.461 → 1.496 | 1.489 → 1.481 |
| Compatibility, Umber Belt Full | 1.509 → 1.483 | 1.506 → 1.470 | 1.574 → 1.498 |

Values are the median of two per-pass median viewport GPU readings in milliseconds. Vulkan Tarantula Low Telephoto saved 0.021 ms or 7.6% of measured viewport GPU time. Aureline Classic cost 0.021 ms more, while its Telephoto view saved 0.027 ms. Compatibility timings varied in both directions. The result supports keeping the shared shader given the repeatable benefit in most sampled Vulkan poses. No overall FPS or physical Android gain is established. Tarantula Low Telephoto Mobile frame median/p95/p99 shifted from 2.45/46.02/46.24 ms to 3.54/45.89/46.32 ms despite the improved viewport counter. Its Compatibility p95 remained 16.69 ms. Draws, visible primitives and texture allocation were flat in the paired Tarantula tests.

All ten comparison processes completed. The retained evidence includes the [native Full Telephoto baseline](rendering/telephoto-baseline.webp), [revised native frame](rendering/telephoto-revised.webp) and [the paired measurements for every scenario](rendering/paired_samples.jsonl). Visual review preserves stellar detail in the close shots and the original nebula, planetary and shield composition.

Five focused headless suites and eight rendered runs passed. The rendered checks cover beam depth, battlefield depth, the battlefield console and the weapon profiles on each backend. Some processes still report the baseline ObjectDB shutdown warning. Stage D investigates that diagnostic.

## Other measured costs and retained paths

- The retained shield fields have two visible draws in the Full fixture and no new pass. Fitting and active contact are separate. Changing their appearance would have little impact on the measured bottleneck.
- The Stage 10B adapters already share primitive meshes, cap layered salvo effects and use local lifetimes. They retain the extracted QZForge projectile, lighting and impact layers, Binbun variants and Kenney assets documented in the [Stage 10B guide](../expanded_combat_vfx.md). The existing evidence establishes no allocation penalty large enough to warrant retaining scene-local pools.
- A repeated console redraw also rebuilds static rails. Moving those draws into a new canvas child would add a persistent item. The baseline does not isolate a console redraw cost. The retained redraw throttling and orbit controls keep their current behavior.
- Dense Warzone remains the strongest strategic candidate. Separate visual paths interpolate fleets and engagement lines each frame. Retain the mounted-world policy and visible selection/ownership information until another paired fixture isolates draw versus preparation cost. Test batching on static segments first.
- Keep the brightness-selective glow toggle and independent Compact profile. The baseline reports glow separately. Applying global material or overdraw reductions here would change the controlled shader comparison.
