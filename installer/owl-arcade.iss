#ifndef Runtime
  #error Run 4-build_installer.ps1 from the repository root.
#endif

#define AppleWinRelease SourcePath + "..\bin\emulators\applewin\release.ini"
#define ViceRelease SourcePath + "..\bin\emulators\vice\release.ini"

[Setup]
AppId={{6B191B12-E9C7-41A6-8663-14017F5344B5}
AppName=Owl Arcade
AppVersion={#OwlVersion}
VersionInfoVersion={#OwlVersion}.0
VersionInfoProductVersion={#OwlVersion}.0
VersionInfoProductTextVersion={#OwlVersion}
AppPublisher=astrofra
AppPublisherURL=https://github.com/astrofra/owl-arcade
DefaultDirName={localappdata}\Programs\Owl Arcade
DefaultGroupName=Owl Arcade
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
WizardStyle=modern
UninstallDisplayIcon={app}\OwlArcade.exe
SourceDir=..
OutputDir=dist
OutputBaseFilename=OwlArcade-Setup-x64
Compression=lzma2/fast
SolidCompression=yes

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked
#if Ver >= EncodeVer(6,7,2)
Name: "applewin"; Description: "Download AppleWin x64 for Apple //e from GitHub (4 MB)"; GroupDescription: "Optional emulators"
Name: "vice"; Description: "Download VICE 3.11 for Commodore 64 from GitHub (44 MB)"; GroupDescription: "Optional emulators"
#endif

[Dirs]
Name: "{app}\bin\emulators\caprice\rom"
Name: "{app}\bin\emulators\winuae\roms"
Name: "{app}\bin\emulators\mame"
Name: "{app}\bin\emulators\mednafen\firmware"

[Files]
Source: "{#Runtime}\launcher_noconsole.exe"; DestDir: "{app}"; DestName: "OwlArcade.exe"; Flags: ignoreversion
Source: "{#Runtime}\lua.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Runtime}\lua54.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Runtime}\harfang.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Runtime}\glfw3.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Runtime}\audio_xmp.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#CrtDir}\msvcp140.dll"; DestDir: "{app}"
Source: "{#CrtDir}\vcruntime140.dll"; DestDir: "{app}"
Source: "{#CrtDir}\vcruntime140_1.dll"; DestDir: "{app}"
Source: "build\native\Release\owl_native.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "project\*.lua"; DestDir: "{app}\data"; Flags: ignoreversion
Source: "project\launcher.json"; DestDir: "{app}\data"; Flags: ignoreversion
Source: "project\mame.xml"; DestDir: "{app}\data"; Flags: ignoreversion
Source: "project\assets_compiled\*"; Excludes: "*.meta,*.editor,*.cab,*.db,*.txt,*.prj,*.sh,*.hdr"; DestDir: "{app}\data\assets_compiled"; Flags: ignoreversion recursesubdirs
Source: "LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "version.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "documentation\pouet.md"; DestDir: "{app}\documentation"; Flags: ignoreversion
Source: "CHANGELOG.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "img\hero-animation.gif"; DestDir: "{app}\img"; Flags: ignoreversion
Source: "build\licenses\*.txt"; DestDir: "{app}\licenses"; Flags: ignoreversion
Source: "works\models\commodore_amiga_500\amiga-memories.txt"; DestDir: "{app}\licenses"; Flags: ignoreversion
Source: "works\models\arcade\demo-shadow-2026.txt"; DestDir: "{app}\licenses"; Flags: ignoreversion
Source: "works\models\atari_800_xl\attribution.txt"; DestDir: "{app}\licenses"; DestName: "atari_800_xl.txt"; Flags: ignoreversion
Source: "works\models\commodore_amiga_cd32\attribution.txt"; DestDir: "{app}\licenses"; DestName: "commodore_amiga_cd32.txt"; Flags: ignoreversion
Source: "works\models\nintendo_nes\attribution.txt"; DestDir: "{app}\licenses"; DestName: "nintendo_nes.txt"; Flags: ignoreversion
Source: "works\models\snk_neo_geo_mvs\attribution.txt"; DestDir: "{app}\licenses"; DestName: "snk_neo_geo_mvs.txt"; Flags: ignoreversion
Source: "works\models\sega_dreamcast\attribution.txt"; DestDir: "{app}\licenses"; DestName: "sega_dreamcast.txt"; Flags: ignoreversion
Source: "works\models\sega_master_system\attribution.txt"; DestDir: "{app}\licenses"; DestName: "sega_master_system.txt"; Flags: ignoreversion
Source: "works\models\sharp_x68000\attribution.txt"; DestDir: "{app}\licenses"; DestName: "sharp_x68000.txt"; Flags: ignoreversion
Source: "works\models\sinclair_zx_spectrum_128k\attribution.txt"; DestDir: "{app}\licenses"; DestName: "sinclair_zx_spectrum_128k.txt"; Flags: ignoreversion

; Bundle emulator programs only. Firmware and the user library are provisioned separately.
Source: "bin\emulators\applewin\release.ini"; DestDir: "{app}\bin\emulators\applewin"; Flags: ignoreversion
Source: "bin\emulators\applewin\install.ps1"; DestDir: "{app}\bin\emulators\applewin"; Flags: ignoreversion
Source: "bin\emulators\vice\release.ini"; DestDir: "{app}\bin\emulators\vice"; Flags: ignoreversion
Source: "bin\emulators\vice\install.ps1"; DestDir: "{app}\bin\emulators\vice"; Flags: ignoreversion
#if Ver >= EncodeVer(6,7,2)
Source: "{#ReadIni(ViceRelease, "VICE", "Url")}"; DestName: "VICE.zip"; DestDir: "{app}\bin\emulators\vice"; ExternalSize: 71224178; Hash: "{#ReadIni(ViceRelease, "VICE", "SHA256")}"; Excludes: "C128\*,C64DTV\*,CBM-II\*,doc\*,PET\*,PLUS4\*,SCPU64\*,VIC20\*,c1541.exe,cartconv.exe,NEWS,petcat.exe,unzip.exe,vsid.exe,x128.exe,x64dtv.exe,xcbm2.exe,xcbm5x0.exe,xpet.exe,xplus4.exe,xscpu64.exe,xvic.exe"; Flags: external download extractarchive recursesubdirs ignoreversion; Tasks: vice
Source: "{#ReadIni(AppleWinRelease, "AppleWin", "Url")}"; DestName: "AppleWin.zip"; DestDir: "{app}\bin\emulators\applewin"; ExternalSize: 3106223; Hash: "{#ReadIni(AppleWinRelease, "AppleWin", "SHA256")}"; Excludes: "*.dsk,*.po,*.sym,*.chm,*.inf,AppleWin.exe,Debugger*.txt,History.txt"; Flags: external download extractarchive ignoreversion; Tasks: applewin
#endif
Source: "bin\emulators\mednafen\mednafen.exe"; DestDir: "{app}\bin\emulators\mednafen"; Flags: ignoreversion
Source: "bin\emulators\mednafen\SDL2.dll"; DestDir: "{app}\bin\emulators\mednafen"; Flags: ignoreversion
Source: "bin\emulators\mednafen\libcharset-1.dll"; DestDir: "{app}\bin\emulators\mednafen"; Flags: ignoreversion
Source: "bin\emulators\mednafen\libgcc_s_seh-1.dll"; DestDir: "{app}\bin\emulators\mednafen"; Flags: ignoreversion
Source: "bin\emulators\mednafen\libiconv-2.dll"; DestDir: "{app}\bin\emulators\mednafen"; Flags: ignoreversion
Source: "bin\emulators\mednafen\COPYING"; DestDir: "{app}\bin\emulators\mednafen"; Flags: ignoreversion
Source: "bin\emulators\mednafen\THIRD_PARTY.md"; DestDir: "{app}\bin\emulators\mednafen"; Flags: ignoreversion
Source: "bin\emulators\mednafen\Documentation\*"; DestDir: "{app}\bin\emulators\mednafen\Documentation"; Flags: ignoreversion recursesubdirs
Source: "bin\emulators\mednafen\mednafen-1.32.1.tar.xz"; DestDir: "{app}\bin\emulators\mednafen"; Flags: ignoreversion
Source: "bin\emulators\stella\Stella.exe"; DestDir: "{app}\bin\emulators\stella"; Flags: ignoreversion
Source: "bin\emulators\stella\SDL2.dll"; DestDir: "{app}\bin\emulators\stella"; Flags: ignoreversion
Source: "bin\emulators\stella\License.txt"; DestDir: "{app}\bin\emulators\stella"; Flags: ignoreversion
Source: "bin\emulators\stella\Copyright.txt"; DestDir: "{app}\bin\emulators\stella"; Flags: ignoreversion
Source: "bin\emulators\stella\README-SDL.txt"; DestDir: "{app}\bin\emulators\stella"; Flags: ignoreversion
Source: "bin\emulators\stella\SDL2-LICENSE.txt"; DestDir: "{app}\bin\emulators\stella"; Flags: ignoreversion
Source: "bin\emulators\stella\THIRD_PARTY.md"; DestDir: "{app}\bin\emulators\stella"; Flags: ignoreversion
Source: "bin\emulators\stella\stella-7.0-src.tar.xz"; DestDir: "{app}\bin\emulators\stella"; Flags: ignoreversion
Source: "{#CrtDir}\msvcp140.dll"; DestDir: "{app}\bin\emulators\stella"
Source: "{#CrtDir}\vcruntime140.dll"; DestDir: "{app}\bin\emulators\stella"
Source: "{#CrtDir}\vcruntime140_1.dll"; DestDir: "{app}\bin\emulators\stella"
Source: "bin\emulators\flycast\flycast.exe"; DestDir: "{app}\bin\emulators\flycast"; Flags: ignoreversion
Source: "bin\emulators\flycast\LICENSE"; DestDir: "{app}\bin\emulators\flycast"; Flags: ignoreversion
Source: "bin\emulators\flycast\THIRD_PARTY.md"; DestDir: "{app}\bin\emulators\flycast"; Flags: ignoreversion
Source: "bin\emulators\flycast\flycast-src-v2.7.tar.gz"; DestDir: "{app}\bin\emulators\flycast"; Flags: ignoreversion
Source: "bin\emulators\punes\punes64.exe"; DestDir: "{app}\bin\emulators\punes"; Flags: ignoreversion
Source: "bin\emulators\punes\nes20db.xml"; DestDir: "{app}\bin\emulators\punes"; Flags: ignoreversion
Source: "bin\emulators\punes\dip.cfg"; DestDir: "{app}\bin\emulators\punes"; Flags: ignoreversion
Source: "bin\emulators\punes\avcodec-58.dll"; DestDir: "{app}\bin\emulators\punes"; Flags: ignoreversion
Source: "bin\emulators\punes\avformat-58.dll"; DestDir: "{app}\bin\emulators\punes"; Flags: ignoreversion
Source: "bin\emulators\punes\avutil-56.dll"; DestDir: "{app}\bin\emulators\punes"; Flags: ignoreversion
Source: "bin\emulators\punes\cg.dll"; DestDir: "{app}\bin\emulators\punes"; Flags: ignoreversion
Source: "bin\emulators\punes\cgGL.dll"; DestDir: "{app}\bin\emulators\punes"; Flags: ignoreversion
Source: "bin\emulators\punes\libwinpthread-1.dll"; DestDir: "{app}\bin\emulators\punes"; Flags: ignoreversion
Source: "bin\emulators\punes\swresample-3.dll"; DestDir: "{app}\bin\emulators\punes"; Flags: ignoreversion
Source: "bin\emulators\punes\swscale-5.dll"; DestDir: "{app}\bin\emulators\punes"; Flags: ignoreversion
Source: "bin\emulators\punes\COPYING.txt"; DestDir: "{app}\bin\emulators\punes"; Flags: ignoreversion
Source: "bin\emulators\punes\GPLv3.txt"; DestDir: "{app}\bin\emulators\punes"; Flags: ignoreversion
Source: "bin\emulators\punes\winpthreads-COPYING.txt"; DestDir: "{app}\bin\emulators\punes"; Flags: ignoreversion
Source: "bin\emulators\punes\THIRD_PARTY.md"; DestDir: "{app}\bin\emulators\punes"; Flags: ignoreversion
Source: "bin\emulators\punes\FFmpeg-LGPLv2.1.txt"; DestDir: "{app}\bin\emulators\punes"; Flags: ignoreversion
Source: "bin\emulators\punes\FFmpeg-LICENSE.md"; DestDir: "{app}\bin\emulators\punes"; Flags: ignoreversion
Source: "bin\emulators\punes\puNES-src-v0.111.tar.gz"; DestDir: "{app}\bin\emulators\punes"; Flags: ignoreversion
Source: "native\third_party\lhasa\COPYING.md"; DestDir: "{app}\licenses"; DestName: "lhasa.md"; Flags: ignoreversion
Source: "project\resources\fonts\IBMPlexMono-OFL.txt"; DestDir: "{app}\licenses"; Flags: ignoreversion
Source: "project\resources\fonts\MaterialIcons-LICENSE.txt"; DestDir: "{app}\licenses"; Flags: ignoreversion
Source: "bin\emulators\bsnes\bsnes.exe"; DestDir: "{app}\bin\emulators\bsnes"; Flags: ignoreversion
Source: "bin\emulators\bsnes\settings.bml"; DestDir: "{app}\bin\emulators\bsnes"; Flags: ignoreversion
Source: "bin\emulators\bsnes\Database\Super Famicom.bml"; DestDir: "{app}\bin\emulators\bsnes\Database"; Flags: ignoreversion
Source: "bin\emulators\bsnes\*.txt"; DestDir: "{app}\bin\emulators\bsnes"; Flags: ignoreversion
Source: "bin\emulators\bsnes\CREDITS.md"; DestDir: "{app}\bin\emulators\bsnes"; Flags: ignoreversion
Source: "bin\emulators\bsnes\bsnes-src-v115.tar.gz"; DestDir: "{app}\bin\emulators\bsnes"; Flags: ignoreversion
Source: "bin\emulators\blastem\blastem.exe"; DestDir: "{app}\bin\emulators\blastem"; Flags: ignoreversion
Source: "bin\emulators\blastem\SDL2.dll"; DestDir: "{app}\bin\emulators\blastem"; Flags: ignoreversion
Source: "bin\emulators\blastem\default.cfg"; DestDir: "{app}\bin\emulators\blastem"; Flags: ignoreversion
Source: "bin\emulators\blastem\systems.cfg"; DestDir: "{app}\bin\emulators\blastem"; Flags: ignoreversion
Source: "bin\emulators\blastem\rom.db"; DestDir: "{app}\bin\emulators\blastem"; Flags: ignoreversion
Source: "bin\emulators\blastem\menu.bin"; DestDir: "{app}\bin\emulators\blastem"; Flags: ignoreversion
Source: "bin\emulators\blastem\tmss.md"; DestDir: "{app}\bin\emulators\blastem"; Flags: ignoreversion
Source: "bin\emulators\blastem\*.txt"; DestDir: "{app}\bin\emulators\blastem"; Flags: ignoreversion
Source: "bin\emulators\blastem\images\*.png"; DestDir: "{app}\bin\emulators\blastem\images"; Flags: ignoreversion
Source: "bin\emulators\blastem\shaders\*.glsl"; DestDir: "{app}\bin\emulators\blastem\shaders"; Flags: ignoreversion
Source: "bin\emulators\blastem\blastem-src-2b2a182f4522.tar.gz"; DestDir: "{app}\bin\emulators\blastem"; Flags: ignoreversion
Source: "bin\emulators\gearsystem\Gearsystem.exe"; DestDir: "{app}\bin\emulators\gearsystem"; Flags: ignoreversion
Source: "bin\emulators\gearsystem\SDL3.dll"; DestDir: "{app}\bin\emulators\gearsystem"; Flags: ignoreversion
Source: "bin\emulators\gearsystem\*.txt"; DestDir: "{app}\bin\emulators\gearsystem"; Flags: ignoreversion
Source: "bin\emulators\gearsystem\THIRD_PARTY.md"; DestDir: "{app}\bin\emulators\gearsystem"; Flags: ignoreversion
Source: "bin\emulators\gearsystem\Gearsystem-src-3.9.29.tar.gz"; DestDir: "{app}\bin\emulators\gearsystem"; Flags: ignoreversion
Source: "bin\emulators\gearsystem\shaders\*"; DestDir: "{app}\bin\emulators\gearsystem\shaders"; Flags: ignoreversion
Source: "bin\emulators\winuae\winuae64.exe"; DestDir: "{app}\bin\emulators\winuae"; Flags: ignoreversion
Source: "bin\emulators\caprice\cap32.exe"; DestDir: "{app}\bin\emulators\caprice"; Flags: ignoreversion
Source: "bin\emulators\caprice\*.dll"; DestDir: "{app}\bin\emulators\caprice"; Flags: ignoreversion
Source: "bin\emulators\caprice\cap32.cfg"; DestDir: "{app}\bin\emulators\caprice"; Flags: onlyifdoesntexist uninsneveruninstall
Source: "bin\emulators\caprice\COPYING.txt"; DestDir: "{app}\bin\emulators\caprice"; Flags: ignoreversion
Source: "bin\emulators\caprice\README.md"; DestDir: "{app}\bin\emulators\caprice"; Flags: ignoreversion
Source: "bin\emulators\caprice\licenses\*"; DestDir: "{app}\bin\emulators\caprice\licenses"; Flags: ignoreversion
Source: "bin\emulators\caprice\resources\*"; DestDir: "{app}\bin\emulators\caprice\resources"; Flags: ignoreversion
Source: "bin\emulators\caprice\tools\cpcxfs\cpcxfsw.exe"; DestDir: "{app}\bin\emulators\caprice\tools\cpcxfs"; Flags: ignoreversion
Source: "bin\emulators\caprice\tools\samdisk\*"; DestDir: "{app}\bin\emulators\caprice\tools\samdisk"; Flags: ignoreversion
Source: "{code:FirmwareRoot}\caprice\rom\*.rom"; DestDir: "{app}\bin\emulators\caprice\rom"; Flags: external skipifsourcedoesntexist onlyifdoesntexist uninsneveruninstall; Check: ImportFirmware
Source: "{code:FirmwareRoot}\caprice\rom\system.cpr"; DestDir: "{app}\bin\emulators\caprice\rom"; Flags: external skipifsourcedoesntexist onlyifdoesntexist uninsneveruninstall; Check: ImportFirmware
Source: "{code:FirmwareRoot}\mednafen\firmware\pcfx.rom"; DestDir: "{app}\bin\emulators\mednafen\firmware"; Flags: external skipifsourcedoesntexist onlyifdoesntexist uninsneveruninstall; Check: ImportFirmware
Source: "{code:FirmwareRoot}\winuae\roms\firmware.file"; DestDir: "{app}\bin\emulators\winuae\roms"; Flags: external skipifsourcedoesntexist onlyifdoesntexist uninsneveruninstall; Check: ImportFirmware
Source: "{code:FirmwareRoot}\winuae\roms\kick*.rom"; DestDir: "{app}\bin\emulators\winuae\roms"; Flags: external skipifsourcedoesntexist onlyifdoesntexist uninsneveruninstall; Check: ImportFirmware

[Icons]
Name: "{group}\Owl Arcade"; Filename: "{app}\OwlArcade.exe"; WorkingDir: "{app}"
Name: "{group}\Owl Arcade emulators"; Filename: "{app}\bin\emulators"
Name: "{autodesktop}\Owl Arcade"; Filename: "{app}\OwlArcade.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\OwlArcade.exe"; WorkingDir: "{app}"; Description: "{cm:LaunchProgram,Owl Arcade}"; Flags: nowait postinstall skipifsilent

[Code]
var
  FirmwarePage: TInputQueryWizardPage;

procedure SelectFirmware(Sender: TObject);
var
  Folder: String;
begin
  Folder := FirmwarePage.Values[0];
  if BrowseForFolder('Select the bin\emulators folder', Folder, False) then
    FirmwarePage.Values[0] := Folder;
end;

procedure InitializeWizard;
var
  Browse: TNewButton;
begin
  FirmwarePage := CreateInputQueryPage(wpSelectDir, 'Optional firmware import',
    'Use an existing Owl Arcade emulator folder.',
    'Select the bin\emulators folder containing caprice\rom, mednafen\firmware or winuae\roms. ' +
    'Leave this field empty to set up firmware later. Existing files are preserved.');
  FirmwarePage.Add('Emulator folder', False);
  FirmwarePage.Values[0] := ExpandConstant('{param:FIRMWAREDIR|}');
  Browse := TNewButton.Create(FirmwarePage);
  Browse.Parent := FirmwarePage.Surface;
  Browse.Caption := WizardForm.DirBrowseButton.Caption;
  Browse.Width := WizardForm.DirBrowseButton.Width;
  Browse.Height := WizardForm.DirBrowseButton.Height;
  Browse.Left := FirmwarePage.SurfaceWidth - Browse.Width;
  Browse.Top := FirmwarePage.Edits[0].Top;
  Browse.OnClick := @SelectFirmware;
  FirmwarePage.Edits[0].Width := Browse.Left - ScaleX(8);
end;

function FirmwareRoot(Param: String): String;
begin
  Result := RemoveBackslashUnlessRoot(Trim(FirmwarePage.Values[0]));
end;

function ImportFirmware: Boolean;
begin
  Result := FirmwareRoot('') <> '';
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if (CurPageID = FirmwarePage.ID) and ImportFirmware then
  begin
    Result := DirExists(FirmwareRoot('') + '\caprice\rom') or DirExists(FirmwareRoot('') + '\winuae\roms')
      or FileExists(FirmwareRoot('') + '\mednafen\firmware\pcfx.rom');
    if not Result then
      SuppressibleMsgBox('Select a folder containing caprice\rom, mednafen\firmware\pcfx.rom or winuae\roms, or clear the field.', mbError, MB_OK, IDOK);
  end;
end;
