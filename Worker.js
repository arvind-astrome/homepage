// Puter Worker: the notes endpoint. Deploy with Deploy.sh (it fills in the secret).
//   POST   /notes   {session, text|message, level?, opTask?, host?, branch?, cwd?, claudeSession?}
//                                                                  store a note
//   GET    /notes                                                  all notes
//   PATCH  /notes?id=A&id=B&archived=1|0
//                                check off (archive) or restore those notes
//   DELETE /notes?id=A&id=B      clear exactly those notes (what the page uses)
//   DELETE /notes?session=X[&opTask=N]
//                                clear one session: X is the claudeSession if notes have one,
//                                otherwise the session name. With opTask, only that task's
//                                notes ("" = notes without a task). No params = everything.
// Every request needs:  Authorization: Bearer <secret>   (or X-Note-Secret)
// CORS is handled explicitly below so a page on gitlab.io can call this.

const SECRET = '__NOTE_SECRET__'; // replaced at deploy time, never commit a real one
const KEY_PREFIX = 'note:';
const MAX_NOTES_PER_SESSION = 100;
const MAX_TEXT_LENGTH = 4000;
const MAX_SESSION_LENGTH = 60;
const LEVELS = ['info', 'done', 'ask', 'error'];

// Trim, cap the length, and blank anything that doesn't match the pattern.
function cleanField(value, max, pattern) {
  const text = String(value == null ? '' : value).trim().slice(0, max);
  return pattern && !pattern.test(text) ? '' : text;
}
// A "card" on the page is one Claude session if known, else the session name.
const cardKey = (note) => note.claudeSession || note.session;

const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, PATCH, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-Note-Secret',
};

function reply(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
  });
}

function authorized(request) {
  if (!SECRET || SECRET.startsWith('__NOTE_')) return false; // refuse to run unconfigured
  const header = request.headers.get('authorization') || '';
  const given = header.replace(/^Bearer\s+/i, '') || request.headers.get('x-note-secret') || '';
  if (given.length !== SECRET.length) return false;
  let diff = 0; // constant-time compare
  for (let i = 0; i < given.length; i++) diff |= given.charCodeAt(i) ^ SECRET.charCodeAt(i);
  return diff === 0;
}

// One KV entry per note, so simultaneous posts from different sessions can't
// overwrite each other (a single shared array would).
async function listNotes() {
  const entries = await me.puter.kv.list(KEY_PREFIX + '*', true);
  return (entries || [])
    .map((entry) => (entry && entry.value !== undefined ? entry.value : null))
    .filter((note) => note && note.session && note.text)
    .sort((a, b) => a.ts - b.ts);
}

router.options('/*path', () => new Response(null, { status: 204, headers: CORS_HEADERS }));

router.get('/notes', async ({ request }) => {
  if (!authorized(request)) return reply({ error: 'unauthorized' }, 401);
  return reply(await listNotes());
});

router.post('/notes', async ({ request }) => {
  if (!authorized(request)) return reply({ error: 'unauthorized' }, 401);
  let data;
  try { data = await request.json(); } catch (_) { return reply({ error: 'invalid JSON' }, 400); }
  data = data && typeof data === 'object' ? data : {};

  const session = String(data.session || '').trim().slice(0, MAX_SESSION_LENGTH);
  const text = String(data.text || data.message || '').trim().slice(0, MAX_TEXT_LENGTH);
  if (!session || !text) return reply({ error: 'session and text are required' }, 400);

  const id = crypto.randomUUID();
  const ts = Date.now();
  const note = {
    id, session, text, ts,
    level: LEVELS.includes(data.level) ? data.level : 'info',
    opTask: /^0+$/.test(String(data.opTask)) ? '' : cleanField(data.opTask, 12, /^\d+$/), // 0 = no task
    host: cleanField(data.host, 100),
    branch: cleanField(data.branch, 200),
    cwd: cleanField(data.cwd, 500),
    claudeSession: cleanField(data.claudeSession, 100, /^[\w.-]+$/),
  };
  // Zero-padded timestamp in the key keeps entries in time order.
  await me.puter.kv.set(`${KEY_PREFIX}${String(ts).padStart(15, '0')}:${id}`, note);

  // Drop the oldest notes of this card beyond the cap.
  const mine = (await listNotes()).filter((n) => cardKey(n) === cardKey(note) && n.opTask === note.opTask);
  for (const old of mine.slice(0, Math.max(0, mine.length - MAX_NOTES_PER_SESSION))) {
    await me.puter.kv.del(`${KEY_PREFIX}${String(old.ts).padStart(15, '0')}:${old.id}`);
  }
  return reply(note, 201);
});

router.patch('/notes', async ({ request }) => {
  if (!authorized(request)) return reply({ error: 'unauthorized' }, 401);
  const params = new URL(request.url).searchParams;
  const ids = new Set(params.getAll('id'));
  const archived = params.get('archived') !== '0';
  if (!ids.size) return reply({ error: 'id is required' }, 400);
  const targets = (await listNotes()).filter((n) => ids.has(n.id));
  for (const note of targets) {
    note.archived = archived;
    await me.puter.kv.set(`${KEY_PREFIX}${String(note.ts).padStart(15, '0')}:${note.id}`, note);
  }
  return reply({ ok: true, updated: targets.length });
});

router.delete('/notes', async ({ request }) => {
  if (!authorized(request)) return reply({ error: 'unauthorized' }, 401);
  const params = new URL(request.url).searchParams;
  const session = params.get('session');
  const task = params.get('opTask'); // null = any task
  const ids = new Set(params.getAll('id'));
  const doomed = (await listNotes()).filter((n) => ids.size
    ? ids.has(n.id)
    : (!session || cardKey(n) === session) && (task === null || (n.opTask || '') === task));
  for (const note of doomed) {
    await me.puter.kv.del(`${KEY_PREFIX}${String(note.ts).padStart(15, '0')}:${note.id}`);
  }
  return reply({ ok: true, removed: doomed.length });
});

