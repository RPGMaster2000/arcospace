# Portable Starfront turrets

Dock at the Trading Outpost and confirm the Kinetic Turret purchase to add
one to stored inventory. The Homeworld readout no longer offers a purchase. The original Salvage cost and two purchased turret limit remain;
stored plus deployed purchased turrets cannot exceed this limit. Unused
items survive jumps and save/load. Existing site-built saves and the special
Mining Operation free installation remain compatible.

When placement is available, Decoy and Turret appear as contextual inventory
actions directly above Command Center. Both use the same confirmation, map
pan/zoom and cancel/confirm workflow. Turrets can be placed anywhere within
navigation bounds with clearance from ships, celestial bodies, destinations
and other installations; unlike decoys they have no ship-relative range cap.
The preview shows the actual engagement radius. Placement consumes one item
without spending Salvage again or advancing strategic time. The existing
authoritative battle-support and missile interception mechanics are unchanged.

The old fixed-site state API is kept for historical regression fixtures;
the Outpost service sells inventory only and never exposes site selection.
