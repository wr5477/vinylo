"""How far the review is: per task, batches done (checker OK), failing, to do.

  python -I -X utf8 status.py
"""
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
CHECK = {'ko_words': 'check_ko', 'en_words': 'check_en', 'ko_idioms': 'check_ki', 'en_idioms': 'check_ei'}

for task, mod in CHECK.items():
    src = os.path.join(ROOT, task)
    if not os.path.isdir(src):
        print(f'{task}: no batches yet')
        continue
    try:
        problems = __import__(mod).problems
    except ImportError:
        print(f'{task}: no checker yet')
        continue
    done, bad, todo = [], [], []
    for name in sorted(os.listdir(src)):
        dst = os.path.join(ROOT, 'out', task, name)
        if not os.path.exists(dst):
            todo.append(name)
            continue
        try:
            ok = not problems(json.load(open(os.path.join(src, name), encoding='utf-8')),
                              json.load(open(dst, encoding='utf-8')))
        except ValueError:
            ok = False
        (done if ok else bad).append(name)
    first = lambda xs: ' '.join(x[6:10] for x in xs[:12]) + (' …' if len(xs) > 12 else '')  # noqa: E731
    print(f'{task}: {len(done)} done, {len(bad)} failing [{first(bad)}], {len(todo)} todo [{first(todo)}]')
for log in sorted(f for f in os.listdir(ROOT) if f.startswith('gemini_') and f.endswith('.log')):
    p = os.path.join(ROOT, log)
    age = (time.time() - os.path.getmtime(p)) / 60
    tail = open(p, encoding='utf-8', errors='replace').read().strip().splitlines()[-1:]
    print(f'{log}: last write {age:.0f} min ago: {tail[0] if tail else ""}')
