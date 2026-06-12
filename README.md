# git-sync-check

A [Claude Code](https://claude.com/claude-code) skill + hook that keeps the
model honest about the **current** state of a shared git working tree before
it touches anything.

## The problem

When more than one writer shares a working tree — you, a Claude session, a
second parallel Claude session, a teammate — the model's memory of the tree
goes stale the moment someone else acts. Acting on that stale picture causes
real damage. All of these happened to the tree this skill was born in:

- merge-conflict markers committed and pushed inside `migrate.py`
- a deploy built from a tree that was one commit behind origin
- `git add -A` sweeping another session's half-typed WIP into a commit
- a "cleanup" that reverted a feature the parallel session had just finished

## What's inside

Two layers that work together:

| Layer | What it does | Guarantee |
|---|---|---|
| **Skill** (`SKILL.md`) | Teaches the model the pre-flight routine: fetch → status → ahead/behind, a decision matrix, and how to classify foreign uncommitted files | Model-triggered (reliable in practice — the description is tuned for it) |
| **Hook** (`scripts/preflight.*`) | A `UserPromptSubmit` hook that injects a compact `[git-sync]` status block into context before **every** prompt | Hard guarantee, runs at the harness level |

The skill knows about the hook: when a fresh `[git-sync]` block is already
in context, the model skips re-running the commands and acts on the snapshot
directly.

## Install the skill

```bash
git clone https://github.com/tuwulalo/git-sync-check ~/.claude/skills/git-sync-check
```

That's it — Claude Code picks up `~/.claude/skills/` automatically.

## Install the hook (optional, recommended for shared trees)

Add to your project's `.claude/settings.json`:

**macOS / Linux:**

```json
{
  "hooks": {
    "UserPromptSubmit": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "bash ~/.claude/skills/git-sync-check/scripts/preflight.sh",
            "timeout": 20,
            "statusMessage": "git-sync pre-flight"
          }
        ]
      }
    ]
  }
}
```

**Windows:**

```json
{
  "hooks": {
    "UserPromptSubmit": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "powershell -NoProfile -ExecutionPolicy Bypass -File \"%USERPROFILE%\\.claude\\skills\\git-sync-check\\scripts\\preflight.ps1\"",
            "timeout": 20,
            "statusMessage": "git-sync pre-flight"
          }
        ]
      }
    ]
  }
}
```

Both scripts default to the current working directory (the project the
session runs in) and accept an explicit repo path as the first argument.
`git fetch` is throttled to once per 60 seconds so prompts stay fast; clean
state costs one line of context:

```
[git-sync] clean, synced with origin/main
```

Dirty state shows the counters, the files, and a one-line reminder:

```
[git-sync] ahead:0 behind:1 dirty:3
   M backend/app/models.py
   M backend/app/api/admin_api.py
  ?? backend/app/services/admin_roles.py
[git-sync] before editing: classify foreign uncommitted files (a parallel
session may be mid-work); rebase if behind; commit only your own files,
never 'git add -A'
```

## What the skill actually teaches

The full text is in [SKILL.md](SKILL.md); the core ideas:

- **Pre-flight before the first edit** — fetch, status, ahead/behind, in one
  tool call.
- **Classify dirty files before touching anything.** Files your task will
  edit are fine. Files unrelated to your task are likely a parallel session
  mid-work: don't stage, don't revert, don't "fix" — route around and say so.
- **Conflict markers never reach a commit.** Resolve them only in files your
  own task touches; foreign ones get flagged, not edited.
- **The pre-flight is a snapshot, not a lease.** Re-check `status` right
  before committing; stage only your own files.
- **Healthy state costs one line of report.** Don't narrate the commands.

## Tested

`evals/evals.json` contains the scenarios used to validate the skill with
sandboxed fixture repositories (origin ahead + foreign WIP file; uncommitted
merge-conflict markers). In testing, agents with this skill installed
rebased cleanly without clobbering the remote commit, committed only their
own files, never let conflict markers reach history, and reported foreign
WIP to the user — including agents that weren't explicitly told to use the
skill (the description auto-triggers).

## License

[MIT](LICENSE)
