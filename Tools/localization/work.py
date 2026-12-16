"""Рабочие файлы перевода.

Localization/work/tr/<группа>.json: {id: {"en": ..., "es": ...}}, id = sha1(русский текст)[:10].
  python Tools/localization/work.py show <группа> [N]  — следующие N непереведённых строк (с контекстом)
  python Tools/localization/work.py add <файл.json>    — добавить переводы ({id: {en, es}}) в свою группу
  python Tools/localization/work.py status             — сколько переведено по группам
"""
import hashlib, json, os, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
WORK = os.path.join(ROOT, 'Localization', 'work')
TR = os.path.join(WORK, 'tr')


def hid(s):
    return hashlib.sha1(s.encode('utf-8')).hexdigest()[:10]


def key(e):
    """Ключ строки каталога: текст, а у строки с контекстом (Tr.tc) — «контекст\x04текст»."""
    return (e['ctx'] + '\x04' + e['ru']) if e.get('ctx') else e['ru']


def catalog():
    cat = json.load(open(os.path.join(WORK, 'catalog.json'), encoding='utf-8'))
    code = os.path.join(WORK, 'catalog_code.json')
    if os.path.exists(code):
        cat += json.load(open(code, encoding='utf-8'))
    return cat


def fname(group):
    return os.path.join(TR, group.replace('/', '__') + '.json')


def load(group):
    p = fname(group)
    return json.load(open(p, encoding='utf-8')) if os.path.exists(p) else {}


def all_tr():
    d = {}
    if os.path.isdir(TR):
        for f in os.listdir(TR):
            if f.endswith('.json'):
                d.update(json.load(open(os.path.join(TR, f), encoding='utf-8')))
    return d


def save(group, d):
    os.makedirs(TR, exist_ok=True)
    json.dump(d, open(fname(group), 'w', encoding='utf-8'), ensure_ascii=False, indent=1, sort_keys=True)


def show(group, n):
    done = all_tr()
    last_file = None
    k = 0
    for e in catalog():
        if e['group'] != group or hid(e['ru']) in done or e.get('abil'):
            continue
        f, field = e['where'][0].rsplit(':', 1)
        if f != last_file:
            print('\n##### %s' % f)
            last_file = f
        if field == 'text' and e.get('spk'):
            field = e['spk']
        print('@%s [%s]%s\n%s' % (hid(e['ru']), field, (' +%d' % (len(e['where']) - 1)) if len(e['where']) > 1 else '', e['ru']))
        k += 1
        if k >= n:
            break
    print('\n(показано %d)' % k)


def parse_txt(text):
    """Формат: '@id' на строке, затем 'EN>' текст (может быть многострочным), 'ES>' текст."""
    out = {}
    cur = None; lang = None
    for line in text.split('\n'):
        if line.startswith('@') and len(line.strip()) == 11:
            cur = line.strip()[1:]; out[cur] = {}; lang = None; continue
        if cur is None:
            continue
        if line.startswith('EN>') or line.startswith('ES>'):
            lang = line[:2].lower(); out[cur][lang] = line[3:].lstrip(' ') if line[3:4] == ' ' else line[3:]
            continue
        if lang:
            out[cur][lang] += '\n' + line
    for v in out.values():
        for k in v:
            v[k] = v[k].rstrip('\n')
    return out


def add(path):
    raw = open(path, encoding='utf-8').read()
    new = json.loads(raw) if path.endswith('.json') else parse_txt(raw)
    cat = {hid(e['ru']): e for e in catalog()}
    groups = {k: e['group'] for k, e in cat.items()}
    by = {}
    import re
    ph = re.compile(r'%[-+0-9.]*[dsfvx%]|\{[a-z_0-9]*\}|\[/?[a-z_]+[^\]]*\]')
    for k, v in new.items():
        if k not in groups:
            print('НЕТ В КАТАЛОГЕ:', k); continue
        if not (v.get('en') and v.get('es')):
            print('НЕПОЛНЫЙ:', k); continue
        ru = cat[k]['ru']
        lead = ru[:len(ru) - len(ru.lstrip())]; trail = ru[len(ru.rstrip()):]
        bad = False
        for lg in ('en', 'es'):
            v[lg] = lead + v[lg].strip() + trail
            if sorted(ph.findall(ru)) != sorted(ph.findall(v[lg])):
                print('ПОДСТАНОВКИ НЕ СОВПАДАЮТ', k, lg, ph.findall(ru), ph.findall(v[lg])); bad = True
        if bad:
            continue
        by.setdefault(groups[k], {})[k] = v
    for g, items in by.items():
        d = load(g); d.update(items); save(g, d)
    print('добавлено', sum(len(x) for x in by.values()))


def status():
    done = all_tr()
    from collections import Counter
    tot = Counter(); ok = Counter(); wt = Counter(); wo = Counter()
    for e in catalog():
        g = e['group']; w = len(e['ru'].split())
        if e.get('abil'):
            g = 'ОПИСАНИЯ СПОСОБНОСТЕЙ (позже)'
        tot[g] += 1; wt[g] += w
        if hid(e['ru']) in done:
            ok[g] += 1; wo[g] += w
    for g in sorted(tot):
        print('%-28s %5d/%-5d  слов %6d/%-6d' % (g, ok[g], tot[g], wo[g], wt[g]))
    print('ИТОГО строк %d/%d, слов %d/%d' % (sum(ok.values()), sum(tot.values()), sum(wo.values()), sum(wt.values())))


if __name__ == '__main__':
    cmd = sys.argv[1]
    if cmd == 'show':
        show(sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 40)
    elif cmd == 'add':
        add(sys.argv[2])
    elif cmd == 'status':
        status()
