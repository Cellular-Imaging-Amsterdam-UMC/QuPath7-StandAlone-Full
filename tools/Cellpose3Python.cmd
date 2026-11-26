@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Cellpose3Python.ps1" %*
exit /b %errorlevel%
