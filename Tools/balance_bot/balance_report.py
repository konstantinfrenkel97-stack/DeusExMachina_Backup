# -*- coding: utf-8 -*-
"""
Отчёт бота баланса: читает папку прогона (stages/*/results_*.jsonl, catalog.json, meta.json,
policy.json, logs/*.txt) и строит report.html, report.md, charts/*.png и data/*.csv.

Можно запускать отдельно: python Tools/balance_bot/balance_bot.py report <папка прогона>
"""

from __future__ import annotations

import base64
import gzip
import html
import io
import json
import math
import re
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
import pandas as pd

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

MIN_N = 30          # минимум боёв, чтобы строка попала в выводы
SIG_PP = 5.0        # минимальный эффект (п.п.), который считаем заметным

ACCENT = "#3b6fb6"
GOOD = "#2e8b57"
BAD = "#c0392b"
NEUTRAL = "#8a8f98"


# ══════════════════════════════════════════════════════════════
#  Загрузка
# ══════════════════════════════════════════════════════════════

def wilson(k: float, n: float, z: float = 1.96) -> tuple[float, float]:
    if n <= 0:
        return (float("nan"), float("nan"))
    p = k / n
    d = 1 + z * z / n
    c = p + z * z / (2 * n)
    m = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n))
    return ((c - m) / d, (c + m) / d)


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


class Data:
    def __init__(self, run_dir: Path):
        self.run_dir = run_dir
        self.meta = _load_json(run_dir / "meta.json", {})
        self.cat = _load_json(run_dir / "catalog.json", {"gods": [], "locations": [], "spells": []})
        self.policy = _load_json(run_dir / "policy.json", {"weights": {}})
        self.enemy_positions = _load_json(run_dir / "enemy_positions.json", {})
        self.formations = _load_json(run_dir / "formations.json", [])
        self.god_name = {g["path"]: g["name"] for g in self.cat["gods"]}
        self.god_info = {g["path"]: g for g in self.cat["gods"]}
        self.enemy_info: dict[str, dict] = {}
        self.loc_name: dict[str, str] = {}
        for loc in self.cat["locations"]:
            self.loc_name[loc["id"]] = loc["name"]
            for e in loc["enemies"]:
                self.enemy_info[e["path"]] = dict(e, location=loc["id"])
        run_gods = self.meta.get("gods") or []
        # Боги, участвовавшие в прогоне (с учётом --gods), в порядке каталога.
        self.gods = [g for g in self.god_name if not run_gods or g in run_gods]
        self.results = []
        for stage_dir in sorted((run_dir / "stages").glob("*")):
            for f in sorted(stage_dir.glob("results_*.jsonl*")):
                opener = gzip.open if f.suffix == ".gz" else open
                with opener(f, "rt", encoding="utf-8") as fh:
                    for line in fh:
                        line = line.strip()
                        if not line:
                            continue
                        try:
                            r = json.loads(line)
                        except json.JSONDecodeError:
                            continue
                        r["stage"] = stage_dir.name
                        self.results.append(r)
        self._build_frames()

    def name(self, path: str) -> str:
        if path in self.god_name:
            return self.god_name[path]
        if path in self.enemy_info:
            return self.enemy_info[path]["name"]
        return Path(path).stem

    def team_label(self, team) -> str:
        return " · ".join(self.name(p) for p in team if p)

    def _build_frames(self) -> None:
        rows, heroes, enemies, abil, spells = [], [], [], [], []
        for r in self.results:
            team = [p for p in r.get("team", []) if p]
            foes = [p for p in r.get("enemies", []) if p]
            res = r.get("result", "error")
            win = res == "win"
            valid = res in ("win", "loss", "timeout")
            rows.append({
                "id": r.get("id"), "stage": r["stage"], "tag": r.get("tag", ""), "twin": r.get("twin"),
                "location": r.get("location", ""), "result": res, "win": win, "valid": valid,
                "rounds": r.get("rounds", 0), "hero_hp": r.get("hero_hp_frac", 0.0),
                "abl_god": r.get("abl_god"), "abl_ability": r.get("abl_ability"), "abl_pair": r.get("abl_pair"),
                "tier": r.get("tier") or "",
                "enemy_hp": r.get("enemy_hp_frac", 0.0), "reward": reward_of(r),
                "team": tuple(team), "comp": tuple(sorted(team)), "enemies": tuple(foes),
                "danger": sum(self.enemy_info.get(e, {}).get("danger_level", 0) for e in foes),
                "ms": r.get("ms", 0), "turns": r.get("turns", 0),
            })
            for u in r.get("units", []):
                if u.get("summon"):
                    continue
                d = {"id": r.get("id"), "stage": r["stage"], "location": r.get("location", ""),
                     "path": u.get("path", ""), "pos": u.get("pos", 0), "win": win, "valid": valid,
                     "dmg_dealt": u.get("dmg_dealt", 0), "dmg_taken": u.get("dmg_taken", 0),
                     "heal_done": u.get("heal_done", 0), "kills": u.get("kills", 0),
                     "died": bool(u.get("died", False)), "alive": bool(u.get("alive", False)),
                     "actions": u.get("actions", 0), "ults": u.get("ults", 0),
                     "max_hp": u.get("max_hp", 0), "died_round": u.get("died_round"), "heal_recv": u.get("heal_recv", 0)}
                (enemies if u.get("enemy") else heroes).append(d)
            for key, a in (r.get("abilities") or {}).items():
                owner, _, ab_name = key.partition("|")
                abil.append({"id": r.get("id"), "stage": r["stage"], "owner": owner, "ability": ab_name,
                             "uses": a.get("uses", 0), "dmg": a.get("dmg", 0), "heal": a.get("heal", 0),
                             "kills": a.get("kills", 0), "buffs": a.get("buffs", 0), "debuffs": a.get("debuffs", 0),
                             "dots": a.get("dots", 0), "stuns": a.get("stuns", 0), "win": win})
            for sp_name, s in (r.get("spells") or {}).items():
                spells.append({"id": r.get("id"), "stage": r["stage"], "spell": sp_name, "casts": s.get("casts", 0),
                               "dmg": s.get("dmg", 0), "kills": s.get("kills", 0), "win": win})
        self.b = pd.DataFrame(rows)
        self.h = pd.DataFrame(heroes)
        self.e = pd.DataFrame(enemies)
        self.a = pd.DataFrame(abil)
        self.s = pd.DataFrame(spells)
        if self.b.empty:
            raise SystemExit("В папке прогона нет результатов боёв.")
        self.b["stage_group"] = self.b["stage"].str.replace(r"_\d+$", "", regex=True)
        for df in (self.h, self.e, self.a, self.s):
            if not df.empty:
                df["stage_group"] = df["stage"].str.replace(r"_\d+$", "", regex=True)


def _load_json(path: Path, default):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return default


# ══════════════════════════════════════════════════════════════
#  Расчёты
# ══════════════════════════════════════════════════════════════

def linear_god_model(b: pd.DataFrame, gods: list[str], target: str = "win", lam: float = 5.0):
    """Линейная вероятностная модель: шанс победы ≈ среднее + Σ вклад бога (гребневая регрессия)."""
    idx = {g: i for i, g in enumerate(gods)}
    X = np.zeros((len(b), len(gods)))
    for row, comp in enumerate(b["comp"]):
        for g in comp:
            if g in idx:
                X[row, idx[g]] = 1.0
    y = b[target].astype(float).to_numpy()
    mean = float(y.mean()) if len(y) else 0.0
    if not len(y):
        return mean, {g: 0.0 for g in gods}, y, {g: float("nan") for g in gods}
    A_inv = np.linalg.inv(X.T @ X + lam * np.eye(len(gods)))
    coef = A_inv @ X.T @ (y - mean)
    resid = y - (mean + X @ coef)
    # Стандартные ошибки коэффициентов (гребневая регрессия, «сэндвич»).
    cov = float(np.mean(resid ** 2)) * A_inv @ (X.T @ X) @ A_inv
    se = np.sqrt(np.clip(np.diag(cov), 0, None))
    return mean, {g: float(coef[i]) for g, i in idx.items()}, resid, {g: float(se[i]) for g, i in idx.items()}


