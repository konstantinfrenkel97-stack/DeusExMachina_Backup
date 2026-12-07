# Код-ревью, пункты 18 и 19: уборка проекта и единые имена папок.
#
# Запуск: двойной щелчок по Tools\review_18_19_cleanup.bat (Godot должен быть закрыт).
# Сначала показывает план и спрашивает подтверждение. Ничего не удаляет насовсем:
# удаляемое уходит в Корзину, крупные файлы переносятся рядом с проектом.
#
# Что делает:
#  П.19  Missions/Peaks -> Mountains, Missions/Depth -> Depths, Missions/Marsh/welcome_to_swamp ->
#        welcome_to_marsh, Enemies/Sky/Peaks -> Mountains, Enemies/Sea/Depth -> Depths,
#        Enemies/Dungeon/Hellheim -> Helheim, Nemesis/Sky/Peaks -> Mountains, Nemesis/Sea/Depth ->
#        Depths, Scenes/DepthScenes -> DepthsScenes, пробелы в именах папок -> "_",
#        battle_scene.gd/.tscn -> Battle/, tests/ -> _test/; все res://-пути в файлах проекта
#        переписываются на новые (старые сохранения переводит save_system.gd, версия 5).
#  П.18  Godot_v4.6.3-stable_win64*.exe -> ..\Godot\ (Godmaker.bat переписывается на новый путь),
#        Sounds\Curse of Strahd RUS.pdf -> ..\Godmaker_extra\, build\Godmaker.exe (старая сборка,
#        новые идут в build\Godmaker\) -> Корзина, Kraken: файл без расширения -> Kraken.png,
#        Kraken_edited*.png и Kraken_temporary.jfif -> Корзина, .jfif-черновики -> Корзина,
#        файлы без расширения Heraclus/Dvalin/Atlantus -> .png, копии фонов в папке масок -> Корзина.
param(
    [string]$Root = "",
    [switch]$Yes,
    [switch]$NoRecycleBin
)
$ErrorActionPreference = "Stop"
if ($Root -eq "") { $Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path) }
$Root = (Resolve-Path $Root).Path
$Parent = Split-Path -Parent $Root
$log = New-Object System.Collections.Generic.List[string]
function Log([string]$m) { $log.Add($m); Write-Host $m }
function P([string]$rel) { return (Join-Path $Root $rel) }

$IsWin = ($env:OS -eq "Windows_NT")
if ($IsWin) {
    $godot = Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like "Godot*" }
    if ($godot) { Write-Host "Закройте Godot (редактор и игру) и запустите снова."; if (-not $Yes) { Read-Host "Enter — выход" | Out-Null }; exit 1 }
}

