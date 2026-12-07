#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Бот баланса режима «Битва».

Запускает НАСТОЯЩИЕ бои игры (Godot headless + Tools/balance_bot/balance_bot.tscn) в несколько
процессов, перебирает составы и расстановки богов против эффективных построений врагов,
находит лучшие варианты и строит отчёт (HTML + Markdown + CSV).

Построения врагов (правила):
  - отряд — из врагов одной локации, повторы разрешены, большой враг занимает 2 клетки;
  - если в отряде нет врага с опасностью (danger_level) 5+, клетки заполнены целиком (4);
    с опасным врагом отряд может быть и меньше (одиночка, пара…);
  - каждый враг стоит там, где он эффективнее всего (позиции измеряются в боях — этап calibrate);
  - противниками служат самые эффективные построения каждой локации (этап formations).

Этапы прогона:
  1. train      — бот учится тактике на построениях по правилам;
  2. calibrate  — враги в случайных расстановках: на какой позиции каждый враг полезнее всего;
  3. formations — все допустимые составы врагов в лучшей расстановке; отбираются самые эффективные;
  4. tune       — дообучение тактики против эффективных построений;
  5. explore    — случайные составы и расстановки богов: статистика по богам, позициям, парам, локациям,
                  врагам, способностям; плюс сравнение со «случайным» игроком;
  6. search     — отбор лучших четвёрок из всех сочетаний богов (successive halving);
  7. orders     — перебор всех 24 расстановок для лучших четвёрок;
  8. per_god    — лучшие составы с каждым богом (чтобы проверить не только общий топ);
  9. final      — контрольная проверка лучших команд на свежих противниках по всем локациям;
  и отчёт — report.html / report.md / data/*.csv в папке прогона.

Примеры (из корня проекта):
    python Tools/balance_bot/balance_bot.py run                       # стандартный прогон
    python Tools/balance_bot/balance_bot.py run --preset quick        # быстрый
    python Tools/balance_bot/balance_bot.py run --preset deep         # подробный
    python Tools/balance_bot/balance_bot.py run --locations arena,hell --workers 4
    python Tools/balance_bot/balance_bot.py report Tools/balance_bot/runs/<папка>   # пересобрать отчёт
"""

from __future__ import annotations

import argparse
import datetime as dt
import gzip
import itertools
import json
import math
import os
import random
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[1]
DEFAULT_GODOT = PROJECT / "Godot_v4.6.3-stable_win64_console.exe"
SCENE = "res://Tools/balance_bot/balance_bot.tscn"
RUNS_DIR = HERE / "runs"

# Объём прогона.
#   formations_sh — прогон отрядов врагов: [(доля оставляемых в локации или None = все, боёв на отряд)];
#   sh            — отбор составов богов: [(сколько оставить или None = все, боёв на состав)].
PRESETS = {
    "smoke": dict(train_iters=1, train_per_worker=10, calibrate=150, formations_sh=[(None, 1)],
                  tune_iters=1, tune_per_worker=10, explore=120, random_compare=60,
                  sh=[(None, 1), (20, 3)], orders_top=1, orders_battles=3, per_god_comps=1, per_god_battles=4, ablation_battles=6,
                  final_top=2, final_per_tier=1),
    "quick": dict(train_iters=3, train_per_worker=60, calibrate=2500, formations_sh=[(None, 2)],
                  tune_iters=1, tune_per_worker=60, explore=1500, random_compare=600,
                  sh=[(None, 1), (150, 6), (30, 20), (8, 60)], orders_top=3, orders_battles=15,
                  per_god_comps=2, per_god_battles=20, ablation_battles=60, final_top=4, final_per_tier=4),
    "standard": dict(train_iters=4, train_per_worker=100, calibrate=6000, formations_sh=[(None, 5)],
                     tune_iters=2, tune_per_worker=100, explore=4000, random_compare=1500,
                     sh=[(None, 3), (300, 10), (80, 30), (16, 100)], orders_top=5, orders_battles=40,
                     per_god_comps=2, per_god_battles=60, ablation_battles=150, final_top=6, final_per_tier=9),
    "deep": dict(train_iters=6, train_per_worker=150, calibrate=15000, formations_sh=[(None, 12)],
                 tune_iters=3, tune_per_worker=150, explore=10000, random_compare=3000,
                 sh=[(None, 6), (400, 20), (100, 60), (24, 200)], orders_top=8, orders_battles=80,
                 per_god_comps=3, per_god_battles=150, ablation_battles=400, final_top=8, final_per_tier=22),
}

EVAL_TEMPERATURE = 0.3
TRAIN_TEMPERATURE_START = 1.0
TRAIN_TEMPERATURE_END = 0.6
TRAIN_LR = 0.05
PRIOR_STRENGTH = 3.0      # сколько «виртуальных боёв» весит модельная оценка состава богов при отборе
STRONG_DANGER = 5         # враг с такой опасностью и выше может идти не полным отрядом
MAX_NEMESES = 1           # немезисов (is_nemesis) в отряде — не больше одного
MAX_COPIES_BY_NAME = {"Сатир": 1, "Жрец Анубиса": 1}  # враги, которых в отряде не больше N
POSITION_PRIOR_W = 0.02   # вес «позиции по способностям» — только чтобы развести равные по боям варианты
# Уровни сложности энкаунтеров: в каждой локации отряды упорядочены по силе (сумма сил врагов) и делятся
# по процентилям. Не на трети: слабейшие ~60% отрядов боги выигрывают почти всегда (97–100%), сложность
# резко растёт только в верхней пятой части — поэтому «сложные» — это сильнейшие 15%.
TIERS = ("easy", "medium", "hard")
TIER_NAMES = {"easy": "лёгкие", "medium": "средние", "hard": "сложные"}
TIER_BOUNDS = {"easy": (0.0, 0.50), "medium": (0.50, 0.85), "hard": (0.85, 1.0)}


# ══════════════════════════════════════════════════════════════
#  Каталог
# ══════════════════════════════════════════════════════════════

class Catalog:
    def __init__(self, data: dict, locations: list[str] | None = None, gods: list[str] | None = None):
        self.raw = data
        self.gods = {g["path"]: g for g in data["gods"]}
        if gods:
            wanted = {x.strip().lower() for x in gods}
            self.gods = {p: g for p, g in self.gods.items()
                         if g["name"].lower() in wanted or Path(p).stem.lower() in wanted}
        self.locations = {l["id"]: l for l in data["locations"]}
        self.active_locations = [l for l in self.locations if not locations or l in locations]
        if not self.active_locations:
            raise SystemExit("Нет ни одной локации из --locations: " + ", ".join(locations or []))
        self.god_paths = sorted(self.gods)
        self.enemies: dict[str, dict] = {}
        # Враги, из которых строятся отряды: без способностей (Валун — призыв) в отряд не ставим.
        self.enemy_pool: dict[str, list[str]] = {}
        for loc_id, loc in self.locations.items():
            for e in loc["enemies"]:
                self.enemies[e["path"]] = dict(e, location=loc_id)
            self.enemy_pool[loc_id] = sorted(e["path"] for e in loc["enemies"] if e["abilities"])

    def god_name(self, path: str) -> str:
        return self.gods.get(path, {}).get("name", Path(path).stem)

    def enemy_name(self, path: str) -> str:
        return self.enemies.get(path, {}).get("name", Path(path).stem)

    def slots(self, enemy: str) -> int:
        return 2 if self.enemies[enemy]["is_large"] else 1

    def strong(self, enemy: str) -> bool:
        return self.enemies[enemy]["danger_level"] >= STRONG_DANGER


def heuristic_order(team: tuple[str, ...] | list[str], cat: Catalog) -> list[str]:
    """Расстановка богов «как сделал бы игрок»: приоритетные позиции бога, доступность его
    способностей с позиции, при равенстве — кто толще, тот впереди."""
    best, best_score = list(team), -1e9
    for perm in itertools.permutations(team):
        score = 0.0
        for pos, path in enumerate(perm):
            g = cat.gods[path]
            if pos + 1 in g.get("priority_positions", []):
                score += 3.0
            usable = 0
            for ab in g["abilities"]:
                uf = ab.get("usable_from") or []
                if not ab["ultimate"] and (pos >= len(uf) or uf[pos]):
                    usable += 1
            score += 0.5 * usable
            score += (3 - pos) * g["max_hp"] * (1 + g["armor"] / 100.0) / 2000.0
        if score > best_score:
            best, best_score = list(perm), score
    return best


# ══════════════════════════════════════════════════════════════
#  Построения врагов
# ══════════════════════════════════════════════════════════════

def enemy_compositions(cat: Catalog, loc_id: str) -> list[tuple[str, ...]]:
    """Все допустимые составы отряда локации (мультимножества врагов): ≤ 4 клеток; без врага
    опасности 5+ — ровно 4 клетки (полный отряд); немезис — не больше одного; враги из
    MAX_COPIES_BY_NAME — не больше указанного числа копий."""
    pool = cat.enemy_pool[loc_id]
    out = []
    for k in range(1, 5):
        for comp in itertools.combinations_with_replacement(pool, k):
            slots = sum(cat.slots(e) for e in comp)
            if slots > 4:
                continue
            if not any(cat.strong(e) for e in comp) and slots != 4:
                continue
            if sum(1 for e in comp if cat.enemies[e].get("is_nemesis")) > MAX_NEMESES:
                continue
            if any(comp.count(e) > MAX_COPIES_BY_NAME.get(cat.enemy_name(e), 4) for e in set(comp)):
                continue
            out.append(comp)
    return out


def layout(order, cat: Catalog) -> list[str]:
    """Порядок врагов спереди назад → 4 клетки (после большого — пустая, хвост пустой)."""
    slots: list[str] = []
    for e in order:
        slots.append(e)
        if cat.enemies[e]["is_large"]:
            slots.append("")
    return (slots + ["", "", "", ""])[:4]


def start_positions(order, cat: Catalog) -> list[int]:
    pos, out = 0, []
    for e in order:
        out.append(pos)
        pos += cat.slots(e)
    return out


def ability_position_score(enemy: dict, pos: int) -> float:
    """Доля «силы» способностей врага, доступной с позиции (урон, а утилити — с весом 0.3)."""
    total = usable = 0.0
    for ab in enemy["abilities"]:
        w = max(float(ab.get("damage_modifier", 0.0)), 0.3)
        total += w
        uf = ab.get("usable_from") or []
        if pos >= len(uf) or uf[pos]:
            usable += w
    return usable / total if total > 0 else 0.0


class PositionModel:
    """Насколько враг эффективен на каждой стартовой позиции. Оценивается по боям со случайными
    расстановками (этап calibrate) гребневой регрессией: успех врагов ≈ сила богов + локация +
    Σ (сила врага + поправка за его позицию). Поправка (delta) — то, что выбирает расстановку."""

    def __init__(self, cat: Catalog):
        self.cat = cat
        self.delta: dict[tuple[str, int], float] = {}
        self.n: dict[tuple[str, int], int] = {}
        self.alpha: dict[str, float] = {}

    def score(self, enemy: str, pos: int) -> float:
        return self.delta.get((enemy, pos), 0.0) + POSITION_PRIOR_W * ability_position_score(self.cat.enemies[enemy], pos)

    def place(self, comp) -> list[str]:
        best, best_score = None, -1e9
        for order in sorted(set(itertools.permutations(comp))):
            s = sum(self.score(e, p) for e, p in zip(order, start_positions(order, self.cat)))
            if s > best_score + 1e-12:
                best, best_score = order, s
        return layout(best, self.cat)

    def fit(self, results: list[dict]) -> None:
        import numpy as np
        rows = [r for r in results if valid(r)]
        if not rows:
            return
        gods = self.cat.god_paths
        locs = list(self.cat.locations)
        enemies = sorted({u["path"] for r in rows for u in r["units"] if u.get("enemy") and not u.get("summon")})
        cells = sorted({(u["path"], int(u["pos"])) for r in rows for u in r["units"] if u.get("enemy") and not u.get("summon")})
        cell_offset = len(gods) + len(locs) + len(enemies)
        gi = {g: i for i, g in enumerate(gods)}
        li = {l: len(gods) + i for i, l in enumerate(locs)}
        ai = {e: len(gods) + len(locs) + i for i, e in enumerate(enemies)}
        ci = {c: cell_offset + i for i, c in enumerate(cells)}
        X = np.zeros((len(rows), cell_offset + len(cells)))
        y = np.zeros(len(rows))
        for row, r in enumerate(rows):
            for p in r["team"]:
                if p in gi:
                    X[row, gi[p]] = 1.0
            X[row, li[r["location"]]] = 1.0
            for u in r["units"]:
                if u.get("enemy") and not u.get("summon"):
                    X[row, ai[u["path"]]] += 1.0
                    X[row, ci[(u["path"], int(u["pos"]))]] += 1.0
            y[row] = -reward_of(r)  # успех врагов
        lam = np.concatenate([np.full(len(gods), 1.0), np.full(len(locs), 1.0),
                              np.full(len(enemies), 2.0), np.full(len(cells), 15.0)])
        coef = np.linalg.solve(X.T @ X + np.diag(lam), X.T @ (y - y.mean()))
        self.alpha = {e: float(coef[i]) for e, i in ai.items()}
        self.delta = {c: float(coef[i]) for c, i in ci.items()}
        counts = X[:, cell_offset:].sum(axis=0)
        self.n = {c: int(counts[i - cell_offset]) for c, i in ci.items()}

    def to_json(self) -> dict:
        out = {}
        for e in sorted({c[0] for c in self.delta} | set(self.alpha)):
            out[e] = {"alpha": self.alpha.get(e, 0.0),
                      "delta": {str(p): self.delta.get((e, p), 0.0) for p in range(4) if (e, p) in self.delta},
                      "n": {str(p): self.n.get((e, p), 0) for p in range(4) if (e, p) in self.n},
                      "ability_score": {str(p): ability_position_score(self.cat.enemies[e], p) for p in range(4)}}
        return out


class FormationPool:
    """Энкаунтеры каждой локации по уровням сложности — из них берутся противники."""

    def __init__(self):
        self.by_loc: dict[str, dict[str, list[dict]]] = {}

    def pick(self, rng: random.Random, loc: str, tier: str) -> list[str]:
        return list(rng.choice(self.by_loc[loc][tier])["slots"])


def fit_enemy_strength(results: list[dict], cat: Catalog) -> dict[str, float]:
    """Сила врага: на сколько один такой враг в отряде повышает «успех» врагов (−награда богов),
    гребневая регрессия с поправкой на богов и локацию. Сила отряда = сумма сил его врагов."""
    import numpy as np
    rows = [r for r in results if valid(r)]
    gods = cat.god_paths
    locs = sorted({r["location"] for r in rows})
    enemies = sorted({e for r in rows for e in r["enemies"] if e})
    gi = {g: i for i, g in enumerate(gods)}
    li = {l: len(gods) + i for i, l in enumerate(locs)}
    ei = {e: len(gods) + len(locs) + i for i, e in enumerate(enemies)}
    X = np.zeros((len(rows), len(gods) + len(locs) + len(enemies)))
    y = np.zeros(len(rows))
    for row, r in enumerate(rows):
        for p in r["team"]:
            if p in gi:
                X[row, gi[p]] = 1.0
        X[row, li[r["location"]]] = 1.0
        for e in r["enemies"]:
            if e:
                X[row, ei[e]] += 1.0
        y[row] = -reward_of(r)
    lam = np.concatenate([np.full(len(gods), 1.0), np.full(len(locs), 1.0), np.full(len(enemies), 0.5)])
    coef = np.linalg.solve(X.T @ X + np.diag(lam), X.T @ (y - y.mean()))
    return {e: float(coef[i]) for e, i in ei.items()}


# ══════════════════════════════════════════════════════════════
#  Генерация боёв
# ══════════════════════════════════════════════════════════════

class BattleFactory:
    def __init__(self, cat: Catalog, seed: int):
        self.cat = cat
        self.rng = random.Random(seed)
        self.next_id = 1
        self.comps = {l: enemy_compositions(cat, l) for l in cat.active_locations}
        self.positions = PositionModel(cat)
        self.pool: FormationPool | None = None

    def opponent(self, location: str | None = None, mode: str = "pool", tier: str | None = None) -> dict:
        """mode: pool — энкаунтер нужного уровня (по умолчанию уровень случайный, поровну);
        rules — случайный допустимый состав в лучшей (по текущей модели) расстановке;
        random_place — случайный состав в случайной расстановке."""
        loc = location or self.rng.choice(self.cat.active_locations)
        if mode == "pool" and self.pool is not None:
            tier = tier or self.rng.choice(TIERS)
            return {"location": loc, "enemies": self.pool.pick(self.rng, loc, tier), "tier": tier}
        comp = self.rng.choice(self.comps[loc])
        if mode == "random_place":
            order = list(comp)
            self.rng.shuffle(order)
            slots = layout(order, self.cat)
        else:
            slots = self.positions.place(comp)
        return {"location": loc, "enemies": slots}

    def opponent_pool(self, n: int) -> list[dict]:
        """n противников, равномерно по локациям и уровням сложности (общие для всех сравниваемых
        команд — «общие случайные числа» убирают шум от того, кому какие враги достались)."""
        combos: list[tuple[str, str]] = []
        while len(combos) < n:
            block = [(l, t) for l in self.cat.active_locations for t in TIERS]
            self.rng.shuffle(block)
            combos.extend(block)
        return [self.opponent(l, tier=t) for l, t in combos[:n]]

    def battle(self, team: list[str], opp: dict, tag: str, **extra) -> dict:
        b = {"id": self.next_id, "team": list(team), "enemies": opp["enemies"], "location": opp["location"], "tag": tag}
        if opp.get("tier"):
            b["tier"] = opp["tier"]
        b.update(extra)
        self.next_id += 1
        return b

    def random_team(self) -> list[str]:
        return self.rng.sample(self.cat.god_paths, 4)


# ══════════════════════════════════════════════════════════════
#  Запуск воркеров Godot
# ══════════════════════════════════════════════════════════════

class Runner:
    def __init__(self, run_dir: Path, workers: int, godot: Path, max_rounds: int):
        self.run_dir = run_dir
        self.workers = max(1, workers)
        self.godot = godot
        self.max_rounds = max_rounds
        self.stage_times: dict[str, float] = {}

    def catalog(self) -> dict:
        out = self.run_dir / "catalog.json"
        log = self.run_dir / "logs" / "catalog.txt"
        with open(log, "w", encoding="utf-8", errors="replace") as lf:
            code = subprocess.call(self._cmd(f"--catalog={out}"), stdout=lf, stderr=subprocess.STDOUT, cwd=PROJECT)
        if code != 0 or not out.exists():
            raise SystemExit(f"Godot не смог выгрузить каталог (код {code}), см. {log}")
        return json.loads(out.read_text(encoding="utf-8"))

    def _cmd(self, *user_args: str) -> list[str]:
        return [str(self.godot), "--headless", "--path", str(PROJECT), SCENE, "--", *user_args]

    def run_stage(self, name: str, battles: list[dict], *, mode: str = "learned", learn: bool = False,
                  temperature: float = EVAL_TEMPERATURE, policy_in: Path | None = None,
                  policy_out: Path | None = None, lr: float = TRAIN_LR, log_battles: int = 0,
                  kind: str = "battles", extra: dict | None = None) -> list[dict]:
        """kind="missions" — элементы списка не бои, а прохождения миссий (см. cmd_missions)."""
        unit = "миссий" if kind == "missions" else "боёв"
        if not battles:
            return []
        stage_dir = self.run_dir / "stages" / name
        stage_dir.mkdir(parents=True, exist_ok=True)
        (stage_dir / "battle_logs").mkdir(exist_ok=True)
        n_workers = min(self.workers, len(battles))
        chunks = [battles[i::n_workers] for i in range(n_workers)]
        procs, outs, pol_outs, logs = [], [], [], []
        t0 = time.time()
        for i, chunk in enumerate(chunks):
            job = stage_dir / f"job_{i}.json"
            out = stage_dir / f"results_{i}.jsonl"
            pol = stage_dir / f"policy_{i}.json" if learn else None
            job.write_text(json.dumps({
                "kind": kind, "mode": mode, "learn": learn, "temperature": temperature, "lr": lr,
                "max_rounds": self.max_rounds, "spells": True,
                "policy_in": str(policy_in) if policy_in else "",
                "policy_out": str(pol) if pol else "",
                "log_battles": log_battles if i == 0 else 0,
                "log_dir": str(stage_dir / "battle_logs"),
                "battles": chunk,
                **(extra or {}),
            }, ensure_ascii=False), encoding="utf-8")
            log_path = self.run_dir / "logs" / f"{name}_worker{i}.txt"
            lf = open(log_path, "w", encoding="utf-8", errors="replace")
            procs.append((subprocess.Popen(self._cmd(f"--job={job}", f"--out={out}"), stdout=lf,
                                           stderr=subprocess.STDOUT, cwd=PROJECT), lf))
            outs.append(out)
            pol_outs.append(pol)
            logs.append(log_path)
        total = len(battles)
        last_print = 0.0
        while True:
            alive = sum(1 for p, _ in procs if p.poll() is None)
            done = sum(_count_lines(o) for o in outs)
            now = time.time()
            if now - last_print > 1.0 or alive == 0:
                el = now - t0
                rate = done / el if el > 0 else 0.0
                eta = (total - done) / rate if rate > 0 else 0.0
                _status(f"  [{name}] {done}/{total} {unit} · {rate:.1f} {unit}/с · осталось ~{_fmt_time(eta)}")
                last_print = now
            if alive == 0:
                break
            time.sleep(0.3)
        print()
        for p, lf in procs:
            lf.close()
        results = []
        for o in outs:
            results.extend(_read_jsonl(o))
        missing = total - len(results)
        if missing > 0:
            bad = [str(l) for (p, _), l in zip(procs, logs) if p.returncode != 0]
            print(f"  ! {missing} {unit} не вернули результат (воркер упал?). Логи: {', '.join(bad) or logs[0]}")
        if learn and policy_out is not None:
            merge_policies([p for p in pol_outs if p and p.exists()], policy_out)
        # Сырые результаты сжимаем (в ~10 раз меньше), задания больше не нужны.
        for i, o in enumerate(outs):
            if o.exists():
                with open(o, "rb") as src, gzip.open(o.with_suffix(".jsonl.gz"), "wb") as dst:
                    dst.write(src.read())
                o.unlink()
            (stage_dir / f"job_{i}.json").unlink(missing_ok=True)
        for r in results:
            r["stage"] = name
        self.stage_times[name] = self.stage_times.get(name, 0.0) + (time.time() - t0)
        return results


def _count_lines(path: Path) -> int:
    try:
        with open(path, "rb") as f:
            return f.read().count(b"\n")
    except OSError:
        return 0


def _read_jsonl(path: Path) -> list[dict]:
    out = []
    if not path.exists():
        return out
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line:
                try:
                    out.append(json.loads(line))
                except json.JSONDecodeError:
                    pass
    return out


def _status(text: str) -> None:
    sys.stdout.write("\r" + text.ljust(100))
    sys.stdout.flush()


def _fmt_time(sec: float) -> str:
    sec = int(max(sec, 0))
    return f"{sec // 60}:{sec % 60:02d}"


def merge_policies(paths: list[Path], out: Path) -> None:
    """Веса, выученные воркерами параллельно, усредняются (все стартовали с одних и тех же)."""
    if not paths:
        return
    acc: dict[str, list[list[float]]] = {}
    baselines, episodes = [], 0
    for p in paths:
        d = json.loads(p.read_text(encoding="utf-8"))
        for k, w in d.get("weights", {}).items():
            acc.setdefault(k, []).append([float(x) for x in w])
        baselines.append(float(d.get("baseline", 0.0)))
        episodes = max(episodes, int(d.get("episodes", 0)))
    weights = {k: [sum(col) / len(col) for col in zip(*ws)] for k, ws in acc.items()}
    out.write_text(json.dumps({"weights": weights, "baseline": sum(baselines) / len(baselines),
                               "episodes": episodes * len(paths)}, ensure_ascii=False, indent=1), encoding="utf-8")


# ══════════════════════════════════════════════════════════════
#  Оценка
# ══════════════════════════════════════════════════════════════

def reward_of(r: dict) -> float:
    h, e = float(r.get("hero_hp_frac", 0)), float(r.get("enemy_hp_frac", 0))
    res = r.get("result")
    if res == "win":
        return 0.5 + 0.5 * h
    if res == "loss":
        return -0.5 - 0.5 * e
    if res == "timeout":
        return 0.5 * (h - e) - 0.25
    return 0.0


def valid(r: dict) -> bool:
    return r.get("result") in ("win", "loss", "timeout")


def fit_god_model(results: list[dict], gods: list[str]) -> tuple[float, dict[str, float]]:
    """Аддитивная модель «награда ≈ общая + Σ вклад бога» (гребневая регрессия) — априорная
    оценка состава, чтобы при малом числе боёв хороший состав не вылетел из-за невезения."""
    import numpy as np
    idx = {g: i for i, g in enumerate(gods)}
    rows, ys = [], []
    for r in results:
        if not valid(r):
            continue
        x = [0.0] * len(gods)
        for p in r["team"]:
            if p in idx:
                x[idx[p]] = 1.0
        rows.append(x)
        ys.append(reward_of(r))
    if not rows:
        return 0.0, {g: 0.0 for g in gods}
    X = np.array(rows)
    y = np.array(ys)
    mean = float(y.mean())
    coef = np.linalg.solve(X.T @ X + 5.0 * np.eye(len(gods)), X.T @ (y - mean))
    return mean, {g: float(coef[i]) for g, i in idx.items()}


def comp_key(team) -> tuple[str, ...]:
    return tuple(sorted(p for p in team if p))


class Stats:
    def __init__(self):
        self.n = 0
        self.wins = 0
        self.reward = 0.0

    def add(self, r: dict) -> None:
        if not valid(r):
            return
        self.n += 1
        self.wins += 1 if r["result"] == "win" else 0
        self.reward += reward_of(r)

    def score(self, prior: float, strength: float = PRIOR_STRENGTH) -> float:
        return (self.reward + strength * prior) / (self.n + strength)


# ══════════════════════════════════════════════════════════════
#  Прогон
# ══════════════════════════════════════════════════════════════

def train(runner: Runner, fac: BattleFactory, name: str, iters: int, per_worker: int, opp_mode: str,
          pol_in: Path | None, policy: Path, t_start: float, t_end: float) -> tuple[Path, list[dict]]:
    out = []
    for it in range(iters):
        frac = it / max(iters - 1, 1)
        temp = t_start + (t_end - t_start) * frac
        battles = []
        for _ in range(per_worker * runner.workers):
            team = fac.random_team()
            order = heuristic_order(team, fac.cat) if fac.rng.random() < 0.5 else team
            battles.append(fac.battle(order, fac.opponent(mode=opp_mode), name))
        res = runner.run_stage(f"{name}_{it + 1}", battles, learn=True, temperature=temp,
                               policy_in=pol_in, policy_out=policy)
        out.extend(res)
        pol_in = policy
        print(f"      итерация {it + 1}: победы богов {_wr(res):.1%} (T={temp:.2f})")
    return pol_in, out


def cmd_run(args) -> None:
    preset = dict(PRESETS[args.preset])
    godot = Path(args.godot) if args.godot else DEFAULT_GODOT
    if not godot.exists():
        raise SystemExit(f"Не найден Godot: {godot} (укажите --godot)")
    RUNS_DIR.mkdir(parents=True, exist_ok=True)
    # Godot не должен импортировать содержимое прогонов (CSV он считал бы переводами), git — хранить.
    (RUNS_DIR / ".gdignore").touch()
    if not (RUNS_DIR / ".gitignore").exists():
        (RUNS_DIR / ".gitignore").write_text("*\n!.gitignore\n!.gdignore\n", encoding="utf-8")
    stamp = dt.datetime.now().strftime("%Y-%m-%d_%H-%M-%S")
    run_dir = Path(args.out) if args.out else RUNS_DIR / f"{stamp}_{args.preset}"
    (run_dir / "logs").mkdir(parents=True, exist_ok=True)
    seed = args.seed if args.seed is not None else int(time.time()) % 1_000_000
    runner = Runner(run_dir, args.workers, godot, args.max_rounds)
    t_start = time.time()

    print(f"Бот баланса · пресет «{args.preset}» · воркеров: {runner.workers} · seed {seed}")
    print(f"Папка прогона: {run_dir}")
    print("[0/10] Каталог богов, локаций и врагов…")
    locs = [x.strip() for x in args.locations.split(",")] if args.locations else None
    gods_filter = [x.strip() for x in args.gods.split(",")] if args.gods else None
    cat = Catalog(runner.catalog(), locs, gods_filter)
    if len(cat.god_paths) < 4:
        raise SystemExit("Для отряда нужно хотя бы 4 бога (проверьте --gods).")
    fac = BattleFactory(cat, seed)
    n_forms = sum(len(c) for c in fac.comps.values())
    print(f"      богов: {len(cat.god_paths)}, локаций: {len(cat.active_locations)}, "
          f"сочетаний богов по 4: {math.comb(len(cat.god_paths), 4)}, допустимых отрядов врагов: {n_forms}")
    policy = run_dir / "policy.json"
    all_results: list[dict] = []

    # 1. Обучение тактике на построениях по правилам (расстановка — пока по способностям врагов)
    print(f"[1/10] Обучение тактики бота: {preset['train_iters']} итераций…")
    pol_in, res = train(runner, fac, "train", preset["train_iters"], preset["train_per_worker"], "rules",
                        None, policy, TRAIN_TEMPERATURE_START, TRAIN_TEMPERATURE_END)
    all_results.extend(res)

    # 2. Калибровка позиций врагов
    print(f"[2/10] Позиции врагов: {preset['calibrate']} боёв со случайными расстановками отрядов…")
    battles = [fac.battle(heuristic_order(fac.random_team(), cat), fac.opponent(mode="random_place"), "calibrate")
               for _ in range(preset["calibrate"])]
    res = runner.run_stage("calibrate", battles, policy_in=pol_in)
    all_results.extend(res)
    fac.positions.fit(res)
    (run_dir / "enemy_positions.json").write_text(json.dumps(fac.positions.to_json(), ensure_ascii=False, indent=1), encoding="utf-8")

    # 3. Энкаунтеры: все допустимые составы в лучшей расстановке → сила врагов → уровни сложности
    print(f"[3/10] Энкаунтеры: {n_forms} отрядов в лучшей расстановке → сила врагов → лёгкие/средние/сложные…")
    forms = {(l, c): {"loc": l, "comp": c, "slots": fac.positions.place(c), "stats": Stats()}
             for l, comps in fac.comps.items() for c in comps}
    survivors = list(forms)
    for rnd, (_keep, per_form) in enumerate(preset["formations_sh"]):
        battles = []
        for key in survivors:
            f = forms[key]
            for _ in range(per_form):
                battles.append(fac.battle(heuristic_order(fac.random_team(), cat),
                                          {"location": f["loc"], "enemies": f["slots"]}, f"formations_{rnd + 1}"))
        fac.rng.shuffle(battles)
        res = runner.run_stage(f"formations_{rnd + 1}", battles, policy_in=pol_in)
        all_results.extend(res)
        by_slots = {(forms[k]["loc"], tuple(forms[k]["slots"])): k for k in survivors}
        for r in res:
            k = by_slots.get((r["location"], tuple(r["enemies"])))
            if k is not None:
                forms[k]["stats"].add(r)
        print(f"      раунд {rnd + 1}: отрядов {len(survivors)} × {per_form} боёв")
    strength = fit_enemy_strength([r for r in all_results if r.get("stage", "").startswith("formations")], cat)
    (run_dir / "enemy_strength.json").write_text(json.dumps(strength, ensure_ascii=False, indent=1), encoding="utf-8")
    fac.pool = FormationPool()
    pool_dump = []
    for loc in cat.active_locations:
        keys = sorted((k for k in forms if k[0] == loc),
                      key=lambda k: sum(strength.get(e, 0.0) for e in forms[k]["comp"]))
        n = len(keys)
        bounds = {t: (round(lo * n), round(hi * n)) for t, (lo, hi) in TIER_BOUNDS.items()}
        fac.pool.by_loc[loc] = {}
        for tier, (lo, hi) in bounds.items():
            fac.pool.by_loc[loc][tier] = [{"slots": forms[k]["slots"]} for k in keys[lo:hi]]
            for i, k in enumerate(keys[lo:hi], start=lo):
                st = forms[k]["stats"]
                pool_dump.append({"location": loc, "tier": tier, "rank": i + 1, "slots": forms[k]["slots"],
                                  "strength": sum(strength.get(e, 0.0) for e in forms[k]["comp"]),
                                  "n": st.n, "hero_wins": st.wins, "enemy_score": -st.reward / max(st.n, 1)})
    (run_dir / "formations.json").write_text(json.dumps(pool_dump, ensure_ascii=False, indent=1), encoding="utf-8")
    print("      уровни по силе отряда (процентили в локации: 0–50 / 50–85 / 85–100): " +
          ", ".join(f"{TIER_NAMES[t]} — {sum(len(v[t]) for v in fac.pool.by_loc.values())}" for t in TIERS))

    # 4. Дообучение против энкаунтеров всех уровней
    print(f"[4/10] Дообучение тактики против энкаунтеров всех уровней: {preset['tune_iters']} итераций…")
    pol_in, res = train(runner, fac, "tune", preset["tune_iters"], preset["tune_per_worker"], "pool",
                        pol_in, policy, 0.6, 0.6)
    all_results.extend(res)

    # 5. Разведка + сравнение со случайным игроком
    print(f"[5/10] Разведка: {preset['explore']} боёв со случайными составами и расстановками богов…")
    explore = [fac.battle(fac.random_team(), fac.opponent(), "explore") for _ in range(preset["explore"])]
    res_explore = runner.run_stage("explore", explore, policy_in=pol_in, log_battles=5)
    all_results.extend(res_explore)
    cmp_battles = [dict(b, id=fac.next_id + i, tag="random_policy", twin=b["id"])
                   for i, b in enumerate(explore[:preset["random_compare"]])]
    fac.next_id += len(cmp_battles)
    all_results.extend(runner.run_stage("random_policy", cmp_battles, mode="random"))
    print(f"      победы обученного бота {_wr(res_explore):.1%}")

    # 6. Отбор составов богов
    comps = [tuple(c) for c in itertools.combinations(cat.god_paths, 4)]
    stats: dict[tuple, Stats] = {c: Stats() for c in comps}
    orders = {c: heuristic_order(c, cat) for c in comps}
    survivors_g = comps
    print(f"[6/10] Отбор составов богов: {len(comps)} сочетаний…")
    for rnd, (keep, per_comp) in enumerate(preset["sh"]):
        if keep is not None:
            prior = _god_prior(all_results, cat, survivors_g)
            survivors_g = sorted(survivors_g, key=lambda c: stats[c].score(prior[c]), reverse=True)[:keep]
        opps = None if rnd == 0 else fac.opponent_pool(per_comp)  # в 1-м раунде у каждого боя свои враги
        battles = []
        for c in survivors_g:
            for k in range(per_comp):
                battles.append(fac.battle(orders[c], opps[k] if opps else fac.opponent(), f"search_{rnd + 1}"))
        res = runner.run_stage(f"search_{rnd + 1}", battles, policy_in=pol_in)
        all_results.extend(res)
        for r in res:
            stats[comp_key(r["team"])].add(r)
        print(f"      раунд {rnd + 1}: составов {len(survivors_g)} × {per_comp} боёв")
    prior = _god_prior(all_results, cat, comps)
    ranked = sorted(comps, key=lambda c: stats[c].score(prior[c]), reverse=True)

    # 7. Перебор расстановок
    top = ranked[:preset["orders_top"]]
    print(f"[7/10] Расстановки: {len(top)} лучших составов × 24 порядка × {preset['orders_battles']} боёв…")
    opps = fac.opponent_pool(preset["orders_battles"])
    battles = [fac.battle(list(perm), opp, "orders") for c in top for perm in itertools.permutations(c) for opp in opps]
    res_orders = runner.run_stage("orders", battles, policy_in=pol_in)
    all_results.extend(res_orders)
    best_order = dict(orders)
    for c in top:
        by_perm: dict[tuple, Stats] = {}
        for r in res_orders:
            if comp_key(r["team"]) == c:
                by_perm.setdefault(tuple(r["team"]), Stats()).add(r)
        if by_perm:
            best_order[c] = list(max(by_perm, key=lambda p: by_perm[p].reward / max(by_perm[p].n, 1)))

    # 8. Лучшие составы с каждым богом
    final = ranked[:preset["final_top"]]
    per_god: list[tuple] = []
    for g in cat.god_paths:
        picked = [c for c in ranked if g in c and c not in final and c not in per_god][:preset["per_god_comps"]]
        per_god.extend(picked)
    print(f"[8/10] Лучшие составы с каждым богом: {len(per_god)} составов × {preset['per_god_battles']} боёв…")
    opps = fac.opponent_pool(preset["per_god_battles"])
    battles = [fac.battle(best_order[c], opp, "per_god") for c in per_god for opp in opps]
    all_results.extend(runner.run_stage("per_god", battles, policy_in=pol_in))

    # 9. Ценность способностей: те же бои с богом — обычные и с запретом одной его способности
    k_abl = preset["ablation_battles"]
    n_abl = sum(len(cat.gods[g]["abilities"]) + 1 for g in cat.god_paths) * k_abl
    print(f"[9/10] Ценность способностей: {len(cat.god_paths)} богов × (обычный бой + без каждой способности) × {k_abl} боёв = {n_abl}…")
    battles = []
    for g in cat.god_paths:
        others = [p for p in cat.god_paths if p != g]
        for k in range(k_abl):
            team = heuristic_order([g] + fac.rng.sample(others, 3), cat)
            opp = fac.opponent()
            pair = f"{g}#{k}"
            battles.append(fac.battle(team, opp, "ablation", abl_god=g, abl_ability="", abl_pair=pair))
            for ab in cat.gods[g]["abilities"]:
                battles.append(fac.battle(team, opp, "ablation", abl_god=g, abl_ability=ab["name"], abl_pair=pair,
                                          ban=[f"{g}|{ab['name']}"]))
    fac.rng.shuffle(battles)
    all_results.extend(runner.run_stage("ablation", battles, policy_in=pol_in))

    # 10. Финальная проверка
    n_loc = len(cat.active_locations)
    print(f"[10/10] Контрольная проверка: {len(final)} команд × {preset['final_per_tier'] * n_loc * len(TIERS)} боёв (все локации и уровни)…")
    opps = [fac.opponent(loc, tier=t) for loc in cat.active_locations for t in TIERS for _ in range(preset["final_per_tier"])]
    battles = [fac.battle(best_order[c], opp, "final") for c in final for opp in opps]
    all_results.extend(runner.run_stage("final", battles, policy_in=pol_in, log_battles=3))

    meta = {
        "preset": args.preset, "preset_params": preset, "seed": seed, "workers": runner.workers,
        "max_rounds": args.max_rounds, "locations": cat.active_locations, "gods": cat.god_paths,
        "opponents": "tiers", "tiers": TIER_NAMES, "tier_bounds": TIER_BOUNDS, "strong_danger": STRONG_DANGER, "formations_total": n_forms,
        "max_nemeses": MAX_NEMESES, "max_copies": MAX_COPIES_BY_NAME,
        "started": stamp, "duration_sec": time.time() - t_start, "stage_times": runner.stage_times,
        "eval_temperature": EVAL_TEMPERATURE, "battles_total": len(all_results),
        "search_ranking": [{"comp": list(c), "order": best_order[c], "n": stats[c].n,
                            "wins": stats[c].wins, "reward": stats[c].reward} for c in ranked[:50]],
    }
    (run_dir / "meta.json").write_text(json.dumps(meta, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"Боёв всего: {len(all_results)} за {_fmt_time(time.time() - t_start)}. Строю отчёт…")
    from balance_report import build_report
    report = build_report(run_dir)
    print(f"Готово: {report}")


# ══════════════════════════════════════════════════════════════
#  Миссии кампании: три уровня игрока
# ══════════════════════════════════════════════════════════════

# Уровни игрока (цели баланса — см. mission_report.py, MISSION_TARGETS):
#   squad   — random: 4 случайных бога; best: лучший состав с обязательным богом из прогона «Битвы»;
#   order   — random: случайная расстановка; heuristic: по приоритетным позициям; best: как в лучшем составе;
#   battle  — режим тактики бота (random — случайные способности, заклинания и цели) и температура softmax;
#   choices — random: любой доступный вариант; value: по ценности исходов (choice_temp 0 — всегда лучший,
#             > 0 — обычно лучший). Ценности уточняются по прохождениям этого же уровня (VALUE_ROUNDS).
MISSION_LEVELS = {
    "random": dict(name="случайный", squad="random", order="random", battle_mode="random", battle_temp=1.0,
                   choices="random", choice_temp=0.0),
    "effective": dict(name="эффективный", squad="random", order="heuristic", battle_mode="learned", battle_temp=1.0,
                      choices="value", choice_temp=0.08),
    "polished": dict(name="отточенный", squad="best", order="best", battle_mode="learned", battle_temp=0.3,
                     choices="value", choice_temp=0.0),
}
VALUE_ROUNDS = 2        # раунд 0 — случайные выборы, дальше — выборы по ценностям с разведкой
VALUE_EPSILON = 0.2     # доля случайных выборов в раундах уточнения
VALUE_PRIOR_N = 5       # сколько «виртуальных прохождений» весит прежняя оценка ценности


def latest_policy() -> Path | None:
    """Тактика из последнего прогона «Битвы» (policy.json), если он есть."""
    cands = [p for p in RUNS_DIR.glob("*/policy.json") if not p.parent.name.endswith("_missions")]
    return max(cands, key=lambda p: p.stat().st_mtime) if cands else None


