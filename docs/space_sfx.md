# GDC Space Combat SFX

**Developer Testing → Settings → GDC Space Combat SFX** enables a local experiment. The default is off. The developer lock overrides a saved preference. A release or public checkout needs no files, network access, extra buses or new audio nodes. A missing primary uses the current event, including Qvantor if separately requested. A missing optional layer is silent. Throttling never retries through another bank.

## Review and provenance

- [Cards](space_sfx_cards.csv) covers the registered library, the enemy counterbattery and the three experimental Titania cards. Each row unions base, upgrade and conditional branches. Trap launches include ordered reactions and the legacy fallback style. The list gives possible cues, never a playback script. For example, a penetration modifier can enable a piercing contact even on a standard shot. A lethal outcome can add breakup and result cues to any source of damage.
- [Cues](space_sfx_cues.csv) gives candidate slots, secondary layer, relative gain, pitch, priority and shared cooldown. Join each cue to its secondary row for the full selection. Cooldowns use seconds. Alternate takes use a cosmetic RNG, avoid the last index and vary gain by less than 1 dB. Priority 2 cues keep a fixed pitch. Other cues vary by up to 2.5%.
- Slots are the two-digit catalogue year and one-based **data row** in the original unsorted CSV. The numeric prefix on a Drive filename can repeat. The private `sources.csv` joins each slot to its original name, library, curated name, direct Drive link, cut in seconds, length, size and master CRC where supplied. Keep the original catalogue order.
- The first audit reviewed metadata for 497 entries across the 2015–2017 packs. Attack excerpts from 84 were auditioned. The build uses 71. Four larger movement candidates could not be transferred. The other 409 remain metadata-only. No unavailable takes are required.

## Action timeline

| Presentation owner | Trigger | Sound decision |
| --- | --- | --- |
| CardMotion and board | Confirmed activation or discard, changed allocation, player regains control after the opening turn, extra action | Short mechanical transients. An ordinary payment never implies hostile drain. A concealed trap gets the same latch for every type. |
| BattleEffects discharge | Charge, muzzle release, boarding contact | Use the resolved source identity and weapon style. One volley can contain multiple pulses. A quiet air pass, chamber sound or field starts with release and continues through travel. Boarding plays at arrival. No timer changes contact. |
| Command director | Confirmed trap reveal, reaction source, paired delivery, prevention | The revealed reaction owns its launch. A positive prevention or suppressed restoration gets a short blocked sound. A miss gets a passing sound without an assumed hit. A declined modifier has no applied accent. |
| BattleEffects changes | Committed shield and hull deltas, including staged overflow | Shield contact combines a crisp transient and electronic decay. A broken field gets glass. Hull uses plate strikes. Piercing uses a short crack with debris. Loss of 9 or more gets a bulkhead hit. Sacrifice uses a separate mechanical sound. Split damage can play both surfaces. |
| Command and ordinary changes | Repairs, plating, shield return, production, transfers and gains | Gains and drains follow actual deltas. One reserve group limits coincident changes. A transfer takes precedence over separate reserve ticks. Routine income can collapse to one tick. |
| Board and timed effects | Tactics, applied statuses, scheduled shots, friendly turret or allied fleet, asteroid, nebula, storms, solar and rift | Short onset per actual event. Asteroids use the resolved hit flag. Scheduled supplies and shields share the normal delta sounds. The presentation observer for scheduled accents follows existing VFX availability. |
| Entry and departure | Introduction, flyby, confrontation, engagement cut, boost | Finite engine layer and Doppler pass. The original thrust-controlled loop retains its existing owner. Reduced motion omits extra movement accents. Skip, cancel and authorization release private tails. |
| HUD, EMP, ship and results | Charge, ready, fire, destruction bursts, final breakup, victory, defeat and systems failure | The 3D lethal impact uses a breach. Only breakup gets the long collapse. The flat board uses its lethal delta. EMP escape has its own discharge. Draw has no dedicated result accent. |

The board marks its subtree. The shared Sfx gateway checks scope even for identical stock event names elsewhere. Map, menu, Planetary Assault and music keep their existing paths. The 12 shared voices, per-event concurrency limits and SFX fader still apply. The private cache is lazy, one-shot only, and capped at 6 MiB of compressed input, 192 KiB per take and 5.2 seconds per clip. The first bank is 769,009 bytes. Decoded playback and engine overhead are additional.

## Private preparation and injection

Use [Sonniss GDC bundle terms](https://sonniss.com/gdc-bundle-license/). These are licensed recordings. Keep masters, edits, audition exports, indices and Drive links private. Never publish loose assets or use them for training. Check the applicable terms before any distribution.

1. Outside Git, preserve each original WAV under its curated name below `2015/`, `2016/` or `2017/`. Place the corresponding original catalogues beside these directories as `2015.csv`, `2016.csv`, `2017.csv`. Alternatively supply `masters/YY-NNN.wav` and an `index.json` keyed by slot with `source`, `orig`, `file`, `url`, integer `size` and hex `crc` (empty if absent).
2. In a private Python environment install NumPy and SoundFile with Vorbis support. Run `python tools/prepare_space_sfx.py PATH_TO_PRIVATE_INPUT`. The tool checks file sizes and available CRCs, applies trims, band limiting, mono conversion, 32 kHz resampling, short fades and peak/RMS limits. It creates the ignored `private/space_sfx/.gdignore` before writing any Ogg files. Preserve that marker. Leave the source WAVs untouched.
3. For editor runs the project reads those Ogg files directly. For a licensed internal build, provision only the selected numbered Ogg files to the app's private `user://space_sfx/` directory on the test device. This directory has priority. Keep them out of export presets, public packages and CI. Toggle off and back on to clear cached misses after installation.
4. Regenerate both public tables with `godot --headless --path . --script res://tools/space_sfx_matrix.gd`. Confirm the public diff contains no private content.

## Verification

Run the repository's isolated headless runner with `--script gdc_space_sfx_test --script sfx_test --script qvantor_sfx_test --script settings_menu_test --script command_presentation_test --script battle_cinematic_test`. The new regression uses stock streams as fixtures so public CI exercises the override without licensed files. For an installed-bank check, use a clean test profile and run `godot --headless --audio-driver Dummy --path . --script res://tests/gdc_space_sfx_test.gd -- --require-private` to require every variant.

Listen at a fixed SFX level with Qvantor off. Compare Laser Burst against shields, Plasma Strike through the last shields, Energy Siphon, Hull Patch, Torpedo Salvo, Antimatter Lance and a lethal Overloaded Warhead. Check the gap between the last impact and breakup. On a phone, listen for a distinct metal attack under the decay and a readable EMP without excess low end. Repeat on headphones, with rapid commands and at each cinematic speed. Compare skip, mute, reduced motion and a subsequent battle. A headless SFX capture cannot establish speaker response, mobile latency, memory high-water mark or the final balance against music.
