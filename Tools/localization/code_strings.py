"""Русские строки в GDScript-коде.

  python Tools/localization/code_strings.py scan     — разобрать все .gd, записать
        Localization/work/code_scan.json (каждое вхождение с решением) и
        Localization/work/catalog_code.json (уникальные строки для перевода, группа code/<файл>)
  python Tools/localization/code_strings.py report   — сводка: что будет обёрнуто, что пропущено и почему
  python Tools/localization/code_strings.py apply    — обернуть отобранные литералы в Tr.t("…")

Решение по каждому литералу:
  wrap   — текст для игрока: оборачивается в Tr.t() (перевод в момент показа/сборки строки);
  log    — print/push_warning/assert и т.п.: не переводим;
  key    — литерал участвует в логике (сравнение, match, has/get/...):
           НЕ оборачиваем ни одно вхождение такого текста, перевод — в месте показа;
  dictkey — ключ словаря / ветка match: не оборачиваем это вхождение (другие — можно);
  manual — помечено вручную (#tr-skip в строке).
"""
import hashlib, json, os, re, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
WORK = os.path.join(ROOT, 'Localization', 'work')
CY = re.compile('[А-Яа-яЁё]')
SKIP_DIRS = ('_test/', 'addons/', '.godot/', 'Tools/')
LOG_CALLS = re.compile(r'\b(print|prints|printt|printerr|print_rich|print_debug|push_warning|push_error|assert)\s*\(')
KEY_BEFORE = re.compile(r'(==|!=|\bin|\bhas|\bhas_key|\bbegins_with|\bends_with|\bcontains|\bfind|\brfind|\berase|\bget|\bcount|\bhas_meta|\bget_meta|\bset_meta|\bkeys|\bremove_at|\bmatch)\s*\(?\s*\[?\s*$')


def hid(s):
    return hashlib.sha1(s.encode('utf-8')).hexdigest()[:10]


def unescape(s):
    out = []; i = 0
    while i < len(s):
        c = s[i]
        if c == '\\' and i + 1 < len(s):
            n = s[i + 1]
            out.append({'n': '\n', 't': '\t', '"': '"', "'": "'", '\\': '\\'}.get(n, '\\' + n)); i += 2
        else:
            out.append(c); i += 1
    return ''.join(out)


def tokenize_line(line):
    """Строковые литералы строки (без комментария): [(start, end, quote, prefix, raw_body)]."""
    res = []; i = 0; n = len(line)
    while i < n:
        c = line[i]
        if c == '#':
            break
        if c in '"\'':
            if line.startswith(c * 3, i):  # многострочные """ ... """ в одной строке не встречаются — пропускаем
                return res, True
            prefix = line[i - 1] if i > 0 and line[i - 1] in '&^' else ''
            j = i + 1
            while j < n and line[j] != c:
                j += 2 if line[j] == '\\' else 1
            if j >= n:
                # строка продолжается на следующей строке файла — такие обрабатываем вручную
                res.append((i - len(prefix), n, c, 'multiline', line[i + 1:]))
                return res, True
            res.append((i - len(prefix), j + 1, c, prefix, line[i + 1:j]))
            i = j + 1
            continue
        i += 1
    return res, False


def in_function(lines, idx):
    """Литерал внутри тела функции (не в const/var уровня класса и не в @export)."""
    line = lines[idx]
    if re.match(r'^\s*(const|@export|@export_\w+|enum|signal)\b', line):
        return False
    if re.match(r'^\s*(static\s+)?func\b', line):
        return False  # значения по умолчанию в сигнатуре должны быть константами
    for k in range(idx, -1, -1):
        l = lines[k]
        if not l.strip() or l.lstrip().startswith('#'):
            continue
        if re.match(r'^\s*(static\s+)?func\b', l):
            return True
        if not l[:1].isspace() and k != idx:
            # первая непустая строка без отступа выше нас — объявление уровня класса
            return bool(re.match(r'^(static\s+)?func\b', l))
        if k == idx and not l[:1].isspace():
            return False
    return False


def is_static_context(lines, idx):
    for k in range(idx, -1, -1):
        m = re.match(r'^(static\s+)?func\b', lines[k])
        if m:
            return bool(m.group(1))
        if re.match(r'^(class|const|var|@|signal|enum)\b', lines[k]):
            return False
    return False


