## Session notes board

I run several Claude Code sessions at once and lose track of them. Keep me posted
with the `message-user` command. It puts a note on my notes board (grouped by task,
then by session) and pings my phone.

    message-user [-t OP_TASK] [-l LEVEL] [-c CLAUDE_SESSION_ID] "message"

- `-t` / `--op-task`: the OpenProject task number you are working on (`1234`, `OP-1234`
  or `#1234`). Always pass it when you know it; the board groups by it.
- `-l` / `--level`: how serious the message is.
  - `info`  (default) progress: what you are starting or have found
  - `done`  a task or milestone finished
  - `ask`   you are blocked and need a decision or input from me
  - `error` something failed that I should know about
- `-c` / `--claude-session`: your Claude session id, in the form `session_01...`. Pass it
  every time; it gives this session its own card and a link back to it. Use the real
  session id only. The UUID inside your scratchpad directory path (for example
  `.../c69c8f29-2f62-.../scratchpad`) is NOT the session id; do not use it.
- Host, git branch and working directory are filled in automatically.
- `message-user --help` lists everything.

When to send: when you start a task, at meaningful milestones, when you finish, when
you are blocked waiting on me, and on failures. One or two plain sentences, written so I
can understand them cold. Do not send a note for every tool call.

`ask` and `error` can ring my phone, so use them only when I really need to act.
If the command prints a warning that the board post failed, carry on; it is not an
error in your task.
