# External playtest builds

## Browser playtest

Share the dedicated browser build at https://rpgmaster2000.github.io/arcospace/playtest/ after its first successful deployment. The existing https://rpgmaster2000.github.io/arcospace/ address continues to follow main.

The web workflow exports both channels in isolated jobs and publishes one Pages artifact, with the frozen build in the playtest subdirectory. The playtest source is pinned to commit `0eb485a8b4996f626333c4042a3c26de164bac3f` (Phase 2A, playtest.2). This source also has a successful Android APK workflow (run 46896340906). Rebuilding the development site does not advance the playtest source. Settings identifies the source revision of each export.

To release a new browser playtest deliberately, update the playtest matrix source SHA (and its Godot version if needed) in `.github/workflows/web.yml` through a reviewed pull request. Build both exports, verify the browser entry points, and distribute the APK from the same source revision. Pull-request runs build and package but do not deploy. A push to main deploys both channels together. The playtest URL is public, not a private or access-controlled testing site. Browser progress is local to the browser; it is not synchronized with an installed APK.

## Build and distribute

Use Godot 4.7.2 and its matching export templates. The current build is `0.1.0-playtest.2`. Settings shows the version, platform and source revision when one is stamped. Update `application/config/version` in `project.godot` and the Android preset's `version/name` together for each distributed build. Set `application/config/playtest_revision` to a short source commit for local builds. CI stamps it automatically and uses the Android workflow run number for the APK version code.

| Platform | Build | Distribute |
| --- | --- | --- |
| Windows x64 | Export **Windows Desktop** with `godot --headless --path . --export-release "Windows Desktop" build/windows/Arcospace.exe`. | Use the **Windows playtest export** artifact or archive the local output folder. keep the executable and PCK together. |
| Android | Set the JDK and Android SDK paths in Godot. Export **Android** as a signed APK. The **Build Android debug APK** workflow can build and verify a signed APK from the chosen branch. | Share the APK with testers. Use a consistent signing key for updates to an existing installation. |

The Windows workflow starts and exits the actual release executable headlessly. It then uses the pinned Windows Godot editor to run scripted New Expedition and Continue checks against the release PCK. The Android workflow checks the signed APK and reads its binary manifest for the package and landscape orientation. Install and exercise the APK on a physical device before distribution.

Create the output directory before exporting. Keep Custom Features empty on both distribution presets. The stock Windows and Android presets produce the playtest interface, including when Android uses debug signing.

### Internal developer access

Open the small **Developer Access** control in the Settings footer and enter the four-digit PIN using the keypad or keyboard. Configure the PIN in `scripts/build_profile.gd` under `DEVELOPER_PIN`. The current default is `0427`. Keep it as a string to preserve leading zeroes. This local prompt prevents accidental access.

Developer access is session-only. Choose **Lock Developer Settings** to relock immediately. All standard exports (Web, Android and Windows) start with developer tools locked; use the PIN to unlock them for the current session. Editor runs retain their development defaults; launch with `-- --playtest` to exercise the locked interface from source. This respects the local fleet unlock, Skip Tutorials and guided progress. Use an isolated profile for a fresh run. See the [vertical slice audit](starfront_playtest_audit.md) for reproduction steps and device checks. Custom exports explicitly tagged `arcospace_dev` retain their opt-in behavior. **Developer Testing** creates a temporary expedition separate from normal saves.

**Resource Overdrive** starts disabled on every launch. Enable it explicitly in unlocked Settings. Relocking resets the toggle and removes access in active combat. One-Hit Kill remains available in developer expeditions only.

Locked Settings shows audio, battle effects, Skip cinematics, Interface Motion, Card Interaction and Skip Tutorials. Experimental visual tuning, alternate assets, timing and choreography controls, grade lab and diagnostics remain available only under Developer adjustments after unlock. The stored preferences are not reset by hiding the controls. Title Credits opens the original attribution and source links; Copy Feedback is accessible on the title as well (build/platform only until in an expedition).

## Start and give feedback

From ship selection, choose **Begin Expedition**. If a run exists, **Continue Expedition** resumes it and **New Expedition** asks before replacing it. Open **Starting Deck** to browse a ship's cards, and use **Reference** on the map or from the battle menu when you need a rule.

Current main starts with Starfront Defense. Protect Homeworld integrity. Liberating occupied planets is optional and stops launches from those planets. Neutralize the mothership to stop all launches. Clear surviving fighters and missiles, then resolve pending choices, including paid Random Arsenal offers at the Trading Outpost. See [Starfront liberation](starfront_liberation.md) for the updated rules. The separately pinned browser build retains its original rules. Use FTL when available to conclude the public playtest with a completion screen. Return to Title preserves the completed expedition; Continue shows the ending again. Developer-unlocked runs can continue to Warzone, and older saves already beyond Starfront retain their previous campaign path. The earlier System 2 milestone still serves those runs.

Use **Settings → Copy Feedback** to copy the build, platform, ship, current system and expedition seed. Add your device model and the action or steps that led to the issue. A screenshot or a short recording helps when the issue involves touch or layout. Describe both what you expected and what happened.

## Player-facing cleanup

