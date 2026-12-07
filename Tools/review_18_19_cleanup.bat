@echo off
rem Kod-revyu p.18-19: uborka proekta i edinye imena papok. Godot dolzhen byt zakryt.
cd /d "%~dp0.."
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0review_18_19_cleanup.ps1"
