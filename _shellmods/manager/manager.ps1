# Buckshot Roulette Mod Manager - ModCore 游戏外管理窗口
# SPDX-License-Identifier: GPL-3.0-only
#
# 职责（v1）：只看启动前的状态
#   1. 列出 _shellmods\mods 下的 mod，勾选启用 / 停用（写 mods.json）
#   2. 安装 / 修复 / 卸载 ModCore（只维护 override.cfg 里的 ModCore 一行）
#   3. 导入 / 删除 mod 文件夹
#   4. 读取上次会话快照（last_session.json），显示 API 能力与加载失败原因
# 不做：游戏运行中的实时联动（那需要进程间通信，不在本版范围）

[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$here        = $PSScriptRoot
$modRoot     = Split-Path $here -Parent
$gameDir     = Split-Path $modRoot -Parent
$modsDir     = Join-Path $modRoot 'mods'
$modsCfgPath = Join-Path $modRoot 'mods.json'
$sessionPath = Join-Path $modRoot 'last_session.json'
$cfgPath     = Join-Path $gameDir 'override.cfg'
$logPath     = Join-Path $modRoot 'modcore.log'
$exePath     = Join-Path $gameDir 'Buckshot Roulette.exe'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# ============================================================
# 配置读写
# ============================================================
function Read-ModsCfg {
    $cfg = [ordered]@{ api_version = 1; mods = [ordered]@{} }
    if (Test-Path -LiteralPath $modsCfgPath) {
        try {
            $raw = Get-Content -LiteralPath $modsCfgPath -Raw -Encoding UTF8
            $obj = $raw | ConvertFrom-Json
            if ($obj.PSObject.Properties['api_version']) { $cfg.api_version = [int]$obj.api_version }
            if ($obj.PSObject.Properties['mods'] -and $obj.mods) {
                foreach ($p in $obj.mods.PSObject.Properties) { $cfg.mods[$p.Name] = [bool]$p.Value }
            }
        } catch { }
    }
    return $cfg
}

function Save-ModsCfg($cfg) {
    $json = $cfg | ConvertTo-Json -Depth 6
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($modsCfgPath, $json, $utf8)
}

function Get-ModList {
    $list = @()
    if (-not (Test-Path -LiteralPath $modsDir)) { return $list }
    foreach ($d in Get-ChildItem -LiteralPath $modsDir -Directory) {
        $metaPath = Join-Path $d.FullName 'mod.json'
        $entry = @{
            id           = $d.Name
            name         = $d.Name
            version      = '?'
            api_version  = 0
            requires     = ''
            entry_ok     = $false
            folder       = $d.FullName
        }
        if (Test-Path -LiteralPath $metaPath) {
            try {
                $m = (Get-Content -LiteralPath $metaPath -Raw -Encoding UTF8) | ConvertFrom-Json
                if ($m.id)          { $entry.id = [string]$m.id }
                if ($m.name)        { $entry.name = [string]$m.name }
                if ($m.version)     { $entry.version = [string]$m.version }
                if ($m.api_version) { $entry.api_version = [int]$m.api_version }
                if ($m.requires)    { $entry.requires = (@($m.requires) -join ', ') }
                $ent = [string]$m.entry
                if ($ent -and (Test-Path -LiteralPath (Join-Path $d.FullName $ent))) { $entry.entry_ok = $true }
            } catch {
                $entry.name = $d.Name + ' (mod.json 解析失败)'
            }
        } else {
            $entry.name = $d.Name + ' (缺 mod.json)'
        }
        $list += [pscustomobject]$entry
    }
    return $list
}

# ============================================================
# override.cfg
# ============================================================
function Get-CfgState {
    if (-not (Test-Path -LiteralPath $cfgPath)) { return @{ exists = $false; has_core = $false } }
    $raw = Get-Content -LiteralPath $cfgPath -Raw -Encoding UTF8
    return @{ exists = $true; has_core = ($raw -match '(?m)^\s*ModCore\s*=') }
}

function Install-Core {
    $coreGd = (Join-Path $modRoot 'core.gd') -replace '\\', '/'
    $entry = 'ModCore="*' + $coreGd + '"'

    $hasBom = $false
    $useCrlf = $true
    $text = ''
    if (Test-Path -LiteralPath $cfgPath) {
        $bytes = [System.IO.File]::ReadAllBytes($cfgPath)
        if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $hasBom = $true }
        $text = [System.Text.Encoding]::UTF8.GetString($bytes)
        if ($hasBom) { $text = $text.Substring(1) }
        $useCrlf = $text.Contains("`r`n")
        Copy-Item -LiteralPath $cfgPath -Destination ($cfgPath + '.bak') -Force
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

    $secStart = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\s*\[(.+?)\]\s*$' -and $Matches[1].Trim() -eq 'autoload') { $secStart = $i; break }
    }

    if ($secStart -lt 0) {
        if ($lines.Count -gt 0 -and $lines[$lines.Count - 1].Trim() -ne '') { $lines.Add('') }
        $lines.Add('[autoload]')
        $lines.Add('')
        $lines.Add($entry)
    } else {
        $secEnd = $lines.Count
        for ($i = $secStart + 1; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match '^\s*\[(.+?)\]\s*$') { $secEnd = $i; break }
        }
        for ($i = $secEnd - 1; $i -gt $secStart; $i--) {
            if ($lines[$i] -match '^\s*ModCore\s*=') { $lines.RemoveAt($i); $secEnd-- }
        }
        $ins = $secStart + 1
        for ($i = $secStart + 1; $i -lt $secEnd; $i++) {
            if ($lines[$i].Trim() -ne '') { $ins = $i + 1 }
        }
        $lines.Insert($ins, $entry)
    }

    $out = [string]::Join($nl, $lines) + $nl
    [System.IO.File]::WriteAllText($cfgPath, $out, (New-Object System.Text.UTF8Encoding($hasBom)))
}

