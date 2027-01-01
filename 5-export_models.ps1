#requires -Version 7.3
[CmdletBinding()]
param(
    [string]$HarfangRoot = $env:HARFANG_ROOT,
    [string]$Exporter,
    [string[]]$Machine
)

$ErrorActionPreference = 'Stop'
if (!$HarfangRoot) { $HarfangRoot = 'C:\works\dev\harfang' }
if (!$Exporter) { $Exporter = "$HarfangRoot\install\gltf_exporter\gltf_exporter.exe" }
$Exporter = (Resolve-Path -LiteralPath $Exporter).Path
$resources = "$PSScriptRoot\project\resources"

# HARFANG 4.0.0 exports the texture slots but looks for the old PBR uniform names.
function Set-MaterialFactors($gltf, $scene) {
    $objects = @{}
    $ambientMaps = @{}
    foreach ($instance in $scene.instances) {
        $prop = Get-Content -LiteralPath "$resources\$($instance.name)" -Raw | ConvertFrom-Json -AsHashtable
        foreach ($node in $prop.nodes) {
            $index = $node.components[2]
            if ($node.disabled -or $index -eq 4294967295) { continue }
            $obj = $prop.objects[$index]
            if (!$obj -or $objects.ContainsKey($obj.name)) { throw "Missing or ambiguous object on $($node.name)" }
            $objects[$obj.name] = $obj
        }
    }
    if ($gltf.meshes.Count -ne $objects.Count -or !$objects.Count) {
        throw "Expected $($objects.Count) visible objects, exported $($gltf.meshes.Count)"
    }
    foreach ($mesh in $gltf.meshes) {
        $obj = $objects[$mesh.name]
        if (!$obj) { throw "Unknown mesh $($mesh.name)" }
        foreach ($part in $mesh.primitives) {
            $mat = $gltf.materials[$part.material]
            $slot = [array]::IndexOf(@($obj.material_infos.name), $mat.name)
            if ($slot -lt 0) { throw "Unknown material $($mat.name) on $($mesh.name)" }
            $u = @{}
            foreach ($value in $obj.materials[$slot]['values']) { $u[$value.name] = $value.value }
            if (!$u.uOpenPBRBaseColor) { throw "Expected OpenPBR on $($mesh.name)" }
            if (!$mat.pbrMetallicRoughness) { $mat.pbrMetallicRoughness = [ordered]@{} }
            $pbr = $mat.pbrMetallicRoughness
            $color = $u.uOpenPBRBaseColor
            if ($pbr.baseColorTexture) { $color = @(1, 1, 1, $color[3]) }
            $pbr.baseColorFactor = $color
            if (!$pbr.metallicRoughnessTexture) {
                $pbr.metallicFactor = $u.uOpenPBRBase[2]
                $pbr.roughnessFactor = $u.uOpenPBRSpecular[1]
            }
            # HARFANG 4.0.0 exports UV1 but only recognizes the old uOcclusionMap name.
            foreach ($binding in $obj.materials[$slot].textures) {
                if ($binding.name -ne 'uAmbientMap') { continue }
                if ($null -eq $part.attributes.TEXCOORD_1) { throw "Missing AO coordinates on $($mesh.name)" }
                $file = $binding.path
                if (!$ambientMaps.ContainsKey($file)) {
                    $ambientMaps[$file] = $gltf.textures.Count
                    $gltf.textures += [ordered]@{source=$gltf.images.Count}
                    $gltf.images += [ordered]@{name=($file -replace '\.png$',''); mimeType='image/png'}
                }
                $mat.occlusionTexture = [ordered]@{index=$ambientMaps[$file]; texCoord=1}
                if ($u.uOpenPBRSurface -and $u.uOpenPBRSurface[2] -gt 0.5) {
                    if ($pbr.baseColorTexture) { $pbr.baseColorTexture.texCoord = 1 }
                    if ($pbr.metallicRoughnessTexture) { $pbr.metallicRoughnessTexture.texCoord = 1 }
                }
            }
            $emission = $u.uOpenPBREmission
            if ($emission[3] -gt 0) {
                $mat.emissiveFactor = @(foreach ($c in $emission[0..2]) { $c * $emission[3] / 100 })
            }
        }
    }
}

