# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - 2026-05-14

Initial public release.

### Added
- Core hook script (`hooks/convert.sh`) that converts `.md` → `.html` on Claude Code `Edit` / `Write` / `MultiEdit` tool use.
- Default GitHub-flavored stylesheet with CJK font stack, dark mode support, mobile responsive layout, print optimization.
- Configurable path allowlist, filename blocklist, and directory blocklist via `~/.config/md2html/md2html.conf`.
- Sensible defaults: skip `CLAUDE.md` / `claude.md` / `AGENTS.md` / `WORK_LOG.md` so AI context files don't pollute your filesystem with HTML duplicates.
- Incremental regeneration: skips conversion if `.html` is newer than `.md`.
- `install.sh` with dependency check and `jq`-based safe merge into `~/.claude/settings.json` (preserves other hooks).
- `uninstall.sh` with `jq`-based clean removal.
- Smoke test suite (`tests/smoke-test.sh`) covering happy path, blocklists, allowlist, and incremental behavior.
- Bilingual README (English + 简体中文).
