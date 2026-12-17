#!/usr/bin/env python3
"""Исходные русские тексты имён — в полях с честным именем, чтобы их нельзя было показать
игроку по ошибке (третье ревью, ошибка №1):
  CharacterResource.unit_name → unit_name_ru
  AbilityResource.name        → name_ru
  ItemResource.item_name      → item_name_ru
  SpellResource.spell_name    → spell_name_ru
Старые имена в коде теперь — вычисляемые свойства, всегда возвращающие перевод.
Переименование — только в секциях .tres/.tscn, чей script — один из этих классов.
Запуск из корня проекта: python3 Tools/migrations/migrate_source_text_fields.py
"""
import os, re

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FIELDS = {
    "res://character_resource.gd": ("unit_name", "unit_name_ru"),
    "res://ability_resource.gd": ("name", "name_ru"),
    "res://Items/item_resource.gd": ("item_name", "item_name_ru"),
    "res://spell_resource.gd": ("spell_name", "spell_name_ru"),
}
SECTION = re.compile(r'^\[(?:resource|sub_resource[^\]]*)\]\r?$')


def migrate(path):
    text = open(path, encoding="utf-8", newline="").read()
    ext = {}
    for m in re.finditer(r'^\[ext_resource ([^\]]*)\]', text, re.M):
        attrs = m.group(1)
        p = re.search(r'path="([^"]+)"', attrs)
        i = re.search(r'\bid="([^"]+)"', attrs)
        if p and i and p.group(1) in FIELDS:
            ext[i.group(1)] = p.group(1)
    if not ext:
        return 0
    lines = text.split("\n")
    # границы секций
    starts = [k for k, l in enumerate(lines) if l.startswith("[")] + [len(lines)]
    changed = 0
    for a, b in zip(starts, starts[1:]):
        if not SECTION.match(lines[a]):
            continue
        script = None
        for l in lines[a + 1:b]:
            m = re.match(r'^script = ExtResource\("([^"]+)"\)', l)
            if m:
                script = ext.get(m.group(1))
        if script is None:
            continue
        old, new = FIELDS[script]
        for k in range(a + 1, b):
            if lines[k].startswith(old + " = "):
                lines[k] = new + lines[k][len(old):]
                changed += 1
    if changed:
        open(path, "w", encoding="utf-8", newline="").write("\n".join(lines))
    return changed


def main():
    files = fields = 0
    for root, dirs, fs in os.walk(ROOT):
        dirs[:] = [d for d in dirs if d not in (".git", ".godot", "build")]
        for f in fs:
            if f.endswith((".tres", ".tscn")):
                n = migrate(os.path.join(root, f))
                if n:
                    files += 1
                    fields += n
    print(f"файлов: {files}, полей переименовано: {fields}")


if __name__ == "__main__":
    main()
