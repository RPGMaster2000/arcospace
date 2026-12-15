# Stage 12E.2 · Premium ability cinematography

Stage 12E.2 adds three card-specific sequences to the existing [command camera](12e_camera_choreography.md). Standard and Cinematic use hard cuts. Cinematic increases the depth of the authored angles. Rapid uses the Stage 12E arc for eligible exchanges, and Minimal Motion and Skip Cinematics keep gameplay framing. Weapon family alone does not grant a premium sequence.

| Card | Preparation | Release and delivery | Contact and reaction |
|---|---|---|---|
| Siege Driver | [Low-angle charge](evidence/premium_camera/rail-charge.webp) | [Over the shoulder](evidence/premium_camera/rail-release.webp) | [Hull after Shield collapse](evidence/premium_camera/rail-hull.webp) |
| Missile Barrage | [Launcher quarter](evidence/premium_camera/missile-launcher.webp) | [Incoming salvo](evidence/premium_camera/missile-incoming.webp) | [Defender impact](evidence/premium_camera/missile-contact.webp) |
| Siege Lance | [Hull graze](evidence/premium_camera/beam-graze.webp) | [Beam traverse](evidence/premium_camera/beam-traverse.webp) | [Sustained contact](evidence/premium_camera/beam-contact.webp) |

## Timing and ownership

The weapon attachments provide the muzzle and destination. The existing discharge tween cuts at preparation and release. The director cuts to the defender at the same contact boundary that commits the ordered command. When a collapse is followed by at least 6 Hull damage, the Hull beat can cut closer to the cached physical impact. Return uses the existing recovery window. Cuts add no wait and use no random draws.

Each pose fits the primary Hull and selected endpoints within the HUD flight region. At impact it also fits the central extent of an active Shield flash. The enemy card edge limits framing when the enemy is the primary subject. The opposing hull may crop offscreen. Each cut checks clearance against both hull envelopes and stays on the same side of the combat axis. An unsafe cut is skipped.

A supported nonterminal ordered exchange gets priority over the legacy heavy script. Unsupported exchanges, near-axial manual presets and terminal attacks retain their established routes. Finish, resize and cancellation release the borrowed lens, including its FOV. The EMP, departure and destruction directors keep their existing ownership.

## Verification

Combat Bench → Choreography exposes **Premium camera cuts**. Leave **Use scripted heavy camera** enabled for normal play behaviour. Disable both to compare against the original Stage 12E arc. The capture harness uses the arc for its baseline and leaves scripted heavy staging enabled for the premium run.

```sh
godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tools/capture_command_presentation.gd -- .godot/premium --premium --compact --cinematic --evidence
```

All six production Bench pairs matched ship and hand state, combat and hand RNG, the ordered event list, and turn records. The captures use Full Standard on desktop Mobile Vulkan and Compact Cinematic on desktop GL Compatibility at 1280 × 720. Physical Android remains unverified.
