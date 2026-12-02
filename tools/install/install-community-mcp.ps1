# 有志版の Cinema 4D MCP(kumoproductions/mcp-cinema4d)を入れて、Codex と Claude Code に登録する
# - Cinema 4D 2026 以降の一般設定フォルダの plugins に、ブリッジを置く
# - 合言葉(C4D_MCP_TOKEN)がなければ作って、Windows のユーザー環境変数に保存する(値は表示しない)
# - Codex と Claude Code に「cinema4d」という名前で登録する
# - Codex が確認待ちで止まらないよう、cinema4d の道具だけ確認なしで使えるようにする
# 同じ内容がすでにあれば、そこは何もしない。

param(
    [string]$Version = '0.5.1',     # 有志版の版。ブリッジと AI 側の部品を同じ版にそろえる
    [string]$Name = 'cinema4d',     # 登録する名前
    [switch]$DryRun                 # 何をするかだけ表示して、何も変えない
)

$ErrorActionPreference = 'Stop'
function Say($m) { Write-Host "  $m" }
function Step($m) { Write-Host ""; Write-Host "▶ $m" }

Step '必要な道具を確かめます'
foreach ($c in 'node', 'codex', 'claude') {
    if (-not (Get-Command $c -ErrorAction SilentlyContinue)) { throw "$c が見つかりません。先にインストールしてください。" }
}
$nodeMajor = [int]((node --version).TrimStart('v').Split('.')[0])
if ($nodeMajor -lt 24) { throw "Node.js 24 以上が必要です(今は $(node --version))。" }
Say 'node / codex / claude はそろっています'

Step 'Cinema 4D 2026 以降の設定フォルダを探します'
$maxon = Join-Path $env:APPDATA 'Maxon'
$targets = @(Get-ChildItem $maxon -Directory -ErrorAction SilentlyContinue | Where-Object {
    $_.Name -match '^Maxon Cinema 4D (\d{4})' -and [int]$Matches[1] -ge 2026
})
if ($targets.Count -eq 0) { throw 'Cinema 4D 2026 以降の設定フォルダが見つかりません。Cinema 4D を一度起動してから、もう一度ためしてください。' }
$targets | ForEach-Object { Say $_.Name }

Step "ブリッジ(版 $Version)を置きます"
$need = @($targets | Where-Object { -not (Test-Path (Join-Path $_.FullName 'plugins\cinema4d_mcp_bridge')) })
if ($need.Count -eq 0) {
    Say 'すべての Cinema 4D にすでに置かれています'
} elseif ($DryRun) {
    $need | ForEach-Object { Say "置く予定: $($_.Name)\plugins" }
} else {
    $tmp = Join-Path $env:TEMP "c4d_mcp_bridge_$Version"
    New-Item -ItemType Directory -Force $tmp | Out-Null
    $zip = Join-Path $tmp "cinema4d_mcp_bridge-$Version.zip"
    $url = "https://github.com/kumoproductions/mcp-cinema4d/releases/download/v$Version/cinema4d_mcp_bridge-$Version.zip"
    Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing
    Expand-Archive $zip -DestinationPath $tmp -Force
    $src = Join-Path $tmp 'cinema4d_mcp_bridge'
    if (-not (Test-Path (Join-Path $src 'cinema4d_mcp_bridge.pyp'))) { throw 'ダウンロードした中身が想定とちがいます。中止しました。' }
    foreach ($t in $need) {
        $plug = Join-Path $t.FullName 'plugins'
        New-Item -ItemType Directory -Force $plug | Out-Null
        Copy-Item $src -Destination $plug -Recurse
        Say "置きました: $($t.Name)\plugins"
    }
}

Step '合言葉(トークン)を用意します'
$tok = [Environment]::GetEnvironmentVariable('C4D_MCP_TOKEN', 'User')
if ($tok) {
    Say 'すでにあります(値は表示しません)'
} elseif ($DryRun) {
    Say '作る予定です'
} else {
    $bytes = New-Object byte[] 16
    [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    $tok = -join ($bytes | ForEach-Object { $_.ToString('x2') })
    [Environment]::SetEnvironmentVariable('C4D_MCP_TOKEN', $tok, 'User')
    Say '作って保存しました(値は表示しません)'
}

Step "Codex に「$Name」として登録します"
$ErrorActionPreference = 'Continue'
codex mcp get $Name *> $null
if ($LASTEXITCODE -eq 0) {
    Say 'すでに登録されています'
} elseif ($DryRun) {
    Say '登録する予定です'
} else {
    codex mcp add $Name --env "C4D_MCP_TOKEN=$tok" -- cmd /c npx -y "@kumoproductions/mcp-cinema4d@$Version" *> $null
    if ($LASTEXITCODE -ne 0) { throw 'Codex への登録に失敗しました。' }
    Say '登録しました'
}

Step "Claude Code に「$Name」として登録します"
$claude = (Get-Command claude.cmd -ErrorAction SilentlyContinue).Source
if (-not $claude) { $claude = (Get-Command claude).Source }
& $claude mcp get $Name *> $null
if ($LASTEXITCODE -eq 0) {
    Say 'すでに登録されています'
} elseif ($DryRun) {
    Say '登録する予定です'
} else {
    & $claude mcp add --env "C4D_MCP_TOKEN=$tok" --scope user $Name '--' cmd /c npx -y "@kumoproductions/mcp-cinema4d@$Version" *> $null
    if ($LASTEXITCODE -ne 0) { throw 'Claude Code への登録に失敗しました。' }
    Say '登録しました'
}
$ErrorActionPreference = 'Stop'

Step 'Codex が確認待ちで止まらないようにします'
if ($DryRun) { Say "設定する予定です([mcp_servers.$Name])" }
else { & (Join-Path $PSScriptRoot 'configure-codex-approval.ps1') -Server $Name }

Write-Host ""
Write-Host '完了しました。次の 2 つを行ってください。'
Write-Host '  1. Cinema 4D を起動し直し、拡張 > コンソール に「listening on 127.0.0.1:18710」と出るか確かめる'
Write-Host '  2. Claude Code と Codex を完全に終了してから、起動し直す'
