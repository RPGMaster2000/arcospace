# External playtest builds

## Build and distribute

Use Godot 4.7.2 and its matching export templates. Settings shows the build identifier above the exit actions. Update `application/config/version` in `project.godot` and the Android preset's `version/name` together for each distributed build. Increment the Android version code for updates.

| Platform | Build | Distribute |
| --- | --- | --- |
| Windows x64 | Export **Windows Desktop** with `godot --headless --path . --export-release "Windows Desktop" build/windows/Arcospace.exe`. | Archive the entire output folder. Keep `Arcospace.exe` and its PCK together. |
| Android | Set the JDK and Android SDK paths in Godot. Export **Android** as a signed APK. The repository's Android workflow builds a signed debug APK for CI. | Share the APK with testers. Use a consistent signing key for updates to an existing installation. |

Create the output directory before exporting. Keep Custom Features empty on both distribution presets. The stock Windows and Android presets produce the playtest interface, including when Android uses debug signing.

For an internal build, duplicate the appropriate preset and add the custom feature `arcospace_dev` in Godot's Export → Features tab. Give the duplicate its own output path. On Android, use a distinct application ID if you want both installed on one device. The editor also enables developer tools. Add `-- --playtest` on a source run to verify the clean interface. Developer Testing starts a temporary session with its own launch options and exits without touching the normal saved expedition.

## Start and give feedback

From ship selection, choose **Begin Expedition**. If a run exists, **Continue Expedition** resumes it and **New Expedition** asks before replacing it. Open **Starting Deck** to browse a ship's cards, and use **Reference** on the map or from the battle menu when you need a rule.

Start with Starfront Defense. Intercept attackers before they reach the Homeworld, stop the mothership and clear the remaining threats. Use FTL when available. In Warzone, support allied fleets and capture supplied territory to unlock the final objective.

When reporting a problem, include the build identifier from Settings, your device and operating system, the ship and system you were playing, and the last action you took. A screenshot or a short recording helps when the issue involves touch or layout. Describe both what you expected and what happened.

## Player-facing cleanup

| Change | Outcome |
| --- | --- |
| Hidden in playtest builds | Developer Testing, One-Hit Kill, forced systems/ranks/factions/seeds/formations/geography/convoy settings, experimental lens controls and PoI diagnostic roll logging. |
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

Additional playtest views show the [compact PoI inspection](images/playtest/after-poi-compact.webp) the [same PoI on software Mobile Vulkan](images/playtest/mobile-poi-compact.webp), and [Warzone status after the Homeworld transition](images/playtest/after-warzone-wide.webp).
