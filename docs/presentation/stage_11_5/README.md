# Stage 11.5 production readiness

The verified starting point is merged main at `1777cef593d0b7a56f995db65ba9f85805c25ede`, including PRs #212 and #213, the EMP capture synchronization fix and the rendered layout budget correction.

| Substage | Checkpoint |
|---|---|
| A · Audit and reproducible baseline | Twelve native captures and nine focused regressions completed on the verified main baseline. [Baseline and priorities](11_5a_baseline.md) |
| B · Architecture and CPU | Both native backends measured lower HUD refresh cost. Fifteen focused regressions passed. [Architecture and timings](11_5b_architecture.md) |
| C · Rendering and VFX | Ten paired native comparisons. Five headless and eight rendered regressions passed. [Shader decision and visual evidence](11_5c_rendering.md) |
| D · Lifecycle and assets | Workbench shutdown diagnostics, packed startup and package inventory verified. [Lifecycle and exports](11_5d_lifecycle_assets.md) |
| E · Certification | Native benchmark, exact route parity, licence and final exports verified. Regression matrix in progress. [Certification report](11_5e_certification.md) |

Preserve the production interface, save format and rendering policy across substages. The captures use isolated preference and save data. Store full logs, captures and exports under `test-results/stage11-5`. Keep compact measurement evidence in this folder. Stages A and B landed in PR #214 and Stage C landed in PR #216. The certification branch starts after the HUD work from PR #217, at `631ad786553a0f24c351dc3071dbfe8b3f9b1b1f`.
