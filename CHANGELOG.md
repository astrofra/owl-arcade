# Changelog

## Unreleased

- Use a lighter shade of the carousel blue for the owl's eyes, loading bar, settings selection and download progress.
- Fade to black before launching Caprice32, WinUAE or MAME in full screen. Escape returns to the selected title with a fade-in. Shift+Escape quits Owl Arcade.
- Align the F10 Settings shortcut and the version number along the bottom of the carousel in Roboto Medium Italic.
- Open Pouët settings with F10. Choose CPC, Amiga or both, a per-platform target and a ranking by positive votes or top-four party results. Replace automatic startup downloads with explicit, cancellable batches that preserve existing media and resume by production ID.
- Seat the Super Nintendo cartridge in the open slot. Keep it independently movable in Blender, HARFANG and glTF.
- Add four display-only consoles with OpenPBR materials, logo screens, editable glTF assemblies and installed model credits. The Amiga CD32 and Dreamcast sit alongside a NES with one wired controller and a Master System with two pads, two cards and a cartridge.
- Add the Atari 800 XL, Sharp X68000 and Sinclair ZX Spectrum 128K to the carousel with static CRT screens. Include model credits in glTF exports and Setup.
- Bevel the Atari keys and front panel and apply weighted normals in Blender to remove diagonal highlights.
- Add a display-only Sega Mega Drive II with a SEGA logo screen, two six-button pads and an inserted cartridge. Include the standalone GLB and the full glTF assembly.
- Show the Kickstart 1.3 hand and Workbench disk on the Amiga 500 CRT in the carousel and the glTF overlay.
- Tighten the spotlight shadow range to 0.70–4.50 m. Replace the Amiga floor mask with real-time shadows by lifting the chassis 6 mm and easing the light 7° towards the keyboard. Ground the monitor and its CRT overlay.
- Deepen Amiga 500 contact shadows and use surface curvature to weather the plastic, darken recesses and polish raised edges in OpenPBR and glTF.
- Add the *Ghosts ’n Goblins* cabinet to the MAME entry with a backlit marquee, curved CRT and dedicated camera framing.
- Bake contact shadows across the 23 Amiga 500 parts with HARFANG's `geo_ao`. Share the UV1 occlusion atlas between OpenPBR and glTF.
- Add the Amiga 500 from *Amiga Memories* to the carousel and glTF assembly, with OpenPBR plastics, key legends, an embossed case logo and a lit power indicator.
- Default to a borderless window at the primary monitor's desktop resolution. Set `fullscreen = false` under `[display]` in `owl-arcade.ini` to use a 1280 × 720 window.
- Scale menu and logo text to the display resolution.
- Show an animated owl and loading bar, hold the logo for three seconds after loading, then fade into the first machine. Space and arrow keys skip the intro.
- Animate machine names and title lists, highlight the selection and scroll smoothly across list boundaries.
- Export all nine HARFANG machine scenes to glTF 2.0 for editing.
- Add UV-mapped screen overlays and editable Blender files with alignment grids.
- Show static boot prompts, logo cards and arcade artwork on the CRTs, with filtered scanlines and wider framing for the PC-FX and SNES.
- Fade the cyclorama from a satin floor to a matte backdrop to remove the horizontal band and retain subtle screen-space reflections.
- Match distance fog to the blue backdrop behind the machines.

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
