#!/usr/bin/env python3
"""Неизменяемые id ресурсов игры.

Логика игры ссылается на способности, заклинания, персонажей, предметы и эссенции только по
полю `id` — оно не зависит ни от языка, ни от текста, ни от места файла. Скрипт:

  1. Находит все .tres этих классов.
  2. Тем, у кого `id` ещё нет, выдаёт id из пути (папка юнита + имя файла) и вписывает его
     в .tres. Уже выданный id НИКОГДА не меняется: переименовали или перенесли файл —
     id остаётся прежним.
  3. Пишет индекс Scripts/resource_ids.gd: id → путь к файлу (его читает GameRegistry).

Запуск из корня проекта:  python3 Tools/ids/assign_ids.py          — выдать id и обновить индекс
                          python3 Tools/ids/assign_ids.py --check  — только проверить (код 1 при
                                                                     расхождениях)
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
INDEX_PATH = os.path.join(ROOT, "Scripts", "resource_ids.gd")

# Скрипт класса → вид ресурса
CLASSES = {
    "ability_resource.gd": "ability",
    "spell_resource.gd": "spell",
    "character_resource.gd": "character",
    "Items/item_resource.gd": "item",
    "essence_resource.gd": "essence",
    "Missions/mission_resource.gd": "mission",
    "thoughts_resource.gd": "currency",
    "location_resource.gd": "location",
}
# Особые случаи (иначе id совпали бы)
OVERRIDES = {
    "Enemies/Book/Myth/myth.tres": "book_myth",
}
SKIP_DIRS = {".git", ".godot", "Trailer_Editable", "Trailer_RU"}

ID_RE = re.compile(r'^id = &"([^"]*)"\s*$', re.M)


def slug(s: str) -> str:
    s = s.lower()
    s = re.sub(r"[^a-z0-9_]+", "_", s)
    return s.strip("_")


def default_id(rel: str, kind: str) -> str:
    if rel in OVERRIDES:
        return OVERRIDES[rel]
    folder = slug(os.path.basename(os.path.dirname(rel)))
    stem = slug(os.path.splitext(os.path.basename(rel))[0])
    if kind == "ability":
        return f"{folder}.{stem}"
    if kind == "character":
        return folder if stem == folder else f"{folder}.{stem}"
    return f"{kind}.{stem}"


def main_script_class(text: str):
    if "[resource]" not in text:
        return None
    ext = {}
    for m in re.finditer(r"\[ext_resource ([^\]]*)\]", text):
        attrs = dict(re.findall(r'(\w+)="([^"]*)"', m.group(1)))
        if "id" in attrs and "path" in attrs:
            ext[attrs["id"]] = attrs["path"].replace("res://", "")
    body = text.split("[resource]", 1)[1]
    sm = re.search(r'^script = ExtResource\("([^"]+)"\)', body, re.M)
    if not sm:
        return None
    return CLASSES.get(ext.get(sm.group(1), ""))


def scan():
    found = []  # (rel, kind, text)
    for root, dirs, files in os.walk(ROOT):
        dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS)
        for f in sorted(files):
            if not f.endswith(".tres"):
                continue
            p = os.path.join(root, f)
            rel = os.path.relpath(p, ROOT).replace(os.sep, "/")
            with open(p, "r", encoding="utf-8", newline="") as fh:
                text = fh.read()
            kind = main_script_class(text)
            if kind:
                found.append((rel, kind, text))
    return found


def current_id(text: str):
    body = text.split("[resource]", 1)[1]
    m = ID_RE.search(body)
    return m.group(1) if m else None


def insert_id(text: str, new_id: str) -> str:
    head, body = text.split("[resource]", 1)
    nl = "\r\n" if "\r\n" in text else "\n"
    body = re.sub(r'^(script = ExtResource\("[^"]+"\))(\r?\n)',
                  lambda m: f'{m.group(1)}{m.group(2)}id = &"{new_id}"{m.group(2)}', body, count=1, flags=re.M)
    return head + "[resource]" + body


def render_index(entries):
    lines = [
        "class_name ResourceIds",
        "extends RefCounted",
        "## СГЕНЕРИРОВАНО Tools/ids/assign_ids.py — не править вручную.",
        "## id ресурса → путь к файлу. id выдаётся один раз и хранится в самом .tres (поле id);",
        "## путь здесь обновляется при каждом запуске скрипта. Читать через GameRegistry.",
        "",
        "const KINDS := {",
    ]
    for i, (rid, rel, kind) in enumerate(entries):
        lines.append(f'\t&"{rid}": &"{kind}",')
    lines.append("}")
    lines.append("")
    lines.append("const PATHS := {")
    for rid, rel, kind in entries:
        lines.append(f'\t&"{rid}": "res://{rel}",')
    lines.append("}")
    return "\n".join(lines) + "\n"


def main():
    check = "--check" in sys.argv
    found = scan()
    entries = []
    problems = []
    changed = 0
    for rel, kind, text in found:
        rid = current_id(text)
        if not rid:
            rid = default_id(rel, kind)
            if check:
                problems.append(f"нет id: {rel}")
            else:
                new_text = insert_id(text, rid)
                if new_text == text:
                    problems.append(f"не удалось вписать id: {rel}")
                    continue
                with open(os.path.join(ROOT, rel), "w", encoding="utf-8", newline="") as fh:
                    fh.write(new_text)
                changed += 1
        if not re.fullmatch(r"[a-z0-9_]+(\.[a-z0-9_]+)*", rid):
            problems.append(f"недопустимый id {rid!r}: {rel}")
        entries.append((rid, rel, kind))
    seen = {}
    for rid, rel, kind in entries:
        if rid in seen:
            problems.append(f"id {rid!r} повторяется: {seen[rid]} и {rel}")
        seen[rid] = rel
    entries.sort()
    index = render_index(entries)
    old = open(INDEX_PATH, encoding="utf-8").read() if os.path.exists(INDEX_PATH) else ""
    if old != index:
        if check:
            problems.append("Scripts/resource_ids.gd устарел — запустите Tools/ids/assign_ids.py")
        else:
            with open(INDEX_PATH, "w", encoding="utf-8", newline="\n") as fh:
                fh.write(index)
    for p in problems:
        print("ПРОБЛЕМА:", p)
    print(f"ресурсов: {len(entries)}, выдано новых id: {changed}, проблем: {len(problems)}")
    sys.exit(1 if problems else 0)


if __name__ == "__main__":
    main()