# --- план ---
$folderMoves = @(
    @("Missions/Peaks", "Missions/Mountains"),
    @("Missions/Depth", "Missions/Depths"),
    @("Enemies/Sky/Peaks", "Enemies/Sky/Mountains"),
    @("Enemies/Sea/Depth", "Enemies/Sea/Depths"),
    @("Enemies/Dungeon/Hellheim", "Enemies/Dungeon/Helheim"),
    @("Nemesis/Sky/Peaks", "Nemesis/Sky/Mountains"),
    @("Nemesis/Sea/Depth", "Nemesis/Sea/Depths"),
    @("Scenes/DepthScenes", "Scenes/DepthsScenes"),
    @("Mission_choice_background - White", "Mission_choice_background_White"),
    @("Nemesis/Sea/Islands/Yamatano Orochi", "Nemesis/Sea/Islands/Yamatano_Orochi"),
    @("Enemies/Sky/Clouds/Golden Valkerie", "Enemies/Sky/Clouds/Golden_Valkerie"),
    @("Enemies/Sky/Clouds/Silver Valkerie", "Enemies/Sky/Clouds/Silver_Valkerie")
)
$fileMoves = @(
    @("Missions/Marsh/welcome_to_swamp.tres", "Missions/Marsh/welcome_to_marsh.tres"),
    @("battle_scene.gd", "Battle/battle_scene.gd"),
    @("battle_scene.gd.uid", "Battle/battle_scene.gd.uid"),
    @("battle_scene.tscn", "Battle/battle_scene.tscn"),
    @("Nemesis/Sea/Depth/Kraken/Kraken", "Nemesis/Sea/Depth/Kraken/Kraken.png")
)
# Текстовые замены путей (старый -> новый), во всех файлах проекта.
$replacements = @(
    @("res://Missions/Peaks/", "res://Missions/Mountains/"),
    @("res://Missions/Depth/", "res://Missions/Depths/"),
    @("res://Missions/Marsh/welcome_to_swamp.tres", "res://Missions/Marsh/welcome_to_marsh.tres"),
    @("res://Enemies/Sky/Peaks/", "res://Enemies/Sky/Mountains/"),
    @("res://Enemies/Sea/Depth/", "res://Enemies/Sea/Depths/"),
    @("res://Enemies/Dungeon/Hellheim/", "res://Enemies/Dungeon/Helheim/"),
    @("res://Nemesis/Sky/Peaks/", "res://Nemesis/Sky/Mountains/"),
    @("res://Nemesis/Sea/Depth/", "res://Nemesis/Sea/Depths/"),
    @("res://Scenes/DepthScenes/", "res://Scenes/DepthsScenes/"),
    @('"DepthScenes"', '"DepthsScenes"'),
    @("res://Mission_choice_background - White/", "res://Mission_choice_background_White/"),
    @("Mission_choice_background - White/", "Mission_choice_background_White/"),
    @("res://Nemesis/Sea/Islands/Yamatano Orochi/", "res://Nemesis/Sea/Islands/Yamatano_Orochi/"),
    @("res://Enemies/Sky/Clouds/Golden Valkerie/", "res://Enemies/Sky/Clouds/Golden_Valkerie/"),
    @("res://Enemies/Sky/Clouds/Silver Valkerie/", "res://Enemies/Sky/Clouds/Silver_Valkerie/"),
    @("res://battle_scene.tscn", "res://Battle/battle_scene.tscn"),
    @("res://battle_scene.gd", "res://Battle/battle_scene.gd"),
    @("res://tests/", "res://_test/")
)
$toBin = New-Object System.Collections.Generic.List[string]
foreach ($rel in @("build/Godmaker.exe",
        "Nemesis/Sea/Depth/Kraken/Kraken_temporary.jfif",
        "Nemesis/Sky/Phoenix/Gemini_Generated_Image_x5d4vux5d4vux5d4.jfif",
        "Nemesis/Sea/Islands/Yamatano Orochi/Yamatano_orochi_temporary.jfif",
        "Nemesis/Civilization/Castle/King_Arthur/King_Arthur.jfif",
        "Nemesis/Civilization/Desert/Anubis/Anubis.jfif")) { $toBin.Add($rel) }
foreach ($v in @("", "_v2", "_v3", "_v4", "_v5")) {
    $toBin.Add("Nemesis/Sea/Depth/Kraken/Kraken_edited$v.png"); $toBin.Add("Nemesis/Sea/Depth/Kraken/Kraken_edited$v.png.import")
}
# Копии фонов в папке масок: удаляются только если файл совпадает с оригиналом байт в байт.
$maskDir = P "Mission_choice_background - White"
if (Test-Path -LiteralPath $maskDir) {
    foreach ($f in Get-ChildItem -LiteralPath $maskDir -Filter "*_mission_choice_background.png") {
        $orig = Join-Path (P "Mission_choice_background") $f.Name
        if ((Test-Path -LiteralPath $orig) -and ((Get-FileHash -LiteralPath $orig).Hash -eq (Get-FileHash -LiteralPath $f.FullName).Hash)) {
            $toBin.Add("Mission_choice_background - White/" + $f.Name); $toBin.Add("Mission_choice_background - White/" + $f.Name + ".import")
        }
    }
}
$outside = @(
    @("Godot_v4.6.3-stable_win64.exe", "Godot/Godot_v4.6.3-stable_win64.exe"),
    @("Godot_v4.6.3-stable_win64_console.exe", "Godot/Godot_v4.6.3-stable_win64_console.exe"),
    @("Sounds/Curse of Strahd RUS.pdf", "Godmaker_extra/Curse of Strahd RUS.pdf")
)
$noExt = @("Nemesis/Civilization/Arena/Heraclus/Heraclus", "Nemesis/Dungeon/Tunnels/Dvalin/Dvalin", "Nemesis/Sky/Atlantus/Atlantus")

