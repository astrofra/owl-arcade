# Machine models and screens

Each folder pairs an [exported machine](../../README.md#export-machine-models) with a glass surface prepared in Blender 4.2.

![Boot screens and logo cards in Blender](screens.jpg)

| Row | Left | Right |
| --- | --- | --- |
| 1 | Amstrad CPC 464 | Apple //e |
| 2 | Atari VCS 2600 | Commodore 64 |
| 3 | Commodore Amiga 500 | NEC PC-FX |
| 4 | Super Nintendo | Tandy TRS-80 III |

The Amiga 500 overlay and preview use [Kickstart 1.3](https://commons.wikimedia.org/wiki/File:Kickstart1_3.png) by Perhelion. The framed, pixel-doubled artwork is licensed under [CC BY-SA 2.5](https://creativecommons.org/licenses/by-sa/2.5/).

The [Arcade cabinet](arcade) uses the 441 vertices and UVs of `demo-shadow-2026`’s separate `arcade_screen_42.geo` mesh. The overlay includes the assembly scale (0.305), yaw (−6.5°) and vertical offset (0.57 mm).

![Arcade cabinet in the HARFANG carousel](arcade/preview.jpg)

The [Sega Mega Drive II](sega_megadrive) adapts the original 3D model by [siseneg-ages](https://www.cgtrader.com/designers/siseneg-ages) and uses the same TV mesh as the Super Nintendo. Its screen overlay includes the TV scale of 0.425 and placement from the machine scene. Use [console.glb](sega_megadrive/console.glb) to edit the console separately and [rebuild the assembly](../../README.md#sega-mega-drive-ii).

![Sega Mega Drive II in the HARFANG carousel](sega_megadrive/preview.jpg)

## Overlay

Import `machine.gltf` and `screen.glb` at the same origin and scale. The overlay contains one mesh and one emissive material named `Screen`. Bind the display texture to `TEXCOORD_0` using the glTF top-left origin. Rounded corners and the bezel can mask the outermost pixels.

The glass follows the original triangles, translated 0.4 mm toward the viewer to prevent depth conflicts. Its vertices already include the monitor transform. Parent it to the machine root with an identity local transform. The PC-FX, Mega Drive and SNES share a flat TV design with different placements and scales.

## Editing

Open `screen.blend` and import the matching `machine.gltf` as a reference. The Emission node uses the [display artwork](../../README.md#screen-artwork) from `project/resources/screens/<scene>/boot.png`. Connect the spare alignment grid temporarily to check `ScreenUV`. Restore the boot texture before exporting only `Screen` as glTF Binary with +Y up, UVs and normals. The GLB embeds the PNG.

After geometry edits, import `screen.glb` with HARFANG's `gltf_importer` at scale 1 in an empty scratch directory to avoid reusing stale geometry. Copy only `Screen.geo` next to the corresponding `boot.png`. Lua binds the OpenPBR material at runtime. Run `1-compile_resources.bat` after any mesh or texture change.