| Change | Outcome |
| --- | --- |
| Locked for players | Developer Testing, One-Hit Kill, forced generation options, experimental lens controls and PoI diagnostic roll logging. Resource Overdrive also requires its separate opt-in. |
| Removed from default surfaces | Empty status and battle drawer sections, repeated faction and raw movement reports, developer notices on the title settings, and redundant reward instructions. |
| Accessible on demand | Military formations and local conditions under **Threats and Conditions**, enemy special cards through **Enemy abilities**, topic-based help through **Game Reference**, and ship cards through **Starting Deck**. |
| Retained | Standalone prototypes and Exploration test launch for development, legacy Exploration save loading, existing checkpoint handling, Android presentation settings, and the Tactical Archive. |
| Deferred | A guided tutorial, gameplay and economy tuning, and removal of legacy assets or tooling. |

The opening Starfront status leads with the Homeworld objective and live arrival estimates. The main Reference screen now links directly to individual topics. PoI action cards group the actual reward, chance where applicable, price, time and lock reason. Actual card effects, chances and transaction rules remain authoritative in their existing systems.

### Copy examples

| Before | Playtest |
| --- | --- |
| “Starting a new expedition will permanently abandon your current run.” | “Replace your saved expedition? You will lose its progress.” |
| “Keep both rewards. Select either card to inspect it; confirmation awards both.” | “Both cards are included. A full deck requires replacements.” |
| “Updated expedition: FTL Access replaces charging; a safe access route is available. Travel interception cooldown is preserved conservatively.” | “Your saved expedition was updated. Find the FTL access objective on the map.” |

## Visual review

The status comparisons use the same opening system (seed 777) and Godot 4.7.2's GL Compatibility renderer. The original renders were captured from `359638e` prior to the starter-card and window-fade updates. The playtest renders include both merged updates. Compact landscape is a viewport simulation. A physical Android pass should verify cutout handling, tap targets, readability and performance.

| View | Before | After |
| --- | --- | --- |
| Opening system status, 1280 × 720 | [Report](images/playtest/before-status-desktop.webp) | [Objectives and threats](images/playtest/after-status-desktop.webp) |
| Opening system status, 1680 × 720 | [Report](images/playtest/before-status-wide.webp) | [Objectives and threats](images/playtest/after-status-wide.webp) |
| Game Reference, 960 × 540 | [Full text](images/playtest/before-reference-compact.webp) | [Topic index](images/playtest/after-reference-compact.webp) |
| Title settings, 1280 × 720 | [Previous settings](images/playtest/before-settings.webp) | [Playtest settings](images/playtest/after-settings.webp) |

Additional first-pass views show the [compact PoI inspection](images/playtest/after-poi-compact.webp), the [same PoI on software Mobile Vulkan](images/playtest/mobile-poi-compact.webp), and [Warzone status after the Homeworld transition](images/playtest/after-warzone-wide.webp).

### Playtest II screenshots

| View | Capture |
| --- | --- |
| Developer PIN, compact 686 × 384 | [Masked entry and numeric keypad](images/playtest-ii/developer-pin-686.webp) |
| Outpost, 960 × 540 | [Max Repair and purchase preview](images/playtest-ii/max-repair-960.webp) |
| Warzone milestone, 1280 × 720 | [Continue or Save & Quit](images/playtest-ii/playtest-milestone-1280.webp) |
| Battle introduction, 1920 × 1080 | [Centered enemy caption](images/playtest-ii/enemy-caption-1920.webp) |
| Battle introduction, 2560 × 1080 | [Ultrawide caption with simulated asymmetric safe-area insets](images/playtest-ii/enemy-caption-2560.webp) |

## Playtest II behavior and verification

- **Outpost interaction** — Trading Outpost created its own purchase confirmation, while the map gate only knew about the shared PoI confirmation. The slider could start a map orbit because the map sees pointer events before GUI delivery. The gate now includes the outpost modal. UI-owned pointers stay with the UI until release, even if the pointer leaves the control or the modal closes. Losing application focus clears stale gestures.
- **Map entry** — New marker Controls started visible, and the existing visibility rules ran only in the map's frame update. The map can be paused while the entry fade still renders, which exposed those unchecked labels. Markers now start hidden and the introduction synchronously clears existing labels. Ordinary projection, visibility and prioritization resume after the introduction.
- **Campaign and saves** — New Warzone sectors choose from 48 deterministic names without drawing from gameplay RNG. The committed name lives in the existing save field. The System 2 notice appears at departure or when loading a completed System 2 save with a pending acknowledgement. Continue saves the acknowledgement before the FTL transition. Older saves can load without the new optional flag.
- **First battle** — **Combat Basics** is available from the opening enemy briefing. It explains production, card actions, discards, Shields and victory. The same topic remains available in Game Reference.
- **Back and Escape** — Android Back uses the Escape input path so the active modal gets the first chance to close. Mandatory rewards and the milestone require their stated actions. Max Repair uses the station's authoritative limit and leaves the purchase pending until Confirm. Full Hull still allows the existing plating purchase.

### Distribution checklist

1. Confirm the build identifier and commit match the artifacts. Keep the standard export presets untagged.
2. Launch from a fresh install and verify that developer options begin locked. Check New Expedition, Continue and Quit.
3. On a physical Android device, check landscape, cutouts, card inspection and scrolling, slider drag and system Back. Check both tap and hold paths.
4. Finish Starfront in a locked build, use FTL, verify the ending and Continue after returning to title. In developer mode, verify the normal transition to Warzone. Older System 2 saves retain their milestone behavior.
5. Give testers the short feedback instructions above. Share signed APK updates with the same signing key.
