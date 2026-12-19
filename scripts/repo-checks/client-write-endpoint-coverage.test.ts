/**
 * 仓库级跨端联调判据：网关声明的每个写端点，客户端都必须有可审计的请求。
 *
 * 从 `ios/judges/SourceLevelTests.swift` 的
 * `testClientCoversEveryWriteEndpointTheGatewayDeclares` 等价迁出（Node）：
 * `ios/` 单独拷走时不该依赖 `gateway/src`；两端同仓时仍要守住「写端点 + 可审计客户端」一一对应。
 *
 * 两端各读自己的源码：
 * - 网关：`gateway/src/protocol/unary-endpoints.ts` 的端点表（`write: true` 是唯一判定处）
 * - 客户端：`ios/Sources` 里实现了 `AuditableRequest` 的请求类型及 `static let endpoint`
 *
 * 活性锚保持与原 Swift 判据一致：直接数表里的 `write: true` 与客户端 `extension …: AuditableRequest`
 * 的次数，必须与各自正则解析出的集合数量相等；正则漏一条就当场对不上。
 *
 * Run: node --test scripts/repo-checks/client-write-endpoint-coverage.test.ts
 */
import assert from 'node:assert/strict'
import { existsSync, readFileSync, readdirSync, statSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import test from 'node:test'
import { fileURLToPath } from 'node:url'

/** 仓库根：本文件在 `scripts/repo-checks/`，向上两级。 */
const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../..')
const ENDPOINTS = join(ROOT, 'gateway/src/protocol/unary-endpoints.ts')
const MESSAGES = join(ROOT, 'ios/Sources/Core/Gateway/Rpc/Wire/RpcMessages.swift')
const IOS_SOURCES = join(ROOT, 'ios/Sources')

/** 只跳过整行注释（`//` / `*` / `/*` 开头）；行内注释不剥 —— 与其余判据同一口径。 */
function codeLines(text: string): string[] {
  return text.split('\n').filter((line) => {
    const trimmed = line.trim()
    return !(trimmed.startsWith('//') || trimmed.startsWith('*') || trimmed.startsWith('/*'))
  })
}

function literals(text: string, pattern: RegExp): string[] {
  return [...text.matchAll(pattern)].map((match) => match[1] ?? '')
}

/** 网关声明的写端点（`write: true` 是唯一判定处）。 */
function gatewayWriteEndpoints(): Set<string> {
  const source = readFileSync(ENDPOINTS, 'utf8')
  const pattern = /'([^'\s]+\/[^'\s]+)':\s*\{\s*legacyOp:\s*'[^']*',\s*write:\s*(true|false)/g
  const writes = new Set<string>()
  for (const match of source.matchAll(pattern)) {
    if (match[2] === 'true') writes.add(match[1])
  }
  return writes
}

/** 端点表里 `write: true` 独占一行的条数 —— 与 `gatewayWriteEndpoints()` 互为活性锚。 */
function gatewayWriteFlagCount(): number {
  return codeLines(readFileSync(ENDPOINTS, 'utf8')).filter((line) =>
    /^write:\s*true\b/.test(line.trim()),
  ).length
}

function swiftFiles(under: string, out: string[] = []): string[] {
  if (!existsSync(under)) return out
  for (const name of readdirSync(under)) {
    if (name.startsWith('.')) continue
    const full = join(under, name)
    if (statSync(full).isDirectory()) swiftFiles(full, out)
    else if (name.endsWith('.swift')) out.push(full)
  }
  return out
}

/** 客户端可审计的端点名：请求类型实现了 `AuditableRequest`，且有 `static let endpoint`。 */
function auditableClientEndpoints(): Set<string> {
  const messages = readFileSync(MESSAGES, 'utf8')
  const endpointByType = new Map<string, string>()
  const structPattern = /struct\s+(\w+)\s*:\s*GatewayRequest\b[^\n{]*\{([\s\S]*?)\n\}/g
  for (const match of messages.matchAll(structPattern)) {
    const endpoint = literals(match[2] ?? '', /static let endpoint = "([^"]+)"/g)[0]
    if (endpoint !== undefined) endpointByType.set(match[1], endpoint)
  }
  const auditable = new Set<string>()
  for (const file of swiftFiles(IOS_SOURCES)) {
    const text = readFileSync(file, 'utf8')
    for (const name of literals(text, /extension\s+(\w+)\s*:\s*AuditableRequest/g)) auditable.add(name)
  }
  return new Set([...auditable].flatMap((name) => {
    const endpoint = endpointByType.get(name)
    return endpoint === undefined ? [] : [endpoint]
  }))
}

function auditableExtensionCount(): number {
  let count = 0
  for (const file of swiftFiles(IOS_SOURCES)) {
    const text = readFileSync(file, 'utf8')
    count += literals(text, /extension\s+(\w+)\s*:\s*AuditableRequest/g).length
  }
  return count
}

test('客户端覆盖网关声明的全部写端点（激活锚：表与客户端源码都能被完整解析）', () => {
  const declared = gatewayWriteEndpoints()
  const flags = gatewayWriteFlagCount()
  assert.equal(declared.size, flags, '解析出的写端点数与表里的 write: true 条数不一致')
  assert.ok(declared.size >= 7, '只读到少于 7 个写端点 —— 先怀疑路径或正则')

  const covered = auditableClientEndpoints()
  const extensions = auditableExtensionCount()
  assert.equal(covered.size, extensions, '客户端 AuditableRequest 扩展数与解析出的端点数不一致')
  assert.ok(covered.size >= 7, '只读到少于 7 个可审计端点 —— 先怀疑解析')

  const missing = [...declared].filter((name) => !covered.has(name)).sort()
  assert.deepEqual(missing, [], '这些写端点客户端没有可审计的请求')
  const extra = [...covered].filter((name) => !declared.has(name)).sort()
  assert.deepEqual(extra, [], '这些端点在客户端会留痕、但网关声明成读')
})
