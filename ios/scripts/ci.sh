#!/usr/bin/env bash
#
# iOS 自己的本地/CI 闸门。所有路径都从 ios/ 自身位置定位，不读仓库根或另一端。
#
# 用法（可在任意 cwd 执行）：
#   ios/scripts/ci.sh          三节都跑：lint、judges、ios
#   ios/scripts/ci.sh lint     只跑注释与引用的纪律（快）
#   ios/scripts/ci.sh judges   只跑源码级判据（macOS，不启动 App）
#   ios/scripts/ci.sh ios      只跑行为测试（模拟器 + App 宿主，分钟级）
#
# 环境变量：
#   DSH_SIM_UDID     指定模拟器。不设时：先找已启动的 iPhone，再找第一台可用的。
#   DSH_MIN_LINT     lint 扫描的文件数下限；省略时 246，只可升高。
#   DSH_MIN_IOS      iOS 行为测试条数下限；省略时 562，只可升高。
#   DSH_MIN_JUDGES   源码级判据条数下限；省略时 133，只可升高。
#   CI               由 CI 自己设。设了就不加本机沙箱补丁（见下）。
#   DSH_SUMMARY      把摘要追加到指定文件（本地留档用）。
#   GITHUB_STEP_SUMMARY  CI 自带；本地不设就不写。
#
# 为什么结论要自己解析而不只看退出码：
#   `xcodebuild test` 在本机会「打印完不退出」，而 CI 上它会退出；两处的失败
#   都可能只写在日志里。所以以日志里的条数与失败数为准，退出码只作辅助。

set -uo pipefail

IOS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# 不带前导点：actions/upload-artifact@v4 默认排除隐藏文件。
OUT="$IOS_ROOT/ci-out"
mkdir -p "$OUT"

FAILED=0

# 未设置才取默认；已设置但为空是非法值，不能靠空串/0/低值绕过。
if [[ -z "${DSH_MIN_LINT+x}" ]]; then DSH_MIN_LINT=246; fi
if [[ -z "${DSH_MIN_JUDGES+x}" ]]; then DSH_MIN_JUDGES=133; fi
if [[ -z "${DSH_MIN_IOS+x}" ]]; then DSH_MIN_IOS=562; fi
validate_floor() {
  local name="$1" value="$2" baseline="$3"
  if [[ ! "$value" =~ ^(0|[1-9][0-9]*)$ ]] || (( value < baseline )); then
    printf '❌ %s 必须是 ≥ %s 的十进制整数（当前：%s）\n' "$name" "$baseline" "$value" >&2
    exit 2
  fi
}
validate_floor DSH_MIN_LINT "$DSH_MIN_LINT" 246
validate_floor DSH_MIN_JUDGES "$DSH_MIN_JUDGES" 133
validate_floor DSH_MIN_IOS "$DSH_MIN_IOS" 562

# ── 沙箱内的本机补丁 ────────────────────────────────────────────────────────
# `xcodebuild` 自己会再起几层 `sandbox-exec`（依赖 manifest、构建插件、Run Script、
# 编译器插件）。外层已经是沙箱时，内核拒绝再套第二层（`sandbox_apply: Operation
# not permitted`），于是它连依赖都解析不完。这里把它们关掉。
#
# **这份清单是唯一的一份**：开发文档只指到这里，不抄键名 —— 其中两个是未公开的
# IDE 键，会随 Xcode 版本变，抄一份就是第二份事实。CI 上不需要，所以只在 $CI 未设时展开。
SANDBOX_FLAGS=()
if [[ -z "${CI:-}" ]]; then
  SANDBOX_FLAGS=(
    OTHER_SWIFT_FLAGS='-Xfrontend -disable-sandbox'
    -IDEPackageSupportDisableManifestSandbox=1
    -IDEPackageSupportDisablePluginExecutionSandbox=1
    ENABLE_USER_SCRIPT_SANDBOXING=NO
  )
fi

say() { printf '%s\n' "$*"; }
hr() { printf '%s\n' "────────────────────────────────────────────────────────"; }

SUMMARY="${DSH_SUMMARY:-${GITHUB_STEP_SUMMARY:-}}"
summary() {
  [[ -n "$SUMMARY" ]] || return 0
  printf '%s\n' "$*" >> "$SUMMARY"
}
summary_head() {
  [[ -n "$SUMMARY" ]] || return 0
  grep -q '^| 侧 | 判据 |' "$SUMMARY" 2>/dev/null \
    || printf '| 侧 | 判据 | 失败 | 下限 | 结论 |\n|---|---|---|---|---|\n' >> "$SUMMARY"
}

