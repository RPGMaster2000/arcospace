# Native visual validation

Windows Godot 4.7.2, Intel Arc 140V, GL Compatibility and Mobile Vulkan. The tests retain the shipping canvas stretch settings and exercise native desktop mouse and keyboard events plus synthesized touchscreen events. These captures do not establish physical Android behavior.

| Output | Layout | Card body | Descriptor body | Primary action height |
|---|---|---:|---:|---:|
| 686 × 384 | Compact | 14.6 px | 15.5 px | 40.0 px |
| 960 × 540 | Standard | 15.7 px | 15.0 px | 40.5 px |
| 1280 × 720 | Standard | 20.9 px | 20.0 px | 52.0 px |
| 1920 × 1080 | Standard | 31.3 px | 30.0 px | 78.0 px |
| 2560 × 1080 | Wide | 31.3 px | 30.0 px | 78.0 px |

Text uses the theme font size multiplied by effective viewport scale and, for the floating card, its foreground scale. Action height uses the measured control bounds and effective viewport scale. The fixture uses Laser Burst. The audit measured 8.53 px for folded card descriptions, 7.47 px for Discard text and 23.5 px for its touch area at 686 × 384. [Audit methodology and before captures](https://github.com/RPGMaster2000/arcospace/blob/docs/ui-ux-audit/docs/ui_ux_audit/evidence.md)

## Before and after

| Flow | Audit baseline | Native capture |
|---|---|---|
| Victory receipt | [Before](https://github.com/RPGMaster2000/arcospace/blob/docs/ui-ux-audit/docs/ui_ux_audit/screenshots/victory.webp) | [Committed Salvage and SP](./screenshots/victory-receipt-gl_compatibility.webp) |
| Strategic map | [Before](https://github.com/RPGMaster2000/arcospace/blob/docs/ui-ux-audit/docs/ui_ux_audit/screenshots/exploration.webp) | [Progression labels](./screenshots/strategic-progression-gl_compatibility.webp) |
| Tactical Archive | [Before](https://github.com/RPGMaster2000/arcospace/blob/docs/ui-ux-audit/docs/ui_ux_audit/screenshots/archive.webp) | [Before purchase](./screenshots/archive-before-gl_compatibility.webp) · [After upgrade](./screenshots/archive-after-gl_compatibility.webp) · [Explicit swap](./screenshots/explicit-swap-gl_compatibility.webp) |
| Random Arsenal | [Before](https://github.com/RPGMaster2000/arcospace/blob/docs/ui-ux-audit/docs/ui_ux_audit/screenshots/random.webp) | [Paid offer](./screenshots/random-arsenal-gl_compatibility.webp) |
| Station | [Before](https://github.com/RPGMaster2000/arcospace/blob/docs/ui-ux-audit/docs/ui_ux_audit/screenshots/station.webp) | [Service duration](./screenshots/station-duration-gl_compatibility.webp) |
| Skill Grid | [Before](https://github.com/RPGMaster2000/arcospace/blob/docs/ui-ux-audit/docs/ui_ux_audit/screenshots/grid.webp) | [Digital focus](./screenshots/skill-digital-focus-gl_compatibility.webp) |
| Compact combat | [Before](https://github.com/RPGMaster2000/arcospace/blob/docs/ui-ux-audit/docs/ui_ux_audit/screenshots/combat-686.webp) | [Normal battle](./screenshots/normal-battle-gl_compatibility.webp) · [Floating card](./screenshots/offense-686-gl_compatibility.webp) · [Mobile Vulkan](./screenshots/offense-686-mobile.webp) |

## Tactical and guided examples

- [960 × 540](./screenshots/offense-960-gl_compatibility.webp) · [1280 × 720](./screenshots/offense-1280-gl_compatibility.webp) · [1920 × 1080](./screenshots/offense-1920-gl_compatibility.webp) · [2560 × 1080](./screenshots/offense-2560-gl_compatibility.webp)
- [Defensive forecast](./screenshots/defense-gl_compatibility.webp) · [Production forecast](./screenshots/production-gl_compatibility.webp) · [Conditional offense](./screenshots/conditional-gl_compatibility.webp)
- [Unaffordable card](./screenshots/unaffordable-gl_compatibility.webp) · [Arm Trap](./screenshots/trap-gl_compatibility.webp) · [Reduced motion](./screenshots/reduced-motion-686-gl_compatibility.webp)
- [Guided Energy reserve](./screenshots/guided-energy-gl_compatibility.webp) · [Restricted card slot](./screenshots/guided-card-gl_compatibility.webp)
