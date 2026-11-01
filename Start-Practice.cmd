@echo off
cd /d "%~dp0"
python tools\serve_practice.py --port 8142 --open
pause
