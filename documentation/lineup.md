# Carousel calibration

[The Lua catalogue](../project/catalog.lua) stores a uniform `scale` for each chassis. Divide its published width by its width in the assembled HARFANG scene (`mesh_mm`, rounded to 0.1 mm). Measure the case along its own axis. Exclude displays, drives, controllers, cables and cartridges. The original model proportions and exported glTF files stay intact.

| Hardware | Reference (mm) | Mesh (mm) | Source |
| --- | ---: | ---: | --- |
| Amstrad CPC 464 | 580 | 735.8 | [Amstrad service manual, keyboard](https://www.cpcmania.com/Docs/Manuals/CPC464%20Service%20Manual.pdf#page=2) |
| Apple IIe | 384.3 | 487.9 | [Apple data sheet](https://downloads.reactivemicro.com/Users/Grant_Stockley/Apple%20Data%20Sheet%20-%20Apple%202e.pdf#page=4) |
| Arcade, upright | 1752.6 high | 690.7 | [Ghosts ’n Goblins cabinet, 69 in](https://arcadesmarket.com/products/ghostn-goblins-arcade-lots-of-new-parts-and-lcd-monitor-sharp) |
| Atari 800XL | 376 | 376 | [Atari Computer Museum](https://www.atari-computermuseum.de/800xl.htm) |
| Atari VCS 2600 | 346.1 | 344.7 | [Dimensions](https://www.dimensions.com/element/atari-2600) |
| Commodore 64 | 404 | 404 | [Science Museum Group](https://collection.sciencemuseumgroup.org.uk/objects/co62416) |
| Amiga 500 | 474 | 461.8 | [Smithsonian](https://www.si.edu/object/commodore-amiga-500-microcomputer%3Anmah_834010) |
| Amiga CD32 | 311 | 310 | [Commodore specifications](https://amiga.net.au/files/Tech_Amiga/Commodore_AmigaCD32_Engineering_Change_Release_1993-07-20_ocr.pdf#page=8) |
| NEC PC-FX | 132 | 142.8 | [BEEP](https://www.akihabara-beep.com/8999/) |
| Nintendo NES | 256 | 256 | [Dimensions](https://www.dimensions.com/element/nintendo-entertainment-system-nes) |
| SNK Neo Geo MVS | 1447.8 high | 1853.1 | [MVSX with base, 57 in](https://saiganak.com/product/snk-mvsx-home-arcade-base-preorder/255) |
| Sega Dreamcast | 190 | 190 | [Sega](https://www.sega.jp/history/hard/dreamcast/) |
| Sega Master System | 365 | 368 | [Sega](https://www.sega.jp/history/hard/mastersystem/) |
| Sega Mega Drive II | 220 | 220 | [Sega PAL service manual](https://segaretro.org/images/a/af/Sega_Service_Manual_-_Genesis_II_-_Mega_Drive_II_%28PAL%29_-_001_-_June_1993.pdf#page=3) |
| Sharp X68000 | 155 | 150.1 | [CZ-600C specifications](https://retrotechwiki.com/Sharp_X68000) |
| Sinclair ZX Spectrum 128K | 344 | 342.9 | [Sinclair Collection, including heatsink](https://www.sinclaircollection.site/?page_id=433) |
| Super Nintendo PAL | 200 | 203.1 | [PAL console](https://emberagames.com/super-nintendo/consoles-super-nintendo/pack-console-super-nintendo-pal/) and [Nintendo SHVC-001 manual](https://manuals.plus/m/935db8250c899ca2991f064b1ab2e027455226b3f20d56ab841e0059be6e954a.pdf#page=21) |
| Tandy TRS-80 Model III | 490 | 477.2 | [Science Museum Group](https://collection.sciencemuseumgroup.org.uk/objects/co448158) |

Both upright heights are estimates. The SNK mesh carries MVSX graphics and a six-button layout, so the reference includes the MVSX base. Separate `display_scale` values of 0.24 for Arcade and 0.28 for SNK keep both cabinets close to 0.41 m tall in the tabletop view.

## Framing

- Keep the camera and spotlight in `background.scn` fixed. Set the assembly's floor position with `x` and `z` in metres. Only the horizontal slide changes during navigation.
- Match the shared TVs to the Mega Drive II and NES setups, about 467 mm and 504 mm wide respectively. The root carries the baked screen glass. `tv.scale` changes the TV and glass together. The console keeps its physical scale. Optional `console_x` and `console_z` offsets move the console and peripherals together in metres.
- Project the complete assembly at rest. Adjust the floor position until the silhouette centroid reaches 56.5% from the left and 40% from the top at 16:9. This leaves space for the library and title. Shadows, reflections and screen brightness carry no weight. The PC-FX lid moves after selection.
- Run `tests\run.bat` after reimporting a machine. [The geometry test](../tests/lineup.lua) measures the chassis and rasterizes the projected triangles into a 640 × 360 mask. It checks the stored coefficient, title clearance and centroid within 0.2 percentage points. Run `2-start_app.bat --smoke` to check the compiled carousel.
