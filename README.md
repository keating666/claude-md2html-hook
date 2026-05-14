# claude-md2html-hook

> A Claude Code [PostToolUse hook](https://docs.claude.com/en/docs/claude-code/hooks) that automatically renders any Markdown file you edit into a standalone HTML file in the same folder — GitHub-flavored, Chinese-friendly, single-file shareable.

**中文版 README：[README.zh-CN.md](./README.zh-CN.md)**

---

## What it does

Every time Claude Code writes or edits a `.md` file in your workspace, this hook quietly runs `pandoc` to produce a sibling `.html` with embedded CSS — so you can preview, share, or print the document without leaving your editor.

```
~/Desktop/notes/meeting.md   ← you edit this
~/Desktop/notes/meeting.html ← hook generates this, automatically
```

### Why use it

- **Live preview without a server**: open the `.html` in any browser. No `markdown-preview` extension needed.
- **Single-file shareable**: CSS is inlined via `--embed-resources`. Drop the `.html` anywhere, it just works.
- **Sensible defaults for AI workflows**: `CLAUDE.md`, `AGENTS.md`, `WORK_LOG.md` and other AI context files are skipped by default — they're for the model, not for humans to read as web pages.
- **Silent & safe**: errors only go to a log file. Never blocks or disrupts Claude Code.

### Why _not_ use it

- You don't read rendered Markdown in a browser.
- You already have a live-preview plugin you like.
- Your `.md` files are committed to a repo where extra `.html` artifacts would be noise (you'll need to `.gitignore` them).

---

## Quick start

```bash
git clone https://github.com/keating666/claude-md2html-hook.git
cd claude-md2html-hook
./install.sh
```

That's it. Open a `.md` file in `~/Desktop` with Claude Code, edit it, and a `.html` will appear next to it.

### Requirements

- **macOS or Linux** (bash 4+)
- **[pandoc](https://pandoc.org/installing.html)** for Markdown → HTML conversion
- **[jq](https://jqlang.github.io/jq/)** for safe JSON merging into `settings.json`
- **[Claude Code](https://claude.com/claude-code)** with hooks enabled

The installer checks for missing dependencies and prints install commands.

---

## Configuration

Edit `~/.config/md2html/md2html.conf` (auto-created by `install.sh`):

```bash
# Paths where the hook is active (colon-separated, like $PATH)
ALLOWLIST_PATHS="$HOME/Desktop:$HOME/Documents:$HOME/dev:$HOME/projects"

# Filenames to never render (pipe-separated)
# Default excludes AI context files that don't need HTML preview
FILENAME_BLOCKLIST="CLAUDE.md|claude.md|AGENTS.md|WORK_LOG.md"

# Directory fragments to skip (extended regex)
DIRECTORY_BLOCKLIST='/(node_modules|\.git|dist|build|\.next|\.venv|__pycache__|\.cache|target|vendor|\.output|\.nuxt|\.svelte-kit|out)/'

# Custom stylesheet (optional)
# STYLE_FILE="$HOME/.config/md2html/my-style.css"
```

Changes take effect on the next Markdown edit. No restart needed.

### Customizing the look

The default `style.css` is GitHub-flavored, CJK-friendly, and supports light/dark via `prefers-color-scheme`. To use your own:

```bash
cp ~/.claude/hooks/md-to-html/style.css ~/.config/md2html/my-style.css
# edit my-style.css
# then set STYLE_FILE="$HOME/.config/md2html/my-style.css" in md2html.conf
```

---

## How it works

```
Claude Code edits foo.md
        ↓ (PostToolUse hook fires)
convert.sh reads stdin JSON, extracts file_path
        ↓
┌─ skip if not .md / file missing
├─ skip if filename in FILENAME_BLOCKLIST
├─ skip if path not under any ALLOWLIST_PATHS prefix
├─ skip if path matches DIRECTORY_BLOCKLIST
└─ skip if foo.html already newer than foo.md (incremental)
        ↓
pandoc --standalone --embed-resources --to html5
        ↓
foo.html (with inlined CSS, single file)
```

Logs go to `~/.local/state/md2html/convert.log` (or `$XDG_STATE_HOME/md2html/`).

---

## Testing

```bash
./tests/smoke-test.sh
```

Runs 5 sandbox tests: happy path, filename blocklist, directory blocklist, allowlist enforcement, and incremental regeneration.

---

## Uninstall

```bash
./uninstall.sh
```

Removes the hook from `settings.json` (with backup), deletes the hook scripts. Your config and logs are preserved — delete manually if you want a full wipe:

```bash
rm -rf ~/.config/md2html ~/.local/state/md2html
```

---

## Design notes

**Why a hook instead of a watcher process?**
The hook only runs when Claude Code actually edits a file — no daemon, no inotify/fsevents, no resource cost when idle.

**Why pandoc instead of a Node/Python Markdown library?**
Pandoc handles GFM tables, task lists, code blocks, math, footnotes out of the box, with one binary and no language runtime dependency.

**Why a filename blocklist by default?**
`CLAUDE.md` and friends change constantly while you work with Claude Code. Regenerating their HTML on every edit creates churn in your folder and bloats your file index — and nobody reads `CLAUDE.html` in a browser anyway.

**Why allowlist paths instead of "everywhere"?**
Lots of `.md` files live in `~/Library/`, `node_modules`, `.git/`, etc. The default allowlist (`~/Desktop`, `~/Documents`, `~/dev`, `~/projects`) catches the documents you actually author, and nothing else.

See [`docs/architecture.md`](./docs/architecture.md) for more.

---

## Contributing

Issues and PRs welcome. This is a small, focused tool — please keep additions in line with that spirit.

## License

[MIT](./LICENSE)
