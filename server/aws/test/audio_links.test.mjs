// "이 곡 맞아요?" answers shared per music app and country (docs/audio_matching.md §4), end to end
// with the in-memory DynamoDB.
import { test, before } from 'node:test';
import assert from 'node:assert/strict';
import { register } from 'node:module';

register('./stubs/hooks.mjs', import.meta.url);

let handler;
before(async () => {
  process.env.DATA_TABLE = 'data';
  ({ handler } = await import('../src/index.mjs'));
});

const T0 = Date.parse('2026-12-17T03:00:00Z');
const call = (method, path, { body, query, device = 'phone-1' } = {}) => handler({
  requestContext: { http: { method, sourceIp: '1.2.3.4' } }, rawPath: path, queryStringParameters: query,
  headers: { 'x-vinylo-device': device }, body: body ? JSON.stringify(body) : undefined,
}, {}, T0).then((r) => ({ status: r.statusCode, json: r.body ? JSON.parse(r.body) : null }));

const song = { service: 'apple_music', storefront: 'kr', song: 'lrclib:12345' };
const original = { trackId: '1346470976', title: '하루하루', artist: 'BIGBANG', album: 'Stand Up - EP', duration: 256.36 };
const acoustic = { trackId: '1333468530', title: '하루하루 (Acoustic Version)', artist: 'BIGBANG', album: 'Remember', duration: 264.64 };
const vote = (link, v, device) => call('POST', '/v1/audio-links', { body: { ...song, title: 'Haru Haru', artist: 'BIGBANG', link, vote: v }, device });
const list = (q = song) => call('GET', '/v1/audio-links', { query: q });

test('answers are counted once per phone, most confirmed first', async () => {
  assert.deepEqual((await list()).json, { links: [] });
  assert.equal((await vote(original, 'yes', 'a')).json.counted, true);
  assert.equal((await vote(original, 'yes', 'a')).json.counted, false, 'the same answer again');
  await vote(original, 'yes', 'b');
  await vote(acoustic, 'yes', 'c');
  await vote(acoustic, 'no', 'd');
  await vote(acoustic, 'no', 'e');
  const r = await list();
  assert.equal(r.status, 200);
  assert.deepEqual(r.json.links.map((l) => [l.link.trackId, l.yes, l.no]), [['1346470976', 2, 0], ['1333468530', 1, 2]]);
  assert.equal(r.json.links[0].link.album, 'Stand Up - EP');
});

test('a changed answer moves the count', async () => {
  await vote(acoustic, 'yes', 'd');
  const a = (await list()).json.links.find((l) => l.link.trackId === '1333468530');
  assert.deepEqual([a.yes, a.no], [2, 1]);
});

test('each music app and country has its own recordings', async () => {
  assert.deepEqual((await list({ ...song, service: 'spotify' })).json.links, []);
  assert.deepEqual((await list({ ...song, storefront: 'us' })).json.links, []);
});

test('the app\'s silent matches count apart and never replace a person\'s answer', async () => {
  const q = { ...song, song: 'lrclib:777' };
  const v = (link, how, device) => call('POST', '/v1/audio-links', { body: { ...q, title: 'Haru Haru', artist: 'BIGBANG', link, vote: how }, device });
  assert.equal((await v(original, 'auto', 'p')).json.counted, true);
  assert.equal((await v(original, 'auto', 'p')).json.counted, false);
  await v(original, 'auto', 'q');
  await v(original, 'yes', 'p');
  assert.equal((await v(original, 'auto', 'p')).json.counted, false, 'a yes stays a yes');
  const l = (await list(q)).json.links[0];
  assert.deepEqual([l.yes, l.no, l.auto], [1, 0, 1]);
});

test('without an id the recording is keyed by its names and length', async () => {
  const melon = { ...song, service: 'melon' };
  const link = { title: '하루하루', artist: 'BIGBANG', duration: 256.4 };
  await call('POST', '/v1/audio-links', { body: { ...melon, title: '하루하루', artist: 'BIGBANG', link, vote: 'yes' }, device: 'f' });
  await call('POST', '/v1/audio-links', { body: { ...melon, title: '하루하루', artist: 'BIGBANG', link: { ...link, duration: 256.1 }, vote: 'yes' }, device: 'g' });
  assert.deepEqual((await list(melon)).json.links.map((l) => l.yes), [2]);
});

test('bad input is refused; no lyrics are taken', async () => {
  assert.equal((await list({ ...song, service: 'Apple Music!' })).status, 400);
  assert.equal((await list({ ...song, song: 'whatever' })).status, 400);
  assert.equal((await vote({ title: '', artist: 'x' }, 'yes', 'h')).status, 400);
  assert.equal((await vote(original, 'maybe', 'h')).status, 400);
  assert.equal((await vote({ ...original, duration: -1 }, 'yes', 'h')).status, 400);
});
