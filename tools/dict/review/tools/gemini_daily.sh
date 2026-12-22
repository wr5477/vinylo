#!/bin/bash
# Gemini runs (no Claude tokens): Korean words, then English words. Skips done batches, stops at quota.
cd /d/dev/dict_sources/review || exit 1
PY=/c/Users/jerom/AppData/Local/Programs/Python/Python312/python.exe
$PY -I -X utf8 tools/run_gemini.py ko_words 16 547 4 >> gemini_ko_words.log 2>&1
$PY -I -X utf8 tools/run_gemini.py en_words 16 616 4 >> gemini_en_words.log 2>&1
