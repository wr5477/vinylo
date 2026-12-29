// Fills app/assets/curated_shelves.json before a release (QA #99, #100):
//   node tools/fill_shelves.mjs
// - adds the album cover of every song (iTunes Search, us store), and drops songs without one
// - rebuilds the two chart shelves from Apple Music's Korean chart: the English songs in it for
//   people learning English, the Korean ones for people learning Korean
// - keeps only songs LRCLIB has synced lyrics for, and gives each its level (app/tool/song_levels.dart,
//   so `dart` has to be on the PATH). Lyrics are only looked at here, never saved.
// The app makes none of these calls itself.
import { spawnSync } from 'node:child_process';
import { readFile, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

const FILE = new URL('../app/assets/curated_shelves.json', import.meta.url);
const CHART = 'https://rss.marketingtools.apple.com/api/v2/kr/music/most-played/100/songs.json';
const PER_CHART = 10;
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

async function json(url) {
  for (let i = 0; i < 4; i++) {
    try {
      const r = await fetch(url, { signal: AbortSignal.timeout(20000) });
      if (r.ok) return await r.json();
      if (r.status === 404) return null;
    } catch {
      // Tried again below.
    }
    await wait(4000 * (i + 1));
  }
  return null;
}

const plain = (s) => s.toLowerCase().replace(/[([{].*?[)\]}]/g, ' ').replace(/\b(feat|ft)\.?\s.*$/, ' ').replace(/[^\p{L}\p{N}]+/gu, '');
const mainArtist = (s) => s.split(/[/,&;]/)[0].trim();
const same = (a, b) => a === b || (a.length > 2 && b.length > 2 && (a.includes(b) || b.includes(a)));

async function cover(song) {
  for (const country of ['us', 'kr']) {
    const found = await json(`https://itunes.apple.com/search?media=music&entity=song&limit=15&country=${country}&term=${encodeURIComponent(`${song.aka ?? song.title} ${mainArtist(song.artist)}`)}`);
    await wait(3200); // iTunes allows about 20 calls a minute.
    const hit = (found?.results ?? []).find((r) => plain(r.trackName) === plain(song.title) && same(plain(mainArtist(r.artistName)), plain(mainArtist(song.artist))))
      ?? (found?.results ?? []).find((r) => same(plain(r.trackName), plain(song.aka ?? song.title)) && (country === 'us' || same(plain(mainArtist(r.artistName)), plain(mainArtist(song.artist)))));
    if (hit?.artworkUrl100) return { artworkUrl: hit.artworkUrl100.replace('100x100', '300x300'), duration: song.duration ?? Math.round(hit.trackTimeMillis / 1000) };
  }
  return null;
}

const COMMON = new Set(['the', 'you', 'and', 'i', 'to', 'me', 'my', "i'm", 'a', 'in', 'it', 'be', 'of', 'is', 'on', 'that', "it's", 'your']);

/** The lyrics each song's language was told by, for its level. */
const lyrics = new Map();
const key = (s) => `${s.artist}—${s.title}`;

/** 'ko', 'en', or null when there are no synced lyrics or the language is another one. Most K-pop
 *  is part English, and some entries of a Korean song are romanised, so one in Hangul is enough.
 *  English with a few Korean lines (aespa's LEMONADE) is for neither: null. */
async function language(song) {
  const found = await json(`https://lrclib.net/api/search?track_name=${encodeURIComponent(song.title)}&artist_name=${encodeURIComponent(mainArtist(song.artist))}`);
  let english = null, mixed = false;
  for (const text of (found ?? []).filter((r) => r.syncedLyrics).map((r) => r.syncedLyrics.replace(/\[[^\]]*\]/g, ' '))) {
    const letters = text.match(/\p{L}/gu) ?? [];
    const share = (text.match(/\p{Script=Hangul}/gu) ?? []).length / (letters.length || 1);
    if (share >= 0.1) {
      lyrics.set(key(song), text);
      return 'ko';
    }
    if (share >= 0.01) mixed = true;
    const words = text.toLowerCase().match(/[a-z']+/g) ?? [];
    if (words.filter((w) => COMMON.has(w)).length / (words.length || 1) > 0.15) english ??= text;
  }
  if (!english || mixed) return null;
  lyrics.set(key(song), english);
  return 'en';
}

const file = JSON.parse(await readFile(FILE, 'utf8'));
const curated = file.shelves.filter((s) => !s.id.startsWith('chart-'));
for (const shelf of curated) {
  const kept = [];
  for (const song of shelf.songs) {
    const lang = await language(song);
    const art = song.artworkUrl ? song : await cover(song);
    if (!art || lang !== (shelf.lang ?? 'en')) {
      console.log(`dropped from ${shelf.id}: ${song.artist} - ${song.title} (${art ? `lyrics: ${lang}` : 'no cover'})`);
      continue;
    }
    kept.push({ ...song, duration: art.duration, artworkUrl: art.artworkUrl });
  }
  shelf.songs = kept;
}

const chart = await json(CHART);
const charts = { en: [], ko: [] };
// The Korean store writes 아일릿 and 로제; the American one has the names people know elsewhere.
const names = new Map();
const ids = (chart?.feed?.results ?? []).map((r) => r.id);
for (let i = 0; i < ids.length; i += 50) {
  const found = await json(`https://itunes.apple.com/lookup?country=us&id=${ids.slice(i, i + 50).join(',')}`);
  for (const r of found?.results ?? []) names.set(String(r.trackId), r);
  await wait(3200);
}
for (const [i, r] of (chart?.feed?.results ?? []).entries()) {
  if (charts.en.length >= PER_CHART && charts.ko.length >= PER_CHART) break;
  const song = { title: r.name, artist: r.artistName };
  const lang = await language(song);
  if (!lang || charts[lang].length >= PER_CHART) continue;
  if (charts[lang].filter((s) => mainArtist(s.artist) === mainArtist(song.artist)).length >= 2) continue;
  const us = names.get(r.id);
  const aka = us && /\p{Script=Hangul}/u.test(song.title) && us.trackName !== song.title ? { aka: us.trackName } : {};
  const artist = us?.artistName ?? song.artist;
  lyrics.set(key({ ...song, artist }), lyrics.get(key(song)));
  charts[lang].push({ ...song, ...aka, artist, rank: i + 1, artworkUrl: r.artworkUrl100.replace('100x100', '300x300') });
}
const asOf = new Date().toISOString().slice(0, 10);
const shelves = [...curated];
for (const lang of ['en', 'ko']) {
  const old = file.shelves.find((s) => s.id === `chart-${lang}`);
  if (charts[lang].length) shelves.push({ id: `chart-${lang}`, lang, title: '요즘 인기 있는 노래', subtitle: '한국 인기곡 · {0} 기준', asOf, songs: charts[lang] });
  else if (old) shelves.push(old); // The chart did not answer: last time's stays.
}

// The levels, by the app's own rules. A song without one keeps none.
const all = shelves.flatMap((s) => s.songs.map((song) => ({ song, lang: s.lang ?? 'en' }))).filter(({ song }) => lyrics.has(key(song)));
const ran = spawnSync('dart', ['run', 'tool/song_levels.dart'], {
  cwd: fileURLToPath(new URL('../app/', import.meta.url)),
  input: all.map(({ song, lang }) => JSON.stringify({ lang, lyrics: lyrics.get(key(song)) })).join('\n'),
  encoding: 'utf8',
  maxBuffer: 1 << 26,
});
if (ran.status !== 0) throw new Error(`song levels: ${ran.stderr || ran.error}`);
const levels = ran.stdout.trim().split('\n').slice(-all.length);
for (const [i, { song }] of all.entries()) {
  if (levels[i] === 'null') delete song.level;
  else song.level = Number(levels[i]);
}

await writeFile(FILE, `${JSON.stringify({ ...file, shelves }, null, 2)}\n`);
for (const s of shelves) console.log(s.id, s.songs.length, s.songs.map((x) => `${x.artist} - ${x.title}`).join(' | '));