def best_squads(battle_run: Path | None, cat: Catalog) -> dict[str, list[str]]:
    """Лучший состав (в лучшей расстановке) с каждым богом и лучший вообще ("") — из прогона «Битвы»."""
    out: dict[str, list[str]] = {}
    csv_path = battle_run / "data" / "best_team_per_god.csv" if battle_run else None
    if not csv_path or not csv_path.exists():
        return out
    import csv
    by_name = {g["name"]: p for p, g in cat.gods.items()}
    best_wr = -1.0
    with open(csv_path, encoding="utf-8-sig", newline="") as f:
        for row in csv.DictReader(f):
            team = [by_name.get(n.strip(), "") for n in row["Лучший состав (позиции 1→4)"].split("·")]
            god = by_name.get(row["Бог"].strip(), "")
            if not god or len(team) != 4 or "" in team:
                continue
            out[god] = team
            wr = float(row.get("Победы %") or 0)
            if wr > best_wr:
                best_wr, out[""] = wr, team
    return out


def estimate_choice_values(results: list[dict], prior: dict | None = None) -> tuple[dict, float]:
    """V(исход варианта) = доля успешных миссий среди прохождений, где этот исход случился (первый раз),
    со сглаживанием к прежней оценке. Ключ — как в balance_bot.gd::_pick_choice."""
    base = sum(1 for r in results if r.get("result") == "win") / max(len(results), 1)
    stats: dict[str, list[int]] = {}
    for r in results:
        win = 1 if r.get("result") == "win" else 0
        seen = set()
        for st in r.get("steps", []) or []:
            chk = st.get("check")
            branch = ("success" if chk.get("success") else "failure") if chk else "outcome"
            key = f"{r.get('mission', '')}|{st.get('si', -1)}|{st.get('scene', '')}|{st.get('choice', -1)}|{branch}"
            if key in seen:
                continue
            seen.add(key)
            acc = stats.setdefault(key, [0, 0])
            acc[0] += win
            acc[1] += 1
    values = dict(prior or {})
    for key, (w, n) in stats.items():
        p0 = values.get(key, base)
        values[key] = (w + VALUE_PRIOR_N * p0) / (n + VALUE_PRIOR_N)
    return values, base


