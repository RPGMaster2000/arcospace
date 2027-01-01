# GDC Planetary Assault sound effects

The GDC ground bank is standard when installed, independent of space combat. Developer Access A/B controls are optional and default on. Missing or invalid takes fall back to stock or remain silent for supplemental cues. No source WAVs or selected Ogg takes are committed.

## Cue ownership

| Presentation moment | Sound direction |
| --- | --- |
| Simultaneous lane volley | A small family of weighty laser blasts, once per active lane's actual fire. |
| Committed orbital attack | Existing delivery timing is retained, but all profiles use a restrained laser/blast palette; launch runs with the existing tracer. |
| Committed damage | Dark bass and broad cinematic impacts; stronger explosions for larger actual HP loss. No glass, dropped bars, barrels, metal plates, bouncing rubble or robotic footsteps. |
| Checkpoint or formation destroyed | Enemy checkpoint animation owns its explosion; no duplicate explosion from the lethal delta. Allied loss has its own medium destruction report. |
| Correction/support | Mechanical field repair, armor replenishment, reinforcement arrival, status, extra action. Quiet reserve/production confirmation or loss, using distinct existing positive and negative UI takes. |
| Progress and bookends | Short machinery as the formation advances, a clear capture or lane loss, a separate victory/defeat/withdrawal cue and restrained arrival accent. |

The sound choices are cosmetic, not gameplay decisions. They use actual committed values and existing reveal/impact/checkpoint timings, never predictive damage or secret actions. Ground-specific event identities prevent cross-bank cooldowns. Both banks share the existing twelve-voice Sfx pool, independent cosmetic RNG, one-shot duration/bytes caps, scoped teardown and volume. Switching off ground in Developer Access stops only ground voices; relocking restores standard sound. A restart clears ground tails.

The final first-pass ground palette uses the pinned 39-take archive from the existing private GDC collection. The owner heard a dropped metal bar; the previous mapping included a rebar drop, plus several other object-specific impacts and mismatched firing cues. These are no longer in the ground combat palette. Routine movement and support retain their separate, quieter mechanical feedback. All four preview banks receive the same bounded short-event loudness matching pass; see [interaction SFX](interaction_sfx.md). After playtesting, ground victory uses the existing 19-049 confirmation at a lower gain (also attenuates the stock fallback); the former 17-112 fanfare remains unused in the pinned archive. The liberation reward receipt plays only its own quiet Starfront confirmation, not the generic stock loot reveal layered over it. The ground victory stock fallback is also a quiet selection cue.

## Private install and verification

1. Obtain the owner's authorized ground overlay from the private asset library. Extract directly into the Godot project root (not a nested ZIP folder); it creates `private/ground_sfx/.gdignore` and numbered Ogg files. Keep the marker and all sources out of Git; normal exports package only approved mapped takes.
2. A private internal device may use `user://ground_sfx/` instead; installed project/PCK audio takes precedence. Restart after installing files.
3. Rebuild locally from authorized original catalogues and WAVs with `python tools/prepare_ground_sfx.py PATH_TO_PRIVATE_INPUT`, with the existing v2 space bank installed. It preserves the space recordings, verifies sources and writes the private provenance ledger. The public bank definitions are `scripts/audio/ground_bank.gd`.
4. Run `tests/gdc_ground_sfx_test.gd` with and without `-- --require-private` on a clean test profile, plus `gdc_space_sfx_test.gd`, `settings_menu_test.gd`, and `planetary_prototype_test.gd`. The real Planetary Assault fixture plays a card through its committed checkpoint, checks ground-specific voices and teardown, and uses stock stand-ins in public CI.

Normal play uses the standard bank without developer access. No claims of physical Android performance or listening sign-off.
