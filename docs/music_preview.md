# Owner soundtrack preview

The optional audition is off by default. Unlock Developer Access, then select **Licensed Soundtrack Preview**. This changes music only, independently of the four SFX previews and existing Music Volume/mute. Relocking or disabling releases private streams immediately. All eight former placeholder recordings have been removed from the current source tree. If preview access is locked, disabled or no valid private file exists for the current context, the music player remains silent while retaining the logical scene cue.

Extract the owner-only ZIP into the project directory containing `project.godot`, preserving `private/music_preview/.gdignore`. For private local exported tests, the same files may be installed under the app's `user://music_preview/` data directory. This is not a distributable asset pack. The private project path is ignored by Git and explicitly excluded from the existing public export presets. Do not copy any preview files into public CI, caches, artifacts or Git. A release must have separately cleared music rights and explicit approved packaging.

| Context | Private take(s), in rotation |
| --- | --- |
| Title and drydock | Alkakrab Sci-Fi 1 (same uninterrupted loop) |
| Starfront | Alkakrab Sci-Fi 2, 3, 8; Torone Exploration 3 |
| Space battle | Torone Action 1, 2 |
| Ground battle | Zhanko Rescue Mission (Orchestra & Synth) |
| Mothership | Torone SciFi boss loop (owner audition pending separate license confirmation) |

Command Center, PoI and ordinary map menus retain the map music. The title music continues uninterrupted through the camera transition, ship selection and drydock launch until the existing Starfront handoff. Title and ship selection retain separate logical cues and share the title preview context, including direct drydock entry. Victory/defeat retain their logical cue and timing, but play no music pending cleared replacements. The ground score has a natural ending and replays after it finishes; Title and the boss track use their authored loops. Map and space combat use a no-immediate-repeat sequential rotation, with 1.6-second equal-power fades near the end. The last successfully played Starfront take is saved in local music preferences so the next load continues the rotation even after restarting the application. Opening ordinary map menus does not restart playback. Existing scene handoffs, result timing, Music bus, pause and mute stay in place. No third voice, persistent audio cache, downloaded content, or simulation RNG is introduced. Each private file is validated as a bounded Ogg Vorbis stream before use.

Owner-installed recordings were derived from the supplied source files with gain-only level matching (target -17 LUFS, capped for true peak) and Vorbis re-encoding. The actual measured output is -20.83 to -17.05 LUFS, no true peak over -2.14 dBTP. Source lineage, checksums and measured values accompany the private ZIP. The authored musical contents and lengths were preserved; no external tracks or generated music were added. Human speaker/phone listening remains necessary.

- [Alkakrab pack](https://alkakrab.itch.io/free-sci-fi-game-music-pack): commercial game use stated by creator; "Music by alkakrab"; retain the original in-pack PDF before distribution.
- [Torone six-loop pack](https://torone.itch.io/music-loops-pack-2-sci-fi): Chris "Torone" CB, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/); modifications are gain changes and Vorbis re-encoding.
- [Zhanko Rescue Mission](https://zhankoepic.itch.io/epic-battle-music-pack-customizable-stems-for-game-devs): author states royalty-free commercial use; retain provenance/terms. Full MP3 used, not the separate authored loop.
- [Torone separate boss track](https://torone.itch.io/music-loops-scifi-boss-fight): name-your-price listing does not explicitly identify license. Private owner audition only until the creator terms are confirmed.

## Verification

Run the existing music, settings, victory, ground prototype and Starfront handoff regressions. `tests/music_preview_test.gd` stages a tiny **silent** test Ogg under isolated user storage and exercises context selection, map rotation, crossfade, mute, real Settings access, relock, corrupt/missing file silence and logical result cues. The same test with `-- --installed-music-preview` validates the actual locally installed owner bank for the first portion of the test; no licensed recording is present in public CI.

Physical-device checklist: fresh title through drydock, map uninterrupted through menus, multiple space contacts, actual mothership, Planetary Assault, victory/defeat, music slider and four independent SFX toggles. Listen to the rotation joins, speaker clarity and relative mix; technical decoding and loudness measurements are not a subjective listening sign-off.
