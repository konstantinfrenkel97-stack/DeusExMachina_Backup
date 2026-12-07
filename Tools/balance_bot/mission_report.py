# -*- coding: utf-8 -*-
"""
Отчёт по прохождению миссий кампании ботом (python Tools/balance_bot/balance_bot.py missions):
случайные ответы в сценах, бои — обученным ботом. Читает stages/missions/results_*.jsonl.gz,
catalog.json, meta.json, logs/*.txt и строит report.html, report.md, charts/*.png, data/*.csv.

Пересобрать по готовому прогону: python Tools/balance_bot/balance_bot.py report <папка прогона>
"""

from __future__ import annotations

import gzip
import html
import json
import math
from collections import Counter
from pathlib import Path

import numpy as np
import pandas as pd

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

from balance_report import (ACCENT, BAD, CSS, GOOD, NEUTRAL, SIG_PP, Doc, _fig_to_b64, _style,  # noqa: E402
                            chart_heatmap, parse_errors, wilson)

MIN_N = 30  # минимум прохождений, чтобы строка попала в выводы

KIND_NAMES = {"first": "вступительная", "welcome": "первая в локации", "mission_2": "вторая в локации"}
END_NAMES = {
    "victory": "успех",
    "battle_loss": "поражение в бою",
    "scripted_failure": "провал по сюжету",
    "rest_counter": "пересып (счётчик отдыха)",
    "battle_timeout": "бой затянулся (лимит раундов)",
    "dead_end": "тупик: нет доступного варианта",
    "stuck": "зацикливание (200+ выборов)",
    "error": "ошибка",
}
FAIL_COLS = ["battle_loss", "scripted_failure", "rest_counter", "battle_timeout", "dead_end", "stuck", "error"]


# ══════════════════════════════════════════════════════════════
#  Загрузка
# ══════════════════════════════════════════════════════════════

def _load_json(path: Path, default):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return default


