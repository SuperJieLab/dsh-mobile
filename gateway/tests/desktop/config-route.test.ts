import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { Readable } from 'node:stream'
import test from 'node:test'
import type { IncomingMessage, ServerResponse } from 'node:http'
import { fileURLToPath } from 'node:url'

import { Context } from '@deepseek-ai/cordis'

import { CONFIG_PATH, registerConfigRoute } from '../../src/desktop/config-route.ts'
import type { DesktopWebServer } from '../../src/desktop/status-route.ts'

interface Route {
  kind: string
  path: string
  auth: string
  handler: (req: IncomingMessage, res: ServerResponse) => void | Promise<void>
}

function fakeWebServer(): {
  server: DesktopWebServer
  routes: Route[]
  registrations: number
  remove(route: Route): void
} {
  const routes: Route[] = []
  const disposers = new Map<Route, () => void>()
  let registrations = 0
  const server = {
    register(route: Route) {
      registrations += 1
      assert.equal(routes.some(existing => existing.path === route.path), false, 'duplicate exact route')
      routes.push(route)
      disposers.set(route, () => {
        const index = routes.indexOf(route)
        if (index >= 0) routes.splice(index, 1)
      })
      return disposers.get(route)!
    },
  }
  return {
    server: server as unknown as DesktopWebServer,
    routes,
    get registrations() { return registrations },
    remove(route) { disposers.get(route)?.() },
  }
}

async function mounted(entry: unknown = { id: 'gateway-entry' }) {
  const root = new Context()
  ;(root.fiber as unknown as { entry?: unknown }).entry = entry
  const fake = fakeWebServer()
  registerConfigRoute(root as never)
  assert.equal(fake.routes.length, 0, 'no server yet — nothing registers')
  root.provide('webServer', fake.server as never)
  await new Promise(resolve => setTimeout(resolve, 0))
  assert.equal(fake.routes.length, 1)
  return { root, fake, route: fake.routes[0]! }
}

function request(method: string, body: string | Buffer = '', contentType = 'application/json'): IncomingMessage {
  const req = Readable.from(body === '' ? [] : [Buffer.from(body)]) as unknown as IncomingMessage
  req.method = method
  req.headers = { 'content-type': contentType }
  return req
}

function record() {
  let status = 0
  let headers: Record<string, unknown> = {}
  let body = ''
  let ended = false
  const res = {
    writeHead(code: number, nextHeaders: Record<string, unknown> = {}) {
      status = code
      headers = nextHeaders
    },
    end(chunk?: string) {
      if (chunk !== undefined) body += chunk
      ended = true
    },
  }
  return {
    res: res as unknown as ServerResponse,
    get status() { return status },
    get headers() { return headers },
    get body() { return body },
    get ended() { return ended },
    json() { return JSON.parse(body) as Record<string, unknown> },
  }
}

interface EditCall {
  entry: unknown
  next: Record<string, unknown>
}

function makeEditor(current: Record<string, unknown> = { host: 'old', port: 1, maxOpeningBytes: 1024 }) {
  const calls: EditCall[] = []
  let pending: Promise<void> = Promise.resolve()
  return {
    calls,
    editor: {
      edit(entry: unknown, change: (current: Record<string, unknown>) => Record<string, unknown>) {
        calls.push({ entry, next: change(current) })
        return pending
      },
    },
    setPending(next: Promise<void>) { pending = next },
  }
}

async function post(route: Route, payload: unknown) {
  const out = record()
  await route.handler(request('POST', JSON.stringify(payload)), out.res)
  return out
}

test('registerConfigRoute registers one exact required-auth POST route after webServer is provided', async () => {
  const { route } = await mounted()
  assert.equal(route.kind, 'exact')
  assert.equal(route.path, CONFIG_PATH)
  assert.equal(route.auth, 'required')
})

test('a valid save edits the current entry with host/port and waits for edit to resolve', async () => {
  const entry = { id: 'gateway-entry' }
  const { root, route } = await mounted(entry)
  const fake = makeEditor()
  root.provide('configEditor', fake.editor as never)
  let release!: () => void
  fake.setPending(new Promise<void>(resolve => { release = resolve }))

  const out = record()
  const handling = route.handler(request('POST', JSON.stringify({ host: ' 127.0.0.1 ', port: '3082' })), out.res) as Promise<void>
  for (let turn = 0; turn < 10 && fake.calls.length === 0; turn += 1) await new Promise(resolve => setTimeout(resolve, 0))
  assert.equal(fake.calls.length, 1)
  assert.equal(fake.calls[0]!.entry, entry)
  assert.deepEqual(fake.calls[0]!.next, { host: '127.0.0.1', port: 3082, maxOpeningBytes: 1024 })
  assert.equal(out.ended, false, 'must not answer before configEditor.edit settles')

  release()
  await handling
  assert.equal(out.status, 200)
  assert.equal(out.headers['content-type'], 'application/json; charset=utf-8')
  assert.equal(out.headers['cache-control'], 'no-store')
  assert.deepEqual(out.json(), { ok: true, host: '127.0.0.1', port: 3082 })
})

