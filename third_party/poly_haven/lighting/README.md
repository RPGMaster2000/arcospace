# Poly Haven reflection panoramas

These panoramas supply hidden specular radiance. The original 1024 × 512
Radiance files are available from the source pages and are stored outside the
Godot project.

The source bytes were retrieved from Poly Haven's CDN and checked against the
matching SHA-256 metadata on the ARCOspace Drive library. Poly Haven publishes
the HDRIs under CC0. [Poly Haven license](https://polyhaven.com/license)

| Runtime file | Creator | Source SHA-256 | Source |
|---|---|---|---|
| `studio_small_04_256.exr` | Greg Zaal | `dd0ca972513d35f55f55f79daf945315a6f25f8ccc7a797816b4945b201f293c` | [Studio Small 04](https://polyhaven.com/a/studio_small_04) |
| `studio_small_06_256.exr` | Greg Zaal | `6bdf7d09390615a577394566232086b271a28e80faa10c5a0fdc8209e59f5df2` | [Studio Small 06](https://polyhaven.com/a/studio_small_06) |
| `ferndale_studio_04_256.exr` | Dimitrios Savva (photography), Jarod Guest (processing) | `71e136500f8b0227ac287ebf00a68d83773ea4eb11d84f54ead1af4a73d5937a` | [Ferndale Studio 04](https://polyhaven.com/a/ferndale_studio_04) |

Godot 4.7.2 loaded the Radiance files into floating-point RGB, then resized them
to 256 × 128 with Lanczos interpolation. Each channel was clamped at zero and
scaled by `1 / (1 + 0.16 × max(R,G,B,0))` using the pre-clamp pixel peak. The
result retains HDR highlight headroom with a softer rolloff. The runtime EXRs
have the following SHA-256 hashes.

```text
a176b3eb1a80cbcfb830bffeabe356db194e2f88a8ffedd13dbeec4f4fd753cb  studio_small_04_256.exr
32f00058d6727a73bb8f5d6b657535eefe739ebea0ee089be6a01d7a51f51134  studio_small_06_256.exr
f5701b293f67ea65974f5d4be0fb3f92493421cf74fe97954a376ebf83c3ffaa  ferndale_studio_04_256.exr
```
