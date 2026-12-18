/**
 * DSH Desktop 的配置写入口：`POST /dsh-mobile/config`。
 *
 * 路由与状态读口共用 DSH 的 webServer；`auth: 'required'` 由 webServer 在
 * handler 之前判。写入只经 `configEditor.edit`，本模块不碰 profile 文件。
 * `configEditor` 缺席不是装配失败：路由仍在，请求时回 503 `not-editable`。
 */
import type { IncomingMessage, ServerResponse } from 'node:http'

import { createLogger, LogModule } from '../log.ts'
import type { HostContext } from '../upstream/faces.ts'
import { parseListenerDraft } from './config-draft.ts'
import type { DesktopWebServer } from './status-route.ts'

export const CONFIG_PATH = '/dsh-mobile/config'

const MAX_BODY_BYTES = 4096
const MAX_FAILURE_MESSAGE_CHARS = 300
const log = createLogger(LogModule.main)

interface ConfigEditorLike {
  edit(
    entry: unknown,
    change: (current: Record<string, unknown>) => Record<string, unknown>,
  ): Promise<void>
}

function sendJson(res: ServerResponse, status: number, body: unknown): void {
  res.writeHead(status, {
    'content-type': 'application/json; charset=utf-8',
    'cache-control': 'no-store',
  })
  res.end(JSON.stringify(body))
}

function messageOf(error: unknown): string {
  const message = error instanceof Error && error.message !== '' ? error.message : String(error)
  return message.slice(0, MAX_FAILURE_MESSAGE_CHARS)
}

function configEditorOf(ctx: HostContext): ConfigEditorLike | undefined {
  let candidate: unknown
  try {
    candidate = ctx.reflect.get('configEditor')
  } catch {
    return undefined
  }
  if (typeof candidate !== 'object' || candidate === null) return undefined
  return typeof (candidate as Partial<ConfigEditorLike>).edit === 'function'
    ? candidate as ConfigEditorLike
    : undefined
}

function entryOf(ctx: HostContext): unknown {
  return (ctx as unknown as { fiber?: { entry?: unknown } }).fiber?.entry
}

type BodyRead =
  | { readonly ok: true; readonly text: string }
  | { readonly ok: false; readonly status: 413 | 400; readonly error: 'body-too-large' | 'invalid-body' }

async function readBody(req: IncomingMessage): Promise<BodyRead> {
  const chunks: Buffer[] = []
  let bytes = 0
  try {
    for await (const chunk of req) {
      const buffer = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk as Uint8Array)
      bytes += buffer.length
      if (bytes > MAX_BODY_BYTES) return { ok: false, status: 413, error: 'body-too-large' }
      chunks.push(buffer)
    }
  } catch {
    return { ok: false, status: 400, error: 'invalid-body' }
  }
  return { ok: true, text: Buffer.concat(chunks).toString('utf8') }
}

async function handleConfigRequest(ctx: HostContext, req: IncomingMessage, res: ServerResponse): Promise<void> {
  if (req.method !== 'POST') {
    res.writeHead(405, { allow: 'POST', 'cache-control': 'no-store' })
    res.end()
    return
  }

  const contentType = req.headers['content-type']
  const mediaType = typeof contentType === 'string' ? contentType.split(';', 1)[0]!.trim().toLowerCase() : ''
  if (mediaType !== 'application/json') {
    sendJson(res, 415, { error: 'unsupported-media-type' })
    return
  }

  const body = await readBody(req)
  if (!body.ok) {
    sendJson(res, body.status, { error: body.error })
    return
  }

  let input: unknown
  try {
    input = JSON.parse(body.text)
  } catch {
    sendJson(res, 400, { error: 'invalid-body' })
    return
  }

  const parsed = parseListenerDraft(input)
  if (!parsed.ok) {
    log.warn('desktop config rejected', { code: parsed.error })
    sendJson(res, 400, { error: parsed.error })
    return
  }

  const editor = configEditorOf(ctx)
  const entry = entryOf(ctx)
  if (editor === undefined || entry === undefined) {
    log.warn('desktop config is not editable', { reason: editor === undefined ? 'no-config-editor' : 'no-entry' })
    sendJson(res, 503, { error: 'not-editable' })
    return
  }

  try {
    await editor.edit(entry, current => ({ ...current, host: parsed.draft.host, port: parsed.draft.port }))
  } catch (error) {
    log.warn('desktop config save failed', { code: 'save-failed' })
    sendJson(res, 500, { error: 'save-failed', message: messageOf(error) })
    return
  }

  log.info('desktop config saved', { host: parsed.draft.host, port: parsed.draft.port })
  sendJson(res, 200, { ok: true, host: parsed.draft.host, port: parsed.draft.port })
}

/**
 * 在 scoped `webServer` 就绪时注册保存路由。生命周期跟着 `ctx.inject` 的 scope；
 * `configEditor` 请求时经 `ctx.reflect.get` 取，因此无需把它变成顶层必需依赖。
 */
export function registerConfigRoute(ctx: HostContext): void {
  ctx.inject(['webServer'], scope => {
    const webServer = (scope as unknown as { webServer?: DesktopWebServer }).webServer
    if (webServer === undefined || typeof webServer.register !== 'function') return
    scope.effect(() => webServer.register({
      kind: 'exact',
      path: CONFIG_PATH,
      auth: 'required',
      handler: (req, res) => handleConfigRequest(ctx, req, res),
    }))
  })
}
