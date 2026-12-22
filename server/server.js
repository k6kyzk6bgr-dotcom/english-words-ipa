'use strict';
/**
 * English IPA sync service — zero-dependency Node.js (built-ins only).
 *
 * Why Node: the client is JS, JSON is native, and one `node server.js`
 * runs anywhere (VPS / home box / container) with nothing to install.
 *
 * Config (environment variables only — never hard-code secrets):
 *   API_KEY      required. Shared secret clients send as `X-Api-Key`.
 *   PORT         default 8787
 *   HOST         default 0.0.0.0
 *   DATA_DIR     default ./data      (progress.json lives here)
 *   LESSONS_FILE default ./lessons.json
 *   AUDIO_DIR    default ./audio     (audio/<lesson>/<word>.<ext>)
 *   CORS_ORIGIN  default *           (set to your app origin in production)
 */
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const ROOT = __dirname;
const PORT = Number(process.env.PORT || 8787);
const HOST = process.env.HOST || '0.0.0.0';
const API_KEY = process.env.API_KEY || '';
const DATA_DIR = path.resolve(process.env.DATA_DIR || path.join(ROOT, 'data'));
const LESSONS_FILE = path.resolve(process.env.LESSONS_FILE || path.join(ROOT, 'lessons.json'));
const AUDIO_DIR = path.resolve(process.env.AUDIO_DIR || path.join(ROOT, 'audio'));
const CORS_ORIGIN = process.env.CORS_ORIGIN || '*';
const PROGRESS_FILE = path.join(DATA_DIR, 'progress.json');
const MAX_BODY = 1024 * 1024; // 1 MiB — progress is small JSON
const AUDIO_EXTS = ['.mp3', '.m4a', '.wav', '.ogg', '.opus'];
const AUDIO_TYPES = {
  '.mp3': 'audio/mpeg', '.m4a': 'audio/mp4', '.wav': 'audio/wav',
  '.ogg': 'audio/ogg', '.opus': 'audio/opus',
};

if (!API_KEY) {
  console.error('FATAL: API_KEY environment variable is not set. Refusing to start unauthenticated.');
  console.error('Example: API_KEY=<your-secret> node server.js');
  process.exit(1);
}
fs.mkdirSync(DATA_DIR, { recursive: true });

// ---------- helpers ----------
function sendJson(res, status, obj, extraHeaders = {}) {
  const body = JSON.stringify(obj);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
    'Access-Control-Allow-Origin': CORS_ORIGIN,
    ...extraHeaders,
  });
  res.end(body);
}

function authorized(req) {
  const given = req.headers['x-api-key'];
  if (typeof given !== 'string' || given.length === 0) return false;
  const a = Buffer.from(given);
  const b = Buffer.from(API_KEY);
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    req.on('data', (c) => {
      size += c.length;
      if (size > MAX_BODY) { reject(Object.assign(new Error('body too large'), { status: 413 })); req.destroy(); return; }
      chunks.push(c);
    });
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
    req.on('error', reject);
  });
}

/** Normalize updatedAt (ISO string or epoch ms) to epoch ms, or null. */
function toMs(v) {
  if (typeof v === 'number' && Number.isFinite(v)) return v;
  if (typeof v === 'string') {
    const t = Date.parse(v);
    if (!Number.isNaN(t)) return t;
    const n = Number(v);
    if (Number.isFinite(n) && v.trim() !== '') return n;
  }
  return null;
}

function loadProgress() {
  try {
    const parsed = JSON.parse(fs.readFileSync(PROGRESS_FILE, 'utf8'));
    if (parsed && typeof parsed === 'object' && 'data' in parsed) return parsed;
  } catch { /* missing or corrupt -> treat as empty; never crash */ }
  return { updatedAt: null, data: null };
}

function saveProgress(record) {
  // Atomic write: tmp file + rename, so a crash mid-write can't corrupt data.
  const tmp = PROGRESS_FILE + '.tmp';
  fs.writeFileSync(tmp, JSON.stringify(record, null, 2) + '\n', 'utf8');
  fs.renameSync(tmp, PROGRESS_FILE);
}

/** Only [A-Za-z0-9._-] segments, no dotfiles, no traversal. */
function safeSegment(s) {
  return /^[A-Za-z0-9][A-Za-z0-9._-]*$/.test(s) && !s.includes('..');
}

// ---------- routes ----------
async function handleProgress(req, res) {
  if (req.method === 'GET') {
    const cur = loadProgress();
    return sendJson(res, 200, { updatedAt: cur.updatedAt, data: cur.data });
  }
  if (req.method === 'PUT') {
    let body;
    try { body = JSON.parse(await readBody(req)); }
    catch (e) { return sendJson(res, e.status || 400, { error: e.status ? e.message : 'invalid JSON body' }); }
    if (!body || typeof body !== 'object' || !('data' in body)) {
      return sendJson(res, 400, { error: 'body must be { updatedAt, data }' });
    }
    const incomingMs = toMs(body.updatedAt);
    if (incomingMs === null) {
      return sendJson(res, 400, { error: 'updatedAt must be an ISO-8601 string or epoch milliseconds' });
    }
    const cur = loadProgress();
    const curMs = toMs(cur.updatedAt);
    // Conflict rule: newest updatedAt wins. Stale/equal writes are NOT
    // applied; the current record is returned so the client can sync down.
    if (curMs !== null && incomingMs <= curMs) {
      return sendJson(res, 200, { applied: false, reason: 'stale', updatedAt: cur.updatedAt, data: cur.data });
    }
    const record = { updatedAt: new Date(incomingMs).toISOString(), data: body.data };
    saveProgress(record);
    return sendJson(res, 200, { applied: true, updatedAt: record.updatedAt, data: record.data });
  }
  return sendJson(res, 405, { error: 'method not allowed' }, { Allow: 'GET, PUT' });
}

