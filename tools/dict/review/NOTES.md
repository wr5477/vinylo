# NOTES (each run appends)

## Run 2026-12-19 08:50
- Runs 04:50-07:50 did nothing (5-hour limit, reset 08:40). NOTES.md was missing; created now.
- status at start: ko_words 102 done (0001-0015 all done), ko_idioms 22/22 done, en_words 15 done
  (0001-0015), en_idioms 10/54 done, Gemini quota spent (resets 17:00 KST).
- Working on step 4: en_idioms remaining batches with Opus agents.
- Wave 1 done (checker OK): en_idioms 0003-0006, 0009-0012, 0015-0018, 0021-0023.
- Wave 2 done (checker OK): en_idioms 0024, 0027-0040. Flag for step 7: "can it" (batch 0028) kept
  as 숙어 with used=no, but the app matches it in ~480 lines that are only "can you ... it" →
  consider dropping that card in overrides.
- Wave 3 done: en_idioms 0041-0054. **Step 4 complete: en_idioms 54/54, checker OK.**
- Step 5 (Gemini out of quota): Haiku low agents, 4 batches each, from the end backwards
  (ko_words from 0547 down, en_words from 0616 down).
- Haiku done (checker OK): ko_words 0524-0547, en_words 0601-0616.
  Main-session fix (failed checker, no drop option exists): en_words 0603 "sen" → c1 센 tagged
  핵심; 0602 "gan" → new1 "~할 것이다" (patois gonna), c1 간어 틀림. Both noted in `note`.
- Haiku done (checker OK): ko_words 0512-0523, en_words 0593-0600. (en prompt line added for
  agents: junk word → keep basic meaning as 핵심 + note.)
- Haiku done (checker OK): ko_words 0500-0511, en_words 0585-0592.
- Haiku done (checker OK): ko_words 0488-0499, en_words 0577-0584. (0497 우리다: lyric is really
  우리+이기를, analyzer misread, noted.)

## Run 2026-12-19 13:50
- Runs 09:50-12:50 did nothing (5-hour limit, reset 13:50). The 08:50 run stopped mid-wave.
- status at start: ko_words 165 done, 1 failing (0482); en_words 59 done; ko_idioms/en_idioms all
  done; Gemini quota spent (resets 17:00 KST).
- Main-session fix 0482: 번지르르하다 keep reordered (핵심 first), 쬐다 stray tag h1.3 removed (noted).
- Haiku wave 1 (checker OK): ko_words 0486-0484, 0481, 0480, 0478-0472; en_words 0576-0573, 0568-0565.
  en 0568/0566/0565: agent left keep empty for junk words (wol dif cil pab sl ke sah ss). Fixed in
  main session: keep c1 as 핵심, note starts "JUNK" → step 7: drop these cards (grep "JUNK").
  Added a "Junk words" rule to prompt_en_words.md step 5 (it was not there before).
- Haiku wave 2 (checker OK): ko_words 0471-0460, en_words 0564-0557. Step 7 flag: 0462 며 kept
  "and" as 핵심 (grammar ending; checker needs non-empty keep) → drop card in overrides.
  en 0563 guerra/creer/papel, 0562 bx marked JUNK by agent.
- Haiku wave 3 (checker OK): ko_words 0459-0448, en_words 0556-0549. ko agents now told: no-meaning
  word → keep one sense + note "JUNK".
