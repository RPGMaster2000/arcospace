# Valley materials (CC0 1.0)
1K JPEG textures, verified against Poly Haven API content checksums.
- [Aerial Grass Rock](https://polyhaven.com/a/aerial_grass_rock)
- [Aerial Rocks 02](https://polyhaven.com/a/aerial_rocks_02)
- [Rocky Trail](https://polyhaven.com/a/rocky_trail)
Original publisher assets, no texture modification. Poly Haven: https://polyhaven.com/license

## Planetary biome additions (all CC0, original 1K diffuse assets)
- [Snow 02](https://polyhaven.com/a/snow_02), [Snow 03](https://polyhaven.com/a/snow_03)
- [Red Sand](https://polyhaven.com/a/red_sand), [Cliff Side](https://polyhaven.com/a/cliff_side), [Dry Ground 01](https://polyhaven.com/a/dry_ground_01)
- [Rocks Ground 01](https://polyhaven.com/a/rocks_ground_01), [Rocky Terrain 03](https://polyhaven.com/a/rocky_terrain_03)
Verified downloaded checksums against Poly Haven API. All used with runtime art-direction colors.

## Material shader pass
The matching OpenGL normal maps for all ten materials are reused from the same
Poly Haven CC0 materials. The seven added source JPEGs were verified against
the publisher API MD5 checksums (snow_02 f16b5701f9ad521cdd6af10c1d6d2b48,
snow_03 ef60d989b9942af0d6d03615f2bb2912, red_sand 296562ee18efc0708dfb593cf0dfd2a8,
cliff_side 604fd4101fe5ad92181c22b96ed795c5, dry_ground_01 6088d590e646993784228156696e9948,
rocks_ground_01 50376427055fceb94f7567d76b4214fb, rocky_terrain_03 e85ef1afcddb9ae5efdba0958fa2a8d3).
All normal maps were downsampled to 512px for the mobile-oriented prototype;
diffuse maps remain publisher-original 1K. Godot mipmaps are enabled.
