# Pouët download targets

F10 follows the carousel order. The CLI and `[pouet] platform` use the folder keys below. `both` selects CPC and Amiga OCS/ECS. `all` visits every machine once. The limit applies per machine. **Party top 4 first** prioritizes places 1–4, then considers every remaining eligible ID by thumbs up. Unavailable links and incompatible media do not fill slots. Small or curated catalogues may end below the requested count. Previously saved titles remain available.

The carousel sorts the local library independently. **Top rated** uses votes, then release date. **Newest** reverses these criteria. Natural title order breaks ties. The local dump supplies dates and refreshes votes and best competition places for older libraries. [Pouët’s special codes 97–99](https://github.com/psenough/pouet.net/blob/master/submitprod.php#L518-L520) count as unplaced.

| F10 | CLI key and folder under `roms/` | Pouët category or curated production IDs |
|---|---|---|
| Amstrad CPC | `amstrad_cpc` | Amstrad CPC |
| Apple //e | `apple_2` | Apple II |
| Arcade (MAME) | `mame` | [94113](https://www.pouet.net/prod.php?which=94113), fixed for both rankings |
| Atari 800 XL | `atari_800_xl` | Atari XL/XE |
| Atari VCS 2600 | `atari_vcs_2600` | Atari VCS |
| Commodore 64 | `commodore_64` | Commodore 64 |
| Amiga OCS/ECS | `amiga` | Amiga OCS/ECS |
| Commodore Amiga CD32 | `commodore_amiga_cd32` | 58436, 68766, [75945](https://www.pouet.net/prod.php?which=75945), 88948 |
| NEC PC-FX | `nec_pcfx` | [PCNICCC-FX, 92977](https://www.pouet.net/prod.php?which=92977) |
| Nintendo NES | `nintendo_nes` | NES/Famicom |
| SNK Neo Geo MVS | `snk_neo_geo_mvs` | [59253](https://www.pouet.net/prod.php?which=59253), 66697, [93289](https://www.pouet.net/prod.php?which=93289) |
| Sega Dreamcast | `sega_dreamcast` | Dreamcast |
| Sega Master System | `sega_master_system` | SEGA Master System |
| Sega Mega Drive | `sega_megadrive` | SEGA Genesis/Mega Drive |
| Sharp X68000 | `sharp_x68000` | 94992, 94996, 105713 |
| Sinclair ZX Spectrum 128K | `sinclair_zx_spectrum_128k` | ZX Spectrum |
| Super Nintendo | `nintendo_snes` | SNES/Super Famicom |
| Tandy TRS-80 III | `tandy_trs_80` | [Z80 titles](https://demozoo.org/platforms/101/) selected from TRS-80/CoCo/Dragon in [media.lua](../project/media.lua) |

The importer reads the dump once. Exact category matches include future releases. Curated IDs take precedence over shared tags, so a CD32 disc tagged OCS/ECS goes only to CD32. Extend the ID sets in [media.lua](../project/media.lua) or [arcade.lua](../project/arcade.lua) and bump `index_version` in [pouet.lua](../project/pouet.lua) to rebuild the local index on resume.

CPC, Apple //e, Atari VCS, C64, Amiga OCS/ECS, MAME, PC-FX, Master System, Mega Drive, Dreamcast, NES and Super Nintendo prepare emulator media. Startup checks existing Apple II, C64, PC-FX, Dreamcast and cartridge downloads offline. A file without usable media stays on disk and does not count towards the target. NES imports skip direct FDS, NSF and NSFE links. SNES imports skip direct Game Boy links. Other platforms keep the original download under `_pouet/<id>-<slug>/` and show it in the carousel. Multi-platform releases use the primary download URL from the dump.

[Atari VCS](../project/vcs.lua) checks raw image sizes and looks for a 6507 reset vector in cartridge address space. The importer accepts mirrored intros down to 32 bytes and prefers Stella or emulator builds when an archive contains multiple editions. It preserves mapper extensions and TV labels for Stella. Tools and images without a usable cartridge stay on disk and do not count toward the requested total.

Known issue with [Rotor](https://www.pouet.net/prod.php?which=68494) on Stella 7.0. The NTSC cartridge starts and displays credits, but the screen stays black for extended intervals. A successful cartridge import only confirms that Stella can load the image.

[Commodore 64](../project/c64.lua) selects media from one release folder, sorts numbered disk sides and saves the ordered paths in `filename`. Missing sides are restored from the cached ZIP. VICE loads a drive 8 fliplist and restores true drive emulation after the initial load. PRG sets can include a 128 KiB to 16 MiB REU image, including [BluREU](https://www.pouet.net/prod.php?which=54575). [Freespin](https://www.quiss.org/freespin/) generates video on the 1541 serial lines, outside the C64 video output shown by VICE.

[PC-FX](../project/pcfx.lua) targets PCNICCC-FX in the Wild category. F10 skips ranking and count for this single production. The importer validates the PC-FX boot signature in Mode 1 data tracks, preserves the CD audio track and extracts only files referenced by the CUE. Startup repairs missing tracks from the original ZIP. The saved disc counts as ready once a [user BIOS](../README.md#nec-pc-fx) of the expected size is present.

[Dreamcast](../project/dreamcast.lua) checks DiscJuggler session offsets, CHD headers and little-endian SH-4 ELF segments. A ZIP can contain one nested Dreamcast ZIP. Large discs stream to a temporary file with a 1.5 GiB limit and CRC verification before publication. TAR.GZ, TGZ and TAR.BZ2 use Windows `tar.exe` for individual members up to 32 MiB.

The importer builds two-session CUEs from the original tracks of [Wobble](https://www.pouet.net/prod.php?which=54656) and [Aona](https://www.pouet.net/prod.php?which=63845). Only known Pouët ID and CRC32 pairs qualify for a raw BIN to ELF wrapper. Tiny intros that expect a loader-provided framebuffer get a 640×480 RGB565 startup routine.

Flycast uses VGA and framebuffer emulation for [Sinus Experiment](https://www.pouet.net/prod.php?which=7405). [Luftvarg](https://www.pouet.net/prod.php?which=5198) produced a black screen in 2.7 and remains outside the BIN allowlist.

[Apple II](../project/apple2.lua) selects the boot disk from each ZIP, pairs matching disk names and checks WOZ checksums when present. For known DOS 3.3 releases, the Pouët ID and disk CRC32 must both match before the working copy gets an automatic RUN or BRUN command. [Squares](https://www.pouet.net/prod.php?which=57395) has a dedicated loader for its uncompressed SYSTEM file inside SQUARES.BXY. Other Binary II archives are unsupported.

WinHTTP streams media over 512 KiB to a temporary file. CD32, PC-FX and Dreamcast accept up to 1 GiB per response, other machines up to 128 MiB. The importer checks the transfer length when available and reads the ZIP directory before publishing a ZIP. Resume retries the interrupted file and keeps completed titles.

## Screenshots

The local dump supplies each production's `screenshot` URL. Existing libraries migrate offline. Download and resume jobs save the media first, then validate the image with HARFANG and publish it under `db/screenshots/<id>.<ext>`. PNG, JPEG and GIF (first frame) share one cache across platforms. Failed previews leave the media and ready count intact.

After 140 ms on an uncached selection, a hidden Lua worker downloads the image over HTTPS. If the manifest lacks a URL, the worker queries the [Pouët API](https://api.pouet.net/v1/prod/?id=94113) by ID. Only the current selection can update the screen. Offline and smoke runs use the cache and boot artwork exclusively.
