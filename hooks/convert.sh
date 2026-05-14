#!/usr/bin/env bash
# claude-md2html-hook · 核心转换脚本
# 触发：Claude Code PostToolUse on Edit / Write / MultiEdit
# 行为：若 tool_input.file_path 指向一个 .md，则用 pandoc 渲染同名 .html
#
# 设计原则：
#   1. 静默：任何错误只写日志，不打扰用户（始终 exit 0）
#   2. 跳过：白名单 / 黑名单 / 非 .md / .html 已新 → 直接退出
#   3. 单文件：CSS / 资源内嵌，生成的 html 可独立分享
#
# 配置：~/.config/md2html/md2html.conf（首次运行自动从 example 拷贝）

set -u  # 不用 -e，因为我们故意要"任何失败都退 0"

# ============================================================================
# 路径常量
# ============================================================================
HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEFAULT_STYLE_FILE="$HOOK_DIR/style.css"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/md2html"
CONFIG_FILE="$CONFIG_DIR/md2html.conf"
LOG_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/md2html"
LOG_FILE="$LOG_DIR/convert.log"

mkdir -p "$LOG_DIR" 2>/dev/null || true

log() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG_FILE" 2>/dev/null
}

# ============================================================================
# 默认配置（被 config file 覆盖）
# ============================================================================

# 路径白名单：以下任一前缀匹配才会处理（用 : 分隔）
ALLOWLIST_PATHS="$HOME/Desktop:$HOME/Documents:$HOME/dev:$HOME/projects"

# 文件名黑名单：这些名字命中即跳过（| 分隔，case 语法）
FILENAME_BLOCKLIST="CLAUDE.md|claude.md|AGENTS.md|WORK_LOG.md"

# 目录黑名单：路径中出现以下片段即跳过（扩展正则）
DIRECTORY_BLOCKLIST='/(node_modules|\.git|dist|build|\.next|\.venv|__pycache__|\.cache|target|vendor|\.output|\.nuxt|\.svelte-kit|out)/'

# 样式文件路径（默认用 hook 同目录的 style.css）
STYLE_FILE="$DEFAULT_STYLE_FILE"

# ============================================================================
# 加载用户配置（如果存在）
# ============================================================================
if [[ -f "$CONFIG_FILE" ]]; then
  # shellcheck disable=SC1090
  source "$CONFIG_FILE" 2>/dev/null || log "WARN: failed to source $CONFIG_FILE"
fi

# ============================================================================
# 读取 stdin JSON（Claude Code 通过 stdin 传入 tool 调用信息）
# ============================================================================
INPUT="$(cat 2>/dev/null || true)"
if [[ -z "$INPUT" ]]; then
  exit 0
fi

# 容错：jq 失败也安静退出
if ! command -v jq >/dev/null 2>&1; then
  log "ERROR: jq not found in PATH"
  exit 0
fi

FILE_PATH="$(printf '%s' "$INPUT" | jq -r '.tool_response.filePath // .tool_input.file_path // empty' 2>/dev/null)"

# ============================================================================
# 跳过条件检查
# ============================================================================

# 1. 空路径 / 非 .md / 不存在 → 跳过
[[ -z "$FILE_PATH" ]] && exit 0
[[ "$FILE_PATH" != *.md ]] && exit 0
[[ ! -f "$FILE_PATH" ]] && exit 0

# 2. 文件名黑名单（AI 上下文规则 / 个人续接便签等不需要 html 预览的文件）
BASE_FILE="$(basename "$FILE_PATH")"
if [[ "$BASE_FILE" =~ ^(${FILENAME_BLOCKLIST})$ ]]; then
  log "SKIP (filename blocklist): $FILE_PATH"
  exit 0
fi

# 3. 路径白名单：必须以某个白名单前缀开头
ALLOWED=0
IFS=':' read -ra ALLOW_ARR <<< "$ALLOWLIST_PATHS"
for prefix in "${ALLOW_ARR[@]}"; do
  [[ -z "$prefix" ]] && continue
  if [[ "$FILE_PATH" == "$prefix"* ]]; then
    ALLOWED=1
    break
  fi
done
if [[ "$ALLOWED" -eq 0 ]]; then
  log "SKIP (not in allowlist): $FILE_PATH"
  exit 0
fi

# 4. 目录黑名单（构建产物 / 依赖目录 / 虚拟环境等）
if [[ "$FILE_PATH" =~ $DIRECTORY_BLOCKLIST ]]; then
  log "SKIP (directory blocklist): $FILE_PATH"
  exit 0
fi

# ============================================================================
# 计算输出路径 + 增量检查
# ============================================================================
HTML_PATH="${FILE_PATH%.md}.html"

# 性能：html 已不旧于 md（更新或同时间）→ 跳过
# 用 ! -ot 而不是 -nt：当 mtime 相同时 -nt 会返回 false 导致无意义重生
if [[ -f "$HTML_PATH" && ! "$HTML_PATH" -ot "$FILE_PATH" ]]; then
  exit 0
fi

# ============================================================================
# 依赖检测
# ============================================================================
if ! command -v pandoc >/dev/null 2>&1; then
  log "ERROR: pandoc not found in PATH (install: https://pandoc.org/installing.html)"
  exit 0
fi

if [[ ! -f "$STYLE_FILE" ]]; then
  log "ERROR: style file not found: $STYLE_FILE"
  exit 0
fi

# ============================================================================
# 调用 pandoc 渲染
# ============================================================================
BASE_NAME="$(basename "$FILE_PATH" .md)"

# 把 style.css 包成 <style>...</style> 才能通过 -H 注入到 <head>
TMP_STYLE="$(mktemp -t md2html.XXXXXX.html 2>/dev/null || mktemp)"
trap 'rm -f "$TMP_STYLE"' EXIT
{
  printf '<style>\n'
  cat "$STYLE_FILE"
  printf '\n</style>\n'
  # viewport for mobile
  printf '<meta name="viewport" content="width=device-width, initial-scale=1">\n'
} > "$TMP_STYLE"

# --standalone        生成完整 html
# --embed-resources   把图片 / CSS 内嵌（单文件可分享）
# -H <css>            把 style.css 包到 <head> 里
# --metadata title    设置 <title>
# -f gfm              GitHub Flavored Markdown（支持表格 / 任务列表 / 删除线）
if pandoc \
    --from gfm+yaml_metadata_block \
    --to html5 \
    --standalone \
    --embed-resources \
    --metadata title="$BASE_NAME" \
    -H "$TMP_STYLE" \
    --output "$HTML_PATH" \
    "$FILE_PATH" 2>>"$LOG_FILE"
then
  log "OK: $FILE_PATH -> $HTML_PATH"
else
  log "FAIL: pandoc returned non-zero for $FILE_PATH"
fi

exit 0
