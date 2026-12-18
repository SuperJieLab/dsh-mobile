/**
 * DSH Desktop 能读到的那份监听快照。
 *
 * 状态的唯一事实源是 `bindWithRetry` 的四个回调。这里不碰 socket、不读 config、
 * 不发 HTTP —— 只接住回调给的数字并把它们冻结成一份可序列化的对象。
 *
 * 有显式 host 时，第一个回调之前**没有**监听状态：`snapshot()` 返回 null（路由会回
 * 503）。那是观测缺席，不是第五种 state；state 的取值域始终只有这四个。
 */
import type { CandidateHost } from './addresses.ts'

export type ListenerState = 'unconfigured' | 'listening' | 'retrying' | 'failed'
export type ListenerStage = 'bind' | 'runtime' | null

export interface ListenerSnapshot {
  readonly version: 2
  readonly state: ListenerState
  readonly host: string | null
  readonly port: number
  readonly attempts: number
  readonly stage: ListenerStage
  readonly code: string | null
  readonly message: string | null
  readonly url: string | null
  readonly appUrls: readonly string[]
  readonly candidates: readonly CandidateHost[]
}

function failureOf(error: NodeJS.ErrnoException | undefined): { code: string; message: string } {
  const code = typeof error?.code === 'string' && error.code !== '' ? error.code : 'UNKNOWN'
  const message = typeof error?.message === 'string' && error.message !== '' ? error.message : String(error)
  return { code, message }
}

/** 只有 trim 后非空的字符串才算显式 host；缺省 / null / '' / 纯空白都不是。 */
export function normalizeHost(host: unknown): string | undefined {
  if (typeof host !== 'string') return undefined
  const value = host.trim()
  return value === '' ? undefined : value
}

export class ListenerStatus {
  readonly #host: string | null
  readonly #port: number
  #state: ListenerState | null
  #attempts = 0
  #stage: ListenerStage = null
  #code: string | null = null
  #message: string | null = null

  /** `host` 只认已归一化的值：`undefined` 是没有显式 host。 */
  constructor(host: string | undefined, port: number) {
    this.#host = host ?? null
    this.#port = port
    this.#state = host === undefined ? 'unconfigured' : null
  }

  /**
   * 当前快照；有 host 但还没收到第一个回调时是 null。
   * `appUrls` 由调用方（每次请求）算好，非 listening 时本对象一律给空数组。
   */
  snapshot(appUrls: readonly string[] = [], candidates: readonly CandidateHost[] = []): ListenerSnapshot | null {
    if (this.#state === null) return null
    return {
      version: 2,
      state: this.#state,
      host: this.#host,
      port: this.#port,
      attempts: this.#attempts,
      stage: this.#stage,
      code: this.#code,
      message: this.#message,
      url: this.#state === 'listening' && this.#host !== null && this.#host !== '0.0.0.0'
        ? `http://${this.#host}:${this.#port}`
        : null,
      appUrls: this.#state === 'listening' ? [...appUrls] : [],
      candidates: [...candidates],
    }
  }

  onListening(attempts: number): void {
    this.#state = 'listening'
    this.#attempts = attempts
    this.#stage = null
    this.#code = null
    this.#message = null
  }

  onRetry(error: NodeJS.ErrnoException, attempts: number): void {
    this.#state = 'retrying'
    this.#attempts = attempts
    this.#stage = 'bind'
    const failure = failureOf(error)
    this.#code = failure.code
    this.#message = failure.message
  }

  onGiveUp(error: NodeJS.ErrnoException, attempts: number): void {
    const failure = failureOf(error)
    this.#state = 'failed'
    this.#attempts = attempts
    this.#stage = 'bind'
    this.#code = failure.code
    this.#message = failure.message
  }

  onFailureAfterListening(error: NodeJS.ErrnoException): void {
    const failure = failureOf(error)
    this.#state = 'failed'
    this.#stage = 'runtime'
    this.#code = failure.code
    this.#message = failure.message
  }
}