def _read_results(run_dir: Path, stage_glob: str = "missions*") -> list[dict]:
    out = []
    for p in sorted((run_dir / "stages").glob(f"{stage_glob}/results_*.jsonl*")):
        opener = gzip.open if p.suffix == ".gz" else open
        with opener(p, "rt", encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if line:
                    try:
                        out.append(json.loads(line))
                    except json.JSONDecodeError:
                        pass
    return out


class MData:
    def __init__(self, run_dir: Path, stage_glob: str = "missions*"):
        self.run_dir = run_dir
        self.meta = _load_json(run_dir / "meta.json", {})
        cat = _load_json(run_dir / "catalog.json", {})
        self.god_name = {g["path"]: g["name"] for g in cat.get("gods", [])}
        self.god_info = {g["path"]: g for g in cat.get("gods", [])}
        self.loc_name = {l["id"]: l["name"] for l in cat.get("locations", [])}
        self.missions = {m["path"]: m for m in cat.get("missions", [])}
        self.gods = sorted(self.god_name)
        self.raw = _read_results(run_dir, stage_glob)

        runs, battles, steps = [], [], []
        for r in self.raw:
            path = r.get("mission", "")
            m = self.missions.get(path, {})
            team = tuple(t for t in r.get("team", []) if t)
            heroes = r.get("heroes", {}) or {}
            hp = sum(h.get("hp", 0) for h in heroes.values())
            mx = sum(h.get("max_hp", 0) for h in heroes.values())
            bl = r.get("battles", []) or []
            st = r.get("steps", []) or []
            runs.append({
                "id": r.get("id"), "mission": path, "Миссия": self.mission_label(path),
                "location": m.get("location", r.get("location", "")), "kind": m.get("kind", r.get("mission_kind", "")),
                "team": team, "result": r.get("result", "error"), "end": r.get("end", "error"),
                "win": r.get("result") == "win", "valid": r.get("end") not in ("error",),
                "steps": len(st), "battles": len(bl), "battles_won": sum(1 for b in bl if b.get("result") == "win"),
                "fallen": sum(1 for h in heroes.values() if h.get("fallen")),
                "dead": sum(1 for h in heroes.values() if h.get("dead")),
                "forgetting": float(np.mean([h.get("forgetting", 0.0) for h in heroes.values()])) if heroes else 0.0,
                "hp_end": hp / mx if mx else float("nan"),
                "rewards": len(r.get("rewards", []) or []),
                "checks": sum(1 for s in st if s.get("check")),
                "checks_ok": sum(1 for s in st if s.get("check", {}).get("success")),
                "ms": r.get("ms", 0),
            })
            for i, b in enumerate(bl):
                step = b.get("step", -1)
                s = st[step] if 0 <= step < len(st) else {}
                hs = b.get("hp_start", {}) or {}
                hp0 = sum(v[0] for v in hs.values())
                mx0 = sum(v[1] for v in hs.values())
                units = b.get("units", []) or []
                battles.append({
                    "id": r.get("id"), "mission": path, "Миссия": self.mission_label(path), "idx": i + 1,
                    "scene": s.get("title", "?"), "choice": s.get("text", "?"),
                    "enemies": " · ".join(n for n in b.get("enemy_names", []) if n),
                    "location": b.get("location", ""), "result": b.get("result", ""),
                    "win": b.get("result") == "win", "rounds": b.get("rounds", 0),
                    "hp_start": hp0 / mx0 if mx0 else float("nan"), "heroes_in": len(hs),
                    "died": sum(1 for u in units if not u.get("alive", True)),
                    "hero_hp_end": b.get("hero_hp_frac", float("nan")),
                    "last": i == len(bl) - 1, "run_win": r.get("result") == "win",
                })
            for i, s in enumerate(st):
                chk = s.get("check") or {}
                steps.append({
                    "id": r.get("id"), "mission": path, "Миссия": self.mission_label(path), "idx": i,
                    "scene_key": s.get("scene", ""), "scene": s.get("title", "?"), "choice_idx": s.get("choice", -1),
                    "choice": s.get("text", "?"), "avail": s.get("avail", 0), "total": s.get("total", 0),
                    "stat": chk.get("stat"), "chance": chk.get("chance"), "check_ok": chk.get("success"),
                    "then": s.get("then", ""), "run_win": r.get("result") == "win",
                    "last": i == len(st) - 1, "end": r.get("end", ""),
                })
        self.r = pd.DataFrame(runs)
        self.b = pd.DataFrame(battles)
        self.s = pd.DataFrame(steps)

    def mission_label(self, path: str) -> str:
        m = self.missions.get(path)
        if not m:
            return Path(path).stem
        return m.get("name", Path(path).stem)


# ══════════════════════════════════════════════════════════════
#  Таблицы
# ══════════════════════════════════════════════════════════════

def _pct(k, n):
    return 100.0 * k / n if n else float("nan")


def _ci(k, n) -> str:
    lo, hi = wilson(k, n)
    lo, hi = max(lo, 0.0), min(hi, 1.0)
    return f"{100 * lo:.0f}–{100 * hi:.0f}" if n else "—"


def mission_table(d: MData) -> pd.DataFrame:
    rows = []
    for path, g in d.r.groupby("mission"):
        m = d.missions.get(path, {})
        n, k = len(g), int(g["win"].sum())
        ends = Counter(g["end"])
        req = m.get("required_god", "")
        rows.append({
            "path": path, "Миссия": d.mission_label(path), "Локация": d.loc_name.get(m.get("location", ""), m.get("location", "")),
            "Тип": KIND_NAMES.get(m.get("kind", ""), m.get("kind", "")),
            "Нужен бог": d.god_name.get(req, "—") if req else "—",
            "Прохождений": n, "Успех %": _pct(k, n), "ДИ 95%": _ci(k, n),
            "Боёв за проход": g["battles"].mean(), "Побед в боях %": _pct(g["battles_won"].sum(), g["battles"].sum()),
            **{f"{END_NAMES[e].capitalize()} %": _pct(ends.get(e, 0), n) for e in FAIL_COLS},
            "Пало богов": g["fallen"].mean(), "Погибли навсегда": g["dead"].mean(),
            "Забвение к концу": g["forgetting"].mean(), "HP отряда в конце %": 100 * g["hp_end"].mean(),
            "Проверок": g["checks"].mean(), "Проверок успешно %": _pct(g["checks_ok"].sum(), g["checks"].sum()),
            "Выборов": g["steps"].mean(), "Наград": g["rewards"].mean(),
        })
    T = pd.DataFrame(rows)
    if T.empty:
        return T
    # Причины провала, которых не было ни разу, — не показываем.
    empty = [f"{END_NAMES[e].capitalize()} %" for e in FAIL_COLS if not (T[f"{END_NAMES[e].capitalize()} %"] > 0).any()]
    return T.drop(columns=empty).sort_values("Успех %")


def location_matrix(d: MData) -> pd.DataFrame:
    R = d.r[d.r["kind"].isin(["welcome", "mission_2"])]
    if R.empty:
        return pd.DataFrame()
    M = R.groupby(["location", "kind"])["win"].mean().unstack("kind") * 100
    M.index = [d.loc_name.get(i, i) for i in M.index]
    M = M.rename(columns={"welcome": "Первая миссия", "mission_2": "Вторая миссия"})
    cols = [c for c in ["Первая миссия", "Вторая миссия"] if c in M.columns]
    M = M[cols]
    M["Среднее"] = M.mean(axis=1)
    return M.sort_values("Среднее")


def battle_table(d: MData) -> pd.DataFrame:
    if d.b.empty:
        return pd.DataFrame()
    B = d.b[d.b["result"].isin(["win", "loss", "timeout"])]
    rows = []
    for (path, scene, choice, enemies), g in B.groupby(["mission", "scene", "choice", "enemies"]):
        n = len(g)
        losses = int((~g["win"]).sum())
        rows.append({
            "Миссия": d.mission_label(path), "Сцена": scene, "Выбор": choice, "Враги": enemies,
            "Боёв": n, "Победы %": _pct(int(g["win"].sum()), n), "ДИ 95%": _ci(int(g["win"].sum()), n),
            "Поражений": losses, "Раундов": g["rounds"].mean(),
            "HP отряда на входе %": 100 * g["hp_start"].mean(), "Богов в бою": g["heroes_in"].mean(),
            "Гибнет богов": g["died"].mean(), "HP отряда после %": 100 * g["hero_hp_end"].mean(),
            "Какой по счёту": g["idx"].mean(),
        })
    T = pd.DataFrame(rows)
    return T.sort_values(["Поражений", "Победы %"], ascending=[False, True]) if not T.empty else T


def attrition_table(d: MData) -> pd.DataFrame:
    if d.b.empty:
        return pd.DataFrame()
    B = d.b[d.b["result"].isin(["win", "loss", "timeout"])].copy()
    B["Бой №"] = B["idx"].clip(upper=5).map(lambda x: f"{x}" if x < 5 else "5+")
    rows = []
    for k, g in B.groupby("Бой №"):
        n = len(g)
        rows.append({"Бой по счёту": k, "Боёв": n, "Победы %": _pct(int(g["win"].sum()), n),
                     "ДИ 95%": _ci(int(g["win"].sum()), n), "HP отряда на входе %": 100 * g["hp_start"].mean(),
                     "Богов в бою": g["heroes_in"].mean(), "Гибнет богов": g["died"].mean(), "Раундов": g["rounds"].mean()})
    return pd.DataFrame(rows)


def choice_table(d: MData) -> pd.DataFrame:
    """Каждый вариант: как часто выбран и как меняется успех миссии, если его выбрать
    (сравнение с прохождениями, которые дошли до той же сцены, но выбрали другое)."""
    if d.s.empty:
        return pd.DataFrame()
    win_of = d.r.set_index("id")["win"].to_dict()
    S = d.s
    visited = S.groupby(["mission", "scene_key"])["id"].apply(set).to_dict()
    rows = []
    for (path, key, ci), g in S.groupby(["mission", "scene_key", "choice_idx"]):
        picked = set(g["id"])
        others = visited.get((path, key), set()) - picked
        n1 = len(picked)
        k1 = sum(win_of.get(i, False) for i in picked)
        n0 = len(others)
        k0 = sum(win_of.get(i, False) for i in others)
        first = g.iloc[0]
        chk = g[g["stat"].notna()]
        fails_here = int(((g["last"]) & (g["end"].isin(["scripted_failure", "rest_counter"]))).sum())
        rows.append({
            "Миссия": d.mission_label(path), "Сцена": first["scene"], "Выбор": first["choice"],
            "Вариантов в сцене": int(first["total"]), "Выбран раз": len(g), "Прохождений": n1, "С другим выбором": n0,
            "Успех миссии, если выбран %": _pct(k1, n1), "…если другой %": _pct(k0, n0),
            "Разница, п.п.": (_pct(k1, n1) - _pct(k0, n0)) if n1 and n0 else float("nan"),
            "SE, п.п.": 100 * math.sqrt((k1 / n1) * (1 - k1 / n1) / n1 + (k0 / n0) * (1 - k0 / n0) / n0) if n1 and n0 else float("nan"),
            "Проверка": chk["stat"].iloc[0] if not chk.empty else "",
            "Шанс проверки %": chk["chance"].mean() if not chk.empty else float("nan"),
            "Успех проверки %": 100 * chk["check_ok"].astype(float).mean() if not chk.empty else float("nan"),
            "Ведёт в бой %": 100 * (g["then"] == "battle").mean(),
            "Провал миссии сразу": fails_here,
        })
    T = pd.DataFrame(rows)
    return T.sort_values("Разница, п.п.") if not T.empty else T


def check_table(d: MData) -> pd.DataFrame:
    C = d.s[d.s["stat"].notna()] if not d.s.empty else pd.DataFrame()
    if C.empty:
        return pd.DataFrame()
    rows = []
    for stat, g in C.groupby("stat"):
        rows.append({"Характеристика": stat, "Проверок": len(g), "Средний шанс %": g["chance"].mean(),
                     "Мин. шанс %": g["chance"].min(), "Макс. шанс %": g["chance"].max(),
                     "Успешно %": 100 * g["check_ok"].astype(float).mean()})
    return pd.DataFrame(rows).sort_values("Средний шанс %")


def god_model(d: MData, lam: float = 5.0):
    """Успех миссии ≈ база миссии + Σ вклад бога (гребневая регрессия с поправкой на миссию:
    обязательный бог всегда в своей миссии, поэтому сравнение «с богом/без» без поправки врёт)."""
    R = d.r[d.r["valid"]]
    gods = d.gods
    missions = sorted(R["mission"].unique())
    gi = {g: i for i, g in enumerate(gods)}
    mi = {m: len(gods) + i for i, m in enumerate(missions)}
    X = np.zeros((len(R), len(gods) + len(missions)))
    for row, (team, m) in enumerate(zip(R["team"], R["mission"])):
        for g in team:
            if g in gi:
                X[row, gi[g]] = 1.0
        X[row, mi[m]] = 1.0
    y = R["win"].astype(float).to_numpy()
    if not len(y):
        return {g: float("nan") for g in gods}, {g: float("nan") for g in gods}
    pen = np.diag([lam] * len(gods) + [1e-3] * len(missions))
    A_inv = np.linalg.inv(X.T @ X + pen)
    coef = A_inv @ X.T @ y
    # Вклад бога — относительно среднего бога (сумма вкладов по отряду из 4 богов постоянна).
    gcoef = coef[:len(gods)]
    gcoef = gcoef - gcoef.mean()
    resid = y - X @ coef
    cov = float(np.mean(resid ** 2)) * A_inv @ (X.T @ X) @ A_inv
    se = np.sqrt(np.clip(np.diag(cov)[:len(gods)], 0, None))
    return {g: float(gcoef[i]) for g, i in gi.items()}, {g: float(se[i]) for g, i in gi.items()}


def god_table(d: MData) -> pd.DataFrame:
    R = d.r[d.r["valid"]]
    coef, se = god_model(d)
    # Урон/лечение — из статистики боёв бота (по способностям, точнее, чем итог миссии).
    per_run: dict = {}
    for r in d.raw:
        for b in r.get("battles", []) or []:
            for u in b.get("units", []) or []:
                acc = per_run.setdefault((r.get("id"), u.get("path", "")), {"dmg": 0, "heal": 0, "taken": 0})
                acc["dmg"] += u.get("dmg", 0)
                acc["heal"] += u.get("heal", 0)
                acc["taken"] += u.get("taken", 0)
    heroes = []
    for r in d.raw:
        for p, h in (r.get("heroes") or {}).items():
            acc = per_run.get((r.get("id"), p), {"dmg": 0, "heal": 0, "taken": 0})
            heroes.append({"id": r.get("id"), "path": p, **h, "dealt": acc["dmg"], "healed": acc["heal"],
                           "taken": acc["taken"] or h.get("taken", 0)})
    H = pd.DataFrame(heroes)
    check_by_run = d.s[d.s["stat"].notna()].groupby("id")["chance"].mean() if not d.s.empty else pd.Series(dtype=float)
    rows = []
    for g in d.gods:
        has = R["team"].apply(lambda t: g in t)
        w, wo = R[has], R[~has]
        n1, k1 = len(w), int(w["win"].sum())
        n0, k0 = len(wo), int(wo["win"].sum())
        hg = H[H["path"] == g] if not H.empty else pd.DataFrame()
        required = sum(1 for m in d.missions.values() if m.get("required_god") == g)
        rows.append({
            "path": g, "Бог": d.god_name.get(g, Path(g).stem), "Прохождений": n1,
            "Успех с ним %": _pct(k1, n1), "ДИ 95%": _ci(k1, n1), "Без него %": _pct(k0, n0),
            "Вклад (модель), п.п.": 100 * coef[g], "SE модели, п.п.": 100 * se[g],
            "Обязателен в миссиях": required,
            "Пал в миссии %": 100 * hg["fallen"].mean() if not hg.empty else float("nan"),
            "Погиб навсегда %": 100 * hg["dead"].mean() if not hg.empty else float("nan"),
            "Урон за миссию": hg["dealt"].mean() if not hg.empty else float("nan"),
            "Лечение за миссию": hg["healed"].mean() if not hg.empty else float("nan"),
            "Получено урона": hg["taken"].mean() if not hg.empty else float("nan"),
            "Шанс проверок с ним %": check_by_run.reindex(w["id"]).mean(),
            "…без него %": check_by_run.reindex(wo["id"]).mean(),
        })
    T = pd.DataFrame(rows).sort_values("Вклад (модель), п.п.", ascending=False)
    # Старые прогоны не записывали полученный урон — пустую колонку не показываем.
    if not (T["Получено урона"].fillna(0) > 0).any():
        T = T.drop(columns=["Получено урона"])
    return T


def dead_end_table(d: MData) -> pd.DataFrame:
    rows = []
    for r in d.raw:
        if r.get("end") in ("dead_end", "stuck"):
            st = r.get("steps", []) or []
            rows.append({"Миссия": d.mission_label(r.get("mission", "")), "Итог": END_NAMES.get(r.get("end"), r.get("end")),
                         "Сцена": r.get("dead_end_scene", st[-1].get("title", "?") if st else "?"),
                         "Отряд": ", ".join(d.god_name.get(t, Path(t).stem) for t in r.get("team", []) if t)})
    if not rows:
        return pd.DataFrame()
    T = pd.DataFrame(rows)
    return T.groupby(["Миссия", "Итог", "Сцена"]).size().reset_index(name="Раз").sort_values("Раз", ascending=False)


# ══════════════════════════════════════════════════════════════
#  Графики
# ══════════════════════════════════════════════════════════════

def chart_missions(T: pd.DataFrame) -> str:
    T = T.sort_values("Успех %")
    fig, ax = plt.subplots(figsize=(9, 0.32 * len(T) + 1))
    colors = [ACCENT if t == KIND_NAMES["welcome"] else "#7a52a8" if t == KIND_NAMES["mission_2"] else NEUTRAL for t in T["Тип"]]
    labels = [f"{m} ({l})" if l else m for m, l in zip(T["Миссия"], T["Локация"])]
    ax.barh(labels, T["Успех %"], color=colors)
    for i, v in enumerate(T["Успех %"]):
        ax.text(v + 0.8, i, f"{v:.0f}%", va="center", fontsize=8)
    ax.set_xlim(0, 105)
    ax.set_xlabel("Успешных прохождений, % (синие — первая миссия локации, фиолетовые — вторая)")
    _style(ax)
    return _fig_to_b64(fig)


def chart_fail_causes(T: pd.DataFrame) -> str:
    T = T.sort_values("Успех %")
    cols = [c for c in [f"{END_NAMES[e].capitalize()} %" for e in FAIL_COLS] if c in T.columns]
    fig, ax = plt.subplots(figsize=(9, 0.32 * len(T) + 1.2))
    left = np.zeros(len(T))
    palette = [BAD, "#e67e22", "#f1c40f", "#8e44ad", "#7f8c8d", "#34495e", "#000000"]
    labels = list(T["Миссия"])
    for c, color in zip(cols, palette):
        vals = T[c].fillna(0).to_numpy()
        ax.barh(labels, vals, left=left, color=color, label=c.replace(" %", ""))
        left += vals
    ax.set_xlabel("Доля прохождений, закончившихся провалом, %")
    ax.legend(loc="upper right", fontsize=8)
    _style(ax)
    return _fig_to_b64(fig)


def chart_gods(G: pd.DataFrame) -> str:
    G = G.sort_values("Вклад (модель), п.п.")
    fig, ax = plt.subplots(figsize=(8, 0.38 * len(G) + 1))
    vals = G["Вклад (модель), п.п."]
    colors = [GOOD if v > SIG_PP else BAD if v < -SIG_PP else NEUTRAL for v in vals]
    ax.barh(G["Бог"], vals, color=colors, xerr=1.96 * G["SE модели, п.п."], ecolor="#555", capsize=2)
    ax.axvline(0, color="#333", linewidth=0.8)
    ax.set_xlabel("Вклад бога в шанс пройти миссию, п.п. (с поправкой на миссию)")
    _style(ax)
    return _fig_to_b64(fig)


# ══════════════════════════════════════════════════════════════
#  Отчёт
# ══════════════════════════════════════════════════════════════

def make_insights(d: MData, T, LM, BT, AT, CH, CK, G, DE, ERR) -> list[str]:
    out = []
    R = d.r
    n, k = len(R), int(R["win"].sum())
    if not n:
        return ["Нет ни одного прохождения."]
    lo, hi = wilson(k, n)
    line = f"**Миссии проходятся в {100 * k / n:.0f}% случаев** (ДИ {100 * lo:.0f}–{100 * hi:.0f}%, {n} прохождений)"
    by_kind = R.groupby("kind")["win"].mean()
    parts = [f"{KIND_NAMES[kk]} — {100 * by_kind[kk]:.0f}%" for kk in KIND_NAMES if kk in by_kind.index]
    out.append(line + ": " + ", ".join(parts) + ".")
    fails = R[~R["win"]]
    if len(fails):
        c = Counter(fails["end"])
        out.append("Почему проваливаются: " + ", ".join(f"{END_NAMES.get(e, e)} — {100 * v / len(fails):.0f}%"
                                                         for e, v in c.most_common()) + " провалов.")
    TT = T[T["Прохождений"] >= MIN_N]
    if not TT.empty:
        hard = TT.nsmallest(3, "Успех %")
        easy = TT.nlargest(3, "Успех %")
        out.append("Самые тяжёлые миссии: " + "; ".join(f"«{r['Миссия']}» {r['Успех %']:.0f}%" for _, r in hard.iterrows()) +
                   ". Самые лёгкие: " + "; ".join(f"«{r['Миссия']}» {r['Успех %']:.0f}%" for _, r in easy.iterrows()) + ".")
    if not BT.empty:
        top = BT[BT["Боёв"] >= 15].nlargest(3, "Поражений")
        if not top.empty:
            out.append("Чаще всего отряд гибнет в боях: " + "; ".join(
                f"«{r['Миссия']}» → {r['Сцена']} ({r['Враги']}): {r['Победы %']:.0f}% побед, HP отряда на входе {r['HP отряда на входе %']:.0f}%"
                for _, r in top.iterrows()) + ".")
    if not AT.empty and len(AT) >= 2:
        a = AT.iloc[0]
        big = AT[AT["Боёв"] >= MIN_N]
        z = (big if not big.empty else AT).nsmallest(1, "Победы %").iloc[0]  # самый трудный по счёту бой
        out.append(f"Истощение: первый бой миссии выигрывается в {a['Победы %']:.0f}% (HP на входе {a['HP отряда на входе %']:.0f}%), "
                   f"бой №{z['Бой по счёту']} — в {z['Победы %']:.0f}% (HP на входе {z['HP отряда на входе %']:.0f}%, "
                   f"богов в бою {z['Богов в бою']:.1f}).")
    if not CH.empty:
        traps = CH[(CH["Прохождений"] >= MIN_N) & (CH["С другим выбором"] >= MIN_N) & (CH["Разница, п.п."] <= -15)].nsmallest(4, "Разница, п.п.")
        if not traps.empty:
            out.append("Ловушки — варианты, после которых миссия проваливается заметно чаще: " + "; ".join(
                f"«{r['Миссия']}» → {r['Сцена']} → «{r['Выбор']}» ({r['Разница, п.п.']:+.0f} п.п.)" for _, r in traps.iterrows()) + ".")
        safe = CH[(CH["Прохождений"] >= MIN_N) & (CH["С другим выбором"] >= MIN_N) & (CH["Разница, п.п."] >= 15)].nlargest(3, "Разница, п.п.")
        if not safe.empty:
            out.append("Спасительные варианты: " + "; ".join(
                f"«{r['Миссия']}» → {r['Сцена']} → «{r['Выбор']}» ({r['Разница, п.п.']:+.0f} п.п.)" for _, r in safe.iterrows()) + ".")
        insta = CH[CH["Провал миссии сразу"] > 0].nlargest(4, "Провал миссии сразу")
        if not insta.empty:
            out.append("Сюжетный провал миссии дают: " + "; ".join(
                f"«{r['Миссия']}» → {r['Сцена']} → «{r['Выбор']}» ({int(r['Провал миссии сразу'])} раз)" for _, r in insta.iterrows()) + ".")
    if not CK.empty:
        C = d.s[d.s["stat"].notna()]
        out.append(f"Проверки характеристик проходят в {100 * C['check_ok'].astype(float).mean():.0f}% случаев "
                   f"(средний шанс {C['chance'].mean():.0f}%); хуже всего — {CK.iloc[0]['Характеристика']} "
                   f"({CK.iloc[0]['Средний шанс %']:.0f}%), лучше всего — {CK.iloc[-1]['Характеристика']} ({CK.iloc[-1]['Средний шанс %']:.0f}%).")
    if not G.empty:
        best = G[G["Вклад (модель), п.п."] > SIG_PP]
        worst = G[G["Вклад (модель), п.п."] < -SIG_PP]
        if not best.empty:
            out.append("Боги, с которыми миссии проходятся чаще: " + ", ".join(
                f"{r['Бог']} ({r['Вклад (модель), п.п.']:+.0f} п.п.)" for _, r in best.iterrows()) + ".")
        if not worst.empty:
            out.append("Боги, с которыми миссии проходятся реже: " + ", ".join(
                f"{r['Бог']} ({r['Вклад (модель), п.п.']:+.0f} п.п.)" for _, r in worst.iterrows()) + ".")
        fall = G.nlargest(3, "Пал в миссии %")
        out.append("Чаще всех погибают в миссиях: " + ", ".join(f"{r['Бог']} ({r['Пал в миссии %']:.0f}%)" for _, r in fall.iterrows()) + ".")
    if not DE.empty:
        out.append(f"**Тупики/зацикливания: {int(DE['Раз'].sum())}** — в сцене не оказалось доступного варианта "
                   "(все требуют бога не из отряда) или выборы пошли по кругу. См. раздел «Тупики».")
    if ERR is not None and not ERR.empty:
        out.append(f"Движок сообщил об ошибках: {int(ERR['Раз'].sum())} раз(а), {len(ERR)} разных — см. «Ошибки в коде игры».")
    return out


def _build_detail(run_dir: Path, d: MData, stem: str, title: str, how_choices: str, how_squad: str) -> Path:
    """Подробный отчёт по одному набору прохождений (stem — имя файла: report, report_random, …)."""
    charts = run_dir / "charts"
    data_dir = run_dir / "data" if stem == "report" else run_dir / "data" / stem.replace("report_", "")
    charts.mkdir(exist_ok=True)
    data_dir.mkdir(parents=True, exist_ok=True)
    prefix = "" if stem == "report" else stem.replace("report_", "") + "_"
    meta = d.meta

    T = mission_table(d)
    LM = location_matrix(d)
    BT = battle_table(d)
    AT = attrition_table(d)
    CH = choice_table(d)
    CK = check_table(d)
    G = god_table(d)
    DE = dead_end_table(d)
    ERR = parse_errors(run_dir)
    if not ERR.empty:
        ERR = ERR[~ERR["Сообщение"].str.startswith(("[Миссия]", "[Смерть]"))]

    for name, df in [("missions", T), ("locations", LM.reset_index() if not LM.empty else LM), ("mission_battles", BT),
                     ("attrition", AT), ("choices", CH), ("checks", CK), ("gods", G), ("dead_ends", DE), ("errors", ERR)]:
        if df is not None and not df.empty:
            df.to_csv(data_dir / f"{name}.csv", index=False, encoding="utf-8-sig")
    if not d.r.empty:
        d.r.assign(team=d.r["team"].apply(lambda t: "|".join(d.god_name.get(x, x) for x in t))).to_csv(
            data_dir / "runs.csv", index=False, encoding="utf-8-sig")

    doc = Doc()
    doc.h2("Главное", "summary")
    doc.bullets(make_insights(d, T, LM, BT, AT, CH, CK, G, DE, ERR))

    doc.h2("Миссии", "missions")
    doc.p(f"{how_squad} {how_choices} «Успех» — миссия завершена победой.")
    if not T.empty:
        doc.img(chart_missions(T), f"{prefix}missions", charts, "Успех по миссиям")
        doc.img(chart_fail_causes(T), f"{prefix}fail_causes", charts, "Причины провала по миссиям")
        doc.table(T.drop(columns=["path"]), fmt={"Прохождений": "{:.0f}"})

    doc.h2("Локации", "locations")
    if not LM.empty:
        doc.img(chart_heatmap(LM, "Успех миссий по локациям, %", center=50), f"{prefix}locations", charts, "Локации")
        doc.table(LM.reset_index().rename(columns={"index": "Локация"}))

    doc.h2("Бои в миссиях", "battles")
    doc.p("Каждый бой миссии (сцена, выбор, который к нему привёл, и состав врагов). Отсортировано по числу поражений — "
          "сверху бои, на которых миссии проваливаются чаще всего. «HP отряда на входе» — сколько здоровья у отряда "
          "осталось к началу боя после предыдущих боёв и событий.")
    doc.table(BT, fmt={"Боёв": "{:.0f}", "Поражений": "{:.0f}", "Какой по счёту": "{:.1f}", "Богов в бою": "{:.1f}",
                       "Гибнет богов": "{:.2f}"}, max_rows=40)

    doc.h2("Истощение отряда", "attrition")
    doc.p("Бои по порядку внутри миссии: HP, величие и погибшие боги (они пропускают оставшиеся бои миссии) "
          "переходят из боя в бой.")
    doc.table(AT, fmt={"Боёв": "{:.0f}", "Богов в бою": "{:.2f}", "Гибнет богов": "{:.2f}"})

    doc.h2("Выборы", "choices")
    doc.p("Как выбор варианта меняет исход миссии: успех прохождений, где вариант выбран, против прохождений, "
          "которые дошли до той же сцены, но выбрали другое. Сверху — ловушки (отрицательная разница), снизу — спасительные варианты. "
          "Разница меньше 2×SE может быть шумом; при выборе не наугад сравнение смещено (варианты выбираются не случайно).")
    if not CH.empty:
        doc.table(CH[CH["Вариантов в сцене"] > 1], fmt={"Вариантов в сцене": "{:.0f}", "Выбран раз": "{:.0f}",
                                                        "Прохождений": "{:.0f}", "С другим выбором": "{:.0f}",
                                                        "Провал миссии сразу": "{:.0f}"}, max_rows=60)

    doc.h2("Проверки характеристик", "checks")
    doc.p("Шанс = 50 + среднее значение характеристики отряда (нормированное) × коэффициент × 100 − (сложность − 50), "
          "в пределах 5–95% (Missions/stat_check.gd).")
    doc.table(CK, fmt={"Проверок": "{:.0f}"})

    doc.h2("Боги в миссиях", "gods")
    doc.p("«Вклад (модель)» — на сколько п.п. бог меняет шанс пройти миссию по сравнению со средним богом, с поправкой на "
          "миссию (обязательный бог всегда в своей миссии). «Пал в миссии» — погиб хотя бы в одном бою миссии "
          "(до конца миссии не участвует, +2 забвения). «Шанс проверок» — средний шанс проверок характеристик в прохождениях с богом и без.")
    if not G.empty:
        doc.img(chart_gods(G), f"{prefix}gods", charts, "Вклад богов")
        doc.table(G.drop(columns=["path"]), fmt={"Прохождений": "{:.0f}", "Обязателен в миссиях": "{:.0f}",
                                                 "Урон за миссию": "{:.0f}", "Лечение за миссию": "{:.0f}", "Получено урона": "{:.0f}"})

    doc.h2("Тупики", "dead_ends")
    if DE.empty:
        doc.p("Ни одного тупика: в каждой сцене всегда был доступный вариант, зацикливаний не было.")
    else:
        doc.p("Сцены, где у отряда не оказалось ни одного доступного варианта (все требуют бога не из отряда), "
              "или прохождения, где выбор ходил по кругу больше 200 раз.")
        doc.table(DE)

    doc.h2("Ошибки в коде игры", "errors")
    if ERR is None or ERR.empty:
        doc.p("Во время прогона движок не сообщил ни об одной ошибке.")
    else:
        doc.p("Ошибки и предупреждения движка, пойманные во время прохождений (сгруппированы по месту в коде игры).")
        doc.table(ERR, max_rows=30)

    doc.h2("Как это посчитано", "method")
    doc.bullets(_method_bullets(meta) + [f"Отряд и выборы: {how_squad} {how_choices}"])

    out_html = run_dir / f"{stem}.html"
    out_html.write_text(_wrap_html(doc, meta, title), encoding="utf-8")
    (run_dir / f"{stem}.md").write_text(f"# {title}\n" + "\n".join(doc.md), encoding="utf-8")
    return out_html


def _method_bullets(meta: dict) -> list[str]:
    return [
        "Миссии — настоящие: Missions/mission_scene.gd выбирает исход (проверки характеристик, флаги), применяет все эффекты "
        "(лечение, урон, забвение, баффы, награды, счётчик отдыха, провал по сюжету) и готовит бои; бои — настоящая battle_scene "
        "с родным ИИ врагов, за богов играет бот. Отключены только экраны, переходы и сохранение.",
        "Каждое прохождение начинается с чистого листа кампании: боги 1 уровня, без артефактов, без забвения, полное HP.",
        "Между боями миссии всё как в игре: HP и величие переносятся, погибший в бою бог получает +2 забвения и пропускает "
        "оставшиеся бои миссии; в конце миссии выжившие получают +0,5 забвения (павшие — нет, у них ровно +2; вступительная миссия без забвения).",
        f"Бой, упёршийся в лимит {meta.get('max_rounds', 60)} раундов, считается провалом миссии (в игре такой бой просто тянулся бы дальше).",
        "Тактика боя: " + str(meta.get("policy_source", "")) + ".",
        "ДИ 95% — доверительный интервал Уилсона. Таблицы — data/**/*.csv (UTF-8, открываются в Excel), сырые результаты — "
        "stages/*/results_*.jsonl.gz, полные логи нескольких прохождений — stages/*/battle_logs/.",
    ]


# ══════════════════════════════════════════════════════════════
#  Уровни игрока: сравнение с целями и прикидка будущих миссий
# ══════════════════════════════════════════════════════════════

LEVEL_NAMES = {"random": "случайный", "effective": "эффективный", "polished": "отточенный"}
LEVEL_HOW = {
    "random": ("Отряд — 4 случайных бога (обязательный бог миссии всегда в отряде) в случайной расстановке; в бою — "
               "случайные способности, заклинания и цели.",
               "В каждой сцене — случайный доступный вариант."),
    "effective": ("Отряд — 4 случайных бога (обязательный всегда в отряде), расставлены по приоритетным позициям; в бою — "
                  "обученный бот, но не жадно (softmax, T=1): обычно разумный ход, иногда нет.",
                  "Варианты выбираются по ценности с «мягким» softmax: игрок видит шанс проверки и обычно выбирает лучшее, но не всегда."),
    "polished": ("Отряд — лучший состав с обязательным богом из прогона «Битвы» в лучшей расстановке; в бою — обученный бот "
                 "почти жадно (T=0,3). Это потолок бота, живой мастер может играть ещё лучше.",
                 "Всегда лучший вариант: шанс проверки × ценность успеха + (1 − шанс) × ценность провала; ценности уточнены "
                 "по прохождениям этого же уровня."),
}
MISSION_NO = {"first": "вступ.", "welcome": "1", "mission_2": "2"}
# Цели баланса (заданы 2026-10-04): (мин %, макс %) успеха миссии; None — цель не задана.
# Миссии 1–2: случайный игрок проходит «едва» (взято 5–25%), отточенный — не ниже 80%.
# Миссии 3+: случайный — практически никогда (≤ 2%), эффективный — 60–75%, отточенный — не ниже 80% (лучше ~100%).
MISSION_TARGETS = {
    "early": {"random": (5.0, 25.0), "effective": None, "polished": (80.0, 100.0)},
    "late": {"random": (0.0, 2.0), "effective": (60.0, 75.0), "polished": (80.0, 100.0)},
}


def _target_str(t) -> str:
    if t is None:
        return "—"
    lo, hi = t
    if hi >= 100:
        return f"≥ {lo:.0f}%"
    if lo <= 0:
        return f"≤ {hi:.0f}%"
    return f"{lo:.0f}–{hi:.0f}%"


def _verdict(v: float, t) -> str:
    if t is None or v != v:
        return ""
    lo, hi = t
    if v < lo:
        return "ниже цели"
    if v > hi:
        return "выше цели"
    return "в цели"


def level_mission_table(datas: dict) -> pd.DataFrame:
    rows: dict[str, dict] = {}
    for lv, d in datas.items():
        for path, g in d.r.groupby("mission"):
            m = d.missions.get(path, {})
            row = rows.setdefault(path, {
                "Миссия": d.mission_label(path), "Локация": d.loc_name.get(m.get("location", ""), m.get("location", "")),
                "№": MISSION_NO.get(m.get("kind", ""), "?")})
            n, k = len(g), int(g["win"].sum())
            row[f"{LEVEL_NAMES[lv].capitalize()} %"] = _pct(k, n)
            row[f"{LEVEL_NAMES[lv].capitalize()}: ДИ"] = _ci(k, n)
    T = pd.DataFrame(list(rows.values()))
    if T.empty:
        return T
    for lv in datas:
        col = f"{LEVEL_NAMES[lv].capitalize()} %"
        T[f"{LEVEL_NAMES[lv].capitalize()}: цель"] = [
            _verdict(v, MISSION_TARGETS["early"][lv]) if no in ("1", "2") else "" for v, no in zip(T[col], T["№"])]
    order = ["Миссия", "Локация", "№"]
    for lv in datas:
        nm = LEVEL_NAMES[lv].capitalize()
        order += [f"{nm} %", f"{nm}: ДИ", f"{nm}: цель"]
    sort_col = f"{LEVEL_NAMES[list(datas)[-1]].capitalize()} %"
    return T[order].sort_values(["№", sort_col])


def level_summary(datas: dict) -> pd.DataFrame:
    rows = []
    for no, kinds in [("Вступительная", ["first"]), ("Миссии 1", ["welcome"]), ("Миссии 2", ["mission_2"]),
                      ("Миссии 1–2 вместе", ["welcome", "mission_2"])]:
        row = {"Миссии": no}
        if not any(d.r["kind"].isin(kinds).any() for d in datas.values()):
            continue
        for lv, d in datas.items():
            R = d.r[d.r["kind"].isin(kinds)]
            n, k = len(R), int(R["win"].sum())
            nm = LEVEL_NAMES[lv].capitalize()
            row[f"{nm} %"] = _pct(k, n)
            row[f"{nm}: мин–макс по миссиям"] = (f"{R.groupby('mission')['win'].mean().min() * 100:.0f}–"
                                                  f"{R.groupby('mission')['win'].mean().max() * 100:.0f}%") if n else "—"
            if kinds != ["first"]:
                row[f"{nm}: цель"] = _target_str(MISSION_TARGETS["early"][lv])
        rows.append(row)
    return pd.DataFrame(rows)


def battle_level_table(datas: dict) -> pd.DataFrame:
    rows = []
    for lv, d in datas.items():
        B = d.b[d.b["result"].isin(["win", "loss", "timeout"])] if not d.b.empty else pd.DataFrame()
        if B.empty:
            continue
        for k, g in B.groupby("idx"):
            n = len(g)
            rows.append({"Уровень": LEVEL_NAMES[lv], "level": lv, "Бой №": int(k), "Боёв": n,
                         "Победы %": _pct(int(g["win"].sum()), n), "ДИ 95%": _ci(int(g["win"].sum()), n),
                         "HP отряда на входе %": 100 * g["hp_start"].mean(), "Богов в бою": g["heroes_in"].mean(),
                         "Гибнет богов": g["died"].mean(), "Раундов": g["rounds"].mean()})
    return pd.DataFrame(rows)


def _per_battle_curve(BL: pd.DataFrame, lv: str, min_n: int = MIN_N) -> dict[int, float]:
    g = BL[(BL["level"] == lv) & (BL["Боёв"] >= min_n)].sort_values("Бой №")
    if g.empty:
        g = BL[BL["level"] == lv].sort_values("Бой №")
    return {int(k): float(v) / 100 for k, v in zip(g["Бой №"], g["Победы %"])}


def _chain(curve: dict[int, float], n: int) -> float:
    if not curve or n <= 0:
        return float("nan")
    last = curve[max(curve)]
    p = 1.0
    for k in range(1, n + 1):
        p *= curve.get(k, last)
    return p


def projection_table(plan: dict, BL: pd.DataFrame, levels: list[str]) -> pd.DataFrame:
    combat = set(plan.get("combat_types", ["UB", "CB", "N"]))
    rows = []
    curves = {lv: _per_battle_curve(BL, lv) for lv in levels}
    for no, scenes in plan.get("missions", {}).items():
        n = sum(1 for t in scenes if t in combat)
        stage = "early" if int(no) <= 2 else "late"
        row = {"Миссия №": int(no), "Сцен": len(scenes), "Боёв": n,
               "Миссий немезиса": sum(1 for t in scenes if t == "NM"),
               "Бой с немезисом": "да" if "N" in scenes else ""}
        for lv in levels:
            nm = LEVEL_NAMES[lv].capitalize()
            row[f"{nm}: прогноз %"] = 100 * _chain(curves[lv], n)
            t = MISSION_TARGETS[stage][lv]
            row[f"{nm}: цель"] = _target_str(t)
            if t is not None and n:
                lo, hi = t
                need_lo = (lo / 100) ** (1 / n) if lo > 0 else 0.0
                need_hi = (hi / 100) ** (1 / n) if hi < 100 else 1.0
                if hi >= 100:
                    row[f"{nm}: нужно побед в бою"] = f"≥ {100 * need_lo:.0f}%"
                elif lo <= 0:
                    row[f"{nm}: нужно побед в бою"] = f"≤ {100 * need_hi:.0f}%"
                else:
                    row[f"{nm}: нужно побед в бою"] = f"{100 * need_lo:.0f}–{100 * need_hi:.0f}%"
            else:
                row[f"{nm}: нужно побед в бою"] = "—"
        rows.append(row)
    return pd.DataFrame(rows)


def chart_levels(LT: pd.DataFrame, levels: list[str]) -> str:
    T = LT[LT["№"].isin(["1", "2"])].copy()
    T["label"] = T["Миссия"] + " (" + T["Локация"] + ")"
    T = T.sort_values(["№", f"{LEVEL_NAMES[levels[-1]].capitalize()} %"])
    fig, ax = plt.subplots(figsize=(10, 0.36 * len(T) + 1.4))
    colors = {"random": "#c0392b", "effective": "#e6a23c", "polished": "#2e8b57"}
    h = 0.8 / max(len(levels), 1)
    y = np.arange(len(T))
    for i, lv in enumerate(levels):
        ax.barh(y + (i - (len(levels) - 1) / 2) * h, T[f"{LEVEL_NAMES[lv].capitalize()} %"], height=h,
                color=colors.get(lv, ACCENT), label=LEVEL_NAMES[lv])
    ax.set_yticks(y, T["label"])
    ax.axvline(80, color="#2e8b57", linestyle="--", linewidth=0.8)
    ax.axvspan(5, 25, color="#c0392b", alpha=0.06)
    ax.set_xlim(0, 102)
    ax.set_xlabel("Успешных прохождений, %  (зелёная линия — 80%: минимум для отточенного; красная полоса — 5–25%: «едва» для случайного)")
    ax.legend(loc="lower right", fontsize=8)
    _style(ax)
    return _fig_to_b64(fig)


def chart_battle_curves(BL: pd.DataFrame, levels: list[str]) -> str:
    fig, ax = plt.subplots(figsize=(7, 3.6))
    colors = {"random": "#c0392b", "effective": "#e6a23c", "polished": "#2e8b57"}
    for lv in levels:
        g = BL[(BL["level"] == lv) & (BL["Боёв"] >= MIN_N)].sort_values("Бой №")
        ax.plot(g["Бой №"], g["Победы %"], marker="o", color=colors.get(lv, ACCENT), label=LEVEL_NAMES[lv])
    ax.set_xlabel("Бой по счёту внутри миссии")
    ax.set_ylabel("Победы в бою, %")
    ax.set_ylim(0, 102)
    ax.grid(color="#e5e7eb", linewidth=0.8)
    ax.legend(fontsize=8)
    return _fig_to_b64(fig)


def level_insights(datas: dict, SUM: pd.DataFrame, LT: pd.DataFrame, BL: pd.DataFrame, PR: pd.DataFrame) -> list[str]:
    out = []
    both = SUM[SUM["Миссии"] == "Миссии 1–2 вместе"].iloc[0] if not SUM.empty else None
    for lv in datas:
        nm = LEVEL_NAMES[lv].capitalize()
        if both is None:
            continue
        v = both[f"{nm} %"]
        t = MISSION_TARGETS["early"][lv]
        line = f"**{nm}** проходит миссии 1–2 в {v:.0f}% случаев (по миссиям {both[f'{nm}: мин–макс по миссиям']})"
        if t is not None:
            col = f"{nm}: цель"
            bad = LT[(LT["№"].isin(["1", "2"])) & (LT[col] != "в цели")]
            line += f"; цель {_target_str(t)} — " + ("выполнена во всех миссиях." if bad.empty else
                                                      f"не выполнена в {len(bad)} из {int(LT['№'].isin(['1', '2']).sum())} миссий.")
        else:
            line += " (цели для миссий 1–2 нет)."
        out.append(line)
    if "polished" in datas:
        low = LT[(LT["№"].isin(["1", "2"])) & (LT["Отточенный %"] < 80)]
        if not low.empty:
            out.append("Отточенный игрок ниже 80%: " + "; ".join(f"«{r['Миссия']}» {r['Отточенный %']:.0f}%" for _, r in low.iterrows()) + ".")
    if "random" in datas:
        high = LT[(LT["№"].isin(["1", "2"])) & (LT["Случайный %"] > 25)].sort_values("Случайный %", ascending=False)
        if not high.empty:
            out.append(f"Случайный игрок проходит слишком легко (> 25%) {len(high)} миссий, больше всего: " +
                       "; ".join(f"«{r['Миссия']}» {r['Случайный %']:.0f}%" for _, r in high.head(5).iterrows()) + ".")
    if not BL.empty:
        parts = []
        for lv in datas:
            c = _per_battle_curve(BL, lv)
            if c:
                parts.append(f"{LEVEL_NAMES[lv]} — {100 * c.get(1, float('nan')):.0f}% в первом бою, "
                             f"{100 * c[max(c)]:.0f}% в бою №{max(c)}")
        if parts:
            out.append("Победы в отдельном бою: " + "; ".join(parts) + ".")
    if not PR.empty:
        late = PR[PR["Миссия №"] >= 3]
        if not late.empty:
            for lv in datas:
                nm = LEVEL_NAMES[lv].capitalize()
                col = f"{nm}: прогноз %"
                out.append(f"Если бои миссий 3–10 будут как сейчас, {LEVEL_NAMES[lv]} игрок пройдёт их на "
                           f"{late[col].min():.0f}–{late[col].max():.0f}% (цель {_target_str(MISSION_TARGETS['late'][lv])}).")
    return out


def build_level_report(run_dir: Path) -> Path:
    meta = _load_json(run_dir / "meta.json", {})
    levels = [lv for lv in meta.get("levels", []) if lv in LEVEL_NAMES]
    datas = {lv: MData(run_dir, f"missions_{lv}") for lv in levels}
    datas = {lv: d for lv, d in datas.items() if not d.r.empty}
    levels = list(datas)
    charts = run_dir / "charts"
    data_dir = run_dir / "data"
    charts.mkdir(exist_ok=True)
    data_dir.mkdir(exist_ok=True)

    details = {}
    for lv, d in datas.items():
        squad, choices = LEVEL_HOW[lv]
        details[lv] = _build_detail(run_dir, d, f"report_{lv}", f"Миссии — уровень «{LEVEL_NAMES[lv]}»", choices, squad)

    LT = level_mission_table(datas)
    SUM = level_summary(datas)
    BL = battle_level_table(datas)
    plan = _load_json(Path(__file__).resolve().parent / "mission_plan.json", {})
    PR = projection_table(plan, BL, levels) if plan else pd.DataFrame()
    for name, df in [("levels_by_mission", LT), ("levels_summary", SUM), ("levels_battles", BL), ("plan_projection", PR)]:
        if df is not None and not df.empty:
            df.to_csv(data_dir / f"{name}.csv", index=False, encoding="utf-8-sig")

    doc = Doc()
    doc.h2("Главное", "summary")
    doc.bullets(level_insights(datas, SUM, LT, BL, PR))

    doc.h2("Уровни игрока", "levels")
    doc.table(pd.DataFrame([{"Уровень": LEVEL_NAMES[lv], "Отряд и бой": LEVEL_HOW[lv][0], "Выборы в сценах": LEVEL_HOW[lv][1],
                             "Подробно": f"report_{lv}.html"} for lv in levels]))
    doc.p("Цели: миссии 1–2 — случайный игрок проходит «едва» (взято 5–25%), отточенный — не ниже 80%; "
          "с миссии 3 — случайный практически никогда (≤ 2%), эффективный — 60–75%, отточенный — не ниже 80% (лучше ~100%).")
    doc.table(SUM)

    doc.h2("Миссии по уровням", "by_mission")
    if not LT.empty:
        doc.img(chart_levels(LT, levels), "levels_by_mission", charts, "Успех миссий по уровням игрока")
        doc.table(LT)

    doc.h2("Бои по уровням", "battles")
    doc.p("Победы в отдельном бою миссии в зависимости от того, какой он по счёту (HP и павшие боги копятся от боя к бою).")
    if not BL.empty:
        doc.img(chart_battle_curves(BL, levels), "levels_battles", charts, "Победы в бою по уровням")
        doc.table(BL.drop(columns=["level"]), fmt={"Боёв": "{:.0f}", "Бой №": "{:.0f}", "Богов в бою": "{:.2f}", "Гибнет богов": "{:.2f}"})

    doc.h2("Прикидка миссий 3–10 по плану", "plan")
    doc.p("По таблице «Общая структура миссии» (Tools/balance_bot/mission_plan.json): боевые сцены — уникальные и общие боевые "
          "и бой с немезисом; «миссия немезиса» считается небоевой. «Прогноз» — если каждый бой будущих миссий будет таким же, "
          "как бои с тем же номером в нынешних миссиях (дальше — как последний измеренный); провалы по сюжету не учтены. "
          "«Нужно побед в бою» — какой средний шанс выиграть каждый бой даёт цель при таком числе боёв.")
    doc.table(PR, fmt={"Миссия №": "{:.0f}", "Сцен": "{:.0f}", "Боёв": "{:.0f}", "Миссий немезиса": "{:.0f}",
                       })

    doc.h2("Как это посчитано", "method")
    doc.bullets(_method_bullets(meta) + [
        f"Ценности вариантов (для эффективного и отточенного): {meta.get('value_rounds', VALUE_ROUNDS_DEFAULT)} раунда по "
        f"{meta.get('value_runs', '?')} прохождений на миссию — сначала наугад, потом по ценностям с 20% случайных выборов; "
        "ценность исхода — доля успешных миссий после него (choice_values.json).",
        "Подробные отчёты по уровням: " + ", ".join(f"report_{lv}.html" for lv in levels) + ".",
    ])

    out_html = run_dir / "report.html"
    out_html.write_text(_wrap_html(doc, meta, "Миссии кампании — три уровня игрока"), encoding="utf-8")
    (run_dir / "report.md").write_text("# Миссии кампании — три уровня игрока\n" + "\n".join(doc.md), encoding="utf-8")
    return out_html


VALUE_ROUNDS_DEFAULT = 2


def build_mission_report(run_dir: Path) -> Path:
    run_dir = Path(run_dir)
    plt.rcParams.update({"font.family": "DejaVu Sans", "font.size": 9})
    meta = _load_json(run_dir / "meta.json", {})
    if meta.get("levels"):
        return build_level_report(run_dir)
    d = MData(run_dir)
    return _build_detail(run_dir, d, "report", "Миссии: прохождение со случайными ответами",
                         "В каждой сцене выбирается случайный из доступных вариантов.",
                         "Каждая миссия пройдена много раз случайными отрядами из 4 богов (обязательный бог миссии — всегда в отряде), "
                         "расставленных по приоритетным позициям; бои играет обученный бот.")


def _wrap_html(doc: Doc, meta: dict, title: str = "Миссии кампании") -> str:
    nav = "".join(f'<a href="#{a}">{html.escape(t)}</a>' for a, t in doc.toc)
    sub = (f"Прогон {html.escape(str(meta.get('started', '')))} · {meta.get('runs_per_mission', '?')} прохождений на миссию · "
           f"всего {meta.get('runs_total', '?')} · seed {html.escape(str(meta.get('seed', '')))}")
    return (f"<!doctype html><html lang='ru'><head><meta charset='utf-8'><meta name='viewport' content='width=device-width,initial-scale=1'>"
            f"<title>{html.escape(title)}</title><style>{CSS}</style></head><body>"
            f"<header><h1>{html.escape(title)}</h1><div class='sub'>{sub}</div></header>"
            f"<nav>{nav}</nav><main>{''.join(doc.html)}</main></body></html>")
