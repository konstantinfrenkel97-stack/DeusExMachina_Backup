@echo off
rem Zapusk Godmaker bez redaktora Godot.
rem 1) --import obnovlyaet import resursov i kesh klassov (kak pri otkrytii redaktora):
rem    bez etogo novye skripty s class_name, dobavlennye izvne, ne nakhodyatsya.
rem 2) zatem zapuskaetsya sama igra iz papki proekta.
cd /d "%~dp0"
"..\Godot\Godot_v4.6.3-stable_win64_console.exe" --headless --path . --import >nul 2>&1
start "" "..\Godot\Godot_v4.6.3-stable_win64.exe" --path .
