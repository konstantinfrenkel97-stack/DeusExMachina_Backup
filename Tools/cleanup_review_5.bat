@echo off
rem Otpravlyaet v Korzinu ai_rule.gd i ai_rule.gd.uid (neispolzuemyy fayl, udalen iz proekta v p.5 kod-revyu)
cd /d "%~dp0.."
powershell -NoProfile -Command "Add-Type -AssemblyName Microsoft.VisualBasic; foreach ($f in @('ai_rule.gd', 'ai_rule.gd.uid')) { if (Test-Path $f) { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile((Resolve-Path $f).Path, 'OnlyErrorDialogs', 'SendToRecycleBin'); Write-Output ('v korzinu: ' + $f) } }" > Tools\cleanup_review_5_log.txt 2>&1
echo done >> Tools\cleanup_review_5_log.txt
