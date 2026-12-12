# Notes Board

A homepage that shows what each of my Claude Code sessions is doing. Sessions send
short notes; the page lists them as cards, one per session, newest note first.
Messages can also ring my phone.

The old page (a Puter-backed to-do list with voice control) was replaced entirely.

## How it works

```
Claude session ──▶ MessageUser.sh ──┬─▶ Note.sh ──▶ Puter Worker ──▶ Puter KV
                                    │               notes-board.puter.work   ▲
                                    └─▶ MacroDroid webhook ──▶ phone         │
Browser (static page on GitHub Pages) ──────── polls every 8s ───────────────┘
```

- **Page** (`index.html`): static, no build step. Groups notes by session, sorts
  sessions by latest activity, and highlights a session whose latest note is a
  question (`ask`) or failure (`error`). The tab title shows how many need me.
  Dark theme; colours are CSS variables at the top of the file.
- **Backend** (`Worker.js`): a Puter Worker, free under the Puter allowance, with a
  public URL. One KV entry per note, so simultaneous posts can't overwrite each
  other. Every request needs the secret. CORS is answered by the worker so the page
  can live on another origin.
- **Senders**: `Note.sh` posts to the board only. `MessageUser.sh` posts to the board
  *and* triggers my phone through MacroDroid.

### Note levels

| level   | meaning                                   | card colour |
|---------|-------------------------------------------|-------------|
| `info`  | progress (default)                        | blue        |
| `done`  | task or milestone finished                | green       |
| `ask`   | blocked, needs a decision from me         | amber       |
| `error` | something failed                          | red         |

## Files

| file | purpose |
|------|---------|
| `index.html` | the page |
| `Worker.js` | the Puter Worker (`POST/GET/DELETE /notes`). Holds a placeholder instead of the secret |
| `Deploy.sh` | deploys `Worker.js` with the secret filled in |
| `Note.sh` | posts a note to the board: `Note.sh [-l level] [-s session] "message"` |
| `MessageUser.sh` | copy of my `message-user` command: board note + phone notification |
| `ClaudeInstructions.md` | snippet to paste into `CLAUDE.md` so sessions know when to post |
| `.github/workflows/Pages.yml` | publishes `index.html` to GitHub Pages on every push to `main` |
| `SECRET.env` | my secrets. **Gitignored, never commit** (see below) |

`SECRET.env` holds:

```
export NOTE_SECRET=...                  # shared secret for the worker
export MACRODROID_WEBHOOK_URL=...       # phone webhook (the URL itself is a secret)
```

## Setup

1. **Secrets**: create `SECRET.env` as above.
2. **Deploy the worker** (once, and again after editing `Worker.js`):
   ```
   npm install -g @heyputer/cli
   puter login
   . ./SECRET.env && ./Deploy.sh notes-board
   ```
   Live at `https://notes-board.puter.work`. Deploying under the same name replaces
   the worker. Propagation can take ~30 s and the CLI can't confirm readiness.
3. **Publish the page**: in the GitHub repo go to *Settings, Pages, Source: GitHub
   Actions* (one-time). After that every push to `main` redeploys it.
4. **Open the page**, click *settings*, enter the worker URL and the secret. They are
   stored only in that browser's `localStorage`.
5. **Sessions**: call `MessageUser.sh` (phone + board) or `Note.sh` (board only).
   Session name defaults to `$NOTE_SESSION`, else the git repo name; `-s` overrides it.

### `MessageUser.sh`

```
MessageUser.sh [-l info|done|ask|error] [-s sessionName] "message"
```

It reads `SECRET.env` next to the script (values already set in the environment win).
It posts to the board first, best-effort, then to the phone. The phone request also
carries a `level` parameter, so the MacroDroid macro can ring only for `ask`/`error`.
Whether and how the phone rings is configured in the macro on the phone, not here.

My original `~/.local/bin/message-user` is untouched and still works. To make
sessions use the new one, point the command at this copy, e.g.
`ln -sf /home/arvind/Codes/homepage/MessageUser.sh ~/.local/bin/message-user`.

## API

All routes need `Authorization: Bearer <secret>` (or `X-Note-Secret`).

- `POST /notes` with JSON `{session, text (or message), level?}` returns 201
- `GET /notes` returns all notes, oldest first
- `DELETE /notes?session=X` clears one session; without the parameter it clears everything

Limits: 100 notes kept per session, 4000 characters per note, 60 per session name.

## Security

- Secrets live in `SECRET.env` (gitignored) and in the deployed worker. The committed
  `Worker.js` only has a placeholder, and the worker refuses all requests until a
  real secret is deployed. The repo and page are public; the page shows nothing
  without the secret.
- The secret is compared in constant time. Note text is rendered with `textContent`,
  never as HTML.
- **Old credentials in git history.** Earlier versions of this project (JSONBin and
  Pantry experiments) committed API keys that are still visible in the public
  history. They are not in the current files, but they must be treated as leaked:
  rotate the JSONBin master/access keys and the Pantry ID.

## Status and known gaps

- Worker deployed and tested live with `curl`, `Note.sh` and `MessageUser.sh`: auth
  rejection, post, read, clear, and the CORS preflight all work.
- **Not yet checked in a browser**: the page against the live worker, and the
  settings flow.
- The page polls (about 8 s delay); a Puter Worker can't stream live updates.
- A worker deployed with a user token runs in its own sandboxed KV, so these notes
  aren't visible to other Puter apps.
- Puter's CLI is beta. Free workers allow 5 concurrent calls, well above this use.

## History

An earlier local Node, then Python, server was built and removed once the page had to
be static. A bug in `Deploy.sh` replaced the placeholder text everywhere in the
worker, including its "unconfigured" check, which made it reject the real secret. It
now rewrites only the `const SECRET` line.
