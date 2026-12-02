@echo off
where pwsh >nul 2>nul
if %errorlevel%==0 (
  start "" pwsh -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0codex-monitor.ps1"
) else (
  start "" powershell -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0codex-monitor.ps1"
)
