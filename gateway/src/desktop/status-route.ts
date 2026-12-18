/**
 * DSH Desktop 的同源状态读出口。
 *
 * `webServer` 是可选服务：不加入顶层 `inject`（那会让没有 Web UI 的 profile 里整个
 * 网关 pending）。用 scoped `ctx.inject` —— 服务晚于 apply 就绪时也会在它出现时
 * 注册；服务一直缺席时这个子范围一直等，网关本体照常监听。
 *
 * 路由只读调用方给的 `readSnapshot()`，不持有状态。`auth: 'required'` 由 DSH
 * webServer 用登录会话判，匿名请求在 handler 之前就被拒。
 */
import type { IncomingMessage, ServerResponse } from 'node:http'

import type { ListenerSnapshot } from './listener-status.ts'
import type { HostContext } from '../upstream/faces.ts'

export const STATUS_PATH = '/dsh-mobile/status'

/** 两条 DSH Desktop 同源路由共用的 webServer 窄接口。 */
export interface DesktopWebServer {
  register(route: {
    kind: 'exact'
    path: string
    auth: 'required'
    handler: (req: IncomingMessage, res: ServerResponse) => void | Promise<void>
  }): () => void
}

type ReadSnapshot = () => ListenerSnapshot | null

/**
 * 在 scoped webServer 就绪时注册唯一的 GET 状态路由。
 * 返回 void：生命周期跟 `ctx.inject` 的 scope 走（父上下文卸载时一并清理）。
 */
export function registerStatusRoute(ctx: HostContext, readSnapshot: ReadSnapshot): void {
  ctx.inject(['webServer'], scope => {
    const webServer = (scope as unknown as { webServer?: DesktopWebServer }).webServer
    if (webServer === undefined || typeof webServer.register !== 'function') return
    scope.effect(() => webServer.register({
      kind: 'exact',
      path: STATUS_PATH,
      auth: 'required',
      handler: (req, res) => {
        if (req.method !== 'GET') {
          res.writeHead(405, { allow: 'GET', 'cache-control': 'no-store' })
          res.end()
          return
        }
        const snapshot = readSnapshot()
        if (snapshot === null) {
          res.writeHead(503, {
            'content-type': 'application/json; charset=utf-8',
            'cache-control': 'no-store',
            'retry-after': '1',
          })
          res.end(JSON.stringify({ error: 'starting' }))
          return
        }
        res.writeHead(200, {
          'content-type': 'application/json; charset=utf-8',
          'cache-control': 'no-store',
        })
        res.end(JSON.stringify(snapshot))
      },
    }))
  })
}
