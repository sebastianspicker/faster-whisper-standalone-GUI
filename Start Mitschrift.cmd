@echo off
rem Opens Mitschrift with PowerShell 7. The execution policy stays as it is on this computer.
rem cmd searches the current folder first, so make it this one
cd /d "%~dp0"
where pwsh >nul 2>nul
if errorlevel 1 (
    echo Mitschrift needs PowerShell 7.4 or later: https://aka.ms/powershell
    pause
    exit /b 1
)
title Mitschrift - keep this window open
pwsh -NoProfile -STA -File "%~dp0run_faster_whisper_xxl.ps1"
if errorlevel 1 pause
