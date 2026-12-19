/**
 * 打包形态的常驻判据 —— 包的入口、清单与展示资源必须自洽。
 *
 * 这些断言只读包内文件与构建产物，不启动 DSH 宿主；真机/干净 profile 的验收在 checks 里。
 */
import assert from 'node:assert/strict'
import { existsSync, readFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import test from 'node:test'
import { fileURLToPath, pathToFileURL } from 'node:url'

const PACKAGE_ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const DIST_ENTRY = join(PACKAGE_ROOT, 'dist', 'index.js')

test('build emits a JavaScript entry that Node can import', async () => {
  assert.equal(existsSync(DIST_ENTRY), true, 'dist/index.js 不存在 —— npm run build 没有产出入口')
  const text = readFileSync(DIST_ENTRY, 'utf8')
  assert.doesNotMatch(text, /from\s+['"](?:\.{1,2}\/[^'"]+)\.ts['"]/, 'dist 里仍残留 .ts 相对导入')
  assert.match(text, /from ['"]\.\/protocol\/rpc\.js['"]/, '相对导入应被重写成 .js')

  const mod = await import(pathToFileURL(DIST_ENTRY).href)
  assert.equal(typeof mod.apply, 'function')
  assert.equal(mod.name, 'dsh-mobile-gateway')
})
