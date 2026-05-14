#!/usr/bin/env bash
# claude-md2html-hook · smoke test
#
# 测试场景：
#   1. happy path：在白名单目录下的普通 .md → 应该生成 .html
#   2. filename blocklist：CLAUDE.md → 应该被跳过
#   3. directory blocklist：node_modules/foo.md → 应该被跳过
#   4. not in allowlist：/tmp/foo.md → 应该被跳过
#   5. 增量：第二次触发但 md 未改动 → html 不应被重新生成
#
# 用法：./tests/smoke-test.sh

set -euo pipefail

# ============================================================================
# 颜色 / 输出
# ============================================================================
if [[ -t 1 ]] && [[ -z "${NO_COLOR:-}" ]]; then
  C_RED=$'\033[31m'; C_GREEN=$'\033[32m'; C_RESET=$'\033[0m'
else
  C_RED=''; C_GREEN=''; C_RESET=''
fi

PASS=0
FAIL=0

pass() { printf '%s✓%s %s\n' "$C_GREEN" "$C_RESET" "$*"; PASS=$((PASS+1)); }
fail() { printf '%s✗%s %s\n' "$C_RED"   "$C_RESET" "$*"; FAIL=$((FAIL+1)); }

# ============================================================================
# 准备
# ============================================================================
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK_SCRIPT="$SCRIPT_DIR/../hooks/convert.sh"

if [[ ! -x "$HOOK_SCRIPT" ]]; then
  chmod +x "$HOOK_SCRIPT"
fi

# 用临时目录当沙箱
SANDBOX="$(mktemp -d -t md2html-test.XXXXXX)"
trap 'rm -rf "$SANDBOX"' EXIT

# 写一份测试用配置：让 hook 读 $SANDBOX/config/md2html/md2html.conf
TEST_XDG_CONFIG="$SANDBOX/config"
mkdir -p "$TEST_XDG_CONFIG/md2html"
cat > "$TEST_XDG_CONFIG/md2html/md2html.conf" <<EOF
ALLOWLIST_PATHS="$SANDBOX"
FILENAME_BLOCKLIST="CLAUDE.md|claude.md|AGENTS.md|WORK_LOG.md"
DIRECTORY_BLOCKLIST='/(node_modules|\.git|dist|build)/'
EOF

# 触发 hook 的辅助函数（模拟 Claude Code stdin JSON）
# 通过 env 显式注入 XDG_CONFIG_HOME，避免 export 在子 shell 间的可见性问题
trigger_hook() {
  local file_path="$1"
  printf '{"tool_input":{"file_path":"%s"}}' "$file_path" \
    | XDG_CONFIG_HOME="$TEST_XDG_CONFIG" bash "$HOOK_SCRIPT"
}

# ============================================================================
# Test 1: happy path
# ============================================================================
MD1="$SANDBOX/hello.md"
HTML1="$SANDBOX/hello.html"
echo "# Hello World" > "$MD1"
trigger_hook "$MD1"

if [[ -f "$HTML1" ]] && grep -q "Hello World" "$HTML1"; then
  pass "happy path: 普通 .md 生成了 .html"
else
  fail "happy path: 应该生成 $HTML1 但没有"
fi

# ============================================================================
# Test 2: filename blocklist
# ============================================================================
MD2="$SANDBOX/CLAUDE.md"
HTML2="$SANDBOX/CLAUDE.html"
echo "# Should be skipped" > "$MD2"
trigger_hook "$MD2"

if [[ ! -f "$HTML2" ]]; then
  pass "filename blocklist: CLAUDE.md 被正确跳过"
else
  fail "filename blocklist: CLAUDE.md 不应生成 html"
fi

# ============================================================================
# Test 3: directory blocklist
# ============================================================================
mkdir -p "$SANDBOX/node_modules/pkg"
MD3="$SANDBOX/node_modules/pkg/README.md"
HTML3="$SANDBOX/node_modules/pkg/README.html"
echo "# In node_modules" > "$MD3"
trigger_hook "$MD3"

if [[ ! -f "$HTML3" ]]; then
  pass "directory blocklist: node_modules/ 下的 .md 被正确跳过"
else
  fail "directory blocklist: node_modules/ 下不应生成 html"
fi

# ============================================================================
# Test 4: not in allowlist
# ============================================================================
OUTSIDE_DIR="$(mktemp -d -t md2html-outside.XXXXXX)"
MD4="$OUTSIDE_DIR/outside.md"
HTML4="$OUTSIDE_DIR/outside.html"
echo "# Outside allowlist" > "$MD4"
trigger_hook "$MD4"

if [[ ! -f "$HTML4" ]]; then
  pass "allowlist: 白名单外的 .md 被正确跳过"
else
  fail "allowlist: 白名单外不应生成 html"
fi
rm -rf "$OUTSIDE_DIR"

# ============================================================================
# Test 5: 增量
# ============================================================================
# 复用 Test 1 的产物：HTML1 已经比 MD1 新，再触发一次不应该重新生成
HTML1_MTIME_BEFORE=$(stat -f %m "$HTML1" 2>/dev/null || stat -c %Y "$HTML1" 2>/dev/null)
sleep 1  # 保证 mtime 分辨率足够
trigger_hook "$MD1"
HTML1_MTIME_AFTER=$(stat -f %m "$HTML1" 2>/dev/null || stat -c %Y "$HTML1" 2>/dev/null)

if [[ "$HTML1_MTIME_BEFORE" == "$HTML1_MTIME_AFTER" ]]; then
  pass "增量：md 未改动时 html 不被重新生成"
else
  fail "增量：md 未改动时不应重新生成 html"
fi

# ============================================================================
# 总结
# ============================================================================
echo ""
echo "测试结果：$PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]] || exit 1
