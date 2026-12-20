/**
 * 两端闸门脚本的失败判定：退出码、成功标记、条数与下限必须同时成立才绿。
 *
 * 用临时目录里的同名命令桩经 PATH 驱动真实脚本；不跑真正的 npm/Xcode/模拟器，
 * 脚本副本、日志与摘要也都留在临时目录，不写仓库的 ci-out。
 *
 * Run: node --test scripts/repo-checks/ci-gates.test.ts
 */
import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import { chmodSync, copyFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { dirname, join, resolve } from 'node:path'
import test from 'node:test'
import { fileURLToPath } from 'node:url'

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../..')

type RunInput = { rc?: number; out?: string; env?: Record<string, string>; args?: string[] }
type RunResult = { status: number | null; output: string; summary: string; called: string }

function cleanEnv(extra: Record<string, string>): NodeJS.ProcessEnv {
  const env: NodeJS.ProcessEnv = { ...process.env }
  for (const key of ['GITHUB_STEP_SUMMARY', 'DSH_SUMMARY', 'DSH_MIN_GATEWAY', 'DSH_MIN_LINT', 'DSH_MIN_JUDGES', 'DSH_MIN_IOS', 'DSH_SIM_UDID']) delete env[key]
  return { ...env, ...extra }
}

function executable(path: string, lines: string[]): void {
  writeFileSync(path, ['#!/usr/bin/env bash', ...lines].join('\n') + '\n')
  chmodSync(path, 0o755)
}

function gatewayFixture() {
  const dir = mkdtempSync(join(tmpdir(), 'f9-gateway-gate-'))
  mkdirSync(join(dir, 'scripts'))
  mkdirSync(join(dir, 'bin'))
  const script = join(dir, 'scripts', 'ci.sh')
  const bin = join(dir, 'bin')
  const log = join(dir, 'input.log')
  const called = join(dir, 'called.log')
  const summary = join(dir, 'summary.md')
  copyFileSync(join(ROOT, 'gateway/scripts/ci.sh'), script)
  executable(join(bin, 'npm'), ['printf "%s\\n" "$*" >> "$STUB_CALL_LOG"', 'cat "$STUB_LOG"', 'exit "${STUB_RC:-0}"'])
  return {
    dir,
    run(input: RunInput = {}): RunResult {
      writeFileSync(log, input.out ?? '')
      rmSync(called, { force: true })
      rmSync(summary, { force: true })
      const result = spawnSync('bash', [script, ...(input.args ?? [])], {
        cwd: dir,
        env: cleanEnv({
          PATH: `${bin}:${process.env.PATH ?? ''}`,
          STUB_LOG: log,
          STUB_RC: String(input.rc ?? 0),
          STUB_CALL_LOG: called,
          DSH_SUMMARY: summary,
          ...input.env,
        }),
        encoding: 'utf8',
      })
      return {
        status: result.status,
        output: `${result.stdout ?? ''}${result.stderr ?? ''}`,
        summary: existsSync(summary) ? readFileSync(summary, 'utf8') : '',
        called: existsSync(called) ? readFileSync(called, 'utf8') : '',
      }
    },
  }
}

const GATEWAY_OK = 'ℹ tests 529\nℹ pass 529\nℹ fail 0\n'

test('gateway 正常桩：529/0、退出 0 → 通过并写 ✅ 摘要', (t) => {
  const fx = gatewayFixture()
  t.after(() => rmSync(fx.dir, { recursive: true, force: true }))
  const run = fx.run({ out: GATEWAY_OK })
  assert.equal(run.status, 0, run.output)
  assert.match(run.summary, /\| 网关 \| 529 \| 0 \| 529 \| ✅ \|/)
  assert.match(run.called, /test/)
})

test('gateway：日志 529/0 但 npm 退出 7 → 失败，摘要不是 ✅', (t) => {
  const fx = gatewayFixture()
  t.after(() => rmSync(fx.dir, { recursive: true, force: true }))
  const run = fx.run({ rc: 7, out: GATEWAY_OK })
  assert.notEqual(run.status, 0)
  assert.doesNotMatch(run.summary, /✅/)
  assert.match(run.summary, /\| 网关 \| 529 \| 0 \| 529 \| ❌ \|/)
})

test('gateway：低于默认下限（528/0）→ 失败', (t) => {
  const fx = gatewayFixture()
  t.after(() => rmSync(fx.dir, { recursive: true, force: true }))
  const run = fx.run({ out: 'ℹ tests 528\nℹ fail 0\n' })
  assert.notEqual(run.status, 0)
  assert.doesNotMatch(run.summary, /✅/)
})

test('gateway：合法升高 env 到 530、实际 529 → 失败；默认不设时按 529 过', (t) => {
  const fx = gatewayFixture()
  t.after(() => rmSync(fx.dir, { recursive: true, force: true }))
  const high = fx.run({ out: GATEWAY_OK, env: { DSH_MIN_GATEWAY: '530' } })
  assert.notEqual(high.status, 0)
  assert.doesNotMatch(high.summary, /✅/)
  assert.equal(fx.run({ out: GATEWAY_OK }).status, 0)
  assert.equal(fx.run({ out: GATEWAY_OK, env: { DSH_MIN_GATEWAY: '529' } }).status, 0)
})

test('gateway：空串/负数/0/低值/非数字 env 在启动 npm 前失败', (t) => {
  const fx = gatewayFixture()
  t.after(() => rmSync(fx.dir, { recursive: true, force: true }))
  for (const value of ['', '-1', '0', '528', 'abc']) {
    const run = fx.run({ out: GATEWAY_OK, env: { DSH_MIN_GATEWAY: value } })
    assert.equal(run.status, 2, `env=${JSON.stringify(value)}: ${run.output}`)
    assert.equal(run.called, '', `env=${JSON.stringify(value)} 不应启动 npm`)
  }
})

type IosRun = {
  args?: string[]
  selftestRc?: number
  lint?: { rc: number; out: string }
  judges?: { rc: number; out: string }
  build?: { rc: number; out: string }
  behavior?: { rc: number; out: string }
  env?: Record<string, string>
}

function iosFixture() {
  const dir = mkdtempSync(join(tmpdir(), 'f9-ios-gate-'))
  mkdirSync(join(dir, 'scripts'))
  mkdirSync(join(dir, 'bin'))
  const script = join(dir, 'scripts', 'ci.sh')
  const bin = join(dir, 'bin')
  const called = join(dir, 'called.log')
  const summary = join(dir, 'summary.md')
  const inputs = {
    lint: join(dir, 'lint.out'),
    judges: join(dir, 'judges.out'),
    build: join(dir, 'build.out'),
    behavior: join(dir, 'behavior.out'),
  }
  copyFileSync(join(ROOT, 'ios/scripts/ci.sh'), script)
  executable(join(dir, 'scripts', 'lint-selftest.sh'), [
    'printf "selftest\\n" >> "$STUB_CALL_LOG"',
    'exit "${STUB_SELFTEST_RC:-0}"',
  ])
  executable(join(bin, 'swiftlint'), [
    'printf "swiftlint\\n" >> "$STUB_CALL_LOG"',
    'cat "$STUB_LINT_IN"',
    'exit "${STUB_LINT_RC:-0}"',
  ])
  executable(join(bin, 'xcrun'), ['printf "xcrun\\n" >> "$STUB_CALL_LOG"', 'exit 0'])
  executable(join(bin, 'xcodebuild'), [
    'printf "xcodebuild %s\\n" "$1" >> "$STUB_CALL_LOG"',
    'case "$1" in',
    '  test) cat "$STUB_JUDGES_IN"; exit "${STUB_JUDGES_RC:-0}" ;;',
    '  build-for-testing) cat "$STUB_BUILD_IN"; exit "${STUB_BUILD_RC:-0}" ;;',
    '  test-without-building) cat "$STUB_BEHAVIOR_IN"; exit "${STUB_BEHAVIOR_RC:-0}" ;;',
    '  *) exit 64 ;;',
    'esac',
  ])
  return {
    dir,
    run(input: IosRun = {}): RunResult {
      writeFileSync(inputs.lint, input.lint?.out ?? '')
      writeFileSync(inputs.judges, input.judges?.out ?? '')
      writeFileSync(inputs.build, input.build?.out ?? '')
      writeFileSync(inputs.behavior, input.behavior?.out ?? '')
      rmSync(called, { force: true })
      rmSync(summary, { force: true })
      const result = spawnSync('bash', [script, ...(input.args ?? [])], {
        cwd: dir,
        env: cleanEnv({
          PATH: `${bin}:${process.env.PATH ?? ''}`,
          DSH_SIM_UDID: '00000000-0000-0000-0000-000000000000',
          DSH_SUMMARY: summary,
          STUB_CALL_LOG: called,
          STUB_LINT_IN: inputs.lint,
          STUB_JUDGES_IN: inputs.judges,
          STUB_BUILD_IN: inputs.build,
          STUB_BEHAVIOR_IN: inputs.behavior,
          STUB_SELFTEST_RC: String(input.selftestRc ?? 0),
          STUB_LINT_RC: String(input.lint?.rc ?? 0),
          STUB_JUDGES_RC: String(input.judges?.rc ?? 0),
          STUB_BUILD_RC: String(input.build?.rc ?? 0),
          STUB_BEHAVIOR_RC: String(input.behavior?.rc ?? 0),
          ...input.env,
        }),
        encoding: 'utf8',
      })
      return {
        status: result.status,
        output: `${result.stdout ?? ''}${result.stderr ?? ''}`,
        summary: existsSync(summary) ? readFileSync(summary, 'utf8') : '',
        called: existsSync(called) ? readFileSync(called, 'utf8') : '',
      }
    },
  }
}

const LINT_OK = 'Found 0 violations, 0 serious in 246 files.'
const JUDGES_OK = '** TEST SUCCEEDED **\nExecuted 133 tests, with 0 failures (0 unexpected) in 1.0 seconds'
const IOS_OK = '** TEST EXECUTE SUCCEEDED **\nExecuted 562 tests, with 0 failures (0 unexpected) in 2.0 seconds'

function okInputs(args: string[]): IosRun {
  return {
    args,
    lint: { rc: 0, out: LINT_OK },
    judges: { rc: 0, out: JUDGES_OK },
    build: { rc: 0, out: '** TEST BUILD SUCCEEDED **' },
    behavior: { rc: 0, out: IOS_OK },
  }
}

test('iOS 正常桩：lint / judges / 行为测试各自通过并写 ✅ 摘要', (t) => {
  const fx = iosFixture()
  t.after(() => rmSync(fx.dir, { recursive: true, force: true }))
  const lint = fx.run(okInputs(['lint']))
  assert.equal(lint.status, 0, lint.output)
  assert.match(lint.summary, /\| lint \| 246 \| 0 \| 246 \| ✅ \|/)
  assert.match(lint.called, /selftest/)
  assert.match(lint.called, /swiftlint/)

  const judges = fx.run(okInputs(['judges']))
  assert.equal(judges.status, 0, judges.output)
  assert.match(judges.summary, /\| 判据 \| 133 \| 0 \| 133 \| ✅ \|/)

  const behavior = fx.run(okInputs(['ios']))
  assert.equal(behavior.status, 0, behavior.output)
  assert.match(behavior.summary, /\| iOS \| 562 \| 0 \| 562 \| ✅ \|/)
})

test('iOS lint：swiftlint 退出 1 但日志 246/0 → 失败，摘要不是 ✅', (t) => {
  const fx = iosFixture()
  t.after(() => rmSync(fx.dir, { recursive: true, force: true }))
  const run = fx.run({ ...okInputs(['lint']), lint: { rc: 1, out: LINT_OK } })
  assert.notEqual(run.status, 0)
  assert.doesNotMatch(run.summary, /✅/)
  assert.match(run.summary, /\| lint \| 246 \| 0 \| 246 \| ❌ \|/)
})

test('iOS lint：规则自测退出 1 → 失败且不跑 swiftlint', (t) => {
  const fx = iosFixture()
  t.after(() => rmSync(fx.dir, { recursive: true, force: true }))
  const run = fx.run({ ...okInputs(['lint']), selftestRc: 1 })
  assert.notEqual(run.status, 0)
  assert.match(run.called, /selftest/)
  assert.doesNotMatch(run.called, /swiftlint/)
  assert.doesNotMatch(run.summary, /✅/)
})

test('iOS judges：退出 1 + 成功样式日志 → 失败；成功标记缺失或冲突也失败', (t) => {
  const fx = iosFixture()
  t.after(() => rmSync(fx.dir, { recursive: true, force: true }))
  const rc = fx.run({ ...okInputs(['judges']), judges: { rc: 1, out: JUDGES_OK } })
  assert.notEqual(rc.status, 0)
  assert.doesNotMatch(rc.summary, /✅/)

  const failed = fx.run({ ...okInputs(['judges']), judges: { rc: 0, out: '** TEST FAILED **\nExecuted 133 tests, with 3 failures' } })
  assert.notEqual(failed.status, 0)

  const noMarker = fx.run({ ...okInputs(['judges']), judges: { rc: 0, out: 'Executed 133 tests, with 0 failures' } })
  assert.notEqual(noMarker.status, 0)

  const both = fx.run({ ...okInputs(['judges']), judges: { rc: 0, out: `${JUDGES_OK}\n** TEST FAILED **` } })
  assert.notEqual(both.status, 0)
})

test('iOS 行为测试：构建失败不进测试；测试退出非零/缺成功标记/计数低都失败', (t) => {
  const fx = iosFixture()
  t.after(() => rmSync(fx.dir, { recursive: true, force: true }))

  const build = fx.run({ ...okInputs(['ios']), build: { rc: 2, out: 'build failed' } })
  assert.notEqual(build.status, 0)
  assert.match(build.called, /build-for-testing/)
  assert.doesNotMatch(build.called, /test-without-building/)

  const rc = fx.run({ ...okInputs(['ios']), behavior: { rc: 9, out: IOS_OK } })
  assert.notEqual(rc.status, 0)
  assert.doesNotMatch(rc.summary, /✅/)

  const noMarker = fx.run({ ...okInputs(['ios']), behavior: { rc: 0, out: 'Executed 562 tests, with 0 failures' } })
  assert.notEqual(noMarker.status, 0)

  const low = fx.run({ ...okInputs(['ios']), behavior: { rc: 0, out: IOS_OK.replace('562 tests', '561 tests') } })
  assert.notEqual(low.status, 0)

  const both = fx.run({ ...okInputs(['ios']), behavior: { rc: 0, out: `${IOS_OK}\n** TEST EXECUTE FAILED **` } })
  assert.notEqual(both.status, 0)
})

test('iOS：合法升高 env 到大于实际值 → 失败；空串/负数/0/低值/非数字在启动任何子命令前失败', (t) => {
  const fx = iosFixture()
  t.after(() => rmSync(fx.dir, { recursive: true, force: true }))
  const high = fx.run({ ...okInputs(['judges']), env: { DSH_MIN_JUDGES: '134' } })
  assert.notEqual(high.status, 0)
  assert.doesNotMatch(high.summary, /✅/)
  assert.equal(fx.run({ ...okInputs(['judges']), env: { DSH_MIN_JUDGES: '133' } }).status, 0)

  const bad: [string, string][] = [
    ['DSH_MIN_LINT', ''],
    ['DSH_MIN_LINT', '245'],
    ['DSH_MIN_LINT', 'abc'],
    ['DSH_MIN_JUDGES', '-1'],
    ['DSH_MIN_JUDGES', '0'],
    ['DSH_MIN_JUDGES', '132'],
    ['DSH_MIN_IOS', '0'],
    ['DSH_MIN_IOS', '561'],
  ]
  for (const [key, value] of bad) {
    const run = fx.run({ ...okInputs(['lint']), env: { [key]: value } })
    assert.equal(run.status, 2, `${key}=${JSON.stringify(value)}: ${run.output}`)
    assert.equal(run.called, '', `${key}=${JSON.stringify(value)} 不应启动任何子命令`)
  }
})

test('iOS all：前段已过可留 ✅，失败阶段不得 ✅，最终退出非零', (t) => {
  const fx = iosFixture()
  t.after(() => rmSync(fx.dir, { recursive: true, force: true }))
  const run = fx.run({
    ...okInputs([]),
    judges: { rc: 1, out: JUDGES_OK },
  })
  assert.notEqual(run.status, 0)
  assert.match(run.summary, /\| lint \| 246 \| 0 \| 246 \| ✅ \|/)
  assert.doesNotMatch(run.summary, /\| 判据 \|.*✅/)
})
