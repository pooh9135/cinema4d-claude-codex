# Claude の決まりごと(Codexモード、Codex への渡し方、作業と報告のきまり)を、
# あなたの Claude 用メモ(.claude\CLAUDE.md)に追記する。
# このスクリプトが前に書いた部分があれば、そこだけを新しい内容に置きかえる。最初に控えを残す。

param(
    [string]$Server = 'cinema4d',                                   # Cinema 4D の MCP の登録名
    [ValidateSet('community', 'official')][string]$Route = 'community',
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$template = Join-Path $PSScriptRoot '..\..\templates\CLAUDE.md'
if (-not (Test-Path $template)) { throw "決まりごとのひな形が見つかりません: $template" }

$routeText = if ($Route -eq 'official') { 'Maxon の公式版' } else { '有志版 kumoproductions/mcp-cinema4d。Cinema 4D 側のブリッジと版をそろえること' }
$body = (Get-Content $template -Raw -Encoding utf8).Replace('{{SERVER}}', $Server).Replace('{{ROUTE}}', $routeText).TrimEnd()
$start = '<!-- cinema4d-claude-codex:start -->'
$end = '<!-- cinema4d-claude-codex:end -->'
$block = "$start`n$body`n$end"

$dir = Join-Path $env:USERPROFILE '.claude'
$file = Join-Path $dir 'CLAUDE.md'
$old = ''
if (Test-Path $file) { $old = Get-Content $file -Raw -Encoding utf8 }

if ($old -match [regex]::Escape($start)) {
    $new = [regex]::Replace($old, [regex]::Escape($start) + '[\s\S]*?' + [regex]::Escape($end), [System.Text.RegularExpressions.MatchEvaluator] { param($m) $block })
    $what = '前に書いた部分を新しい内容に置きかえ'
} else {
    $sep = ''
    if ($old -and -not $old.EndsWith("`n")) { $sep = "`n" }
    if ($old) { $sep += "`n" }
    $new = $old + $sep + $block + "`n"
    $what = '最後に追記'
}

if ($DryRun) { Write-Host "  $file に$what する予定です"; return }

New-Item -ItemType Directory -Force $dir | Out-Null
if ((Test-Path $file) -and -not (Test-Path "$file.bak-c4dcc")) { Copy-Item $file "$file.bak-c4dcc" }
[System.IO.File]::WriteAllText($file, $new, (New-Object System.Text.UTF8Encoding($false)))
Write-Host "  $file に$what しました"
