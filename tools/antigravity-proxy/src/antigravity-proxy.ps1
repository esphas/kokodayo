<#
.SYNOPSIS
    antigravity-proxy unified CLI for managing Google Antigravity proxy launcher and shortcuts.
.DESCRIPTION
    Designed for Scoop lifecycle integration (current junction + persist data/ directory)
    and compatible with both Windows PowerShell 5.1 and PowerShell 7+.
#>
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$CliArgs
)

$ErrorActionPreference = 'Stop'

# ==============================================================================
# Paths & Environment
# ==============================================================================

$script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$script:LauncherName = 'LaunchAntigravity.exe'
$script:TargetAppName = 'Antigravity.exe'
$script:MaxBackups = 20

function Resolve-CanonicalAppDir {
    param([string]$ScriptDir)

    $fullScriptDir = [System.IO.Path]::GetFullPath($ScriptDir)
    $parent = Split-Path -Path $fullScriptDir -Parent
    if (-not [string]::IsNullOrWhiteSpace($parent)) {
        $currentDir = Join-Path $parent 'current'
        if (Test-Path (Join-Path $currentDir $script:LauncherName)) {
            return [System.IO.Path]::GetFullPath($currentDir)
        }
    }
    return $fullScriptDir
}

$script:AppDir = Resolve-CanonicalAppDir -ScriptDir $PSScriptRoot
$script:IsScoopLayout = ((Split-Path -Path $script:AppDir -Leaf) -ieq 'current')
$script:LauncherPath = Join-Path $script:AppDir $script:LauncherName
$script:DefaultIniPath = Join-Path $script:AppDir 'defaults\proxy.ini'
$script:VersionFile = Join-Path $script:AppDir 'VERSION'

$script:DataDir = Join-Path $script:AppDir 'data'
$script:IniPath = Join-Path $script:DataDir 'proxy.ini'
$script:StatePath = Join-Path $script:DataDir 'state.json'
$script:LogPath = Join-Path $script:DataDir 'launcher.log'
$script:BackupDir = Join-Path $script:DataDir 'backups'

# ==============================================================================
# Basic Helpers
# ==============================================================================

function Get-ToolVersion {
    if (Test-Path $script:VersionFile) {
        $v = ([System.IO.File]::ReadAllText($script:VersionFile, $script:Utf8NoBom)).Trim()
        if ($v) { return $v }
    }
    return 'dev'
}

