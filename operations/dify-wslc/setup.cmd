@echo off
rem Initial setup for Dify on wslc. Runs setup.ps1 without changing the PowerShell execution policy.
rem PSModulePath is cleared so that Windows PowerShell 5.1 does not load PowerShell 7 modules when started from pwsh.
setlocal
set "PSModulePath="
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup.ps1" %*
exit /b %ERRORLEVEL%
