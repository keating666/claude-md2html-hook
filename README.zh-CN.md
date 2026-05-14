# claude-md2html-hook

> 一个 Claude Code 的 [PostToolUse hook](https://docs.claude.com/en/docs/claude-code/hooks)：每次编辑 Markdown 文件，自动在同目录生成一份 HTML——GitHub 风排版、中文友好、单文件可分享。

**English README: [README.md](./README.md)**

---

## 做什么的

每次 Claude Code 写入 / 编辑 `.md` 文件，hook 自动用 `pandoc` 生成同名 `.html`，CSS 全部内嵌。你可以直接用浏览器预览、分享或打印，不用切换工具。

```
~/Desktop/notes/会议纪要.md    ← 你编辑这个
~/Desktop/notes/会议纪要.html  ← hook 自动生成这个
```

### 为什么用它

- **零成本预览**：浏览器打开 `.html` 就行。不用装 markdown-preview 插件。
- **单文件可分享**：CSS 通过 `--embed-resources` 内嵌。把 `.html` 发给任何人都能直接看。
- **对 AI 工作流友好**：`CLAUDE.md` / `AGENTS.md` / `WORK_LOG.md` 这些 AI 上下文文件默认跳过——它们是给模型读的，不是给人读 html 的。
- **静默 & 安全**：错误只写日志，不会打断你和 Claude Code 的对话。

### 什么情况下不用它

- 你不会在浏览器里读渲染后的 Markdown。
- 你已经有满意的 live-preview 插件。
- 你的 `.md` 在 git 仓库里，生成 `.html` 会污染 commit（需要把 `*.html` 加进 `.gitignore`）。

---

## 快速开始

```bash
git clone https://github.com/keating666/claude-md2html-hook.git
cd claude-md2html-hook
./install.sh
```

就这样。用 Claude Code 编辑 `~/Desktop` 下任意 `.md`，旁边就会出现一个 `.html`。

### 依赖

- **macOS 或 Linux**（bash 4+）
- **[pandoc](https://pandoc.org/installing.html)**：Markdown → HTML 转换
- **[jq](https://jqlang.github.io/jq/)**：安全合并 `settings.json`
- **[Claude Code](https://claude.com/claude-code)**：启用了 hooks

`install.sh` 会自动检测依赖，缺什么会打印安装命令。

---

## 配置

编辑 `~/.config/md2html/md2html.conf`（`install.sh` 会自动从模板创建）：

```bash
# 路径白名单（用冒号分隔，类似 $PATH）
ALLOWLIST_PATHS="$HOME/Desktop:$HOME/Documents:$HOME/dev:$HOME/projects"

# 文件名黑名单（用竖线分隔）
# 默认排除 AI 上下文文件（不需要 html 预览）
FILENAME_BLOCKLIST="CLAUDE.md|claude.md|AGENTS.md|WORK_LOG.md"

# 目录黑名单（扩展正则）
DIRECTORY_BLOCKLIST='/(node_modules|\.git|dist|build|\.next|\.venv|__pycache__|\.cache|target|vendor|\.output|\.nuxt|\.svelte-kit|out)/'

# 自定义样式文件（可选）
# STYLE_FILE="$HOME/.config/md2html/my-style.css"
```

改完不用重启 Claude Code，下一次编辑就生效。

### 自定义样式

默认 `style.css` 是 GitHub 风、对中文友好、跟随系统浅 / 深色。要用自己的：

```bash
cp ~/.claude/hooks/md-to-html/style.css ~/.config/md2html/my-style.css
# 编辑 my-style.css
# 然后在 md2html.conf 里设置 STYLE_FILE="$HOME/.config/md2html/my-style.css"
```

---

## 工作原理

```
Claude Code 编辑 foo.md
        ↓ （触发 PostToolUse hook）
convert.sh 从 stdin 读取 JSON，提取 file_path
        ↓
┌─ 跳过：不是 .md / 文件不存在
├─ 跳过：文件名在 FILENAME_BLOCKLIST 中
├─ 跳过：路径不在 ALLOWLIST_PATHS 任一前缀下
├─ 跳过：路径匹配 DIRECTORY_BLOCKLIST
└─ 跳过：foo.html 已经比 foo.md 新（增量）
        ↓
pandoc --standalone --embed-resources --to html5
        ↓
foo.html（CSS 内嵌，单文件）
```

日志在 `~/.local/state/md2html/convert.log`（或 `$XDG_STATE_HOME/md2html/`）。

---

## 测试

```bash
./tests/smoke-test.sh
```

跑 5 个沙箱测试：正常路径、文件名黑名单、目录黑名单、白名单边界、增量重生成。

---

## 卸载

```bash
./uninstall.sh
```

从 `settings.json` 移除 hook 注册（自动备份）、删除 hook 脚本。配置和日志保留——要彻底清理：

```bash
rm -rf ~/.config/md2html ~/.local/state/md2html
```

---

## 设计说明

**为什么用 hook 而不是后台进程？**
hook 只在 Claude Code 真正编辑文件时触发——没有 daemon、不用监听 inotify / fsevents、空闲时零开销。

**为什么用 pandoc，不用 Node / Python 的 Markdown 库？**
pandoc 一个二进制就能搞定 GFM 表格、任务列表、代码块、数学公式、脚注等所有特性，不依赖任何语言运行时。

**为什么默认带文件名黑名单？**
用 Claude Code 工作时，`CLAUDE.md` 这类文件每天会被改十几次。每次都重新生成 `.html` 既污染目录、又拖累文件索引——而且没人会在浏览器里读 `CLAUDE.html`。

**为什么用路径白名单，而不是"处处生效"？**
`~/Library/`、`node_modules`、`.git/` 等地方都藏着大量 `.md` 文件。默认白名单（`~/Desktop`、`~/Documents`、`~/dev`、`~/projects`）覆盖你真正手写的文档，其它一概不动。

更多见 [`docs/architecture.md`](./docs/architecture.md)。

---

## 贡献

欢迎提 issue 和 PR。这是个小而专的工具，添加新功能时请保持这个原则。

## License

[MIT](./LICENSE)
