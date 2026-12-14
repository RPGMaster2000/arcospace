# Stage 10B · Expanded combat effects

The baseline is `d87a29f`, the merge of [Stage 10](https://github.com/RPGMaster2000/arcospace/pull/206). It includes [experimental highlight glow](experimental_highlight_glow.md) and the [shared hand plane](tactical_hud_hand_plane.md). The new treatments keep the active gameplay camera, the existing target surfaces and the current HUD.

## What plays in battle

The authored catalog has 35 profiles and explicit assignments for all 173 canonical card identities, including Iron Counterbattery. Base cards and their upgrade resources use the same assignment. The style supplies visual type, origin treatment, primary and secondary colours, projectile count and stagger, travel curve, trail, impact, quality budget and sound. A host may provide a faction ID for per-profile tint overrides. [Catalog](../../resources/presentation/combat_weapons.tres) · [Card-to-profile manifest](stage10b_evidence/card-profiles.csv)

| Family | Production examples |
| --- | --- |
| Laser pulse, focused laser and repeater | Laser Burst launches three short blue pulses. Flanking Strike uses one narrow rose shot. Coordinated Assault uses a faster spread of smaller mint pulses. |
| Cutting, execution, antimatter and phase beams | Siege Lance holds a hot cutting envelope. Execution Beam uses a broader red core. Antimatter Lance charges white-violet. Phase Lance breaks its path into shifting sections. |
| Plasma and ion | Plasma Strike carries a turbulent core, Pulse Repeater fires smaller packets, and Capacitor Breach uses a larger violet ion orb. |
| Guided weapons | Missile Team has a single powered metal projectile. Missile Barrage fans out from its launcher. Torpedo Salvo uses longer trails and a larger contact ring. Overloaded Warhead carries an unstable hot core. |
| Kinetic and electrical | Siege Driver uses a fast, elongated tracer. Pursuit Fire and Retaliation Salvo have distinct counterfire treatments. Ion Interdictor connects branching arcs. Polaron Burst makes a localized shield response when the resolved card strips Shields. |
| Exotic and boarding | Cataclysm Protocol carries a turbulent hollow core, then retains its separate repair feedback. Boarding Party and Boarding Operations launch pods. Breach Charge and Siege Charges use short concentrated detonations. Incendiary Breach adds a brief hot spray. |
| Utility and status | Energy Siphon uses a directed transfer when resources actually move. Repair, recharge, salvage, production, temporary enhancement and system disruption layer brief accents on the existing feedback. A trap's reaction only appears after the trap resolves. |

`Board` still decides whether direct damage was resolved. `BattleEffects` takes the style and the same resolved absorption and Hull report. A miss, a failed conditional or an ordinary Polaron Burst cannot acquire a damaging trajectory merely by selecting a weapon profile. The cinematic director hears the new presentation event at visible launch. The fixed contact clock, exact-once resolution, shield overflow commit, recoil, reward and retreat timing stay with the existing owners.

The complete salvo shares one authoritative target surface. Decorative paths begin at the same authored muzzle, fan out in flight and converge on the resolved endpoint. The adapter follows existing `Body/WeaponMuzzles` markers or uses the facing hull boundary. It retains a separate traced Hull endpoint when a hit overflows the shield. Ordinary arrivals and reactive shields continue to use their existing surface fitting and bounded patches.

The stylized contact meshes add rail sparks, warm blast fronts, electrical branching and brief plasma layers only at resolved contacts. EMP keeps its spherical wave and adds a short flash at discharge. A few of the existing nine destruction bursts now use a warm radiant shader. Bursts, debris and fragment choreography still use the ship's existing timeline.

## Asset decisions

All source archives and demos stayed in an ignored local audition project. The Godot audit captured three native frames from each of 44 selected scenes, including the fourteen requested Binbun scenes, on the Mobile Vulkan renderer. Source particle counts below describe configured emitters per original scene. The shipped effects use individual shaders, masks and short audio cues. [QZForge provenance](../../third_party/combat_vfx/qzforge/STAGE10B.md) · [Kenney provenance and licenses](../../third_party/combat_vfx/kenney/README.md)

| Source | Candidates and decision |
| --- | --- |
| QZForge Projectile 1.1.0 | Smooth plasma, ion and charged orbs, rail shot, void orb and exhaust. Reuse Orb and its noise and adapt Trail to a tapered, depth-tested mesh. The original charged orb configures 34 particles plus a light. Runtime needs neither. |
| Realistic Muzzle Flashes 1.1.0 | Autocannon, railgun and rocket launcher. Reuse the expanding wave component, driven by the existing discharge clock. The original railgun configures 410 particles. The selected layer has no particles, light, smoke or casings. |
| Muzzle Flash Particles 1.1.0 | Pulse rifle. Its bright core informed the repeater treatment. Keep the pulse silhouettes and reduced particle-free accents from the other packs. |
| Lightning Particles 1.1.0 | Long arc, short arc and short circuit. The long and short forms configure 122 and 74 particles. Use the directional launch/endpoints from ARCOspace, plus the small source flash layer for bounded contacts and EMP. |
| Explosion Particles 1.1.0 | Large blast and flak. The full large blast uses 114 particles plus a light. Keep the flash, short shock ring and directional sparks idea within the ship impact adapter. |
| Realistic Explosions 1.1.0 | Air burst has 72 particles, a light and volumetric layers. Reuse the Radiant shader for its moving hot core in missile, torpedo and breakup beats. |
| Binbun | Rendered the Dark Magic projectile, ball and area, both Electrical scenes, air and nuke explosion, status shatter and the six hit/impact variants. Reuse Void Ball as a compact, rotating exotic core without sigils. Retain the existing Binbun hit in the Stage 10 treatment and for generic hull impacts. The nuke and full explosions spread across too much of the battlefield at this camera distance. Stage 11.5 verified the standalone BeamFX pack and recorded its CC0 license. [BeamFX provenance](combat-vfx.md) |
| Weapon Status, Portal Smooth and Movement Smooth | Charge and Glow assume a target weapon mesh. The animated hull wrap competes with the current hull materials. The rift and wormhole surfaces and sprint streaks were auditioned. The attached orbs, phase bands and trails preserve the intended forms with a smaller and more predictable viewport footprint. |
| Fire Sprites, Fire Particles and Loot Particles | Auditioned embers, ignite and small glitter bursts. Rejected terrain layers and long emitters. Incendiary Breach uses a short directional radiant burst and disappearing embers. Recovery uses a limited hull accent. |
| Stylized Shield and Ultimate Meteor | Tested Cyber/Geo and Airburst/Penetrator locally. Their full fields, large emitters or terrain-oriented impacts conflict with close reactive combat. They have no verified public-source redistribution grant in the inspected archives and remain outside the repository. |
| Kenney and audio library | Keep two reduced masks and three short CC0 Ogg cues with their licenses. The rail transient, laser pulse and torpedo impact share the existing playback budgets. Dedicated engine loops, existing electric and plasma cues, and the project's soundtrack remain in place. |

## Workbench and authoring

In **Presentation Lab → Stage & Audio → Combat VFX**, select a card and upgrade or choose a weapon profile directly. Card previews forecast a detached example with the selected spacecraft and initial shield contact. A conditional card previews the first attainable outcome for that example. The main effect picker is still available for individual reactions. **Next profile** advances through the catalog. **Play selection** repeats the current selection. **Cancel playback** cancels effects, ship overrides and scoped voices. Source information and current draw/root counts are shown in the tab.

The Stage 10 comparison keeps the existing family adapter. The Full/Compact, glow, camera, environment, ships, side, scale and magnitude controls are local to the same viewport. A direct profile audition lets the author inspect a visual even when a particular card has no damage in the sampled state.

To add a card, assign its canonical resource basename to a style in `combat_weapons.tres`. A new profile can share the same renderer components. Use the transit curve and count for cosmetic timing inside the existing contact budget. New impacts must consume resolved deltas. They must never change game state, draw from combat RNG or become physics targets.

## Reproducible evidence

```sh
godot --path . --rendering-method mobile --rendering-driver vulkan --audio-driver Dummy \
  --script res://tools/capture_expanded_combat.gd -- /tmp/arco-vfx --captures
```

Use the imported Godot 4.7.2 project and create the output directory first. Use `--compact`, `--glow` or `--contacts` for the additional treatments. `--reel` replays the profile selection in the actual Combat Bench and can be combined with Godot's `--write-movie` at 24 FPS. Use [the Stage 10 production route](presentation_cohesion.md#reproduce-the-production-route) for real card resolution through rewards and strategic return.

[Matched weapon frames](stage10b_evidence/weapon-comparison.webp) · [Hull impacts](stage10b_evidence/contact-comparison.webp) · [Shield, EMP and destruction](stage10b_evidence/shield-emp-destruction.webp) · [Glow off and on](stage10b_evidence/quality-and-glow.webp) · [Workbench](stage10b_evidence/workbench.webp)

[Production Warzone recording](stage10b_evidence/live-warzone.mp4) · [Weapon profile reel](stage10b_evidence/profile-reel.mp4) · [Production route](stage10b_evidence/live-route.csv)

The live run matched the Stage 10 card choices and result at 32 Hull, 24 Salvage and three logged victories. Audio from Godot's native capture peaks at −8.2 dBFS in the edited production recording and −10.2 dBFS in the reel. The reel shows controlled profile playbacks in the Combat Bench.

## Measured cost

Windows, RTX 3080, Godot 4.7.2. The same-process comparison uses Endeavour versus Rustjack, seed 4702, Confrontation and 1280 × 720, with 2.0× Full and 1.48× Compact 3D scale. EMP and destruction use the same local stage for each A/B. It samples 45 rendered frames at the same effect phase. Values are Stage 10 → expanded. [Raw frame, viewport, geometry and allocation counters](stage10b_evidence/performance.csv)

| Mobile Vulkan scenario | Draws | Viewport GPU ms | App p95 ms |
| --- | ---: | ---: | ---: |
| Laser Burst | 28 → 32 | 0.171 → 0.171 | 45.55 → 45.64 |
| Missile Barrage | 28 → 34 | 0.170 → 0.171 | 45.72 → 45.94 |
| Missile Barrage, Compact | 28 → 30 | 0.107 → 0.108 | 45.96 → 45.60 |
| Siege Lance | 28 → 28 | 0.171 → 0.172 | 45.55 → 45.75 |
| Shield contact | 27 → 28 | 0.173 → 0.174 | 45.79 → 45.53 |
| EMP | 20 → 22 | 0.060 → 0.061 | 46.67 → 46.71 |
| Destruction | 20 → 19 | 0.056 → 0.055 | 46.59 → 46.35 |

The larger Full salvos add visible draws while active. Compatibility holds near 16.67 ms median in these samples. For its Full Missile Barrage, viewport GPU time was 1.440 → 1.444 ms. The Compact Vulkan test shows 0.108 ms for the revised barrage with glow off and 0.125 ms with glow on in separate runs. Glow remains opt-in. The idle checkpoints return to zero weapon nodes and 26 Mobile or 73 Compatibility draws. These short desktop windows establish relative effect cost. Physical Android performance and extended listening remain open.

## Checkpoint validation

The focused headless set passed ten fixtures covering the catalog, combat feedback, beam endpoints, card timing, reactive traps, shield shatter, cinematic lifecycle and timing, startup and the workbench. The full seeded production route completed. The selected native suites and export checks are recorded in the pull request as they finish.

## Checkpoint follow-up

The audio regression now explicitly covers the four added sound events and three licensed OGG streams, including their shared replay groups. Shield Discharge has an authored shield-fed charge that moves toward the existing muzzle inside the original anticipation window. Shield reinforcement adds a bounded profile accent alongside the physical shield response. Incoming shield accents retain direct/trap provenance, rather than styling ordinary self-paid Shield loss as a hostile projectile. The workbench uses the sampled target's actual initial Shields and the production fallback for damage upgrades with local profiles. Superseded weapon auditions cannot create a stale contact. The profile regression exercises every authored style in both quality treatments. Native visual tuning, faction palettes, extended listening, higher-cost vendor scene experiments and physical Android measurements remain follow-up work.