def cmd_missions(args) -> None:
    godot = Path(args.godot) if args.godot else DEFAULT_GODOT
    if not godot.exists():
        raise SystemExit(f"Не найден Godot: {godot} (укажите --godot)")
    RUNS_DIR.mkdir(parents=True, exist_ok=True)
    (RUNS_DIR / ".gdignore").touch()
    if not (RUNS_DIR / ".gitignore").exists():
        (RUNS_DIR / ".gitignore").write_text("*\n!.gitignore\n!.gdignore\n", encoding="utf-8")
    stamp = dt.datetime.now().strftime("%Y-%m-%d_%H-%M-%S")
    run_dir = Path(args.out) if args.out else RUNS_DIR / f"{stamp}_missions"
    (run_dir / "logs").mkdir(parents=True, exist_ok=True)
    seed = args.seed if args.seed is not None else int(time.time()) % 1_000_000
    rng = random.Random(seed)
    runner = Runner(run_dir, args.workers, godot, args.max_rounds)
    t_start = time.time()
    levels = [x.strip() for x in args.levels.split(",") if x.strip()]
    for lv in levels:
        if lv not in MISSION_LEVELS:
            raise SystemExit(f"Неизвестный уровень «{lv}» (есть: {', '.join(MISSION_LEVELS)})")

    print(f"Миссии · уровни: {', '.join(MISSION_LEVELS[l]['name'] for l in levels)} · {args.runs} прохождений "
          f"на миссию · воркеров: {runner.workers} · seed {seed}")
    print(f"Папка прогона: {run_dir}")
    data = runner.catalog()
    gods_filter = [x.strip() for x in args.gods.split(",")] if args.gods else None
    cat = Catalog(data, None, gods_filter)
    all_gods = Catalog(data)  # обязательный бог миссии может быть не из --gods
    missions = data.get("missions", [])
    if args.missions:
        wanted = [x.strip().lower() for x in args.missions.split(",") if x.strip()]
        missions = [m for m in missions if any(w in m["path"].lower() or w == m["location"] or w == m["kind"]
                                               for w in wanted)]
    if not missions:
        raise SystemExit("Нет ни одной миссии (проверьте --missions).")

    # Тактика боя: выученная в прогоне «Битвы»; если прогонов ещё не было — короткое обучение.
    policy = run_dir / "policy.json"
    src = Path(args.policy) if args.policy else latest_policy()
    if src is not None and src.exists():
        policy.write_bytes(src.read_bytes())
        print(f"Тактика бота: {src}")
    else:
        print("Готовой тактики нет — короткое обучение (3 итерации)…")
        fac = BattleFactory(Catalog(data), seed)
        train(runner, fac, "train", 3, 60, "rules", None, policy, TRAIN_TEMPERATURE_START, TRAIN_TEMPERATURE_END)
        src = None
    squads = best_squads(src.parent if src else None, all_gods)
    if "polished" in levels and not squads:
        print("  ! Нет best_team_per_god.csv прогона «Битвы» — отточенный уровень возьмёт случайные составы.")

    next_id = [1]

    def make_runs(level: str, n: int, tag: str) -> list[dict]:
        cfg = MISSION_LEVELS[level]
        out = []
        for m in missions:
            req = m.get("required_god", "")
            others = [g for g in cat.god_paths if g != req]
            for _ in range(n):
                if cfg["squad"] == "best" and squads.get(req):
                    team = list(squads[req])
                else:
                    team = ([req] if req else []) + rng.sample(others, 4 - (1 if req else 0))
                    if cfg["order"] == "random":
                        rng.shuffle(team)
                    else:
                        team = heuristic_order(team, all_gods)
                out.append({"id": next_id[0], "mission": m["path"], "location": m["location"],
                            "mission_kind": m["kind"], "team": team, "tag": tag, "level": level})
                next_id[0] += 1
        rng.shuffle(out)
        return out

    def run_level(level: str, stage: str, n: int, choices: dict, log: int = 0) -> list[dict]:
        cfg = MISSION_LEVELS[level]
        runs = make_runs(level, n, stage)
        res = runner.run_stage(stage, runs, mode=cfg["battle_mode"], temperature=cfg["battle_temp"],
                               policy_in=policy, log_battles=log, kind="missions", extra={"choices": choices})
        wins = sum(1 for r in res if r.get("result") == "win")
        print(f"      {stage}: успешных миссий {wins}/{len(res)} ({wins / max(len(res), 1):.1%})")
        return res

    level_values: dict[str, dict] = {}
    total = 0
    for i, level in enumerate(levels):
        cfg = MISSION_LEVELS[level]
        print(f"[{i + 1}/{len(levels)}] Уровень «{cfg['name']}»…")
        choices = {"mode": "random"}
        if cfg["choices"] == "value":
            values: dict = {}
            base = 0.5
            for rnd in range(args.value_rounds):
                rc = {"mode": "random"} if rnd == 0 else {
                    "mode": "value", "temperature": cfg["choice_temp"], "epsilon": VALUE_EPSILON,
                    "values": values, "default": base}
                res = run_level(level, f"values_{level}_{rnd}", args.value_runs, rc)
                total += len(res)
                values, base = estimate_choice_values(res, values)
            choices = {"mode": "value", "temperature": cfg["choice_temp"], "epsilon": 0.0,
                       "values": values, "default": base}
            level_values[level] = values
        res = run_level(level, f"missions_{level}", args.runs, choices, log=args.log)
        total += len(res)
    (run_dir / "choice_values.json").write_text(json.dumps(level_values, ensure_ascii=False, indent=1), encoding="utf-8")

    meta = {
        "kind": "missions", "levels": levels, "level_configs": {l: MISSION_LEVELS[l] for l in levels},
        "runs_per_mission": args.runs, "value_rounds": args.value_rounds, "value_runs": args.value_runs,
        "seed": seed, "workers": runner.workers, "max_rounds": args.max_rounds, "gods": cat.god_paths,
        "missions": [m["path"] for m in missions], "best_squads": squads,
        "policy_source": str(src) if src else "обучена в этом прогоне",
        "started": stamp, "duration_sec": time.time() - t_start, "runs_total": total,
        "stage_times": runner.stage_times,
    }
    (run_dir / "meta.json").write_text(json.dumps(meta, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"Прохождений: {total} за {_fmt_time(time.time() - t_start)}. Строю отчёт…")
    from mission_report import build_mission_report
    print(f"Готово: {build_mission_report(run_dir)}")


def _god_prior(results: list[dict], cat: Catalog, comps) -> dict:
    data = [r for r in results if r.get("stage", "").startswith(("explore", "search"))]
    mean, coef = fit_god_model(data, cat.god_paths)
    return {c: mean + sum(coef[g] for g in c) for c in comps}


def _wr(results: list[dict]) -> float:
    v = [r for r in results if valid(r)]
    return sum(1 for r in v if r["result"] == "win") / max(len(v), 1)


def cmd_report(args) -> None:
    run_dir = Path(args.run_dir)
    meta = json.loads((run_dir / "meta.json").read_text(encoding="utf-8")) if (run_dir / "meta.json").exists() else {}
    if meta.get("kind") == "missions":
        from mission_report import build_mission_report
        print(build_mission_report(run_dir))
        return
    from balance_report import build_report
    print(build_report(run_dir))


def main() -> None:
    sys.path.insert(0, str(HERE))
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    ap = argparse.ArgumentParser(description="Бот баланса режима «Битва»")
    sub = ap.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("run", help="прогнать бои и построить отчёт")
    r.add_argument("--preset", choices=list(PRESETS), default="standard")
    r.add_argument("--workers", type=int, default=max(1, (os.cpu_count() or 2)))
    r.add_argument("--locations", help="только эти локации, через запятую (id: arena,hell,…)")
    r.add_argument("--gods", help="только эти боги, через запятую (имя или папка: Тор,Zeus,…)")
    r.add_argument("--max-rounds", type=int, default=60, help="лимит раундов — дальше ничья")
    r.add_argument("--seed", type=int)
    r.add_argument("--godot", help="путь к Godot *_console.exe")
    r.add_argument("--out", help="папка прогона (по умолчанию Tools/balance_bot/runs/<дата>)")
    r.set_defaults(func=cmd_run)
    mi = sub.add_parser("missions", help="пройти миссии кампании со случайными ответами и построить отчёт")
    mi.add_argument("--levels", default="random,effective,polished",
                    help="уровни игрока: random (случайный), effective (эффективный), polished (отточенный)")
    mi.add_argument("--runs", type=int, default=300, help="прохождений на миссию в итоговом прогоне каждого уровня")
    mi.add_argument("--value-runs", type=int, default=120,
                    help="прохождений на миссию в каждом раунде уточнения ценностей выборов")
    mi.add_argument("--value-rounds", type=int, default=VALUE_ROUNDS, help="раундов уточнения ценностей выборов")
    mi.add_argument("--missions", help="только эти миссии: часть пути, id локации или welcome/mission_2/first")
    mi.add_argument("--gods", help="боги для случайных отрядов (обязательный бог миссии берётся всегда)")
    mi.add_argument("--policy", help="policy.json с тактикой боя (по умолчанию — из последнего прогона «Битвы»)")
    mi.add_argument("--workers", type=int, default=max(1, (os.cpu_count() or 2)))
    mi.add_argument("--max-rounds", type=int, default=60, help="лимит раундов боя — дальше миссия провалена")
    mi.add_argument("--log", type=int, default=5, help="сколько прохождений записать полным логом")
    mi.add_argument("--seed", type=int)
    mi.add_argument("--godot", help="путь к Godot *_console.exe")
    mi.add_argument("--out", help="папка прогона (по умолчанию Tools/balance_bot/runs/<дата>_missions)")
    mi.set_defaults(func=cmd_missions)
    rep = sub.add_parser("report", help="пересобрать отчёт по готовому прогону")
    rep.add_argument("run_dir")
    rep.set_defaults(func=cmd_report)
    args = ap.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