- Haiku wave 4 (checker OK): ko_words 0447-0436 (JUNK: 0443 이지, 0442 전이), en_words 0548-0541.
- Haiku wave 5 (checker OK): ko_words 0435-0424 (JUNK: 0434 저러면, 0430 여진 = 길들여진 misread), en_words 0540-0533.
- Haiku wave 6 (checker OK): ko_words 0423-0412 (JUNK: 0417 two words, 0413 옹), en_words 0532-0525.
- Haiku wave 7 (checker OK): ko_words 0411-0400 (JUNK: 0409 달수, 0404 든지/이러나), en_words 0524-0517.
- Haiku wave 8 (checker OK): ko_words 0399-0388 (JUNK: 0389 하지), en_words 0516-0509 (many Spanish JUNK in 0512/0511).
- Haiku wave 9 (checker OK): ko_words 0387-0376 (JUNK: 0384 판다=판단, 0378 반정=반 정도), en_words 0508-0501.
- Haiku wave 10 (checker OK): ko_words 0375-0364 (JUNK: 0368 에서부터), en_words 0500-0493.
- Haiku wave 11 (checker OK): ko_words 0363-0352 (JUNK: 0362 무엇하다), en_words 0492-0485.
- Haiku wave 12 (checker OK): ko_words 0351-0340 (JUNK: 0342 로부터), en_words 0484-0477.
- Haiku wave 13 (checker OK): ko_words 0339-0328, en_words 0476-0469.
- Haiku wave 14 (checker OK): ko_words 0327-0316 (JUNK: 0324 뻔, 0321 에는, 0317 이기), en_words 0468-0461.
- Haiku wave 15 (checker OK): ko_words 0315-0304 (JUNK: 0304 일어), en_words 0460-0453. Note: some agents retag the first kept sense to 핵심 just to pass the checker (e.g. 0315 x4) → step 7 spot-check first meanings in Haiku batches.
- Haiku wave 16 (checker OK): ko_words 0303-0292, en_words 0452-0445.
- Haiku wave 17 (checker OK): ko_words 0291-0280, en_words 0444-0437 (JUNK: 0439 zale/kut/fbg, 0438 croke).
- Haiku wave 18 (checker OK): ko_words 0279-0268 (JUNK: 0278 조리로), en_words 0436-0429.
- Haiku wave 19 (checker OK): ko_words 0267-0256 (JUNK: 0259 초가), en_words 0428-0421.
- Haiku wave 20 (checker OK): ko_words 0255-0244, en_words 0420-0413.
- Haiku wave 21 (checker OK): ko_words 0243-0232, en_words 0412-0405 (0410: 10 JUNK). Note: someone else started run_gemini.py ~14:25 (not this run); it did en_words 0016 and stopped (quota spent).
- Haiku wave 22 (checker OK): ko_words 0231-0220 (JUNK: 0227 맘마=맘만 misread), en_words 0404-0397.
- Haiku wave 23 (checker OK): ko_words 0219-0208, en_words 0396-0389 (JUNK: 0391 sw, 0390 eghck/dibby).
- Haiku wave 24 (checker OK): ko_words 0207-0196, en_words 0388-0381.
- Haiku wave 25 (checker OK): ko_words 0195-0184 (JUNK: 0190 베), en_words 0380-0373 (JUNK: aho, cmg, berp, jerp).
- Haiku wave 26 (checker OK): ko_words 0183-0172 (JUNK: 0178 one, 0176 이이), en_words 0372-0365.

## Run 2026-12-19 18:50
- Runs 14:50-17:50 did nothing (5-hour limit, reset 18:50). Gemini ko_words finished all except
  0163/0168 (gave up: 할 keep tags, repeated glosses). Gemini en_words quota spent; next 12-20 17:07.
- status at start: ko_words 545/547 (todo 0163 0168), en_words 297/616 (todo 0017…0364),
  ko_idioms/en_idioms done. report/ and levels/ not started.
- Plan: Opus agent for ko 0163+0168; Haiku agents en_words from 0364 backwards.
- Opus (checker OK): ko_words 0163, 0168 → **ko_words 547/547 done.**
- Haiku wave 1 (checker OK): en_words 0364-0349.
- Haiku wave 2 (checker OK): en_words 0348-0329 (JUNK in 0344/0342/0341).
- Haiku wave 3 (checker OK): en_words 0328-0309 (JUNK in 0322/0321). Step 7 flag: 0325 skittle and 0317 dom keep only a new sense (no 핵심 first) — checker allows it; check those.
- Haiku wave 4 (checker OK): en_words 0308-0289.
- Haiku wave 5 (checker OK): en_words 0288-0269 (JUNK: 0288 luz, 0287 bur, 0286 mim/guarda).
  Step 7 flags: 0285 cashin has no lyric lines; 0273 "fag" is a slur in the lyrics but the card shows
  담배 → decide in overrides.