# ── lint ────────────────────────────────────────────────────────────────────
run_lint() {
  hr; say "lint · swiftlint"; hr
  local log="$OUT/lint.log"

  if ! command -v swiftlint >/dev/null 2>&1; then
    say "❌ lint：没装 swiftlint —— 这一节不能算通过（装法：brew install swiftlint）"
    FAILED=1
    return
  fi

  # 先验规则自己还活着；规则退化时违规数恒为 0，后面的 0 违规就什么都证明不了。
  if ! "$IOS_ROOT/scripts/lint-selftest.sh"; then
    say "❌ lint：规则自测未通过（失配项见上）"
    FAILED=1
    return
  fi

  ( cd "$IOS_ROOT" && swiftlint lint --strict ) >"$log" 2>&1
  local status=$?

  # 尾巴形如 `Found 0 violations, 0 serious in 185 files.`
  local violations files
  violations=$(sed -nE 's/.*Found ([0-9]+) violations?.*/\1/p' "$log" | tail -1)
  files=$(sed -nE 's/.* in ([0-9]+) files\.$/\1/p' "$log" | tail -1)

  if [[ -z "${violations:-}" || -z "${files:-}" ]]; then
    say "❌ lint：没跑出结果（退出码 ${status}，日志尾部见下）"
    tail -20 "$log"
    FAILED=1
    return
  fi

  if [[ "$violations" != "0" ]]; then
    say "❌ lint：${violations} 条违规（退出码 ${status}）"
    grep -E ': (error|warning): ' "$log" | head -20
    FAILED=1
  else
    say "lint：0 条违规，扫描 ${files:-?} 个文件"
  fi
  if [[ "$status" -ne 0 ]]; then
    say "❌ lint：swiftlint 退出码 ${status}（即使违规数与文件数看起来正常）"
    FAILED=1
  fi

  summary_row lint "$files" "$violations" "$DSH_MIN_LINT" "$status"
  check_floor lint "$files" "$DSH_MIN_LINT"
}

# ── 判据 ────────────────────────────────────────────────────────────────────
# 这批判据读 ios/ 里的源码与样本，不碰 App 运行时；所以跑在 macOS 上。
run_judges() {
  hr; say "判据 · xcodebuild test（macOS）"; hr
  local log="$OUT/judges.log"

  xcodebuild test \
    -project "$IOS_ROOT/DshMobile.xcodeproj" \
    -scheme DshMobileJudges \
    -destination 'platform=macOS' \
    ${SANDBOX_FLAGS[@]+"${SANDBOX_FLAGS[@]}"} >"$log" 2>&1
  local status=$?

  if [[ "$status" -ne 0 ]] \
     || ! grep -q '\*\* TEST SUCCEEDED \*\*' "$log" \
     || grep -q '\*\* TEST FAILED \*\*' "$log"; then
    say "❌ 判据：xcodebuild 未成功（退出码 ${status}；需要 TEST SUCCEEDED 且无 TEST FAILED）"
    tail -20 "$log"
    FAILED=1
    return
  fi

  local total fail
  total=$(grep -oE 'Executed [0-9]+ tests?, with [0-9]+ failures?' "$log" \
          | sed -E 's/Executed ([0-9]+) tests?, with ([0-9]+).*/\1/' | sort -n | tail -1)
  fail=$(grep -oE 'Executed [0-9]+ tests?, with [0-9]+ failures?' "$log" \
         | sed -E 's/.*with ([0-9]+).*/\1/' | sort -n | tail -1)

  if [[ -z "$total" ]]; then
    say "❌ 判据：没解析出条数 —— 下限无法校验（日志尾部见下）"
    tail -20 "$log"
    FAILED=1
    return
  fi

  say "判据：${total} 条，失败 ${fail:-?}"
  summary_row 判据 "$total" "${fail:-1}" "$DSH_MIN_JUDGES" "$status"
  if [[ "${fail:-1}" != "0" ]]; then
    say "❌ 判据：有失败"
    grep -E ': error: ' "$log" | head -20
    FAILED=1
  fi
  check_floor 判据 "$total" "$DSH_MIN_JUDGES"
}

# ── 判据条数下限 ────────────────────────────────────────────────────────────
check_floor() {
  local side="$1" total="$2" floor="$3"
  if [[ "$floor" == "0" ]]; then
    say "   （未设条数下限；CI 会设，见 workflow）"
    return
  fi
  if (( total < floor )); then
    say "❌ ${side} 判据条数 ${total} 低于下限 ${floor} —— 扫描面缩水了"
    FAILED=1
  else
    say "   ${side} 条数 ${total} ≥ 下限 ${floor}"
  fi
}

# 摘要里的一行。verdict 与最终退出码同源，不另算一遍。
summary_row() {
  local side="$1" total="$2" fail="$3" floor="$4" status="${5:-0}"
  local verdict="✅"
  if [[ "${status:-1}" != "0" ]] || [[ "${fail:-1}" != "0" ]] || { [[ "$floor" != "0" ]] && (( total < floor )); }; then
    verdict="❌"
  fi
  summary_head
  summary "| ${side} | ${total} | ${fail:-?} | ${floor} | ${verdict} |"
}

