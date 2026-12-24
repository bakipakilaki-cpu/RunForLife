@echo off
rem Play RunForLife I on Windows (needs Godot 4.7: winget install GodotEngine.GodotEngine)
cd /d "%~dp0"
godot --path .
