@echo off
setlocal
cd /d "%~dp0"
py -3.13 -c "import sys" >nul 2>nul
if errorlevel 1 (
    python tools\alpha_launcher.py
) else (
    py -3.13 tools\alpha_launcher.py
)
if errorlevel 1 (
    echo.
    echo Release launcher stopped. See docs\closed-alpha-release.md for setup.
    pause
    exit /b 1
)
exit /b 0