# ── 模拟器 ──────────────────────────────────────────────────────────────────
# 选择顺序：显式指定 > 已启动 > 第一台可用。
pick_simulator() {
  if [[ -n "${DSH_SIM_UDID:-}" ]]; then
    printf '%s' "$DSH_SIM_UDID"; return
  fi

  # 先限定在 iOS 节内再找，别的运行时里也有叫 iPhone 的配对设备。
  local udid
  udid=$(xcrun simctl list devices booted 2>/dev/null \
         | awk '/^-- iOS/{f=1; next} /^-- /{f=0} f && /iPhone/{print; exit}' \
         | sed -E 's/.*\(([0-9A-Fa-f-]+)\).*/\1/')
  if [[ -n "$udid" ]]; then printf '%s' "$udid"; return; fi

  udid=$(xcrun simctl list devices available 2>/dev/null \
         | awk '/^-- iOS/{f=1; next} /^-- /{f=0} f && /iPhone/{print; exit}' \
         | sed -E 's/.*\(([0-9A-Fa-f-]+)\).*/\1/')
  printf '%s' "$udid"
}

# ── iOS 行为测试 ────────────────────────────────────────────────────────────
# 两步：build-for-testing 失败 = 代码编不过；test-without-building 失败 = 判据红。
run_ios() {
  hr; say "iOS · xcodebuild"; hr

  local udid
  udid=$(pick_simulator)
  if [[ -z "$udid" ]]; then
    say "❌ 找不到可用的 iPhone 模拟器"
    FAILED=1
    return
  fi
  say "模拟器：${udid}"

  local project="$IOS_ROOT/DshMobile.xcodeproj"
  local dest="id=$udid"
  local build_log="$OUT/ios-build.log"
  local test_log="$OUT/ios-test.log"

  # 设备必须真的 Booted；`bootstatus -b` 等到 ready 再往下。
  xcrun simctl boot "$udid" >/dev/null 2>&1 || true
  xcrun simctl bootstatus "$udid" -b >/dev/null 2>&1 || true

  # macOS 自带 bash 3.2 在 set -u 下对空数组会报 unbound variable；CI 分支里它恰好是空的。
  xcodebuild build-for-testing \
    -project "$project" -scheme DshMobile -destination "$dest" \
    ${SANDBOX_FLAGS[@]+"${SANDBOX_FLAGS[@]}"} >"$build_log" 2>&1
  local build_status=$?

  if [[ $build_status -ne 0 ]]; then
    say "❌ 构建失败（这一步没跑任何判据）："
    grep -E 'error:' "$build_log" | head -20
    FAILED=1
    return
  fi

  xcodebuild test-without-building \
    -project "$project" -scheme DshMobile -destination "$dest" \
    ${SANDBOX_FLAGS[@]+"${SANDBOX_FLAGS[@]}"} >"$test_log" 2>&1
  local test_status=$?

  if [[ "$test_status" -ne 0 ]] \
     || ! grep -q '\*\* TEST EXECUTE SUCCEEDED \*\*' "$test_log" \
     || grep -qE '\*\* TEST( EXECUTE)? FAILED \*\*' "$test_log"; then
    say "❌ iOS：xcodebuild 未成功（退出码 ${test_status}；需要 TEST EXECUTE SUCCEEDED 且无失败结论）"
    tail -20 "$test_log"
    FAILED=1
    return
  fi

  local total fail
  total=$(grep -oE 'Executed [0-9]+ tests?, with [0-9]+ failures?' "$test_log" \
          | sed -E 's/Executed ([0-9]+) tests?, with ([0-9]+).*/\1/' | sort -n | tail -1)
  fail=$(grep -oE 'Executed [0-9]+ tests?, with [0-9]+ failures?' "$test_log" \
         | sed -E 's/.*with ([0-9]+).*/\1/' | sort -n | tail -1)

  if [[ -z "$total" ]]; then
    say "❌ iOS：没跑出结果（日志尾部见下）"
    tail -20 "$test_log"
    FAILED=1
    return
  fi

  say "iOS：${total} 条，失败 ${fail:-?}（退出码 ${test_status}）"
  summary_row iOS "$total" "${fail:-1}" "$DSH_MIN_IOS" "$test_status"
  if [[ "${fail:-1}" != "0" ]]; then
    say "❌ 失败的判据："
    grep -E 'error: -\[' "$test_log" | head -30
    FAILED=1
  fi
  check_floor iOS "$total" "$DSH_MIN_IOS"
}

# ── 入口 ────────────────────────────────────────────────────────────────────
case "${1:-all}" in
  lint)    run_lint ;;
  judges)  run_judges ;;
  ios)     run_ios ;;
  all)     run_lint; run_judges; run_ios ;;
  *) say "用法：$0 [lint|judges|ios|all]"; exit 2 ;;
esac

hr
if [[ $FAILED -ne 0 ]]; then
  say "结论：有失败。完整日志在 ${OUT#"$IOS_ROOT"/}/"
  exit 1
fi
say "结论：全绿。"
