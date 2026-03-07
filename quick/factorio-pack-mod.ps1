$ErrorActionPreference = "Stop"
$factorioModsDir = "$env:APPDATA\Factorio\mods"
$modListPath = "$factorioModsDir\mod-list.json"
$modSettingsPath = "$factorioModsDir\mod-settings.dat"
$outDir = [Environment]::GetFolderPath("UserProfile") + "\Downloads"
$dateStr = Get-Date -Format "yyyyMMdd"
$outBaseName = "factorio-mod-$dateStr"

if (-not (Test-Path $factorioModsDir)) {
    Write-Error "Factorio mods 目录不存在: $factorioModsDir"
}
if (-not (Test-Path $modListPath)) {
    Write-Error "mod-list.json 不存在: $modListPath"
}

function Get-ModNameFromZipEntryName {
    param([string]$entryName)
    $base = [System.IO.Path]::GetFileNameWithoutExtension($entryName)
    $modName = $base -replace '_\d+(\.\d+)*$', ''
    if ($modName -eq '') { $modName = $base }
    return $modName
}

function Get-VersionFromZipEntryName {
    param([string]$entryName)
    $base = [System.IO.Path]::GetFileNameWithoutExtension($entryName)
    if ($base -match '_(\d+(\.\d+)*)$') { return $matches[1] }
    return '0'
}

$existingModVersions = @{}
$existingPacks = Get-ChildItem -Path $outDir -Filter "factorio-mod-*.zip" -ErrorAction SilentlyContinue
if ($existingPacks.Count -gt 0) {
    $zip = $null
    foreach ($pack in $existingPacks) {
        try {
            $zip = [System.IO.Compression.ZipFile]::OpenRead($pack.FullName)
            foreach ($e in $zip.Entries) {
                if (-not $e.Name) { continue }
                $name = $e.Name.TrimEnd('/')
                if ($name.EndsWith(".zip", [StringComparison]::OrdinalIgnoreCase)) {
                    $modName = Get-ModNameFromZipEntryName $name
                    $ver = [System.Version](Get-VersionFromZipEntryName $name)
                    if (-not $existingModVersions.ContainsKey($modName) -or $ver -gt $existingModVersions[$modName]) {
                        $existingModVersions[$modName] = $ver
                    }
                }
            }
        }
        finally {
            if ($zip) { $zip.Dispose(); $zip = $null }
        }
    }
    Write-Host "增量基准: 共 $($existingPacks.Count) 个前序包，已含 $($existingModVersions.Count) 个 mod（按版本比对），将跳过无更新项" -ForegroundColor Cyan
}

$outZip = Join-Path $outDir "$outBaseName.zip"
$n = 2
while (Test-Path $outZip) {
    $outZip = Join-Path $outDir "$outBaseName-$n.zip"
    $n++
}

$modList = Get-Content $modListPath -Raw | ConvertFrom-Json
$enabledMods = $modList.mods | Where-Object { $_.enabled -eq $true }

$tempDir = [System.IO.Path]::GetTempPath() + "factorio-pack-mod-" + [guid]::NewGuid().ToString("N")
New-Item -ItemType Directory -Path $tempDir -Force | Out-Null

try {
    Copy-Item $modListPath (Join-Path $tempDir "mod-list.json") -Force
    if (Test-Path $modSettingsPath) {
        Copy-Item $modSettingsPath (Join-Path $tempDir "mod-settings.dat") -Force
    }

    $modNameToZip = @{}
    Get-ChildItem -Path $factorioModsDir -Filter "*.zip" -ErrorAction SilentlyContinue | ForEach-Object {
        $parsed = Get-ModNameFromZipEntryName $_.Name
        $verStr = Get-VersionFromZipEntryName $_.Name
        if (-not $modNameToZip.ContainsKey($parsed)) {
            $modNameToZip[$parsed] = $_
        }
        else {
            $existingVer = [System.Version](Get-VersionFromZipEntryName $modNameToZip[$parsed].Name)
            $thisVer = [System.Version]$verStr
            if ($thisVer -gt $existingVer) { $modNameToZip[$parsed] = $_ }
        }
    }

    $addedCount = 0
    foreach ($mod in $enabledMods) {
        $zipPath = $modNameToZip[$mod.name]
        if (-not $zipPath) {
            Write-Warning "跳过（无 zip）: $($mod.name)"
            continue
        }
        $ourVer = [System.Version](Get-VersionFromZipEntryName $zipPath.Name)
        $existingVer = $existingModVersions[$mod.name]
        if ($null -ne $existingVer -and $ourVer -le $existingVer) {
            Write-Verbose "跳过（版本未更新）: $($mod.name) 本地 $ourVer <= 前序 $existingVer"
            continue
        }
        Copy-Item $zipPath.FullName (Join-Path $tempDir $zipPath.Name) -Force
        $addedCount++
    }

    if ($addedCount -eq 0) {
        Write-Host "没有新增 mod，跳过打包。" -ForegroundColor Yellow
    }
    else {
        Compress-Archive -Path "$tempDir\*" -DestinationPath $outZip -Force
        Write-Host "已生成: $outZip（配置 2 个 + 本次 mod $addedCount 个）" -ForegroundColor Green
    }
}
finally {
    Remove-Item -Recurse -Force $tempDir -ErrorAction SilentlyContinue
}
