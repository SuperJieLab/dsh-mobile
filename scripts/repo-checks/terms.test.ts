/**
 * 仓库级术语与契约文档检查 —— 读 `dev/` 私有工作区与根 `terms.txt`，不属于网关 npm 包。
 *
 * 从原 `gateway/tests/terms.test.ts` 迁出（依赖 `dev/` 的活文档扫查 + 本期契约端点段检查）；
 * `dev/` 不进 git：干净 clone 上没有它时跳过并告警，而不是让一次 checkout 缺文件把 CI 打红。
 *
 * Run: node --test scripts/repo-checks/terms.test.ts
 */
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { existsSync, readFileSync, readdirSync, statSync } from 'node:fs'
import { dirname, join, relative, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

/** 仓库根：本文件在 `scripts/repo-checks/`，向上两级。 */
const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../..')

/** 网关侧要扫的规范来源（`dev/features/*` 是过程留痕，不在范围内）。 */
const DOCS = ['dev/PROJECT.md', 'dev/RULES.md', 'dev/ISSUES.md', 'dev/contract/protocol.md']

type Rule = { word: string; re: RegExp; advice: string; reason: string }

const REGEXP_FLAGS = 'u'

function loadRules(): Rule[] {
  const text = readFileSync(join(ROOT, 'terms.txt'), 'utf8')
  const rules: Rule[] = []
  text.split('\n').forEach((raw, index) => {
    const line = raw.trim()
    if (!line || line.startsWith('#') || line.startsWith('expect-hit;') || line.startsWith('expect-pass;')) return
    const where = `terms.txt:${index + 1}`
    const parts = line.split(';').map((p) => p.trim())
    if (parts.length < 3) throw new Error(`${where} 格式不对（应为 词;正则;建议[;理由]）: ${line}`)
    const [word, pattern, advice, reason = ''] = parts
    if (!pattern) throw new Error(`${where} 有空正则（${word}）—— 它会命中每一行: ${line}`)
    try {
      rules.push({ word, re: new RegExp(pattern, REGEXP_FLAGS), advice, reason })
    } catch (error) {
      throw new Error(`${where} 的正则写错了（${word}）: ${pattern} —— ${String(error)}`)
    }
  })
  return rules
}

/**
 * `terms-ok:start` / `terms-ok:end` / `terms-ok:<理由>`；没带冒号或理由为空都不算标记。
 * 冒号后允许空白 —— 中文注释习惯写成「terms-ok: 理由」，不放宽会静默失效。
 */
function markerOf(line: string): 'start' | 'end' | 'line' | null {
  const match = line.match(/terms-ok:\s*(\S+)/)
  if (!match) return null
  if (match[1] === 'start') return 'start'
  if (match[1] === 'end') return 'end'
  return match[1].length > 0 ? 'line' : null
}

function scanDocs(files: string[], rules: Rule[]): { hits: string[]; exempted: string[] } {
  const hits: string[] = []
  const exempted: string[] = []
  for (const file of files) {
    const rel = relative(ROOT, file)
    let blockOpenAt = 0
    readFileSync(file, 'utf8').split('\n').forEach((line, index) => {
      const marker = markerOf(line)
      if (marker === 'end') {
        blockOpenAt = 0
        return
      }
      if (marker === 'start') {
        blockOpenAt = index + 1
        return
      }
      if (marker === 'line') {
        exempted.push(`${rel}:${index + 1}`)
        return
      }
      if (blockOpenAt > 0) return
      for (const rule of rules) {
        if (rule.re.test(line)) {
          const why = rule.reason ? `（${rule.reason}）` : ''
          hits.push(`${rel}:${index + 1}  「${rule.word}」→ ${rule.advice}${why}`)
        }
      }
    })
    if (blockOpenAt > 0) {
      hits.push(`${rel}:${blockOpenAt}  terms-ok:start 没有配对的 :end —— 从这里到文件末尾被跳过`)
    }
  }
  return { hits, exempted }
}

test('术语回潮检查：dev/ 活文档里不出现已退役的写法', () => {
  const devExists = existsSync(join(ROOT, 'dev'))
  if (!devExists) {
    console.warn(`⚠️ dev/ 不在工作区（干净 clone），跳过 ${DOCS.length} 份活文档`)
    return
  }
  const missing = DOCS.filter((d) => !existsSync(join(ROOT, d)))
  assert.equal(missing.length, 0, `dev/ 在，但缺这几份活文档（工作区残缺）：${missing.join('、')}`)
  const files = DOCS.map((d) => join(ROOT, d))
  const { hits, exempted } = scanDocs(files, loadRules())
  if (exempted.length) console.warn(`ℹ️ 行内豁免 ${exempted.length} 处：${exempted.join('、')}`)
  assert.equal(hits.length, 0, `发现已退役的写法（改成建议列里的说法）：\n${hits.join('\n')}`)
})

/**
 * 本期的端点与它们的 args 键。
 *
 * 无参的写空串：只要求契约里有这一段，不要求里面出现某个键（空对象的形状就是 `{}`）。
 * 这张表是**手写的**，不从代码里推 —— 从代码推就只能证明「代码等于代码」；手写才对得上
 * 「契约承诺了什么」。
 */
const PHASE_ONE_ENDPOINTS: readonly (readonly [endpoint: string, argsKey: string])[] = [
  ['session/list', '_request'],
  ['session/page', 'request'],
  ['commands/list', 'agentId'],
  ['commands/execute', 'agentId'],
  ['permissionPresets/catalog', ''],
  ['session/modelCatalog', ''],
  ['session/selectModel', 'request'],
  ['session/create', 'request'],
  ['workspace/delete', 'request'],
]

test('契约里本期的每个端点都有一个 POST /api/<名> 段落，且写着它的 args 键', () => {
  const contract = join(ROOT, 'dev/contract/protocol.md')
  if (!existsSync(contract)) {
    console.warn('⚠️ dev/ 不在工作区（干净 clone），跳过契约的端点段检查')
    return
  }
  const text = readFileSync(contract, 'utf8')
  const problems: string[] = []
  for (const [endpoint, argsKey] of PHASE_ONE_ENDPOINTS) {
    const at = text.indexOf(`POST /api/${endpoint}\n`)
    if (at < 0) {
      problems.push(`${endpoint}: 契约里没有 \`POST /api/${endpoint}\` 这一段`)
      continue
    }
    if (argsKey === '') continue
    // 段落 = 从这一行到下一个三级标题（`### `）或文件末尾。
    const next = text.indexOf('\n### ', at)
    const section = text.slice(at, next < 0 ? undefined : next)
    if (!section.includes(`"${argsKey}"`)) {
      problems.push(`${endpoint}: 段落里没写 args 键 "${argsKey}" —— 读者照它拼不出请求`)
    }
  }
  assert.deepEqual(problems, [], `契约与端点面对不上：\n${problems.join('\n')}`)
})
