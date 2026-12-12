## Session notes board

I run several Claude Code sessions at once and lose track of them. Keep me posted
by sending short notes to my notes board (shown on my homepage, grouped by session).

Send a note with:

    /home/arvind/Codes/homepage/Note.sh [-l LEVEL] [-s SESSION] "message"

Levels:
- `info`  (default) progress: what you are starting or have found
- `done`  a task or milestone finished
- `ask`   you are blocked and need a decision or input from me
- `error` something failed that I should know about

When to send: when you start a task, at meaningful milestones, when you finish,
when you are blocked waiting on me, and on failures. One or two plain sentences,
written so I can understand them cold, without remembering the context.
Do not send a note for every tool call.

Session name: use `NOTE_SESSION` if set, otherwise it defaults to the repo name.
If I gave this session a name, pass it with `-s`.
If the command prints that it could not reach the server, carry on; it is not an error in your task.
