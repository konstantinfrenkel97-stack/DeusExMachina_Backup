#!/bin/bash
# Сквозная проверка real_flow_test на реальных данных, разбитая на N параллельных процессов
# (по умолчанию — по числу ядер). Каждый процесс берёт каждую N-ю сцену.
#   GODOT=/путь/к/godot Tools/run_real_flow.sh [N] [доп. аргументы теста, напр. --only=Arena]
# Логи: /tmp/real_flow_<i>.log. Код возврата — 0, только если все процессы без FAIL.
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
N="${1:-$(nproc)}"; shift || true
pids=()
for ((i = 0; i < N; i++)); do
  xvfb-run -a "$GODOT" --path . res://_test/real_flow_test.tscn -- --shard=$i/$N "$@" > /tmp/real_flow_$i.log 2>&1 &
  pids+=($!)
done
rc=0
for ((i = 0; i < N; i++)); do
  wait "${pids[$i]}" || rc=1
  grep -a "^REAL FLOW" /tmp/real_flow_$i.log || { echo "процесс $i: нет итоговой строки"; rc=1; }
  grep -a "^FAIL" /tmp/real_flow_$i.log | head -20
done
exit $rc
