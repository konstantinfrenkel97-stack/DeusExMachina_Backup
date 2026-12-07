@echo off
rem Zapusk bez voprosa (podtverzhdeno v chate). Zhurnal: Tools\review_18_19_cleanup_log.txt
cd /d "%~dp0.."
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0review_18_19_cleanup.ps1" -Yes
