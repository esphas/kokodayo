<#
.SYNOPSIS
    Build and stage antigravity-proxy release files.
.DESCRIPTION
    Compiles LaunchAntigravity.cs with Windows built-in .NET Framework 4.x csc.exe
    and stages all read-only runtime files into -OutDir (ready for zip packaging).
#>
[CmdletBinding()]
param(
    [string]$Version = '0.0.0-dev',
    [string]$OutDir
)

$ErrorActionPreference = 'Stop'

$toolRoot = $PSScriptRoot
$repoRoot = Split-Path -Path (Split-Path -Path $toolRoot -Parent) -Parent
if ([string]::IsNullOrWhiteSpace($OutDir)) {
    $OutDir = Join-Path $repoRoot 'dist\antigravity-proxy'
}
$OutDir = [System.IO.Path]::GetFullPath($OutDir)

# Locate .NET Framework 4.x C# compiler
$cscCandidates = @(
    'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe',
    'C:\Windows\Microsoft.NET\Framework\v4.0.30319\csc.exe'
)
$csc = $cscCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $csc) {
    throw 'Cannot find .NET Framework 4.x csc.exe.'
}

# Derive numeric AssemblyVersion (Major.Minor.Patch.0) from SemVer
$assemblyVersion = '0.0.0.0'
if ($Version -match '^(\d+)\.(\d+)\.(\d+)') {
    $assemblyVersion = '{0}.{1}.{2}.0' -f $Matches[1], $Matches[2], $Matches[3]
}

if (Test-Path $OutDir) {
    Remove-Item -Path $OutDir -Recurse -Force
}
New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $OutDir 'defaults') -Force | Out-Null

$srcCs = Join-Path $toolRoot 'src\LaunchAntigravity.cs'
$outExe = Join-Path $OutDir 'LaunchAntigravity.exe'
$tempAsmInfo = Join-Path ([System.IO.Path]::GetTempPath()) ("LaunchAntigravity.AssemblyInfo.{0}.cs" -f [guid]::NewGuid().ToString('N'))

$safeInfoVer = $Version.Replace('\', '\\').Replace('"', '\"')
$asmInfoContent = @"
using System.Reflection;

[assembly: AssemblyTitle("LaunchAntigravity")]
[assembly: AssemblyDescription("Lightweight proxy launcher for Google Antigravity")]
[assembly: AssemblyProduct("antigravity-proxy")]
[assembly: AssemblyVersion("$assemblyVersion")]
[assembly: AssemblyFileVersion("$assemblyVersion")]
[assembly: AssemblyInformationalVersion("$safeInfoVer")]
"@

try {
    [System.IO.File]::WriteAllText($tempAsmInfo, $asmInfoContent, [System.Text.UTF8Encoding]::new($false))

    & $csc /nologo /target:winexe /platform:anycpu /optimize+ /utf8output /codepage:65001 "/out:$outExe" $srcCs $tempAsmInfo
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $outExe)) {
        throw "csc.exe failed with exit code $LASTEXITCODE"
    }
}
finally {
    if (Test-Path $tempAsmInfo) {
        Remove-Item -Path $tempAsmInfo -Force -ErrorAction SilentlyContinue
    }
}

Copy-Item -Path (Join-Path $toolRoot 'src\antigravity-proxy.ps1') -Destination (Join-Path $OutDir 'antigravity-proxy.ps1') -Force
Copy-Item -Path (Join-Path $toolRoot 'src\antigravity-proxy.cmd') -Destination (Join-Path $OutDir 'antigravity-proxy.cmd') -Force
Copy-Item -Path (Join-Path $toolRoot 'defaults\proxy.ini') -Destination (Join-Path $OutDir 'defaults\proxy.ini') -Force

[System.IO.File]::WriteAllText((Join-Path $OutDir 'VERSION'), "$Version`n", [System.Text.UTF8Encoding]::new($false))

$exeInfo = Get-Item $outExe
Write-Host ("Built antigravity-proxy v{0} -> {1}" -f $Version, $OutDir) -ForegroundColor Green
Write-Host ("  LaunchAntigravity.exe ({0} bytes)" -f $exeInfo.Length)
