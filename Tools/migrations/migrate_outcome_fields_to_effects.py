#!/usr/bin/env python3
"""Переносит последние legacy-поля MissionOutcome в MissionOutcome.effects (код-ревью,
«новые замечания»: исход — только структура, вся механика — в MissionEffect).

usage: migrate_outcome_fields_to_effects.py <project_root> [--dry]

Новые эффекты вставляются В НАЧАЛО effects исхода, в том порядке, в каком старый код
применял поля (поля шли раньше effects), — так порядок применения не меняется.
Правит только .tres, где есть ресурс со скриптом mission_outcome.gd и хотя бы одно
поле из LEGACY. Сохраняет окончания строк файла (CRLF/LF).
"""
import os
import re
import sys

ROOT = sys.argv[1]
DRY = "--dry" in sys.argv

LEGACY = [
    "set_mission_flag", "hero_forgetting_delta", "rum_spell_whole_team_next_battle",
    "fantasy_delta", "thoughts_delta", "max_fantasy_bonus_delta",
    "permanent_enemy_debuff_unit", "permanent_enemy_debuff_accuracy",
    "permanent_god_crit_bonus_target", "permanent_god_crit_bonus_amount",
    "permanent_god_max_hp_bonus_target", "permanent_god_max_hp_bonus_amount",
    "set_story_flag", "highest_armor_hero_permanent_crit_bonus",
    "highest_armor_hero_hp_percent_delta", "mission_fantasy_regen_per_turn_bonus",
    "next_check_difficulty_delta",
    "nemesis_buff_god", "nemesis_buff_majesty", "nemesis_buff_stat", "nemesis_buff_extra_stats",
    "nemesis_buff_location_id", "nemesis_buff_all_heroes",
    "nemesis_enemy_hp_percent", "nemesis_others_hp_percent", "nemesis_voodoo_curse_random",
    "nemesis_enemy_buffs",
    "rest_counter_delta", "rest_counter_reset", "rest_counter_fail_threshold",
    "rest_counter_fail_dialogue_path", "apply_rest_counter_initiative_penalty",
]

SCRIPTS = {
    "base": "res://Missions/Effects/mission_effect.gd",
    "flag": "res://Missions/Effects/flag_effect.gd",
    "forget": "res://Missions/Effects/forgetting_delta_effect.gd",
    "rum": "res://Missions/Effects/rum_whole_team_effect.gd",
    "fantasy": "res://Missions/Effects/fantasy_effect.gd",
    "thoughts": "res://Missions/Effects/thoughts_delta_effect.gd",
    "enemyacc": "res://Missions/Effects/permanent_enemy_accuracy_effect.gd",
    "godbonus": "res://Missions/Effects/god_bonus_effect.gd",
    "check": "res://Missions/Effects/check_difficulty_effect.gd",
    "nemhero": "res://Missions/Effects/nemesis_hero_buff_effect.gd",
    "nemenemy": "res://Missions/Effects/nemesis_enemy_effect.gd",
    "rest": "res://Missions/Effects/rest_counter_effect.gd",
}
FANTASY = {"NEXT_BATTLE": 0, "MAX_BONUS": 1, "REGEN_PER_TURN": 2}
GOD_TARGET = {"SPECIFIC": 0, "HIGHEST_ARMOR": 1}


def scan_quotes(line, in_q):
    j = 0
    while j < len(line):
        c = line[j]
        if in_q and c == "\\":
            j += 2
            continue
        if c == '"':
            in_q = not in_q
        j += 1
    return in_q


def split_blocks(lines):
    in_q = False
    starts = []
    for i, line in enumerate(lines):
        if not in_q and line.startswith("["):
            starts.append(i)
        in_q = scan_quotes(line, in_q)
    starts.append(len(lines))
    return [(starts[k], starts[k + 1]) for k in range(len(starts) - 1)]


