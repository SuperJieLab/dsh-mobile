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
