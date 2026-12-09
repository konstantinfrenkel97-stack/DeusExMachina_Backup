"""Попиксельное сравнение двух наборов снимков _test/ui_snapshot (п.15 код-ревью).
python Tools/ui_snapshot_compare.py <папка_до> <папка_после> [--diff <папка>]
Печатает для каждого экрана долю отличающихся пикселей; с --diff сохраняет картинки
отличий (красным)."""
import sys, os
from PIL import Image, ImageChops
a, b = sys.argv[1], sys.argv[2]
diff_dir = sys.argv[sys.argv.index('--diff') + 1] if '--diff' in sys.argv else None
if diff_dir: os.makedirs(diff_dir, exist_ok=True)
bad = 0
for name in sorted(os.listdir(a)):
    if not name.endswith('.png'): continue
    pb = os.path.join(b, name)
    if not os.path.exists(pb): print(f'{name:28} НЕТ во втором наборе'); bad += 1; continue
    ia, ib = Image.open(os.path.join(a, name)).convert('RGB'), Image.open(pb).convert('RGB')
    if ia.size != ib.size: print(f'{name:28} разный размер'); bad += 1; continue
    d = ImageChops.difference(ia, ib).convert('L').point(lambda v: 255 if v > 24 else 0)
    n = sum(1 for v in d.getdata() if v)
    frac = n / (ia.size[0] * ia.size[1])
    print(f'{name:28} отличаются {n:7d} пикс. ({frac*100:.3f}%)')
    if n: bad += 1
    if diff_dir and n:
        red = Image.new('RGB', ia.size, (255, 0, 0))
        Image.composite(red, ia.convert('RGB'), d).save(os.path.join(diff_dir, name))
print('ИТОГО экранов с отличиями:', bad)
