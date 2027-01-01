#requires -Version 7.3
# Rebuild the console and both controllers. The carousel scene owns the TV and placement.
param([string]$HarfangRoot = $env:HARFANG_ROOT)

$ErrorActionPreference = 'Stop'
if (!$HarfangRoot) { $HarfangRoot = 'C:\works\dev\harfang' }
$root = (Resolve-Path "$PSScriptRoot\..\..\..").Path
$importer = "$HarfangRoot\install\gltf_importer\gltf_importer.exe"
$destination = "$root\project\resources\props\sega_megadrive"
# Import into a fresh directory so the importer cannot reuse an old texture or scene.
$scratch = New-Item -ItemType Directory -Force -Path "$root\build\megadrive"
$work = (New-Item -ItemType Directory -Path $scratch.FullName -Name ([IO.Path]::GetRandomFileName())).FullName
$out = "$work\props\sega_megadrive"
New-Item -ItemType Directory -Force -Path $out | Out-Null
& $importer -out $out -base-resource-path $work -name sega_megadrive -geometry-scale 1 -shader core/shader/openpbr.hps "$PSScriptRoot\console.glb" *> "$work\import.log"
if ($LASTEXITCODE) { throw "Mega Drive import failed. See $work\import.log" }

function New-Uniform($name, $value) {
    [ordered]@{name = $name; type = 'vec4'; value = @($value | ForEach-Object { [math]::Round([double]$_, 7) })}
}

# HARFANG 4.0.0 emits legacy PBR uniforms even when -shader selects OpenPBR.
$scene = Get-Content "$out\sega_megadrive.scn" -Raw | ConvertFrom-Json -AsHashtable
foreach ($object in $scene.objects) {
    foreach ($mat in $object.materials) {
        $u = @{}
        foreach ($v in $mat['values']) { $u[$v.name] = $v.value }
        $orm = $u.uOcclusionRoughnessMetalnessColor
        $emission = $u.uSelfColor
        if (!$u.uBaseOpacityColor -or !$orm -or !$emission) { throw "Unexpected material on $($object.name)" }
        $peak = ($emission[0..2] | Measure-Object -Maximum).Maximum
        $light = @(1, 1, 1, 0)
        if ($peak -gt 0) {
            $light = @(($emission[0] / $peak), ($emission[1] / $peak), ($emission[2] / $peak), ([math]::Round($peak * 100, 4)))
        }
        $mat.face_culling = 'cw'
        $mat['values'] = @(
            New-Uniform uOpenPBRBaseColor $u.uBaseOpacityColor
            New-Uniform uOpenPBRBase @(1, 0.1, $orm[2], $orm[0])
            New-Uniform uOpenPBRSpecularColor @(1, 1, 1, 1)
            New-Uniform uOpenPBRSpecular @(1, $orm[1], 1.5, 0)
            New-Uniform uOpenPBREmission $light
        )
    }
}
New-Item -ItemType Directory -Force -Path $destination | Out-Null
Get-ChildItem -LiteralPath $out -File -Filter '*.geo' | Copy-Item -Destination $destination
Copy-Item -LiteralPath "$out\markings.png" -Destination $destination
# OpenPBR decodes sRGB in the shader.
$profile = [ordered]@{compression = 'BC7'; srgb = 0; 'generate-mips' = $true}
function Write-AssetJson($path, $value) {
    $json = ($value | ConvertTo-Json -Depth 40).ReplaceLineEndings([string][char]10)
    [IO.File]::WriteAllText($path, $json + [char]10)
}
Write-AssetJson "$destination\markings.png.meta" @{profiles = @{default = $profile}}
Write-AssetJson "$destination\sega_megadrive.scn" $scene
if ([IO.Path]::GetDirectoryName((Resolve-Path -LiteralPath $work).Path) -eq $scratch.FullName) {
    Remove-Item -LiteralPath $work -Recurse -Force
}
