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

- **Page** (`index.html`): static, no build step. One **section per OP task**
  (sessions with no task go under "No task"), and inside it one **card per Claude
  session**. A card shows its notes (newest first), the host, git branch and working
  directory, and an **open in Claude** link. A card is highlighted when its latest
  note is a question (`ask`) or failure (`error`), and the tab title shows how many
  need me. Dark theme; colours are CSS variables at the top of the file.
  - A session that worked on several tasks appears under each one, with only that
    task's notes.
  - Notes sent before the session id was passed are attributed to the one Claude
    session seen with the same session name, host and directory, so they don't make a
    second card. (If several sessions share all three, they stay separate.)
  - "clear session" removes exactly the notes on that card.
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
| `MessageUserBody.sh` | **the one implementation** of the `message-user` command (board + phone) |
| `MessageUser.sh` | thin wrapper: loads `SECRET.env`, runs the body. For use inside the repo |
| `Note.sh` | thin wrapper: same as `MessageUser.sh --no-phone` (board only) |
| `Build.sh` | builds `Dist/MessageUser`: the body plus your secrets in one self-contained file |
| `Dist/` | build output. **Contains real secrets: gitignored, never commit or share** |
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
5. **Sessions**: use `message-user` (see below; install the single-file build).
6. **Claude link** (optional): the page builds "open in Claude" from the template in
   *settings*, default `https://claude.ai/code/{id}`, where `{id}` is the session id.
   Session ids look like `session_01...` and are used as given. I haven't verified
   that the link opens for every kind of session, so change the template there if
   yours live elsewhere (it must start with `https://`). Sessions must pass the real
   session id, not the UUID in their scratchpad directory path.

## The `message-user` command

```
message-user [options] "message"
```

Run `message-user --help` for the full reference.

| option | meaning | default |
|--------|---------|---------|
| `-t, --op-task N` | OpenProject task number (`1234`, `OP-1234` or `#1234`). The page groups sessions into one section per task; `0` means no task | none |
| `-l, --level L` (alias `--seriousness`) | `info` progress, `done` finished, `ask` blocked and needs me, `error` failed | `info` (env `NOTE_LEVEL`) |
| `-c, --claude-session ID` | Claude session id: own card on the page plus an "open in Claude" link | env `CLAUDE_SESSION_ID`, else none |
| `-s, --session NAME` | card title | env `NOTE_SESSION`, else the git repo name |
| `-H, --host NAME` | machine name | `hostname` |
| `-b, --branch NAME` | git branch | current branch of `--cwd` (short commit id if detached; empty outside git) |
| `-d, --cwd PATH` | working directory (recorded as given; need not exist locally) | current directory |
| `--no-phone` | board only | off |
| `--dry-run` | print what would be sent, send nothing | off |
| `-h, --help` | show help | |

Options also accept the `--option=value` form. Exit status: `0` sent, `1` phone
notification failed, `2` bad usage. A failed board post only prints a warning.

```
message-user "Starting the auth refactor"
message-user -t 1234 -l done "Migration finished, tests green"
message-user --op-task OP-1234 --level ask --claude-session session_01AbC \
             "Drop the legacy token endpoint?"
message-user --dry-run -t 1234 "preview the payload"
```

How the page uses it: the **op task** decides the section; the **Claude session id**
(or, without one, the session name) decides the card, so two Claude sessions in the
same repo get separate cards; **level** sets the card colour and the "need you" count.
It posts to the board first, then to the phone. The phone request also carries `level`,
so the MacroDroid macro can ring only for `ask`/`error`; how the phone rings is
configured in the macro on the phone, not here.

### Single-file build (easiest to deploy)

```
./Build.sh
cp Dist/MessageUser ~/.local/bin/message-user
```