def classify(line, start, end, prefix):
    if prefix == 'multiline':
        return 'multiline'
    if prefix:
        return 'key'
    if '#tr-skip' in line:
        return 'manual'
    if LOG_CALLS.search(line[:start]):
        return 'log'
    before = line[:start].rstrip()
    after = line[end:].lstrip()
    if KEY_BEFORE.search(before):
        return 'key'
    if after.startswith('==') or after.startswith('!=') or after.startswith(' in ') or after.startswith('in '):
        return 'key'
    # ключ словаря или ветка match:  "текст": …
    if after.startswith(':') and not after.startswith(':='):
        return 'dictkey'
    # уже обёрнуто
    if re.search(r'(\btr|Tr\.[tf]|TranslationServer\.translate|tr_n)\s*\(\s*$', before):
        return 'done'
    return 'wrap'


def scan():
    occ = []
    for dirpath, _, files in os.walk(ROOT):
        rel_dir = os.path.relpath(dirpath, ROOT).replace('\\', '/') + '/'
        if rel_dir.startswith(SKIP_DIRS) or '/.godot/' in '/' + rel_dir:
            continue
        for fn in sorted(files):
            if not fn.endswith('.gd'):
                continue
            rel = (rel_dir + fn).lstrip('./') if rel_dir != './' else fn
            lines = open(os.path.join(dirpath, fn), encoding='utf-8').read().split('\n')
            in_doc = False
            for idx, line in enumerate(lines):
                if '"""' in line:
                    if line.count('"""') == 1:
                        in_doc = not in_doc
                    continue
                if in_doc:
                    continue
                toks, _ = tokenize_line(line)
                for (s, e, q, prefix, body) in toks:
                    text = unescape(body)
                    if not CY.search(text):
                        continue
                    dec = classify(line, s, e, prefix)
                    if dec == 'wrap' and not in_function(lines, idx):
                        dec = 'classlevel'
                    occ.append({'file': rel, 'line': idx + 1, 'col': s, 'end': e, 'ru': text,
                                'quote': q, 'decision': dec,
                                'static': is_static_context(lines, idx), 'src': line.strip()[:160]})
    # текст, хоть раз участвующий в логике, не оборачиваем нигде
    key_texts = {o['ru'] for o in occ if o['decision'] == 'key'}
    for o in occ:
        if o['decision'] == 'wrap' and o['ru'] in key_texts:
            o['decision'] = 'key'
    json.dump(occ, open(os.path.join(WORK, 'code_scan.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    cat = {}
    for o in occ:
        if o['decision'] not in ('wrap', 'done', 'key', 'dictkey', 'classlevel'):
            continue
        e = cat.setdefault(o['ru'], {'ru': o['ru'], 'group': 'code/' + o['file'].rsplit('/', 1)[0] if '/' in o['file'] else 'code/root',
                                     'where': [], 'abil': False, 'code': True})
        e['where'].append('%s:%d' % (o['file'], o['line']))
    json.dump(list(cat.values()), open(os.path.join(WORK, 'catalog_code.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    from collections import Counter
    print('вхождений', len(occ), Counter(o['decision'] for o in occ))
    print('уникальных строк в catalog_code', len(cat))


def report():
    occ = json.load(open(os.path.join(WORK, 'code_scan.json'), encoding='utf-8'))
    want = sys.argv[2] if len(sys.argv) > 2 else 'key'
    for o in occ:
        if o['decision'] == want:
            print('%s:%d  %s' % (o['file'], o['line'], o['src']))


def apply():
    occ = json.load(open(os.path.join(WORK, 'code_scan.json'), encoding='utf-8'))
    by_file = {}
    for o in occ:
        if o['decision'] == 'wrap':
            by_file.setdefault(o['file'], []).append(o)
    total = 0
    for rel, items in by_file.items():
        p = os.path.join(ROOT, rel)
        raw = open(p, encoding='utf-8', newline='').read()
        nl = '\r\n' if '\r\n' in raw else '\n'
        lines = raw.split(nl)
        for o in sorted(items, key=lambda x: (x['line'], -x['col'])):
            pass
        for o in sorted(items, key=lambda x: (-x['line'], -x['col'])):
            ln = lines[o['line'] - 1]
            lit = ln[o['col']:o['end']]
            assert unescape(lit[1:-1]) == o['ru'], (rel, o['line'], lit)
            lines[o['line'] - 1] = ln[:o['col']] + 'Tr.t(' + lit + ')' + ln[o['end']:]
            total += 1
        open(p, 'w', encoding='utf-8', newline='').write(nl.join(lines))
    print('обёрнуто', total, 'в', len(by_file), 'файлах')


if __name__ == '__main__':
    {'scan': scan, 'report': report, 'apply': apply}[sys.argv[1]]()
