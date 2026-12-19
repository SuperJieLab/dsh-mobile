#!/usr/bin/env bash
#
# 仓库级共享资源一致性：根 canonical 与两端内嵌的测试副本必须逐字节一致。
# 两端测试只读自己的副本（保证各自单独拷走仍可测试），这里负责不让副本漂移。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
failed=0

check() {
  local label="$1" canonical="$2" copy="$3"
  if [[ ! -f "$copy" ]]; then
    echo "❌ ${label} 的副本不存在：${copy#$ROOT/}" >&2
    failed=1
    return
  fi
  if ! cmp -s "$canonical" "$copy"; then
    echo "❌ ${label} 与副本不一致：${canonical#$ROOT/} ≠ ${copy#$ROOT/} —— 改动后请同步两处" >&2
    failed=1
  fi
}

check "terms.txt" "$ROOT/terms.txt" "$ROOT/gateway/terms.txt"
check "mux-frames.json" "$ROOT/contract/mux-frames.json" "$ROOT/gateway/tests/mux-fixtures/mux-frames.json"
check "terms.txt (iOS)" "$ROOT/terms.txt" "$ROOT/ios/terms.txt"
check "mux-frames.json (iOS)" "$ROOT/contract/mux-frames.json" "$ROOT/ios/fixtures/mux-frames.json"

if [[ "$failed" -eq 0 ]]; then
  echo "✅ 共享副本一致（terms.txt、mux-frames.json；gateway + iOS）"
fi
exit "$failed"
