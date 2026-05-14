#!/usr/bin/env bash
# claude-md2html-hook · 卸载脚本
#
# 行为：
#   1. 从 ~/.claude/settings.json 移除 hook 注册（用 jq 精准移除）
#   2. 删除 ~/.claude/hooks/md-to-html/ 目录
#   3. 保留配置文件 ~/.config/md2html/（用户数据，不主动删）
#   4. 保留日志文件（同上）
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
HOOK_DST="$HOME/.claude/hooks/md-to-html"
SETTINGS_FILE="$HOME/.claude/settings.json"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/md2html"
LOG_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/md2html"

# ============================================================================
# 从 settings.json 移除 hook 注册
# ============================================================================
if [[ -f "$SETTINGS_FILE" ]]; then
  if command -v jq >/dev/null 2>&1; then
    BACKUP="$SETTINGS_FILE.bak-$(date +%Y%m%d-%H%M%S)"
    cp "$SETTINGS_FILE" "$BACKUP"
    ok "已备份 settings.json → $BACKUP"

    # 过滤掉所有 command 指向我们 hook 的条目；如果某个 matcher 下 hooks 数组
    # 变空了，则把整个 matcher 条目移除
    jq --arg target "$HOOK_DST/convert.sh" '
      .hooks.PostToolUse = (
        (.hooks.PostToolUse // [])
        | map(
            .hooks = (.hooks | map(select(.command != $target)))
            | select(.hooks | length > 0)
          )
      )
      | if (.hooks.PostToolUse | length) == 0 then del(.hooks.PostToolUse) else . end
    ' "$SETTINGS_FILE" > "$SETTINGS_FILE.tmp"
    mv "$SETTINGS_FILE.tmp" "$SETTINGS_FILE"
    ok "已从 settings.json 移除 hook 注册"
  else
    warn "未找到 jq，跳过 settings.json 修改（请手动删除 PostToolUse 中指向 $HOOK_DST/convert.sh 的条目）"
  fi
else
  info "未找到 settings.json，跳过"
fi

# ============================================================================
# 删除 hook 目录
# ============================================================================
if [[ -d "$HOOK_DST" ]]; then
  rm -rf "$HOOK_DST"
  ok "已删除 $HOOK_DST"
else
  info "hook 目录不存在，跳过"
fi

# ============================================================================
# 保留用户数据
# ============================================================================
echo ""
info "以下用户数据被保留（如需彻底清理请手动删除）："
[[ -d "$CONFIG_DIR" ]] && echo "  配置：$CONFIG_DIR"
[[ -d "$LOG_DIR"    ]] && echo "  日志：$LOG_DIR"

echo ""
ok "卸载完成"
