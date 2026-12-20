#!/usr/bin/env bash
#
# 规则自测：证明 `ios/.swiftlint.yml` 里那套正则还认得正例、也没误伤反例。
#
# 规则在 `ios/.swiftlint.yml`，样本在 `ios/scripts/lint-selftest/samples.txt`。
# 由 `ios/scripts/ci.sh` 的 lint 节调用 —— 不进闸门的判据等于没有。
# 退出码：0 = 全部命中符合预期；非 0 = 有规则退化了，或规则与样本对不上。
#
# 为什么要验：零命中型的检查最危险的失效方式是正则被改坏、从此刻起永远不命中 ——
# 那时全仓变绿，而没人事先知道。样本就是这条检查的现场。

set -uo pipefail

IOS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# 本机的 Bash 在沙箱里，Swift 的宏插件会被嵌套沙箱拦；CI 的 runner 没有那层，
# 加上只会得到一条查不出原因的警告。与 `ios/scripts/ci.sh` 同一口径。
extra=()
if [[ -z "${CI:-}" ]]; then
  extra=(-Xfrontend -disable-sandbox)
fi

cd "$IOS_ROOT" || exit 2
# `"${extra[@]+...}"` 而不是 `"${extra[@]}"`：macOS 自带 bash 3.2 在 `set -u` 下把空数组
# 当成「未定义」而报 unbound variable —— 那正是「本机绿、CI 红」的形状（本机 CI 未设，数组非空）。
exec xcrun swift ${extra[@]+"${extra[@]}"} "$IOS_ROOT/scripts/lint-selftest/main.swift"