function handleLessons(req, res, url) {
  if (req.method !== 'GET') return sendJson(res, 405, { error: 'method not allowed' }, { Allow: 'GET' });
  let raw;
  try { raw = fs.readFileSync(LESSONS_FILE, 'utf8'); }
  catch { return sendJson(res, 404, { error: 'lessons file not found on server' }); }
  let lessons;
  try { lessons = JSON.parse(raw); }
  catch { return sendJson(res, 500, { error: 'lessons file is not valid JSON' }); }
  const version = lessons && typeof lessons === 'object' ? lessons.version : undefined;
  const etag = '"' + crypto.createHash('sha256').update(raw).digest('hex').slice(0, 32) + '"';
  // Version check: client passes ?version=<n> (or If-None-Match) and gets
  // 304 when it already has the current word bank — no re-download.
  const clientVersion = url.searchParams.get('version');
  if ((version !== undefined && clientVersion !== null && String(version) === clientVersion) ||
      req.headers['if-none-match'] === etag) {
    res.writeHead(304, { ETag: etag, 'Access-Control-Allow-Origin': CORS_ORIGIN });
    return res.end();
  }
  res.writeHead(200, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(raw),
    ETag: etag,
    'Cache-Control': 'no-cache',
    'Access-Control-Allow-Origin': CORS_ORIGIN,
  });
  return res.end(raw);
}

function handleAudio(req, res, lesson, word) {
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    return sendJson(res, 405, { error: 'method not allowed' }, { Allow: 'GET, HEAD' });
  }
  if (!safeSegment(lesson) || !safeSegment(word)) {
    return sendJson(res, 400, { error: 'invalid lesson or word' });
  }
  // word may carry its extension (cat.mp3) or not (cat -> try known exts).
  const candidates = AUDIO_EXTS.includes(path.extname(word).toLowerCase())
    ? [word]
    : AUDIO_EXTS.map((ext) => word + ext);
  for (const name of candidates) {
    const file = path.join(AUDIO_DIR, lesson, name);
    if (!file.startsWith(AUDIO_DIR + path.sep)) continue; // traversal guard
    let stat;
    try { stat = fs.statSync(file); } catch { continue; }
    if (!stat.isFile()) continue;
    res.writeHead(200, {
      'Content-Type': AUDIO_TYPES[path.extname(name).toLowerCase()] || 'application/octet-stream',
      'Content-Length': stat.size,
      'Cache-Control': 'public, max-age=86400',
      'Access-Control-Allow-Origin': CORS_ORIGIN,
    });
    if (req.method === 'HEAD') return res.end();
    return fs.createReadStream(file).pipe(res);
  }
  return sendJson(res, 404, { error: 'audio not found', lesson, word });
}

const server = http.createServer(async (req, res) => {
  try {
    const url = new URL(req.url, 'http://localhost');
    const pathname = decodeURIComponent(url.pathname);

    if (req.method === 'OPTIONS') {
      res.writeHead(204, {
        'Access-Control-Allow-Origin': CORS_ORIGIN,
        'Access-Control-Allow-Methods': 'GET, PUT, HEAD, OPTIONS',
        'Access-Control-Allow-Headers': 'Content-Type, X-Api-Key, If-None-Match',
        'Access-Control-Max-Age': '86400',
      });
      return res.end();
    }
    if (pathname === '/health') return sendJson(res, 200, { ok: true });

    if (!pathname.startsWith('/api/')) return sendJson(res, 404, { error: 'not found' });
    if (!authorized(req)) return sendJson(res, 401, { error: 'missing or invalid X-Api-Key' });

    if (pathname === '/api/progress') return await handleProgress(req, res);
    if (pathname === '/api/lessons') return handleLessons(req, res, url);
    const m = pathname.match(/^\/api\/audio\/([^/]+)\/([^/]+)$/);
    if (m) return handleAudio(req, res, m[1], m[2]);
    return sendJson(res, 404, { error: 'not found' });
  } catch (e) {
    console.error(e);
    if (!res.headersSent) sendJson(res, 500, { error: 'internal error' });
  }
});

server.listen(PORT, HOST, () => {
  console.log(`english-ipa sync server listening on http://${HOST}:${PORT}`);
  console.log(`data: ${PROGRESS_FILE} | lessons: ${LESSONS_FILE} | audio: ${AUDIO_DIR}`);
});
