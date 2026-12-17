// Which recording of a music app is a song's (docs/audio_matching.md §4): users answer "이 곡
// 맞아요?" and the answers are shared, per music app and country. Only names, lengths and ids are
// kept: never lyrics or audio.
import { InputError } from './core.mjs';

/** Answers one phone or account may give in a day. */
export const AUDIO_VOTES_PER_DAY = 100;

/** At most this many recordings are listed for a song. */
export const AUDIO_LINKS_LISTED = 10;

const text = (v, max, field, required = false) => {
  if (v == null || v === '') {
    if (required) throw new InputError(`${field} is required`);
    return null;
  }
  if (typeof v !== 'string' || v.length > max) throw new InputError(`bad ${field}`);
  return v.trim();
};

/** apple_music, spotify, melon …, or "pkg:<android package>" for another app. */
export function serviceOf(v) {
  if (typeof v !== 'string' || !/^([a-z_]{2,30}|pkg:[\w.]{1,100})$/.test(v)) throw new InputError('bad service');
  return v;
}

/** The store country, two letters. */
export function storefrontOf(v) {
  if (typeof v !== 'string' || !/^[a-z]{2}$/i.test(v)) throw new InputError('bad storefront');
  return v.toLowerCase();
}

/** The lyrics: "lrclib:<id>", or "name:<title>|<artist>" (normalised by the app). */
export function songOf(v) {
  if (typeof v !== 'string' || !/^(lrclib:\d{1,12}|name:[^\n]{1,300})$/.test(v)) throw new InputError('bad song');
  return v;
}

/** The recording: names, length, and the music app's id and ISRC when known. */
export function linkOf(v) {
  if (v == null || typeof v !== 'object' || Array.isArray(v)) throw new InputError('link is required');
  const trackId = text(v.trackId, 100, 'trackId');
  if (trackId && !/^[\w.:-]+$/.test(trackId)) throw new InputError('bad trackId');
  const isrc = text(v.isrc, 20, 'isrc');
  if (isrc && !/^[A-Za-z0-9-]+$/.test(isrc)) throw new InputError('bad isrc');
  const duration = v.duration == null ? null : Number(v.duration);
  if (duration != null && !(duration > 0 && duration < 7200)) throw new InputError('bad duration');
  return {
    trackId,
    title: text(v.title, 300, 'title', true),
    artist: text(v.artist, 300, 'artist', true),
    album: text(v.album, 300, 'album'),
    duration: duration == null ? null : Math.round(duration * 10) / 10,
    isrc: isrc?.toUpperCase() ?? null,
  };
}

/** One recording per key: its id, else its names and length (to the second). */
export function linkKey(link) {
  if (link.trackId) return `id:${link.trackId}`;
  const norm = (s) => s.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, ' ').trim();
  return `name:${norm(link.title)}|${norm(link.artist)}|${Math.round(link.duration ?? 0)}`;
}

/** The answers: the user's "네, 맞아요" / "아니요", or "auto" when the app matched without asking. */
export const VOTES = ['yes', 'no', 'auto'];

/** POST /v1/audio-links: { service, storefront, song, title, artist, link, vote: yes|no|auto }. */
export function voteInput(body) {
  if (!VOTES.includes(body.vote)) throw new InputError('vote must be yes, no or auto');
  return {
    service: serviceOf(body.service),
    storefront: storefrontOf(body.storefront),
    song: songOf(body.song),
    // The song's own names, for the team to read the list.
    songTitle: text(body.title, 300, 'title', true),
    songArtist: text(body.artist, 300, 'artist', true),
    link: linkOf(body.link),
    vote: body.vote,
  };
}

/** GET /v1/audio-links?service&storefront&song */
export function listInput(q) {
  return { service: serviceOf(q?.service), storefront: storefrontOf(q?.storefront), song: songOf(q?.song) };
}

/** The partition of a song's recordings in one music app and country. */
export const linkPartition = ({ service, storefront, song }) => `alink#${service}#${storefront}#${song}`;

/** The recordings, most confirmed by people first, then by the app's silent matches. */
export function ranked(items) {
  return items
    .map((i) => ({ link: JSON.parse(i.link), yes: i.yes ?? 0, no: i.no ?? 0, auto: i.auto ?? 0 }))
    .sort((a, b) => (b.yes - b.no) - (a.yes - a.no) || b.yes - a.yes || a.no - b.no || b.auto - a.auto)
    .slice(0, AUDIO_LINKS_LISTED);
}
