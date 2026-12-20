/**
 * 仓库级 CI 拓扑：按路径触发、入口归属与发布 tag 的静态判据。
 *
 * 路径过滤由 GitHub Actions 读取 YAML，本机不能起远端 runner；这里用最小的
 * YAML 片段读取器把「哪份 workflow 被哪些路径/标签触发」和「它调用哪个入口」
 * 钉住。删掉 paths、把 ios/** 放进网关 workflow、共享 canonical/副本漏触发、
 * 发布 workflow 回头用共用 tag，都会在这里红。
 *
 * Run: node --test scripts/repo-checks/ci-workflows.test.ts
 */
import assert from 'node:assert/strict'
import { existsSync, readFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import test from 'node:test'
import { fileURLToPath } from 'node:url'

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../..')
const DIR = '.github/workflows'

function workflow(name: string): string {
  return readFileSync(join(ROOT, DIR, name), 'utf8')
}

/**
 * 读顶层 `on:` 下某个 event 的某个列表（`paths` / `tags` / `branches`）。
 * 只支持本仓库 workflow 使用的两格缩进块与单行字符串项；读到顶层下一节或对不上
 * 就结束。用行扫描而不是 YAML 库：repo-checks 零依赖，CI 不装包也能跑。
 */
function listUnder(text: string, event: string, key: string): string[] {
  const lines = text.split('\n')
  const on = lines.findIndex((line) => /^on:\s*$/.test(line))
  assert.ok(on >= 0, 'workflow 缺顶层 on:')
  let currentEvent = ''
  let currentKey = ''
  const values: string[] = []
  for (let i = on + 1; i < lines.length; i += 1) {
    const line = lines[i] ?? ''
    if (line === '' || /^\s*#/.test(line)) continue
    if (!/^\s/.test(line)) break
    const eventMatch = line.match(/^  ([a-z_]+):(?:\s*#.*)?$/)
    if (eventMatch) {
      currentEvent = eventMatch[1] ?? ''
      currentKey = ''
      continue
    }
    const keyMatch = line.match(/^    ([a-z_]+):\s*(.*)$/)
    if (keyMatch) {
      currentKey = keyMatch[1] ?? ''
      const inline = (keyMatch[2] ?? '').trim()
      if (currentEvent === event && currentKey === key && inline.startsWith('[') && inline.endsWith(']')) {
        for (const raw of inline.slice(1, -1).split(',')) {
          const value = raw.trim().replace(/^['"]|['"]$/g, '')
          if (value) values.push(value)
        }
      }
      continue
    }
    if (currentEvent !== event || currentKey !== key) continue
    const item = line.match(/^      - (?:'([^']*)'|"([^"]*)"|([^ ]+))$/)
    if (item) values.push(item[1] ?? item[2] ?? item[3] ?? '')
  }
  return values
}

/** 只覆盖本仓库用到的 GitHub path filter 形状：精确、`*` 单段、末尾 `/**`。 */
function matches(pattern: string, path: string): boolean {
  if (pattern.endsWith('/**')) {
    const base = pattern.slice(0, -3)
    return path === base || path.startsWith(`${base}/`)
  }
  if (!pattern.includes('*')) return pattern === path
  const escaped = pattern.replace(/[.+?^${}()|[\]\\]/g, '\\$&').replace(/\*/g, '[^/]*')
  return new RegExp(`^${escaped}$`).test(path)
}

const ciGateway = workflow('ci-gateway.yml')
const ciIos = workflow('ci-ios.yml')
const ciRepo = workflow('ci-repo.yml')
const releaseGateway = workflow('release-gateway.yml')
const releaseIos = workflow('release-ios.yml')

const GATEWAY_PATHS = ['gateway/**', '.github/workflows/ci-gateway.yml']
const IOS_PATHS = ['ios/**', '.github/workflows/ci-ios.yml']
const REPO_PATHS = [
  'gateway/**',
  'ios/**',
  'contract/**',
  'terms.txt',
  'scripts/**',
  '.github/workflows/*.yml',
]

test('CI 只按本端路径触发：网关 workflow 不含 iOS 的 paths，反之亦然', () => {
  for (const event of ['push', 'pull_request']) {
    assert.deepEqual(listUnder(ciGateway, event, 'paths'), GATEWAY_PATHS)
    assert.deepEqual(listUnder(ciIos, event, 'paths'), IOS_PATHS)
    assert.deepEqual(listUnder(ciRepo, event, 'paths'), REPO_PATHS)
    assert.deepEqual(listUnder(ciGateway, event, 'branches'), event === 'push' ? ['main'] : [])
    assert.deepEqual(listUnder(ciIos, event, 'branches'), event === 'push' ? ['main'] : [])
    assert.deepEqual(listUnder(ciRepo, event, 'branches'), event === 'push' ? ['main'] : [])
  }

  for (const path of ['ios/Sources/App.swift', 'ios/terms.txt', 'ios/fixtures/mux-frames.json', '.github/workflows/ci-ios.yml']) {
    assert.equal(GATEWAY_PATHS.filter((pattern) => matches(pattern, path)).length, 0, `gateway workflow 不应匹配 ${path}`)
  }
  for (const path of ['gateway/src/index.ts', 'gateway/terms.txt', 'gateway/tests/mux-fixtures/mux-frames.json', '.github/workflows/ci-gateway.yml']) {
    assert.equal(IOS_PATHS.filter((pattern) => matches(pattern, path)).length, 0, `ios workflow 不应匹配 ${path}`)
  }

  for (const text of [ciGateway, ciIos, ciRepo]) {
    assert.match(text, /^  workflow_dispatch:\s*$/m, '三份 CI 都应保留手动重跑入口')
  }
})

test('共享 canonical 与任一副本都命中仓库级一致性 workflow', () => {
  const required = [
    'contract/mux-frames.json',
    'terms.txt',
    'gateway/terms.txt',
    'gateway/tests/mux-fixtures/mux-frames.json',
    'ios/terms.txt',
    'ios/fixtures/mux-frames.json',
    'gateway/src/index.ts',
    'ios/Sources/App.swift',
    'scripts/check-shared-copies.sh',
    'scripts/repo-checks/client-write-endpoint-coverage.test.ts',
    '.github/workflows/ci-gateway.yml',
    '.github/workflows/release-gateway.yml',
  ]
  for (const path of required) {
    assert.ok(
      REPO_PATHS.some((pattern) => matches(pattern, path)),
      `${path} 变化不会触发仓库级一致性检查`,
    )
  }
  for (const path of ['ios/terms.txt', 'contract/mux-frames.json', 'terms.txt', 'gateway/terms.txt', 'gateway/tests/mux-fixtures/mux-frames.json', 'ios/fixtures/mux-frames.json']) {
    assert.ok(REPO_PATHS.some((pattern) => matches(pattern, path)), `共享输入 ${path} 必须触发 ci-repo`)
  }
})

test('各 workflow 只调用自己的入口；旧完整 CI 入口已不存在', () => {
  assert.match(ciGateway, /^\s*run: \.\/gateway\/scripts\/ci\.sh$/m)
  assert.match(ciGateway, /DSH_MIN_GATEWAY:/)
  assert.doesNotMatch(ciGateway, /ios\/scripts\/ci\.sh|\.\/scripts\/ci\.sh|ios\/ci-out/)

  assert.match(ciIos, /^\s*run: \.\/ios\/scripts\/ci\.sh lint$/m)
  assert.match(ciIos, /^\s*run: \.\/ios\/scripts\/ci\.sh judges$/m)
  assert.match(ciIos, /^\s*run: \.\/ios\/scripts\/ci\.sh ios$/m)
  assert.match(ciIos, /DSH_MIN_LINT:/)
  assert.match(ciIos, /DSH_MIN_JUDGES:/)
  assert.match(ciIos, /DSH_MIN_IOS:/)
  assert.doesNotMatch(ciIos, /gateway\/scripts\/ci\.sh|\.\/scripts\/ci\.sh|gateway\/ci-out/)

  assert.match(ciRepo, /^\s*run: \.\/scripts\/check-repo\.sh$/m)
  assert.doesNotMatch(ciRepo, /gateway\/scripts\/ci\.sh|ios\/scripts\/ci\.sh|\.\/scripts\/ci\.sh|xcodebuild|npm test/)

  assert.equal(existsSync(join(ROOT, '.github/workflows/ci.yml')), false, '旧的整仓 ci.yml 应已删除')
  assert.equal(existsSync(join(ROOT, 'gateway/scripts/ci.sh')), true)
  assert.equal(existsSync(join(ROOT, 'ios/scripts/ci.sh')), true)
  assert.equal(existsSync(join(ROOT, 'scripts/check-repo.sh')), true)
})

test('发布 workflow 各自由自己 tag 触发，iOS 只验证不签名归档', () => {
  assert.deepEqual(listUnder(releaseGateway, 'push', 'tags'), ['gateway-v*'])
  assert.deepEqual(listUnder(releaseGateway, 'push', 'paths'), [])
  assert.deepEqual(listUnder(releaseGateway, 'push', 'branches'), [])
  assert.deepEqual(listUnder(releaseIos, 'push', 'tags'), ['ios-v*'])
  assert.deepEqual(listUnder(releaseIos, 'push', 'paths'), [])
  assert.deepEqual(listUnder(releaseIos, 'push', 'branches'), [])
  const iosReleaseBody = releaseIos
    .split('\n')
    .filter((line) => !/^\s*#/.test(line))
    .join('\n')
  assert.doesNotMatch(iosReleaseBody, /npm publish|--ipa|xcodebuild archive|release\.sh|gateway-v/)
  assert.match(releaseIos, /^\s*run: \.\/ios\/scripts\/ci\.sh$/m)
  assert.match(releaseIos, /DSH_MIN_LINT:/)
  assert.match(releaseIos, /DSH_MIN_JUDGES:/)
  assert.match(releaseIos, /DSH_MIN_IOS:/)
})
