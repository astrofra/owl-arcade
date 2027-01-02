# Changelog

## Unreleased

- Show party places and upvotes in aligned columns. Press Space to switch between top rated and newest, and Enter to launch. Party downloads now fill remaining slots by upvotes.

- Show the selected Pouët demo on each machine's CRT. Cache screenshots during downloads, fetch missing previews in the background and keep the original boot artwork as a fallback.

- Bundle Stella 7.0 for Atari VCS 2600. Prepare cached cartridges offline, select emulator builds, detect PAL and NTSC timing and launch in full screen.

- Launch Commodore 64 productions in VICE 3.11. Add a verified optional download, prepare cached releases offline and handle multiple disk sides, cartridges, tapes and REU images.

- Bundle Mednafen 1.32.1 for NEC PC-FX. Prepare PCNICCC-FX and local CUE/BIN discs, preserve CD audio and detect a manually supplied BIOS before launch.

- Bundle Flycast 2.7 for Sega Dreamcast. Prepare existing Pouët discs and SH-4 intros offline, stream large ZIP members to disk and launch in full screen with the built-in HLE BIOS.

- Launch Apple //e demos in AppleWin x64. Add a verified optional installer download, prepare cached disks offline, mount two-disk sets and automate known DOS 3.3 startup prompts on working copies.

- Bundle puNES 0.111 for Nintendo NES. Prepare cached iNES and NES 2.0 cartridges offline and apply PAL timing to demos with ambiguous headers.

- Bundle bsnes v115 for Super Nintendo. Prepare cached cartridges offline, read legacy LH1 archives and launch in full screen with automatic region detection or PAL/NTSC filename overrides.

- Bundle Gearsystem 3.9.29 for Sega Master System and launch in full screen at 50 Hz by default. Prepare existing Pouët downloads offline and keep the original archives.
- Download Pouët productions for all 18 carousel machines. Select one machine or **All machines** in F10, or use `--platform all`. Browse the 14 new libraries without an emulator.
- Stream large disc archives to disk and retry temporary Windows file locks when saving downloads and progress.
- Wait for Owl Arcade to regain focus and a usable framebuffer after emulator exit. Hold black for 150 ms, then fade the carousel and text in together over 900 ms.
- Bundle BlastEm 1.0.0 for Windows x64 in the repository and installer. Launch Sega Mega Drive cartridges in full screen and press Escape to return to the carousel.
- Add Sega Mega Drive to F10 and `--platform sega_megadrive` to the Pouët importer. Rank by votes or party results, resume downloads and prefer hardware ROMs in multi-build archives.
- Tighten spotlight contact shadows with a 2048² D32 map, lower depth bias and a two-texel normal offset in OpenPBR.
- Show release years beside demo titles. Update existing libraries from the local Pouët dump and read local arcade years from MAME XML.
- Add **Arcade (MAME)** to F10 and `--platform mame` to the Pouët importer. Import [Cruisin 5 by Abyss](https://www.pouet.net/prod.php?which=94113) by ID, verify the demo ROMs and load the three colour PROMs from a local `arkanoid.zip` or `cruisin5.zip`.
- Add the SNK Neo Geo MVS display cabinet with rounded buttons, rebuilt joysticks, weighted normals and a separate curved screen.
- Fix the camera across all 18 machines. Slide models parallel to the screen with less motion blur.
- Calibrate chassis scale from [hardware measurements](documentation/lineup.md), standardize shared TV sizes and align the projected silhouettes.
- Frame both arcade cabinets from the marquee to the coin slots. Shift the existing spotlight towards the controls and restore its position for the other machines.

## 1.1.0 — 2027-01-01

### Pouët library

- Open settings with F10 to update the production index and download 1–999 productions per platform. Choose Amstrad CPC, Amiga OCS/ECS or both.
- Rank by positive votes or the best party result from first to fourth place. Positive votes break party ties.
- Start downloads on demand. Escape cancels the batch. Resume by production ID, keeping completed imports and restarting any interrupted file.

### Display and controls

- Start in a borderless window at desktop resolution. Set `fullscreen = false` under `[display]` in `owl-arcade.ini` for a 1280 × 720 window.
- Hold the animated owl logo for three seconds after loading, then fade into the carousel. Space or an arrow key skips the intro.
- Animate machine names and title lists, scale text with the display and align the F10 shortcut and version in Roboto Medium Italic. The logo, settings and progress bars share a blue accent.
- Fade to black before launching Caprice32, WinUAE or MAME in full screen. Escape closes the active emulator and fades back to the same title. Shift+Escape quits Owl Arcade.

### Machines and artwork

- Expand the carousel to 17 machines. New display models include the Atari 800 XL, Sharp X68000, ZX Spectrum 128K, Mega Drive II, Amiga CD32, NES, Dreamcast and Master System. Include model credits in glTF exports and Setup.
- Add the *Amiga Memories* A500 with the Kickstart 1.3 disk prompt. Bake ambient occlusion across 23 parts on UV1 and use surface curvature for worn plastic and polished edges.
- Add the *Ghosts ’n Goblins* cabinet to the MAME entry with a backlit marquee, curved CRT and dedicated camera framing.
- Bevel the Atari keyboard and front panel and apply weighted normals. Seat the SNES cartridge in its slot and keep it independently movable in Blender, HARFANG and glTF.
- Export editable glTF 2.0 assemblies and UV-mapped screen overlays. Replace calibration grids with boot prompts, console logos and arcade artwork. Add filtered CRT scanlines and widen the framing for the PC-FX and SNES.
- Blend the matte cyclorama into the blue backdrop with distance fog while retaining subtle floor reflections. Tighten the spotlight clipping range to 0.70–4.50 m and replace the A500 floor mask with real-time shadows.

## 1.0.1 — 2027-01-01

- Display the version in the bottom-right corner of the museum window.
- Use the root `version.txt` for the Lua interface, HTTP user agent and Inno Setup metadata.
- Check that the installer, Windows app registration and running application report the same version.

## 1.0.0 — 2027-01-01

- Ported the museum, emulator launchers and Pouët cache to Lua 5.4 and HARFANG 4.0.0.
- Converted 169 materials to OpenPBR and adjusted the camera framing.
- Added a native Windows module for process control, HTTP, JSON, compressed archives and MAME XML.
- Moved Pouët updates to a background process and added offline mode.
- Added an x64 Inno Setup installer with Caprice32, WinUAE and optional firmware import.
