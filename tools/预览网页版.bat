@echo off
cd /d "%~dp0.."
python tools\build_web.py --open
if errorlevel 1 pause
