# ShellMods Manager - 本地网页管理器服务端
# SPDX-License-Identifier: GPL-3.0-only
#
# 职责：
#   1. 在 127.0.0.1 上起一个只听回环的 HTTP 服务（默认 8787，冲突自动顺延到 8800）
#   2. 提供 mod 列表 / 启停 / 导入（声明制校验）/ 删除 / 装卸框架 / 会话快照 / 日志 / 启动游戏
#   3. 托盘常驻，右键退出；重复启动只开浏览器
# 安全：只绑 127.0.0.1；每次启动生成随机 token，写操作必须带 token 头

[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$here        = $PSScriptRoot
$modRoot     = Split-Path $here -Parent
$gameDir     = Split-Path $modRoot -Parent

# 从仓库副本启动时，上一层不是游戏目录；允许用 manager\game.txt 指定
if (-not (Test-Path -LiteralPath (Join-Path $gameDir 'Buckshot Roulette.exe'))) {
    $gameOverride = Join-Path $here 'game.txt'
    if (Test-Path -LiteralPath $gameOverride) {
        $cand = (Get-Content -LiteralPath $gameOverride -Raw -Encoding UTF8).Trim()
        if ($cand -and (Test-Path -LiteralPath (Join-Path $cand 'Buckshot Roulette.exe'))) { $gameDir = $cand }
    }
}

$sessionFile = Join-Path $here 'session.json'
$portFile    = Join-Path $here 'port.txt'
$errLog      = Join-Path $here 'server.log'
$url         = ''
$notify      = $null
$appContext  = $null

function Write-ErrLog($msg) {
    try {
        $line = '[' + (Get-Date).ToString('s') + '] ' + $msg
        Add-Content -LiteralPath $errLog -Value $line -Encoding UTF8
    } catch { }
}

# ============================================================
# 重复启动：活着的实例只开浏览器；僵死实例直接接管
# ============================================================
if (Test-Path -LiteralPath $sessionFile) {
    try {
        $old = Get-Content -LiteralPath $sessionFile -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($old.pid -and $old.port -and $old.token) {
            $proc = Get-Process -Id ([int]$old.pid) -ErrorAction SilentlyContinue
            if ($proc) {
                $alive = $false
                try {
                    $probe = Invoke-WebRequest -Uri ("http://127.0.0.1:{0}/api/ping" -f [int]$old.port) `
                        -Headers @{ 'X-ModCore-Token' = [string]$old.token } -UseBasicParsing -TimeoutSec 2
                    if ($probe.StatusCode -eq 200) { $alive = $true }
                } catch { }
                if ($alive) {
                    Start-Process ("http://127.0.0.1:{0}/?t={1}" -f [int]$old.port, [string]$old.token)
                    exit 0
                }
                # 监听器已经死了但托盘还挂着：强杀旧进程，重新起一个
                Write-ErrLog ("旧实例 pid=" + [int]$old.pid + " 在端口 " + [int]$old.port + " 已无响应，强制接管")
                try { Stop-Process -Id ([int]$old.pid) -Force } catch { }
                Start-Sleep -Milliseconds 700
            }
        }
    } catch { }
    Remove-Item -LiteralPath $sessionFile -Force -ErrorAction SilentlyContinue
}

# ============================================================
# 端口探测 + token
# ============================================================
$token = ([guid]::NewGuid().ToString('N'))
$listener = $null
$port = 0
for ($p = 8787; $p -le 8800; $p++) {
    try {
        $l = New-Object System.Net.HttpListener
        $l.Prefixes.Add("http://127.0.0.1:$p/")
        $l.Start()
        $listener = $l
        $port = $p
        break
    } catch {
        if ($l) { try { $l.Close() } catch { } }
    }
}
if (-not $listener) {
    Write-ErrLog '8787-8800 全部被占用，管理器无法启动。'
    exit 1
}

$ctx = @{
    ModRoot    = $modRoot
    GameDir    = $gameDir
    ManagerDir = $here
    Token      = $token
    Port       = $port
    Listener   = $listener
    Stop       = $false
    Requests   = 0
    StartedAt  = (Get-Date).ToString('s')
    LastRecover = ''
}

$sessionObj = [ordered]@{
    pid        = $PID
    port       = $port
    token      = $token
    started_at = (Get-Date).ToString('s')
}
[System.IO.File]::WriteAllText($sessionFile, ($sessionObj | ConvertTo-Json -Compress), (New-Object System.Text.UTF8Encoding($false)))
[System.IO.File]::WriteAllText($portFile, [string]$port, (New-Object System.Text.UTF8Encoding($false)))

# ============================================================
# 服务端主体（跑在后台 runspace 里）
# ============================================================
$serverScript = @'
$ErrorActionPreference = 'Continue'

function Send-RawJson($res, $json, $status) {
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    $res.StatusCode = $status
    $res.ContentType = 'application/json; charset=utf-8'
    $res.Headers['Cache-Control'] = 'no-store'
    $res.KeepAlive = $false
    $res.ContentLength64 = $bytes.Length
    $res.OutputStream.Write($bytes, 0, $bytes.Length)
    $res.Close()
}

# 日志接口专用：手工拼 JSON，避开 ConvertTo-Json 在服务 runspace 里偶发卡死
function Esc-Json([string]$s) {
    if ($null -eq $s) { return '""' }
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $s.ToCharArray()) {
        $code = [int]$ch
        if ($ch -eq '\') { [void]$sb.Append('\\') }
        elseif ($ch -eq '"') { [void]$sb.Append('\"') }
        elseif ($code -eq 13) { [void]$sb.Append('\r') }
        elseif ($code -eq 10) { [void]$sb.Append('\n') }
        elseif ($code -eq 9) { [void]$sb.Append('\t') }
        elseif ($code -lt 32) { [void]$sb.Append(('\u{0:x4}' -f $code)) }
        else { [void]$sb.Append($ch) }
    }
    return ('"' + $sb.ToString() + '"')
}

function Build-LogJson($lines) {
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('{"ok":true,"data":{"lines":[')
    $first = $true
    foreach ($ln in $lines) {
        if (-not $first) { [void]$sb.Append(',') }
        $first = $false
        [void]$sb.Append((Esc-Json ([string]$ln)))
    }
    [void]$sb.Append('],"total":' + @($lines).Count + '}}')
    return $sb.ToString()
}

function Send-Json($res, $obj, $status) {
    $json  = $obj | ConvertTo-Json -Depth 10 -Compress
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    $res.StatusCode = $status
    $res.ContentType = 'application/json; charset=utf-8'
    $res.Headers['Cache-Control'] = 'no-store'
    $res.KeepAlive = $false
    $res.ContentLength64 = $bytes.Length
    $res.OutputStream.Write($bytes, 0, $bytes.Length)
    $res.Close()
}

function Send-File($res, $path, $ctype) {
    $res.KeepAlive = $false
    if (-not (Test-Path -LiteralPath $path)) {
        $res.StatusCode = 404
        $res.ContentType = 'text/plain; charset=utf-8'
        $empty = [System.Text.Encoding]::UTF8.GetBytes('not found')
        $res.ContentLength64 = $empty.Length
        $res.OutputStream.Write($empty, 0, $empty.Length)
        $res.Close()
        return
    }
    $bytes = [System.IO.File]::ReadAllBytes($path)
    $res.StatusCode = 200
    $res.ContentType = $ctype
    $res.Headers['Cache-Control'] = 'no-store'
    $res.ContentLength64 = $bytes.Length
    $res.OutputStream.Write($bytes, 0, $bytes.Length)
    $res.Close()
}

function Read-Body($req) {
    $reader = New-Object System.IO.StreamReader($req.InputStream, [System.Text.Encoding]::UTF8)
    $text = $reader.ReadToEnd()
    $reader.Close()
    if (-not $text) { return $null }
    try { return ($text | ConvertFrom-Json) } catch { return $null }
}

# ---------- mods.json ----------
$modsCfgPath = Join-Path $Ctx.ModRoot 'mods.json'
$modsDir     = Join-Path $Ctx.ModRoot 'mods'
$sessionPath = Join-Path $Ctx.ModRoot 'last_session.json'
$cfgPath     = Join-Path $Ctx.GameDir 'override.cfg'
$logPath     = Join-Path $Ctx.ModRoot 'modcore.log'
$corePath    = Join-Path $Ctx.ModRoot 'core.gd'
$exePath     = Join-Path $Ctx.GameDir 'Buckshot Roulette.exe'

function Read-ModsCfg {
    $cfg = [ordered]@{ api_version = 1; mods = [ordered]@{} }
    if (Test-Path -LiteralPath $modsCfgPath) {
        try {
            $obj = (Get-Content -LiteralPath $modsCfgPath -Raw -Encoding UTF8) | ConvertFrom-Json
            if ($obj.PSObject.Properties['api_version']) { $cfg.api_version = [int]$obj.api_version }
            if ($obj.PSObject.Properties['mods'] -and $obj.mods) {
                foreach ($p in $obj.mods.PSObject.Properties) { $cfg.mods[$p.Name] = [bool]$p.Value }
            }
        } catch { }
    }
    return $cfg
}

function Save-ModsCfg($cfg) {
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($modsCfgPath, ($cfg | ConvertTo-Json -Depth 6), $utf8)
}

function Get-CfgState {
    if (-not (Test-Path -LiteralPath $cfgPath)) { return @{ exists = $false; has_core = $false } }
    $raw = Get-Content -LiteralPath $cfgPath -Raw -Encoding UTF8
    return @{ exists = $true; has_core = [bool]($raw -match '(?m)^\s*ModCore\s*=') }
}

function Install-Core {
    $coreGd = $corePath -replace '\\', '/'
    $entry  = 'ModCore="*' + $coreGd + '"'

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

    $nl = "`n"
    if ($useCrlf) { $nl = "`r`n" }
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
    if (-not (Test-Path -LiteralPath $cfgPath)) { return }
    $bytes = [System.IO.File]::ReadAllBytes($cfgPath)
    $hasBom = $false
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $hasBom = $true }
    $text = [System.Text.Encoding]::UTF8.GetString($bytes)
    if ($hasBom) { $text = $text.Substring(1) }
    $useCrlf = $text.Contains("`r`n")
    $nl = "`n"
    if ($useCrlf) { $nl = "`r`n" }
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

# ---------- 校验 ----------
function Get-ModAssessment($dir) {
    $metaPath = Join-Path $dir 'mod.json'
    $declPath = Join-Path $dir 'mod.api.json'
    if (-not (Test-Path -LiteralPath $metaPath)) {
        return @{ state = 'unknown'; detail = '缺少 mod.json，无法识别为 ShellMods mod' }
    }
    try { $m = (Get-Content -LiteralPath $metaPath -Raw -Encoding UTF8) | ConvertFrom-Json }
    catch { return @{ state = 'broken'; detail = 'mod.json 不是合法 JSON' } }
    if (-not $m.id -or -not $m.entry) { return @{ state = 'broken'; detail = 'mod.json 缺少 id 或 entry 字段' } }
    if (-not (Test-Path -LiteralPath (Join-Path $dir ([string]$m.entry)))) {
        return @{ state = 'broken'; detail = ('入口脚本 ' + [string]$m.entry + ' 不存在') }
    }
    if (-not (Test-Path -LiteralPath $declPath)) {
        return @{ state = 'undeclared'; detail = '缺少 mod.api.json 声明文件' }
    }
    try { $d = (Get-Content -LiteralPath $declPath -Raw -Encoding UTF8) | ConvertFrom-Json }
    catch { return @{ state = 'undeclared'; detail = 'mod.api.json 不是合法 JSON' } }
    if ([string]$d.api -ne 'shellmods') {
        return @{ state = 'undeclared'; detail = 'mod.api.json 的 api 字段不是 shellmods' }
    }
    if ([int]$d.api_version -ne 1) {
        return @{ state = 'undeclared'; detail = ('声明了 API v' + [string]$d.api_version + '，当前框架只认 v1') }
    }
    return @{ state = 'declared'; detail = '已声明 ShellMods API v1' }
}

function Get-Session {
    if (-not (Test-Path -LiteralPath $sessionPath)) { return $null }
    try { return ((Get-Content -LiteralPath $sessionPath -Raw -Encoding UTF8) | ConvertFrom-Json) }
    catch { return $null }
}

function Get-ModList {
    $list = @()
    $cfg = Read-ModsCfg
    $snap = Get-Session
    if (-not (Test-Path -LiteralPath $modsDir)) { return $list }
    foreach ($d in Get-ChildItem -LiteralPath $modsDir -Directory) {
        $a = Get-ModAssessment $d.FullName
        $metaPath = Join-Path $d.FullName 'mod.json'
        $mid = $d.Name
        $name = $d.Name
        $ver = '?'
        $apiV = 0
        $req = ''
        $entryOk = $false
        if (Test-Path -LiteralPath $metaPath) {
            try {
                $m = (Get-Content -LiteralPath $metaPath -Raw -Encoding UTF8) | ConvertFrom-Json
                if ($m.id)      { $mid = [string]$m.id }
                if ($m.name)    { $name = [string]$m.name }
                if ($m.version) { $ver = [string]$m.version }
                if ($m.api_version) { $apiV = [int]$m.api_version }
                if ($m.requires) { $req = (@($m.requires) -join ', ') }
                if ($m.entry -and (Test-Path -LiteralPath (Join-Path $d.FullName ([string]$m.entry)))) { $entryOk = $true }
            } catch { $name = $d.Name + ' (mod.json 解析失败)' }
        } else {
            $name = $d.Name + ' (缺 mod.json)'
        }
        $enabled = $true
        if ($cfg.mods.Contains($mid)) { $enabled = [bool]$cfg.mods[$mid] }
        $rtOk = $null
        $rtReason = ''
        if ($snap -and $snap.mods) {
            foreach ($sm in $snap.mods) {
                if ([string]$sm.id -eq $mid) { $rtOk = [bool]$sm.ok; $rtReason = [string]$sm.reason; break }
            }
        }
        $list += [pscustomobject]@{
            id         = $mid
            folder     = $d.Name
            name       = $name
            version    = $ver
            api_version = $apiV
            requires   = $req
            entry_ok   = $entryOk
            enabled    = $enabled
            decl_state = $a.state
            decl_detail = $a.detail
            runtime_ok = $rtOk
            runtime_reason = $rtReason
        }
    }
    return $list
}

function Get-CoreVersion {
    if (-not (Test-Path -LiteralPath $corePath)) { return '?' }
    try {
        $m = Select-String -LiteralPath $corePath -Pattern 'CORE_VERSION\s*:?=\s*"([^"]+)"' -List
        if ($m -and $m.Matches.Count -gt 0) { return $m.Matches[0].Groups[1].Value }
    } catch { }
    return '?'
}

function Get-State {
    $st = Get-CfgState
    $snap = Get-Session
    $logInfo = [ordered]@{ exists = $false; size = 0; path = $logPath }
    if (Test-Path -LiteralPath $logPath) {
        $logInfo.exists = $true
        $logInfo.size = (Get-Item -LiteralPath $logPath).Length
    }
    return [ordered]@{
        framework = [ordered]@{
            installed = $st.has_core
            cfg_exists = $st.exists
            cfg_path = $cfgPath
            game_dir = $Ctx.GameDir
            core_version = (Get-CoreVersion)
            api_version = 1
            exe_exists = (Test-Path -LiteralPath $exePath)
        }
        mods = @(Get-ModList)
        session = $snap
        log = $logInfo
    }
}

# ---------- 请求分发 ----------
function Handle-Api($req, $res) {
    $method = $req.HttpMethod
    $path = $req.Url.AbsolutePath
    $givenToken = $req.Headers['X-ModCore-Token']
    if (-not $givenToken) { $givenToken = $req.QueryString['t'] }
    if ($givenToken -ne $Ctx.Token) {
        Send-Json $res @{ ok = $false; error = 'token 无效' } 403
        return
    }

    if ($method -eq 'GET' -and $path -eq '/api/ping') {
        Send-Json $res @{ ok = $true; port = $Ctx.Port } 200
        return
    }

    if ($method -eq 'GET' -and $path -eq '/api/health') {
        $up = 0
        try { $up = [int]((Get-Date) - [datetime]$Ctx.StartedAt).TotalSeconds } catch { }
        Send-Json $res @{
            ok = $true
            port = $Ctx.Port
            requests = [int]$Ctx.Requests
            uptime_sec = $up
            recovered_at = [string]$Ctx.LastRecover
        } 200
        return
    }

    if ($method -eq 'POST' -and $path -eq '/api/quit') {
        Send-Json $res @{ ok = $true; message = '管理器已退出' } 200
        $Ctx.Stop = $true
        try { $Ctx.Listener.Abort() } catch { }
        return
    }

    # 仅用于自检：模拟监听器瞬断，验证自愈后仍能继续服务
    if ($method -eq 'POST' -and $path -eq '/api/debug/crash') {
        Send-Json $res @{ ok = $true; message = '已触发监听器瞬断，2 秒后再试 /api/health' } 200
        try { $Ctx.Listener.Abort() } catch { }
        return
    }

    if ($method -eq 'GET' -and $path -eq '/api/state') {
        Send-Json $res @{ ok = $true; data = (Get-State) } 200
        return
    }

    if ($method -eq 'GET' -and $path -eq '/api/log') {
        $want = 200
        $n = $req.QueryString['lines']
        if ($n) { $want = [int]$n }
        if ($want -lt 20) { $want = 20 }
        if ($want -gt 2000) { $want = 2000 }
        $q = [string]$req.QueryString['q']
        $lines = @()
        if (Test-Path -LiteralPath $logPath) {
            try { $lines = @(Get-Content -LiteralPath $logPath -Tail $want -Encoding UTF8) } catch { $lines = @() }
        }
        if ($q) { $lines = @($lines | Where-Object { $_ -like ('*' + $q + '*') }) }
        Send-RawJson $res (Build-LogJson $lines) 200
        return
    }

    if ($method -ne 'POST') {
        Send-Json $res @{ ok = $false; error = '不支持的请求' } 405
        return
    }

    $body = Read-Body $req
    if (-not $body) { $body = [pscustomobject]@{} }

    switch ($path) {
        '/api/toggle' {
            $id = [string]$body.id
            if (-not $id) { Send-Json $res @{ ok = $false; error = '缺 id' } 400; return }
            if (-not (Test-Path -LiteralPath (Join-Path $modsDir $id))) {
                Send-Json $res @{ ok = $false; error = 'mod 不存在' } 404; return
            }
            $cfg = Read-ModsCfg
            $cfg.mods[$id] = [bool]$body.enabled
            Save-ModsCfg $cfg
            Send-Json $res @{ ok = $true; id = $id; enabled = [bool]$body.enabled } 200
            return
        }

        '/api/import' {
            $b64 = [string]$body.data
            $fname = [string]$body.filename
            if (-not $b64) { Send-Json $res @{ ok = $false; error = '没有收到文件内容' } 400; return }

            $tmpZip = Join-Path $env:TEMP ('shellmods_' + [guid]::NewGuid().ToString('N') + '.zip')
            $tmpDir = Join-Path $env:TEMP ('shellmods_' + [guid]::NewGuid().ToString('N'))
            try {
                [System.IO.File]::WriteAllBytes($tmpZip, [System.Convert]::FromBase64String($b64))
                New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null
                Expand-Archive -LiteralPath $tmpZip -DestinationPath $tmpDir -Force

                # 定位 mod 根目录
                $src = $null
                if (Test-Path -LiteralPath (Join-Path $tmpDir 'mod.json')) {
                    $src = $tmpDir
                } else {
                    $cands = @(Get-ChildItem -LiteralPath $tmpDir -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'mod.json') })
                    if ($cands.Count -eq 1) { $src = $cands[0].FullName }
                    elseif ($cands.Count -gt 1) {
                        Send-Json $res @{ ok = $false; code = 'ambiguous'; error = '压缩包里有多份 mod.json，请只打包一个 mod' } 200
                        return
                    }
                }
                if (-not $src) {
                    Send-Json $res @{ ok = $false; code = 'unknown'; error = '压缩包里找不到 mod.json，这不是一个可导入的 mod' } 200
                    return
                }

                $a = Get-ModAssessment $src
                if ($a.state -ne 'declared') {
                    $code = $a.state
                    Send-Json $res @{ ok = $false; code = $code; error = ('拒绝导入：' + $a.detail) } 200
                    return
                }

                $m = (Get-Content -LiteralPath (Join-Path $src 'mod.json') -Raw -Encoding UTF8) | ConvertFrom-Json
                $id = [string]$m.id
                if ($id -notmatch '^[A-Za-z0-9_.\-]{1,64}$') {
                    Send-Json $res @{ ok = $false; code = 'broken'; error = 'mod.json 的 id 只能用字母、数字、下划线、点和短横线（1-64 字符）' } 200
                    return
                }
                $dst = Join-Path $modsDir $id
                if (Test-Path -LiteralPath $dst) {
                    if (-not [bool]$body.overwrite) {
                        Send-Json $res @{ ok = $false; code = 'exists'; id = $id; error = ('mod「' + $id + '」已存在，确认覆盖？') } 200
                        return
                    }
                    Remove-Item -LiteralPath $dst -Recurse -Force
                }
                if (-not (Test-Path -LiteralPath $modsDir)) {
                    New-Item -ItemType Directory -Path $modsDir -Force | Out-Null
                }
                if (-not (Test-Path -LiteralPath $dst)) {
                    New-Item -ItemType Directory -Path $dst -Force | Out-Null
                }
                Copy-Item -Path (Join-Path $src '*') -Destination $dst -Recurse -Force
                $cfg = Read-ModsCfg
                if (-not $cfg.mods.Contains($id)) { $cfg.mods[$id] = [bool]$m.default_enabled }
                Save-ModsCfg $cfg
                Send-Json $res @{ ok = $true; id = $id; name = [string]$m.name; version = [string]$m.version } 200
                return
            } catch {
                Send-Json $res @{ ok = $false; code = 'error'; error = ('导入失败：' + $_.Exception.Message) } 500
            } finally {
                if (Test-Path -LiteralPath $tmpZip) { Remove-Item -LiteralPath $tmpZip -Force -ErrorAction SilentlyContinue }
                if (Test-Path -LiteralPath $tmpDir) { Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue }
            }
            return
        }

        '/api/delete' {
            $id = [string]$body.id
            $dst = Join-Path $modsDir $id
            if (-not $id -or -not (Test-Path -LiteralPath $dst)) {
                Send-Json $res @{ ok = $false; error = 'mod 不存在' } 404; return
            }
            if (-not [bool]$body.confirm) {
                Send-Json $res @{ ok = $false; code = 'confirm'; error = '删除需要二次确认' } 200; return
            }
            Remove-Item -LiteralPath $dst -Recurse -Force
            $cfg = Read-ModsCfg
            if ($cfg.mods.Contains($id)) { $cfg.mods.Remove($id); Save-ModsCfg $cfg }
            Send-Json $res @{ ok = $true; id = $id } 200
            return
        }

        '/api/framework/install' {
            if (-not (Test-Path -LiteralPath $exePath)) {
                Send-Json $res @{ ok = $false; error = '游戏目录里找不到 Buckshot Roulette.exe' } 400; return
            }
            Install-Core
            Send-Json $res @{ ok = $true; message = 'override.cfg 里现在只有 ModCore 一行' } 200
            return
        }

        '/api/framework/uninstall' {
            Uninstall-Core
            Send-Json $res @{ ok = $true; message = '已从 override.cfg 移除 ModCore 行' } 200
            return
        }

        '/api/game/launch' {
            if (-not (Test-Path -LiteralPath $exePath)) {
                Send-Json $res @{ ok = $false; error = '游戏目录里找不到 Buckshot Roulette.exe' } 400; return
            }
            $running = Get-Process -Name 'Buckshot Roulette' -ErrorAction SilentlyContinue
            if ($running) {
                Send-Json $res @{ ok = $false; error = '游戏已经在运行了' } 200; return
            }
            Start-Process -FilePath $exePath -WorkingDirectory $Ctx.GameDir
            Send-Json $res @{ ok = $true; message = '已启动游戏' } 200
            return
        }

        '/api/open' {
            $t = [string]$body.target
            $target = ''
            if ($t -eq 'mods')    { $target = $modsDir }
            elseif ($t -eq 'game')  { $target = $Ctx.GameDir }
            elseif ($t -eq 'manager') { $target = $Ctx.ManagerDir }
            elseif ($t -eq 'log')   {
                if (Test-Path -LiteralPath $logPath) { Start-Process 'notepad.exe' $logPath }
                Send-Json $res @{ ok = $true } 200
                return
            } else {
                Send-Json $res @{ ok = $false; error = '未知目标' } 400; return
            }
            if (Test-Path -LiteralPath $target) { Start-Process 'explorer.exe' $target }
            Send-Json $res @{ ok = $true } 200
            return
        }

        default {
            Send-Json $res @{ ok = $false; error = '未知接口' } 404
            return
        }
    }
}

$listener = $Ctx.Listener
$failures = 0
while (-not $Ctx.Stop) {
    $context = $null
    try {
        $context = $listener.GetContext()
        $failures = 0
    } catch {
        if ($Ctx.Stop) { break }
        # 空闲连接被重置、浏览器撤销请求、系统休眠都只算一次瞬断：重建监听器继续服务
        $failures++
        try { $listener.Abort() } catch { }
        Start-Sleep -Milliseconds 400
        try {
            $Ctx.Listener = New-Object System.Net.HttpListener
            $Ctx.Listener.Prefixes.Add(('http://127.0.0.1:{0}/' -f $Ctx.Port))
            $Ctx.Listener.Start()
            $listener = $Ctx.Listener
            $Ctx.LastRecover = (Get-Date).ToString('s')
        } catch {
            Start-Sleep -Seconds 1
        }
        continue
    }
    if (-not $context) { continue }
    $req = $context.Request
    $res = $context.Response
    $closed = $false
    try {
        $Ctx.Requests = [int]$Ctx.Requests + 1
        $path = $req.Url.AbsolutePath
        if ($path.StartsWith('/api/')) {
            Handle-Api $req $res
        } elseif ($req.HttpMethod -eq 'GET' -and $path -eq '/') {
            Send-File $res (Join-Path $Ctx.ManagerDir 'index.html') 'text/html; charset=utf-8'
        } elseif ($req.HttpMethod -eq 'GET' -and $path -eq '/style.css') {
            Send-File $res (Join-Path $Ctx.ManagerDir 'style.css') 'text/css; charset=utf-8'
        } elseif ($req.HttpMethod -eq 'GET' -and $path -eq '/app.js') {
            Send-File $res (Join-Path $Ctx.ManagerDir 'app.js') 'application/javascript; charset=utf-8'
        } elseif ($req.HttpMethod -eq 'GET' -and $path -eq '/vendor/color4bg.ambient-light.min.js') {
            Send-File $res (Join-Path $Ctx.ManagerDir 'vendor\color4bg.ambient-light.min.js') 'application/javascript; charset=utf-8'
        } elseif ($path -eq '/favicon.ico') {
            $res.StatusCode = 204
            $res.KeepAlive = $false
            $res.Close()
        } else {
            $res.StatusCode = 404
            $res.KeepAlive = $false
            $res.Close()
        }
        $closed = $true
    } catch {
        try { $res.Abort() } catch { }
        $closed = $true
    } finally {
        if (-not $closed) { try { $res.Abort() } catch { } }
    }
}
try { $listener.Abort() } catch { }
'@

$rs = [runspacefactory]::CreateRunspace()
$rs.ApartmentState = 'MTA'
$rs.ThreadOptions = 'ReuseThread'
$rs.Open()
$rs.SessionStateProxy.SetVariable('Ctx', $ctx)
$ps = [powershell]::Create()
$ps.Runspace = $rs
[void]$ps.AddScript($serverScript)
$handle = $ps.BeginInvoke()

$url = "http://127.0.0.1:$port/?t=$token"

# ============================================================
# 托盘
# ============================================================
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$script:ctx = $ctx
$script:ps = $ps
$script:handle = $handle
$script:sessionFile = $sessionFile
$script:url = $url

$notify = New-Object System.Windows.Forms.NotifyIcon
$notify.Icon = [System.Drawing.SystemIcons]::Application
$notify.Text = '恶魔轮盘 Mod 管理器'
$notify.Visible = $true

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$miOpen = $menu.Items.Add('打开管理器')
$miOpen.add_Click({ Start-Process $script:url })
$miPort = $menu.Items.Add("端口 $port（只监听 127.0.0.1）")
$miPort.Enabled = $false
$miExit = $menu.Items.Add('退出')

$script:menu = $menu

$script:shutdown = {
    try { $script:ctx.Stop = $true } catch { }
    try { $script:notify.Visible = $false; $script:notify.Dispose() } catch { }
    try { $script:menu.Dispose() } catch { }
    try { Remove-Item -LiteralPath $script:sessionFile -Force -ErrorAction SilentlyContinue } catch { }
    try { if ($script:ctx.Listener) { $script:ctx.Listener.Abort() } } catch { }
    # 不调 Listener.Stop / ps.Stop：监听器卡住时这两个调用会把界面线程一起拖死
    [Environment]::Exit(0)
}
$miExit.add_Click($script:shutdown)
$notify.ContextMenuStrip = $menu
$notify.add_DoubleClick({ Start-Process $script:url })

$script:appContext = New-Object System.Windows.Forms.ApplicationContext

# /api/quit 或服务端自愈失败时，给 UI 线程一个 1 秒粒度的退出检查
$script:watch = New-Object System.Windows.Forms.Timer
$script:watch.Interval = 1000
$script:watch.add_Tick({ if ($script:ctx.Stop) { & $script:shutdown } })
$script:watch.Start()

$notify.ShowBalloonTip(3000, 'Mod 管理器已启动', "端口 $port，浏览器已打开。右键托盘图标可退出。", [System.Windows.Forms.ToolTipIcon]::Info)
Start-Sleep -Milliseconds 800
Start-Process $url

[System.Windows.Forms.Application]::Run($script:appContext)
