"""Собирает Localization/en.po и Localization/es.po из переводов в Localization/work/tr/*.json.

msgid — исходный русский текст (ровно как в ресурсе/коде), msgstr — перевод.
Godot загружает .po напрямую (они перечислены в project.godot,
internationalization/locale/translations).

  python Tools/localization/build_po.py
"""
import glob, json, os, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
WORK = os.path.join(ROOT, 'Localization', 'work')
sys.path.insert(0, os.path.dirname(__file__))
import work  # noqa: E402


def po_escape(s):
    return s.replace('\\', '\\\\').replace('"', '\\"').replace('\t', '\\t').replace('\n', '\\n')


def po_str(keyword, s):
    if '\n' not in s or len(s) < 60:
        return '%s "%s"\n' % (keyword, po_escape(s))
    out = '%s ""\n' % keyword
    parts = s.split('\n')
    for i, p in enumerate(parts):
        out += '"%s"\n' % po_escape(p + ('\n' if i < len(parts) - 1 else ''))
    return out


def main():
    # Строка с контекстом (Tr.tc): id — от «контекст\x04текст», в .po — msgctxt.
    ru_by_id = {work.hid(work.key(e)): e for e in work.catalog()}
    tr = work.all_tr()
    counts = {}
    for lang in ('en', 'es'):
        lines = ['msgid ""\n', 'msgstr ""\n',
                 '"Content-Type: text/plain; charset=UTF-8\\n"\n',
                 '"Language: %s\\n"\n' % lang,
                 '"Plural-Forms: nplurals=2; plural=(n != 1);\\n"\n', '\n']
        n = 0
        seen = set()
        for hid in sorted(tr):
            e = ru_by_id.get(hid)
            ru = e['ru'] if e else None
            val = tr[hid].get(lang, '')
            if ru is None or not val or work.key(e) in seen or ru == '':
                continue
            seen.add(work.key(e))
            if e.get('ctx'):
                lines.append(po_str('msgctxt', e['ctx']))
            lines.append(po_str('msgid', ru))
            lines.append(po_str('msgstr', val))
            lines.append('\n')
            n += 1
        open(os.path.join(ROOT, 'Localization', lang + '.po'), 'w', encoding='utf-8', newline='\n').write(''.join(lines))
        counts[lang] = n
    print('en.po: %d, es.po: %d' % (counts['en'], counts['es']))


if __name__ == '__main__':
    main()
