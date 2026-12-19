# Starfront Trading Outpost

Travel to Trading Outpost from the Starfront map. The original Station 06 hub carries through to the close view, where a long cargo quay, shorter service spur and warm windows define the silhouette. The marker hands off to the berth light over a 0.82-second first approach. Return visits crossfade in 0.19 seconds. The usual Leave and Back paths put the map back under input immediately, with a 0.16-second visual fade and the ordinary map locator pulse at the outpost.

Three small Arcospace hull meshes supply the local traffic. The Endeavour traces a slow circuit, the Reclaimer lines up along the quay, and the Rustjack peels away from the service spur. Each route has its own speed and phase. The station uses the installed Viktor model and one existing Kenney fitting. The existing map arrival cue provides audio. [Station asset provenance](../third_party/viktor_stations/README.md)

The normal right-hand trade panel retains its price, quantity, eligibility and confirmation paths. Station trade refreshes retain the same port view. When a trade calls for a strategic clock presentation, the live map presents the action and the exterior resumes afterward. Both accessibility settings present a still port and keep the trade controls available immediately.

The live visit uses the same padded header and labeled Leave control as the Derelict. Prices sit to the right of service names, separate from the result and requirements. Repair shows a per-point price, and an unaffordable service shows the Salvage shortfall. Inspection retains its original layout.

The map supplies its last viewport texture, with a single 384 × 216 blur pass and a 768 × 432 exterior with linear filtering. A 28° camera gives the station more screen space without changing its docking paths. The port stops rendering while the strategic clock has the map and releases its traffic at the end of the return fade. Static visits render the exterior once.

## Native captures

Matched Compatibility captures use seed 1042, the same actual map route, the retained station service menu, and a 960 × 432 window. The additional compact image shows the current progression menu at 686 × 384 with unaffordable repairs.

These captures are from the original encounter overhaul, before the 768 × 432 foreground and shared panel passes.

| State | Main | Port visit |
|---|---|---|
| Arrival | [Before](starfront_port/before-arrival.webp) | [After](starfront_port/after-arrival.webp) |
| Settled | [Before](starfront_port/before-settled.webp) | [After](starfront_port/after-settled.webp) |
| Compact progression menu | | [After](starfront_port/compact.webp) |

## Checks

From an imported Godot 4.7.2 checkout, run the focused visit with the following commands. The regression uses the real map travel command with a seeded service destination. It exercises inspection, first and repeated arrivals, early Back, a successful repair and a blocked repair, compact resizing, both accessibility settings, and waking the map and freeing the exterior on return. The historical variant also checks the live strategic clock during a paid service.

```sh
godot --headless --path . --script res://tests/starfront_port_test.gd
godot --headless --path . --script res://tests/starfront_port_test.gd -- --historical
godot --path . --rendering-method gl_compatibility --script res://tests/starfront_port_test.gd
godot --path . --rendering-method mobile --script res://tests/starfront_port_test.gd
```

The seven focused headless regressions passed on Godot 4.7.2. The historical clock fixture passed 32 checks. GL Compatibility and Mobile Vulkan each passed 34 checks on the current progression menu. Native captures used Mesa software rendering. OnePlus frame rate, first-entry hitch and physical touch remain unmeasured. [Settled Mobile Vulkan frame](starfront_port/mobile.webp)

## OnePlus playtest

- Travel to Trading Outpost in landscape. Watch for an entry hitch, follow the three traffic paths, and check the prices and Leave target.
- Try Android Back during the first approach, revisit for the short crossfade, then repair one Hull and check the exact Salvage charge. Check a service you cannot afford.
- Leave and pan or pinch the live map immediately. Confirm that the station marker is easy to find and the local traffic is gone.
- Repeat separately with Skip Cinematics and Reduced Motion. Check still framing and immediate access to the shop.
