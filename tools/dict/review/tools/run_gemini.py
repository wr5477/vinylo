"""Review batches with Gemini (free keys), the same prompt and checker as the Claude runs.

  python -I -X utf8 run_gemini.py <task> <first> <last> [workers]

task: ko_words | en_words. Batches <task>/batch_<first..last>.json; results go to out/<task>/.
A batch whose result already passes the checker is skipped, so a rerun picks up where it stopped.
Stops when every key has spent its daily quota on every model. Keys are read from files only.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
sys.path.insert(0, r'D:\dev\swe_2026-2\tools\dict')
from gemini import Gemini, QuotaSpent  # noqa: E402

KEYS = ','.join(rf'D:\dev\dict_sources\gemini_key{s}.txt' for s in ('', '_2', '_3'))
MODELS = ['gemini-3.8-flash', 'gemini-3.7-flash', 'gemini-3.6-flash', 'gemini-3.5-flash', 'gemini-3-flash-preview']
TASKS = {
    'ko_words': ('prompt_ko_words.md', 'check_ko'),
    'en_words': ('prompt_en_words.md', 'check_en'),
}


def main(task, first, last, workers='3'):
    prompt_file, checker = TASKS[task]
    problems = __import__(checker).problems
    system = open(os.path.join(ROOT, prompt_file), encoding='utf-8').read()
    system += ('\n\nYou get the batch as the user message. You cannot run the checker: answer with the JSON '
               'list itself (the file content), nothing else. Your answer is checked; problems come back to you.')
    g = Gemini(KEYS, os.path.join(ROOT, f'gemini_cache_{task}.jsonl'), MODELS)
    os.makedirs(os.path.join(ROOT, 'out', task), exist_ok=True)
    todo = []
    for n in range(int(first), int(last) + 1):
        name = f'batch_{n:04d}.json'
        src, dst = os.path.join(ROOT, task, name), os.path.join(ROOT, 'out', task, name)
        if not os.path.exists(src):
            continue
        if os.path.exists(dst):
            try:
                if not problems(json.load(open(src, encoding='utf-8')), json.load(open(dst, encoding='utf-8'))):
                    continue
            except ValueError:
                pass
        todo.append((src, dst))
    print(f'{task}: {len(todo)} batches to do', flush=True)
    stop = []

    def run(job):
        if stop:
            return None
        src, dst = job
        batch = json.load(open(src, encoding='utf-8'))
        try:
            ans = g.ask(system, json.dumps(batch, ensure_ascii=False),
                        lambda a: '; '.join(problems(batch, a)[:12]) or None)
        except QuotaSpent:
            stop.append(1)
            return None
        if ans is not None:
            json.dump(ans, open(dst, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
            print(f'done {os.path.basename(dst)}  (asked {g.asked})', flush=True)
        else:
            print(f'gave up {os.path.basename(dst)}', flush=True)
        return ans

    g.map(run, todo, workers=int(workers))
    print('quota spent, stopping' if stop else 'all done', flush=True)


if __name__ == '__main__':
    main(*sys.argv[1:])
