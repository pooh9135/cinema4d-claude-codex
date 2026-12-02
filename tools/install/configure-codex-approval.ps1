# Codex が Cinema 4D の道具を使うとき、毎回「実行していいですか」と止まらないようにする
# Codex の設定ファイル(.codex\config.toml)の [mcp_servers.<名前>] の欄に、次の 1 行を足す。
#   default_tools_approval_mode = "approve"
# 最初に書きかえるとき、元の設定ファイルの控えを残す。すでにあれば何もしない。

param(
    [Parameter(Mandatory = $true)][string]$Server   # Codex に登録された名前(codex mcp list で確かめる)
)

$ErrorActionPreference = 'Stop'
$codexHome = $env:CODEX_HOME
if (-not $codexHome) { $codexHome = Join-Path $env:USERPROFILE '.codex' }
$cfg = Join-Path $codexHome 'config.toml'
if (-not (Test-Path $cfg)) { throw "Codex の設定ファイルが見つかりません: $cfg" }

$lines = [System.Collections.Generic.List[string]](Get-Content $cfg -Encoding utf8)
$names = @("[mcp_servers.$Server]", "[mcp_servers.`"$Server`"]", "[mcp_servers.'$Server']")
$head = -1
for ($i = 0; $i -lt $lines.Count; $i++) { if ($names -contains $lines[$i].Trim()) { $head = $i; break } }
if ($head -lt 0) { throw "Codex の設定に「$Server」の欄がありません。先に Codex へ登録してください(codex mcp list で名前を確かめる)。" }

$end = $lines.Count
for ($i = $head + 1; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^\s*\[') { $end = $i; break } }
for ($i = $head + 1; $i -lt $end; $i++) {
    if ($lines[$i] -match '^\s*default_tools_approval_mode\s*=') {
        Write-Host "  「$Server」はすでに設定されています"
        return
    }
}

$backup = "$cfg.bak-c4dcc"
if (-not (Test-Path $backup)) { Copy-Item $cfg $backup }
$lines.Insert($head + 1, 'default_tools_approval_mode = "approve"')
[System.IO.File]::WriteAllLines($cfg, [string[]]$lines, (New-Object System.Text.UTF8Encoding($false)))
Write-Host "  「$Server」の道具を、確認なしで使えるようにしました(控え: $backup)"
