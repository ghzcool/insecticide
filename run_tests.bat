@echo off
rem Headless-тесты ядра
cd /d "%~dp0"
"tools\godot\godot_console.exe" --headless --path game --script res://tests/run_tests.gd
echo.
pause
