# Fetch SDL2VICE directly from upstream and install the C64 runtime.
[CmdletBinding()]
param([string]$ArchivePath)

$ErrorActionPreference = 'Stop'
$release = Get-Content -LiteralPath "$PSScriptRoot\release.ini" | Select-Object -Skip 1 | Out-String | ConvertFrom-StringData
$temporary = !$ArchivePath
if ($temporary) { $ArchivePath = [IO.Path]::GetTempFileName() }
try {
    if ($temporary) { Invoke-WebRequest -UseBasicParsing -Uri $release.Url -OutFile $ArchivePath }
    if ((Get-FileHash -LiteralPath $ArchivePath -Algorithm SHA256).Hash -ne $release.SHA256) {
        throw 'VICE archive SHA-256 mismatch.'
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $ArchivePath).Path)
    try {
        foreach ($entry in $zip.Entries) {
            if (!$entry.Name -or $entry.FullName -notmatch '^SDL2VICE-3\.11-win64/(C64/|DRIVES/|hotkeys/|joymaps/|PRINTER/|[^/]+\.dll$|x64sc\.exe$|COPYING$|README$|Readme-SDL\.txt$)') { continue }
            $path = Join-Path $PSScriptRoot $entry.FullName
            [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path)) | Out-Null
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $path, $true)
        }
    } finally { $zip.Dispose() }
    $exe = "$PSScriptRoot\SDL2VICE-3.11-win64\x64sc.exe"
    if ((Get-FileHash -LiteralPath $exe).Hash -ne $release.ExeSHA256) { throw 'Incorrect x64sc executable.' }
    Write-Host "Installed $exe"
} finally {
    if ($temporary) { Remove-Item -LiteralPath $ArchivePath }
}
