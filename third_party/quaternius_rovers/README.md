# Quaternius Ultimate Space Kit — decorative rover subset

Source: [Ultimate Space Kit](https://quaternius.com/packs/ultimatespacekit.html), [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).
Two models obtained from the creator's Poly Pizza listings: [six-wheel Rover](https://poly.pizza/m/WRd1piJOfh), [four-wheel Rover](https://poly.pizza/m/tzOLXetacM). Both listings confirm Public Domain (CC0).

Static derived models only: existing wheel and body meshes combined, simplified, normalized to the original visual unit footprint, and repainted from the original atlas's panel/glass/tire roles in the Arcospace faction palette. The original palette roles are baked to isolated UV swatches in one shared 64×64 color/occlusion atlas; the runtime explicitly binds one nearest-filtered material. No scripts, animations, collision meshes or game state. Allied/hostile are 1,521/1,658 triangles, one surface apiece.
df1fd99793c1c2a6da7e50ee942531022021c21adbf77e844b6ff79c14ac5e6e  original six-wheel rover
ad5eb17a05507f02404ab4760067df6f316d1ab2b0fadb7d2ade2c0c6afb4d12  original four-wheel rover

Ambient cavity shading: radius-bounded 24-ray cosine hemisphere visibility was baked offline on the same static mesh vertices into 32 brightness gradations per faction. Only the UV Y values changed; geometry, normals, indices and original color swatch U remain identical. No extra texture lookup, additional mesh or light.
