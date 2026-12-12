# ModCore - framework installer
# Maintains exactly one autoload line (ModCore=) in override.cfg and copies the
# whole _shellmods payload into the game folder. Everything else in the file is
# left untouched (other mods, BOM, CRLF/LF, ordering).
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File install.ps1 -GameDir "D:\...\Buckshot Roulette_windows"
#   install.ps1 -KeepLegacy        keep old ShellHUD / ShellHUD_Trainer folders

[CmdletBinding()]
param(
    [string]$GameDir,
    [switch]$KeepLegacy,
    [switch]$Quiet
)

$ErrorActionPreference = 'Stop'
$root    = $PSScriptRoot
$payload = Join-Path $root '_shellmods'

function Fail([string]$msg) {
    Write-Host "[ERROR] $msg" -ForegroundColor Red
    exit 1
}

function Step([string]$msg) {
    Write-Host "  - $msg"
}

if (-not (Test-Path -LiteralPath $payload)) {
    Fail "_shellmods folder is missing next to install.ps1 - keep the package intact."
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
Write-Host "Game folder: $GameDir"

# ---- 1. copy payload ----
$target = Join-Path $GameDir '_shellmods'
if (Test-Path -LiteralPath $target) {
    $oldCfg = Join-Path $target 'mods.json'
    $keepCfg = $null
    if (Test-Path -LiteralPath $oldCfg) { $keepCfg = Get-Content -LiteralPath $oldCfg -Raw }
    Copy-Item -Path (Join-Path $payload '*') -Destination $target -Recurse -Force
    if ($keepCfg -ne $null) {
        $null = Set-Content -LiteralPath (Join-Path $target 'mods.json') -Value $keepCfg -NoNewline -Encoding utf8
        Step 'kept your existing mods.json (enable flags untouched)'
    }
} else {
    Copy-Item -Path (Join-Path $payload '*') -Destination $target -Recurse -Force
}
Step "payload copied to $target"

# ---- 2. edit override.cfg ----
$cfgPath = Join-Path $GameDir 'override.cfg'
$hasBom  = $false
$useCrlf = $true
$text    = ''

if (Test-Path -LiteralPath $cfgPath) {
    $bytes = [System.IO.File]::ReadAllBytes($cfgPath)
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $hasBom = $true }
    $text = [System.Text.Encoding]::UTF8.GetString($bytes)
    if ($hasBom) { $text = $text.Substring(1) }
    $useCrlf = $text.Contains("`r`n")
    Copy-Item -LiteralPath $cfgPath -Destination ($cfgPath + '.bak') -Force
    Write-Host '  - existing override.cfg backed up to override.cfg.bak'
}

$nl = if ($useCrlf) { "`r`n" } else { "`n" }
$lines = New-Object 'System.Collections.Generic.List[string]'
if ($text.Length -gt 0) {
    $parts = $text -split "`r?`n"
    for ($i = 0; $i -lt $parts.Count; $i++) { $lines.Add($parts[$i]) }
    if ($parts.Count -gt 0 -and $parts[$parts.Count - 1] -eq '' -and $text.EndsWith("`n")) {
        $lines.RemoveAt($lines.Count - 1)
    }
}

$entry = 'ModCore="*' + ((Join-Path $target 'core.gd') -replace '\\', '/') + '"'

$secStart = -1
for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match '^\s*\[(.+?)\]\s*$' -and $Matches[1].Trim() -eq 'autoload') { $secStart = $i; break }
}

if ($secStart -lt 0) {
    if ($lines.Count -gt 0 -and $lines[$lines.Count - 1].Trim() -ne '') { $lines.Add('') }
    $lines.Add('[autoload]')
    $lines.Add('')
    $lines.Add($entry)
    Step 'no [autoload] section found - created one'
} else {
    $secEnd = $lines.Count
    for ($i = $secStart + 1; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\s*\[(.+?)\]\s*$') { $secEnd = $i; break }
    }

    # drop our own line plus the two legacy entries this framework replaces
    $dropped = @()
    for ($i = $secEnd - 1; $i -gt $secStart; $i--) {
        if ($lines[$i] -match '^\s*(ModCore|ShellHUD|Trainer)\s*=') {
            $dropped += ($lines[$i] -split '=')[0].Trim()
            $lines.RemoveAt($i)
            $secEnd--
        }
    }

    $ins = $secStart + 1
    for ($i = $secStart + 1; $i -lt $secEnd; $i++) {
        if ($lines[$i].Trim() -ne '') { $ins = $i + 1 }
    }
    $lines.Insert($ins, $entry)
    if ($dropped.Count -gt 0) { Step ("replaced autoload entries: " + ($dropped -join ', ')) }
}

$out = [string]::Join($nl, $lines) + $nl
[System.IO.File]::WriteAllText($cfgPath, $out, (New-Object System.Text.UTF8Encoding($hasBom)))
Step 'override.cfg updated'

# ---- 3. remove legacy deployments ----
if (-not $KeepLegacy) {
    foreach ($name in @('ShellHUD', 'ShellHUD_Trainer')) {
        $p = Join-Path $GameDir $name
        if (Test-Path -LiteralPath $p) {
            Get-ChildItem -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.Attributes = 'Normal' }
            Remove-Item -LiteralPath $p -Recurse -Force
            Step "removed legacy folder $name"
        }
    }
}

Write-Host ''
Write-Host 'override.cfg now:'
Write-Host '------------------------------------------'
Get-Content -LiteralPath $cfgPath | ForEach-Object { Write-Host $_ }
Write-Host '------------------------------------------'
Write-Host ''
Write-Host 'Installed. No mods are bundled: put mod folders into _shellmods\mods\ (or import a .zip in the manager).'
Write-Host 'Mod manager (outside the game): _shellmods\manager\manager.cmd'
