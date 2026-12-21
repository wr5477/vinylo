"""Gemini for the dictionary scripts: JSON answers, several keys, a cache on disk.

Keys are read from the key files and never printed. A key whose daily quota for a model is spent
(HTTP 429, a PerDay quota) is not tried with that model again in this run; a per-minute 429 waits.
A model busy (503) for a while hands over to the next. Every answer is kept in the cache file keyed
by the request, so a stopped run picks up where it left off and a rerun asks nothing again.
Requests may run in parallel threads (Gemini.map).
"""
import concurrent.futures
import hashlib
import json
import os
import sys
import threading
import time
import urllib.error
import urllib.request

# flash-lite: gemini-3.5-flash allows only 20 requests a day on a free key
MODELS = ['gemini-3.5-flash-lite', 'gemini-3.1-flash-lite']


class QuotaSpent(Exception):
    pass


class Gemini:
    def __init__(self, key_files, cache, models=None):
        self.keys = [open(k, encoding='utf-8').read().strip() for k in key_files.split(',')]
        self.models = models or MODELS
        self.spent = set()  # (key index, model) with no requests left today
        self.turn = 0
        self.cache_path = cache
        self.cache = {}
        self.asked = 0
        self.lock = threading.Lock()
        if os.path.exists(cache):
            for line in open(cache, encoding='utf-8'):
                if line.strip():
                    r = json.loads(line)
                    self.cache[r['id']] = r['answer']

    def ask(self, system, user, check=None):
        """The JSON answer to `user`, or None. `check(answer)` returns an error string to ask again (3 times)."""
        rid = hashlib.sha1((system + '\n\n' + user).encode('utf-8')).hexdigest()
        if rid in self.cache:
            return self.cache[rid]
        err = None
        for _ in range(3):
            prompt = user if err is None else f'{user}\n\nYour last answer was not usable: {err}. Answer again, following the rules.'
            ans = self._call(system, prompt)
            try:
                err = check(ans) if check else None
            except Exception as e:  # a malformed answer the check did not expect
                err = f'{type(e).__name__}'
            if not err:
                break
            print(f'  retry: {err}', file=sys.stderr, flush=True)
        if err:
            return None
        with self.lock:
            self.cache[rid] = ans
            with open(self.cache_path, 'a', encoding='utf-8') as fh:
                fh.write(json.dumps({'id': rid, 'answer': ans}, ensure_ascii=False) + '\n')
        return ans

    def map(self, fn, items, workers=4):
        """fn(item) for every item in parallel threads; results in order."""
        with concurrent.futures.ThreadPoolExecutor(workers) as ex:
            return list(ex.map(fn, items))

    def _pick(self, busy_models=()):
        with self.lock:
            free = [(k, m) for m in self.models for k in range(len(self.keys)) if (k, m) not in self.spent]
            if not free:
                raise QuotaSpent('every key has spent its daily quota on every model')
            # spread over keys, best model first; a model busy for this request comes last
            free.sort(key=lambda x: (x[1] in busy_models, self.models.index(x[1])))
            best = [x for x in free if x[1] == free[0][1]]
            self.turn += 1
            return best[self.turn % len(best)]

    def _call(self, system, user):
        busy, busy_models = 0, set()
        while True:
            k, model = self._pick(busy_models)
            cfg = {'responseMimeType': 'application/json', 'temperature': 0.2}
            if model.startswith('gemini-3'):
                cfg['thinkingConfig'] = {'thinkingLevel': 'low'}
            body = {'systemInstruction': {'parts': [{'text': system}]},
                    'contents': [{'role': 'user', 'parts': [{'text': user}]}], 'generationConfig': cfg}
            req = urllib.request.Request(
                f'https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent',
                data=json.dumps(body).encode(), headers={'x-goog-api-key': self.keys[k], 'content-type': 'application/json'})
            try:
                with urllib.request.urlopen(req, timeout=300) as r:
                    data = json.load(r)
                with self.lock:
                    self.asked += 1
                text = ''.join(p.get('text', '') for p in data['candidates'][0]['content']['parts'])
                return json.loads(text)
            except urllib.error.HTTPError as e:
                info = e.read().decode('utf-8', 'replace')
                if e.code == 429:
                    if 'PerDay' in info:
                        with self.lock:
                            self.spent.add((k, model))
                        print(f'  key {k + 1} has no {model} requests left today', file=sys.stderr, flush=True)
                        continue
                    wait = 20
                elif e.code in (500, 503, 504):
                    busy += 1
                    if busy >= 2:
                        busy_models.add(model)  # try the other model
                        if len(busy_models) >= len(self.models):
                            busy_models.clear()
                    wait = 5 * min(busy, 6)
                else:
                    raise
                print(f'  HTTP {e.code}, key {k + 1}, {model}, waiting {wait}s', file=sys.stderr, flush=True)
                time.sleep(wait)
            except (urllib.error.URLError, TimeoutError, OSError, json.JSONDecodeError, KeyError, IndexError) as e:
                print(f'  {type(e).__name__}, waiting 10s', file=sys.stderr, flush=True)
                time.sleep(10)
