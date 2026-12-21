@echo off
setlocal
title Breakwater setup
rem Let Windows PowerShell find its own built-in modules when started from PowerShell 7.
set "PSModulePath="
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0..\launcher\setup-windows.ps1"
if errorlevel 1 (
    echo Setup failed. Fix the problem above and run this file again.
    pause
    exit /b 1
)
