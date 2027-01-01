#requires -Version 7.3
# Rebuild only the Amiga 500 prop. The machine scene owns placement and accessories.
param(
    [string]$HarfangRoot = $env:HARFANG_ROOT,
    [string]$Baker,
    [string]$Python = 'python'
)

$ErrorActionPreference = 'Stop'
if (!$HarfangRoot) { $HarfangRoot = 'C:\works\dev\harfang' }
$root = (Resolve-Path "$PSScriptRoot\..\..\..").Path
$work = "$root\build\a500"
$out = "$work\prop"
$destination = "$root\project\resources\props\a500_cpu"
$runtime = "$HarfangRoot\install\lua_bullet\hg_lua"
$candidates = if ($Baker) { $Baker } else {
    "$HarfangRoot\install\geo_ao\geo_ao.exe"
    "$HarfangRoot\build\astlan-bullet\tools\geo_ao\Release\geo_ao.exe"
}
$Baker = $candidates | Where-Object {
    (Test-Path -LiteralPath $_) -and ((& $_ --help 2>&1) -match '--surface')
} | Select-Object -First 1
if (!$Baker) { throw 'Set -Baker to a geo_ao executable with --surface support.' }
& $Python -c 'import numpy, PIL, scipy.ndimage'
if ($LASTEXITCODE) { throw 'Install NumPy, Pillow and SciPy to bake the Amiga textures.' }
if (!(Test-Path -LiteralPath "$root\build\native\Release\owl_native.dll")) { throw 'Run 0-build_native.bat first.' }
$shader = 'core/shader/openpbr.hps'
New-Item -ItemType Directory -Force -Path $work, $out | Out-Null
# The FBX SDK expands embedded textures next to its input.
Copy-Item -LiteralPath "$PSScriptRoot\a500_cpu.FBX" -Destination $work
& "$HarfangRoot\install\fbx_converter\fbx_converter.exe" -out "$work\raw" -base-resource-path $work -all-policy overwrite -profile pbr_default -shader $shader -recalculate-tangent "$work\a500_cpu.FBX" *> "$work\import.log"
if ($LASTEXITCODE) { throw "FBX conversion failed. See $work\import.log" }

function Write-AssetJson($path, $value) {
    $text = ($value | ConvertTo-Json -Depth 40).ReplaceLineEndings([string][char]10)
    [IO.File]::WriteAllText($path, $text + [char]10)
}

function Write-Map($source, $name, $filter, $profile) {
    & ffmpeg -v error -y -i "$work\raw\$source.png" -vf "$filter,setsar=1,sidedata=mode=delete,setparams=color_primaries=unknown:color_trc=unknown:colorspace=unknown" -frames:v 1 "$out\$name.png"
    if ($LASTEXITCODE) { throw "Texture conversion failed for $source" }
    Write-AssetJson "$out\$name.png.meta" @{profiles = @{default = $profile}}
}

# The key legend mask is white on the unprinted plastic. Tint it with the FBX swatches.
$color = [ordered]@{compression='BC3'}
$clamp = [ordered]@{compression='BC3'; 'wrap-U'='Clamp'; 'wrap-V'='Clamp'}
$normal = [ordered]@{type='NormalMap'; compression='BC5'; 'wrap-U'='Clamp'; 'wrap-V'='Clamp'}
Write-Map 'keyboard MASK' 'keys_light' 'lutrgb=r=val*237/255:g=val*229/255:b=val*221/255,scale=4096:1068:flags=lanczos' $clamp
Write-Map 'keyboard MASK' 'keys_dark' 'lutrgb=r=val*161/255:g=val*154/255:b=val*146/255,scale=4096:1068:flags=lanczos' $clamp
# The raised logo occupies just one UV tile. The two shell maps are baked below.
Write-Map 'Amiga_cpu_logo_normal' 'case_normal' 'scale=640:120:flags=lanczos' $normal
Write-Map 'commodore_logo_white' 'commodore_logo_white' 'null' $color

function New-Map($name, $stage, $file) {
    [ordered]@{name=$name; stage=$stage; path="props/a500_cpu/$file.png"}
}

