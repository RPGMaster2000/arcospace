# ARCOspace player fleet — Quaternius Ultimate Spaceships (May 2021)

Original models and textures by Quaternius; CC0 1.0 Universal. See LICENSE.txt.
Source: https://quaternius.com/packs/ultimatespaceships.html

This pack supplies five visual replacements. Endeavour's existing Insurgent integration is unchanged.
Source geometry is reoriented from +Z to +X forward, centered and uniformly scaled to a bounded
body-local envelope. UVs, rotated normals, and the original source texture variants are preserved.
Disconnected mesh assemblies are grouped for destruction effects; selected rear-facing nozzle
faces are isolated as animated emissive engine meshes. Each source polygon appears exactly once.
No new gameplay assets, decks, stats, or code are included in this archive.

| ARCOspace ship | Source model | Texture | Source polygons | Body-local length × height × width |
|---|---|---|---:|---|
| Thunderbolt | Omen | Red | 682 | 2.460 × 0.614 × 2.500 |
| Titania | Imperial | Orange | 1288 | 3.450 × 0.614 × 1.438 |
| Ganymede | Spitfire | Orange | 1698 | 1.897 × 0.769 × 2.650 |
| Callisto | Zenith | Blue | 1060 | 3.100 × 1.395 × 1.446 |
| Orion | Dispatcher | Purple | 350 | 3.200 × 0.962 × 1.529 |

## Extraction

Extract the archive into the root of the matching fleet-pass branch, retaining `third_party/quaternius_player_fleet/`.
The Godot scene and regression changes are committed separately. Run the normal Godot import and CI.
