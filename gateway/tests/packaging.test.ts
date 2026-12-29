/**
 * 打包形态的常驻判据 —— 包的入口、清单与展示资源必须自洽。
 *
 * 这些断言只读包内文件与构建产物，不启动 DSH 宿主；真机/干净 profile 的验收在 checks 里。
 */
import assert from 'node:assert/strict'
import { existsSync, readFileSync } from 'node:fs'
import { dirname, isAbsolute, join, relative, resolve, sep } from 'node:path'
import test from 'node:test'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { BUILT_AGAINST } from '../src/host-version.ts'

const PACKAGE_ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const DIST_ENTRY = join(PACKAGE_ROOT, 'dist', 'index.js')
const MANIFEST = join(PACKAGE_ROOT, 'package.json')
const PATCH = join(PACKAGE_ROOT, 'cordis.patch.yml')

interface Manifest {
  name?: string
  version?: string
  private?: boolean
  description?: string
  license?: string
  homepage?: string
  author?: string
  keywords?: string[]
  main?: string
  exports?: Record<string, string>
  files?: string[]
  publishConfig?: { access?: string }
  repository?: { type?: string; url?: string; directory?: string }
  engines?: { node?: string; dsh?: string }
  dsh?: {
    bundle?: { patch?: string }
    client?: { platform?: string; immediately?: boolean }
  }
  scripts?: Record<string, string>
}

function manifest(): Manifest {
  return JSON.parse(readFileSync(MANIFEST, 'utf8')) as Manifest
}

/** 解析到包内，且拒绝绝对路径、`..` 段与逃出包根的路径。返回解析后的绝对路径。 */
function insidePackage(target: string): string {
  assert.equal(isAbsolute(target), false, `不能是绝对路径：${target}`)
  assert.equal(target.split(/[\\/]/).includes('..'), false, `不能含 .. 段：${target}`)
  const absolute = resolve(PACKAGE_ROOT, target)
  const rel = relative(PACKAGE_ROOT, absolute)
  assert.ok(rel !== '' && rel !== '..' && !rel.startsWith(`..${sep}`) && !isAbsolute(rel),
    `路径逃出包根：${target}`)
  return absolute
}