$scene = Get-Content -LiteralPath "$work\raw\a500_cpu.scn" -Raw | ConvertFrom-Json -AsHashtable
foreach ($obj in $scene.objects) {
    $file = [IO.Path]::GetFileName($obj.name)
    Copy-Item -LiteralPath "$work\raw\$file" -Destination $out
    if ($file -like 'Amiga_up_*.geo') {
        Push-Location $out
        try {
            & "$runtime\lua.exe" "$PSScriptRoot\clean-cover.lua" $file
            if ($LASTEXITCODE) { throw 'Cover mesh cleanup failed.' }
        } finally {
            Pop-Location
        }
    }
    # The two lamp slots in the FBX are reversed relative to the molded labels.
    if ($file -like 'Power_Drive_Lamp_*.geo') {
        $obj.material_infos[0].name = 'a500_Power_Lamp'
        $obj.material_infos[1].name = 'a500_Drive_Lamp'
    }
    $obj.name = "props/a500_cpu/$file"
    for ($i = 0; $i -lt $obj.materials.Count; ++$i) {
        $mat = $obj.materials[$i]
        $name = $obj.material_infos[$i].name
        $base = @(1, 1, 1, 1)
        $roughness = 0.56
        $emission = @(1, 1, 1, 0)
        $surfaceUV = 0
        $maps = @()
        switch ($name) {
            { $_ -in 'a500_top','a500_case' } {
                if ($file -match '^(Drive|power)_text') {
                    $base = @(0.54, 0.48, 0.42, 1)
                } else {
                    $surfaceUV = 1
                    $maps += New-Map uBaseOpacityMap 0 'amiga_case_grey-light'
                    $maps += New-Map uOcclusionRoughnessMetalnessMap 1 case_orm
                    if ($name -eq 'a500_top') { $maps += New-Map uNormalMap 2 case_normal }
                }
            }
            'a500_black' { $base = @(0.005, 0.005, 0.006, 1); $roughness = 0.87 }
            'a500_cpu_small_Logo' { $maps += New-Map uBaseOpacityMap 0 commodore_logo_white; $roughness = 0.32 }
            'a500_keyb_led' { $base = @(0.11, 0.006, 0.006, 1); $roughness = 0.26 }
            'a500_Drive_Lamp' { $base = @(0.32, 0.016, 0.006, 1); $roughness = 0.24 }
            'a500_Power_Lamp' {
                $base = @(0.18, 0.42, 0.009, 1)
                $emission = @(0.28, 1, 0.012, 95)
                $roughness = 0.24
            }
            default {
                $swatch = $mat.textures[1].path
                if ($swatch -notmatch 'amiga_case_grey-(light|dark)\.png$') { throw "Unknown material $name" }
                $maps += New-Map uBaseOpacityMap 0 "keys_$($Matches[1])"
                $roughness = 0.46
            }
        }
        $mat.program = $shader
        $maps += New-Map uAmbientMap 6 a500_ao
        $mat.textures = $maps
        $mat['values'] = @(
            [ordered]@{name='uOpenPBRBaseColor'; type='vec4'; value=$base}
            [ordered]@{name='uOpenPBRBase'; type='vec4'; value=@(1, 0.12, 0, 1)}
            [ordered]@{name='uOpenPBRSpecularColor'; type='vec4'; value=@(1, 1, 1, 1)}
            [ordered]@{name='uOpenPBRSpecular'; type='vec4'; value=@(1, $roughness, 1.5, 0)}
            [ordered]@{name='uOpenPBRSurface'; type='vec4'; value=@(0, 0, $surfaceUV, 0)}
            [ordered]@{name='uOpenPBREmission'; type='vec4'; value=$emission}
        )
    }
}
Write-AssetJson "$out\a500_cpu.scn" $scene

# Bake the static assembly once, then return UV1 to each original local mesh.
$previousPath = $env:LUA_CPATH
try {
    $env:LUA_CPATH = "$runtime\?.dll;$root\build\native\Release\?.dll"
    & "$runtime\lua.exe" "$PSScriptRoot\bake-ao.lua" merge $out "$work\assembly.geo"
    if ($LASTEXITCODE) { throw 'Cannot assemble A500 geometry for baking.' }
    & $Baker "$work\assembly.geo" --output "$work\baked.geo" --texture "$work\surface.png" --size 2048 --distance 32 --samples 128 --padding 4 --surface --curvature-radius 4
    if ($LASTEXITCODE) { throw 'A500 ambient occlusion bake failed.' }
    & "$runtime\lua.exe" "$PSScriptRoot\bake-ao.lua" split $out "$work\baked.geo" "$work\shell.bin"
    if ($LASTEXITCODE) { throw 'Cannot distribute A500 ambient occlusion UVs.' }
    & $Python "$PSScriptRoot\patina.py" $work
    if ($LASTEXITCODE) { throw 'A500 surface texture generation failed.' }
    & "$runtime\lua.exe" "$PSScriptRoot\bake-contact.lua" "$root\project\resources\machines\commodore_amiga_500.scn" "$out\contact.png"
    if ($LASTEXITCODE) { throw 'A500 floor contact mask failed.' }
    foreach ($file in 'amiga_case_grey-light','case_orm','a500_ao') {
        $compression = if ($file -eq 'a500_ao') { 'BC4' } else { 'BC7' }
        Write-AssetJson "$out\$file.png.meta" @{profiles = @{default = [ordered]@{
            compression=$compression; srgb=0; 'generate-mips'=$true
        }}}
    }
} finally {
    $env:LUA_CPATH = $previousPath
}
# Keep unchanged assets intact when the editor or another process has them open.
New-Item -ItemType Directory -Force -Path $destination | Out-Null
foreach ($file in Get-ChildItem -File -Path "$out\*.geo","$out\*.png","$out\*.png.meta","$out\a500_cpu.scn") {
    $target = Join-Path $destination $file.Name
    if ((Test-Path -LiteralPath $target) -and
        (Get-FileHash -LiteralPath $file.FullName).Hash -eq (Get-FileHash -LiteralPath $target).Hash) { continue }
    Copy-Item -LiteralPath $file.FullName -Destination $target
}
Write-Host "Imported $($scene.objects.Count) Amiga 500 meshes into $destination"
