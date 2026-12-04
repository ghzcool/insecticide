@echo off
rem Запуск игры
cd /d "%~dp0"
start "" "tools\godot\godot.exe" --path game
