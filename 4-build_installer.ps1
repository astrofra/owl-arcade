[CmdletBinding()]
param(
    [string]$HarfangRoot = $env:HARFANG_ROOT,
    [string]$Compiler = $env:ISCC,
    [string]$CrtDir = $env:OWL_CRT_DIR,
    [string]$DepsRoot = $env:OWL_DEPS_ROOT
)

$ErrorActionPreference = 'Stop'
if (!$HarfangRoot) { $HarfangRoot = 'C:\works\dev\harfang' }
if (!$DepsRoot) { $DepsRoot = "$HarfangRoot\build\sfm\installed\x64-windows-static-md-release" }
$env:HARFANG_ROOT = (Resolve-Path -LiteralPath $HarfangRoot).Path

if (!$Compiler) {
    $paths = @(
        "$env:LOCALAPPDATA\Programs\Inno Setup *\ISCC.exe",
        "$env:ProgramFiles\Inno Setup *\ISCC.exe",
        "${env:ProgramFiles(x86)}\Inno Setup *\ISCC.exe",
        "$HarfangRoot\harfang-splat-viewer\out\inno\ISCC.exe"
    )
    $Compiler = (Get-Item -Path $paths -ErrorAction SilentlyContinue | Select-Object -First 1).FullName
}
if (!$Compiler) { throw 'Set ISCC to the Inno Setup compiler executable.' }
if (!$CrtDir) {
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    $CrtDir = (Get-Item "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" |
        Sort-Object FullName -Descending | Select-Object -First 1).FullName
}
if (!(Test-Path -LiteralPath "$CrtDir\vcruntime140_1.dll")) { throw 'Set OWL_CRT_DIR to the x64 Visual C++ CRT folder.' }

Push-Location $PSScriptRoot
try {
    $version = (Get-Content -LiteralPath .\version.txt -Raw).Trim()
    if ($version -notmatch '^[0-9]+\.[0-9]+\.[0-9]+$') { throw 'Expected MAJOR.MINOR.PATCH in version.txt.' }

    & .\0-build_native.bat "-DDEPS_ROOT=$DepsRoot"
    if ($LASTEXITCODE) { throw 'Native build failed.' }
    & .\1-compile_resources.bat
    if ($LASTEXITCODE) { throw 'Asset build failed.' }
    & .\tests\run.bat
    if ($LASTEXITCODE) { throw 'Lua tests failed.' }
    & .\2-start_app.bat --smoke
    if ($LASTEXITCODE) { throw 'Render smoke test failed.' }

    $licenses = New-Item -ItemType Directory -Force build\licenses
    foreach ($name in 'bzip2','liblzma','minizip-ng','zlib','zstd') {
        Copy-Item -LiteralPath "$DepsRoot\share\$name\copyright" -Destination "$licenses\$name.txt"
    }
    $hg = "$HarfangRoot\harfang3d"
    Get-Content "$hg\extern\json\json.hpp" -TotalCount 28 | Set-Content "$licenses\nlohmann-json.txt" -Encoding UTF8
    Get-Content "$hg\extern\lua\src\lua.h" -Tail 29 | Set-Content "$licenses\lua.txt" -Encoding UTF8
    Get-Content "$hg\tools\assimp_converter\assimp\contrib\pugixml\src\pugixml.hpp" -Tail 25 |
        Set-Content "$licenses\pugixml.txt" -Encoding UTF8
    Copy-Item -LiteralPath "$hg\LICENSE" -Destination "$licenses\harfang.txt"
    Copy-Item -LiteralPath "$hg\LICENSE-3RD-PARTIES" -Destination "$licenses\harfang-third-parties.txt"

    $runtime = "$HarfangRoot\install\lua_bullet\hg_lua"
    & $Compiler "/DRuntime=$runtime" "/DCrtDir=$CrtDir" "/DOwlVersion=$version" .\installer\owl-arcade.iss
    if ($LASTEXITCODE) { throw 'Inno Setup compilation failed.' }
} finally {
    Pop-Location
}
