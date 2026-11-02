@echo off
cd /d "%~dp0"
python tools\serve_practice.py --port 8140 --open
pause
