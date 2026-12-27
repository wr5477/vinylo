"""Puts the endings and particles of build_ko_dict.py (C_FIN, U_FIN, PARTICLES …) into app/assets/dict/ko_en.json.gz
without the sources a full build needs: only the table "r" changes.

  python3 tools/dict/ko/refresh_endings.py
"""
import gzip
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from build_ko_dict import build_rest  # noqa: E402

P = Path(__file__).parents[3] / 'app/assets/dict/ko_en.json.gz'
d = json.loads(gzip.decompress(P.read_bytes()))
d['r'] = build_rest()
P.write_bytes(gzip.compress(json.dumps(d, ensure_ascii=False, separators=(',', ':')).encode(), 9, mtime=0))
