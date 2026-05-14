#!/usr/bin/env bash
# claude-md2html-hook · 安装脚本
#
# 行为：
#   1. 检测依赖（pandoc / jq）
#   2. 把 hooks/ 目录拷贝到 ~/.claude/hooks/md-to-html/
#   3. 把配置示例拷贝到 ~/.config/md2html/md2html.conf（如不存在）
#   4. 用 jq 把 hook 注册片段安全合并进 ~/.claude/settings.json
#      —— 不覆盖现有 hooks，只追加 PostToolUse Edit|Write|MultiEdit 这一条
#
# 安全：会先备份 settings.json 到 settings.json.bak-<timestamp>

set -euo pipefail

# ============================================================================
# 颜色 / 输出
# ============================================================================
if [[ -t 1 ]] && [[ -z "${NO_COLOR:-}" ]]; then
  C_RED=$'\033[31m'; C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'
  C_BLUE=$'\033[34m'; C_DIM=$'\033[2m'; C_RESET=$'\033[0m'
else
  C_RED=''; C_GREEN=''; C_YELLOW=''; C_BLUE=''; C_DIM=''; C_RESET=''
fi

info()  { printf '%s[i]%s %s\n' "$C_BLUE" "$C_RESET" "$*"; }
ok()    { printf '%s[✓]%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
warn()  { printf '%s[!]%s %s\n' "$C_YELLOW" "$C_RESET" "$*"; }
fail()  { printf '%s[✗]%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; exit 1; }

# ============================================================================
# 路径
# ============================================================================
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK_SRC="$SCRIPT_DIR/hooks"
HOOK_DST="$HOME/.claude/hooks/md-to-html"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/md2html"
CONFIG_FILE="$CONFIG_DIR/md2html.conf"
CONFIG_EXAMPLE="$SCRIPT_DIR/config/md2html.conf.example"
SETTINGS_FILE="$HOME/.claude/settings.json"

# ============================================================================
# 1. 依赖检测
# ============================================================================
info "检测依赖..."

MISSING=()
command -v pandoc >/dev/null 2>&1 || MISSING+=(pandoc)
command -v jq     >/dev/null 2>&1 || MISSING+=(jq)

if [[ ${#MISSING[@]} -gt 0 ]]; then
  warn "缺少依赖：${MISSING[*]}"
  echo ""
  echo "macOS 安装："
  echo "  brew install ${MISSING[*]}"
  echo ""
  echo "Linux (Debian/Ubuntu)："
  echo "  sudo apt install ${MISSING[*]}"
  echo ""
  fail "请先安装依赖再运行 install.sh"
fi

ok "pandoc $(pandoc --version | head -1 | awk '{print $2}')"
ok "jq $(jq --version)"

# ============================================================================
# 2. 拷贝 hook 文件
# ============================================================================
info "拷贝 hook 文件到 $HOOK_DST ..."

mkdir -p "$HOOK_DST"
cp "$HOOK_SRC/convert.sh" "$HOOK_DST/convert.sh"
cp "$HOOK_SRC/style.css"  "$HOOK_DST/style.css"
chmod +x "$HOOK_DST/convert.sh"

ok "已拷贝 convert.sh + style.css"

# ============================================================================
# 3. 配置文件
# ============================================================================
mkdir -p "$CONFIG_DIR"
if [[ -f "$CONFIG_FILE" ]]; then
  ok "配置文件已存在，跳过：$CONFIG_FILE"
else
  cp "$CONFIG_EXAMPLE" "$CONFIG_FILE"
  ok "已创建配置文件：$CONFIG_FILE"
fi

# ============================================================================
# 4. 注册到 ~/.claude/settings.json
# ============================================================================
info "更新 Claude Code settings.json ..."

if [[ ! -f "$SETTINGS_FILE" ]]; then
  warn "未找到 $SETTINGS_FILE，创建新文件"
  echo '{}' > "$SETTINGS_FILE"
fi

# 备份
BACKUP="$SETTINGS_FILE.bak-$(date +%Y%m%d-%H%M%S)"
cp "$SETTINGS_FILE" "$BACKUP"
ok "已备份原 settings.json → $BACKUP"

# 构造要注入的 hook 片段
HOOK_ENTRY="$(jq -n --arg cmd "$HOOK_DST/convert.sh" '{
  matcher: "Edit|Write|MultiEdit",
  hooks: [{
    type: "command",
    command: $cmd,
    timeout: 15,
    async: true
  }]
}')"

# 检查是否已注册（同 matcher + 同 command 视为已存在）
ALREADY_REGISTERED=$(jq --arg cmd "$HOOK_DST/convert.sh" '
  (.hooks.PostToolUse // []) as $entries
  | [$entries[]
      | select(.matcher == "Edit|Write|MultiEdit")
      | .hooks[]
      | select(.command == $cmd)
    ]
  | length > 0
' "$SETTINGS_FILE")

if [[ "$ALREADY_REGISTERED" == "true" ]]; then
  ok "hook 已注册，跳过 settings.json 更新"
else
  # 安全合并：
  # - 保留所有现有 hooks（peon-ping、其它 PostToolUse 等都不动）
  # - 只在 PostToolUse 数组里追加我们的条目
  jq --argjson entry "$HOOK_ENTRY" '
    .hooks = (.hooks // {})
    | .hooks.PostToolUse = ((.hooks.PostToolUse // []) + [$entry])
  ' "$SETTINGS_FILE" > "$SETTINGS_FILE.tmp"

  mv "$SETTINGS_FILE.tmp" "$SETTINGS_FILE"
  ok "已注册 hook 到 settings.json"
fi

# ============================================================================
# 完成
# ============================================================================
echo ""
ok "安装完成！"
echo ""
echo "  Hook 脚本    $HOOK_DST/convert.sh"
echo "  样式文件     $HOOK_DST/style.css"
echo "  配置文件     $CONFIG_FILE"
echo "  日志文件     ${XDG_STATE_HOME:-$HOME/.local/state}/md2html/convert.log"
echo ""
echo "${C_DIM}测试：在 ~/Desktop 下创建一个 .md 文件，用 Claude Code 修改它，"
echo "      应该会自动生成同名 .html。${C_RESET}"
echo ""
echo "${C_DIM}卸载：./uninstall.sh${C_RESET}"