function Write-Utf8NoBom {
    param(
        [string]$Path,
        [string]$Content
    )
    $dir = Split-Path -Path $Path -Parent
    if ($dir -and -not (Test-Path $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    [System.IO.File]::WriteAllText($Path, $Content, $script:Utf8NoBom)
}

function Read-LinesUtf8Safe {
    param([string]$Path)
    $lines = New-Object System.Collections.Generic.List[string]
    $reader = New-Object System.IO.StreamReader($Path, $script:Utf8NoBom, $true)
    try {
        $first = $true
        while ($null -ne ($line = $reader.ReadLine())) {
            if ($first) {
                $line = $line.TrimStart([char]0xFEFF)
                $first = $false
            }
            $lines.Add($line)
        }
    }
    finally {
        $reader.Dispose()
    }
    return ,$lines.ToArray()
}

function Ensure-DataInitialized {
    if (-not (Test-Path $script:DataDir)) {
        New-Item -ItemType Directory -Path $script:DataDir -Force | Out-Null
    }
    if (-not (Test-Path $script:IniPath) -and (Test-Path $script:DefaultIniPath)) {
        Copy-Item -Path $script:DefaultIniPath -Destination $script:IniPath -Force
    }
}

function Normalize-Path {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $null }
    try {
        return [System.IO.Path]::GetFullPath($Path.Trim())
    }
    catch {
        return $Path.Trim()
    }
}

function Say {
    param(
        [string]$Message,
        [string]$Color = 'Gray',
        [switch]$Quiet
    )
    if (-not $Quiet) {
        Write-Host $Message -ForegroundColor $Color
    }
}

# ==============================================================================
# State & INI Helpers
# ==============================================================================

function Read-State {
    if (-not (Test-Path $script:StatePath)) { return $null }
    try {
        $raw = [System.IO.File]::ReadAllText($script:StatePath, $script:Utf8NoBom)
        if ([string]::IsNullOrWhiteSpace($raw)) { return $null }
        return ($raw | ConvertFrom-Json)
    }
    catch {
        return $null
    }
}

function Write-State {
    param([System.Collections.IDictionary]$StateObj)
    Ensure-DataInitialized
    $json = ($StateObj | ConvertTo-Json -Depth 5) + "`n"
    Write-Utf8NoBom -Path $script:StatePath -Content $json
}

function Parse-IniEntries {
    param([string]$Path)
    $entries = New-Object System.Collections.Generic.List[object]
    if (-not (Test-Path $Path)) { return ,$entries.ToArray() }

    foreach ($raw in (Read-LinesUtf8Safe -Path $Path)) {
        $line = $raw.Trim()
        if ($line.Length -eq 0 -or $line.StartsWith('#') -or $line.StartsWith(';')) { continue }
        $eq = $line.IndexOf('=')
        if ($eq -le 0) { continue }
        $k = $line.Substring(0, $eq).Trim()
        $v = $line.Substring($eq + 1).Trim()
        if ($k.Length -eq 0) { continue }
        $entries.Add([pscustomobject]@{ Key = $k; Value = $v })
    }
    return ,$entries.ToArray()
}

# ==============================================================================
# Argument Parsing & Shortcut Helpers
# ==============================================================================

function Split-FirstArgument {
    param([string]$RawArguments)

    if ([string]::IsNullOrWhiteSpace($RawArguments)) {
        return [pscustomobject]@{ First = $null; Rest = '' }
    }

    $s = $RawArguments.TrimStart()
    if ($s.Length -eq 0) {
        return [pscustomobject]@{ First = $null; Rest = '' }
    }

    if ($s[0] -eq '"') {
        $sb = New-Object System.Text.StringBuilder
        $i = 1
        while ($i -lt $s.Length) {
            $ch = $s[$i]
            if ($ch -eq '\') {
                $bsCount = 0
                while ($i -lt $s.Length -and $s[$i] -eq '\') {
                    $bsCount++
                    $i++
                }
                if ($i -lt $s.Length -and $s[$i] -eq '"') {
                    [void]$sb.Append('\', [int][Math]::Floor($bsCount / 2))
                    if (($bsCount % 2) -eq 1) {
                        [void]$sb.Append('"')
                        $i++
                    }
                    else {
                        $i++
                        break
                    }
                }
                else {
                    [void]$sb.Append('\', $bsCount)
                }
            }
            elseif ($ch -eq '"') {
                $i++
                break
            }
            else {
                [void]$sb.Append($ch)
                $i++
            }
        }
        $rest = if ($i -lt $s.Length) { $s.Substring($i).TrimStart() } else { '' }
        return [pscustomobject]@{ First = $sb.ToString(); Rest = $rest }
    }

    $idx = -1
    for ($i = 0; $i -lt $s.Length; $i++) {
        if ($s[$i] -eq ' ' -or $s[$i] -eq "`t") {
            $idx = $i
            break
        }
    }
    if ($idx -lt 0) {
        return [pscustomobject]@{ First = $s; Rest = '' }
    }
    return [pscustomobject]@{
        First = $s.Substring(0, $idx)
        Rest  = $s.Substring($idx).TrimStart()
    }
}

function Format-ManagedArguments {
    param(
        [string]$AppExe,
        [string]$ExtraArgs
    )
    $quotedApp = '"' + $AppExe + '"'
    if ([string]::IsNullOrWhiteSpace($ExtraArgs)) {
        return $quotedApp
    }
    return ($quotedApp + ' ' + $ExtraArgs.Trim())
}

function Quote-WinArg {
    param([string]$Arg)
    if ($null -eq $Arg -or $Arg.Length -eq 0) { return '""' }
    if ($Arg -notmatch '[\s"]') { return $Arg }

    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('"')
    $bs = 0
    for ($i = 0; $i -lt $Arg.Length; $i++) {
        $c = $Arg[$i]
        if ($c -eq '\') {
            $bs++
        }
        elseif ($c -eq '"') {
            [void]$sb.Append('\', $bs * 2 + 1)
            [void]$sb.Append('"')
            $bs = 0
        }
        else {
            if ($bs -gt 0) {
                [void]$sb.Append('\', $bs)
                $bs = 0
            }
            [void]$sb.Append($c)
        }
    }
    if ($bs -gt 0) {
        [void]$sb.Append('\', $bs * 2)
    }
    [void]$sb.Append('"')
    return $sb.ToString()
}

function Get-ShortcutSearchDirs {
    $candidates = @(
        [Environment]::GetFolderPath('Programs'),
        [Environment]::GetFolderPath('CommonPrograms'),
        (Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar'),
        [Environment]::GetFolderPath('Desktop'),
        [Environment]::GetFolderPath('CommonDesktopDirectory')
    )

    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $result = New-Object System.Collections.Generic.List[string]
    foreach ($d in $candidates) {
        if ([string]::IsNullOrWhiteSpace($d)) { continue }
        $norm = Normalize-Path $d
        $exists = $false
        if ($norm) {
            try { $exists = Test-Path -LiteralPath $norm -ErrorAction SilentlyContinue } catch { $exists = $false }
        }
        if ($exists -and $seen.Add($norm)) {
            $result.Add($norm)
        }
    }
    return ,$result.ToArray()
}

function Get-AntigravityShortcuts {
    param($WScriptShell)

    $items = New-Object System.Collections.Generic.List[object]
    $seenFiles = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)

    foreach ($dir in (Get-ShortcutSearchDirs)) {
        try {
            $files = Get-ChildItem -Path $dir -Filter '*.lnk' -Recurse -File -ErrorAction SilentlyContinue
        }
        catch {
            continue
        }
        foreach ($f in $files) {
            $full = Normalize-Path $f.FullName
            if (-not $seenFiles.Add($full)) { continue }

            try {
                $lnk = $WScriptShell.CreateShortcut($full)
            }
            catch {
                continue
            }

            $target = $lnk.TargetPath
            if ([string]::IsNullOrWhiteSpace($target)) { continue }

            $leaf = [System.IO.Path]::GetFileName($target)
            if ($leaf -ine $script:TargetAppName -and $leaf -ine $script:LauncherName) { continue }

            $normTarget = Normalize-Path $target
            $rawArgs = if ($null -eq $lnk.Arguments) { '' } else { $lnk.Arguments }

            $kind = 'direct'
            $argApp = $null
            $extraArgs = $rawArgs.Trim()

            if ($leaf -ieq $script:LauncherName) {
                $split = Split-FirstArgument -RawArguments $rawArgs
                $argApp = Normalize-Path $split.First
                $extraArgs = $split.Rest
                if ($normTarget -ieq (Normalize-Path $script:LauncherPath)) {
                    $kind = 'managed'
                }
                else {
                    $kind = 'stale-launcher'
                }
            }

            $items.Add([pscustomobject]@{
                Path             = $full
                Target           = $normTarget
                RawArguments     = $rawArgs
                WorkingDirectory = $lnk.WorkingDirectory
                IconLocation     = $lnk.IconLocation
                Description      = $lnk.Description
                Kind             = $kind
                ArgAppPath       = $argApp
                ExtraArgs        = $extraArgs
            })
        }
    }
    return ,$items.ToArray()
}

function Resolve-AntigravityExe {
    param(
        [string]$ExplicitPath,
        [object[]]$Shortcuts
    )

    if (-not [string]::IsNullOrWhiteSpace($ExplicitPath)) {
        $p = Normalize-Path $ExplicitPath
        if (Test-Path $p -PathType Leaf) { return $p }
        throw "指定的 Antigravity.exe 不存在: $ExplicitPath"
    }

    # 1) Direct shortcuts pointing to existing Antigravity.exe
    foreach ($x in $Shortcuts) {
        if ($x.Kind -eq 'direct' -and $x.Target -and (Test-Path $x.Target -PathType Leaf)) {
            return $x.Target
        }
    }

    # 2) Managed shortcuts pointing to existing Antigravity.exe
    foreach ($x in $Shortcuts) {
        if ($x.ArgAppPath -and (Test-Path $x.ArgAppPath -PathType Leaf)) {
            return $x.ArgAppPath
        }
    }

    # 3) Recorded path in state.json
    $state = Read-State
    if ($state -and $state.appPath) {
        $rec = Normalize-Path ([string]$state.appPath)
        if ($rec -and (Test-Path $rec -PathType Leaf)) { return $rec }
    }

    # 4) Common installation locations
    $known = @(
        (Join-Path $env:LOCALAPPDATA 'Programs\Antigravity\Antigravity.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\antigravity\Antigravity.exe'),
        (Join-Path $env:ProgramFiles 'Antigravity\Antigravity.exe')
    )
    if (${env:ProgramFiles(x86)}) {
        $known += (Join-Path ${env:ProgramFiles(x86)} 'Antigravity\Antigravity.exe')
    }
    foreach ($c in $known) {
        if ($c) {
            $ok = $false
            try { $ok = Test-Path -LiteralPath $c -PathType Leaf -ErrorAction SilentlyContinue } catch { $ok = $false }
            if ($ok) { return (Normalize-Path $c) }
        }
    }

    return $null
}

function Get-AntigravityVersion {
    param([string]$AppExe)

    try {
        $roots = @(
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
            'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
            'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
        )
        $rk = Get-ItemProperty -Path $roots -ErrorAction SilentlyContinue |
              Where-Object { $_.DisplayName -match '^Antigravity\b' } |
              Select-Object -First 1
        if ($rk -and $rk.DisplayVersion) {
            return [string]$rk.DisplayVersion
        }
    }
    catch {}

    if ($AppExe -and (Test-Path $AppExe)) {
        try {
            $vf = Join-Path (Split-Path -Path $AppExe -Parent) 'version'
            if (Test-Path $vf) {
                $v = ([System.IO.File]::ReadAllText($vf, $script:Utf8NoBom)).Trim()
                if ($v) { return $v }
            }
        }
        catch {}

        try {
            $pv = (Get-Item $AppExe).VersionInfo.ProductVersion
            if (-not [string]::IsNullOrWhiteSpace($pv)) {
                return $pv.Trim()
            }
        }
        catch {}
    }

    return 'unknown'
}

function Backup-Shortcut {
    param(
        [string]$ShortcutPath,
        [string]$Timestamp
    )

    if (-not (Test-Path $script:BackupDir)) {
        New-Item -ItemType Directory -Path $script:BackupDir -Force | Out-Null
    }

    $leaf = [System.IO.Path]::GetFileName($ShortcutPath)
    $dest = Join-Path $script:BackupDir ("{0}.{1}.bak" -f $leaf, $Timestamp)
    $idx = 1
    while (Test-Path $dest) {
        $dest = Join-Path $script:BackupDir ("{0}.{1}.{2}.bak" -f $leaf, $Timestamp, $idx)
        $idx++
    }

    try {
        Copy-Item -Path $ShortcutPath -Destination $dest -Force
    }
    catch {}

    # Prune old backups beyond $script:MaxBackups
    try {
        $all = Get-ChildItem -Path $script:BackupDir -Filter '*.bak' -File -ErrorAction SilentlyContinue |
               Sort-Object LastWriteTime -Descending
        if ($all -and $all.Count -gt $script:MaxBackups) {
            $all | Select-Object -Skip $script:MaxBackups | Remove-Item -Force -ErrorAction SilentlyContinue
        }
    }
    catch {}
}

# ==============================================================================
# Commands
# ==============================================================================

function Show-Help {
    $ver = Get-ToolVersion
    Write-Host "antigravity-proxy v$ver - Google Antigravity 代理启动器与快捷方式管理工具" -ForegroundColor Cyan
    Write-Host ''
    Write-Host '用法:'
    Write-Host '  antigravity-proxy <command> [options]'
    Write-Host ''
    Write-Host '命令:'
    Write-Host '  status                                    查看安装路径、代理配置、应用版本及快捷方式状态'
    Write-Host '  repair [options]                          接管或修复 Antigravity 快捷方式（幂等）'
    Write-Host '    --app <path>                              手动指定 Antigravity.exe 路径'
    Write-Host '    --dry-run, -n                             仅预览变更，不写入快捷方式'
    Write-Host '    --allow-missing                           找不到 Antigravity.exe 时仅提示不报错'
    Write-Host '    --quiet, -q                               静默模式'
    Write-Host '    --pause                                   结束后等待按键（用于开始菜单快捷方式）'
    Write-Host '  restore [--dry-run] [--quiet]             将受管快捷方式还原为直接指向 Antigravity.exe'
    Write-Host '  proxy [show]                              查看当前代理配置'
    Write-Host '  proxy set <url> [--no-proxy <list>]       设置代理地址（写入 data\proxy.ini）'
    Write-Host '  proxy reset                               从默认模板重置 data\proxy.ini'
    Write-Host '  edit                                      使用编辑器打开 data\proxy.ini'
    Write-Host '  log [--tail <n>] [--clear]                查看或清空启动器日志'
    Write-Host '  launch [args...]                          直接经代理启动器启动 Antigravity'
    Write-Host '  version, -v, --version                    显示版本信息'
    Write-Host '  help, -h, --help                          显示此帮助信息'
}

function Invoke-Status {
    Ensure-DataInitialized
    $ws = New-Object -ComObject WScript.Shell
    $shortcuts = Get-AntigravityShortcuts -WScriptShell $ws
    $appExe = Resolve-AntigravityExe -ExplicitPath $null -Shortcuts $shortcuts
    $appVer = if ($appExe) { Get-AntigravityVersion -AppExe $appExe } else { 'not found' }
    $state = Read-State
    $ver = Get-ToolVersion

    Write-Host ("antigravity-proxy v{0}" -f $ver) -ForegroundColor Cyan
    Write-Host ("  安装目录 : {0} ({1})" -f $script:AppDir, $(if ($script:IsScoopLayout) { 'Scoop current' } else { 'standalone' }))
    Write-Host ("  启动器   : {0} [{1}]" -f $script:LauncherPath, $(if (Test-Path $script:LauncherPath) { 'OK' } else { 'MISSING' }))
    Write-Host ("  数据目录 : {0}" -f $script:DataDir)
    Write-Host ("  配置文件 : {0}" -f $script:IniPath)
    Write-Host ''

    Write-Host '代理配置:' -ForegroundColor Cyan
    $entries = Parse-IniEntries -Path $script:IniPath
    if ($entries.Count -eq 0) {
        Write-Host '  (未配置任何环境变量)' -ForegroundColor Yellow
    }
    else {
        foreach ($e in $entries) {
            Write-Host ("  {0} = {1}" -f $e.Key, $e.Value)
        }
    }
    Write-Host ''

    Write-Host '目标应用:' -ForegroundColor Cyan
    if ($appExe) {
        Write-Host ("  路径     : {0}" -f $appExe)
        Write-Host ("  当前版本 : {0}" -f $appVer)
    }
    else {
        Write-Host '  未检测到 Antigravity.exe' -ForegroundColor Yellow
    }
    if ($state) {
        $lastVer = if ($state.appVersion) { $state.appVersion } else { 'unknown' }
        $lastAt = if ($state.lastRepairedAt) { $state.lastRepairedAt } else { 'unknown' }
        Write-Host ("  上次修复 : {0} (应用版本: {1})" -f $lastAt, $lastVer)
        if ($appExe -and $appVer -ne 'unknown' -and $lastVer -ne 'unknown' -and $appVer -ne $lastVer) {
            Write-Host '  提示     : Antigravity 版本已变化，建议运行 "antigravity-proxy repair"。' -ForegroundColor Yellow
        }
    }
    Write-Host ''

    Write-Host ("快捷方式 ({0} 个):" -f $shortcuts.Count) -ForegroundColor Cyan
    if ($shortcuts.Count -eq 0) {
        Write-Host '  未发现任何 Antigravity 快捷方式' -ForegroundColor Yellow
    }
    else {
        foreach ($x in $shortcuts) {
            $tag = ''
            $color = 'Green'
            if ($x.Kind -eq 'managed') {
                if ($appExe -and $x.ArgAppPath -ieq $appExe) {
                    $tag = '[OK]'
                    $color = 'Green'
                }
                else {
                    $tag = '[需修复: 目标路径不一致]'
                    $color = 'Yellow'
                }
            }
            elseif ($x.Kind -eq 'stale-launcher') {
                $tag = '[需修复: 指向旧启动器路径]'
                $color = 'Yellow'
            }
            else {
                $tag = '[需修复: 直连原程序]'
                $color = 'Yellow'
            }

            Write-Host ("  {0} {1}" -f $tag, $x.Path) -ForegroundColor $color
            if ($x.Kind -eq 'stale-launcher') {
                Write-Host ("        当前目标: {0}" -f $x.Target) -ForegroundColor DarkGray
            }
            if (-not [string]::IsNullOrWhiteSpace($x.ExtraArgs)) {
                Write-Host ("        附加参数: {0}" -f $x.ExtraArgs) -ForegroundColor DarkGray
            }
        }
    }

    return 0
}

function Invoke-Repair {
    param([string[]]$CmdArgs)

    $quiet = $false
    $pause = $false
    $dryRun = $false
    $allowMissing = $false
    $explicitApp = $null

    for ($i = 0; $i -lt $CmdArgs.Count; $i++) {
        $a = $CmdArgs[$i]
        switch ($a) {
            { $_ -in '--quiet', '-q' } { $quiet = $true }
            '--pause' { $pause = $true }
            { $_ -in '--dry-run', '-n' } { $dryRun = $true }
            '--allow-missing' { $allowMissing = $true }
            '--app' {
                if ($i + 1 -ge $CmdArgs.Count) { throw '--app 需要提供路径参数' }
                $i++
                $explicitApp = $CmdArgs[$i]
            }
            default { throw "repair 未知参数: $a" }
        }
    }

    $exitCode = 0
    try {
        Ensure-DataInitialized

        if (-not (Test-Path $script:LauncherPath -PathType Leaf)) {
            Say ("启动器不存在: {0}" -f $script:LauncherPath) -Color Red -Quiet:$quiet
            $exitCode = 1
            return $exitCode
        }

        $ws = New-Object -ComObject WScript.Shell
        $shortcuts = Get-AntigravityShortcuts -WScriptShell $ws
        $appExe = Resolve-AntigravityExe -ExplicitPath $explicitApp -Shortcuts $shortcuts

        if (-not $appExe) {
            if ($allowMissing) {
                Say '未检测到 Antigravity.exe，已跳过快捷方式修复。安装 Antigravity 后请运行 "antigravity-proxy repair"。' -Color Yellow -Quiet:$quiet
                $exitCode = 0
                return $exitCode
            }
            Say '找不到 Antigravity.exe，无法修复。可用 --app <path> 手动指定路径。' -Color Red -Quiet:$quiet
            $exitCode = 1
            return $exitCode
        }

        $expectedLauncher = Normalize-Path $script:LauncherPath
        $fixed = 0
        $ok = 0
        $skipped = 0
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'

        foreach ($x in $shortcuts) {
            $alreadyOk = ($x.Kind -eq 'managed') -and ($x.ArgAppPath -ieq $appExe)
            if ($alreadyOk) {
                $ok++
                continue
            }

            $newArgs = Format-ManagedArguments -AppExe $appExe -ExtraArgs $x.ExtraArgs
            if ($dryRun) {
                Say ("  [预览] 将修复: {0}" -f $x.Path) -Color Cyan -Quiet:$quiet
                Say ("         目标 -> {0}" -f $expectedLauncher) -Color DarkGray -Quiet:$quiet
                Say ("         参数 -> {0}" -f $newArgs) -Color DarkGray -Quiet:$quiet
                $fixed++
                continue
            }

            try {
                Backup-Shortcut -ShortcutPath $x.Path -Timestamp $stamp
                $lnk = $ws.CreateShortcut($x.Path)
                $lnk.TargetPath = $expectedLauncher
                $lnk.Arguments = $newArgs
                if ([string]::IsNullOrWhiteSpace($lnk.WorkingDirectory)) {
                    $lnk.WorkingDirectory = Split-Path -Path $appExe -Parent
                }
                if ([string]::IsNullOrWhiteSpace($lnk.IconLocation) -or $lnk.IconLocation -like '*LaunchAntigravity.exe*') {
                    $lnk.IconLocation = "$appExe,0"
                }
                if ([string]::IsNullOrWhiteSpace($lnk.Description)) {
                    $lnk.Description = 'Antigravity'
                }
                $lnk.WindowStyle = 1
                $lnk.Save()
                Say ("  已修复: {0}" -f $x.Path) -Color Green -Quiet:$quiet
                $fixed++
            }
            catch [System.UnauthorizedAccessException] {
                Say ("  跳过（需要管理员权限）: {0}" -f $x.Path) -Color Yellow -Quiet:$quiet
                $skipped++
            }
            catch {
                Say ("  跳过（写入失败: {0}）: {1}" -f $_.Exception.Message, $x.Path) -Color Yellow -Quiet:$quiet
                $skipped++
            }
        }

        # Only create a Start Menu shortcut if none exists anywhere under User Start Menu Programs
        $userPrograms = Normalize-Path ([Environment]::GetFolderPath('Programs'))
        $hasUserStartMenuLnk = $false
        if ($userPrograms) {
            $prefix = $userPrograms.TrimEnd('\') + '\'
            foreach ($x in $shortcuts) {
                if ($x.Path.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $hasUserStartMenuLnk = $true
                    break
                }
            }
        }

        if (-not $hasUserStartMenuLnk -and $userPrograms -and (Test-Path $userPrograms)) {
            $startMenuLnk = Join-Path $userPrograms 'Antigravity.lnk'
            if ($dryRun) {
                Say ("  [预览] 将新建开始菜单快捷方式: {0}" -f $startMenuLnk) -Color Cyan -Quiet:$quiet
                $fixed++
            }
            else {
                $lnk = $ws.CreateShortcut($startMenuLnk)
                $lnk.TargetPath = $expectedLauncher
                $lnk.Arguments = Format-ManagedArguments -AppExe $appExe -ExtraArgs ''
                $lnk.WorkingDirectory = Split-Path -Path $appExe -Parent
                $lnk.IconLocation = "$appExe,0"
                $lnk.Description = 'Antigravity'
                $lnk.WindowStyle = 1
                $lnk.Save()
                Say ("  已新建: {0}" -f $startMenuLnk) -Color Green -Quiet:$quiet
                $fixed++
            }
        }

        $appVer = Get-AntigravityVersion -AppExe $appExe
        if (-not $dryRun) {
            Write-State -StateObj ([ordered]@{
                appPath        = $appExe
                appVersion     = $appVer
                launcherPath   = $expectedLauncher
                lastRepairedAt = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
                fixed          = $fixed
                alreadyOk      = $ok
                skipped        = $skipped
            })
        }

        Say '' -Quiet:$quiet
        if ($dryRun) {
            Say ("预览完成: 需修复 {0} 个，已正常 {1} 个（未写入任何更改）。" -f $fixed, $ok) -Color Cyan -Quiet:$quiet
        }
        elseif ($fixed -eq 0 -and $skipped -eq 0) {
            Say ("一切正常，无需修复（检查了 {0} 个快捷方式）。" -f $ok) -Color Green -Quiet:$quiet
        }
        else {
            $summary = "修复完成: 已修复 {0} 个，原本正常 {1} 个" -f $fixed, $ok
            if ($skipped -gt 0) { $summary += ("，跳过 {0} 个" -f $skipped) }
            $summary += '。'
            Say $summary -Color Green -Quiet:$quiet
        }
        Say ("代理配置: {0}" -f $script:IniPath) -Quiet:$quiet
        if ($fixed -gt 0 -and -not $dryRun) {
            Say '提示: 如 Antigravity 正在运行，请退出后重新从快捷方式启动。' -Color Yellow -Quiet:$quiet
        }
    }
    finally {
        if ($pause) {
            Write-Host ''
            Write-Host '按任意键关闭窗口...' -ForegroundColor DarkGray
            try { $null = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown') } catch { Read-Host '按回车键继续' | Out-Null }
        }
    }

    return $exitCode
}

function Invoke-Restore {
    param([string[]]$CmdArgs)

    $quiet = $false
    $dryRun = $false

    foreach ($a in $CmdArgs) {
        switch ($a) {
            { $_ -in '--quiet', '-q' } { $quiet = $true }
            { $_ -in '--dry-run', '-n' } { $dryRun = $true }
            default { throw "restore 未知参数: $a" }
        }
    }

    $ws = New-Object -ComObject WScript.Shell
    $shortcuts = Get-AntigravityShortcuts -WScriptShell $ws
    $state = Read-State
    $recordedApp = if ($state -and $state.appPath) { Normalize-Path ([string]$state.appPath) } else { $null }

    $restored = 0
    $skipped = 0

    foreach ($x in $shortcuts) {
        if ($x.Kind -ne 'managed' -and $x.Kind -ne 'stale-launcher') { continue }

        $app = $x.ArgAppPath
        if (-not $app -or -not (Test-Path $app -PathType Leaf)) {
            $app = $recordedApp
        }
        if (-not $app -or -not (Test-Path $app -PathType Leaf)) {
            Say ("  跳过（无法确定原 Antigravity.exe 路径）: {0}" -f $x.Path) -Color Yellow -Quiet:$quiet
            $skipped++
            continue
        }

        if ($dryRun) {
            Say ("  [预览] 将还原: {0}" -f $x.Path) -Color Cyan -Quiet:$quiet
            Say ("         目标 -> {0}" -f $app) -Color DarkGray -Quiet:$quiet
            if (-not [string]::IsNullOrWhiteSpace($x.ExtraArgs)) {
                Say ("         参数 -> {0}" -f $x.ExtraArgs) -Color DarkGray -Quiet:$quiet
            }
            $restored++
            continue
        }

        try {
            $lnk = $ws.CreateShortcut($x.Path)
            $lnk.TargetPath = $app
            $lnk.Arguments = $x.ExtraArgs
            if ([string]::IsNullOrWhiteSpace($lnk.WorkingDirectory)) {
                $lnk.WorkingDirectory = Split-Path -Path $app -Parent
            }
            if ([string]::IsNullOrWhiteSpace($lnk.IconLocation) -or $lnk.IconLocation -like '*LaunchAntigravity.exe*') {
                $lnk.IconLocation = "$app,0"
            }
            $lnk.Save()
            Say ("  已还原: {0}" -f $x.Path) -Color Green -Quiet:$quiet
            $restored++
        }
        catch [System.UnauthorizedAccessException] {
            Say ("  跳过（需要管理员权限）: {0}" -f $x.Path) -Color Yellow -Quiet:$quiet
            $skipped++
        }
        catch {
            Say ("  跳过（写入失败: {0}）: {1}" -f $_.Exception.Message, $x.Path) -Color Yellow -Quiet:$quiet
            $skipped++
        }
    }

    if ($dryRun) {
        Say ("预览完成: 将还原 {0} 个快捷方式。" -f $restored) -Color Cyan -Quiet:$quiet
    }
    elseif ($restored -eq 0 -and $skipped -eq 0) {
        Say '未发现指向代理启动器的快捷方式。' -Color Yellow -Quiet:$quiet
    }
    else {
        $msg = "共还原 {0} 个快捷方式" -f $restored
        if ($skipped -gt 0) { $msg += ("，跳过 {0} 个" -f $skipped) }
        $msg += '。'
        Say $msg -Color Green -Quiet:$quiet
    }

    return 0
}

function Invoke-Proxy {
    param([string[]]$CmdArgs)

    Ensure-DataInitialized
    $sub = if ($CmdArgs.Count -gt 0) { $CmdArgs[0].ToLowerInvariant() } else { 'show' }

    switch ($sub) {
        'show' {
            Write-Host ("配置文件: {0}" -f $script:IniPath) -ForegroundColor Cyan
            $entries = Parse-IniEntries -Path $script:IniPath
            if ($entries.Count -eq 0) {
                Write-Host '  (空)' -ForegroundColor Yellow
            }
            else {
                foreach ($e in $entries) {
                    Write-Host ("  {0}={1}" -f $e.Key, $e.Value)
                }
            }
            return 0
        }

        'reset' {
            if (-not (Test-Path $script:DefaultIniPath)) {
                throw "找不到默认配置模板: $script:DefaultIniPath"
            }
            Copy-Item -Path $script:DefaultIniPath -Destination $script:IniPath -Force
            Write-Host ("已重置代理配置: {0}" -f $script:IniPath) -ForegroundColor Green
            return 0
        }

        'set' {
            if ($CmdArgs.Count -lt 2) {
                throw '用法: antigravity-proxy proxy set <url> [--no-proxy <list>]'
            }
            $proxyUrl = $CmdArgs[1].Trim()
            if ($proxyUrl -notmatch '^[a-zA-Z][a-zA-Z0-9+.-]*://\S+$') {
                throw "代理地址格式无效: '$proxyUrl'（示例: http://127.0.0.1:7890 或 socks5://127.0.0.1:1080）"
            }

            $noProxy = $null
            for ($i = 2; $i -lt $CmdArgs.Count; $i++) {
                if ($CmdArgs[$i] -eq '--no-proxy') {
                    if ($i + 1 -ge $CmdArgs.Count) { throw '--no-proxy 需要提供值' }
                    $i++
                    $noProxy = $CmdArgs[$i].Trim()
                }
                else {
                    throw "proxy set 未知参数: $($CmdArgs[$i])"
                }
            }

            $updates = New-Object System.Collections.Specialized.OrderedDictionary([System.StringComparer]::Ordinal)
            $updates['HTTPS_PROXY'] = $proxyUrl
            $updates['HTTP_PROXY'] = $proxyUrl
            $updates['https_proxy'] = $proxyUrl
            $updates['http_proxy'] = $proxyUrl
            if ($null -ne $noProxy) {
                $updates['NO_PROXY'] = $noProxy
                $updates['no_proxy'] = $noProxy
            }

            $existingLines = if (Test-Path $script:IniPath) { Read-LinesUtf8Safe -Path $script:IniPath } else { @() }
            $seenKeys = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::Ordinal)
            $outLines = New-Object System.Collections.Generic.List[string]

            foreach ($raw in $existingLines) {
                $trimmed = $raw.Trim()
                if ($trimmed.Length -gt 0 -and -not $trimmed.StartsWith('#') -and -not $trimmed.StartsWith(';')) {
                    $eq = $trimmed.IndexOf('=')
                    if ($eq -gt 0) {
                        $k = $trimmed.Substring(0, $eq).Trim()
                        if ($updates.Contains($k)) {
                            if ($seenKeys.Add($k)) {
                                $outLines.Add("$k=$($updates[$k])")
                            }
                            continue
                        }
                    }
                }
                $outLines.Add($raw)
            }

            foreach ($k in $updates.Keys) {
                if (-not $seenKeys.Contains($k)) {
                    $outLines.Add("$k=$($updates[$k])")
                }
            }

            Write-Utf8NoBom -Path $script:IniPath -Content (($outLines -join "`r`n") + "`r`n")
            Write-Host ("已更新代理地址为: {0}" -f $proxyUrl) -ForegroundColor Green
            if ($null -ne $noProxy) {
                Write-Host ("已更新 NO_PROXY 为: {0}" -f $noProxy) -ForegroundColor Green
            }
            Write-Host '下次启动 Antigravity 即生效。' -ForegroundColor DarkGray
            return 0
        }

        default {
            throw "proxy 未知子命令: $sub（可用: show, set, reset）"
        }
    }
}

function Invoke-Edit {
    Ensure-DataInitialized
    $editorSpec = $env:EDITOR
    if ([string]::IsNullOrWhiteSpace($editorSpec)) {
        $editorSpec = 'notepad.exe'
    }
    $split = Split-FirstArgument -RawArguments $editorSpec
    $editorExe = $split.First
    $editorArgs = if ([string]::IsNullOrWhiteSpace($split.Rest)) {
        Quote-WinArg $script:IniPath
    }
    else {
        $split.Rest + ' ' + (Quote-WinArg $script:IniPath)
    }

    Write-Host ("正在打开: {0}" -f $script:IniPath) -ForegroundColor Cyan
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $editorExe
    $psi.Arguments = $editorArgs
    $psi.UseShellExecute = $true
    [void][System.Diagnostics.Process]::Start($psi)
    return 0
}

function Invoke-Log {
    param([string[]]$CmdArgs)

    $tail = 20
    $clear = $false

    for ($i = 0; $i -lt $CmdArgs.Count; $i++) {
        $a = $CmdArgs[$i]
        switch ($a) {
            '--clear' { $clear = $true }
            '--tail' {
                if ($i + 1 -ge $CmdArgs.Count) { throw '--tail 需要提供行数' }
                $i++
                $parsed = 0
                if (-not [int]::TryParse($CmdArgs[$i], [ref]$parsed) -or $parsed -le 0) {
                    throw "--tail 行数无效: $($CmdArgs[$i])"
                }
                $tail = $parsed
            }
            default { throw "log 未知参数: $a" }
        }
    }

    if ($clear) {
        foreach ($f in @($script:LogPath, ($script:LogPath + '.1'))) {
            if (Test-Path $f) { Remove-Item -Path $f -Force }
        }
        Write-Host '已清空启动器日志。' -ForegroundColor Green
        return 0
    }

    if (-not (Test-Path $script:LogPath)) {
        Write-Host ("日志文件尚不存在: {0}" -f $script:LogPath) -ForegroundColor Yellow
        return 0
    }

    Write-Host ("日志文件: {0}（最近 {1} 行）" -f $script:LogPath, $tail) -ForegroundColor Cyan
    $lines = Read-LinesUtf8Safe -Path $script:LogPath
    $start = [Math]::Max(0, $lines.Count - $tail)
    for ($i = $start; $i -lt $lines.Count; $i++) {
        Write-Host $lines[$i]
    }
    return 0
}

function Invoke-Launch {
    param([string[]]$CmdArgs)

    Ensure-DataInitialized
    if (-not (Test-Path $script:LauncherPath -PathType Leaf)) {
        throw "启动器不存在: $script:LauncherPath"
    }

    $ws = New-Object -ComObject WScript.Shell
    $shortcuts = Get-AntigravityShortcuts -WScriptShell $ws
    $appExe = Resolve-AntigravityExe -ExplicitPath $null -Shortcuts $shortcuts
    if (-not $appExe) {
        throw '找不到 Antigravity.exe，请先安装 Antigravity 或运行 "antigravity-proxy repair --app <path>"。'
    }

    $forwardArgs = @()
    if ($CmdArgs.Count -gt 0 -and $CmdArgs[0] -eq '--') {
        if ($CmdArgs.Count -gt 1) { $forwardArgs = $CmdArgs[1..($CmdArgs.Count - 1)] }
    }
    else {
        $forwardArgs = $CmdArgs
    }

    $argTokens = New-Object System.Collections.Generic.List[string]
    $argTokens.Add((Quote-WinArg $appExe))
    foreach ($fa in $forwardArgs) {
        $argTokens.Add((Quote-WinArg $fa))
    }

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $script:LauncherPath
    $psi.Arguments = ($argTokens -join ' ')
    $psi.UseShellExecute = $false
    $psi.EnvironmentVariables['ANTIGRAVITY_PROXY_SILENT'] = '1'

    $proc = [System.Diagnostics.Process]::Start($psi)
    if ($null -eq $proc) {
        Write-Host ("启动器未能启动: {0}" -f $script:LauncherPath) -ForegroundColor Red
        return 1
    }
    $proc.WaitForExit()
    $code = $proc.ExitCode
    if ($code -ne 0) {
        Write-Host ("启动失败（退出码 {0}），请查看日志: {1}" -f $code, $script:LogPath) -ForegroundColor Red
        return $code
    }
    Write-Host ("已通过代理启动 Antigravity: {0}" -f $appExe) -ForegroundColor Green
    return 0
}

# ==============================================================================
# Entrypoint
# ==============================================================================

try {
    if (-not $CliArgs -or $CliArgs.Count -eq 0) {
        Show-Help
        exit 0
    }

    $command = $CliArgs[0].ToLowerInvariant()
    $restArgs = if ($CliArgs.Count -gt 1) { @($CliArgs[1..($CliArgs.Count - 1)]) } else { @() }

    $code = 0
    switch ($command) {
        'status' { $code = Invoke-Status }
        'repair' { $code = Invoke-Repair -CmdArgs $restArgs }
        'restore' { $code = Invoke-Restore -CmdArgs $restArgs }
        'proxy' { $code = Invoke-Proxy -CmdArgs $restArgs }
        'edit' { $code = Invoke-Edit }
        'log' { $code = Invoke-Log -CmdArgs $restArgs }
        'launch' { $code = Invoke-Launch -CmdArgs $restArgs }
        { $_ -in 'version', '-v', '--version' } {
            Write-Host ("antigravity-proxy v{0}" -f (Get-ToolVersion))
            $code = 0
        }
        { $_ -in 'help', '-h', '--help' } {
            Show-Help
            $code = 0
        }
        default {
            Write-Host ("未知命令: {0}" -f $CliArgs[0]) -ForegroundColor Red
            Write-Host '运行 "antigravity-proxy help" 查看可用命令。' -ForegroundColor Yellow
            $code = 1
        }
    }
    exit $code
}
catch {
    Write-Host ("错误: {0}" -f $_.Exception.Message) -ForegroundColor Red
    exit 1
}
