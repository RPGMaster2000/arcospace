# QZForge Projectile VFX 1.1.0

QZForge publishes the Projectile VFX pack under CC0. The pack's author identifies CC0 on the product page. Its downloaded project README identifies version 1.1.0. [Author and license](https://qzforge.itch.io/godot-3d-complete-projectiles-vfx-pack) · [CC0 legal text](https://creativecommons.org/publicdomain/zero/1.0/legalcode) · [Source archive](https://drive.google.com/file/d/1RAVhPP6nt5PLcZikHVDWtc4pJK_8EGCc/view)

Archive SHA-256 `b98fbc76e51abdccf046d80c164fcbc981faf03d9420eacb5612e839b22f063b`.

| Runtime file | Source within archive | Source SHA-256 |
| --- | --- | --- |
| `noise.png` | `addons/QZVFX/projectile/projectile_smooth/core/noise.png` | `fee5a6c6b048c3f12ca83285d737be270c737f61972feb3f9565c8afb92487e5` |
| `projectile_orb.gdshader` | `addons/QZVFX/projectile/projectile_smooth/core/projectile_orb.gdshader` | `7de5cf0ed3faefe3b17d7fcb7e848e6940516980d1f2c56d8416d638be8adede` |

ARCOspace uses the plasma bolt's animated energy core for full-quality plasma and short, localized breakup flashes. The adaptation removes the depth-texture lookup and uses per-material uniforms on all renderers. Hardware depth testing still occludes the quad behind hulls. Compact effects use a simple three-dimensional core. No QZForge scripts, project settings, particles, lights, audio, or demo scenes are bundled.