- Stopped Haiku here (en_words 393/616, todo 0017…0268). Reason: the weekly Claude limit is nearly
  spent and Gemini (free) does en_words from 0016 upward at 12-20 17:07. Save Claude tokens for
  steps 6 (levels) and 7 (2nd review + report), which only Claude can do.
- Next run: if Gemini is not running, Haiku can continue from 0268 down; otherwise start step 6.

### 아침 요약 (쉬운 말)
- 한국어 단어 검토는 다 끝났어요 (547묶음).
- 영어 단어는 616묶음 중 393묶음 끝났어요. 남은 건 내일 저녁 5시에 Gemini가 이어서 해요.
- 숙어(한국어, 영어)는 이미 다 끝났어요.
- 아직 안 한 일: 레벨 다시 나누기 제안, 마지막 2차 검토와 아침 보고서.
- 앱 파일은 하나도 안 바꿨어요.

## Run 2026-12-19 19:50
- status at start: ko_words 547/547, ko_idioms 22/22, en_idioms 54/54 done; en_words 393/616 (left
  to Gemini daily task 12-20 17:07). Per 19:45 update: no word agents; steps 6-7 myself.
- **Step 6 done**: tools/levels_proposal.py → levels/ (요약.md, ko/en_counts.tsv, *_examples.tsv,
  *_moves.tsv, *_levels_new.json, ko/en_idioms_levels.tsv). Subtitle/wordfreq sources are not on
  this PC, so "everyday frequency" = current app level order. Order = geo-mean(lyric rank, everyday
  rank); slices grow ×1.12 from 100 (20k by Lv29); learner bands = floor+ceiling; EN inflections
  follow base. Result: Lv1-10 covers 88.0% of KO lyric tokens (was 82.3%), EN 93.4% (was 88.3%)
  with fewer words. Caveats: analyzer misreads inflate (가늘다 Lv5), EN interjections drop low.
- **Step 7 Korean done**: tools/report_ko.py → report/ko_words_{all,changed,first_changed,new_senses,
  dropped,suspicious}.tsv, ko_pairs_idiom.tsv, ko_idioms.tsv, ko_summary.json. Numbers: 10,924 words
  (opus 340 / gemini 3,040 / haiku 7,544), 6,992 cards change, 3,785 first meaning change, 370 new
  senses, 583 suspicious. ko idioms: 355 real, app 87 → keep 70, remove 17 (12 real removals + 5
  merged variants), new 282.
- tools/make_overrides_ko.py → report/overrides.json `ko_words`: 66 JUNK drop_card + manual fixes
  (깊이 deeply first, 그리 so first, 마주치다 meet eyes first, 개비 no "Gabby", 을/를/라고/에는/며 drop,
  들 field only). Gemini first-meaning changes on frequent words spot-checked: mostly better.
- report/아침_요약.md written (Korean part + level summary; English part pending).
- Next: English idioms report (en_idioms done) can be done now; English words 2nd review waits for
  Gemini (en_words 223 todo, 12-20 17:07). Do NOT disable the scheduled task yet.

### 아침 요약 (쉬운 말)
- 레벨 다시 나누기 제안을 만들었어요 → levels/요약.md. 가사에 자주 나오는 단어를 먼저 배우게 하면
  Lv1-10으로 읽을 수 있는 가사가 82%에서 88%로 늘어요 (영어는 88% → 93%).
- 한국어 2차 검토와 표를 끝냈어요 → report/아침_요약.md. 카드 6,992개가 바뀌고, 고칠 것 75개는
  report/overrides.json에 따로 적었어요.
