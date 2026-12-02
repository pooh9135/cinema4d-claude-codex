# Codex の作業モニターを、ドキュメントフォルダの CodexMonitor に置き、
# デスクトップに「Codexの作業モニター」のショートカットを作る。

param([switch]$DryRun, [switch]$NoShortcut)

$ErrorActionPreference = 'Stop'
$src = Join-Path $PSScriptRoot '..\codex-monitor'
$dst = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'CodexMonitor'
if ($DryRun) { Write-Host "  $dst に作業モニターを置く予定です"; return }

New-Item -ItemType Directory -Force $dst | Out-Null
foreach ($f in 'codex-monitor.ps1', 'Codex-Monitor.cmd') {
    $to = Join-Path $dst $f
    if ((Test-Path $to) -and -not (Test-Path "$to.bak-c4dcc")) { Copy-Item $to "$to.bak-c4dcc" }
    Copy-Item (Join-Path $src $f) $to -Force
}
Write-Host "  作業モニターを置きました: $dst"

if (-not $NoShortcut) {
    $lnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Codexの作業モニター.lnk'
    $sh = New-Object -ComObject WScript.Shell
    $s = $sh.CreateShortcut($lnk)
    $s.TargetPath = Join-Path $dst 'Codex-Monitor.cmd'
    $s.WorkingDirectory = $dst
    $s.WindowStyle = 7
    $s.Description = 'Codex の作業モニター'
    $s.Save()
    Write-Host '  デスクトップに「Codexの作業モニター」を作りました'
}
