@echo off
rem Kod-revyu p.20: progon vsekh testov odnoy komandoy. Argumenty: --full, --only=imya
cd /d "%~dp0.."
"..\Godot\Godot_v4.6.3-stable_win64_console.exe" --headless --path . --import >nul 2>&1
"..\Godot\Godot_v4.6.3-stable_win64_console.exe" --headless --path . res://_test/run_all_tests.tscn -- %*
echo.
pause