# Reuse tracked PNGs. Compact HARFANG's embedded geometry into one aligned buffer.
function Write-Machine($gltf, $directory) {
    $credit = Join-Path $directory 'attribution.txt'
    if (Test-Path -LiteralPath $credit -PathType Leaf) {
        $gltf.asset.copyright = (Get-Content -LiteralPath $credit -Raw).Trim().ReplaceLineEndings(" ")
    }
    foreach ($image in $gltf.images) {
        $file = "$($image.name).png"
        if ($image.mimeType -ne 'image/png' -or !(Test-Path -LiteralPath "$resources\$file" -PathType Leaf)) {
            throw "Missing source PNG for $($image.name)"
        }
        $image.Remove('bufferView')
        $image.uri = '../../../project/resources/' + (($file.Split('/') | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/')
    }
    # Keep decals on their original UV tile when the source uses edge clamping.
    $clamp = $null
    foreach ($texture in $gltf.textures) {
        $meta = "$resources\$($gltf.images[$texture.source].name).png.meta"
        if (!(Test-Path -LiteralPath $meta)) { continue }
        $profile = (Get-Content -LiteralPath $meta -Raw | ConvertFrom-Json).profiles.default
        if ($profile.'wrap-U' -eq 'Clamp' -and $profile.'wrap-V' -eq 'Clamp') {
            if ($null -eq $clamp) {
                if (!$gltf.samplers) { $gltf.samplers = @() }
                $clamp = $gltf.samplers.Count
                $gltf.samplers += [ordered]@{wrapS=33071; wrapT=33071}
            }
            $texture.sampler = $clamp
        }
    }
    $views = [Collections.Generic.List[object]]::new()
    $remap = @{}
    $bin = [IO.MemoryStream]::new()
    try {
        foreach ($accessor in $gltf.accessors) {
            $old = $accessor.bufferView
            if (!$remap.ContainsKey($old)) {
                $view = $gltf.bufferViews[$old]
                $uri = $gltf.buffers[$view.buffer].uri
                if (!$uri.StartsWith('data:application/octet-stream;base64,')) { throw 'Expected an embedded glTF buffer.' }
                $bytes = [Convert]::FromBase64String($uri.Substring($uri.IndexOf(',') + 1))
                while ($bin.Length % 4) { $bin.WriteByte(0) }
                $offset = $bin.Length
                $bin.Write($bytes, [int]$view.byteOffset, $view.byteLength)
                $view.buffer = 0
                $view.byteOffset = $offset
                $remap[$old] = $views.Count
                $views.Add($view)
            }
            $accessor.bufferView = $remap[$old]
        }
        foreach ($mesh in $gltf.meshes) {
            foreach ($p in $mesh.primitives) {
                $views[$gltf.accessors[$p.indices].bufferView].target = 34963
                foreach ($attr in $p.attributes.Values) { $views[$gltf.accessors[$attr].bufferView].target = 34962 }
            }
        }
        $gltf.bufferViews = $views
        $gltf.buffers = @([ordered]@{byteLength=$bin.Length; uri='machine.bin'})
        $gltf.scene = 0
        $json = ($gltf | ConvertTo-Json -Depth 50).ReplaceLineEndings([string][char]10)
        [IO.Directory]::CreateDirectory($directory) | Out-Null
        [IO.File]::WriteAllBytes("$directory\machine.bin", $bin.ToArray())
        [IO.File]::WriteAllText("$directory\machine.gltf", $json + [char]10)
    } finally {
        $bin.Dispose()
    }
}

$previousRoot = $env:HARFANG_ROOT
Push-Location $PSScriptRoot
try {
    $scenes = Get-ChildItem -LiteralPath "$resources\machines" -File -Filter '*.scn' | Sort-Object Name
    if (!$scenes) { throw 'No machine scenes found.' }
    foreach ($name in $Machine) {
        if ($name -notin $scenes.BaseName) { throw "Unknown machine scene '$name'." }
    }
    $work = New-Item -ItemType Directory -Force build\models
    $env:HARFANG_ROOT = (Resolve-Path -LiteralPath $HarfangRoot).Path
    & .\1-compile_resources.bat *> "$work\assetc.log"
    if ($LASTEXITCODE) { throw "Asset compilation failed. See $work\assetc.log" }
    $seen = @{}
    foreach ($file in $scenes) {
        $id = ($file.BaseName.ToLowerInvariant() -replace '[^a-z0-9]+','_').Trim('_')
        if (!$id -or $id -match '^(con|aux|nul|prn|com\d|lpt\d)$' -or $seen[$id]) { throw "Invalid or duplicate model ID '$id'." }
        $seen[$id] = $true
        if ($Machine -and $file.BaseName -notin $Machine) { continue }
        $scene = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json -AsHashtable
        & $Exporter -out build/models -name "$id.gltf" -filter_disabled_node -compiled-resource-path project/assets_compiled -source-resource-path project/resources "project/assets_compiled/machines/$($file.Name)" *> "$work\$id.log"
        if ($LASTEXITCODE) { throw "Export failed. See $work\$id.log" }
        $gltf = Get-Content -LiteralPath "$work\$id.gltf" -Raw | ConvertFrom-Json -AsHashtable
        Set-MaterialFactors $gltf $scene
        Write-Machine $gltf "$PSScriptRoot\works\models\$id"
        Write-Host "$id exported $($gltf.meshes.Count) meshes"
    }
} finally {
    $env:HARFANG_ROOT = $previousRoot
    Pop-Location
}
