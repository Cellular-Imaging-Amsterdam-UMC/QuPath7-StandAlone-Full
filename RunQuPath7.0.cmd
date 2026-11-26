@echo off
setlocal
call "%~dp0tools\FullEnvironment.cmd"

set "QUPATH_DIR=%QUPATH_BASE%\QuPath-v0.7.0-Windows"
set "QUPATH_PREFS=-Dqupath.prefs.name=io.github.qupath/standalone-full"
if not exist "%QUPATH_FULL_PYTHON%" (
    echo [ERROR] The portable Python environment is missing.
    exit /b 1
)

call "%QUPATH_BASE%\tools\EnsurePortableCLIs.cmd" "%QUPATH_BASE%\PythonEnvs\qupathenv"
if errorlevel 1 exit /b 1

"%QUPATH_DIR%\QuPath-0.7.0 (console).exe" -q "%QUPATH_PREFS%" script "%QUPATH_BASE%\QuPathPrefs\BootstrapAndImportPrefs.groovy"
if errorlevel 1 exit /b 1
if /i "%~1"=="--bootstrap-only" exit /b 0

start "" "%QUPATH_DIR%\QuPath-0.7.0.exe" -q "%QUPATH_PREFS%"
