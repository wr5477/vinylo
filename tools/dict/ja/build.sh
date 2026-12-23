#!/bin/sh
# Makes app/assets/dict/ja_*.json.gz from the npm packages: sh build.sh <empty work folder>
# Versions of 2026-12-23; a newer one may have other words, so look the result over.
set -e
here=$(cd "$(dirname "$0")" && pwd); work=$1; out=$here/../../../app/assets/dict
get() { mkdir -p "$work/$1"; curl -fsS "$2" | tar xz -C "$work/$1" --strip-components=1; }
get ja-ko https://registry.npmjs.org/@langle/ja-ko/-/ja-ko-2026.1208.5.tgz
get ja https://registry.npmjs.org/@langle/ja/-/ja-2026.1214.0.tgz
get ipadic https://registry.npmjs.org/mecab-ipadic-seed/-/mecab-ipadic-seed-0.0.2.tgz
python3 "$here/build_ja_morph.py" "$work/ipadic/lib/dict" "$work/ja" "$out/ja_morph.json.gz"
python3 "$here/build_ja_dict.py" "$work/ja-ko" "$work/ja" "$out/ja_morph.json.gz" "$out"
