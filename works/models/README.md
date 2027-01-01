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

The [SNK Neo Geo MVS](snk_neo_geo_mvs) is a display-only entry. Launch MAME titles from Arcade. [The Blender source](snk_neo_geo_mvs/cabinet.blend) includes the packed textures and editable controls. Each button has a 48-sided collar, recessed cap and gasket. The two sticks use separate grip, steel and dust washer materials. Weighted Normal modifiers preserve sharp edges. The cabinet has a three-segment bevel and an emissive marquee.

Apply modifiers on a copy before joining the controls. Apply object transforms and export the cabinet, buttons and sticks as `MVS_Cabinet`, `MVS_Buttons` and `MVS_Joysticks` with their material slots. Keep the 32 × 24 quad screen separate. Import each GLB into a fresh HARFANG folder at scale 1. Preserve the OpenPBR bindings in `snk_neo_geo_mvs.scn` and regenerate the glTF with `pwsh -File .\5-export_models.ps1 -Machine snk_neo_geo_mvs`.

The ORM texture packs ambient occlusion, roughness and metallic into RGB. The roughness channel uses `clamp(0.7 * source + 86 / 255, 0, 1)` to reduce reflections on the red vinyl.

![SNK Neo Geo MVS in the carousel](snk_neo_geo_mvs/preview.jpg)

![SNK controls rendered in HARFANG](snk_neo_geo_mvs/controls.jpg)

The [Sega Mega Drive II](sega_megadrive) adapts the original 3D model by [siseneg-ages](https://www.cgtrader.com/designers/siseneg-ages) and uses the same TV mesh as the Super Nintendo. Its screen overlay includes the TV scale of 0.425 and placement from the machine scene. Use [console.glb](sega_megadrive/console.glb) to edit the console separately and [rebuild the assembly](../../README.md#sega-mega-drive-ii).

![Sega Mega Drive II in the HARFANG carousel](sega_megadrive/preview.jpg)

## Super Nintendo

Open [console.blend](nintendo_snes/console.blend) to edit the assembly. Move `SNES_Cartridge` along Blender Z to eject it. Its origin is at the base, 30 mm above the floor when seated. The folded flap, controller and three spare cartridges stay with `SNES`.

Export both objects as GLB with +Y up, UVs, normals and no materials. Import into an empty folder with HARFANG's `gltf_importer` at scale 1. Copy `SNES.geo` as `SNES_42.geo` and `SNES_Cartridge.geo` under [the SNES prop](../../project/resources/props/snes). Keep the OpenPBR bindings in `snes.scn` and update its node transforms if placement changed. Run `pwsh -File .\5-export_models.ps1 -Machine nintendo_snes` to refresh [machine.gltf](nintendo_snes/machine.gltf).

![Super Nintendo cartridge seated in the slot in HARFANG](nintendo_snes/preview.jpg)

## Atari, Sharp and Sinclair

The three [credited models](../../README.md#credits-and-license) are display-only entries. Each `machine.gltf` comes from the compiled HARFANG assembly and uses the same PNGs as its OpenPBR materials.

| Model | Source | Display |
| --- | --- | --- |
| [Atari 800 XL](atari_800_xl) | OBJ scaled to 376 mm wide | Atari VCS vintage TV with BASIC prompt |
| [Sharp X68000](sharp_x68000) | GLB tower without keyboard | Commodore 64 monitor with Sharp wordmark |
| [Sinclair ZX Spectrum 128K](sinclair_zx_spectrum_128k) | glTF with one UV set and the presentation card removed | Mega Drive TV with Tape Loader menu |

Open [computer.blend](atari_800_xl/computer.blend) to adjust the Atari shading. The keys and front panel have two-segment bevels. Edges above 59° stay sharp. Each Weighted Normal modifier uses Face Area and Angle, weight 75 and Keep Sharp.

To update the Atari, export the eight objects as GLB with Apply Modifiers, normals, UVs and +Y up. Import at scale 1 in an empty directory with HARFANG's `gltf_importer`. Copy the matching `.geo` files to [the Atari prop](../../project/resources/props/atari_800_xl), keeping its OpenPBR scene. Run `pwsh -File .\5-export_models.ps1 -Machine atari_800_xl` from the repository root.

![Atari 800 XL, Sharp X68000 and ZX Spectrum 128K in the carousel](selected.jpg)

## Amiga CD32, NES, Dreamcast and Master System

These [four consoles](../../README.md#credits-and-license) use the existing CRT meshes and static [logo screens](../../README.md#screen-artwork). The preview follows table order, left to right.

| Console | Source and assembly | Display |
| --- | --- | --- |
| [Amiga CD32](commodore_amiga_cd32) | glTF rotated 90° clockwise and scaled to 310 mm wide | Amiga 500 monitor |
| [Nintendo NES](nintendo_nes) | glTF with controller and cable in their original positions | Atari VCS vintage TV |
| [Dreamcast](sega_dreamcast) | glTF scaled to [190 mm wide](https://www.sega.jp/history/hard/dreamcast/). The opaque case casts shadows. The indicator uses a separate emissive material. | Mega Drive TV |
| [Master System](sega_master_system) | FBX with both pads, cables, cards and cartridge. The presentation floor is excluded. | Mega Drive TV |

Use the first UV set for the base color, normal and packed ORM maps. The NES and Dreamcast source files duplicate those coordinates across channels. The Master System combines white occlusion, roughness and metallic in RGB order. Each model folder includes the source URL and changes in `attribution.txt`.

![Four console assemblies in the HARFANG carousel](consoles.jpg)

## Overlay

Import `machine.gltf` and `screen.glb` at the same origin and scale. The overlay contains one mesh and one emissive material named `Screen`. Bind the display texture to `TEXCOORD_0` using the glTF top-left origin. Rounded corners and the bezel can mask the outermost pixels.

The glass follows the original triangles, translated 0.4 mm toward the viewer to prevent depth conflicts. Its vertices already include the monitor transform. Parent it to the machine root with an identity local transform. The PC-FX, Mega Drive and SNES share a flat TV design with different placements and scales.

## Editing

Open `screen.blend` and import the matching `machine.gltf` as a reference. The Emission node uses the [display artwork](../../README.md#screen-artwork) from `project/resources/screens/<scene>/boot.png`. Connect the spare alignment grid temporarily to check `ScreenUV`. Restore the boot texture before exporting only `Screen` as glTF Binary with +Y up, UVs and normals. The GLB embeds the PNG.

After geometry edits, import `screen.glb` with HARFANG's `gltf_importer` at scale 1 in an empty scratch directory to avoid reusing stale geometry. Copy only `Screen.geo` next to the corresponding `boot.png`. Lua binds the OpenPBR material at runtime. Run `1-compile_resources.bat` after any mesh or texture change.
