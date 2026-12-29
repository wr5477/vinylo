"""Puts the endings and particles of build_ko_dict.py (C_FIN, U_FIN, PARTICLES …) and YIELD into
app/assets/dict/ko_en.json.gz without the sources a full build needs: only the tables "r" and "yd" change, and the
base 가 that older builds gave 가늘다 goes.

  python3 tools/dict/ko/refresh_endings.py
"""
import gzip
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from build_ko_dict import YIELD, build_rest  # noqa: E402
from hangul import jamo  # noqa: E402

P = Path(__file__).parents[3] / 'app/assets/dict/ko_en.json.gz'
d = json.loads(gzip.decompress(P.read_bytes()))
d['r'], d['yd'] = build_rest(), YIELD
ga = jamo('가')
d['b'][ga] = [x for x in d['b'][ga] if x != ['가늘다', 'd']]
P.write_bytes(gzip.compress(json.dumps(d, ensure_ascii=False, separators=(',', ':')).encode(), 9, mtime=0))