function Uninstall-Core {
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
        Copy-Item -LiteralPath $cfgPath -Destination ($cfgPath + '.bak') -Force
        if ($lines.Count -eq 0) {
            Remove-Item -LiteralPath $cfgPath -Force
        } else {
            [System.IO.File]::WriteAllText($cfgPath, ([string]::Join($nl, $lines) + $nl), (New-Object System.Text.UTF8Encoding($hasBom)))
        }
    }
}

# ============================================================
# 界面
# ============================================================
[System.Windows.Forms.Application]::EnableVisualStyles()

$form = New-Object System.Windows.Forms.Form
$form.Text = '恶魔轮盘 Mod 管理器'
$form.ClientSize = New-Object System.Drawing.Size(800, 600)
$form.StartPosition = 'CenterScreen'
try { $form.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9) } catch { }

$lblGame = New-Object System.Windows.Forms.Label
$lblGame.Location = New-Object System.Drawing.Point(12, 10)
$lblGame.Size = New-Object System.Drawing.Size(776, 20)
$lblGame.Text = "游戏目录：$gameDir"

$lblState = New-Object System.Windows.Forms.Label
$lblState.Location = New-Object System.Drawing.Point(12, 32)
$lblState.Size = New-Object System.Drawing.Size(776, 20)
$lblState.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9, [System.Drawing.FontStyle]::Bold)

$lv = New-Object System.Windows.Forms.ListView
$lv.Location = New-Object System.Drawing.Point(12, 58)
$lv.Size = New-Object System.Drawing.Size(776, 250)
$lv.View = 'Details'
$lv.CheckBoxes = $true
$lv.FullRowSelect = $true
$lv.GridLines = $true
$lv.HideSelection = $false
[void]$lv.Columns.Add('启用 / ID', 130)
[void]$lv.Columns.Add('名称', 230)
[void]$lv.Columns.Add('版本', 80)
[void]$lv.Columns.Add('API', 60)
[void]$lv.Columns.Add('依赖的能力', 240)

$btnRefresh = New-Object System.Windows.Forms.Button
$btnRefresh.Text = '刷新'
$btnRefresh.Location = New-Object System.Drawing.Point(12, 316)
$btnRefresh.Size = New-Object System.Drawing.Size(90, 28)

