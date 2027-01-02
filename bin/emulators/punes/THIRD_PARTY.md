# puNES 0.111 for Windows x64

- [OpenGL build](https://github.com/punesemu/puNES/releases/download/v0.111/punes-0.111-x86_64-win-opengl.zip) by Fabio Cavallo (FHorse). SHA-256 `dc48445f0fb0923593b4443cdfa20a6e1e5f1eec6e80e7c8f5ee106c163ab44d`.
- [Upstream source](https://github.com/punesemu/puNES/archive/refs/tags/v0.111.tar.gz) in `puNES-src-v0.111.tar.gz`. SHA-256 `d7cbe303d211bf20b12448a674b17539f8d7c465e465d153585d9dcea915916c`. See `COPYING.txt` (GPL version 2 or later) and the build instructions in the archive.
- Owl Arcade supplies unpacked cartridges. The optional 7-Zip DLL is omitted. The executable, database, DIP settings and runtime libraries are unmodified.
- The source archive includes FFmpeg 4.4.1 and its dependencies in `src/extra/windows/ffmpeg/src`. See `FFmpeg-LICENSE.md`, `GPLv3.txt` and `FFmpeg-LGPLv2.1.txt`.
- [MinGW-w64 winpthreads](https://github.com/mingw-w64/mingw-w64/tree/master/mingw-w64-libraries/winpthreads) is covered by `winpthreads-COPYING.txt`. The OpenGL build uses the NVIDIA Cg 3.1 runtime from the puNES distribution.