def parse_props(lines, s, e):
    props = []
    in_q = False
    cur = None
    for i in range(s, e):
        line = lines[i]
        if not in_q:
            m = re.match(r"^([A-Za-z_][A-Za-z0-9_/]*) = (.*)$", line, re.S)
            if m:
                if cur:
                    props.append(cur)
                cur = [m.group(1), i, i, m.group(2)]
            elif cur and line.strip() != "":
                cur[2] = i
                cur[3] += line
        elif cur:
            cur[2] = i
            cur[3] += line
        in_q = scan_quotes(line, in_q)
    if cur:
        props.append(cur)
    return props


def val(props, name):
    for p in props:
        if p[0] == name:
            return p[3].strip()
    return None


def num(v):
    if v in (None, ""):
        return 0
    return float(v) if "." in v or "e" in v else int(v)


def refs_in_array(v):
    if v is None:
        return []
    inner = re.search(r"\(\[(.*)\]\)\s*$", v, re.S)
    if not inner:
        return []
    return re.findall(r'(?:SubResource|ExtResource)\("[^"]+"\)', inner.group(1))


def is_set(v):
    return v is not None and v not in ("null", '""', "false", "0", "0.0")


def build_effects(props):
    """Список (kind, [(prop, value_text)]) в порядке старого применения."""
    fx = []
    v = val(props, "set_mission_flag")
    if is_set(v):
        fx.append(("flag", [("flag", v)]))
    v = val(props, "hero_forgetting_delta")
    if v is not None and num(v) != 0:
        fx.append(("forget", [("amount", v)]))
    if val(props, "rum_spell_whole_team_next_battle") == "true":
        fx.append(("rum", []))
    v = val(props, "fantasy_delta")
    if v is not None and num(v) != 0:
        fx.append(("fantasy", [("amount", v)]))  # kind NEXT_BATTLE = 0 (по умолчанию)
    v = val(props, "thoughts_delta")
    if v is not None and num(v) != 0:
        fx.append(("thoughts", [("amount", v)]))
    v = val(props, "max_fantasy_bonus_delta")
    if v is not None and num(v) != 0:
        fx.append(("fantasy", [("kind", FANTASY["MAX_BONUS"]), ("amount", v)]))
    u, a = val(props, "permanent_enemy_debuff_unit"), val(props, "permanent_enemy_debuff_accuracy")
    if is_set(u) and a is not None and num(a) != 0:
        fx.append(("enemyacc", [("enemy", u), ("amount", a)]))
    t, a = val(props, "permanent_god_crit_bonus_target"), val(props, "permanent_god_crit_bonus_amount")
    if is_set(t) and a is not None and num(a) != 0:
        fx.append(("godbonus", [("god", t), ("crit_bonus", a)]))
    t, a = val(props, "permanent_god_max_hp_bonus_target"), val(props, "permanent_god_max_hp_bonus_amount")
    if is_set(t) and a is not None and num(a) != 0:
        fx.append(("godbonus", [("god", t), ("max_hp_bonus", a)]))
    v = val(props, "set_story_flag")
    if is_set(v) and v.strip('"').strip() != "":
        fx.append(("flag", [("flag", v), ("scope", 1)]))
    v = val(props, "highest_armor_hero_permanent_crit_bonus")
    if v is not None and num(v) != 0:
        fx.append(("godbonus", [("target", GOD_TARGET["HIGHEST_ARMOR"]), ("crit_bonus", v)]))
    v = val(props, "highest_armor_hero_hp_percent_delta")
    if v is not None and num(v) != 0:
        fx.append(("godbonus", [("target", GOD_TARGET["HIGHEST_ARMOR"]), ("hp_percent_now", v)]))
    v = val(props, "mission_fantasy_regen_per_turn_bonus")
    if v is not None and num(v) != 0:
        fx.append(("fantasy", [("kind", FANTASY["REGEN_PER_TURN"]), ("amount", v)]))
    v = val(props, "next_check_difficulty_delta")
    if v is not None and num(v) != 0:
        fx.append(("check", [("delta", v)]))
    loc = val(props, "nemesis_buff_location_id")
    if is_set(loc) and loc.strip('"').strip() != "":
        maj = val(props, "nemesis_buff_majesty")
        stat = val(props, "nemesis_buff_stat")
        extras = refs_in_array(val(props, "nemesis_buff_extra_stats"))
        buffs = ([stat] if is_set(stat) else []) + extras
        if (maj is not None and num(maj) != 0) or buffs:
            if is_set(stat) is False and extras:
                raise SystemExit("доп. баффы без основного nemesis_buff_stat — старый код давал запись "
                                 "с одним величием; разберите вручную")
            items = [("location_id", loc)]
            if val(props, "nemesis_buff_all_heroes") == "true":
                items.append(("all_heroes", "true"))
            g = val(props, "nemesis_buff_god")
            if is_set(g):
                items.append(("god", g))
            if maj is not None and num(maj) != 0:
                items.append(("majesty", maj))
            if buffs:
                items.append(("buffs", 'Array[ExtResource("%%BUFF%%")]([%s])' % ", ".join(buffs)))
            fx.append(("nemhero", items))
        items = [("location_id", loc)]
        for old, new in (("nemesis_enemy_hp_percent", "nemesis_hp_percent"),
                         ("nemesis_others_hp_percent", "others_hp_percent")):
            v = val(props, old)
            if v is not None and num(v) != 0:
                items.append((new, v))
        if val(props, "nemesis_voodoo_curse_random") == "true":
            items.append(("voodoo_curse_random", "true"))
        eb = refs_in_array(val(props, "nemesis_enemy_buffs"))
        if eb:
            items.append(("nemesis_buffs", 'Array[ExtResource("%%BUFF%%")]([%s])' % ", ".join(eb)))
        if len(items) > 1:
            fx.append(("nemenemy", items))
    else:
        for f in ("nemesis_enemy_hp_percent", "nemesis_others_hp_percent", "nemesis_voodoo_curse_random",
                  "nemesis_enemy_buffs", "nemesis_buff_majesty", "nemesis_buff_stat"):
            if is_set(val(props, f)) and val(props, f) not in ("Array[ExtResource(\"%s\")]([])",):
                print("  ! %s без nemesis_buff_location_id — старый код его игнорировал, не переносится" % f)
    items = []
    for old, new in (("rest_counter_delta", "delta"), ("rest_counter_fail_threshold", "fail_threshold")):
        v = val(props, old)
        if v is not None and num(v) != 0:
            items.append((new, v))
    if val(props, "rest_counter_reset") == "true":
        items.append(("reset", "true"))
    v = val(props, "rest_counter_fail_dialogue_path")
    if is_set(v):
        items.append(("fail_dialogue_path", v))
    if val(props, "apply_rest_counter_initiative_penalty") == "true":
        items.append(("initiative_penalty", "true"))
    if items:
        fx.append(("rest", items))
    return fx