$btnImport = New-Object System.Windows.Forms.Button
$btnImport.Text = '导入 Mod'
$btnImport.Location = New-Object System.Drawing.Point(108, 316)
$btnImport.Size = New-Object System.Drawing.Size(90, 28)

$btnDelete = New-Object System.Windows.Forms.Button
$btnDelete.Text = '删除选中'
$btnDelete.Location = New-Object System.Drawing.Point(204, 316)
$btnDelete.Size = New-Object System.Drawing.Size(90, 28)

$btnModsDir = New-Object System.Windows.Forms.Button
$btnModsDir.Text = '打开 mods 目录'
$btnModsDir.Location = New-Object System.Drawing.Point(300, 316)
$btnModsDir.Size = New-Object System.Drawing.Size(120, 28)

$btnLog = New-Object System.Windows.Forms.Button
$btnLog.Text = '查看日志'
$btnLog.Location = New-Object System.Drawing.Point(426, 316)
$btnLog.Size = New-Object System.Drawing.Size(90, 28)

$btnInstall = New-Object System.Windows.Forms.Button
$btnInstall.Text = '安装 / 修复框架'
$btnInstall.Location = New-Object System.Drawing.Point(560, 316)
$btnInstall.Size = New-Object System.Drawing.Size(120, 28)

$btnUninstall = New-Object System.Windows.Forms.Button
$btnUninstall.Text = '卸载框架'
$btnUninstall.Location = New-Object System.Drawing.Point(686, 316)
$btnUninstall.Size = New-Object System.Drawing.Size(102, 28)

$txtInfo = New-Object System.Windows.Forms.TextBox
$txtInfo.Location = New-Object System.Drawing.Point(12, 354)
$txtInfo.Size = New-Object System.Drawing.Size(776, 234)
$txtInfo.Multiline = $true
$txtInfo.ReadOnly = $true
$txtInfo.ScrollBars = 'Vertical'
$txtInfo.BackColor = [System.Drawing.Color]::White

$form.Controls.AddRange(@($lblGame, $lblState, $lv, $btnRefresh, $btnImport, $btnDelete, $btnModsDir, $btnLog, $btnInstall, $btnUninstall, $txtInfo))

# ============================================================
# 刷新
# ============================================================
$script:suppress = $false

function Refresh-All {
    $script:suppress = $true
    $lv.Items.Clear()

    $cfg = Read-ModsCfg
    $mods = Get-ModList

    foreach ($m in $mods) {
        $on = $true
        if ($cfg.mods.Contains($m.id)) { $on = [bool]$cfg.mods[$m.id] }
        $dep = if ($m.entry_ok) { $m.requires } else { '入口脚本缺失' }
        if ($m.requires -eq '') { $dep = if ($m.entry_ok) { '-' } else { '入口脚本缺失' } }
        $item = New-Object System.Windows.Forms.ListViewItem($m.id)
        $item.Checked = $on
        [void]$item.SubItems.Add($m.name)
        [void]$item.SubItems.Add($m.version)
        [void]$item.SubItems.Add([string]$m.api_version)
        [void]$item.SubItems.Add($dep)
        $item.Tag = $m
        [void]$lv.Items.Add($item)
    }
    $script:suppress = $false

    $st = Get-CfgState
    if ($st.has_core) {
        $lblState.Text = '框架：已在 override.cfg 中启用'
        $lblState.ForeColor = [System.Drawing.Color]::DarkGreen
    } elseif ($st.exists) {
        $lblState.Text = '框架：override.cfg 存在，但没有 ModCore 行（点右边“安装 / 修复框架”）'
        $lblState.ForeColor = [System.Drawing.Color]::DarkOrange
    } else {
        $lblState.Text = '框架：未安装（没有 override.cfg，点右边“安装 / 修复框架”）'
        $lblState.ForeColor = [System.Drawing.Color]::Firebrick
    }

    $lines = @()
    $lines += '== 上次游戏运行（last_session.json）=='
    if (Test-Path -LiteralPath $sessionPath) {
        try {
            $s = Get-Content -LiteralPath $sessionPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $lines += "框架 v$($s.core_version) / API v$($s.api_version) / 引擎 $($s.engine) / 记录时间 $($s.time)"
            $ft = @()
            foreach ($p in $s.features.PSObject.Properties) { $ft += "$($p.Name)=$($p.Value)" }
            $lines += "能力：$($ft -join '  ')"
            $lines += "热键冲突：$($s.hotkey_conflicts)"
            $lines += ''
            $lines += '== 上次加载的 mod =='
            foreach ($m in $s.mods) {
                if ($m.ok) { $lines += "  [OK]   $($m.id) v$($m.version)" }
                else { $lines += "  [FAIL] $($m.id) - $($m.reason)" }
            }
        } catch {
            $lines += '（快照解析失败，进一次游戏后会自动重写）'
        }
    } else {
        $lines += '（还没有运行过游戏，这一项为空）'
    }
    $lines += ''
    $lines += '提示：勾选/取消勾选会立刻写入 mods.json，下次启动游戏生效。'
    $txtInfo.Text = ($lines -join "`r`n")
}

