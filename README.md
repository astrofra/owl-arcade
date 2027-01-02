# Owl Arcade

A Windows x64 arcade front end built with Lua 5.4 and HARFANG 4.0.0. Browse eighteen machines in an OpenPBR museum and launch Amstrad CPC, Apple //e, Atari VCS 2600, Commodore 64, Amiga, NEC PC-FX, Sega Master System, Sega Mega Drive, Dreamcast, NES, Super Nintendo or MAME content.

[Version](version.txt) · [Changelog](CHANGELOG.md)

![Owl Arcade carousel](img/hero-animation.gif)

## Install and run

Run `OwlArcade-Setup-x64.exe` on Windows 10 or 11. Setup installs the Lua runtime, HARFANG, the native module, Caprice32, Stella, WinUAE, Mednafen, Gearsystem, BlastEm, Flycast, puNES and bsnes for the current user. Optional tasks download [AppleWin](#apple-e) and [VICE](#commodore-64) from GitHub during setup. Select an existing `bin\emulators` folder to import firmware, or leave the field empty. The installer contains no commercial firmware, disks or downloaded productions.

Start **Owl Arcade** from the Start menu. Once the first machine is loaded, the logo stays on screen for three seconds and fades into the carousel over 0.7 seconds. Press Space to skip the intro or use an arrow key to start navigating immediately.

Left and Right change machines. Up and Down scroll through titles. **Enter** launches the selection in full screen. **Escape** exits the active emulator and fades back to the same title. **F10** opens [Pouët settings](#pouët-cache). **Shift+Escape** quits Owl Arcade from the carousel or settings.

**Space** switches all machines between **Top rated** (most thumbs up, the default) and **Newest** (latest release date). The selection returns to the first demo. The order lasts for the session and leaves the download ranking unchanged.

The trophy column shows the best party place. Gold, silver and bronze mark the podium. A blank grey square means no recorded place. The blue column counts thumbs up, including zero. The menu uses [IBM Plex Mono SemiBold](https://fonts.google.com/specimen/IBM+Plex+Mono) ([OFL](project/resources/fonts/IBMPlexMono-OFL.txt)) and [Material Icons](https://developers.google.com/fonts/docs/material_icons) ([Apache 2.0](project/resources/fonts/MaterialIcons-LICENSE.txt)).

The selector shows the release year beside each title. Missing Pouët dates fall back to the party year or earliest recorded competition. Local MAME sets use `mame.xml`. Unknown years stay blank. Older libraries pick up years from the cached Pouët dump on first launch.

| Platform | Media under `roms\` | Required files under the installation's `bin\emulators\` |
| --- | --- | --- |
| Amstrad CPC | `amstrad_cpc\` DSK, CPR, ZIP | `caprice\rom\` with the selected CPC ROM, AMSDOS and `system.cpr` for Plus |
| Apple //e | `apple_2\` DSK, DO, PO, NIB, WOZ or ZIP | `applewin\AppleWin-x64.exe` via the optional download. |
| Atari VCS 2600 | `atari_vcs_2600\` A26, BIN, ROM, F4, F6, F8, E7 or archive | `stella\Stella.exe` included. No BIOS required. |
| Commodore 64 | `commodore_64\` D64, D71, D81, G64, PRG, CRT, T64, TAP or ZIP | `vice\SDL2VICE-3.11-win64\x64sc.exe` via the optional download. |
| Amiga OCS/ECS | `amiga\` ADF, ADZ, IPF, DMS | `winuae\roms\firmware.file` or a Kickstart 1.3 ROM |
| NEC PC-FX | `nec_pcfx\` CUE with binary tracks, or ZIP | `mednafen\mednafen.exe` included. Supply [pcfx.rom](#nec-pc-fx). |
| Sega Master System | `sega_master_system\` SMS, BIN, ROM or [archives](#sega-cartridges) | `gearsystem\Gearsystem.exe` included. No extra firmware required. |
| Sega Mega Drive | `sega_megadrive\` BIN, GEN, MD, SMD, ROM or [archives](#sega-cartridges) | `blastem\blastem.exe` included. No extra firmware required. |
| Sega Dreamcast | `sega_dreamcast\` CDI, CHD, GDI, CUE, SH-4 ELF or [archives](#sega-dreamcast) | `flycast\flycast.exe` included. Uses the built-in HLE BIOS. |
| Nintendo NES | `nintendo_nes\` NES, BIN, ROM or [archives](#nintendo-nes) | `punes\punes64.exe` included. |
| Super Nintendo | `nintendo_snes\` SFC, SMC, FIG, SWC, DEM, BIN, ROM or [archives](#super-nintendo) | `bsnes\bsnes.exe` included. |
| Arcade | `mame\` ZIP sets and [Cruisin 5](#cruisin-5) | Supply `mame\mame.exe` and its dependencies. Local ZIP titles come from `mame.xml`. |

All 18 machines list local files and Pouët downloads. The twelve platforms above support playback. See the [platform and folder table](documentation/pouet.md) for all machines.

Caprice32 overrides `video.scr_window` at launch. WinUAE uses full-window mode and MAME uses `-nowindow -noswitchres`. The carousel suspends 3D rendering during play. Owl Arcade checks Escape only while its emulator owns the foreground window. It sends `WM_CLOSE` and allows 1.5 seconds for shutdown before terminating that specific process. Close the emulator normally to finish longer saves.

The installed library lives in `%LOCALAPPDATA%\Owl Arcade`. Development builds use the checkout. Set `OWL_ARCADE_HOME` to override the library root. Setup preserves user media and imported firmware on uninstall.

## Display settings

The first launch creates `owl-arcade.ini` in the library root. Edit `%LOCALAPPDATA%\Owl Arcade\owl-arcade.ini` after installation or `owl-arcade.ini` in the checkout during development. Restart Owl Arcade to apply changes.

```ini
[display]
fullscreen = true
```

`true` uses a borderless window covering the primary monitor at its current desktop resolution. `false` opens a standard 1280 × 720 window. Existing settings and additional INI sections are preserved.

The fixed camera uses a 30° vertical field of view, 14° pitch and −29° yaw. Each machine slides parallel to the image plane over 0.8 seconds. Arcade and SNK Neo Geo MVS use close-ups with the spotlight shifted towards the controls. See [lineup calibration](documentation/lineup.md) for physical dimensions, scale factors and positioning in `project/catalog.lua`.

## Build from source

Use CMake 3.21+, Visual Studio with x64 C++ tools, a Windows SDK and the HARFANG 4.0.0 workspace. The default `HARFANG_ROOT` is `C:\works\dev\harfang`. No Python installation is required.

```bat
0-build_native.bat
1-compile_resources.bat
tests\run.bat
2-start_app.bat --smoke
2-start_app.bat
```

- `native/` builds `owl_native.dll` against the Lua headers in `harfang3d/extern/lua/src` and `build/lua-cmake-bullet/extern/lua/Release/lua54.lib`. Use `-DLUA_LIB=...` to override the import library.
- Rebuild with `0-build_native.bat` for LHA/LZH support. CMake compiles [Lhasa 0.6.0](https://github.com/fragglet/lhasa/releases/tag/v0.6.0) from `native/third_party/lhasa` into the native module.
- WinHTTP handles downloads. Win32 handles process creation and polling. The module uses HARFANG's nlohmann/json and Assimp's pugixml sources. The static x64 /MD dependencies are minizip-ng, zlib, bzip2, zstd and liblzma. Their default prefix is `build/sfm/installed/x64-windows-static-md-release` under `HARFANG_ROOT`. Override with `0-build_native.bat -DDEPS_ROOT=...`.
- `install/assetc/assetc.exe` compiles `project/resources/` into `project/assets_compiled/`. The app mounts only the compiled output. `--smoke` renders the intro and all carousel entries offline with a fixed time step, then exits.
- `install/lua_bullet/hg_lua/` supplies the interpreter, launcher and runtime DLLs. The installed launcher reads `data/launcher.json` and runs `data/main.lua`.

## Export machine models

Run `pwsh -File .\5-export_models.ps1` with PowerShell 7.3+ and HARFANG's `install\gltf_exporter\gltf_exporter.exe`. Use `-Exporter` to override the executable or `-Machine apple_2_e` to export one scene.

The script compiles assets and exports each visible machine assembly from `project/resources/machines`. Each [model folder](works/models) uses the lowercase scene name with punctuation normalized to underscores. `machine.gltf` references `machine.bin` and the existing PNGs under `project/resources/props`. Keep that layout when moving files. The script restores OpenPBR material factors and writes intermediate files and logs to `build/models`. These editing assets stay outside the installer.

The [screen overlays](works/models/README.md) are edited separately in Blender. Re-exporting the machines leaves `screen.blend` and `screen.glb` untouched.

When a model folder contains `attribution.txt`, the exporter copies the credit into `asset.copyright`. Setup ships the [Sketchfab credits](#credits-and-license) in `licenses/<scene>.txt`.

### Arcade cabinet

The [Arcade folder](works/models/arcade) contains the cabinet and CRT source FBXs from `demo-shadow-2026` and its [MIT notice](works/models/arcade/demo-shadow-2026.txt). The HARFANG prop uses the original albedo and ORM maps. The two front triangles of the marquee use a second OpenPBR material that reuses the albedo as an emission map at 60 cd/m².

Run `pwsh -File .\5-export_models.ps1 -Machine arcade` to update the cabinet. If its placement changes, apply the same transform to the curved screen in Blender before exporting the overlay.

### Sega Mega Drive II

The [Mega Drive model](works/models/sega_megadrive/console.glb) contains the edited console, one inserted cartridge and two wired controllers. The shell follows the [PAL model's dimensions](https://segaretro.org/images/a/af/Sega_Service_Manual_-_Genesis_II_-_Mega_Drive_II_%28PAL%29_-_001_-_June_1993.pdf#page=3) of 220 × 212 × 59 mm. The red switches and markings follow this [reference photo](https://commons.wikimedia.org/wiki/File:SegaMegadrive2.jpg).

Edit `console.glb` in Blender and keep the embedded `markings.png` texture. Rebuild the OpenPBR prop and export the complete assembly with the shared TV.

```powershell
pwsh -File .\works\models\sega_megadrive\import.ps1
pwsh -File .\5-export_models.ps1 -Machine sega_megadrive
```

### Amiga 500 source

The [Amiga model folder](works/models/commodore_amiga_500) includes the original `a500_cpu.FBX` from *Amiga Memories* and its [MIT license](works/models/commodore_amiga_500/amiga-memories.txt). The app and installer use the baked assets in the checkout. Only texture regeneration requires Python 3, FFmpeg and [geo_ao](https://github.com/astrofra/harfang3d/tree/hg-version/tools/geo_ao) with `--surface` support. Use `-Baker` and `-Python` to override the executables.

```powershell
.\0-build_native.bat
python -m pip install numpy scipy Pillow
pwsh -File .\works\models\commodore_amiga_500\import.ps1
pwsh -File .\5-export_models.ps1 -Machine commodore_amiga_500
```

The importer converts the FBX in `build/a500`, removes collapsed cover triangles and maps 24 material slots to OpenPBR. `bake-ao.lua` joins the 23 parts in millimetres for baking and returns UV1 to each part without changing UV0 or local transforms.

`geo_ao --surface` bakes a 2048² atlas with 4 texels of padding, up to 128 rays per texel, 32 mm reach and a 4 mm curvature radius. `patina.py` raises linear visibility to the power 2.4 for the BC4 AO map. It uses signed curvature and seeded 3D noise to age the original case swatch, darken recesses and polish raised edges. The BC7 roughness map retains the FBX specular grain.

OpenPBR samples `uAmbientMap` on stage 6 using UV1 for indirect light. On both shell materials, `uOpenPBRSurface.z = 1` also routes base color and ORM to UV1. Key legends and the embossed logo normal map stay on UV0. The glTF export preserves these assignments and leaves tangent generation to the viewer.

The A500 chassis sits 6 mm above the floor in the machine scene and glTF. The monitor stays grounded.

## Build and test the installer

For a release, update `version.txt` in the repository root using `MAJOR.MINOR.PATCH`, then record the changes in `CHANGELOG.md`. The app adds the `v` prefix when displaying the version.

Use PowerShell 7 and Inno Setup 6.3+ or 7. Optional emulator downloads require Inno Setup 6.7.2+ or 7. Set `ISCC` to the compiler path if discovery fails. The script accepts `-Compiler`, `-CrtDir`, `-HarfangRoot` and `-DepsRoot` overrides.

```powershell
pwsh -NoProfile -File .\4-build_installer.ps1
pwsh -NoProfile -File .\tests\install.ps1
pwsh -NoProfile -File .\tests\install.ps1 -ImportFirmware
pwsh -NoProfile -File .\tests\install.ps1 -AppleWin -Vice
```

The build compiles the module and assets, runs offline tests and renders the museum before generating `dist\OwlArcade-Setup-x64.exe`. The installer checks use a clean Windows account, install under `build\`, run the packaged app without SDK paths and verify uninstall. The import test uses synthetic files. `-AppleWin` and `-Vice` require network access. Use `/TASKS=""` for offline setup. Silent setup accepts `/FIRMWAREDIR="C:\path\to\bin\emulators"`.

## Pouët cache

Press **F10** from the carousel. Use Up and Down to select a row, Left and Right to adjust it and Enter to confirm. Hold Left or Right to scroll through platforms or change the count faster.

1. **Update Pouët dump** checks the [official feed](https://data.pouet.net/) and indexes the latest productions locally.
2. Select a single machine, **CPC + Amiga** (default) or **All machines**. The limit applies separately to each machine (1–999, default 50). Arcade always uses its fixed selection.
3. **Most thumbs up** sorts by positive votes, then Pouët rank. **Party top 4 first** prioritizes places 1 through 4, then fills remaining slots by upvotes. Both modes include zero-vote productions if needed.
4. **Download / resume** uses the local index or fetches one if missing. The carousel pauses during the batch. Escape cancels the current job. Press Escape or F10 again to return.

![Pouët keyboard settings](img/pouet-settings.jpg)

Each machine opens on its first Pouët demo in the current order. Up and Down change the picture on the CRT. **Download / resume** caches screenshots in `db/screenshots/`. The carousel fetches missing previews in the background. Empty lists, local files and unavailable screenshots show the original boot artwork.

The menu saves `platform`, `ranking` and `limit` under `[pouet]` in `owl-arcade.ini`. Set `OWL_ARCADE_OFFLINE=1` or use `2-start_app.bat --offline` to disable menu and preview downloads. Cached images still work offline.

The hidden Lua process handles one transfer at a time. Each completed import updates `db/pouet-library.json` atomically. Repeating a batch reuses saved IDs, retries interrupted files from the start and preserves previous selections. Unreachable links are skipped. CPC and Amiga can save archives without supported media. Apple //e, Commodore 64, PC-FX, Dreamcast and the cartridge platforms skip archives without usable media and continue down the ranking. The ready count covers prepared emulator media. Files live under `roms/<platform>/_pouet/`.

The CLI defaults to CPC + Amiga and Pouët rank order. Repeat `--platform` to combine [targets](documentation/pouet.md). Rebuild the native module with `0-build_native.bat` when updating a development checkout.

```bat
3-fetch_pouet.bat --dump-only
3-fetch_pouet.bat --resume --ranking thumbs --platform all --limit 10
3-fetch_pouet.bat --resume --ranking party --platform amiga --platform amstrad_cpc --limit 50
3-fetch_pouet.bat --resume --ranking thumbs --platform amstrad_cpc --limit 10
3-fetch_pouet.bat --resume --platform nec_pcfx
3-fetch_pouet.bat --resume --ranking thumbs --platform sega_master_system --limit 50
3-fetch_pouet.bat --resume --ranking thumbs --platform sega_megadrive --limit 50
3-fetch_pouet.bat --resume --ranking thumbs --platform sega_dreamcast --limit 50
3-fetch_pouet.bat --resume --ranking thumbs --platform apple_2 --limit 50
3-fetch_pouet.bat --resume --ranking thumbs --platform nintendo_nes --limit 50
3-fetch_pouet.bat --resume --ranking thumbs --platform nintendo_snes --limit 50
3-fetch_pouet.bat --resume --platform mame
3-fetch_pouet.bat --dump C:\dumps\prods.json.gz --metadata-only --limit 10
```

The importer accepts JSON, gzip and XZ. Metadata-only mode skips media downloads. Errors are logged to `last-error.log` in the library root.

NES, Super Nintendo, Master System and Mega Drive support ZIP, LHA and LZH archives directly, including LH1 compression. Other formats (7z, TAR.GZ, TGZ and RAR) depend on Windows `tar.exe`.

### Apple //e

Select **Download AppleWin x64** in Setup. [AppleWin 1.33.0.0](https://github.com/AppleWin/AppleWin/releases/tag/v1.33.0.0) embeds firmware, so the repository and installer store only the download instructions. Setup and the development helper verify the ZIP against `bin/emulators/applewin/release.ini` and extract the x64 executable and license. AppleWin displays its license on first launch and stores settings in `applewin.ini` in the library root.

For a checkout, rebuild `owl_native.dll` with `0-build_native.bat`, then run the following command. Append `-ArchivePath C:\downloads\AppleWin1.33.0.0.zip` to install offline.

```powershell
pwsh -NoProfile -File .\bin\emulators\applewin\install.ps1
```

Select **F10 → Platform → Apple //e → Download / resume** or drop 5.25-inch images into `roms/apple_2/`. Owl Arcade boots an enhanced //e with an extended 80-column card and composite video. PAL or 50Hz filenames select 50 Hz. The default is 60 Hz. Matching `_d1` and `_d2` images mount together. Writes stay in `_temp/apple_2/drives/`. Clearing this folder resets the working disks.

### Atari VCS 2600

Use **F10 → Platform → Atari VCS 2600 → Download / resume** or drop cartridges in `roms/atari_vcs_2600/`. Enter starts [Stella 7.0](https://stella-emu.github.io/downloads.html) in full screen. Stella detects the cartridge layout and TV standard. Keep PAL, PAL60, NTSC, NTSC50 or SECAM labels in filenames when available.

Use the arrow keys to move, **Space** to fire, **F1** for Select and **F2** for Reset. **Esc** returns to Owl Arcade. Settings, nonvolatile memory and save states stay under `stella/` in the user library. See [runtime and source](bin/emulators/stella/THIRD_PARTY.md).

### Commodore 64

Select **Download VICE 3.11** in Setup. Setup and the checkout helper verify the [SDL2VICE Windows x64 ZIP](https://github.com/VICE-Team/svn-mirror/releases/tag/3.11.0) against `bin/emulators/vice/release.ini`. VICE supplies the system and drive ROMs. The repository and installer contain only the download instructions.

```powershell
pwsh -NoProfile -File .\bin\emulators\vice\install.ps1
# Offline installation from the same upstream archive
pwsh -NoProfile -File .\bin\emulators\vice\install.ps1 -ArchivePath C:\downloads\SDL2VICE-3.11-win64.zip
```

Use **F10 → Platform → Commodore 64 → Download / resume** or put files in `roms/commodore_64/`. Enter starts a full-screen PAL C64C with an 8580 SID. **Alt+N** mounts the next disk in drive 8. **Shift+Alt+N** goes back. Press **Esc** to return to Owl Arcade.

For loose disks use `Demo Side 1.d64`, `Demo Side 2.d64`, etc. Pair a PRG with a same-name `.reu` file or keep both in one ZIP. VICE uses fresh copies in `_temp/commodore_64/` on every launch. Changes to these copies are temporary.

### NEC PC-FX

Select **F10 → Platform → NEC PC-FX → Download / resume** for [PCNICCC-FX by Optimus](https://www.pouet.net/prod.php?which=92977). Owl Arcade prepares cached ZIPs offline. For local discs, place the CUE and its binary tracks together in `roms/nec_pcfx/`.

Supply a 1 MiB [PC-FX BIOS](https://mednafen.github.io/documentation/pcfx.html#Section_firmware_bios) named `pcfx.rom`. The library copy takes priority. Setup can import the second location from an existing `bin\emulators` folder.

| Location | Path |
| --- | --- |
| Installed library | `%LOCALAPPDATA%\Owl Arcade\roms\nec_pcfx\pcfx.rom` |
| Checkout or custom library | `<library>\roms\nec_pcfx\pcfx.rom` |
| Mednafen fallback | `bin\emulators\mednafen\firmware\pcfx.rom` |

Owl Arcade checks the BIOS size before fading out. A missing BIOS leaves the disc visible. Add the file and press **Enter** again. [Mednafen 1.32.1](bin/emulators/mednafen/THIRD_PARTY.md) runs in full screen with aspect correction. **Enter** maps to Run and **Escape** returns to the carousel.

### Sega Dreamcast

[Flycast 2.7](https://github.com/flyinghead/flycast/releases/tag/v2.7) runs in full screen with its HLE BIOS. No external firmware is required. The executable, license and [source details](bin/emulators/flycast/THIRD_PARTY.md) ship in `bin/emulators/flycast/`. Rebuild `owl_native.dll` with `0-build_native.bat` when updating a checkout.

Select **F10 → Platform → Sega Dreamcast → Download / resume** or place images in `roms/sega_dreamcast/`. Keep GDI and binary CUE tracks beside their descriptor. ZIP files can contain a CDI, CHD or SH-4 ELF. Filenames tagged PAL select European timing. Escape returns to the carousel.

The first launch prepares cached Pouët downloads offline. Allow up to 750 MB per expanded CD. The original archives stay in place. VMU programs and incompatible ports stay out of the selector.

### Nintendo NES

Select **F10 → Platform → Nintendo NES → Download / resume**, or copy cartridges into `roms/nintendo_nes/`. Startup prepares cached downloads offline. The importer validates [iNES](https://www.nesdev.org/wiki/INES) and [NES 2.0](https://www.nesdev.org/wiki/NES_2.0) headers, trainer and ROM sizes. Tools, NSF files and Famicom Disk System images are excluded.

[puNES 0.111](https://github.com/punesemu/puNES/releases/tag/v0.111) runs in portable full-screen mode. Filename tags PAL, NTSC, Dendy, 50Hz and 60Hz override detection. `project/nes.lua` lists PAL exceptions for Pouët releases with ambiguous headers, including [Quantum Disco Brothers](https://www.pouet.net/prod.php?which=26485) and [Kojiki](https://www.pouet.net/prod.php?which=31326). The emulator stores settings beside `punes64.exe`.

For [2A07: A Space Odyssey](https://www.pouet.net/prod.php?which=91816), the PAL CRT filter approximates the composite colour blending described in the demo's readme.

### Super Nintendo

Select **F10 → Platform → Super Nintendo**, then **Download / resume**, or copy cartridges into `roms/nintendo_snes/`. The first launch prepares existing downloads offline and preserves the originals. The importer checks reset vectors and strips copier headers from playback copies. Super Game Boy titles are excluded.

[bsnes v115](https://github.com/bsnes-emu/bsnes/releases/tag/v115) runs in full screen. PAL, NTSC, 50Hz and 60Hz filename tags override automatic region detection. Owl Arcade creates `bsnes.bml` in the library root on first use. The matching source archive and licenses ship alongside the executable.

### Sega cartridges

Select **Sega Master System** or **Sega Mega Drive** under **F10 → Platform**, then **Download / resume**. You can also drop cartridges or archives into the folders listed above.

- **Master System** uses `Gearsystem.exe --portable --fullscreen`. The first run prepares previously downloaded cartridges offline. The importer prefers SMS files and standard versions over stereoscopic variants. BIN and ROM files require a [Master System header](https://www.smspower.org/Development/ROMHeader). Short intros are padded to whole KiB on a copy. Owl Arcade creates `bin\emulators\gearsystem\config.ini` once. The initial setting is PAL (50 Hz) for demos such as Rise and Sine. Change `[Emulator] Region` to `1` for NTSC or `0` for auto detection.
- **Mega Drive** uses `blastem.exe -m gen`. The importer prefers hardware or BlastEm builds, then 50 Hz variants. It decodes interleaved SMD cartridges into raw BIN files. Sega CD, 32X and split SMD images are unsupported.

[Gearsystem 3.9.29 for Windows x64](https://github.com/drhelius/Gearsystem/releases/tag/3.9.29), its source archive and third-party notices ship in [bin/emulators/gearsystem](bin/emulators/gearsystem). The bundled YM2413 implementation carries a [noncommercial license](https://github.com/drhelius/Gearsystem/blob/3.9.29/src/audio/emu2413/LICENSE.txt).

Owl Arcade preserves the original downloads and adds `-f` only when full screen is off in BlastEm's configuration. [BlastEm 1.0.0 for Windows x64](https://www.retrodev.com/blastem/downloads.html), its licenses and the [matching source archive](https://www.retrodev.com/repos/blastem/archive/2b2a182f4522.tar.gz) ship in [bin/emulators/blastem](bin/emulators/blastem).

### Cruisin 5

1. Install [MAME](https://www.mamedev.org/release.php) 0.277 or later under `bin\emulators\mame\`. Rebuild the native module with `0-build_native.bat` when updating a development checkout.
2. Open **F10 → Platform → Arcade (MAME) → Download / resume**. Pouët lists [Cruisin 5 by Abyss](https://www.pouet.net/prod.php?which=94113) under Wild. Owl Arcade matches ID 94113 and extracts only `roms/arkcrsn5.zip` from the [final release](https://files.scene.org/view/parties/2023/revision23/wild/abyss-cruisin5-cruise_back-roms-102pct.zip).
3. Place your `arkanoid.zip` or complete `cruisin5.zip` in the library's `roms\mame\` directory. The release includes five demo ROMs. The [MAME driver](https://github.com/mamedev/mame/blob/mame0289/src/mame/taito/arkanoid.cpp) also needs three 512-byte colour PROMs.
4. Select **Arcade → Cruisin 5** and press **Enter**. Owl Arcade checks the local ZIPs again, matches PROMs by CRC32 and writes them beside the extracted ZIP in `media\cruisin5\`. Source archives remain unchanged. Missing PROMs leave the demo saved and show a prompt.

## OpenPBR migration

All scene materials and both material files use `core/shader/openpbr.hps` from HARFANG 4.0.0. Base color and opacity map to `uOpenPBRBaseColor`. ORM maps keep stage 1. Scalar occlusion and metalness map to `uOpenPBRBase.wz`, roughness to `uOpenPBRSpecular.y`. Normal maps stay at stage 2. Emissive maps use stage 4 with white emission at 100 cd/m² to retain the original gain.

The cyclorama uses the green channel of `props/cyclo/cyclo_ORM.png` for roughness. It fades from 0.30 under the machines to 0.90 behind them. Adjust this map to tune floor reflections independently of the shared shader.

`background.scn` sets the spotlight shadow range to 0.65–4.50 m and the depth bias to `5e-7`. The moving machines and lit floor span 0.75–4.37 m along the light axis. Recheck these bounds after changing the spotlight or carousel layout.

`hg.CreateForwardPipeline(2048, false)` requests a 2048² D32 spot shadow map. OpenPBR offsets receivers along their normals by two shadow texels to cover the jittered PCF samples. The offset scales with depth and cone angle, reaching 1.42 mm at 2 m for the current 20° half-angle.

In `background.scn`, distance fog blends the far cyclorama into the background from 2.6 to 4.6 scene units along the camera axis. The scene stores the fog color as linear RGB bytes (5, 8, 18) before tone mapping and gamma correction.

## CRT displays

The carousel loads each machine's `Screen.geo` and fallback `boot.png` from `project/resources/screens/<scene>/` after asset compilation. [Pouët screenshots](documentation/pouet.md#screenshots) replace `uSelfMap` at stage 4 on the selected instance. A positive `uOpenPBRSpecular.w` sets the raster line count and enables sRGB decoding, edge falloff and filtered scanlines. Zero preserves standard emission.

### Screen artwork

| Machine | Source |
| --- | --- |
| Amstrad CPC 464 | Captured locally in Caprice32 with the 64 KB model and Locomotive BASIC 1.0. |
| Apple //e | [Applesoft BASIC](https://commons.wikimedia.org/wiki/File:Applesoft_BASIC.png) example at the green prompt. |
| Arcade | Static *Ghosts ’n Goblins* frame by Capcom from `demo-shadow-2026/src/assets/props/arcade/arcade_screen/arcade_gng_screen.png`. |
| Atari 800 XL | BASIC `READY` prompt and cursor based on the [Atari XL User’s Handbook](https://www.atarimania.com/documents/Atari_XL_User_s_Handbook.pdf#page=61). |
| Atari VCS 2600 | [Fuji](https://commons.wikimedia.org/wiki/File:AtariFuji.svg) and [2600](https://commons.wikimedia.org/wiki/File:Logo_Atari_2600.svg) marks by Atari, vector by Perhelion. |
| Commodore 64 | Cursor-on frame of [C64 startup](https://commons.wikimedia.org/wiki/File:C64_startup_animiert.gif) by Gedeon. |
| Amiga 500 | [Kickstart 1.3 Workbench disk prompt](https://commons.wikimedia.org/wiki/File:Kickstart1_3.png) by Perhelion, centered on a white 320 × 200 raster and doubled with nearest-neighbor sampling. The adapted artwork retains the [CC BY-SA 2.5](https://creativecommons.org/licenses/by-sa/2.5/) license. |
| Amiga CD32 | Commodore [Amiga CD32 logo](https://commons.wikimedia.org/wiki/File:Commodore_Amiga_CD32_logo-01-01-01.svg). |
| NEC PC-FX | NEC [PC-FX wordmark](https://commons.wikimedia.org/wiki/File:PC-FX_textlogo.svg). |
| Nintendo NES | Nintendo [Entertainment System logo](https://commons.wikimedia.org/wiki/File:NES_logo.svg). |
| SNK Neo Geo MVS | Static SNK game frame from the source cabinet's `images.jpg`, displayed on a separate curved mesh. |
| Sega Dreamcast | Sega [Dreamcast logo](https://commons.wikimedia.org/wiki/File:Dreamcast_logo.svg) by Kenji Eno. |
| Sega Master System | North American [Master System logo](https://commons.wikimedia.org/wiki/File:Sega_Master_System.svg) by RilennEdits. |
| Sega Mega Drive | [SEGA wordmark](https://commons.wikimedia.org/wiki/File:SEGA_logo.svg) on a white screen. The same mark appears on the console, controllers and cartridge. |
| Sharp X68000 | Sharp Corporation [X68000 wordmark](https://commons.wikimedia.org/wiki/File:Logo_X68000.png) via Fredscare. |
| Sinclair ZX Spectrum 128K | Start menu with Tape Loader selected, typeset from the [Spectrum 128 Introduction](https://www.retromaniek.pl/wp-content/uploads/2019/01/Spectrum-128-Introduction.pdf#page=6). |
| Super Nintendo | Nintendo [four-color symbol](https://commons.wikimedia.org/wiki/File:Super_Famicom_logo.svg) and [wordmark](https://commons.wikimedia.org/wiki/File:Super_Nintendo_Entertainment_System_logo.svg) by Apollolux. |
| Tandy TRS-80 III | BASIC prompt typeset from [Getting Started, Models III and IV](https://files.eric.ed.gov/fulltext/ED297689.pdf#page=41). |

The logo layouts are custom title cards. The other images from Wikimedia Commons are marked as public domain or CC0. Trademarks belong to their respective owners.

## Credits and license

GPLv3. Concept, code and layout by [Astrofra](https://github.com/astrofra). NEC PC-FX by [Mindtrust](https://sketchfab.com/mindrust). Amstrad CPC by [ebanimations](https://sketchfab.com/ebanimations).

Original Sega Mega Drive 3D model by [siseneg-ages](https://www.cgtrader.com/designers/siseneg-ages), adapted for Owl Arcade.

These Sketchfab models use [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Owl Arcade converts their materials to OpenPBR and adds displays from the project.

| Model | Artist | Changes |
| --- | --- | --- |
| [Atari 800 XL](https://sketchfab.com/3d-models/atari-800-xl-4c13f37ab16a4bf7b5fee746cbe3634d) | [devilmarkus](https://sketchfab.com/devilmarkus) | Scaled the case, beveled the keys and front panel, applied weighted normals and resized textures. The artist credits an earlier STL without naming its author. |
| [Retro console Amiga CD32](https://sketchfab.com/3d-models/retro-console-amiga-cd32-db60410314e1467381d3751c213c3696) | [Scar56](https://sketchfab.com/Scar56) in the archive, [Zgon](https://sketchfab.com/Z-gon) on Sketchfab | Rotated and scaled the console and resized textures. |
| [NES Console and Controller](https://sketchfab.com/3d-models/nes-console-and-controller-ffd427134d5e44b4850628030aa66236) | [Daz (Darren.Hogan)](https://sketchfab.com/Darren.Hogan) | Baked transforms, merged identical UV sets and resized textures. |
| [SNK Neo-Geo MVS Arcade Cabinet](https://sketchfab.com/3d-models/snk-neo-geo-mvs-arcade-cabinet-game-ready-prop-030393a473044ef88ddda10b2ed5309f) | [Ricardo Reis dos Santos](https://sketchfab.com/KingRichard3d) | Rebuilt 15 buttons and two joysticks, added bevels and weighted normals, separated the curved glass and lit the marquee. |
| [Sega Dreamcast](https://sketchfab.com/3d-models/sega-dreamcast-f82d99e4739e42f4abfc37cb97918cfc) | [Zerescas](https://sketchfab.com/zerescas) | Scaled the console, merged identical UV sets, resized textures, made the shell opaque and lit the power indicator. |
| [Sega Master System](https://sketchfab.com/3d-models/sega-master-system-0ec998c9b9de4e7f956cab56bbca3c0f) | [dark_igorek](https://sketchfab.com/dark_igorek) | Removed the presentation floor, baked transforms and packed the resized texture maps. |
| [Sharp X68000](https://sketchfab.com/3d-models/sharp-x68000-6f3785f6d89b4907a1830d4ec921cbcd) | [MATT (hendanagugar)](https://sketchfab.com/hendanagugar) | Baked the tower transforms and extracted the embedded maps. |
| [ZX Spectrum 128K](https://sketchfab.com/3d-models/zx-spectrum-128k-computer-e9431d5bc4a84ff789b9553cbc3f9f3b) | [dark_igorek](https://sketchfab.com/dark_igorek) | Removed the presentation card, merged identical UV sets and resized maps. |

Additional models by Georg Klein, Darren.Hogan, Dekogon, kotkozyrkov, pbr3d, Gamereadyassets, cggoor, Shrednector, Tornado Studio, Attilad and abramsdesign. Sounds by DWOBoyle, neezen, schluppipuppie and Speedenza.