- 영어 단어는 내일 저녁 Gemini가 마저 하고, 그다음 영어 표를 만들어요. 앱 파일은 안 바꿨어요.
- **English idioms report done**: tools/report_ei.py → report/en_idioms.tsv. 1,011 real idioms; app
  400 → keep 389, remove 12, new 622. overrides.json `en_idioms`: 73 new idioms `hold` (lines only
  literal, used=no), 34 existing cards `review`, "can it" drop_card. Section added to 아침_요약.md.
- Remaining for later runs: ONLY English words 2nd review (tools/report_ko.py can be mirrored for
  en_words) after Gemini finishes en_words (223 todo). Then final 아침_요약 update + disable task.
  Until then, hourly runs have nothing to do except check status.py.
- 영어 숙어 표도 만들었어요 (report/en_idioms.tsv). 가사에서 글자 그대로만 쓰인 숙어 73개는
  카드로 넣지 말자고 적었어요.

## Run 2026-12-19 20:50 (hourly)
- status.py: ko_words 547/547, ko_idioms 22/22, en_idioms 54/54 done; en_words 393/616 (223 todo).
  Gemini en_words stopped at 17:53 (quota spent); next run 12-20 17:07 by "Vinylo Dict Gemini".
- Nothing else to do: English words 2nd review waits for en_words 616/616. No agents started,
  no files changed except this note. Scheduled task left enabled.
- 아침 요약: 영어 단어는 아직 223묶음 남았어요. 내일 저녁 5시쯤 Gemini가 이어서 해요. 이번엔 할 일이 없어 그냥 멈췄어요.

## Run 2026-12-19 21:50 (hourly)
- status.py: ko_words 547/547, ko_idioms 22/22, en_idioms 54/54 done; en_words 393/616 (223 todo).
  No change since 20:50 (Gemini quota spent at 17:53; next run 12-20 17:07).
- Nothing to do; no agents, no files changed except this note. Scheduled task left enabled.
- 아침 요약: 바뀐 것 없어요. 영어 단어 223묶음은 내일 저녁 5시쯤 Gemini가 이어서 해요.

## Run 2026-12-19 22:50 (hourly)
- status.py: ko_words 547/547, ko_idioms 22/22, en_idioms 54/54 done; en_words 393/616 (223 todo).
  No change since 21:50 (Gemini quota spent; next run 12-20 17:07).
- Nothing to do; no agents, no files changed except this note. Scheduled task left enabled.
- 아침 요약: 바뀐 것 없어요. 영어 단어 223묶음은 내일 저녁 5시쯤 Gemini가 이어서 해요.

## Run 2026-12-19 23:50 (hourly)
- status.py: ko_words 547/547, ko_idioms 22/22, en_idioms 54/54 done; en_words 393/616 (223 todo).
  No change since 22:50 (Gemini quota spent at 17:53; next run 12-20 17:07).
- Nothing to do; no agents, no files changed except this note. Scheduled task left enabled.
- 아침 요약: 바뀐 것 없어요. 영어 단어 223묶음은 내일 저녁 5시쯤 Gemini가 이어서 해요.

## Run 2026-12-20 00:50 (hourly)
- status.py: ko_words 547/547, ko_idioms 22/22, en_idioms 54/54 done; en_words 393/616 (223 todo).
  No change since 23:50 (Gemini quota spent at 17:53; next run 12-20 17:07).
- Nothing to do; no agents, no files changed except this note. Scheduled task left enabled.
- 아침 요약: 바뀐 것 없어요. 영어 단어 223묶음은 오늘 저녁 5시쯤 Gemini가 이어서 해요.

