@echo off
setlocal
cd /d "%~dp0"
set "MODE=--cloud-alpha"
if /I "%~1"=="/menu" (
    set "MODE="
) else if not "%~1"=="" (
    echo Usage: Release.cmd [/menu]
    exit /b 1
)
if not "%~2"=="" (
    echo Usage: Release.cmd [/menu]
    exit /b 1
)
py -3.13 -c "import sys" >nul 2>nul
if errorlevel 1 (
    python tools\alpha_launcher.py %MODE%
) else (
    py -3.13 tools\alpha_launcher.py %MODE%
)
if errorlevel 1 (
    echo.
    echo Release launcher stopped. See docs\closed-alpha-release.md for setup.
    pause
    exit /b 1
)
echo.
echo Check the GitHub Actions run or local package report before distributing.
pause
exit /b 0
