# Install only the official Windows x64 emulator and its license.
[CmdletBinding()]
param([string]$ArchivePath)

$ErrorActionPreference = 'Stop'
$release = Get-Content -LiteralPath "$PSScriptRoot\release.ini" | Select-Object -Skip 1 | Out-String | ConvertFrom-StringData
$temporary = !$ArchivePath
if ($temporary) { $ArchivePath = [IO.Path]::GetTempFileName() }
try {
    if ($temporary) { Invoke-WebRequest -UseBasicParsing -Uri $release.Url -OutFile $ArchivePath }
    if ((Get-FileHash -LiteralPath $ArchivePath -Algorithm SHA256).Hash -ne $release.SHA256) {
        throw 'AppleWin archive SHA-256 mismatch.'
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $ArchivePath).Path)
    try {
        foreach ($name in 'GNU General Public License.txt','AppleWin-x64.exe') {
            [IO.Compression.ZipFileExtensions]::ExtractToFile($zip.GetEntry($name), "$PSScriptRoot\$name", $true)
        }
    } finally { $zip.Dispose() }
    Write-Host "Installed $PSScriptRoot\AppleWin-x64.exe"
} finally {
    if ($temporary) { Remove-Item -LiteralPath $ArchivePath }
}
