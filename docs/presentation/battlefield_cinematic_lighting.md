# Battlefield cinematic lighting variation

Deep Space and Solar Flare keep their existing approved looks. Aureline Orbit
uses a strong neutral-blue directional key with a cool planetary fill; Umber
uses a warmer grazing key and weaker steel-blue fill; Iris Veil has violet
and teal illumination rather than reusing the generic Cold Orbit audition.

Ion, Metal, Psionic and Temporal Rift now use distinct lighting-only profiles.
They preserve the authored backdrop, scenery, geometry and camera. Each has
a strong directional key, dark ambient floor and a coloured opposing fill.
The fill slowly sweeps about its authored pose (18–31 degrees yaw, 6–11
degrees pitch, 13–21 second periods) with restrained energy modulation.
The key, stars, gameplay and camera do not move with this effect.

The sweep reuses the existing shadowless directional light; no new light
nodes, particle systems or per-frame sky reflection updates. It is driven
by the board presentation clock, respects Minimal Motion, does not overwrite
manual LGT auditions and restores the authored fill on exit from animation.
The existing hidden reflection asset is reused. No new external assets.

Existing battlefield tests cover scene isolation, no shadows, bounded fill
motion, exact restoration, production assignment and unchanged combat/HUD
state. Native rendered evidence and physical Android visual tuning remain
pending.
