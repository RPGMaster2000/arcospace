# Stage 11.5 production readiness

The verified starting point is merged main at `1777cef593d0b7a56f995db65ba9f85805c25ede`, including PRs #212 and #213, the EMP capture synchronization fix and the rendered layout budget correction.

| Substage | Checkpoint |
|---|---|
| A · Audit and reproducible baseline | Twelve native captures and nine focused regressions completed on the verified main baseline. [Baseline and priorities](11_5a_baseline.md) |
| B · Architecture and CPU | Both native backends measured lower HUD refresh cost. Fifteen focused regressions passed. [Architecture and timings](11_5b_architecture.md) |
| C · Rendering and VFX | Next. Start with the same-process angular-detail ablation. Keep a shader change only if matched close-up captures and timings justify it. |
| D · Lifecycle and assets | Pending verified C. Use the scene retirement samples and identify the shutdown object types. |
| E · Certification | Pending verified D. Repeat the recorded baseline and compare suite and export results. |

Preserve the production interface, save format and rendering policy across substages. The captures use isolated preference and save data. Store full logs, captures and exports under `test-results/stage11-5`. Keep compact measurement evidence in this folder. The dedicated branch is `codex/stage-11-5`.
