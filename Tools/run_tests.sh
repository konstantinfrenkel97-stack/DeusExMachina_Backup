#!/bin/sh
# Код-ревью п.20: прогон всех тестов одной командой (Linux, без экрана — через xvfb).
# GODOT=путь/к/godot  Tools/run_tests.sh [--full] [--only=имя]
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-godot}"
"$GODOT" --headless --path . --import >/dev/null 2>&1
exec xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" --headless --path . res://_test/run_all_tests.tscn -- --render=opengl3 "$@"
