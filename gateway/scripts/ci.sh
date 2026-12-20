#!/usr/bin/env bash
#
# 网关自己的本地/CI 闸门入口。`npm test` 是包的标准入口；这里只补 CI 需要的日志、
# 条数下限和摘要，不改变测试命令本身，也不启动仓库级检查。
#
# 用法（可在任意 cwd 执行）：
#   gateway/scripts/ci.sh
#
# 环境变量：
#   DSH_MIN_GATEWAY  网关判据条数下限。低于它视为扫描面缩水，红。
#   DSH_SUMMARY     把摘要追加到指定文件（本地留档用）。
#   GITHUB_STEP_SUMMARY  CI 自带；本地不设就不写。
#
# 只读写本目录；把 gateway/ 单独拷走后仍可使用。

set -uo pipefail

PACKAGE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$PACKAGE_ROOT/ci-out"
mkdir -p "$OUT"

FAILED=0
SUMMARY="${DSH_SUMMARY:-${GITHUB_STEP_SUMMARY:-}}"
log="$OUT/gateway.log"

say() { printf '%s\n' "$*"; }
hr() { printf '%s\n' "────────────────────────────────────────────────────────"; }

summary() {
  [[ -n "$SUMMARY" ]] || return 0
  printf '%s\n' "$*" >> "$SUMMARY"
}

summary_head() {
  [[ -n "$SUMMARY" ]] || return 0
  grep -q '^| 侧 | 判据 |' "$SUMMARY" 2>/dev/null \
    || printf '| 侧 | 判据 | 失败 | 下限 | 结论 |\n|---|---|---|---|---|\n' >> "$SUMMARY"
}

summary_row() {
  local total="$1" fail="$2" floor="$3"
  local verdict="✅"
  if [[ "${fail:-1}" != "0" ]] || { [[ "$floor" != "0" ]] && (( total < floor )); }; then
    verdict="❌"
  fi
  summary_head
  summary "| 网关 | ${total} | ${fail:-?} | ${floor} | ${verdict} |"
}

check_floor() {
  local total="$1" floor="$2"
  if [[ "$floor" == "0" ]]; then
    say "   （未设条数下限；CI 会设）"
    return
  fi
  if (( total < floor )); then
    say "❌ 网关判据条数 ${total} 低于下限 ${floor} —— 扫描面缩水了"
    FAILED=1
  else
    say "   网关条数 ${total} ≥ 下限 ${floor}"
  fi
}

hr
say "网关 · npm test"
hr

# `npm test` 自己跑 typecheck → lint → build → node:test；这里只捕获结果和日志。
( cd "$PACKAGE_ROOT" && npm test ) >"$log" 2>&1
status=$?

# node:test 的尾巴有两种 reporter：重定向到文件时是 `ℹ tests N`，TAP 时是 `# tests N`。
# 用 `[0-9][0-9]*` 而不是 `[0-9]\+`：BSD 与 toybox 的 sed 都不认 GNU 的 `\+`。
total=$(sed -n -e 's/^# tests \([0-9][0-9]*\)$/\1/p' -e 's/^ℹ tests \([0-9][0-9]*\)$/\1/p' "$log" | tail -1)
fail=$(sed -n -e 's/^# fail \([0-9][0-9]*\)$/\1/p' -e 's/^ℹ fail \([0-9][0-9]*\)$/\1/p' "$log" | tail -1)

if [[ -z "$total" ]]; then
  if grep -qE 'Found [1-9][0-9]* warnings? and [0-9]+ errors?|Found [0-9]+ warnings? and [1-9][0-9]* errors?' "$log"; then
    say "❌ 网关：lint 没过 —— 红的是闸门，不是判据"
    grep -E '^ *[x!] |Found [0-9]+' "$log" | head -20
    FAILED=1
    exit 1
  fi
  if grep -qE 'error TS[0-9]+' "$log"; then
    say "❌ 网关：类型检查没过 —— 红的是闸门，不是判据"
    grep -E 'error TS[0-9]+' "$log" | head -10
    FAILED=1
    exit 1
  fi
  say "❌ 网关：没跑出结果（日志尾部见下）"
  tail -20 "$log"
  FAILED=1
  exit 1
fi

say "网关：${total} 条，失败 ${fail:-?}（退出码 ${status}）"
summary_row "$total" "${fail:-1}" "${DSH_MIN_GATEWAY:-0}"
check_floor "$total" "${DSH_MIN_GATEWAY:-0}"
if [[ "${fail:-1}" != "0" ]]; then
  say "❌ 失败的判据："
  grep -E '^not ok ' "$log" | head -30
  FAILED=1
fi

hr
if [[ "$FAILED" -ne 0 ]]; then
  say "结论：有失败。完整日志：${log}"
  exit 1
fi
say "结论：全绿。"
