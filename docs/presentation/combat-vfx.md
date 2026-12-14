# Imported combat VFX experiment

This records the imported baseline. [Stage 07 architecture and current playback](cinematic_combat_vfx.md).

Source: user-provided `combat.zip` (29 October 2026). Runtime-ready Binbun3D
Vol2 assets are grouped under `third_party/combat_vfx/binbun/`:

| Folder | Purpose | Integration |
| --- | --- | --- |
| BeamFX | Generic beam | One beam per resolved opposing damage card |
| StylizedHitFX | Small hits, impacts, large impacts | `vfx_hit_01` on hull damage |
| ExplosionFX | Explosion variants | Available for experiments |
| ElectricFX | Electric balls, zaps, lightning impacts | Available for experiments |
| DarkMagicFX | Projectile, ball and area effects | Available for experiments |
| StatusFX | Status effects and overlays | Available for experiments |
| shared/script | Shared controllers | One copy shared by all packs |

Each Vol2 pack retains its supplied CC0 license. Asset paths were remapped, and stale
external resource UIDs removed so Godot resolves the relocated files by path.
The shared controller uses the Hit pack's version; the Explosion copy only added
a debug print. Demo scenes, preview images, HDR environments and demo characters
are omitted. The ZIP's duplicate lens addon is omitted to preserve the existing
integration. Older projectile and standalone lightning packs remain in the original uploaded ZIP.
The supplied `beam_vfx/effects/base/base_beam_vfx.tscn` and its shaders and
controller are installed under `BeamFX`. In Stage 11.5 the publisher explicitly
identified this standalone pack as CC0 1.0 Universal. The free publisher archive
(SHA-256 `02d7ca34cdb6ec05bae90ff4949bf7b3a719722cb6c2dd2cb15f6b6c2235e744`)
contains the corresponding base scene and controller under
`assets/BinbunVFX/beam_vfx/`. All six Godot UIDs for the controller and shaders
match, and the glow-particle shader matches after newline normalization.
The project's other copies have the existing rendering and path adaptations.
The release pack includes the new notice for this subset.
[Publisher listing](https://binbun3d.itch.io/beam-vfx) · [CC0 deed](https://creativecommons.org/publicdomain/zero/1.0/) · [Bundled notice](../../third_party/combat_vfx/binbun/BeamFX/license.txt)

`imported_combat_vfx.gd` adapts one small effect to a camera-facing hull location.
It disables dynamic lights and supplied audio, caps each particle emitter at 8,
and plays one shot within the existing hit duration. BattleEffects owns cleanup
and cancellation. Disable `BattleEffects.imported_hits_enabled` in the inspector
for comparison. No card logic, damage values, turn sequencing or save data changes.
Existing hull flashes, shield reactions and destruction sequences remain intact.

The regression loads all imported scenes, checks hull-only dispatch, toggle,
particle/audio/light limits, cleanup, cancellation and unchanged combat state.
It is registered for headless and rendered Mobile/Compatibility CI and captures
a rendered hit. Physical Android performance still requires device testing.


## Stage 1: generic beam and player setting

Settings → **Battle VFX** (default On) persists in the existing `music.cfg`
presentation section. It is shared by normal Settings and battle Settings and
by subsequent battles. Turning it off hides/removes all live imported combat
nodes immediately, even while paused. Existing feedback and scheduled timeline
completion remain active; star-map lens effects, audio settings and save-game
schema are unaffected. `imported_hits_enabled` is still a developer-only gate
for impacts; the player preference takes precedence.

`CardEffects` reports actual opposing direct damage at the ordinary damage
resolution site, including shield absorption and selected conditional branches.
`CombatExecution.Resolution.direct_damage` carries this presentation-only value
to Board after modifier/upgraded resolution. Board dispatches one beam, without
reapplying damage or calling another hit effect. Misses, discards, self-only
damage, repairs, shield-only disruption, resource changes and environmental
modifier damage do not dispatch a beam.

Both directions use the same vendor scene and the actual hull positions. The
beam follows recoil for 0.45 seconds, fading over the final 35%. BattleEffects
owns its tween and exit cleanup and bounds visible beams to one per battle.
The same 0.45-second job runs with the preference off, preserving turn timing.
Only the core mesh is visible: vendor particles, flares, endpoint ball, lights
and audio are disabled. Core geometry uses 12 radial segments and one ring;
material/mesh resources are local to each instance. The core shader alone has
integration changes: a shared-opacity fade and a full-length mask so it reaches
the target on both Mobile and Compatibility.

Examples supported: Boarding Party, Breach Charge, Siege Driver, conditional
Missile Team, and their damage upgrades. Shield Disruptor upgrades qualify only
when they actually deal ordinary damage; the base shield-only version does not.
Card names do not select weapon families: all ordinary opposing damage uses
this one generic beam. Overloaded Warhead uses one opposing beam; its self-damage
does not produce a second beam. Drain Beam's resource-only effect produces none.

`combat_beam_test.gd` covers directions/endpoints, shield absorption, conditional
and upgraded resolution, misses/exclusions, state invariance, paused toggling,
persistence/subsequent battles, cleanup and scene exit. It runs headlessly and
in both rendered CI suites. Physical Android GPU cost, thermals, touch usability
and device-specific shader behavior remain unverified without device testing.

## Card/VFX sequence

For resolved opposing damage with Battle VFX enabled, CardMotion keeps the
normal 0.28-second arrival, then uses `damage_hold_seconds` (0.35) and
`damage_exit_seconds` (0.25) from CardMotionSettings. It hides the departing card
before releasing BattleEffects presentation; hand refill can overlap the VFX.
Non-damage cards, discards, disabled card motion and Battle VFX Off keep their
existing flow, with no added presentation wait.

Costs, card effects and replacement still resolve at arrival. Shield overflow
still commits on its existing PendingHullDamage burst cue. BattleEffects buffers
copies of the committed visual snapshots and their relative offsets, then uses
its existing registered tweens to present beam, shield shatter and hull impact
after exit. It does not rerun calculations or move the damage commit. Board's
existing turn lock waits for all of those jobs, including late overflow visuals.
Scene exit clears buffered callbacks and cancels registered tweens.

`card_vfx_timing_test.gd` exercises both sides, shield absorption, hull hits,
overflow commit timing, card visibility, turn locking, non-damage cards, discards,
Battle VFX Off and scene cancellation. Existing card-motion, shield-shatter,
beam and frozen combat-parity tests remain applicable.


## Raised card activation and beam contact (experimental)

Played cards now activate near the original hand slot, rather than expanding over
both ships. Player cards lift roughly 20% of their height with a cyan rim glow;
enemy cards use a smaller upper-right cue. The card fades before its action is
committed. For cards containing direct-damage effects, the Binbun BeamFX weapon
plays first and the existing CombatExecution.resolve() callback runs once at
beam contact. Shield/hull reactions are dispatched by the committed delta, not
by the beam itself. Discards retain their scanner behavior.

The BeamFX adapter retains the vendor core **and** animated outer shader, plus a
small muzzle glow. Vendor particles, extra flares, audio and dynamic lights stay
disabled for mobile. The player-facing Battle VFX preference continues to gate
imported combat effects; mechanics remain independent of the visual setting.

Conditional damage detection is conservative: if either conditional branch
contains direct damage, the beam cue may fire even if that particular branch
ultimately does not deal damage. Verify this visually before a release.