def process(path):
    raw = open(path, "rb").read().decode("utf-8")
    crlf = "\r\n" in raw
    text = raw.replace("\r\n", "\n")
    parts = text.split("\n")
    lines = [l + "\n" for l in parts[:-1]] + ([parts[-1]] if parts[-1] != "" else [])
    blocks = split_blocks(lines)
    ext_by_path = {}
    for s, e in blocks:
        m = re.match(r'^\[ext_resource type="Script"(?: uid="[^"]*")? path="([^"]+)" id="([^"]+)"\]', lines[s])
        if m:
            ext_by_path[m.group(1)] = m.group(2)
    outcome_ext = ext_by_path.get("res://Missions/mission_outcome.gd")
    if not outcome_ext:
        return None
    existing_ids = set(re.findall(r'id="([^"]+)"', text))
    need_ext = {}

    def ext_id(key):
        p = SCRIPTS[key] if key in SCRIPTS else key
        if p in ext_by_path:
            return ext_by_path[p]
        if p not in need_ext:
            nid = "fx2_" + os.path.splitext(os.path.basename(p))[0]
            assert nid not in existing_ids, nid
            need_ext[p] = nid
        return need_ext[p]

    plan = []
    last_ext_plan = -1
    n_fx = 0
    for s, e in blocks:
        head = lines[s]
        if head.startswith("[ext_resource"):
            plan.append(lines[s:e])
            last_ext_plan = len(plan) - 1
            continue
        if not (head.startswith("[sub_resource") or head.startswith("[resource]")):
            plan.append(lines[s:e])
            continue
        props = parse_props(lines, s + 1, e)
        if val(props, "script") != 'ExtResource("%s")' % outcome_ext or not any(p[0] in LEGACY for p in props):
            plan.append(lines[s:e])
            continue
        assert head.startswith("[sub_resource"), "исход верхнего уровня: %s" % path
        oid = re.search(r'id="([^"]+)"', head).group(1)
        fx = build_effects(props)
        drop = set()
        for p in props:
            if p[0] in LEGACY:
                drop.update(range(p[1], p[2] + 1))
        body = [lines[i] for i in range(s, e) if i not in drop]
        new_refs = []
        for k, (kind, items) in enumerate(fx, 1):
            eid = "fx2_%s_%d" % (oid, k)
            assert eid not in existing_ids, eid
            xid = ext_id(kind)
            blk = ['[sub_resource type="Resource" id="%s"]\n' % eid, 'script = ExtResource("%s")\n' % xid]
            for name, v in items:
                v = str(v)
                if "%BUFF%" in v:
                    v = v.replace("%BUFF%", buff_ext(ext_by_path, need_ext, existing_ids))
                blk.append("%s = %s\n" % (name, v))
            blk.append('metadata/_custom_type_script = ExtResource("%s")\n' % xid)
            blk.append("\n")
            plan.append(blk)
            new_refs.append('SubResource("%s")' % eid)
        n_fx += len(fx)
        if new_refs:
            eff_i = next((i for i, l in enumerate(body) if l.startswith("effects = ")), None)
            if eff_i is not None:
                old = refs_in_array(body[eff_i].strip()[len("effects = "):])
                # многострочного effects не бывает: ссылки на под-ресурсы в одной строке
                assert body[eff_i].rstrip("\n").endswith("])"), path
                tid = re.match(r'effects = Array\[ExtResource\("([^"]+)"\)\]', body[eff_i]).group(1)
                body[eff_i] = 'effects = Array[ExtResource("%s")]([%s])\n' % (tid, ", ".join(new_refs + old))
            else:
                line = 'effects = Array[ExtResource("%s")]([%s])\n' % (ext_id("base"), ", ".join(new_refs))
                ins = next((i for i, l in enumerate(body) if l.startswith("metadata/_custom_type_script")), None)
                if ins is None:
                    ins = len(body)
                    while ins > 1 and body[ins - 1].strip() == "":
                        ins -= 1
                body.insert(ins, line)
        plan.append(body)
    if n_fx == 0 and not need_ext:
        # поля были, но все пустые/нулевые — просто убраны
        pass
    if need_ext:
        last = plan[last_ext_plan]
        j = len(last)
        while j > 0 and last[j - 1].strip() == "":
            j -= 1
        add = ['[ext_resource type="Script" path="%s" id="%s"]\n' % (p, i) for p, i in need_ext.items()]
        plan[last_ext_plan] = last[:j] + add + last[j:]
    result = "".join("".join(b) for b in plan)
    if result == text:
        return None
    if crlf:
        result = result.replace("\n", "\r\n")
    if not DRY:
        open(path, "wb").write(result.encode("utf-8"))
    return n_fx


def buff_ext(ext_by_path, need_ext, existing_ids):
    for p, i in ext_by_path.items():
        if p.endswith("/buff_entry.gd"):
            return i
    raise SystemExit("нет ext_resource buff_entry.gd")


total = files = 0
for dp, dn, fn in os.walk(ROOT):
    if "/." in dp or "/_test" in dp:
        continue
    for f in sorted(fn):
        if f.endswith(".tres"):
            p = os.path.join(dp, f)
            n = process(p)
            if n is not None:
                files += 1
                total += n
                print("%3d  %s" % (n, os.path.relpath(p, ROOT)))
print("files=%d effects=%d" % (files, total))
