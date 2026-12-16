#!/usr/bin/env python3
"""ИИ врага — ресурс EnemyAI в самом .tres врага (CharacterResource.ai) вместо двух полей
ai_script (скрипт) и ai_rule (WeightedAI):
  ai_script = ExtResource("X")  → [sub_resource] со script = ExtResource("X"), ai = SubResource(...)
  ai_rule = SubResource("Y")    → ai = SubResource("Y")
Скрипты-обёртки, которые только вызывали случайный выбор, заменяются ресурсом RandomAI с
нужным policy (тот же вариант случайного выбора), сами файлы удаляются.

Запуск из корня проекта: python3 Tools/migrations/migrate_enemy_ai_to_resource.py
"""
import os, re

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
# обёртка → RandomAI.Policy (номер в перечислении)
POLICY = {"FIRST_VALID": 0, "RANDOM_TARGET": 1, "RANDOM_PICK": 2, "ARENA": 3, "ARENA_WITH_ALLIES": 4, "PASS": 5}
WRAPPERS = {
    "attacking_titan": "RANDOM_TARGET", "lernaean_lion": "RANDOM_TARGET", "oni_warrior": "RANDOM_TARGET",
    "bird_knife_wings": "FIRST_VALID", "cupid": "FIRST_VALID", "princess": "FIRST_VALID", "wizard": "FIRST_VALID",
    "draugr_berserk": "RANDOM_PICK", "draugr_raider": "RANDOM_PICK", "sailor": "RANDOM_PICK", "utoplennitsa": "RANDOM_PICK",
    "dwarf_shield": "ARENA", "golem": "ARENA", "dwarf_smith": "ARENA_WITH_ALLIES", "kobold": "ARENA_WITH_ALLIES",
    "boulder": "PASS",
}


def migrate(path):
    text = open(path, encoding="utf-8", newline="").read()
    if "[resource]" not in text:
        return False
    head, body = text.split("[resource]", 1)
    nl = "\r\n" if "\r\n" in text else "\n"
    changed = False
    m = re.search(r'^ai_rule = (SubResource\("[^"]+"\))\r?$', body, re.M)
    if m:
        body = body.replace(m.group(0), "ai = " + m.group(1))
        changed = True
    m = re.search(r'^ai_script = ExtResource\("([^"]+)"\)\r?$', body, re.M)
    if m:
        ext_id = m.group(1)
        em = re.search(r'^\[ext_resource ([^\]]*)id="' + re.escape(ext_id) + r'"\]\r?$', head, re.M)
        if not em:
            raise SystemExit(f"{path}: нет ext_resource {ext_id}")
        script_path = re.search(r'path="([^"]+)"', em.group(0)).group(1)
        stem = os.path.basename(script_path)[:-len("_logic.gd")] if script_path.endswith("_logic.gd") else ""
        extra = ""
        if stem in WRAPPERS:
            # тот же ext_resource теперь указывает на RandomAI
            new_ext = f'[ext_resource type="Script" path="res://Enemy_logic/random_ai.gd" id="{ext_id}"]'
            head = head.replace(em.group(0), new_ext)
            extra = f"policy = {POLICY[WRAPPERS[stem]]}{nl}"
        sub = f'[sub_resource type="Resource" id="enemy_ai"]{nl}script = ExtResource("{ext_id}"){nl}{extra}{nl}'
        head = head.rstrip("\r\n") + nl + nl + sub
        body = body.replace(m.group(0), 'ai = SubResource("enemy_ai")')
        changed = True
    if changed:
        open(path, "w", encoding="utf-8", newline="").write(head + "[resource]" + body)
    return changed


def main():
    n = 0
    for root, dirs, files in os.walk(ROOT):
        dirs[:] = [d for d in dirs if d not in (".git", ".godot")]
        for f in files:
            if f.endswith(".tres") and migrate(os.path.join(root, f)):
                n += 1
    removed = 0
    for stem in WRAPPERS:
        for ext in ("_logic.gd", "_logic.gd.uid"):
            p = os.path.join(ROOT, "Enemy_logic", stem + ext)
            if os.path.exists(p):
                os.remove(p)
                removed += 1
    print(f"врагов переведено: {n}, файлов-обёрток удалено: {removed}")


if __name__ == "__main__":
    main()
