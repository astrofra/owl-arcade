# Machine models and screens

Each folder pairs an [exported machine](../../README.md#export-machine-models) with a glass surface selected in Blender 4.2. Arcade has no source scene.

![Screen alignment in Blender](screens.jpg)

| Row | Left | Right |
| --- | --- | --- |
| 1 | Amstrad CPC 464 | Apple //e |
| 2 | Atari VCS 2600 | Commodore 64 |
| 3 | Commodore Amiga 500 | NEC PC-FX |
| 4 | Super Nintendo | Tandy TRS-80 III |

## Overlay

Import `machine.gltf` and `screen.glb` at the same origin and scale. The overlay contains one mesh and one emissive material named `Screen`. Bind the display texture to `TEXCOORD_0` using the glTF top-left origin. Rounded corners and the bezel can mask the outermost pixels.

The glass follows the original triangles, translated 0.4 mm toward the viewer to prevent depth conflicts. Its vertices already include the monitor transform. Parent it to the machine root with an identity local transform. The PC-FX and SNES share a flat TV design with different placements and scales.

## Editing

Open `screen.blend` and import the matching `machine.gltf` as a reference. Check the generated color grid in material preview. Keep `ScreenUV` upright and scaled to the full aperture. Disconnect the grid from the white Emission node before exporting only `Screen` as glTF Binary with +Y up, UVs and normals. Keep the grid connected in the saved Blender source.

For HARFANG, import `screen.glb` with `gltf_importer` at scale 1, using a distinct output directory for each machine. Bind the resulting `Screen.geo` to the display shader. The 4.0.0 importer writes legacy PBR uniforms even when given an OpenPBR shader path.
