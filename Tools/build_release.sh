#!/usr/bin/env bash
# Сборка для Windows: build/Godmaker/ — Godmaker.exe, Godmaker.pck, Godmaker_sounds.pck,
# Godot_LICENSE.txt. Номер сборки (коммит, дата) вписывает сам экспорт (addons/build_info).
# Затем — проверка собранной игры (BuildSelfCheck) на шаблоне Linux с теми же пакетами.
# Использование: GODOT=/путь/к/godot Tools/build_release.sh
set -euo pipefail
cd "$(dirname "$0")/.."
G="${GODOT:?укажите GODOT=путь к редактору Godot 4.6}"
OUT=build/Godmaker
mkdir -p "$OUT"
"$G" --headless --path . --export-release "Windows Desktop" "$OUT/Godmaker.exe"
"$G" --headless --path . --export-pack "Windows Sounds Pack" "$OUT/Godmaker_sounds.pck"
cp Licenses/Godot_LICENSE.txt "$OUT/"
# Проверка собранной игры: шаблон Linux, переименованный в Godmaker, рядом с теми же .pck.
TPL="${LINUX_TEMPLATE:-$HOME/.local/share/godot/export_templates/4.6.3.stable/linux_release.x86_64}"
if [ -f "$TPL" ]; then
	cp "$TPL" "$OUT/Godmaker"; chmod +x "$OUT/Godmaker"
	"$OUT/Godmaker" --headless -- --self-check
	rm -f "$OUT/Godmaker"
fi
