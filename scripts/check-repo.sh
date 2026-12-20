#!/usr/bin/env bash
#
# 仓库级一致性检查：共享副本逐字节一致 + scripts/repo-checks 的 Node 判据。
# 这里不属于任何一端的构建；CI 由 ci-repo.yml 在所有相关输入变化时调用。
#
# 用法（可在任意 cwd 执行）：
#   ./scripts/check-repo.sh

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
failed=0

# 两件独立检查都跑完再汇总退出码：前置失败不应遮住后面的判据结果。
bash "$ROOT/scripts/check-shared-copies.sh" || failed=1

( cd "$ROOT" && node --test --test-timeout=30000 scripts/repo-checks/*.test.ts ) || failed=1

exit "$failed"