## Session 2026-12-22 (night, NEXT_SESSION.md)
- status at start: en_words 598/616 (todo 0196 0226 0233 0253 0255-0268); everything else done.
- Step 1: 4 Haiku agents (low): A 0196 0226 0233 0253 0255 | B 0256-0260 | C 0261-0264 | D 0265-0268.
- Step 1 done: Haiku 4 agents, checker OK → **en_words 616/616**. (Agent A swapped 0233/0253 once, then fixed; word lists verified.) JUNK in 0261 (shoorah, viva, perico, ca).
- Step 2 (English 2nd review) starting: mirror tools/report_ko.py → tools/report_en.py.
- Step 2 done: tools/report_en.py → report/en_words_{all,changed,first_changed,new_senses,dropped,suspicious}.tsv, en_summary.json.
  12,316 words (opus 300 / gemini 4,700 / haiku 7,316); 7,939 cards change, 2,437 first meaning change, 1,438 new senses.
  Missing gloss = agent kept the original ko (report falls back to it). tools/make_overrides_en.py → overrides.json `en_words`
  (JUNK drops except a keep list + ~22 manual fixes). Backup of previous overrides: report/overrides.before_en.json.
- Step 3 (levels) next.
- Step 3 done: levels_proposal.py now uses the 2nd review (JUNK drop_card → lyric count 0, "misread" notes → 10%),
  idiom tsv has an `override` column. levels/요약.md rewritten (comparison tables, examples, idiom levels). levels/DONE created.
  Lv1-10 coverage: KO 82.3→88.0%, EN 88.3→93.1%. Old version in backups/levels_v1/.
- Step 4 (build_reviewed outside the repo) next: read app dict formats + tools/dict (read only).
- Step 4 done: tools/apply_dict.py → D:\dev\dict_sources\work\build_reviewed\ (ko_en, en_ko, ko_levels, en_levels .json.gz,
  apply_stats.json, changes_{ko,en}.tsv, check/). Checks with the repo's own tools (read only, python -B, repo git status clean):
  KO run_tests.py: translation-matched ✓ 121 → 130, unread 0 → 0, only change in readings 올라가고 → 올라가다 (better).
  EN en_phrases.py export: same as before except "it's all over" now finds "all over" (correct).
  Fixes needed on the way: keep 1 meaning per part of speech (analyzer needs it: 결국엔), never delete particles,
  co rows only for real nouns (다시 보이다 broke 기대를…걸어), overrides 기대/아 (KO), call on hold, x of look up/by the way.
  KO idioms 87 → 333 (191 co rows added, 76 reviewed idioms unreachable: not noun+verb shaped). EN idioms 400 → 936.
- Step 5 (report/아침_요약.md) next.
- Rebuilt with KO idioms used=no held (14, like EN hold): KO idioms 87 → 324. Tests unchanged (✓130, only 올라가다).
  check/fixtures_ko_dict_expected.json = new fixture for app/test (old dict regenerates the repo fixture byte-identical).
- Step 5 done: report/아침_요약.md rewritten (numbers, 30 examples, fixes, worries, "앱에 넣으려면").
- Step 6: report/EN_DONE created. tools/backup.sh now also zips tools/ and old_versions/ (levels v1 moved out of backups/
  so the keep-30 cleanup can't delete it). Backup: backups/review_20261222_0134.zip.
  `schtasks /Change /TN "Vinylo Dict Gemini" /DISABLE` was BLOCKED by the environment's safety hook (not retried);
  task state is Ready, harmless (no batches left). "Vinylo Dict Review" is Disabled. Told the user in 아침_요약.md.
- **All of NEXT_SESSION.md done.** Nothing changed in D:\dev\swe_2026-2 (git status: only the pre-existing untracked en_test_lines.txt).

### 아침 요약 (쉬운 말)
- 영어 단어 검토까지 전부 끝났어요. 검사 결과를 넣은 새 사전을 저장소 밖(work/build_reviewed)에 만들었어요.
- 숙어 카드: 한국어 87 → 324개, 영어 400 → 936개. 바뀌는 단어 카드: 한국어 6,893개, 영어 7,180개.
- 저장소 도구로 시험해 보니 나빠진 것은 없고, 번역과 맞는 뜻은 늘었어요 (121 → 130).
- 앱에는 아직 안 넣었어요. 넣는 방법은 report/아침_요약.md 끝에 있어요. Gemini 예약은 직접 꺼 주세요.
