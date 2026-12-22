#!/bin/bash
# Zip results and notes into backups/ (keeps the last 30).
cd /d/dev/dict_sources/review || exit 1
mkdir -p backups
/c/Users/jerom/AppData/Local/Programs/Python/Python312/python.exe -I -c "
import shutil,time; shutil.make_archive('backups/review_'+time.strftime('%Y%m%d_%H%M'),'zip','.', '.') if False else None
import zipfile,os
z=zipfile.ZipFile('backups/review_'+time.strftime('%Y%m%d_%H%M')+'.zip','w',zipfile.ZIP_DEFLATED)
for top in ['out','report','levels','tools','old_versions']:
    for r,_,fs in os.walk(top):
        for f in fs: z.write(os.path.join(r,f))
for f in ['NOTES.md','HANDOFF.md','PLAN.md','prompt_ko_words.md','prompt_en_words.md']:
    if os.path.exists(f): z.write(f)
for f in os.listdir('.'):
    if f.startswith('prompt_') and f.endswith('.md') and f not in z.namelist(): z.write(f)
z.close()
bs=sorted(os.listdir('backups'))
for b in bs[:-30]: os.remove(os.path.join('backups',b))
"