test('build emits a JavaScript entry that Node can import', async () => {
  assert.equal(existsSync(DIST_ENTRY), true, 'dist/index.js 不存在 —— npm run build 没有产出入口')
  const text = readFileSync(DIST_ENTRY, 'utf8')
  assert.doesNotMatch(text, /from\s+['"](?:\.{1,2}\/[^'"]+)\.ts['"]/, 'dist 里仍残留 .ts 相对导入')
  assert.match(text, /from ['"]\.\/protocol\/rpc\.js['"]/, '相对导入应被重写成 .js')

  const mod = await import(pathToFileURL(DIST_ENTRY).href)
  assert.equal(typeof mod.apply, 'function')
  assert.equal(mod.name, 'dsh-mobile-gateway')
})

test('manifest carries public npm identity and DSH metadata', () => {
  const pkg = manifest()
  assert.equal(pkg.name, '@superjielab/dsh-mobile-gateway')
  assert.equal(pkg.private, false)
  assert.equal(pkg.license, 'MIT')
  assert.equal(pkg.publishConfig?.access, 'public')
  assert.equal(pkg.engines?.node, '^22.19.0 || >=24.0.0')
  assert.equal(pkg.engines?.dsh, '0.3.0-rc.4')
  assert.equal(pkg.engines?.dsh, BUILT_AGAINST)
  assert.ok(typeof pkg.description === 'string' && pkg.description.trim() !== '')
  assert.equal(pkg.repository?.type, 'git')
  assert.equal(pkg.repository?.directory, 'gateway')
  assert.match(pkg.repository?.url ?? '', /SuperJieLab\/dsh-mobile/)
  assert.match(pkg.homepage ?? '', /^https:\/\//)
  assert.ok(typeof pkg.author === 'string' && pkg.author.trim() !== '')
  for (const keyword of ['deepseek-harness', 'dsh', 'dsh-plugin']) {
    assert.ok(pkg.keywords?.includes(keyword), `keywords 缺 ${keyword}`)
  }
})

test('entries, exports, files and the patch row all resolve inside the package', () => {
  const pkg = manifest()
  assert.equal(pkg.main, 'dist/index.js')
  assert.deepEqual(pkg.exports, {
    '.': './dist/index.js',
    './client': './client/index.js',
    './package.json': './package.json',
    './locale/*.json': './locale/*.json',
    './icon': './icon.svg',
  })
  for (const [subpath, target] of Object.entries(pkg.exports ?? {})) {
    assert.ok(target.startsWith('./'), `${subpath} 的导出不是包内相对路径：${target}`)
    if (target.includes('*')) {
      assert.equal(target, './locale/*.json')
      insidePackage(target)
      continue
    }
    assert.equal(existsSync(insidePackage(target)), true, `${subpath} 指向的文件不存在：${target}`)
  }
  assert.deepEqual(pkg.files, ['dist', 'client', 'cordis.patch.yml', 'locale/*.json', 'icon.svg'])
  for (const entry of pkg.files ?? []) {
    if (entry.includes('*')) {
      assert.equal(entry, 'locale/*.json')
      insidePackage(entry)
      continue
    }
    assert.equal(existsSync(insidePackage(entry)), true, `files 条目不存在：${entry}`)
  }
  assert.equal(pkg.scripts?.build, 'tsc -p tsconfig.build.json')
  assert.equal(pkg.scripts?.prepack, 'npm run build')
  assert.match(pkg.scripts?.test ?? '', /npm run build/, 'test 脚本必须包含构建，避免测到旧 dist')
  assert.equal(pkg.dsh?.bundle?.patch, './cordis.patch.yml')
  assert.equal(pkg.dsh?.client?.platform, 'web')
  assert.equal(pkg.dsh?.client?.immediately, true)
  const patch = readFileSync(PATCH, 'utf8')
  assert.match(patch, /^\s*name:\s*\.\/dist\/index\.js\s*$/m)
})

test('display locale files, icon and LICENSE are present and valid', () => {
  for (const language of ['en', 'zh']) {
    const path = join(PACKAGE_ROOT, 'locale', `${language}.json`)
    const meta = (JSON.parse(readFileSync(path, 'utf8')) as { meta?: { title?: string; description?: string } }).meta
    assert.ok(typeof meta?.title === 'string' && meta.title.trim() !== '', `${language}.json 缺 title`)
    assert.ok(typeof meta?.description === 'string' && meta.description.trim() !== '', `${language}.json 缺 description`)
  }
  const english = JSON.parse(readFileSync(join(PACKAGE_ROOT, 'locale', 'en.json'), 'utf8')) as {
    meta: { description: string }
  }
  assert.match(english.meta.description, /[.!?]$/)
  const icon = readFileSync(join(PACKAGE_ROOT, 'icon.svg'), 'utf8')
  assert.match(icon, /^<svg[\s>]/)
  assert.match(icon, /<\/svg>\s*$/)
  const license = readFileSync(join(PACKAGE_ROOT, 'LICENSE'), 'utf8')
  assert.match(license, /MIT License/)
  assert.match(license, /Permission is hereby granted/)
})

test('package-lock identity follows the manifest', () => {
  const pkg = manifest()
  const lock = JSON.parse(readFileSync(join(PACKAGE_ROOT, 'package-lock.json'), 'utf8')) as {
    name?: string
    version?: string
    packages?: Record<string, { name?: string; version?: string }>
  }
  assert.equal(lock.name, pkg.name)
  assert.equal(lock.version, pkg.version)
  assert.equal(lock.packages?.['']?.name, pkg.name)
  assert.equal(lock.packages?.['']?.version, pkg.version)
})

test('README documents npm install and the built entry without stale release instructions', () => {
  const readme = readFileSync(join(PACKAGE_ROOT, 'README.md'), 'utf8')
  assert.match(readme, /plugin[^\n]*@superjielab\/dsh-mobile-gateway/, 'README 缺 npm 安装命令')
  assert.match(readme, /\.\/dist\/index\.js/, 'README 的插件加载段应写编译后的入口')
  assert.match(readme, /npm run build/, 'README 应说明构建命令')
  assert.doesNotMatch(readme, /--from-release|releases\/latest\/download/, 'README 不应再教旧发布附件路径')
  assert.doesNotMatch(readme, /把 `\.\/src\/index\.ts` 作为一行/, 'README 的插件加载段仍是旧入口')
})
