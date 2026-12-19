# Derelict Starship arrival

A real Starfront visit carries the destination marker into the wreck’s amber signal. The last visible map frame softens under the approaching hull. Cold light catches the split bow and exposed spars as the left-hand camera settles. The right-hand panel presents the existing approaches and confirmation.

The live visit uses the same padded header and labeled Leave control as Trading Outpost. Paid approaches show their Salvage cost beside the name, with outcome, timing or the blocking requirement on separate lines. Remote inspection retains its original layout.

The first reveal takes 0.78 seconds. Repeat visits use an 0.18-second crossfade. Leave restores the live map immediately while the visual layer fades over 0.17 seconds. Skip Cinematics and Reduced Motion show the still composition with immediate controls and return. The existing map arrival sound supplies the cue.

The encounter samples the existing map texture, blurs it once at 384 × 216, and renders the wreck at 768 × 432 with linear filtering. The camera framing is unchanged. The wreck parks its viewport after the reveal. The bow fracture uses the existing Marauder meshes and naval atlas. A handful of opaque spars and fragments give the camera move parallax. Input and navigation stay with the expedition.

## Desktop evidence

The 960 × 432 Compatibility captures use the same seed 1042 historical Starfront fixture and a real map travel command. The first shot catches the opening map frame and the second shows the settled panel. Timing values above are authored durations. Comparable frame-time and handset hitch measurements are pending.

These captures are from the original encounter overhaul, before the 768 × 432 foreground and shared panel passes.

| State | Prototype | Overhaul |
|---|---|---|
| Opening frame | [Before](derelict_arrival/before-opening.webp) | [After](derelict_arrival/after-opening.webp) |
| Settled wreck | [Before](derelict_arrival/before-arrival.webp) | [After](derelict_arrival/after-arrival.webp) |

The six focused headless regressions passed. The native Compatibility PoI presentation suite passed all 80 checks and the native Mobile Vulkan Derelict run passed all 29 checks. A separate headless run retained the current Starfront rules and passed the same visit and interaction checks. Both native runs used Mesa software rendering. [Settled Mobile Vulkan frame](derelict_arrival/after-mobile.webp)

Run the focused presentation check with Godot 4.7.2.

```sh
godot --headless --path . --script res://tests/defense_poi_presentation_test.gd
godot --path . --rendering-method gl_compatibility --script res://tests/defense_poi_presentation_test.gd -- --phone
godot --path . --rendering-method mobile --script res://tests/defense_poi_presentation_test.gd -- --phone
```

## OnePlus playtest

- Travel from Starfront to the Derelict with Cinematics enabled. Watch the marker, first-frame hitch, breach silhouette, and choice text in landscape.
- Select and confirm an approach during the reveal. Check the single reward, completed marker, and map pan and zoom on return.
- Leave a fresh visit during arrival using the close control. Revisit and try Android Back during the short crossfade.
- Check Skip Cinematics and Reduced Motion separately. Verify still framing, immediate choices, and an immediate return to the map.
