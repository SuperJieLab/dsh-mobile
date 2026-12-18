/**
 * 页面保存 host/port 时，Host 保存入口的纯形式校验。
 *
 * 这里只判断「字段形状」：host 是 IPv4 字面量，port 是 1–65535 的整数。
 * 不读配置、不判断地址当前是否可绑，也不解析 DNS。规则只住在这里，页面不
 * 另抄一份；错误码由页面本地化。
 */
import { isIPv4 } from 'node:net'

export interface ListenerDraft {
  readonly host: string
  readonly port: number
}

export type ListenerDraftError = 'invalid-host' | 'invalid-port' | 'invalid-body'

export type ListenerDraftResult =
  | { readonly ok: true; readonly draft: ListenerDraft }
  | { readonly ok: false; readonly error: ListenerDraftError }

/** 输入必须是 `{ host: string, port: string }`；只做 trim、IPv4 与端口范围检查。 */
export function parseListenerDraft(input: unknown): ListenerDraftResult {
  if (typeof input !== 'object' || input === null || Array.isArray(input)) {
    return { ok: false, error: 'invalid-body' }
  }
  const { host, port } = input as { host?: unknown; port?: unknown }
  if (typeof host !== 'string' || typeof port !== 'string') {
    return { ok: false, error: 'invalid-body' }
  }

  const normalizedHost = host.trim()
  if (normalizedHost === '' || !isIPv4(normalizedHost)) {
    return { ok: false, error: 'invalid-host' }
  }

  const trimmedPort = port.trim()
  if (!/^[0-9]+$/.test(trimmedPort)) {
    return { ok: false, error: 'invalid-port' }
  }
  const numericPort = Number(trimmedPort)
  if (!Number.isInteger(numericPort) || numericPort < 1 || numericPort > 65535) {
    return { ok: false, error: 'invalid-port' }
  }

  return { ok: true, draft: { host: normalizedHost, port: numericPort } }
}