# Проверка: не займём ли чужое место.
foreach ($m in $folderMoves + $fileMoves) {
    if ((Test-Path -LiteralPath (P $m[0])) -and (Test-Path -LiteralPath (P $m[1]))) { Write-Host "Уже существует: $($m[1]) — остановка, ничего не изменено."; exit 1 }
}
if (Test-Path -LiteralPath (P "tests")) {
    foreach ($f in Get-ChildItem -LiteralPath (P "tests") -File) {
        if (Test-Path -LiteralPath (Join-Path (P "_test") $f.Name)) { Write-Host "В _test уже есть $($f.Name) — остановка."; exit 1 }
    }
}

Write-Host "=== План (проект: $Root) ==="
foreach ($m in $folderMoves + $fileMoves) { if (Test-Path -LiteralPath (P $m[0])) { Write-Host "  переименовать: $($m[0]) -> $($m[1])" } }
if (Test-Path -LiteralPath (P "tests")) { Write-Host "  перенести tests/* -> _test/" }
foreach ($m in $outside) { if (Test-Path -LiteralPath (P $m[0])) { Write-Host "  вынести из проекта: $($m[0]) -> ..\$($m[1])" } }
foreach ($r in $noExt) { if (Test-Path -LiteralPath (P $r)) { Write-Host "  добавить расширение: $r" } }
foreach ($r in $toBin) { if (Test-Path -LiteralPath (P $r)) { Write-Host "  в Корзину: $r" } }
if (-not $Yes) {
    $ans = Read-Host "Выполнить? (y/n)"
    if ($ans -ne "y" -and $ans -ne "Y" -and $ans -ne "д" -and $ans -ne "Д") { Write-Host "Отменено."; exit 0 }
}

