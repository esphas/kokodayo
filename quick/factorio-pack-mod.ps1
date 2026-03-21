
[CmdletBinding()]
param(
    [Alias("m")]
    [switch]$Merge
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression.FileSystem
$outDir = [Environment]::GetFolderPath("UserProfile") + "\Downloads"
$dateStr = Get-Date -Format "yyyyMMdd"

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

function Extract-ZipEntryToFile {
    param(
        [System.IO.Compression.ZipArchiveEntry]$Entry,
        [string]$DestinationPath
    )
    $dir = [System.IO.Path]::GetDirectoryName($DestinationPath)
    if ($dir -and -not (Test-Path $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    [System.IO.Compression.ZipFileExtensions]::ExtractToFile($Entry, $DestinationPath, $true)
}

if ($Merge) {
    $sourcePacks = @(Get-ChildItem -Path $outDir -Filter "factorio-mod-*.zip" -ErrorAction SilentlyContinue)
    if ($sourcePacks.Count -eq 0) {
        Write-Error "Downloads 下未找到 factorio-mod-*.zip，无法合并。"
    }

    $bestMods = @{}
    $zip = $null
    foreach ($pack in $sourcePacks) {
        try {
            $zip = [System.IO.Compression.ZipFile]::OpenRead($pack.FullName)
            foreach ($e in $zip.Entries) {
                if ($e.FullName.EndsWith('/')) { continue }
                $leaf = [System.IO.Path]::GetFileName($e.FullName)
                if (-not $leaf) { continue }
                if (-not $leaf.EndsWith(".zip", [StringComparison]::OrdinalIgnoreCase)) { continue }
                $modName = Get-ModNameFromZipEntryName $leaf
                $ver = [System.Version](Get-VersionFromZipEntryName $leaf)
                $cur = $bestMods[$modName]
                if ($null -eq $cur -or $ver -gt $cur.Ver) {
                    $bestMods[$modName] = @{
                        Ver           = $ver
                        PackPath      = $pack.FullName
                        EntryFullName = $e.FullName
                        FileName      = $leaf
                    }
                }
            }
        }
        finally {
            if ($zip) { $zip.Dispose(); $zip = $null }
        }
    }

    $latestPack = $sourcePacks | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    Write-Verbose "合并: 共 $($sourcePacks.Count) 个源包，mod $($bestMods.Count) 个（每 mod 保留最高版本）"
    Write-Verbose "配置: 取自最近修改的包 $($latestPack.Name)"

    $mergeBaseName = "factorio-mod-merged-$dateStr"
    $outZip = Join-Path $outDir "$mergeBaseName.zip"
    $n = 2
    while (Test-Path $outZip) {
        $outZip = Join-Path $outDir "$mergeBaseName-$n.zip"
        $n++
    }

    $tempDir = [System.IO.Path]::GetTempPath() + "factorio-pack-mod-merge-" + [guid]::NewGuid().ToString("N")
    New-Item -ItemType Directory -Path $tempDir -Force | Out-Null

    try {
        $zip = $null
        try {
            $zip = [System.IO.Compression.ZipFile]::OpenRead($latestPack.FullName)
            foreach ($cfg in @("mod-list.json", "mod-settings.dat")) {
                $ent = $zip.GetEntry($cfg)
                if ($null -eq $ent) { $ent = $zip.Entries | Where-Object { $_.Name -eq $cfg } | Select-Object -First 1 }
                if ($ent) {
                    Extract-ZipEntryToFile -Entry $ent -DestinationPath (Join-Path $tempDir $cfg)
                }
            }
        }
        finally {
            if ($zip) { $zip.Dispose(); $zip = $null }
        }
        if (-not (Test-Path (Join-Path $tempDir "mod-list.json"))) {
            Write-Warning "在最近修改的源包 $($latestPack.Name) 中未找到 mod-list.json。"
        }
        if (-not (Test-Path (Join-Path $tempDir "mod-settings.dat"))) {
            Write-Warning "在最近修改的源包 $($latestPack.Name) 中未找到 mod-settings.dat（可选）。"
        }

        $modsByPack = @{}
        foreach ($kv in $bestMods.GetEnumerator()) {
            $path = $kv.Value.PackPath
            if (-not $modsByPack[$path]) { $modsByPack[$path] = [System.Collections.ArrayList]::new() }
            $null = $modsByPack[$path].Add($kv)
        }
        foreach ($packPath in $modsByPack.Keys) {
            $zip = $null
            try {
                $zip = [System.IO.Compression.ZipFile]::OpenRead($packPath)
                foreach ($kv in $modsByPack[$packPath]) {
                    $info = $kv.Value
                    $ent = $zip.GetEntry($info.EntryFullName)
                    if ($null -eq $ent) {
                        $ent = $zip.Entries | Where-Object { $_.FullName -eq $info.EntryFullName } | Select-Object -First 1
                    }
                    if (-not $ent) {
                        Write-Warning "合并时找不到条目: $($info.FileName) @ $packPath"
                        continue
                    }
                    $dest = Join-Path $tempDir $info.FileName
                    Extract-ZipEntryToFile -Entry $ent -DestinationPath $dest
                }
            }
            finally {
                if ($zip) { $zip.Dispose(); $zip = $null }
            }
        }

        $itemCount = (Get-ChildItem -Path $tempDir -File).Count
        if ($itemCount -eq 0) {
            Write-Error "合并结果为空，未生成 zip。"
        }
        Compress-Archive -Path (Join-Path $tempDir "*") -DestinationPath $outZip -Force
        Write-Host "已生成合并包: $outZip（共 $itemCount 个文件）" -ForegroundColor Green

        $mergedMods = @{}
        $zip = $null
        try {
            $zip = [System.IO.Compression.ZipFile]::OpenRead($outZip)
            foreach ($e in $zip.Entries) {
                if ($e.FullName.EndsWith('/')) { continue }
                $leaf = [System.IO.Path]::GetFileName($e.FullName)
                if (-not $leaf -or -not $leaf.EndsWith(".zip", [StringComparison]::OrdinalIgnoreCase)) { continue }
                $modName = Get-ModNameFromZipEntryName $leaf
                $ver = [System.Version](Get-VersionFromZipEntryName $leaf)
                $mergedMods[$modName] = $ver
            }
        }
        finally {
            if ($zip) { $zip.Dispose(); $zip = $null }
        }
        $verifyOk = $true
        foreach ($kv in $bestMods.GetEnumerator()) {
            $modName = $kv.Key
            $expected = $kv.Value.Ver
            $actual = $mergedMods[$modName]
            if ($null -eq $actual -or $actual -ne $expected) {
                Write-Host "验证失败: mod $modName 期望 $expected，合并包中为 $actual" -ForegroundColor Red
                $verifyOk = $false
            }
        }
        if ($mergedMods.Count -ne $bestMods.Count) {
            Write-Host "验证失败: 合并包 mod 数 $($mergedMods.Count) 与预期 $($bestMods.Count) 不一致" -ForegroundColor Red
            $verifyOk = $false
        }
        if ($verifyOk) {
            foreach ($p in $sourcePacks) {
                Remove-Item -LiteralPath $p.FullName -Force
                Write-Verbose "已删除: $($p.Name)"
            }
            Write-Host "已删除 $($sourcePacks.Count) 个源包，合并完成。" -ForegroundColor Green
        }
        else {
            Write-Error "验证未通过，未删除源包。请检查合并结果。"
        }
    }
    finally {
        Remove-Item -Recurse -Force $tempDir -ErrorAction SilentlyContinue
    }
    return
}

$factorioModsDir = "$env:APPDATA\Factorio\mods"
$modListPath = "$factorioModsDir\mod-list.json"
$modSettingsPath = "$factorioModsDir\mod-settings.dat"
$outBaseName = "factorio-mod-$dateStr"

if (-not (Test-Path $factorioModsDir)) {
    Write-Error "Factorio mods 目录不存在: $factorioModsDir"
}
if (-not (Test-Path $modListPath)) {
    Write-Error "mod-list.json 不存在: $modListPath"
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
    Write-Verbose "增量基准: 共 $($existingPacks.Count) 个前序包，已含 $($existingModVersions.Count) 个 mod（按版本比对），将跳过无更新项"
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
        Write-Verbose "添加: $($mod.name) $ourVer"
        Copy-Item $zipPath.FullName (Join-Path $tempDir $zipPath.Name) -Force
        $addedCount++
    }

    if ($addedCount -eq 0) {
        Write-Host "没有新增 mod，跳过打包。" -ForegroundColor Yellow
    }
    else {
        Compress-Archive -Path (Join-Path $tempDir "*") -DestinationPath $outZip -Force
        Write-Host "已生成: $outZip（配置 2 个 + 本次 mod $addedCount 个）" -ForegroundColor Green
    }
}
finally {
    Remove-Item -Recurse -Force $tempDir -ErrorAction SilentlyContinue
}
