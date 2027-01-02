# Run in a separate PowerShell process after building the installer.
param([switch]$ImportFirmware, [switch]$AppleWin, [switch]$Vice, [string]$SetupPath)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$setup = if ($SetupPath) { (Resolve-Path -LiteralPath $SetupPath).Path } else { "$root\dist\OwlArcade-Setup-x64.exe" }
$version = (Get-Content -LiteralPath "$root\version.txt" -Raw).Trim()
# Inno Setup pads the text version in the Windows version resource.
if ((Get-Item -LiteralPath $setup).VersionInfo.ProductVersion.Trim() -ne $version) {
    throw "Installer version differs from version.txt ($version)."
}
$key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{6B191B12-E9C7-41A6-8663-14017F5344B5}_is1'
if (Test-Path -LiteralPath $key) { throw 'Use a clean test account. Owl Arcade is already installed.' }

$work = New-Item -ItemType Directory -Path "$root\build\install-$([guid]::NewGuid())"
$app = "$work\Owl Arcade"
$env:OWL_ARCADE_HOME = "$work\User Library"
$env:OWL_ARCADE_SMOKE = '1'
$env:HARFANG_ROOT = $null
$env:LUA_CPATH = $null
$env:LUA_PATH = $null

function Invoke-TestProcess([string]$File, [string]$Directory, [string]$Arguments = '') {
    $options = @{FilePath=$File; WorkingDirectory=$Directory; PassThru=$true; WindowStyle='Hidden'}
    if ($Arguments) { $options.ArgumentList = $Arguments }
    $process = Start-Process @options
    if (!$process.WaitForExit(120000)) { throw "Timeout running $File" }
    if ($process.ExitCode -ne 0) { throw "$File exited with $($process.ExitCode)" }
}

