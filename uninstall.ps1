# ModCore - framework uninstaller
# Removes the ModCore autoload line and deletes the _shellmods payload.
# Other autoload entries and the rest of override.cfg are left untouched.

[CmdletBinding()]
param(
    [string]$GameDir,
    [switch]$KeepMods,
    [switch]$Quiet
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot

function Fail([string]$msg) {
    Write-Host "[ERROR] $msg" -ForegroundColor Red
    exit 1
}

if (-not $GameDir) {
    $probe = @(
        (Split-Path $root -Parent),
        (Split-Path (Split-Path $root -Parent) -Parent),
        (Split-Path (Split-Path (Split-Path $root -Parent) -Parent) -Parent)
    )
    foreach ($p in $probe) {
        if ($p -and (Test-Path -LiteralPath (Join-Path $p 'Buckshot Roulette.exe'))) { $GameDir = $p; break }
    }
}
if (-not $GameDir) {
    if ($Quiet) { Fail "Game folder not found, pass -GameDir." }
    $GameDir = Read-Host 'Path of the folder containing "Buckshot Roulette.exe"'
}
$GameDir = $GameDir.Trim('"').TrimEnd('\')
if (-not (Test-Path -LiteralPath (Join-Path $GameDir 'Buckshot Roulette.exe'))) {
    Fail "Buckshot Roulette.exe not found in $GameDir"
}

$cfgPath = Join-Path $GameDir 'override.cfg'
if (Test-Path -LiteralPath $cfgPath) {
    $bytes = [System.IO.File]::ReadAllBytes($cfgPath)
    $hasBom = $false
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $hasBom = $true }
    $text = [System.Text.Encoding]::UTF8.GetString($bytes)
    if ($hasBom) { $text = $text.Substring(1) }
    $useCrlf = $text.Contains("`r`n")
    $nl = if ($useCrlf) { "`r`n" } else { "`n" }

    $lines = New-Object 'System.Collections.Generic.List[string]'
    $parts = $text -split "`r?`n"
    for ($i = 0; $i -lt $parts.Count; $i++) { $lines.Add($parts[$i]) }
    if ($parts.Count -gt 0 -and $parts[$parts.Count - 1] -eq '' -and $text.EndsWith("`n")) {
        $lines.RemoveAt($lines.Count - 1)
    }

    for ($i = $lines.Count - 1; $i -ge 0; $i--) {
        if ($lines[$i] -match '^\s*ModCore\s*=') { $lines.RemoveAt($i) }
    }

    # drop the [autoload] header if we left it empty
    $secStart = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\s*\[(.+?)\]\s*$' -and $Matches[1].Trim() -eq 'autoload') { $secStart = $i; break }
    }
    if ($secStart -ge 0) {
        $secEnd = $lines.Count
        for ($i = $secStart + 1; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match '^\s*\[(.+?)\]\s*$') { $secEnd = $i; break }
        }
        $hasKey = $false
        for ($i = $secStart + 1; $i -lt $secEnd; $i++) {
            if ($lines[$i].Trim() -ne '' -and $lines[$i].Trim() -notmatch '^[;#]') { $hasKey = $true }
        }
        if (-not $hasKey) {
            $lines.RemoveRange($secStart, $secEnd - $secStart)
            Write-Host '  - empty [autoload] section removed'
        }
    }

    if ($lines.Count -eq 0) {
        Remove-Item -LiteralPath $cfgPath -Force
        Write-Host '  - override.cfg had nothing left, file removed'
    } else {
        Copy-Item -LiteralPath $cfgPath -Destination ($cfgPath + '.bak') -Force
        [System.IO.File]::WriteAllText($cfgPath, ([string]::Join($nl, $lines) + $nl), (New-Object System.Text.UTF8Encoding($hasBom)))
        Write-Host '  - ModCore line removed from override.cfg'
    }
}

$target = Join-Path $GameDir '_shellmods'
if (Test-Path -LiteralPath $target) {
    if ($KeepMods) {
        foreach ($f in @('core.gd', 'api.gd', 'last_session.json')) {
            $p = Join-Path $target $f
            if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }
        }
        Get-ChildItem -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.Attributes = 'Normal' }
        Write-Host '  - core files removed, mods folder kept'
    } else {
        Get-ChildItem -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.Attributes = 'Normal' }
        Remove-Item -LiteralPath $target -Recurse -Force
        Write-Host '  - _shellmods removed'
    }
}

Write-Host ''
Write-Host 'Uninstalled.'
