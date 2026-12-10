"""Каталог всех русских текстов ресурсов: Localization/work/catalog.json.

Каждая запись: исходный русский текст (он же ключ перевода) + где он встречается.
Порядок — порядок появления в файлах, файлы сгруппированы по папкам, чтобы
переводить сцены и диалоги целиком.
"""
import json, os, re, sys
sys.path.insert(0, os.path.dirname(__file__))
from tres_text import iter_fields, TEXT_FIELDS, CYR

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
SKIP = ('.git', '.godot', '_test', 'Tools', 'Trailer_Editable', 'Trailer_RU', 'addons', 'build')


def group_of(rel):
    parts = rel.split('/')
    if parts[0] in ('Scenes', 'Dialogues') and len(parts) > 2:
        return parts[0] + '/' + parts[1]
    if parts[0] in ('Enemies', 'Nemesis') and len(parts) > 2:
        return parts[0] + '/' + parts[1]
    return parts[0] if len(parts) > 1 else 'root'


def main():
    entries = {}
    order = []
    for root, dirs, files in os.walk(ROOT):
        dirs[:] = sorted(d for d in dirs if d not in SKIP)
        for f in sorted(files):
            if not f.endswith(('.tres', '.tscn')):
                continue
            p = os.path.join(root, f)
            rel = os.path.relpath(p, ROOT).replace(os.sep, '/')
            t = open(p, encoding='utf-8').read()
            m = re.search(r'script_class="(\w+)"', t[:300])
            cls = m.group(1) if m else ''
            fields = list(iter_fields(t))
            speakers = {sec: v for fl, v, sec in fields if fl == 'speaker_name'}
            for field, value, section in fields:
                if field not in TEXT_FIELDS or not CYR.search(value):
                    continue
                e = entries.get(value)
                if e is None:
                    e = entries[value] = {'ru': value, 'group': group_of(rel), 'where': []}
                    if field == 'text' and section in speakers:
                        e['spk'] = speakers[section]
                    order.append(value)
                e['where'].append('%s:%s' % (rel, field))
                if cls == 'AbilityResource' and field in ('description', 'extra_effect_description'):
                    e.setdefault('abil', True)
                else:
                    e['abil'] = False
    out = [entries[v] for v in order]
    os.makedirs(os.path.join(ROOT, 'Localization', 'work'), exist_ok=True)
    json.dump(out, open(os.path.join(ROOT, 'Localization', 'work', 'catalog.json'), 'w', encoding='utf-8'),
              ensure_ascii=False, indent=0)
    from collections import Counter
    c = Counter(); w = Counter()
    for e in out:
        c[e['group']] += 1; w[e['group']] += len(e['ru'].split())
    for g in sorted(c):
        print('%-28s %5d строк %7d слов' % (g, c[g], w[g]))
    print('ВСЕГО', len(out), sum(w.values()))


if __name__ == '__main__':
    main()