Write-Host "Testing $setup in $work"
$flags = '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART'
$selected = @(if ($AppleWin) { 'applewin' }; if ($Vice) { 'vice' })
$tasks = '/TASKS="' + ($selected -join ',') + '"'
$extra = ''
if ($ImportFirmware) {
    $src = "$work\Mock emulators"
    foreach ($folder in 'caprice\rom','winuae\roms','mednafen\firmware') {
        New-Item -ItemType Directory -Force "$src\$folder" | Out-Null
    }
    Set-Content -LiteralPath "$src\caprice\rom\cpc6128.rom" -Value 'fixture'
    Set-Content -LiteralPath "$src\winuae\roms\firmware.file" -Value 'fixture'
    Set-Content -LiteralPath "$src\mednafen\firmware\pcfx.rom" -Value 'fixture'
    $extra = "/FIRMWAREDIR=""$src"""
}
Invoke-TestProcess $setup $root "$flags $tasks /NOICONS /DIR=""$app"" /LOG=""$work\install.log"" $extra"
try {
    if ((Get-Content -LiteralPath "$app\version.txt" -Raw).Trim() -ne $version -or
        (Get-ItemPropertyValue -LiteralPath $key -Name DisplayVersion) -ne $version) {
        throw "Installed version differs from version.txt ($version)."
    }
    foreach ($path in 'OwlArcade.exe','owl_native.dll','CHANGELOG.md','data\assets_compiled\background.scn',
        'data\screenshots.lua','data\fetch_screenshot.lua',
        'data\apple2.lua','bin\emulators\applewin\install.ps1','bin\emulators\applewin\release.ini',
        'data\c64.lua','bin\emulators\vice\install.ps1','bin\emulators\vice\release.ini',
        'data\vcs.lua','bin\emulators\stella\Stella.exe','bin\emulators\stella\SDL2.dll',
        'bin\emulators\stella\License.txt','bin\emulators\stella\Copyright.txt','bin\emulators\stella\README-SDL.txt',
        'bin\emulators\stella\SDL2-LICENSE.txt','bin\emulators\stella\stella-7.0-src.tar.xz','bin\emulators\stella\THIRD_PARTY.md',
        'bin\emulators\stella\msvcp140.dll','bin\emulators\stella\vcruntime140.dll','bin\emulators\stella\vcruntime140_1.dll',
        'data\dreamcast.lua','data\archive_reader.lua','bin\emulators\flycast\flycast.exe',
        'data\pcfx.lua','bin\emulators\mednafen\mednafen.exe','bin\emulators\mednafen\SDL2.dll',
        'bin\emulators\mednafen\libcharset-1.dll','bin\emulators\mednafen\libgcc_s_seh-1.dll',
        'bin\emulators\mednafen\libiconv-2.dll','bin\emulators\mednafen\COPYING',
        'bin\emulators\mednafen\Documentation\mednafen.html','bin\emulators\mednafen\Documentation\pcfx.html',
        'bin\emulators\mednafen\mednafen-1.32.1.tar.xz','bin\emulators\mednafen\THIRD_PARTY.md',
        'bin\emulators\flycast\LICENSE','bin\emulators\flycast\THIRD_PARTY.md','bin\emulators\flycast\flycast-src-v2.7.tar.gz',
        'licenses\demo-shadow-2026.txt','data\assets_compiled\machines\arcade.scn',
        'data\assets_compiled\props\arcade\arcade_42.geo','data\assets_compiled\props\arcade\arcade_orm.png',
        'data\assets_compiled\screens\arcade\Screen.geo','data\assets_compiled\screens\arcade\boot.png',
        'data\assets_compiled\machines\sega_master_system.scn','data\assets_compiled\props\sega_master_system\sega_master_system.scn',
        'data\assets_compiled\screens\sega_master_system\Screen.geo','data\assets_compiled\screens\sega_master_system\boot.png',
        'data\assets_compiled\machines\sega_megadrive.scn','data\assets_compiled\props\sega_megadrive\sega_megadrive.scn',
        'data\assets_compiled\props\sega_megadrive\MD_Chassis.geo','data\assets_compiled\props\sega_megadrive\markings.png',
        'data\assets_compiled\screens\sega_megadrive\Screen.geo','data\assets_compiled\screens\sega_megadrive\boot.png',
        'data\assets_compiled\props\snes\SNES_42.geo','data\assets_compiled\props\snes\SNES_Cartridge.geo',
        'data\nes.lua','data\assets_compiled\machines\nintendo_nes.scn',
        'bin\emulators\punes\GPLv3.txt','bin\emulators\punes\winpthreads-COPYING.txt','bin\emulators\punes\THIRD_PARTY.md',
        'bin\emulators\punes\punes64.exe','bin\emulators\punes\nes20db.xml','bin\emulators\punes\dip.cfg',
        'bin\emulators\punes\avcodec-58.dll','bin\emulators\punes\avformat-58.dll','bin\emulators\punes\avutil-56.dll',
        'bin\emulators\punes\cg.dll','bin\emulators\punes\cgGL.dll','bin\emulators\punes\libwinpthread-1.dll',
        'bin\emulators\punes\swresample-3.dll','bin\emulators\punes\swscale-5.dll','bin\emulators\punes\COPYING.txt',
        'bin\emulators\punes\FFmpeg-LGPLv2.1.txt','bin\emulators\punes\FFmpeg-LICENSE.md','bin\emulators\punes\puNES-src-v0.111.tar.gz',
        'data\cartridge.lua','data\snes.lua','licenses\lhasa.md','data\assets_compiled\machines\nintendo_snes.scn',
        'bin\emulators\bsnes\bsnes.exe','bin\emulators\bsnes\settings.bml','bin\emulators\bsnes\Database\Super Famicom.bml',
        'bin\emulators\bsnes\bsnes-src-v115.tar.gz','bin\emulators\bsnes\LICENSE.txt','bin\emulators\bsnes\GPLv3.txt',
        'licenses\amiga-memories.txt','data\assets_compiled\props\a500_cpu\a500_cpu.scn',
        'data\assets_compiled\props\a500_cpu\a500_ao.png',
        'data\assets_compiled\props\a500_cpu\amiga_case_grey-light.png','data\assets_compiled\props\a500_cpu\case_orm.png',
        'data\assets_compiled\props\a500_cpu\case_normal.png','data\assets_compiled\props\a500_cpu\keys_light.png',
        'data\settings.lua','data\splash.lua','data\assets_compiled\core\shader\splash.fsb','data\assets_compiled\core\shader\splash.vsb',
        'data\library_menu.lua','data\assets_compiled\core\shader\library.fsb','data\assets_compiled\core\shader\library.vsb',
        'data\emulator.lua','data\sega.lua','data\assets_compiled\core\shader\fade.fsb','data\assets_compiled\core\shader\fade.vsb',
        'data\assets_compiled\fonts\ROBOTO-BLACK.TTF','data\assets_compiled\fonts\ROBOTO-LIGHT.TTF',
        'data\assets_compiled\fonts\ROBOTO-MEDIUMITALIC.TTF',
        'data\assets_compiled\fonts\IBMPlexMono-SemiBold.ttf','data\assets_compiled\fonts\MaterialIcons-Regular.ttf',
        'licenses\IBMPlexMono-OFL.txt','licenses\MaterialIcons-LICENSE.txt',
        'bin\emulators\gearsystem\Gearsystem.exe','bin\emulators\gearsystem\SDL3.dll','bin\emulators\gearsystem\COPYING.txt',
        'bin\emulators\gearsystem\YM2413-LICENSE.txt','bin\emulators\gearsystem\Gearsystem-src-3.9.29.tar.gz',
        'bin\emulators\blastem\blastem.exe','bin\emulators\blastem\SDL2.dll','bin\emulators\blastem\rom.db',
        'bin\emulators\blastem\default.cfg','bin\emulators\blastem\systems.cfg','bin\emulators\blastem\COPYING.txt',
        'bin\emulators\blastem\shaders\default.v.glsl','bin\emulators\blastem\blastem-src-2b2a182f4522.tar.gz',
        'data\assets_compiled\core\shader\openpbr.hps','bin\emulators\caprice\cap32.exe','bin\emulators\winuae\winuae64.exe') {
        if (!(Test-Path -LiteralPath "$app\$path")) { throw "Missing $path" }
    }
    if (Test-Path -LiteralPath "$app\data\assets_compiled\props\a500_cpu\contact.png") { throw 'Obsolete A500 floor mask.' }
    foreach ($credit in Get-ChildItem -Path "$root\works\models\*\attribution.txt" -File) {
        $id = $credit.Directory.Name
        foreach ($path in "licenses\$id.txt", "data\assets_compiled\machines\$id.scn",
            "data\assets_compiled\props\$id\$id.scn", "data\assets_compiled\screens\$id\boot.png",
            "data\assets_compiled\screens\$id\Screen.geo") {
            if (!(Test-Path -LiteralPath "$app\$path")) { throw "Missing $path" }
        }
        if ((Get-FileHash -LiteralPath $credit.FullName).Hash -ne (Get-FileHash -LiteralPath "$app\licenses\$id.txt").Hash) {
            throw "Incorrect installed attribution for $id"
        }
    }
    $appleDir = "$app\bin\emulators\applewin"
    $appleExe = "$appleDir\AppleWin-x64.exe"
    if ($AppleWin) {
        $release = Get-Content -LiteralPath "$appleDir\release.ini" | Select-Object -Skip 1 | Out-String | ConvertFrom-StringData
        if ((Get-FileHash -LiteralPath $appleExe).Hash -ne $release.ExeSHA256) { throw 'Incorrect AppleWin executable.' }
        if (!(Test-Path -LiteralPath "$appleDir\GNU General Public License.txt")) { throw 'Missing AppleWin license.' }
        if (@(Get-ChildItem -LiteralPath $appleDir -File -Recurse).Count -ne 4) { throw 'Unexpected AppleWin files.' }
    } elseif (Test-Path -LiteralPath $appleExe) { throw 'AppleWin downloaded without the optional task.' }
    $viceDir = "$app\bin\emulators\vice\SDL2VICE-3.11-win64"
    if ($Vice) {
        $release = Get-Content -LiteralPath "$viceDir\..\release.ini" | Select-Object -Skip 1 | Out-String | ConvertFrom-StringData
        if ((Get-FileHash -LiteralPath "$viceDir\x64sc.exe").Hash -ne $release.ExeSHA256) { throw 'Incorrect x64sc executable.' }
        foreach ($name in 'COPYING','C64\basic-901226-01.bin','DRIVES\dos1541-325302-01+901229-05.bin','hotkeys\hotkeys-fliplist.vhk','SDL2.dll') {
            if (!(Test-Path -LiteralPath "$viceDir\$name")) { throw "Missing VICE file $name." }
        }
        if (@(Get-ChildItem -LiteralPath $viceDir -File -Recurse).Count -ne 199) { throw 'Unexpected VICE files.' }
    } elseif (Test-Path -LiteralPath $viceDir) { throw 'VICE downloaded without the optional task.' }
    if (@(Get-ChildItem -LiteralPath "$app\bin\emulators\flycast" -Recurse -File).Count -ne 4) {
        throw 'Unexpected Flycast data in the installer.'
    }
    $unwanted = Get-ChildItem -LiteralPath $app -File -Recurse |
        Where-Object { $_.Name -match '\.py[cw]?$|\.(rom|a26|sms|sfc|smc|nes|fds|cpr|cdi|gdi|chd|elf)$|^firmware\.file$|^pouet-library\.json$|^assetc\.cab$|^pbr\.hps$' }
    if ($ImportFirmware) {
        if ($unwanted.Count -ne 3) { throw "Unexpected imported files. $unwanted" }
        foreach ($file in $unwanted) {
            if ((Get-Content -LiteralPath $file.FullName) -ne 'fixture') { throw "Unexpected file. $file" }
        }
    } elseif ($unwanted) { throw "Unexpected payload. $unwanted" }
    if (Test-Path -LiteralPath "$app\db\screenshots") { throw 'User screenshots in installer.' }
    Invoke-TestProcess "$app\OwlArcade.exe" $app
    if (!(Test-Path -LiteralPath "$env:OWL_ARCADE_HOME\roms\amiga")) { throw 'Library was not initialized.' }
    if (!(Test-Path -LiteralPath "$env:OWL_ARCADE_HOME\roms\sega_megadrive")) { throw 'Mega Drive library was not initialized.' }
    if (!(Test-Path -LiteralPath "$env:OWL_ARCADE_HOME\roms\sega_master_system")) { throw 'Master System library was not initialized.' }
    if (!(Test-Path -LiteralPath "$env:OWL_ARCADE_HOME\roms\nintendo_snes")) { throw 'SNES library was not initialized.' }
    if (!(Test-Path -LiteralPath "$env:OWL_ARCADE_HOME\roms\nintendo_nes")) { throw 'NES library was not initialized.' }
    if (!(Test-Path -LiteralPath "$env:OWL_ARCADE_HOME\roms\apple_2")) { throw 'Apple II library was not initialized.' }
    if (!(Test-Path -LiteralPath "$env:OWL_ARCADE_HOME\roms\atari_vcs_2600")) { throw 'Atari VCS library was not initialized.' }
    if (!(Test-Path -LiteralPath "$env:OWL_ARCADE_HOME\roms\commodore_64")) { throw 'C64 library was not initialized.' }
    if (!(Test-Path -LiteralPath "$env:OWL_ARCADE_HOME\roms\sega_dreamcast")) { throw 'Dreamcast library was not initialized.' }
    if (!(Test-Path -LiteralPath "$env:OWL_ARCADE_HOME\roms\nec_pcfx")) { throw 'PC-FX library was not initialized.' }
    @'
package.path = "data/?.lua;" .. package.path
local p = require("paths").new("data")
local key = "sega_master_system"
local file = p.roms .. key .. "/test.sms"
require("owl_native").write(file, "\xf3\x18\xfe" .. string.rep("\0", 252))
local args = require("commands").build(p, key, {"test.sms"})
assert(args[1] == p.root .. "/bin/emulators/gearsystem/Gearsystem.exe")
assert(args[2] == "--portable" and args[3] == "--fullscreen")
assert(#require("owl_native").read(args[4]) == 32768)
local native = require("owl_native")
assert(type(native.lha) == "function")
local vcs = p.roms .. "atari_vcs_2600/"
native.write(vcs .. "test.a26", "\x4c\0\xf0" .. string.rep("\0", 4089) .. "\0\xf0\0\xf0")
args = require("commands").build(p, "atari_vcs_2600", {"test.a26"})
assert(args[1] == p.root .. "/bin/emulators/stella/Stella.exe")
assert(args[2] == "-basedir" and args[3] == p.home .. "/stella" and args[#args] == vcs .. "test.a26")
assert(args[4] == "-fullscreen" and args[5] == "1")
local pcfx = p.roms .. "nec_pcfx/"
native.write(pcfx .. "disc.cue", 'FILE "track.bin" BINARY\n  TRACK 01 MODE1/2048\n    INDEX 01 00:00:00\n')
native.write(pcfx .. "track.bin", "PC-FX:Hu_CD-ROM" .. string.rep("\0", 2033))
assert(not require("pcfx").bios(p))
native.write(pcfx .. "pcfx.rom", string.rep("\0", 1048576))
args = require("commands").build(p, "nec_pcfx", {"disc.cue"})
assert(args[1] == p.root .. "/bin/emulators/mednafen/mednafen.exe" and args[3] == "pcfx")
assert(args[5] == pcfx .. "pcfx.rom" and args[6] == "-video.fs" and args[7] == "1" and args[#args] == pcfx .. "disc.cue")
file = p.roms .. "sega_dreamcast/Probe.cdi"
native.write(file, string.rep("\0", 2352) .. string.pack("<I4I4I4", 2, 0x80000006, 12))
args = require("commands").build(p, "sega_dreamcast", {"Probe.cdi"})
assert(args[1] == p.root .. "/bin/emulators/flycast/flycast.exe" and args[2] == "-config")
assert(args[3]:find("window:fullscreen=yes") and args[3]:find("config:UseReios=yes") and args[4] == file)
file = p.roms .. "nintendo_snes/Probe PAL.sfc"
native.write(file, "\x78" .. string.rep("\0", 0x7ffb) .. "\0\x80\0\0")
args = require("commands").build(p, "nintendo_snes", {"Probe PAL.sfc"})
assert(args[1] == p.root .. "/bin/emulators/bsnes/bsnes.exe")
assert(args[2] == "--fullscreen" and args[3] == "--settings=" .. p.home .. "/bsnes.bml")
assert(args[4] == "PAL;" .. file)
file = p.roms .. "nintendo_nes/Probe PAL.nes"
native.write(file, "NES\x1a\1" .. string.rep("\0", 11 + 16384))
args = require("commands").build(p, "nintendo_nes", {"Probe PAL.nes"})
assert(args[1] == p.root .. "/bin/emulators/punes/punes64.exe")
assert(args[2] == "--portable" and args[3] == "--fullscreen" and args[4] == "yes")
assert(args[#args - 2] == "--mode" and args[#args - 1] == "pal" and args[#args] == file)
if require("harfang").IsFile(p.emulators .. "vice/SDL2VICE-3.11-win64/x64sc.exe") then
    local original = p.roms .. "commodore_64/test.prg"
    native.write(original, "\1\8\0\0")
    args = require("commands").build(p, "commodore_64", {"test.prg"})
    assert(args[1] == p.root .. "/bin/emulators/vice/SDL2VICE-3.11-win64/x64sc.exe")
    assert(args[#args-1] == "-autostart" and args[#args] ~= original and native.read(args[#args]) == native.read(original))
end
if require("harfang").IsFile(p.emulators .. "applewin/AppleWin-x64.exe") then
    file = p.roms .. "apple_2/Probe.dsk"
    native.write(file, "\1\x4c\1\8" .. string.rep("\0", 143356))
    args = require("commands").build(p, "apple_2", {"Probe.dsk"})
    assert(args[1] == p.root .. "/bin/emulators/applewin/AppleWin-x64.exe" and args[2] == "-f")
    assert(args[7] == p.home .. "/applewin.ini" and args[#args] ~= file)
    assert(native.read(args[#args]) == native.read(file))
end
'@ | Set-Content -LiteralPath "$work\test-cartridges.lua" -Encoding ASCII
    Invoke-TestProcess "$app\lua.exe" $app """$work\test-cartridges.lua"""
    Invoke-TestProcess "$app\bin\emulators\stella\Stella.exe" "$env:OWL_ARCADE_HOME\roms\atari_vcs_2600" '-profile test.a26:1'
    $ini = "$env:OWL_ARCADE_HOME\owl-arcade.ini"
    if (!(Select-String -LiteralPath $ini -Pattern '^fullscreen\s*=\s*true$')) { throw 'Missing fullscreen default.' }
    $windowed = "[display]`r`nfullscreen = false`r`n"
    Set-Content -LiteralPath $ini -Value $windowed -NoNewline
    Set-Content -LiteralPath "$env:OWL_ARCADE_HOME\roms\amiga\test.adf" -Value 'test'
    $cache = New-Item -ItemType Directory -Force -Path "$env:OWL_ARCADE_HOME\db\screenshots"
    Copy-Item -LiteralPath "$root\project\resources\screens\amstrad_cpc_464\boot.png" -Destination "$cache\1.png"
    $manifest = '{"version":3,"platforms":{"amiga":[{"source":"pouet","id":"1","title":"Test","filename":["test.adf"]}]}}'
    Set-Content -LiteralPath "$env:OWL_ARCADE_HOME\db\pouet-library.json" -Value $manifest -Encoding ASCII
    & "$app\lua.exe" "$app\data\main.lua" --smoke *> "$work\runtime.log"
    if (!(Select-String -LiteralPath "$work\runtime.log" -SimpleMatch "Creating texture 'preview/commodore_amiga_500'")) {
        throw 'Installed runtime failed to display the cached screenshot offline.'
    }
    if (!(Select-String -LiteralPath "$work\runtime.log" -Pattern '^Display windowed 1280x720 ')) {
        throw "Installed runtime failed to switch to windowed mode."
    }
    if (!(Select-String -LiteralPath "$work\runtime.log" -SimpleMatch "Owl Arcade v$version")) {
        throw "Installed runtime did not report v$version."
    }
    if ($LASTEXITCODE -or !(Select-String -Path "$work\runtime.log" -Pattern 'Smoke OK')) {
        throw "Installed runtime failed. See $work\runtime.log"
    }
} finally {
    Invoke-TestProcess "$app\unins000.exe" $root "$flags /LOG=""$work\uninstall.log"""
}
if ((Test-Path -LiteralPath "$app\OwlArcade.exe") -or !(Test-Path -LiteralPath "$env:OWL_ARCADE_HOME\roms\amiga\test.adf")) {
    throw 'Uninstall failed or removed user files.'
}
if ((Get-Content -LiteralPath $ini -Raw) -ne $windowed) { throw 'User display settings were changed or lost.' }
if (!(Test-Path -LiteralPath "$cache\1.png")) { throw 'Uninstall removed the screenshot cache.' }
if (Test-Path -LiteralPath $appleExe) { throw 'Uninstall left the downloaded AppleWin executable.' }
if (Test-Path -LiteralPath "$viceDir\x64sc.exe") { throw 'Uninstall left the downloaded VICE executable.' }
if ((Test-Path -LiteralPath "$app\bin\emulators\stella\Stella.exe") -or
    !(Test-Path -LiteralPath "$env:OWL_ARCADE_HOME\roms\atari_vcs_2600\test.a26")) { throw 'Stella uninstall or VCS user media check failed.' }
if ($ImportFirmware -and !(Test-Path -LiteralPath "$app\bin\emulators\winuae\roms\firmware.file")) {
    throw 'Uninstall removed imported firmware.'
}
if ($ImportFirmware -and !(Test-Path -LiteralPath "$app\bin\emulators\mednafen\firmware\pcfx.rom")) {
    throw 'Uninstall removed imported PC-FX firmware.'
}
if ((Get-Item -LiteralPath "$env:OWL_ARCADE_HOME\roms\nec_pcfx\pcfx.rom").Length -ne 1048576) {
    throw 'Uninstall removed user PC-FX firmware.'
}
Write-Host 'Install, launcher, standalone Lua, uninstall and user data checks passed.'
