# Architecture

> Design notes for `claude-md2html-hook`. Useful if you want to fork, customize, or contribute.

## Hook lifecycle

Claude Code fires a `PostToolUse` hook every time a tool call completes. The hook receives the tool name and a JSON payload via stdin, and runs as a separate process. See the [official hooks doc](https://docs.claude.com/en/docs/claude-code/hooks) for the full event model.

For this project we register on the matcher `Edit|Write|MultiEdit` — the three tool calls that mutate file contents. Every successful invocation of those tools triggers `convert.sh` once.

```
┌─────────────────────────────────────────────────────────────┐
│ Claude Code                                                 │
│   1. Edit / Write / MultiEdit tool succeeds                 │
│   2. Reads ~/.claude/settings.json → finds PostToolUse hook │
│   3. Spawns convert.sh, pipes JSON to stdin                 │
└────────────────────────────────┬────────────────────────────┘
                                 │ stdin: {"tool_input":{"file_path":"..."},...}
                                 ▼
┌─────────────────────────────────────────────────────────────┐
│ convert.sh                                                  │
│   1. Source config (if exists)                              │
│   2. Parse file_path from stdin via jq                      │
│   3. Apply allowlist + blocklists                           │
│   4. Check if .html is already newer (incremental)          │
│   5. Spawn pandoc → write foo.html next to foo.md           │
│   6. Log result (success / skip / error)                    │
│   7. exit 0  ← always; failures must not block Claude Code  │
└─────────────────────────────────────────────────────────────┘
```

## Design principles

### 1. Always `exit 0`

Hooks that fail loudly are worse than hooks that fail silently. If pandoc errors out or jq returns nothing, we log it and exit cleanly. The hook is a convenience, not a critical path — it must never make Claude Code feel broken.

### 2. Allowlist over blocklist for paths

Lots of `.md` files live in places you don't author: `~/Library/`, `node_modules`, system caches, downloaded repos. Defaulting to "run everywhere unless explicitly excluded" would generate `.html` litter all over your home directory. Defaulting to "only run under user-authored doc roots" is safer and matches actual usage.

The default allowlist (`~/Desktop:~/Documents:~/dev:~/projects`) is a reasonable starting point — users edit it in their config.

### 3. Filename blocklist for AI context files

`CLAUDE.md`, `AGENTS.md`, `WORK_LOG.md` and similar files are read by AI assistants, not by humans in a browser. Regenerating their HTML on every edit creates:

- Folder noise (every `CLAUDE.md` gets a `CLAUDE.html` sibling)
- File-index bloat (Finder, Spotlight, IDE search all see double the files)
- Misleading staleness (the `.html` looks like a separate doc but is just stale duplicate state)

So we exclude them by default. Users who *do* want HTML versions of these files just remove the entry from `FILENAME_BLOCKLIST`.

### 4. Incremental conversion

Claude Code might trigger `Edit` on a file multiple times during a single conversation. If the resulting `.md` content didn't change (e.g., a no-op edit, or a re-write of the same content), pandoc would still regenerate the `.html` and bump its mtime. We avoid this by checking `[[ "$HTML_PATH" -nt "$FILE_PATH" ]]` — if the html is newer than the md, skip.

### 5. Configuration over code

Hard-coding paths and filenames into a shell script makes forking painful for anyone with a different workflow. The split is:

- **`hooks/convert.sh`** — pure logic, no personal paths
- **`hooks/style.css`** — visual defaults, no personal content
- **`config/md2html.conf.example`** — defaults, copied to `~/.config/md2html/md2html.conf` on install
- **`~/.config/md2html/md2html.conf`** — user's actual config (never touched after install)

### 6. `jq` for `settings.json`

`~/.claude/settings.json` is a shared resource. Other tools (peon-ping, other custom hooks, formatters) may write to it. `install.sh` must:

- Read existing JSON
- Add our specific hook entry
- Write back without touching anything else
- Back up the original first

`jq` is the right tool for this — `sed`/`awk` JSON manipulation is a recipe for corruption.

### 7. Standalone HTML output

`pandoc --standalone --embed-resources` produces a single self-contained `.html` file. CSS is inlined; if you ever extend the stylesheet to reference images, they'd be base64-embedded too. This means:

- You can send a single `.html` to anyone — no missing-file-on-recipient-side problems.
- You can open it offline.
- You can archive it (paste into a note app, email it, drop into a wiki).

## File layout after install

```
~/.claude/
├── hooks/
│   └── md-to-html/
│       ├── convert.sh        ← installed from repo
│       └── style.css         ← installed from repo
└── settings.json             ← jq-merged: PostToolUse hook entry added

~/.config/md2html/
└── md2html.conf              ← copied from md2html.conf.example on first install

~/.local/state/md2html/
└── convert.log               ← every hook invocation logged here
```

## Adding a new feature

If you want to extend the hook (e.g., support `.markdown` extension, add a PDF output, generate a TOC), the touch points are:

1. **Logic change** → `hooks/convert.sh`
2. **Visual change** → `hooks/style.css`
3. **New config knob** → add a default in `convert.sh` *and* document in `config/md2html.conf.example`
4. **New dependency** → add a check in `install.sh` and document in README
5. **Behavioral test** → add a case to `tests/smoke-test.sh`

Keep the hook fast (< 500ms typical) and silent (no terminal output). Anything else degrades the Claude Code experience.