# ============================================================
# 事件
# ============================================================
$lv.add_ItemChecked({
    param($s, $e)
    if ($script:suppress) { return }
    $m = $e.Item.Tag
    if (-not $m) { return }
    $cfg = Read-ModsCfg
    $cfg.mods[$m.id] = [bool]$e.Item.Checked
    Save-ModsCfg $cfg
})

$btnRefresh.add_Click({ Refresh-All })

$btnImport.add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = '选择要导入的 mod 文件夹（里面必须有 mod.json 和入口脚本）'
    if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
    $src = $dlg.SelectedPath
    if (-not (Test-Path -LiteralPath (Join-Path $src 'mod.json'))) {
        [void][System.Windows.Forms.MessageBox]::Show('这个文件夹里没有 mod.json，不能导入。', '导入失败')
        return
    }
    $name = Split-Path $src -Leaf
    $dst = Join-Path $modsDir $name
    if (Test-Path -LiteralPath $dst) {
        $r = [System.Windows.Forms.MessageBox]::Show("$name 已存在，覆盖吗？", '确认', 'YesNo')
        if ($r -ne [System.Windows.Forms.DialogResult]::Yes) { return }
        Remove-Item -LiteralPath $dst -Recurse -Force
    }
    Copy-Item -LiteralPath $src -Destination $dst -Recurse -Force
    Refresh-All
})

$btnDelete.add_Click({
    if ($lv.SelectedItems.Count -eq 0) { return }
    $m = $lv.SelectedItems[0].Tag
    $r = [System.Windows.Forms.MessageBox]::Show("删除 mod「$($m.name)」？文件夹会被整个删掉。", '确认', 'YesNo')
    if ($r -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    Remove-Item -LiteralPath $m.folder -Recurse -Force
    Refresh-All
})

$btnModsDir.add_Click({
    if (Test-Path -LiteralPath $modsDir) { Start-Process explorer.exe $modsDir }
})

$btnLog.add_Click({
    if (Test-Path -LiteralPath $logPath) { Start-Process notepad.exe $logPath }
    else { [void][System.Windows.Forms.MessageBox]::Show('还没有日志，先进一次游戏。', '提示') }
})

$btnInstall.add_Click({
    if (-not (Test-Path -LiteralPath $exePath)) {
        [void][System.Windows.Forms.MessageBox]::Show("当前目录下找不到 Buckshot Roulette.exe，请确认管理器是从游戏目录里的 _shellmods\manager 启动的。", '路径不对')
        return
    }
    Install-Core
    Refresh-All
    [void][System.Windows.Forms.MessageBox]::Show('已完成：override.cfg 里现在只有 ModCore 一行。', '安装 / 修复')
})

$btnUninstall.add_Click({
    $r = [System.Windows.Forms.MessageBox]::Show("卸载会把 _shellmods 整个删掉（包括所有 mod 和本管理器），继续吗？", '确认卸载', 'YesNo')
    if ($r -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    Uninstall-Core
    $form.Close()
    Remove-Item -LiteralPath $modRoot -Recurse -Force -ErrorAction SilentlyContinue
})

Refresh-All
[void]$form.ShowDialog()