def god_table(d: Data, E: pd.DataFrame, U: pd.DataFrame) -> pd.DataFrame:
    gods = d.gods
    H = d.h[d.h["stage"].isin(E["stage"].unique()) & d.h["id"].isin(E["id"])]
    _, coef, _, coef_se = linear_god_model(U, gods)
    rows = []
    for g in gods:
        has = E["comp"].apply(lambda c: g in c)
        w, wo = E[has], E[~has]
        n1, k1 = len(w), int(w["win"].sum())
        n0, k0 = len(wo), int(wo["win"].sum())
        p1 = k1 / n1 if n1 else float("nan")
        p0 = k0 / n0 if n0 else float("nan")
        lo, hi = wilson(k1, n1)
        se = math.sqrt(p1 * (1 - p1) / max(n1, 1) + p0 * (1 - p0) / max(n0, 1)) if n1 and n0 else float("nan")
        hg = H[H["path"] == g]
        pos_wr = hg.groupby("pos")["win"].agg(["mean", "count"])
        pos_wr = pos_wr[pos_wr["count"] >= max(10, len(hg) // 20)]
        best_pos = int(pos_wr["mean"].idxmax()) + 1 if not pos_wr.empty else None
        info = d.god_info.get(g, {})
        rows.append({
            "path": g, "Бог": d.god_name[g], "Боёв": n1, "Победы %": 100 * p1,
            "ДИ 95%": f"{100 * lo:.0f}–{100 * hi:.0f}", "Влияние, п.п.": 100 * (p1 - p0),
            "SE, п.п.": 100 * se, "Вклад (модель), п.п.": 100 * coef[g], "SE модели, п.п.": 100 * coef_se[g],
            "Урон/бой": hg["dmg_dealt"].mean(), "Получено урона/бой": hg["dmg_taken"].mean(),
            "Лечение/бой": hg["heal_done"].mean(), "Убийств/бой": hg["kills"].mean(),
            "Гибнет %": 100 * hg["died"].mean(),
            "Раунд гибели": pd.to_numeric(hg.loc[hg["died"], "died_round"], errors="coerce").mean() if "died_round" in hg else float("nan"),
            "Ходов/бой": hg["actions"].mean(),
            "Ульт/бой": hg["ults"].mean(), "Лучшая позиция": best_pos,
            **{f"{TIER_NAMES[t].capitalize()} %": 100 * w.loc[w["tier"] == t, "win"].mean() if (w["tier"] == t).any() else float("nan")
               for t in TIERS},
            "Приоритет в игре": ",".join(str(x) for x in info.get("priority_positions", [])),
        })
    return pd.DataFrame(rows).sort_values("Вклад (модель), п.п.", ascending=False)


def god_location_matrix(d: Data, E: pd.DataFrame) -> pd.DataFrame:
    """Вклад бога по локациям: победы отрядов с ним минус победы без него (п.п.), разведка."""
    rows = {}
    for g in d.gods:
        has = E["comp"].apply(lambda c: g in c)
        row = {}
        for loc, sub in E.groupby("location"):
            h = has.loc[sub.index]
            if h.sum() >= 15 and (~h).sum() >= 15:
                row[d.loc_name.get(loc, loc)] = 100 * (sub.loc[h, "win"].mean() - sub.loc[~h, "win"].mean())
        rows[d.name(g)] = row
    return pd.DataFrame(rows).T


def position_matrix(d: Data, E: pd.DataFrame) -> tuple[pd.DataFrame, pd.DataFrame]:
    H = d.h[d.h["id"].isin(E["id"]) & d.h["stage"].isin(E["stage"].unique())]
    wr = H.pivot_table(index="path", columns="pos", values="win", aggfunc="mean") * 100
    n = H.pivot_table(index="path", columns="pos", values="win", aggfunc="count")
    wr.index = [d.name(p) for p in wr.index]
    n.index = [d.name(p) for p in n.index]
    wr.columns = [f"Поз. {int(c) + 1}" for c in wr.columns]
    n.columns = [f"Поз. {int(c) + 1}" for c in n.columns]
    return wr, n


def pair_table(d: Data, U: pd.DataFrame) -> pd.DataFrame:
    gods = d.gods
    _, _, resid, _ = linear_god_model(U, gods)
    U = U.assign(resid=resid)
    rows = []
    for a_i in range(len(gods)):
        for b_i in range(a_i + 1, len(gods)):
            ga, gb = gods[a_i], gods[b_i]
            m = U["comp"].apply(lambda c: ga in c and gb in c)
            sub = U[m]
            if len(sub) == 0:
                continue
            rows.append({"Пара": f"{d.name(ga)} + {d.name(gb)}", "Боёв": len(sub),
                         "Победы %": 100 * sub["win"].mean(), "Синергия, п.п.": 100 * sub["resid"].mean(),
                         "SE, п.п.": 100 * sub["resid"].std(ddof=1) / math.sqrt(len(sub)) if len(sub) > 1 else float("nan")})
    return pd.DataFrame(rows).sort_values("Синергия, п.п.", ascending=False)


def location_table(d: Data, E: pd.DataFrame) -> pd.DataFrame:
    rows = []
    rules = {l["id"]: l.get("rule", "") for l in d.cat["locations"]}
    V = d.b[d.b["valid"]]
    FIN = V[V["stage_group"] == "final"]

    for loc, g in E.groupby("location"):
        lo, hi = wilson(g["win"].sum(), len(g))
        fin = FIN[FIN["location"] == loc]
        rows.append({"id": loc, "Локация": d.loc_name.get(loc, loc), "Боёв": len(g),
                     "Победы %": 100 * g["win"].mean(), "ДИ 95%": f"{100 * lo:.0f}–{100 * hi:.0f}",
                     "Лучшие команды %": 100 * fin["win"].mean() if len(fin) else float("nan"),
                     "Сложные %": 100 * g.loc[g["tier"] == "hard", "win"].mean() if (g["tier"] == "hard").any() else float("nan"),
                     "Раундов": g["rounds"].mean(), "Ничьих %": 100 * (g["result"] == "timeout").mean(),
                     "HP богов в конце %": 100 * g.loc[g["win"], "hero_hp"].mean() if g["win"].any() else float("nan"),
                     "Правило": rules.get(loc, "")})
    return pd.DataFrame(rows).sort_values("Победы %")


def enemy_table(d: Data, E: pd.DataFrame) -> pd.DataFrame:
    EU = d.e[d.e["id"].isin(E["id"]) & d.e["stage"].isin(E["stage"].unique())]
    rows = []
    for path, info in d.enemy_info.items():
        loc = info["location"]
        L = E[E["location"] == loc]
        if L.empty:
            continue
        has = L["enemies"].apply(lambda es: path in es)
        w, wo = L[has], L[~has]
        inst = EU[EU["path"] == path]
        thr = 100 * (wo["win"].mean() - w["win"].mean()) if len(w) and len(wo) else float("nan")
        rows.append({
            "path": path, "Враг": info["name"], "Локация": d.loc_name.get(loc, loc),
            "Опасность (дизайн)": info.get("danger_level", 0), "Большой": "да" if info.get("is_large") else "",
            "Боёв с ним": len(w), "Победы богов с ним %": 100 * w["win"].mean() if len(w) else float("nan"),
            "Угроза, п.п.": thr,
            "Урон/бой": inst["dmg_dealt"].mean() if len(inst) else float("nan"),
            "Убийств богов/бой": inst["kills"].mean() if len(inst) else float("nan"),
            "Выживает %": 100 * inst["alive"].mean() if len(inst) else float("nan"),
            "Лечение получено/бой": inst["heal_recv"].mean() if len(inst) and "heal_recv" in inst else float("nan"),
            "HP": info.get("max_hp", 0), "Урон (стат)": info.get("damage", 0),
            "ИИ": "" if info.get("has_ai", True) else "нет (случайный)",
        })
    df = pd.DataFrame(rows)
    if df.empty:
        return df
    return df[df["Боёв с ним"] > 0].sort_values("Угроза, п.п.", ascending=False)


def ability_table(d: Data) -> pd.DataFrame:
    A = d.a
    if A.empty:
        return pd.DataFrame()
    gods = set(d.gods)
    weights = d.policy.get("weights", {})
    rows = []
    learned = A[(A["stage_group"] == "explore") & A["owner"].isin(gods)]
    rnd = A[(A["stage_group"] == "random_policy") & A["owner"].isin(gods)]
    tot_l = learned.groupby("owner")["uses"].sum()
    tot_r = rnd.groupby("owner")["uses"].sum()
    abil_list = {(g["path"], a["name"]): a for g in d.cat["gods"] if g["path"] in gods for a in g["abilities"]}
    for (owner, ab), a in abil_list.items():
        gl = learned[(learned["owner"] == owner) & (learned["ability"] == ab)]
        gr = rnd[(rnd["owner"] == owner) & (rnd["ability"] == ab)]
        uses = int(gl["uses"].sum())
        share_l = uses / tot_l.get(owner, 0) if tot_l.get(owner, 0) else 0.0
        share_r = gr["uses"].sum() / tot_r.get(owner, 0) if tot_r.get(owner, 0) else float("nan")
        w = weights.get(f"{owner}|{ab}")
        rows.append({
            "Бог": d.name(owner), "Способность": ab, "Ульта": "да" if a["ultimate"] else "",
            "Цель": a["target_type"], "Применений": uses, "Доля ходов бога %": 100 * share_l,
            "Доля у случайного бота %": 100 * share_r if not math.isnan(share_r) else float("nan"),
            "Предпочтение бота": share_l / share_r if share_r and not math.isnan(share_r) else float("nan"),
            "Урон/применение": gl["dmg"].sum() / uses if uses else float("nan"),
            "Лечение/применение": gl["heal"].sum() / uses if uses else float("nan"),
            "Убийств на 100 применений": 100 * gl["kills"].sum() / uses if uses else float("nan"),
            "Баффов/прим.": gl["buffs"].sum() / uses if uses and "buffs" in gl else float("nan"),
            "Дебаффов/прим.": gl["debuffs"].sum() / uses if uses and "debuffs" in gl else float("nan"),
            "Периодич. урон/прим.": gl["dots"].sum() / uses if uses and "dots" in gl else float("nan"),
            "Оглушений на 100 прим.": 100 * gl["stuns"].sum() / uses if uses and "stuns" in gl else float("nan"),
            "Победы, когда применялась %": 100 * gl["win"].mean() if len(gl) else float("nan"),
            "Вес бота (база)": w[0] if w else float("nan"),
            "Цель бота": _ally_target_choice(w, weights.get(f"{owner}|{ab}|сильнейший")),
        })
    return pd.DataFrame(rows)


def _ally_target_choice(w_weak, w_strong) -> str:
    """Способность на союзника бот пробует на двух целях; по базовым весам видно, какую он выучил."""
    if not w_strong:
        return ""
    if not w_weak:
        return "сильнейший"
    return "сильнейший" if w_strong[0] > w_weak[0] else "самый раненый"


def enemy_ability_table(d: Data) -> pd.DataFrame:
    A = d.a[(d.a["stage_group"] == "explore") & d.a["owner"].isin(set(d.enemy_info))]
    if A.empty:
        return pd.DataFrame()
    g = A.groupby(["owner", "ability"]).agg(uses=("uses", "sum"), dmg=("dmg", "sum"), kills=("kills", "sum"),
                                            battles=("id", "nunique")).reset_index()
    g["Враг"] = g["owner"].map(lambda p: d.name(p))
    g["Локация"] = g["owner"].map(lambda p: d.loc_name.get(d.enemy_info.get(p, {}).get("location", ""), ""))
    g["Урон/применение"] = g["dmg"] / g["uses"].clip(lower=1)
    g["Убийств на 100 применений"] = 100 * g["kills"] / g["uses"].clip(lower=1)
    g = g.rename(columns={"ability": "Способность", "uses": "Применений", "dmg": "Урон всего", "kills": "Убийств"})
    return g[["Враг", "Локация", "Способность", "Применений", "Урон/применение", "Убийств на 100 применений", "Урон всего"]] \
        .sort_values("Урон всего", ascending=False)


def spell_table(d: Data, E: pd.DataFrame) -> pd.DataFrame:
    S = d.s[d.s["stage_group"] == "explore"] if not d.s.empty else d.s
    rows = []
    n = max(len(E), 1)
    for sp in d.cat.get("spells", []):
        sub = S[S["spell"] == sp["name"]] if not S.empty else S
        casts = int(sub["casts"].sum()) if len(sub) else 0
        rows.append({"Заклинание": sp["name"], "Стоимость": sp["cost"], "Цель": sp["target_type"],
                     "Применений на 100 боёв": 100 * casts / n,
                     "Урон/применение": sub["dmg"].sum() / casts if casts else float("nan"),
                     "Победы, когда применялось %": 100 * sub["win"].mean() if len(sub) else float("nan"),
                     "Примечание": _spell_note(sp)})
    return pd.DataFrame(rows).sort_values("Применений на 100 боёв", ascending=False)


def _spell_note(sp: dict) -> str:
    eff = sp.get("effects", [])
    if "restart_battle" in eff:
        return "бот не применяет (перезапуск боя)"
    if "pull_forward" in eff or "push_back" in eff:
        return "бот не применяет (сдвиг союзника)"
    if sp.get("cost", 0) > 20:
        return "дороже максимума фантазии (20) — без бонуса Библиотеки недоступно"
    if sp.get("location"):
        return f"только в локации {sp['location']}"
    return ""


def policy_compare(d: Data) -> tuple[dict, pd.DataFrame]:
    b = d.b[d.b["valid"]]
    rnd = b[b["stage_group"] == "random_policy"]
    lrn = b[b["stage_group"] == "explore"].set_index("id")
    pairs = rnd[rnd["twin"].isin(lrn.index)]
    if pairs.empty:
        return {}, pd.DataFrame()
    lw = lrn.loc[pairs["twin"], "win"].to_numpy()
    rw = pairs["win"].to_numpy()
    summary = {"n": len(pairs), "learned": 100 * lw.mean(), "random": 100 * rw.mean(),
               "learned_rounds": lrn.loc[pairs["twin"], "rounds"].mean(), "random_rounds": pairs["rounds"].mean()}
    rows = []
    for g in d.gods:
        m = pairs["comp"].apply(lambda c: g in c).to_numpy()
        if m.sum() == 0:
            continue
        rows.append({"Бог": d.name(g), "Боёв": int(m.sum()), "Обученный бот %": 100 * lw[m].mean(),
                     "Случайный бот %": 100 * rw[m].mean(), "Разница, п.п.": 100 * (lw[m].mean() - rw[m].mean())})
    return summary, pd.DataFrame(rows).sort_values("Разница, п.п.", ascending=False)


def final_tables(d: Data) -> tuple[pd.DataFrame, pd.DataFrame]:
    F = d.b[(d.b["stage_group"] == "final") & d.b["valid"]]
    if F.empty:
        return pd.DataFrame(), pd.DataFrame()
    rows = []
    for team, g in F.groupby("team"):
        lo, hi = wilson(g["win"].sum(), len(g))
        tier_wr = {f"{TIER_NAMES[t].capitalize()} %": 100 * g.loc[g["tier"] == t, "win"].mean() if (g["tier"] == t).any() else float("nan")
                   for t in TIERS}
        rows.append({"team": team, "Команда (позиции 1→4)": d.team_label(team), "Боёв": len(g),
                     "Победы %": 100 * g["win"].mean(), "ДИ 95%": f"{100 * lo:.0f}–{100 * hi:.0f}", **tier_wr,
                     "Средний раунд победы": g.loc[g["win"], "rounds"].mean(),
                     "HP богов после победы %": 100 * g.loc[g["win"], "hero_hp"].mean(),
                     "Ничьих %": 100 * (g["result"] == "timeout").mean()})
    T = pd.DataFrame(rows).sort_values("Победы %", ascending=False)
    F = F.assign(label=F["team"].apply(d.team_label))
    piv = F.pivot_table(index="label", columns="location", values="win", aggfunc="mean") * 100
    piv = piv.reindex(T["Команда (позиции 1→4)"].tolist())
    piv.columns = [d.loc_name.get(c, c) for c in piv.columns]
    return T, piv


def per_god_table(d: Data) -> pd.DataFrame:
    """Лучший проверенный состав с каждым богом (этапы per_god и final)."""
    S = d.b[d.b["stage_group"].isin(["per_god", "final"]) & d.b["valid"]]
    rows = []
    for g in d.gods:
        best = None
        sub_g = S[S["comp"].apply(lambda c: g in c)]
        for team, sub in sub_g.groupby("team"):
            if len(sub) < 10:
                continue
            key = (sub["win"].mean(), sub["reward"].mean())
            if best is None or key > best[0]:
                best = (key, team, len(sub), int(sub["win"].sum()))
        if best is None:
            continue
        (wr, _), team, n, k = best
        lo, hi = wilson(k, n)
        rows.append({"Бог": d.name(g), "Лучший состав (позиции 1→4)": d.team_label(team), "Боёв": n,
                     "Победы %": 100 * wr, "ДИ 95%": f"{100 * lo:.0f}–{100 * hi:.0f}"})
    return pd.DataFrame(rows).sort_values("Победы %", ascending=False) if rows else pd.DataFrame()


def formation_label(d: Data, slots) -> str:
    return " · ".join(d.name(e) for e in slots if e)


TIERS = ("easy", "medium", "hard")
TIER_NAMES = {"easy": "лёгкие", "medium": "средние", "hard": "сложные"}


def formation_tables(d: Data, E: pd.DataFrame) -> tuple[pd.DataFrame, pd.DataFrame, pd.DataFrame]:
    """Энкаунтеры по локациям и уровням: сила отрядов, типичный отряд, победы случайных составов
    и лучших команд; самые сильные отряды каждой локации; тепловая карта побед «локация × уровень»."""
    if not d.formations or "tier" not in d.formations[0]:
        return pd.DataFrame(), pd.DataFrame(), pd.DataFrame()
    F = pd.DataFrame(d.formations)
    FIN = d.b[(d.b["stage_group"] == "final") & d.b["valid"]]
    rows, top = [], []
    heat: dict[str, dict[str, float]] = {}
    for loc, g in F.groupby("location"):
        name = d.loc_name.get(loc, loc)
        heat[name] = {}
        for tier in TIERS:
            t = g[g["tier"] == tier].sort_values("strength")
            if t.empty:
                continue
            typical = t.iloc[len(t) // 2]
            ex = E[(E["location"] == loc) & (E["tier"] == tier)]
            fin = FIN[(FIN["location"] == loc) & (FIN["tier"] == tier)]
            wr = 100 * ex["win"].mean() if len(ex) else float("nan")
            heat[name][TIER_NAMES[tier]] = wr
            rows.append({"loc": loc, "Локация": name, "Уровень": TIER_NAMES[tier], "Отрядов": len(t),
                         "Сила отряда, п.п.": f"{50 * t['strength'].min():+.0f}…{50 * t['strength'].max():+.0f}",
                         "Типичный отряд (1→4)": formation_label(d, typical["slots"]),
                         "Боёв": len(ex), "Победы случайных составов %": wr,
                         "Победы лучших команд %": 100 * fin["win"].mean() if len(fin) else float("nan"),
                         "Раундов": ex["rounds"].mean() if len(ex) else float("nan"),
                         "Ничьих %": 100 * (ex["result"] == "timeout").mean() if len(ex) else float("nan")})
        for _, r in g.sort_values("strength", ascending=False).head(2).iterrows():
            top.append({"Локация": name, "Отряд (позиции 1→4)": formation_label(d, r["slots"]),
                        "Врагов": sum(1 for e in r["slots"] if e), "Сила, п.п.": 50 * r["strength"],
                        "Боёв при отборе": int(r["n"]), "Победы богов при отборе %": 100 * r["hero_wins"] / max(r["n"], 1)})
    H = pd.DataFrame(heat).T
    H = H[[TIER_NAMES[t] for t in TIERS if TIER_NAMES[t] in H.columns]]
    order = H.sort_values(H.columns[-1]).index.tolist() if not H.empty else []
    H = H.reindex(order)
    S = pd.DataFrame(rows)
    S["_l"] = S["Локация"].map({n: i for i, n in enumerate(order)})
    S["_t"] = S["Уровень"].map({TIER_NAMES[t]: i for i, t in enumerate(TIERS)})
    S = S.sort_values(["_l", "_t"]).drop(columns=["_l", "_t", "loc"])
    T = pd.DataFrame(top)
    T["_l"] = T["Локация"].map({n: i for i, n in enumerate(order)})
    T = T.sort_values(["_l", "Сила, п.п."], ascending=[True, False]).drop(columns=["_l"])
    return S, T, H


def _tier_pct(meta: dict, tier: str) -> str:
    lo, hi = (meta.get("tier_bounds") or {}).get(tier, (None, None))
    if lo is None:
        return "треть"
    return f"{round(100 * (hi - lo))}% отрядов"


POSITION_PRIOR_W = 0.02  # как в balance_bot.py


def enemy_positions_table(d: Data) -> pd.DataFrame:
    rows = []
    for path, info in d.enemy_positions.items():
        delta = {int(k): v for k, v in info.get("delta", {}).items()}
        n = {int(k): v for k, v in info.get("n", {}).items()}
        ab = {int(k): v for k, v in info.get("ability_score", {}).items()}
        if not delta:
            continue
        valid_pos = sorted(delta)
        score = {p: delta[p] + POSITION_PRIOR_W * ab.get(p, 0.0) for p in valid_pos}
        best = max(valid_pos, key=lambda p: score[p])
        best_ab = max(valid_pos, key=lambda p: (ab.get(p, 0.0), -p))
        row = {"Враг": d.name(path), "Локация": d.loc_name.get(d.enemy_info.get(path, {}).get("location", ""), ""),
               "Опасность": d.enemy_info.get(path, {}).get("danger_level", 0)}
        for p in range(4):
            row[f"Поз. {p + 1}"] = 50 * delta[p] if p in delta else float("nan")
        row["Лучшая по боям"] = best + 1
        row["По способностям"] = best_ab + 1
        row["Выигрыш, п.п."] = 50 * (score[best] - score[best_ab])
        row["Боёв (калибровка)"] = sum(n.values())
        rows.append(row)
    if not rows:
        return pd.DataFrame()
    return pd.DataFrame(rows).sort_values(["Локация", "Враг"])


def ability_value_table(d: Data) -> pd.DataFrame:
    """Эксперимент «бог без способности»: те же бои (состав, расстановка, противник) сыграны как
    обычно и с запретом одной способности. Ценность = насколько падают победы/награда без неё."""
    A = d.b[(d.b["stage_group"] == "ablation") & d.b["valid"]]
    if A.empty:
        return pd.DataFrame()
    H = d.h[d.h["stage"] == "ablation"]
    ab_uses = d.a[d.a["stage"] == "ablation"]
    rows = []
    for g in d.gods:
        G = A[A["abl_god"] == g]
        base = G[G["abl_ability"].fillna("") == ""].set_index("abl_pair")
        if base.empty:
            continue
        base_uses = ab_uses[ab_uses["id"].isin(base["id"]) & (ab_uses["owner"] == g)]
        allies_base = H[H["id"].isin(base["id"]) & (H["path"] != g)]
        for ab in d.god_info[g]["abilities"]:
            ban = G[G["abl_ability"] == ab["name"]].set_index("abl_pair")
            common = base.index.intersection(ban.index)
            if len(common) < 5:
                continue
            dw = base.loc[common, "win"].astype(float) - ban.loc[common, "win"].astype(float)
            dr = base.loc[common, "reward"] - ban.loc[common, "reward"]
            n = len(common)
            allies_ban = H[H["id"].isin(ban.loc[common, "id"]) & (H["path"] != g)]
            uses = base_uses.loc[base_uses["ability"] == ab["name"], "uses"].sum() / max(len(base), 1)
            value = 50 * dr.mean()
            se = 50 * dr.std(ddof=1) / math.sqrt(n) if n > 1 else float("nan")
            rows.append({
                "Бог": d.name(g), "Способность": ab["name"], "Ульта": "да" if ab["ultimate"] else "",
                "Пар боёв": n, "Применений/бой": uses,
                "Победы: с ней %": 100 * base.loc[common, "win"].mean(), "Победы: без неё %": 100 * ban.loc[common, "win"].mean(),
                "Ценность, п.п.": value, "± (SE)": se, "Δ побед, п.п.": 100 * dw.mean(),
                "Ульт союзников/бой: с ней": allies_base.groupby("id")["ults"].sum().mean() if len(allies_base) else float("nan"),
                "Ульт союзников/бой: без неё": allies_ban.groupby("id")["ults"].sum().mean() if len(allies_ban) else float("nan"),
                "Вердикт": _ability_verdict(value, se, bool(ab["ultimate"])),
            })
    return pd.DataFrame(rows).sort_values("Ценность, п.п.", ascending=False) if rows else pd.DataFrame()


ABILITY_OP_PP = 10.0
ABILITY_STRONG_PP = 5.0


def _ability_verdict(value: float, se: float, ultimate: bool = False) -> str:
    sig = se == se and abs(value) >= 2 * se
    if ultimate and not (sig and value >= ABILITY_STRONG_PP) and not (sig and value <= -3):
        return "ульта: в одиночном бою редко успевает накопиться"
    if value >= ABILITY_OP_PP and sig:
        return "перегружена: на ней держится бог"
    if value >= ABILITY_STRONG_PP and sig:
        return "сильная"
    if value <= -3 and sig:
        return "вредная: без неё побеждают чаще"
    if not sig and value < 3:
        return "слабая: на исход почти не влияет"
    return "нормальная"


def enemy_strength_table(d: Data) -> pd.DataFrame:
    """Сила врага: на сколько один такой враг в отряде повышает шанс поражения богов (≈ п.п.),
    по всем допустимым отрядам в лучшей расстановке (этап formations) — с поправкой на богов и локацию."""
    R = d.b[(d.b["stage_group"] == "formations") & d.b["valid"]]
    if R.empty:
        return pd.DataFrame()
    gods = d.gods
    locs = sorted(R["location"].unique())
    enemies = sorted({e for es in R["enemies"] for e in es})
    gi = {g: i for i, g in enumerate(gods)}
    li = {l: len(gods) + i for i, l in enumerate(locs)}
    ei = {e: len(gods) + len(locs) + i for i, e in enumerate(enemies)}
    X = np.zeros((len(R), len(gods) + len(locs) + len(enemies)))
    for row, (comp, loc, es) in enumerate(zip(R["comp"], R["location"], R["enemies"])):
        for g in comp:
            if g in gi:
                X[row, gi[g]] = 1.0
        X[row, li[loc]] = 1.0
        for e in es:
            X[row, ei[e]] += 1.0
    y = -R["reward"].to_numpy()
    lam = np.concatenate([np.full(len(gods), 1.0), np.full(len(locs), 1.0), np.full(len(enemies), 0.5)])
    coef = np.linalg.solve(X.T @ X + np.diag(lam), X.T @ (y - y.mean()))
    counts = X[:, len(gods) + len(locs):].sum(axis=0)
    rows = []
    for e, i in ei.items():
        info = d.enemy_info.get(e, {})
        rows.append({"path": e, "Враг": info.get("name", Path(e).stem), "Локация": d.loc_name.get(info.get("location", ""), ""),
                     "Опасность (дизайн)": info.get("danger_level", 0), "Немезис": "да" if info.get("is_nemesis") else "",
                     "Большой": "да" if info.get("is_large") else "", "Появлений": int(counts[i - len(gods) - len(locs)]),
                     "Сила, п.п.": 50 * float(coef[i])})
    df = pd.DataFrame(rows)
    known = df[df["Опасность (дизайн)"] > 0]
    if len(known) >= 3:
        k, b0 = np.polyfit(known["Опасность (дизайн)"], known["Сила, п.п."], 1)
        df["По опасности ожидается, п.п."] = np.where(df["Опасность (дизайн)"] > 0, b0 + k * df["Опасность (дизайн)"], np.nan)
        df["Отклонение, п.п."] = df["Сила, п.п."] - df["По опасности ожидается, п.п."]
        sd = float(df["Отклонение, п.п."].std())
        df["Вердикт"] = [("слишком сильный для своей опасности" if r > sd else "слишком слабый для своей опасности" if r < -sd else "")
                         if r == r else "опасность не задана" for r in df["Отклонение, п.п."]]
    return df.sort_values("Сила, п.п.", ascending=False)


def search_table(d: Data) -> pd.DataFrame:
    S = d.b[d.b["stage_group"].isin(["search", "final"]) & d.b["valid"]]
    ranking = d.meta.get("search_ranking", [])
    rows = []
    for i, item in enumerate(ranking[:25]):
        comp = tuple(sorted(item["comp"]))
        g = S[S["comp"].apply(lambda c: c == comp)]
        lo, hi = wilson(g["win"].sum(), len(g))
        rows.append({"Место": i + 1, "Состав": " · ".join(d.name(p) for p in item["order"]), "Боёв": len(g),
                     "Победы %": 100 * g["win"].mean() if len(g) else float("nan"),
                     "ДИ 95%": f"{100 * lo:.0f}–{100 * hi:.0f}" if len(g) else ""})
    return pd.DataFrame(rows)


def worst_comps(d: Data, U: pd.DataFrame, n: int = 10) -> pd.DataFrame:
    import itertools
    gods = d.gods
    mean, coef, _, _ = linear_god_model(U, gods)
    rows = []
    for c in itertools.combinations(gods, 4):
        rows.append({"Состав": " · ".join(d.name(p) for p in c), "Прогноз модели, победы %": 100 * (mean + sum(coef[g] for g in c))})
    df = pd.DataFrame(rows).sort_values("Прогноз модели, победы %")
    return df.head(n)


def orders_table(d: Data) -> pd.DataFrame:
    O = d.b[(d.b["stage_group"] == "orders") & d.b["valid"]]
    if O.empty:
        return pd.DataFrame()
    try:
        import sys
        sys.path.insert(0, str(Path(__file__).resolve().parent))
        from balance_bot import Catalog, heuristic_order
        cat = Catalog(d.cat)
    except Exception:  # noqa: BLE001
        cat = None
    rows = []
    for comp, g in O.groupby("comp"):
        # Кортежи как ключи pandas путает с мультииндексом — считаем обычными словарями.
        per: dict[tuple, dict] = {}
        for team, sub in g.groupby("team"):
            per[tuple(team)] = {"n": len(sub), "wr": float(sub["win"].mean()), "rew": float(sub["reward"].mean())}
        order = sorted(per, key=lambda t: per[t]["rew"], reverse=True)
        heur = tuple(heuristic_order(comp, cat)) if cat else None
        heur_wr = 100 * per[heur]["wr"] if heur in per else float("nan")
        best, worst = order[0], order[-1]
        rows.append({"Состав": " · ".join(d.name(p) for p in comp),
                     "Лучшая расстановка (1→4)": d.team_label(best), "Победы %": 100 * per[best]["wr"],
                     "Худшая расстановка": d.team_label(worst), "Победы % ": 100 * per[worst]["wr"],
                     "Расстановка «по приоритетам»": d.team_label(heur) if heur else "", "Её победы %": heur_wr,
                     "Боёв на расстановку": int(np.median([v["n"] for v in per.values()]))})
    return pd.DataFrame(rows)


ERR_HEAD = re.compile(r"^(SCRIPT ERROR|ERROR|WARNING): (.*)$")
FRAME = re.compile(r"\[\d+\] (\S+) \((res://[^)]+)\)")


def parse_errors(run_dir: Path) -> pd.DataFrame:
    counter: Counter = Counter()
    example: dict = {}
    for log in sorted((run_dir / "logs").glob("*.txt")):
        lines = log.read_text(encoding="utf-8", errors="replace").splitlines()
        i = 0
        while i < len(lines):
            m = ERR_HEAD.match(lines[i].strip())
            if not m:
                i += 1
                continue
            kind, msg = m.group(1), m.group(2)
            where, at_line, j = "", "", i + 1
            while j < len(lines) and j <= i + 10 and not ERR_HEAD.match(lines[j].strip()):
                f = FRAME.search(lines[j])
                if f and "balance_bot" not in f.group(2) and not where:
                    where = f"{f.group(2)} ({f.group(1)})"
                if lines[j].strip().startswith("at:") and "res://" in lines[j]:
                    at_line = re.sub(r"^Bot(\w+)\.", r"Battle.", lines[j].strip()[3:].strip())
                j += 1
            i = j
            # Утечки при выходе — от завершения процесса воркера, к игре отношения не имеют.
            if "at exit" in msg:
                continue
            where = where or at_line
            key = (kind, re.sub(r"\d+", "N", msg)[:160], where)
            counter[key] += 1
            example.setdefault(key, msg)
    rows = [{"Тип": k[0], "Сообщение": example[k][:200], "Где (код игры)": k[2] or "—", "Раз": c}
            for k, c in counter.most_common()]
    return pd.DataFrame(rows)


# ══════════════════════════════════════════════════════════════
#  Графики
# ══════════════════════════════════════════════════════════════

def _fig_to_b64(fig) -> str:
    buf = io.BytesIO()
    fig.savefig(buf, format="png", dpi=110, bbox_inches="tight")
    plt.close(fig)
    return base64.b64encode(buf.getvalue()).decode("ascii")


def _style(ax):
    ax.spines["top"].set_visible(False)
    ax.spines["right"].set_visible(False)
    ax.grid(axis="x", color="#e5e7eb", linewidth=0.8)
    ax.set_axisbelow(True)


def chart_gods(G: pd.DataFrame) -> str:
    G = G.sort_values("Вклад (модель), п.п.")
    fig, ax = plt.subplots(figsize=(8, 0.38 * len(G) + 1))
    vals = G["Вклад (модель), п.п."]
    colors = [GOOD if v > SIG_PP else BAD if v < -SIG_PP else NEUTRAL for v in vals]
    ax.barh(G["Бог"], vals, color=colors, xerr=1.96 * G["SE модели, п.п."], ecolor="#555", capsize=2)
    ax.axvline(0, color="#333", linewidth=0.8)
    ax.set_xlabel("Вклад бога в шанс победы, п.п. (модель по случайным составам)")
    _style(ax)
    return _fig_to_b64(fig)


def chart_heatmap(M: pd.DataFrame, title: str, fmt: str = "{:.0f}", cmap: str = "RdYlGn", center: float | None = None) -> str:
    fig, ax = plt.subplots(figsize=(0.9 * len(M.columns) + 3, 0.38 * len(M) + 1.2))
    vals = M.to_numpy(dtype=float)
    finite = vals[np.isfinite(vals)]
    if center is not None and finite.size:
        span = max(abs(finite.max() - center), abs(finite.min() - center), 1)
        vmin, vmax = center - span, center + span
    else:
        vmin, vmax = (finite.min(), finite.max()) if finite.size else (0, 1)
    im = ax.imshow(vals, cmap=cmap, vmin=vmin, vmax=vmax, aspect="auto")
    ax.set_xticks(range(len(M.columns)), M.columns, rotation=30, ha="right")
    ax.set_yticks(range(len(M.index)), M.index)
    for i in range(vals.shape[0]):
        for j in range(vals.shape[1]):
            if np.isfinite(vals[i, j]):
                ax.text(j, i, fmt.format(vals[i, j]), ha="center", va="center", fontsize=8, color="#111")
    ax.set_title(title, fontsize=10)
    fig.colorbar(im, ax=ax, fraction=0.03)
    return _fig_to_b64(fig)


def chart_bars(labels, values, xlabel: str, color=ACCENT) -> str:
    fig, ax = plt.subplots(figsize=(8, 0.38 * len(labels) + 1))
    ax.barh(list(labels), list(values), color=color)
    ax.set_xlabel(xlabel)
    _style(ax)
    return _fig_to_b64(fig)


def stall_table(d: Data, min_extra_rounds: float = 3.0) -> pd.DataFrame:
    """Враги, с которыми бои в их локации длиннее всего: раунды/ничьи с врагом и без."""
    R = d.b[d.b["stage_group"].isin(["explore", "formations"]) & d.b["valid"]]
    rows = []
    for loc, g in R.groupby("location"):
        for e in sorted({x for es in g["enemies"] for x in es}):
            has = g["enemies"].apply(lambda es: e in es)
            if has.sum() < 30 or (~has).sum() < 30:
                continue
            w, wo = g[has], g[~has]
            extra = w["rounds"].mean() - wo["rounds"].mean()
            if extra >= min_extra_rounds:
                rows.append({"Локация": d.loc_name.get(loc, loc), "Враг": d.name(e), "Раундов с ним": w["rounds"].mean(),
                             "Раундов без него": wo["rounds"].mean(),
                             "Ничьих с ним %": 100 * (w["result"] == "timeout").mean(),
                             "Ничьих без него %": 100 * (wo["result"] == "timeout").mean(), "_x": extra})
    if not rows:
        return pd.DataFrame()
    return pd.DataFrame(rows).sort_values("_x", ascending=False).drop(columns=["_x"])


def chart_location_compare(L: pd.DataFrame) -> str:
    L = L.sort_values("Победы %")
    y = np.arange(len(L))
    fig, ax = plt.subplots(figsize=(8, 0.42 * len(L) + 1.2))
    h = 0.27
    ax.barh(y - h, L["Сложные %"], height=h, color=BAD, label="случайные составы, сложные энкаунтеры")
    ax.barh(y, L["Победы %"], height=h, color=ACCENT, label="случайные составы, энкаунтеры всех уровней")
    ax.barh(y + h, L["Лучшие команды %"], height=h, color=GOOD, label="лучшие команды, энкаунтеры всех уровней")
    ax.set_yticks(y, L["Локация"])
    ax.set_xlabel("Победы богов, %")
    ax.set_xlim(0, 100)
    ax.legend(loc="upper center", bbox_to_anchor=(0.5, -0.08), ncol=2, fontsize=8, frameon=False)
    _style(ax)
    return _fig_to_b64(fig)


def chart_enemy_scatter(EN: pd.DataFrame) -> str:
    df = EN[EN["Опасность (дизайн)"] > 0].dropna(subset=["Угроза, п.п."])
    fig, ax = plt.subplots(figsize=(8, 5))
    ax.scatter(df["Опасность (дизайн)"], df["Угроза, п.п."], color=ACCENT, alpha=0.75)
    # Подписываем только выделяющихся: иначе 90 имён сливаются в кашу (полный список — в таблице ниже).
    if len(df) >= 3:
        k, b0 = np.polyfit(df["Опасность (дизайн)"], df["Угроза, п.п."], 1)
        xs = np.array([df["Опасность (дизайн)"].min(), df["Опасность (дизайн)"].max()])
        ax.plot(xs, b0 + k * xs, color=NEUTRAL, linewidth=1, linestyle="--", label="тренд")
        resid = df["Угроза, п.п."] - (b0 + k * df["Опасность (дизайн)"])
        labeled = df[(resid.abs() >= 15) | (df["Угроза, п.п."].abs() >= 25)]
    else:
        labeled = df
    for _, r in labeled.iterrows():
        ax.annotate(r["Враг"], (r["Опасность (дизайн)"], r["Угроза, п.п."]), fontsize=7.5, xytext=(4, 2), textcoords="offset points")
    ax.axhline(0, color="#333", linewidth=0.8)
    ax.set_xlabel("Опасность по дизайн-таблице (danger_level)")
    ax.set_ylabel("Измеренная угроза, п.п. (насколько падает шанс победы)")
    _style(ax)
    ax.grid(axis="y", color="#e5e7eb", linewidth=0.8)
    return _fig_to_b64(fig)


def chart_enemy_strength(ES: pd.DataFrame) -> str:
    df = ES[ES["Опасность (дизайн)"] > 0]
    fig, ax = plt.subplots(figsize=(8, 5))
    colors = [BAD if v == "слишком сильный для своей опасности" else GOOD if v == "слишком слабый для своей опасности" else ACCENT
              for v in df.get("Вердикт", [""] * len(df))]
    ax.scatter(df["Опасность (дизайн)"], df["Сила, п.п."], c=colors, alpha=0.8)
    if "По опасности ожидается, п.п." in df:
        xs = np.array(sorted(df["Опасность (дизайн)"].unique()))
        k, b0 = np.polyfit(df["Опасность (дизайн)"], df["Сила, п.п."], 1)
        ax.plot(xs, b0 + k * xs, color=NEUTRAL, linestyle="--", linewidth=1)
    for _, r in df.iterrows():
        if r.get("Вердикт", "") or abs(r["Сила, п.п."]) >= df["Сила, п.п."].abs().quantile(0.9):
            ax.annotate(r["Враг"], (r["Опасность (дизайн)"], r["Сила, п.п."]), fontsize=7.5, xytext=(4, 2), textcoords="offset points")
    ax.axhline(0, color="#333", linewidth=0.8)
    ax.set_xlabel("Опасность по дизайн-таблице (danger_level)")
    ax.set_ylabel("Сила: + п.п. к поражению богов за одного врага")
    _style(ax)
    ax.grid(axis="y", color="#e5e7eb", linewidth=0.8)
    return _fig_to_b64(fig)


def chart_rounds(E: pd.DataFrame) -> str:
    fig, ax = plt.subplots(figsize=(8, 3.2))
    bins = range(0, int(E["rounds"].max()) + 2)
    ax.hist(E.loc[E["win"], "rounds"], bins=bins, alpha=0.75, color=GOOD, label="победы")
    ax.hist(E.loc[~E["win"], "rounds"], bins=bins, alpha=0.6, color=BAD, label="поражения/ничьи")
    ax.set_xlabel("Раундов в бою")
    ax.set_ylabel("Боёв")
    ax.legend()
    _style(ax)
    return _fig_to_b64(fig)


# ══════════════════════════════════════════════════════════════
#  Сборка отчёта
# ══════════════════════════════════════════════════════════════

class Doc:
    def __init__(self):
        self.html: list[str] = []
        self.md: list[str] = []
        self.toc: list[tuple[str, str]] = []

    def h2(self, text: str, anchor: str) -> None:
        self.toc.append((anchor, text))
        self.html.append(f'<h2 id="{anchor}">{html.escape(text)}</h2>')
        self.md.append(f"\n## {text}\n")

    def p(self, text: str) -> None:
        self.html.append(f"<p>{_md_inline(html.escape(text))}</p>")
        self.md.append(text + "\n")

    def bullets(self, items: list[str]) -> None:
        if not items:
            return
        self.html.append("<ul>" + "".join(f"<li>{_md_inline(html.escape(i))}</li>" for i in items) + "</ul>")
        self.md.append("\n".join(f"- {i}" for i in items) + "\n")

    def img(self, b64: str, name: str, charts_dir: Path, alt: str) -> None:
        (charts_dir / f"{name}.png").write_bytes(base64.b64decode(b64))
        self.html.append(f'<figure><img alt="{html.escape(alt)}" src="data:image/png;base64,{b64}"/></figure>')
        self.md.append(f"![{alt}](charts/{name}.png)\n")

    def table(self, df: pd.DataFrame, fmt: dict | None = None, max_rows: int | None = None, note: str = "") -> None:
        if df is None or df.empty:
            self.p("_Нет данных._")
            return
        fmt = fmt or {}
        df = df.head(max_rows) if max_rows else df
        cols = list(df.columns)

        def cell(c, v):
            if isinstance(v, float) and math.isnan(v):
                return "—"
            if c in fmt:
                try:
                    return fmt[c].format(v)
                except (ValueError, TypeError):
                    return str(v)
            if isinstance(v, float):
                return f"{v:.1f}"
            return str(v) if v is not None else "—"

        head = "".join(f"<th>{html.escape(str(c))}</th>" for c in cols)
        body = "".join("<tr>" + "".join(f"<td>{html.escape(cell(c, r[c]))}</td>" for c in cols) + "</tr>"
                       for _, r in df.iterrows())
        self.html.append(f'<div class="tw"><table><thead><tr>{head}</tr></thead><tbody>{body}</tbody></table></div>')
        md = ["| " + " | ".join(str(c) for c in cols) + " |", "|" + "---|" * len(cols)]
        for _, r in df.iterrows():
            md.append("| " + " | ".join(cell(c, r[c]).replace("|", "/") for c in cols) + " |")
        self.md.append("\n".join(md) + "\n")
        if note:
            self.p(note)


def _md_inline(s: str) -> str:
    s = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", s)
    s = re.sub(r"_(.+?)_", r"<i>\1</i>", s)
    return s


def build_report(run_dir: Path) -> Path:
    run_dir = Path(run_dir)
    d = Data(run_dir)
    charts = run_dir / "charts"
    data_dir = run_dir / "data"
    charts.mkdir(exist_ok=True)
    data_dir.mkdir(exist_ok=True)
    plt.rcParams.update({"font.family": "DejaVu Sans", "font.size": 9})

    B = d.b
    V = B[B["valid"]]
    E = V[V["stage_group"] == "explore"]
    if E.empty:
        E = V[V["stage_group"] != "random_policy"]
    U = V[V["stage_group"].isin(["explore", "search"]) & ((V["stage_group"] == "explore") | (V["stage"] == "search_1"))]
    if U.empty:
        U = E

    G = god_table(d, E, U)
    PW, PN = position_matrix(d, E)
    P = pair_table(d, U)
    L = location_table(d, E)
    ST2 = stall_table(d)
    EN = enemy_table(d, E)
    AB = ability_table(d)
    EAB = enemy_ability_table(d)
    SP = spell_table(d, E)
    PC_sum, PC = policy_compare(d)
    FT, FPIV = final_tables(d)
    ST = search_table(d)
    WC = worst_comps(d, U)
    OT = orders_table(d)
    PG = per_god_table(d)
    GL = god_location_matrix(d, E)
    FS, FTOP, FH = formation_tables(d, E)
    EP = enemy_positions_table(d)
    AV = ability_value_table(d)
    ES = enemy_strength_table(d)
    ERR = parse_errors(run_dir)

    # CSV для Excel (utf-8-sig — чтобы кириллица открывалась без танцев)
    for name, df in [("gods", G), ("positions_winrate", PW), ("positions_battles", PN), ("pairs", P),
                     ("locations", L), ("enemies", EN), ("god_abilities", AB), ("enemy_abilities", EAB),
                     ("spells", SP), ("policy_vs_random", PC), ("final_teams", FT), ("final_by_location", FPIV),
                     ("search_ranking", ST), ("orders", OT), ("best_team_per_god", PG), ("god_by_location", GL),
                     ("encounters_by_location_tier", FS), ("strongest_formations", FTOP), ("winrate_location_tier", FH), ("enemy_positions", EP), ("ability_value", AV), ("enemy_strength", ES), ("stalling_enemies", ST2),
                     ("game_errors", ERR)]:
        if df is not None and not df.empty:
            df.to_csv(data_dir / f"{name}.csv", index=name in ("positions_winrate", "positions_battles", "final_by_location", "god_by_location", "winrate_location_tier"),
                      encoding="utf-8-sig")
    battles_csv = B.drop(columns=["comp"]).copy()
    battles_csv["team"] = battles_csv["team"].apply(d.team_label)
    battles_csv["enemies"] = battles_csv["enemies"].apply(lambda es: " · ".join(d.name(e) for e in es))
    battles_csv.to_csv(data_dir / "battles.csv", index=False, encoding="utf-8-sig")

    insights = make_insights(d, E, G, PW, PN, P, L, EN, AB, PC_sum, PC, FT, ERR, PG, FS, EP, AV, ES, FH)

    doc = Doc()
    meta = d.meta
    total = len(B)
    dur = meta.get("duration_sec", 0)
    doc.h2("Главное", "summary")
    doc.p(f"Прогон «{meta.get('preset', '?')}» от {meta.get('started', '?')}: **{total}** боёв "
          f"за {int(dur // 60)} мин {int(dur % 60)} с, {meta.get('workers', '?')} процессов, лимит {meta.get('max_rounds', '?')} раундов. "
          f"Разведка: {len(E)} боёв со случайными составами и расстановками богов против энкаунтеров всех уровней сложности, "
          f"победы обученного бота — **{100 * E['win'].mean():.1f}%**.")
    doc.bullets(insights)

    if not FT.empty:
        doc.h2("Лучшие команды", "best")
        doc.p("Контрольная проверка поровну по всем локациям и уровням сложности (лёгкие, средние, сложные энкаунтеры). "
              "Позиции 1→4: 1 — передняя линия.")
        doc.table(FT.drop(columns=["team"]), {"Победы %": "{:.1f}", "Лёгкие %": "{:.1f}", "Средние %": "{:.1f}",
                                               "Сложные %": "{:.1f}", "Средний раунд победы": "{:.1f}",
                                               "HP богов после победы %": "{:.0f}", "Ничьих %": "{:.1f}"})
        if not FPIV.empty:
            doc.img(chart_heatmap(FPIV, "Победы лучших команд по локациям, %", center=50), "final_by_location", charts,
                    "Победы лучших команд по локациям")
    if not PG.empty:
        doc.h2("Лучший состав с каждым богом", "per_god")
        doc.p("Для каждого бога проверены лучшие по отбору составы с ним (и команды контрольной проверки). "
              "Видно, насколько далеко даже лучший отряд с этим богом от общего топа.")
        doc.table(PG, {"Победы %": "{:.1f}"})
    if not ST.empty:
        doc.h2("Рейтинг составов (отбор)", "search")
        doc.p(f"Все {math.comb(len(d.gods), 4)} сочетаний богов прошли отбор: слабые отсеивались, сильные получали всё больше боёв. "
              "Место — по средней «награде» (победа плюс запас HP богов, с поправкой на модель при малом числе боёв), "
              "поэтому оно может не совпадать с порядком по % побед. Победы % — по всем боям состава на этапах отбора и проверки.")
        doc.table(ST, {"Победы %": "{:.1f}"})
        doc.p("Самые слабые сочетания (прогноз аддитивной модели по случайным составам — до них отбор не доходит):")
        doc.table(WC, {"Прогноз модели, победы %": "{:.1f}"})
    if not OT.empty:
        doc.h2("Расстановки", "orders")
        doc.p("Для лучших составов перебраны все 24 порядка на одних и тех же противниках. "
              "«По приоритетам» — расстановка по priority_positions богов и доступности их способностей.")
        doc.table(OT, {"Победы %": "{:.1f}", "Победы % ": "{:.1f}", "Её победы %": "{:.1f}"})

    doc.h2("Боги", "gods")
    doc.p("Разведка: случайные составы и расстановки. **Вклад (модель)** — насколько бог меняет шанс победы отряда при "
          "прочих равных (линейная модель по всем случайным составам), **Влияние** — победы с богом минус победы без него. "
          "Урон/лечение/убийства — в среднем за бой; урон без overkill.")
    doc.img(chart_gods(G), "gods_contribution", charts, "Вклад богов в победу")
    doc.table(G.drop(columns=["path", "SE, п.п.", "SE модели, п.п."]), {
        "Победы %": "{:.1f}", "Влияние, п.п.": "{:+.1f}", "Вклад (модель), п.п.": "{:+.1f}", "Урон/бой": "{:.0f}",
        "Получено урона/бой": "{:.0f}", "Лечение/бой": "{:.0f}", "Убийств/бой": "{:.2f}", "Гибнет %": "{:.0f}", "Раунд гибели": "{:.1f}",
        "Ходов/бой": "{:.1f}", "Ульт/бой": "{:.2f}", "Лучшая позиция": "{:.0f}",
        "Лёгкие %": "{:.0f}", "Средние %": "{:.0f}", "Сложные %": "{:.0f}"})

    doc.h2("Боги × позиции", "positions")
    doc.p("Процент побед в зависимости от позиции бога в отряде (разведка, случайные расстановки). Позиция 1 — передняя.")
    if not PW.empty:
        doc.img(chart_heatmap(PW, "Победы, % (бог × позиция)", center=float(100 * E["win"].mean())), "positions", charts, "Боги по позициям")
        doc.table(PW.round(1).reset_index().rename(columns={"index": "Бог"}))

    if not GL.empty:
        doc.h2("Боги × локации", "god_locations")
        doc.p("Насколько бог меняет шанс победы отряда в каждой локации: победы с ним минус победы без него (п.п., разведка). "
              "Показывает, где бог провисает, а где вытягивает. Пусто — мало боёв.")
        GLs = GL[[c for c in L.sort_values("Победы %")["Локация"] if c in GL.columns]]
        doc.img(chart_heatmap(GLs.round(1), "Вклад бога по локациям, п.п.", fmt="{:+.0f}", center=0), "god_locations", charts,
                "Вклад богов по локациям")

    doc.h2("Пары богов", "pairs")
    doc.p("Синергия — насколько пара выигрывает чаще, чем предсказывает сумма вкладов её богов (п.п.). "
          f"Только пары с ≥ {MIN_N} боями.")
    PP = P[P["Боёв"] >= MIN_N]
    doc.p("**Лучшие связки:**")
    doc.table(PP.head(12).drop(columns=["SE, п.п."]), {"Победы %": "{:.1f}", "Синергия, п.п.": "{:+.1f}"})
    doc.p("**Худшие связки:**")
    doc.table(PP.tail(12).iloc[::-1].drop(columns=["SE, п.п."]), {"Победы %": "{:.1f}", "Синергия, п.п.": "{:+.1f}"})

    doc.h2("Тактика: обученный бот против случайного", "policy")
    if PC_sum:
        doc.p(f"Одни и те же {PC_sum['n']} боёв (тот же состав, расстановка и враги) сыграны обученным ботом и ботом, "
              f"который жмёт случайную доступную способность: **{PC_sum['learned']:.1f}%** против **{PC_sum['random']:.1f}%** побед. "
              "Большая разница у бога — его сила сильно зависит от умелой игры; маленькая — играет «сам».")
        doc.table(PC, {"Обученный бот %": "{:.1f}", "Случайный бот %": "{:.1f}", "Разница, п.п.": "{:+.1f}"})
    else:
        doc.p("_Сравнение не проводилось._")

    doc.h2("Способности богов", "abilities")
    doc.p("Как часто обученный бот выбирает способность (доля ходов бога) и как часто её выбирал бы случайный бот "
          "(≈ насколько часто она вообще доступна). **Предпочтение** < 0.5 — бот её избегает (похоже, она слабее альтернатив), "
          "> 1.5 — любимая. Урон/лечение считаются только прямые; баффы/дебаффы/стойки здесь видны лишь через выбор бота и % побед.")
    if not AB.empty:
        doc.table(AB.sort_values(["Бог", "Доля ходов бога %"], ascending=[True, False]), {
            "Доля ходов бога %": "{:.1f}", "Доля у случайного бота %": "{:.1f}", "Предпочтение бота": "{:.2f}",
            "Урон/применение": "{:.1f}", "Лечение/применение": "{:.1f}", "Убийств на 100 применений": "{:.1f}",
            "Баффов/прим.": "{:.2f}", "Дебаффов/прим.": "{:.2f}", "Периодич. урон/прим.": "{:.2f}", "Оглушений на 100 прим.": "{:.0f}",
            "Победы, когда применялась %": "{:.1f}", "Вес бота (база)": "{:+.2f}"})

    if not AV.empty:
        doc.h2("Ценность способностей", "ability_value")
        doc.p("Эксперимент: для каждого бога одни и те же бои (состав, расстановка, противник) сыграны как обычно и с запретом "
              "одной его способности. **Ценность** — насколько хуже идут дела отряда без неё (≈ п.п. к шансу победы, по награде: "
              "победа + запас HP; ± — стандартная ошибка). «Перегружена» — на способности держится весь бог; «слабая» — "
              "без неё отряд выигрывает так же; «вредная» — без неё выигрывают чаще (бот её всё равно иногда жмёт, "
              "значит она выглядит полезной, но мешает). Колонки ульт союзников показывают, мешает ли способность союзникам "
              "копить величие.")
        doc.table(AV, {"Применений/бой": "{:.2f}", "Победы: с ней %": "{:.1f}", "Победы: без неё %": "{:.1f}",
                       "Ценность, п.п.": "{:+.1f}", "± (SE)": "{:.1f}", "Δ побед, п.п.": "{:+.1f}",
                       "Ульт союзников/бой: с ней": "{:.2f}", "Ульт союзников/бой: без неё": "{:.2f}"})

    doc.h2("Заклинания", "spells")
    doc.table(SP, {"Применений на 100 боёв": "{:.1f}", "Урон/применение": "{:.1f}", "Победы, когда применялось %": "{:.1f}"})

    doc.h2("Локации", "locations")
    doc.p("Победы % — случайные составы богов против энкаунтеров всех уровней (разведка); «Лучшие команды» — команды "
          "контрольной проверки; «Сложные» — случайные составы только против сложных энкаунтеров. По уровням подробнее — "
          "в разделе «Энкаунтеры».")
    doc.img(chart_location_compare(L), "locations", charts, "Локации")
    doc.table(L.drop(columns=["id"]), {"Победы %": "{:.1f}", "Лучшие команды %": "{:.1f}", "Сложные %": "{:.1f}",
                                        "Раундов": "{:.1f}", "Ничьих %": "{:.1f}", "HP богов в конце %": "{:.0f}"})
    if not ST2.empty:
        doc.p("**Что затягивает бои:** враги, с которыми бой в этой локации заметно длиннее (разведка и отбор построений).")
        doc.table(ST2, {"Раундов с ним": "{:.1f}", "Раундов без него": "{:.1f}", "Ничьих с ним %": "{:.1f}", "Ничьих без него %": "{:.1f}"})

    if not FS.empty:
        doc.h2("Энкаунтеры: лёгкие, средние, сложные", "formations")
        doc.p(f"Отряды врагов — по правилам: враги одной локации, повторы разрешены, большой враг занимает 2 клетки; "
              f"если в отряде нет врага опасности {meta.get('strong_danger', 5)}+, все 4 клетки заняты, с опасным врагом отряд может "
              "быть меньше; немезис — не больше одного"
              + "".join(f"; {n} — не больше {k}" for n, k in (meta.get("max_copies") or {}).items()) + ". "
              "Каждый враг стоит на позиции, где он эффективнее всего (см. «Позиции врагов»). "
              f"Все {meta.get('formations_total', '?')} допустимых отрядов прогнаны против случайных составов богов, по этим боям "
              "посчитана сила каждого врага (см. «Сила врагов»), сила отряда — сумма сил его врагов. В каждой локации отряды "
              "упорядочены по силе и поделены на **лёгкие** (слабейшие " + _tier_pct(meta, "easy") + "), **средние** ("
              + _tier_pct(meta, "medium") + ") и **сложные** (сильнейшие " + _tier_pct(meta, "hard") + "). "
              "Все этапы с богами играют против трёх уровней поровну.")
        if not FH.empty:
            doc.img(chart_heatmap(FH.round(1), "Победы случайных составов богов, % (локация × уровень)", center=50),
                    "location_tier", charts, "Победы по локациям и уровням сложности")
        doc.table(FS, {"Победы случайных составов %": "{:.1f}", "Победы лучших команд %": "{:.1f}",
                       "Раундов": "{:.1f}", "Ничьих %": "{:.1f}"})
        doc.p("**Самые сильные отряды каждой локации:**")
        doc.table(FTOP, {"Сила, п.п.": "{:+.0f}", "Победы богов при отборе %": "{:.0f}"})

    doc.h2("Враги", "enemies")
    doc.p("**Угроза** — на сколько п.п. падает шанс победы богов, если этот враг есть в отряде, по сравнению с отрядами "
          "той же локации без него. Отряд всегда полный, поэтому это сила врага **относительно среднего врага своей локации**: "
          "отрицательная угроза — враг слабее остальных (его место в отряде занял бы кто-то опаснее). Большие враги занимают "
          "2 клетки, так что их отряд на одного врага меньше. Сопоставлено с опасностью из дизайн-таблицы (danger_level).")
    if not EN.empty:
        doc.img(chart_enemy_scatter(EN), "enemies_threat", charts, "Опасность врагов: дизайн против измерения")
        doc.table(EN.drop(columns=["path"]), {"Победы богов с ним %": "{:.1f}", "Угроза, п.п.": "{:+.1f}", "Урон/бой": "{:.0f}",
                                               "Убийств богов/бой": "{:.2f}", "Выживает %": "{:.0f}"})
    doc.p("**Самые результативные способности врагов** (по суммарному урону в разведке):")
    doc.table(EAB, {"Урон/применение": "{:.1f}", "Убийств на 100 применений": "{:.1f}", "Урон всего": "{:.0f}"}, max_rows=25)

    if not EP.empty:
        doc.h2("Позиции врагов", "enemy_positions")
        doc.p("Измерено на боях со случайными расстановками отрядов (этап калибровки): насколько враг на этой стартовой позиции "
              "повышает шанс поражения богов по сравнению со своей средней позицией (≈ п.п., с учётом силы богов, локации и "
              "остальных врагов). «По способностям» — позиция, с которой доступна бо́льшая часть его способностей; "
              "«Выигрыш» — сколько даёт лучшая по боям позиция против неё. Большой враг стоит на клетках N и N+1.")
        doc.table(EP, {"Поз. 1": "{:+.1f}", "Поз. 2": "{:+.1f}", "Поз. 3": "{:+.1f}", "Поз. 4": "{:+.1f}",
                       "Выигрыш, п.п.": "{:.1f}"})

    doc.h2("Длительность боёв", "rounds")
    doc.img(chart_rounds(E), "rounds", charts, "Распределение длительности боёв")
    res_counts = B["result"].value_counts()
    doc.p("Исходы всех боёв прогона: " + ", ".join(f"{k} — {v}" for k, v in res_counts.items()) +
          ". timeout — бой упёрся в лимит раундов (ничья), stalled — бой завис и был прерван ботом.")

    doc.h2("Ошибки в коде игры", "errors")
    if ERR.empty:
        doc.p("Во время прогона движок не сообщил ни об одной ошибке.")
    else:
        doc.p("Ошибки и предупреждения движка, пойманные во время боёв (сгруппированы по месту в коде игры).")
        doc.table(ERR, max_rows=30)

    doc.h2("Как это посчитано", "method")
    doc.bullets([
        "Бои — настоящие: та же battle_scene.tscn и вся логика Battle/*.gd, ИИ врагов — родной. Отключены только экран, звук, анимации и паузы.",
        "За богов играет бот: выбирает заклинание (или нет), способность/ульту и цель через те же функции, что и клики игрока. "
        "Цель — эвристика (добить, сфокусировать раненого, оглушить/ослабить опасного, лечить самого слабого). "
        "Какую способность жать — выучено на исходах тысяч боёв (REINFORCE, признаки: HP отряда и своё, можно ли добить, сколько врагов, первый ли раунд).",
        "Противники: " + OPP_NAMES.get(meta.get("opponents", "uniform"), "") + " (см. «Построения врагов»).",
        "Боги — базовые: 1 уровень, без артефактов, без забвения (как в «Битве» в новой игре).",
        f"Бот не использует «Ждать», «Перечитать» и сдвиги союзников заклинаниями; лимит боя — {meta.get('max_rounds', 60)} раундов (дальше — ничья, считается не победой).",
        "ДИ 95% — доверительный интервал Уилсона; при малом числе боёв разница в несколько п.п. может быть шумом.",
        "Все таблицы лежат в data/*.csv (UTF-8, открываются в Excel), сырые результаты — stages/*/results_*.jsonl.gz, "
        "логи примеров боёв — stages/*/battle_logs/.",
    ])

    out_html = run_dir / "report.html"
    out_html.write_text(_wrap_html(doc, meta), encoding="utf-8")
    (run_dir / "report.md").write_text("# Отчёт бота баланса\n" + "\n".join(doc.md), encoding="utf-8")
    return out_html


def make_insights(d: Data, E, G, PW, PN, P, L, EN, AB, PC_sum, PC, FT, ERR, PG, FS, EP, AV=None, ES=None, FH=None) -> list[str]:
    out: list[str] = []
    if not FT.empty:
        top = FT.iloc[0]
        out.append(f"**Лучшая команда:** {top['Команда (позиции 1→4)']} — {top['Победы %']:.0f}% побед "
                   f"(ДИ {top['ДИ 95%']}) против энкаунтеров всех локаций и уровней"
                   + (f"; на сложных — {top['Сложные %']:.0f}%" if "Сложные %" in top and top["Сложные %"] == top["Сложные %"] else "") + ".")
    vk = G["Вклад (модель), п.п."]
    sig = G[(vk.abs() >= SIG_PP) & (vk.abs() >= 2 * G["SE модели, п.п."])]
    strong = sig[sig["Вклад (модель), п.п."] > 0].sort_values("Вклад (модель), п.п.", ascending=False)
    weak = sig[sig["Вклад (модель), п.п."] < 0].sort_values("Вклад (модель), п.п.")
    if not strong.empty:
        out.append("**Сильнее остальных:** " + ", ".join(f"{r['Бог']} ({r['Вклад (модель), п.п.']:+.0f} п.п.)" for _, r in strong.iterrows()) + ".")
    if not weak.empty:
        out.append("**Слабее остальных:** " + ", ".join(f"{r['Бог']} ({r['Вклад (модель), п.п.']:+.0f} п.п.)" for _, r in weak.iterrows()) + ".")
    if strong.empty and weak.empty:
        out.append("Ни один бог не выделяется статистически значимо (±5 п.п.) — пул богов ровный.")
    # Позиции: лучшая позиция не совпадает с приоритетной
    mism = []
    for _, r in G.iterrows():
        bp, prio = r["Лучшая позиция"], r["Приоритет в игре"]
        if pd.notna(bp) and prio and str(int(bp)) not in prio.split(","):
            row = PW.loc[r["Бог"]] if r["Бог"] in PW.index else None
            if row is not None:
                prio_vals = [row.get(f"Поз. {p}") for p in prio.split(",") if f"Поз. {p}" in row.index]
                prio_best = max([v for v in prio_vals if v == v], default=float("nan"))
                gain = row.get(f"Поз. {int(bp)}") - prio_best
                if gain == gain and gain >= SIG_PP:
                    mism.append(f"{r['Бог']} — лучше на позиции {int(bp)} (+{gain:.0f} п.п.), в игре рекомендованы {prio}")
    if mism:
        out.append("**Позиции расходятся с рекомендованными:** " + "; ".join(mism) + ".")
    PP = P[P["Боёв"] >= MIN_N]
    if not PP.empty:
        best, worst = PP.iloc[0], PP.iloc[-1]
        if best["Синергия, п.п."] >= SIG_PP:
            out.append(f"**Сильнейшая связка:** {best['Пара']} ({best['Синергия, п.п.']:+.0f} п.п. сверх суммы вкладов).")
        if worst["Синергия, п.п."] <= -SIG_PP:
            out.append(f"**Антисинергия:** {worst['Пара']} ({worst['Синергия, п.п.']:+.0f} п.п.).")
    if not L.empty:
        hard, easy = L.iloc[0], L.iloc[-1]
        out.append(f"**Локации:** тяжелее всего — {hard['Локация']} ({hard['Победы %']:.0f}% побед), "
                   f"легче всего — {easy['Локация']} ({easy['Победы %']:.0f}%).")
        draws = L[L["Ничьих %"] >= 3]
        if not draws.empty:
            out.append("**Затяжные бои (лимит раундов):** " + ", ".join(f"{r['Локация']} — {r['Ничьих %']:.0f}%" for _, r in draws.iterrows()) + ".")
    if not EN.empty:
        # danger_level = 0 — «не назначен» (см. CharacterResource), в сравнение с дизайном не берём.
        en = EN[(EN["Боёв с ним"] >= MIN_N) & (EN["Опасность (дизайн)"] > 0)].dropna(subset=["Угроза, п.п."])
        if len(en) >= 5:
            r_threat = en["Угроза, п.п."].rank()
            r_design = en["Опасность (дизайн)"].rank()
            rho = float(np.corrcoef(r_threat, r_design)[0, 1]) if r_design.std() > 0 else float("nan")
            out.append(f"**Враги:** самые опасные по факту — " + ", ".join(
                f"{r['Враг']} ({r['Угроза, п.п.']:+.0f} п.п., дизайн {r['Опасность (дизайн)']})" for _, r in en.head(3).iterrows()) +
                (f". Согласие с дизайн-таблицей опасности (ранговая корреляция): {rho:.2f}." if rho == rho else "."))
            slope, icpt = np.polyfit(en["Опасность (дизайн)"], en["Угроза, п.п."], 1)
            en = en.assign(resid=en["Угроза, п.п."] - (icpt + slope * en["Опасность (дизайн)"]))
            under = en[en["resid"] >= 20].sort_values("resid", ascending=False)
            over = en[en["resid"] <= -20].sort_values("resid")
            if not under.empty:
                out.append("**Опаснее, чем по дизайн-таблице:** " + ", ".join(f"{r['Враг']} (дизайн {r['Опасность (дизайн)']}, угроза {r['Угроза, п.п.']:+.0f} п.п.)" for _, r in under.iterrows()) + ".")
            if not over.empty:
                out.append("**Слабее, чем по дизайн-таблице:** " + ", ".join(f"{r['Враг']} (дизайн {r['Опасность (дизайн)']}, угроза {r['Угроза, п.п.']:+.0f} п.п.)" for _, r in over.iterrows()) + ".")
    if not AB.empty:
        avoided = AB[(AB["Предпочтение бота"] < 0.4) & (AB["Доля у случайного бота %"] >= 5)]
        if not avoided.empty:
            out.append("**Способности, которых бот избегает** (вероятно, проигрывают альтернативам): " +
                       ", ".join(f"{r['Бог']} — «{r['Способность']}»" for _, r in avoided.iterrows()) + ".")
        never = AB[(AB["Применений"] == 0)]
        if not never.empty:
            out.append("**Ни разу не применялись в разведке:** " + ", ".join(f"{r['Бог']} — «{r['Способность']}»" for _, r in never.iterrows()) + ".")
    pricey = [sp["name"] for sp in d.cat.get("spells", []) if sp.get("cost", 0) > 20 and "restart_battle" not in sp.get("effects", [])]
    if pricey:
        out.append("**Заклинания дороже максимума фантазии (20):** " + ", ".join(f"«{n}»" for n in pricey) +
                   " — в «Битве» без бонуса Библиотеки их не применить.")
    if PC_sum:
        out.append(f"**Тактика решает:** обученный бот выигрывает {PC_sum['learned']:.0f}% тех же боёв, где случайный — {PC_sum['random']:.0f}%.")
        if not PC.empty:
            dep = PC[PC["Боёв"] >= MIN_N]
            if not dep.empty:
                out.append(f"Сильнее всего от умелой игры зависят: " + ", ".join(f"{r['Бог']} ({r['Разница, п.п.']:+.0f} п.п.)" for _, r in dep.head(3).iterrows()) +
                           "; меньше всего: " + ", ".join(f"{r['Бог']} ({r['Разница, п.п.']:+.0f})" for _, r in dep.tail(2).iterrows()) + ".")
    if not PG.empty and len(PG) >= 2:
        worst = PG.iloc[-1]
        out.append(f"**Лучшие составы с каждым богом:** от {PG.iloc[0]['Победы %']:.0f}% ({PG.iloc[0]['Бог']}) до "
                   f"{worst['Победы %']:.0f}% ({worst['Бог']}: {worst['Лучший состав (позиции 1→4)']}).")
    if "tier" in E and (E["tier"] != "").any():
        by_tier = {TIER_NAMES[t]: 100 * E.loc[E["tier"] == t, "win"].mean() for t in TIERS if (E["tier"] == t).any()}
        line = "**Уровни сложности:** случайные составы богов выигрывают " + ", ".join(f"{k} — {v:.0f}%" for k, v in by_tier.items())
        if FH is not None and not FH.empty and "сложные" in FH.columns:
            hard = FH["сложные"].dropna().sort_values()
            if len(hard):
                line += (f". Тяжелее всего сложные энкаунтеры в локации {hard.index[0]} ({hard.iloc[0]:.0f}%), "
                         f"легче всего — {hard.index[-1]} ({hard.iloc[-1]:.0f}%)")
        out.append(line + ".")
    if not EP.empty:
        moved = EP[EP["Выигрыш, п.п."] >= 3].sort_values("Выигрыш, п.п.", ascending=False)
        if not moved.empty:
            out.append("**Врагам лучше стоять не там, куда «тянут» способности:** " + ", ".join(
                f"{r['Враг']} — поз. {int(r['Лучшая по боям'])} вместо {int(r['По способностям'])} (+{r['Выигрыш, п.п.']:.0f} п.п.)"
                for _, r in moved.head(8).iterrows()) + ".")
    if AV is not None and not AV.empty:
        op = AV[AV["Вердикт"].str.startswith("перегружена")]
        weak = AV[AV["Вердикт"].str.startswith(("слабая", "вредная"))].sort_values("Ценность, п.п.")
        if not op.empty:
            out.append("**Перегруженные способности** (бог без них проседает сильнее всего): " + ", ".join(
                f"{r['Бог']} — «{r['Способность']}» ({r['Ценность, п.п.']:+.0f} п.п.)" for _, r in op.iterrows()) + ".")
        if not weak.empty:
            out.append("**Слабые и вредные способности** (без них отряд не хуже): " + ", ".join(
                f"{r['Бог']} — «{r['Способность']}» ({r['Ценность, п.п.']:+.0f})" for _, r in weak.head(12).iterrows()) + ".")
    if ES is not None and not ES.empty and "Вердикт" in ES:
        strong = ES[ES["Вердикт"] == "слишком сильный для своей опасности"]
        weak_e = ES[ES["Вердикт"] == "слишком слабый для своей опасности"].sort_values("Отклонение, п.п.")
        if not strong.empty:
            out.append("**Враги сильнее своей опасности:** " + ", ".join(
                f"{r['Враг']} (опасность {r['Опасность (дизайн)']}, сила {r['Сила, п.п.']:+.0f} п.п.)" for _, r in strong.iterrows()) + ".")
        if not weak_e.empty:
            out.append("**Враги слабее своей опасности:** " + ", ".join(
                f"{r['Враг']} (опасность {r['Опасность (дизайн)']}, сила {r['Сила, п.п.']:+.0f} п.п.)" for _, r in weak_e.iterrows()) + ".")
    if not ERR.empty:
        out.append(f"**В коде игры пойманы ошибки:** {len(ERR)} видов, {int(ERR['Раз'].sum())} раз — см. раздел «Ошибки в коде игры».")
    return out


OPP_NAMES = {"tiers": "энкаунтеры трёх уровней сложности (все допустимые отряды каждой локации, поделённые по силе: лёгкие — слабейшие 50%, средние — следующие 35%, сложные — сильнейшие 15%)",
             "effective": "эффективные построения врагов (лучшие по боям в каждой локации, враги на своих лучших позициях)",
             "uniform": "случайные (все враги локации равновероятны)",
             "dangerous": "опасные (враги с высоким danger_level чаще)"}

CSS = """
:root { color-scheme: light; --fg:#1f2328; --muted:#5b6370; --line:#e3e6ea; --bg:#ffffff; --head:#f4f6f8; --accent:#3b6fb6; }
* { box-sizing: border-box; }
body { margin:0; font: 14px/1.5 -apple-system, "Segoe UI", Roboto, Arial, sans-serif; color:var(--fg); background:var(--bg); }
header { padding: 24px 32px 8px; border-bottom: 1px solid var(--line); }
header h1 { margin:0 0 4px; font-size: 22px; }
header .sub { color: var(--muted); }
nav { padding: 8px 32px; border-bottom: 1px solid var(--line); position: sticky; top: 0; background: var(--bg); z-index: 2; }
nav a { color: var(--accent); text-decoration: none; margin-right: 14px; white-space: nowrap; line-height: 2; }
main { padding: 8px 32px 48px; max-width: 1400px; }
h2 { margin-top: 36px; padding-top: 8px; border-top: 1px solid var(--line); font-size: 18px; }
.tw { overflow-x: auto; margin: 8px 0 16px; }
table { border-collapse: collapse; font-size: 12.5px; }
th, td { border: 1px solid var(--line); padding: 4px 8px; text-align: left; vertical-align: top; }
th { background: var(--head); font-weight: 600; position: sticky; top: 0; }
td { font-variant-numeric: tabular-nums; }
tbody tr:nth-child(even) td { background: #fafbfc; }
figure { margin: 8px 0 16px; }
figure img { max-width: 100%; height: auto; }
ul li { margin: 4px 0; }
@media (max-width: 700px) { header, nav, main { padding-left: 16px; padding-right: 16px; } }
"""


def _wrap_html(doc: Doc, meta: dict) -> str:
    nav = "".join(f'<a href="#{a}">{html.escape(t)}</a>' for a, t in doc.toc)
    return (f"<!doctype html><html lang='ru'><head><meta charset='utf-8'><meta name='viewport' content='width=device-width,initial-scale=1'>"
            f"<title>Отчёт бота баланса</title><style>{CSS}</style></head><body>"
            f"<header><h1>Отчёт бота баланса — режим «Битва»</h1><div class='sub'>Прогон {html.escape(str(meta.get('started', '')))} · "
            f"пресет {html.escape(str(meta.get('preset', '')))} · противники: {html.escape(OPP_NAMES.get(meta.get('opponents', 'uniform'), ''))} · "
            f"seed {html.escape(str(meta.get('seed', '')))}</div></header>"
            f"<nav>{nav}</nav><main>{''.join(doc.html)}</main></body></html>")
