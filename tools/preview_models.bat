@echo off
cd /d "%~dp0\.."
if not exist "tools\godot\godot.exe" (
  echo Godot 4.7.2 not found: put godot.exe in tools\godot\
  pause
  exit /b 1
)
tools\godot\godot.exe --path game res://view/models_preview.tscn