test('invalid host, invalid port, missing fields, malformed JSON and over-sized bodies are rejected before edit', async () => {
  const { root, route } = await mounted()
  const fake = makeEditor()
  root.provide('configEditor', fake.editor as never)

  let out = await post(route, { host: '999.1.1.1', port: '3081' })
  assert.equal(out.status, 400)
  assert.deepEqual(out.json(), { error: 'invalid-host' })

  out = await post(route, { host: '127.0.0.1', port: '0' })
  assert.equal(out.status, 400)
  assert.deepEqual(out.json(), { error: 'invalid-port' })

  out = await post(route, { host: '127.0.0.1' })
  assert.equal(out.status, 400)
  assert.deepEqual(out.json(), { error: 'invalid-body' })

  out = record()
  await route.handler(request('POST', '{not json'), out.res)
  assert.equal(out.status, 400)
  assert.deepEqual(out.json(), { error: 'invalid-body' })

  out = record()
  await route.handler(request('POST', JSON.stringify({ host: '127.0.0.1', port: '3081', pad: 'x'.repeat(5000) })), out.res)
  assert.equal(out.status, 413)
  assert.deepEqual(out.json(), { error: 'body-too-large' })

  assert.equal(fake.calls.length, 0, 'none of the invalid requests may call configEditor.edit')
})

test('only JSON content is accepted and only POST is served', async () => {
  const { root, route } = await mounted()
  const fake = makeEditor()
  root.provide('configEditor', fake.editor as never)

  let out = record()
  await route.handler(request('POST', '{"host":"127.0.0.1","port":"3081"}', 'text/plain'), out.res)
  assert.equal(out.status, 415)
  assert.deepEqual(out.json(), { error: 'unsupported-media-type' })

  out = record()
  await route.handler(request('GET'), out.res)
  assert.equal(out.status, 405)
  assert.equal(out.headers.allow, 'POST')
  assert.equal(out.headers['cache-control'], 'no-store')
  assert.equal(out.body, '')

  out = record()
  await route.handler(request('POST', '{"host":"127.0.0.1","port":"3081"}', 'application/json; charset=utf-8'), out.res)
  assert.equal(out.status, 200)
  assert.equal(fake.calls.length, 1)

  assert.equal(fake.calls.length, 1)
})

test('a missing configEditor is 503 not-editable, and a missing entry is also not-editable without calling edit', async () => {
  const { root, route } = await mounted()
  let out = await post(route, { host: '127.0.0.1', port: '3081' })
  assert.equal(out.status, 503)
  assert.deepEqual(out.json(), { error: 'not-editable' })

  const fake = makeEditor()
  root.provide('configEditor', fake.editor as never)
  ;(root.fiber as unknown as { entry?: unknown }).entry = undefined
  out = await post(route, { host: '127.0.0.1', port: '3081' })
  assert.equal(out.status, 503)
  assert.deepEqual(out.json(), { error: 'not-editable' })
  assert.equal(fake.calls.length, 0)
})

test('a rejected configEditor.edit is 500 save-failed with the reason', async () => {
  const { root, route } = await mounted()
  const fake = makeEditor()
  root.provide('configEditor', fake.editor as never)
  fake.setPending(Promise.reject(new Error('profile overlay is overriding this entry')))

  const out = await post(route, { host: '127.0.0.1', port: '3081' })
  assert.equal(out.status, 500)
  assert.deepEqual(out.json(), {
    error: 'save-failed',
    message: 'profile overlay is overriding this entry',
  })
})

test('the handler still answers after its route is disposed while edit is pending', async () => {
  const { root, fake: web, route } = await mounted()
  const fake = makeEditor()
  root.provide('configEditor', fake.editor as never)
  let release!: () => void
  fake.setPending(new Promise<void>(resolve => { release = resolve }))

  const out = record()
  const handling = route.handler(request('POST', JSON.stringify({ host: '127.0.0.1', port: '3082' })), out.res) as Promise<void>
  for (let turn = 0; turn < 10 && fake.calls.length === 0; turn += 1) await new Promise(resolve => setTimeout(resolve, 0))
  assert.equal(fake.calls.length, 1)
  web.remove(route)
  assert.equal(web.routes.length, 0)

  release()
  await handling
  assert.equal(out.status, 200)
  assert.deepEqual(out.json(), { ok: true, host: '127.0.0.1', port: 3082 })
})

test('the scoped effect disposes the route and a re-run registers the same path again', () => {
  const fake = fakeWebServer()
  let run: ((scope: unknown) => void) | undefined
  const ctx = { inject(_deps: string[], callback: (scope: unknown) => void) { run = callback } }
  registerConfigRoute(ctx as never)
  let cleanup: (() => void) | undefined
  const scope = {
    webServer: fake.server,
    effect(fn: () => () => void) {
      cleanup = fn()
      return cleanup
    },
  }
  run!(scope)
  assert.equal(fake.routes.length, 1)
  assert.ok(cleanup)
  cleanup!()
  assert.equal(fake.routes.length, 0)
  run!(scope)
  assert.equal(fake.routes.length, 1)
  assert.equal(fake.registrations, 2)
})

test('the config route writes only through configEditor, never profile files', () => {
  const source = readFileSync(
    join(dirname(fileURLToPath(import.meta.url)), '../../src/desktop/config-route.ts'),
    'utf8',
  )
  assert.doesNotMatch(source, /node:fs|writeFile|appendFile/)
})
