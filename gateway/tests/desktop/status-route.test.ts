import assert from 'node:assert/strict'
import test from 'node:test'

import { Context } from '@deepseek-ai/cordis'

import { ListenerStatus } from '../../src/desktop/listener-status.ts'
import { registerStatusRoute, STATUS_PATH, type DesktopWebServer } from '../../src/desktop/status-route.ts'

interface Route {
  kind: string
  path: string
  auth: string
  handler: (req: unknown, res: unknown) => void | Promise<void>
}

function fakeWebServer(): { server: DesktopWebServer; routes: Route[]; registrations: number } {
  const routes: Route[] = []
  let registrations = 0
  const server = {
    register(route: Route) {
      registrations += 1
      assert.equal(routes.some(existing => existing.path === route.path), false, 'duplicate exact route')
      routes.push(route)
      return () => {
        const index = routes.indexOf(route)
        if (index >= 0) routes.splice(index, 1)
      }
    },
  }
  return { server: server as unknown as DesktopWebServer, routes, get registrations() { return registrations } }
}

/** The webServer is provided after our call; Cordis must call the scoped inject then. */
async function mounted(reader: () => ReturnType<ListenerStatus['snapshot']>) {
  const root = new Context()
  const fake = fakeWebServer()
  registerStatusRoute(root as never, reader)
  assert.equal(fake.routes.length, 0, 'no server yet — nothing registers')
  root.provide('webServer', fake.server)
  await new Promise(resolve => setTimeout(resolve, 0))
  assert.equal(fake.routes.length, 1, 'the route registers once webServer arrives')
  return { root, ...fake }
}

function record() {
  let status = 0
  let headers: Record<string, unknown> = {}
  let body = ''
  const res = {
    writeHead(code: number, nextHeaders: Record<string, unknown>) {
      status = code
      headers = nextHeaders
    },
    end(chunk?: string) {
      body = chunk ?? ''
    },
  }
  return {
    res: res as never,
    get status() { return status },
    get headers() { return headers },
    get body() { return body },
    json() { return JSON.parse(body) as Record<string, unknown> },
  }
}

test('registerStatusRoute registers one exact required-auth GET route after webServer is provided', async () => {
  const reader = () => new ListenerStatus(undefined, 3081).snapshot()
  const { routes } = await mounted(reader)
  assert.equal(routes[0]?.kind, 'exact')
  assert.equal(routes[0]?.path, STATUS_PATH)
  assert.equal(routes[0]?.auth, 'required')
})

test('the route serves the snapshot as JSON with no-store and a JSON content type', async () => {
  const status = new ListenerStatus('127.0.0.1', 3081)
  status.onListening(4)
  const snapshot = status.snapshot(['http://127.0.0.1:3081'])
  const { routes } = await mounted(() => snapshot)
  const out = record()
  await routes[0]!.handler({ method: 'GET' }, out.res)
  assert.equal(out.status, 200)
  assert.equal(out.headers['content-type'], 'application/json; charset=utf-8')
  assert.equal(out.headers['cache-control'], 'no-store')
  assert.deepEqual(out.json(), snapshot)
})

test('a snapshot with no observation yet is a bare 503 with Retry-After, not a fifth state', async () => {
  const { routes } = await mounted(() => null)
  const out = record()
  await routes[0]!.handler({ method: 'GET' }, out.res)
  assert.equal(out.status, 503)
  assert.equal(out.headers['retry-after'], '1')
  assert.equal(out.headers['cache-control'], 'no-store')
  assert.deepEqual(out.json(), { error: 'starting' })
  assert.equal('state' in out.json(), false)
})

test('only GET is served; other methods answer 405 without reading the snapshot', async () => {
  const { routes } = await mounted(() => { throw new Error('must not read the snapshot') })
  const out = record()
  await routes[0]!.handler({ method: 'POST' }, out.res)
  assert.equal(out.status, 405)
  assert.equal(out.headers.allow, 'GET')
  assert.equal(out.headers['cache-control'], 'no-store')
  assert.equal(out.body, '')
})

test('the scoped effect disposes the route and a re-run can register the same path again', () => {
  const fake = fakeWebServer()
  let run: ((scope: unknown) => void) | undefined
  const ctx = { inject(_deps: string[], callback: (scope: unknown) => void) { run = callback } }
  registerStatusRoute(ctx as never, () => null)
  let cleanup: (() => void) | undefined
  const scope = {
    webServer: fake.server,
    effect(fn: () => () => void) { cleanup = fn(); return cleanup },
  }
  run!(scope)
  assert.equal(fake.routes.length, 1)
  assert.ok(cleanup, 'the effect must return a disposer')
  cleanup!()
  assert.equal(fake.routes.length, 0, 'disposing the effect must remove the route')
  run!(scope)
  assert.equal(fake.routes.length, 1)
  assert.equal(fake.registrations, 2)
})
