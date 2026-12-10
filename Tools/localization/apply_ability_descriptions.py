#!/usr/bin/env python3
"""Записывает выверенные описания способностей из Localization/work/ability_descriptions_*.json
в .tres: поле description = текст (пусто — если всё сказано строками «Урон/Цель/…»),
extra_effect_description удаляется (его содержание вошло в description).
Перевод строк файла (CRLF/LF) сохраняется. --check — только показать, что изменится."""
import glob, json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
check = "--check" in sys.argv

def esc(t: str) -> str:
    return t.replace("\\", "\\\\").replace('"', '\\"')

def set_field(body: str, key: str, value) -> str:
    """Заменяет строковое поле в секции [resource] (в т.ч. многострочное) или добавляет его."""
    pat = re.compile(r'^%s = "(?:[^"\\]|\\.)*"\n' % key, re.M | re.S)
    if value is None:
        return pat.sub("", body, count=1)
    line = '%s = "%s"\n' % (key, esc(value))
    if pat.search(body):
        return pat.sub(lambda m: line, body, count=1)
    # после name = "..." (или в начало секции)
    m = re.search(r'^name = "(?:[^"\\]|\\.)*"\n', body, re.M)
    pos = m.end() if m else 0
    return body[:pos] + line + body[pos:]

changed = 0
for f in sorted(glob.glob(os.path.join(ROOT, "Localization/work/ability_descriptions_*.json"))):
    for res, text in json.load(open(f, encoding="utf-8")).items():
        path = os.path.join(ROOT, res[len("res://"):])
        raw = open(path, encoding="utf-8", newline="").read()
        nl = "\r\n" if "\r\n" in raw else "\n"
        s = raw.replace("\r\n", "\n")
        head, sep, body = s.partition("[resource]\n")
        assert sep, path
        nb = set_field(body, "description", text)
        nb = set_field(nb, "extra_effect_description", None)
        if nb != body:
            changed += 1
            if not check:
                open(path, "w", encoding="utf-8", newline="").write((head + sep + nb).replace("\n", nl))
print(("would change" if check else "changed"), changed)