`Dist/MessageUser` needs only `bash`, `curl` and `python3`. It carries the secrets as
defaults (environment values still win), so it can be copied to any machine without the
repo or `SECRET.env`. Rebuild after changing `SECRET.env` or `MessageUserBody.sh`.
There is only one copy of the logic (`MessageUserBody.sh`); the wrappers and the build
all use it.

My original `~/.local/bin/message-user` is untouched and still works. Installing the
build over it (the `cp` above) replaces it.

## Search, AI help and Puter credits (on the page)

- **Search**: the box above the board filters as you type across note text, session,
  host, branch, directory, OP task (`op #1234`) and level (`ask`, `needs you`, ...).
  Matches are highlighted, every term must match, and a card's status still reflects its
  real latest note while you filter. Press `/` to focus the box, `Esc` to clear it.
- **Ask AI**: asks Puter's AI a question about the notes (for example "What needs me
  right now?"; there are one-click suggestions). It is built on Puter.js
  (`puter.ai.chat`), so you sign in with your own Puter account and it uses your own
  allowance, not mine. Details:
  - Puter.js is loaded only when you first press Ask (or on later visits, so the credits
    can show). Nothing is sent before you press Ask.
  - Pressing Ask sends the notes currently shown (the search results, if you are
    searching; at most the newest 300, trimmed to about 24,000 characters) to Puter's AI.
    Your worker URL and secret are never sent.
  - The notes are treated as untrusted text in the prompt, and the answer is shown as
    plain text.
  - **Model**: the cheapest. By default it tries `meta/muse-ember-1.1:free` (free), and
    if that errors, `nvidia/nemotron-3.5-lightning` (about $0.03 in / $0.10 out per 1M
    tokens). Each answer names the model that replied. Set a model in *settings* to use
    only that one. Model ids and prices come from Puter's model list and can change.
- **Puter credits**: the button next to *Ask AI* shows how much of your monthly Puter
  allowance is left (hover for used vs total; amber when under 15%), refreshed after
  every question. Click it to sign in and check. It uses `puter.auth.getMonthlyUsage()`,
  which counts your whole Puter account, not just this page.

## API

All routes need `Authorization: Bearer <secret>` (or `X-Note-Secret`).

- `POST /notes` with JSON `{session, text (or message), level?, opTask?, host?, branch?, cwd?, claudeSession?}`
  returns 201. Fields are trimmed and length-limited; `opTask` must be digits and
  `claudeSession` only `[A-Za-z0-9._-]`, otherwise they are stored empty.
- `GET /notes` returns all notes, oldest first
- `DELETE /notes?id=A&id=B` clears exactly those notes (what the page's "clear session" uses)
- `DELETE /notes?session=X[&opTask=N]` clears a session (`X` is the `claudeSession` if the
  notes have one, else the session name), optionally only one task's notes
- `DELETE /notes` with no parameters clears everything

Limits: 100 notes kept per card, 4000 characters per note, 60 per session name.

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
- The new fields (op task, host, branch, cwd, Claude session) were tested end to end:
  CLI to live worker, then the page rendered against it in jsdom (sections, cards,
  host/branch/cwd, Claude links). **Not yet looked at in a real browser**, and the
  `claude.ai/code/{id}` link format is unverified (it is configurable in settings).
- Search, Ask AI and the credits display are tested with a fake `puter` object in jsdom
  (including the model fallback). **Not yet tried against real Puter**: that needs your
  sign-in, so check that the free model answers and that the credits number looks right.
- The page polls (about 8 s delay); a Puter Worker can't stream live updates.
- A worker deployed with a user token runs in its own sandboxed KV, so these notes
  aren't visible to other Puter apps.
- Puter's CLI is beta. Free workers allow 5 concurrent calls, well above this use.

## History

An earlier local Node, then Python, server was built and removed once the page had to
be static. A bug in `Deploy.sh` replaced the placeholder text everywhere in the
worker, including its "unconfigured" check, which made it reject the real secret. It
now rewrites only the `const SECRET` line.