function Send-ToBin([string]$full) {
    if ($IsWin -and -not $NoRecycleBin) {
        Add-Type -AssemblyName Microsoft.VisualBasic
        [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($full, "OnlyErrorDialogs", "SendToRecycleBin")
    } else { Remove-Item -LiteralPath $full -Force }
}

# 1) Корзина (до переименований — пути в списке старые).
foreach ($r in $toBin) { $full = P $r; if (Test-Path -LiteralPath $full) { Send-ToBin $full; Log "в Корзину: $r" } }

# 2) Файлы без расширения -> по содержимому .png/.jpg
foreach ($r in $noExt) {
    $full = P $r
    if (-not (Test-Path -LiteralPath $full)) { continue }
    $b = [System.IO.File]::ReadAllBytes($full)
    $ext = ".png"
    if ($b.Length -ge 2 -and $b[0] -eq 0xFF -and $b[1] -eq 0xD8) { $ext = ".jpg" }
    if (Test-Path -LiteralPath ($full + $ext)) { Log "пропущено (уже есть $r$ext)"; continue }
    Move-Item -LiteralPath $full -Destination ($full + $ext); Log "переименовано: $r -> $r$ext"
}

# 3) Переименования файлов и папок
foreach ($m in $fileMoves + $folderMoves) {
    $src = P $m[0]; $dst = P $m[1]
    if (-not (Test-Path -LiteralPath $src)) { Log "нет (пропущено): $($m[0])"; continue }
    $dstDir = Split-Path -Parent $dst
    if (-not (Test-Path -LiteralPath $dstDir)) { New-Item -ItemType Directory -Path $dstDir | Out-Null }
    Move-Item -LiteralPath $src -Destination $dst
    Log "переименовано: $($m[0]) -> $($m[1])"
}
# Kraken.png: тот же файл, что был «Kraken» — старый .import (если был) больше не нужен.
if (Test-Path -LiteralPath (P "tests")) {
    foreach ($f in Get-ChildItem -LiteralPath (P "tests") -File) { Move-Item -LiteralPath $f.FullName -Destination (Join-Path (P "_test") $f.Name); Log "перенесено: tests/$($f.Name) -> _test/" }
    if (-not (Get-ChildItem -LiteralPath (P "tests") -Force)) { Remove-Item -LiteralPath (P "tests"); Log "удалена пустая папка tests" }
}

# 4) Вынести крупное из проекта
foreach ($m in $outside) {
    $src = P $m[0]
    if (-not (Test-Path -LiteralPath $src)) { continue }
    $dst = Join-Path $Parent $m[1]
    $dstDir = Split-Path -Parent $dst
    if (-not (Test-Path -LiteralPath $dstDir)) { New-Item -ItemType Directory -Path $dstDir | Out-Null }
    if (Test-Path -LiteralPath $dst) { Send-ToBin $src; Log "уже лежит в ..\$($m[1]); копия из проекта — в Корзину" }
    else { Move-Item -LiteralPath $src -Destination $dst; Log "вынесено: $($m[0]) -> ..\$($m[1])" }
}
$bat = P "Godmaker.bat"
if (Test-Path -LiteralPath $bat) {
    $t = [System.IO.File]::ReadAllText($bat)
    $t2 = $t.Replace('"Godot_v4.6.3-stable_win64_console.exe"', '"..\Godot\Godot_v4.6.3-stable_win64_console.exe"').Replace('"Godot_v4.6.3-stable_win64.exe"', '"..\Godot\Godot_v4.6.3-stable_win64.exe"')
    if ($t2 -ne $t) { [System.IO.File]::WriteAllText($bat, $t2, (New-Object System.Text.UTF8Encoding $false)); Log "Godmaker.bat: путь к Godot -> ..\Godot\" }
}

# 5) Пути внутри файлов проекта
$utf8 = New-Object System.Text.UTF8Encoding $false
$exts = @(".gd", ".tscn", ".tres", ".godot", ".cfg", ".import", ".md", ".txt", ".csv", ".json")
$skipDirs = @(".godot", ".git", "build", "Trailer_Editable", "Trailer_RU")
$changed = 0
Get-ChildItem -LiteralPath $Root -Recurse -File | Where-Object {
    $rel = $_.FullName.Substring($Root.Length).TrimStart('\', '/')
    $top = ($rel -split '[\\/]')[0]
    ($exts -contains $_.Extension.ToLower()) -and -not ($skipDirs -contains $top) -and ($_.Name -ne "review_18_19_cleanup.ps1")
} | ForEach-Object {
    $text = [System.IO.File]::ReadAllText($_.FullName, $utf8)
    $new = $text
    foreach ($r in $replacements) { $new = $new.Replace($r[0], $r[1]) }
    if ($new -ne $text) { [System.IO.File]::WriteAllText($_.FullName, $new, $utf8); $changed++; Log ("пути обновлены: " + $_.FullName.Substring($Root.Length).TrimStart('\', '/')) }
}
Log "Файлов с обновлёнными путями: $changed"
$logPath = P "Tools/review_18_19_cleanup_log.txt"
[System.IO.File]::WriteAllLines($logPath, $log, $utf8)
Write-Host "Готово. Журнал: $logPath"
if (-not $Yes) { Read-Host "Enter — закрыть" | Out-Null }
