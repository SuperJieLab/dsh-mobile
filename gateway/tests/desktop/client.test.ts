import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import test from 'node:test'
import { fileURLToPath, pathToFileURL } from 'node:url'

import { STATUS_PATH } from '../../src/desktop/status-route.ts'
import { CONFIG_PATH } from '../../src/desktop/config-route.ts'

const CLIENT = join(dirname(fileURLToPath(import.meta.url)), '../../client/index.js')
const NS = 'dsh-mobile'
let importCounter = 0

interface Registration {
  registration: Record<string, unknown>
  component: unknown
}

function fakeReact() {
  return {
    createElement(type: unknown, props: unknown, ...children: unknown[]) {
      return { type, props, children }
    },
    useState: () => [null, () => {}],
    useRef: (value: unknown) => ({ current: value }),
    useCallback: (fn: unknown) => fn,
    useEffect: () => {},
  }
}

function makeLocaleRuntime() {
  let active = 'zh'
  const registries = new Map<string, Record<string, Record<string, string>>>()
  const registerCalls: Array<{ namespace: string; dictionaries: Record<string, Record<string, string>> }> = []
  const translate = (namespace: string, key: string, vars?: Record<string, unknown>): string => {
    const dictionaries = registries.get(namespace)
    const template = dictionaries?.[active]?.[key] ?? dictionaries?.en?.[key] ?? key
    if (vars === undefined) return template
    return template.replace(/\{(\w+)\}/g, (_match, name: string) => String(vars[name] ?? `{${name}}`))
  }
  const locale = {
    register(namespace: string, dictionaries: Record<string, Record<string, string>>) {
      registries.set(namespace, dictionaries)
      registerCalls.push({ namespace, dictionaries })
      return () => { registries.delete(namespace) }
    },
    bind(namespace: string) {
      return (key: string, vars?: Record<string, unknown>) => translate(namespace, key, vars)
    },
  }
  return {
    locale,
    registerCalls,
    setLocale(next: string) { active = next },
    get active() { return active },
    dictionary(namespace: string, id: string) { return registries.get(namespace)?.[id] },
    t(namespace: string) { return (key: string, vars?: Record<string, unknown>) => translate(namespace, key, vars) },
  }
}

function clientContext(
  slots: Registration[],
  locale: ReturnType<typeof makeLocaleRuntime>,
  effects: Array<() => unknown> = [],
) {
  return {
    locale: locale.locale,
    effect(fn: () => unknown) {
      const cleanup = fn()
      if (typeof cleanup === 'function') effects.push(cleanup as () => unknown)
      return cleanup
    },
    slots: {
      inject(_key: string, callback: () => unknown) { callback() },
      register(registration: Record<string, unknown>, component: unknown) {
        slots.push({ registration, component })
      },
    },
  }
}

async function loadClient(): Promise<{
  id: string
  factory: (require: (name: string) => unknown) => unknown
  inject: unknown
  slots: Registration[]
  locale: ReturnType<typeof makeLocaleRuntime>
  effects: Array<() => unknown>
}> {
  let spec: { id: string; factory: (require: (name: string) => unknown) => unknown } | undefined
  const previous = (globalThis as { window?: unknown }).window
  ;(globalThis as { window?: unknown }).window = {
    __ModuleLoader__: { load(value: typeof spec) { spec = value } },
  }
  try {
    await import(`${pathToFileURL(CLIENT).href}?case=${importCounter += 1}`)
  } finally {
    ;(globalThis as { window?: unknown }).window = previous
  }
  assert.ok(spec, 'client module registered itself with window.__ModuleLoader__')
  const react = fakeReact()
  const factory = spec!.factory
  const module = factory((name: string) => {
    if (name === 'react') return react
    throw new Error(`unexpected require: ${name}`)
  }) as { inject?: unknown; apply(ctx: unknown): void }
  const slots: Registration[] = []
  const locale = makeLocaleRuntime()
  const effects: Array<() => unknown> = []
  module.apply(clientContext(slots, locale, effects))
  return { id: spec!.id, factory, inject: module.inject, slots, locale, effects }
}

test('the client module is lazy, needs only react, and registers the same panel id in both slots', async () => {
  const { id, slots, inject } = await loadClient()
  assert.equal(id, 'dsh-mobile-gateway')
  assert.ok(Array.isArray(inject) && inject.includes('locale'), 'the client injects the locale service')
  assert.deepEqual(slots.map(slot => slot.registration.name), ['sidebar.panellist', 'main'])
  const sidebar = slots[0]!.registration
  const main = slots[1]!.registration
  assert.equal(sidebar.id, 'dsh-mobile')
  assert.equal(main.key, 'dsh-mobile')
  assert.equal(typeof sidebar.label, 'function')
  assert.equal((sidebar.label as () => string)(), 'DSH Mobile')
  assert.equal(sidebar.order, 20)
  assert.equal(main.locale, NS)
  assert.equal(typeof slots[0]!.component, 'function')
  assert.equal(typeof slots[1]!.component, 'function')
})

test('the client registers matching zh/en dictionaries under its locale namespace', async () => {
  const { locale } = await loadClient()
  assert.equal(locale.registerCalls.length, 1)
  const { namespace, dictionaries } = locale.registerCalls[0]!
  assert.equal(namespace, NS)
  assert.ok(dictionaries.zh, 'zh dictionary is registered')
  assert.ok(dictionaries.en, 'en dictionary is registered')
  assert.deepEqual(Object.keys(dictionaries.zh).sort(), Object.keys(dictionaries.en).sort())
  assert.ok(Object.keys(dictionaries.zh).length > 10)
  for (const id of ['zh', 'en']) {
    locale.setLocale(id)
    const t = locale.t(NS)
    for (const key of Object.keys(dictionaries.zh)) {
      assert.notEqual(t(key), key, `${id} missing translated copy for ${key}`)
    }
  }
  locale.setLocale('zh')
})

test('the locale dictionary registration is owned by an effect and can be disposed', async () => {
  const { locale, effects } = await loadClient()
  assert.equal(effects.length, 1)
  assert.ok(locale.dictionary(NS, 'zh'))
  effects[0]!()
  assert.equal(locale.dictionary(NS, 'zh'), undefined)
})

test('the sidebar label is a thunk over the active locale', async () => {
  const { slots, locale } = await loadClient()
  const label = slots[0]!.registration.label as () => string
  assert.equal(label(), 'DSH Mobile')
  const dictionary = locale.dictionary(NS, 'en')
  assert.ok(dictionary)
  dictionary['nav.label'] = 'Mobile (EN)'
  locale.setLocale('en')
  assert.equal(label(), 'Mobile (EN)')
  locale.setLocale('zh')
  assert.equal(label(), 'DSH Mobile')
})

test('the client source has no Node import and is plain browser JS', () => {
  const source = readFileSync(CLIENT, 'utf8')
  assert.doesNotMatch(source, /\bfrom\s+['"]node:/)
  assert.doesNotMatch(source, /\brequire\(\s*['"]node:/)
  assert.doesNotMatch(source, /\bimport\s*\(/)
})

// --- page rendering: a tiny hooks runtime instead of a DOM -------------------

type TestNode = { type: unknown; props: Record<string, unknown>; children: unknown[] }

interface HookSlot {
  kind: 'state' | 'ref' | 'callback' | 'effect'
  value?: unknown
  deps?: readonly unknown[]
  fn?: (...args: never[]) => unknown
  cleanup?: () => void
  ref?: { current: unknown }
  pending?: boolean
}

function isTestNode(value: unknown): value is TestNode {
  return typeof value === 'object' && value !== null && 'type' in value && 'props' in value
}

function textOf(value: unknown): string {
  if (typeof value === 'string' || typeof value === 'number') return String(value)
  if (Array.isArray(value)) return value.map(textOf).join('')
  if (!isTestNode(value)) return ''
  if (typeof value.type === 'function') return textOf((value.type as (props: unknown) => unknown)(value.props))
  return textOf(value.children)
}

function visitNodes(value: unknown, visit: (node: TestNode) => void): void {
  if (Array.isArray(value)) { for (const child of value) visitNodes(child, visit); return }
  if (!isTestNode(value)) return
  visit(value)
  visitNodes(value.children, visit)
}

function findNode(root: unknown, match: (node: TestNode) => boolean): TestNode | undefined {
  let found: TestNode | undefined
  visitNodes(root, node => { if (found === undefined && match(node)) found = node })
  return found
}

function nodeByProp(root: unknown, prop: string, value?: string): TestNode {
  const node = findNode(root, candidate =>
    value === undefined ? prop in candidate.props : candidate.props[prop] === value)
  assert.ok(node, `expected a node with ${prop}${value === undefined ? '' : ` = ${value}`}`)
  return node
}

function makePage(factory: (require: (name: string) => unknown) => unknown) {
  const hooks: HookSlot[] = []
  let cursor = 0
  let dirty = false
  let tree: unknown = null

  const slot = (kind: HookSlot['kind']): HookSlot => {
    const index = cursor
    cursor += 1
    const current = hooks[index]
    if (current === undefined) { const created: HookSlot = { kind }; hooks[index] = created; return created }
    if (current.kind !== kind) throw new Error('hook order changed')
    return current
  }
  const depsChanged = (before: readonly unknown[] | undefined, after: readonly unknown[] | undefined) =>
    before === undefined || after === undefined || before.length !== after.length
      || before.some((value, index) => !Object.is(value, after[index]))

  const React = {
    createElement(type: unknown, props: Record<string, unknown> | null, ...children: unknown[]): TestNode {
      return { type, props: props ?? {}, children }
    },
    useState(initial: unknown) {
      const h = slot('state')
      if (!('value' in h)) h.value = initial
      return [h.value, (next: unknown) => {
        h.value = typeof next === 'function' ? (next as (value: unknown) => unknown)(h.value) : next
        dirty = true
      }]
    },
    useRef(initial: unknown) {
      const h = slot('ref')
      h.ref ??= { current: initial }
      return h.ref
    },
    useCallback(fn: (...args: never[]) => unknown, deps: readonly unknown[]) {
      const h = slot('callback')
      if (h.fn === undefined || depsChanged(h.deps, deps)) { h.fn = fn; h.deps = deps }
      return h.fn
    },
    useEffect(fn: () => void | (() => void), deps: readonly unknown[]) {
      const h = slot('effect')
      if (depsChanged(h.deps, deps)) { h.fn = fn as never; h.deps = deps; h.pending = true }
    },
  }

  const module = factory(name => {
    if (name === 'react') return React
    throw new Error(`unexpected require: ${name}`)
  }) as { apply(ctx: unknown): void }
  const slots: Registration[] = []
  const locale = makeLocaleRuntime()
  module.apply(clientContext(slots, locale))
  const page = slots.find(slot => slot.registration.name === 'main')!.component as (props: unknown) => unknown
  const t = locale.t(NS)

  function render(): void {
    cursor = 0
    tree = page({ t })
    for (const h of hooks) {
      if (h.kind === 'effect' && h.pending && h.fn !== undefined) {
        h.pending = false
        h.cleanup?.()
        h.cleanup = h.fn() as (() => void) | undefined
      }
    }
  }

  return {
    React,
    slots,
    locale,
    get tree() { return tree },
    mount() { render() },
    setLocale(next: string) { locale.setLocale(next); render() },
    async flush() {
      for (let turn = 0; turn < 20; turn += 1) {
        await new Promise(resolve => setTimeout(resolve, 0))
        if (dirty) { dirty = false; render() }
      }
    },
    unmount() {
      for (const h of hooks) { if (h.kind === 'effect') { h.cleanup?.(); h.cleanup = undefined } }
    },
  }
}

function installTimerAndFetch() {
  const previousFetch = globalThis.fetch
  const previousSetInterval = globalThis.setInterval
  const previousClearInterval = globalThis.clearInterval
  const timers = new Map<number, { fn: () => void; delay: number }>()
  const calls: { input: unknown; init: unknown }[] = []
  let fetcher: (input: unknown, init: unknown) => Promise<Response> = async () =>
    new Response('{}', { status: 500 })
  let nextTimer = 1

  globalThis.fetch = (async (input: unknown, init?: unknown) => {
    calls.push({ input, init })
    return await fetcher(input, init)
  }) as typeof fetch
  globalThis.setInterval = ((fn: () => void, delay?: number) => {
    const id = nextTimer
    nextTimer += 1
    timers.set(id, { fn, delay: delay ?? 0 })
    return id as unknown as ReturnType<typeof setInterval>
  }) as typeof setInterval
  globalThis.clearInterval = ((id: ReturnType<typeof setInterval>) => {
    timers.delete(id as unknown as number)
  }) as typeof clearInterval

  return {
    calls,
    timers,
    setFetcher(next: (input: unknown, init: unknown) => Promise<Response>) { fetcher = next },
    restore() {
      globalThis.fetch = previousFetch
      globalThis.setInterval = previousSetInterval
      globalThis.clearInterval = previousClearInterval
    },
  }
}

const listening = {
  version: 2,
  state: 'listening',
  host: '127.0.0.1',
  port: 39884,
  attempts: 1,
  stage: null,
  code: null,
  message: null,
  url: 'http://127.0.0.1:39884',
  appUrls: ['http://127.0.0.1:39884'],
  candidates: [
    { host: '100.64.1.2', kind: 'tailscale' },
    { host: '192.168.1.5', kind: 'lan' },
    { host: '127.0.0.1', kind: 'loopback' },
  ],
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } })
}

test('the page fetches on mount, shows the listening URL, and polls every 2 seconds', async () => {
  const env = installTimerAndFetch()
  const page = makePage((await loadClient()).factory)
  try {
    env.setFetcher(async () => json(listening))
    page.mount()
    await page.flush()

    assert.equal(env.calls.length, 1)
    assert.equal(env.calls[0]!.input, STATUS_PATH, 'the Client fetch path is the server route constant')
    assert.equal((env.calls[0]!.init as { cache?: string }).cache, 'no-store')
    assert.equal((env.calls[0]!.init as { credentials?: string }).credentials, 'same-origin')
    assert.equal(findNode(page.tree, node => node.props['data-dsh-mobile-state'] === 'listening') !== undefined, true)
    assert.match(textOf(page.tree), /正在监听/)
    assert.match(textOf(page.tree), /http:\/\/127\.0\.0\.1:39884/)
    assert.equal(env.timers.size, 1)
    const timer = [...env.timers.values()][0]!
    assert.equal(timer.delay, 2000)

    timer.fn()
    await page.flush()
    assert.equal(env.calls.length, 2, 'the interval actually fetches again')
  } finally {
    page.unmount()
    env.restore()
  }
})

test('503 is a loading window, then the next poll can show the real state', async () => {
  const env = installTimerAndFetch()
  const page = makePage((await loadClient()).factory)
  try {
    env.setFetcher(async () => json({ error: 'starting' }, 503))
    page.mount()
    await page.flush()
    assert.match(textOf(page.tree), /正在等待网关的监听状态/)
    assert.equal(findNode(page.tree, node => 'data-dsh-mobile-state' in node.props), undefined)

    env.setFetcher(async () => json(listening))
    ;[...env.timers.values()][0]!.fn()
    await page.flush()
    assert.match(textOf(page.tree), /正在监听/)
  } finally {
    page.unmount()
    env.restore()
  }
})

test('401 shows a login error and never renders a fake listening status', async () => {
  const env = installTimerAndFetch()
  const page = makePage((await loadClient()).factory)
  try {
    env.setFetcher(async () => new Response('unauthorized', { status: 401 }))
    page.mount()
    await page.flush()
    assert.match(textOf(page.tree), /登录已失效/)
    assert.equal(findNode(page.tree, node => 'data-dsh-mobile-state' in node.props), undefined)
  } finally {
    page.unmount()
    env.restore()
  }
})

test('unconfigured renders the port and the no-host message, with no App URL', async () => {
  const env = installTimerAndFetch()
  const page = makePage((await loadClient()).factory)
  try {
    env.setFetcher(async () => json({
      version: 2,
      state: 'unconfigured',
      host: null,
      port: 39884,
      attempts: 0,
      stage: null,
      code: null,
      message: null,
      url: null,
      appUrls: [],
      candidates: [
        { host: '192.168.1.5', kind: 'lan' },
        { host: '127.0.0.1', kind: 'loopback' },
      ],
    }))
    page.mount()
    await page.flush()
    const text = textOf(page.tree)
    assert.match(text, /尚未配置监听地址/)
    assert.match(text, /没有显式 host/)
    assert.match(text, /39884/)
    assert.doesNotMatch(text, /http:\/\//)
  } finally {
    page.unmount()
    env.restore()
  }
})

test('a manual refresh is ignored while a fetch is in flight, and works once it settles', async () => {
  const env = installTimerAndFetch()
  const page = makePage((await loadClient()).factory)
  try {
    let settle: ((response: Response) => void) | undefined
    env.setFetcher(() => new Promise<Response>(resolve => { settle = resolve }))
    page.mount()
    assert.equal(env.calls.length, 1, 'the mount fetch starts immediately')
    const button = findNode(page.tree, node => node.type === 'button')!
    ;(button.props.onClick as () => void)()
    assert.equal(env.calls.length, 1, 'second refresh is dropped while the first is in flight')
    settle!(json(listening))
    await page.flush()
    ;(findNode(page.tree, node => node.type === 'button')!.props.onClick as () => void)()
    assert.equal(env.calls.length, 2, 'after settling the manual refresh is allowed')
    settle!(json(listening))
  } finally {
    page.unmount()
    env.restore()
  }
})

test('unmount clears the poll timer and aborts the in-flight request', async () => {
  const env = installTimerAndFetch()
  const page = makePage((await loadClient()).factory)
  try {
    let signal: AbortSignal | undefined
    env.setFetcher((_input, init) => new Promise<Response>(() => {
      signal = (init as { signal?: AbortSignal }).signal
    }))
    page.mount()
    assert.equal(env.timers.size, 1)
    assert.equal(signal?.aborted, false)
    page.unmount()
    assert.equal(env.timers.size, 0)
    assert.equal(signal?.aborted, true)
  } finally {
    env.restore()
  }
})

test('0.0.0.0 renders candidate URLs, writes 全部网卡, and never prints an http://0.0.0.0 URL', async () => {
  const env = installTimerAndFetch()
  const page = makePage((await loadClient()).factory)
  try {
    env.setFetcher(async () => json({
      ...listening,
      host: '0.0.0.0',
      url: null,
      appUrls: ['http://100.64.1.2:39884', 'http://192.168.1.5:39884'],
    }))
    page.mount()
    await page.flush()
    const text = textOf(page.tree)
    assert.match(text, /全部网卡/)
    assert.match(text, /http:\/\/100\.64\.1\.2:39884/)
    assert.match(text, /http:\/\/192\.168\.1\.5:39884/)
    assert.doesNotMatch(text, /http:\/\/0\.0\.0\.0/)
  } finally {
    page.unmount()
    env.restore()
  }
})

test('failed-runtime and retrying states show their stage, attempts and reason', async () => {
  const env = installTimerAndFetch()
  const page = makePage((await loadClient()).factory)
  try {
    env.setFetcher(async () => json({
      ...listening,
      state: 'failed',
      stage: 'runtime',
      attempts: 4,
      code: 'ECONNRESET',
      message: 'listener error',
      url: null,
      appUrls: [],
    }))
    page.mount()
    await page.flush()
    let text = textOf(page.tree)
    assert.match(text, /监听失败/)
    assert.match(text, /监听后的运行期错误/)
    assert.match(text, /ECONNRESET/)
    assert.match(text, /已尝试\s*4 次/)

    env.setFetcher(async () => json({
      ...listening,
      state: 'retrying',
      stage: 'bind',
      attempts: 3,
      code: 'EADDRNOTAVAIL',
      message: 'address not available',
      url: null,
      appUrls: [],
    }))
    ;[...env.timers.values()][0]!.fn()
    await page.flush()
    text = textOf(page.tree)
    assert.match(text, /等待地址可用/)
    assert.match(text, /EADDRNOTAVAIL/)
    assert.match(text, /已尝试\s*3 次/)
  } finally {
    page.unmount()
    env.restore()
  }
})

test('the page follows the active locale and renders English after a locale switch', async () => {
  const env = installTimerAndFetch()
  const page = makePage((await loadClient()).factory)
  try {
    env.setFetcher(async (input) => {
      if (input === STATUS_PATH) return json(listening)
      if (input === CONFIG_PATH) return json({ error: 'invalid-host' }, 400)
      throw new Error(`unexpected fetch: ${String(input)}`)
    })
    page.mount()
    await page.flush()
    assert.match(textOf(page.tree), /正在监听/)

    page.setLocale('en')
    const text = textOf(page.tree)
    assert.match(text, /Listening/)
    assert.match(text, /Listen address/)
    assert.match(text, /Refreshes every 2 seconds/)
    assert.match(text, /Listener configuration/)
    assert.match(text, /Address candidates/)
    assert.match(text, /Save/)
    assert.match(text, /Cancel/)
    assert.doesNotMatch(text, /正在监听/)

    ;(nodeByProp(page.tree, 'data-dsh-mobile-host-input').props.onChange as (event: unknown) => void)({
      target: { value: '999.1.1.1' },
    })
    await page.flush()
    ;(nodeByProp(page.tree, 'data-dsh-mobile-save').props.onClick as () => void)()
    await page.flush()
    assert.match(textOf(nodeByProp(page.tree, 'data-dsh-mobile-confirm')), /Saving restarts this plugin/)
    ;(nodeByProp(page.tree, 'data-dsh-mobile-confirm-save').props.onClick as () => void)()
    await page.flush()
    assert.match(textOf(nodeByProp(page.tree, 'data-dsh-mobile-field-error', 'host')), /IPv4 address/)

    page.setLocale('zh')
    assert.match(textOf(page.tree), /正在监听/)
    assert.match(textOf(nodeByProp(page.tree, 'data-dsh-mobile-field-error', 'host')), /监听地址必须是 IPv4 地址/)
  } finally {
    page.unmount()
    env.restore()
  }
})

test('the edit form renders candidates in snapshot order, can pick one, and warns about 0.0.0.0', async () => {
  const env = installTimerAndFetch()
  const page = makePage((await loadClient()).factory)
  const snapshot = {
    ...listening,
    state: 'unconfigured',
    host: null,
    port: 39884,
    attempts: 0,
    stage: null,
    code: null,
    message: null,
    url: null,
    appUrls: [],
    candidates: [
      { host: '100.64.1.2', kind: 'tailscale' },
      { host: '192.168.1.5', kind: 'lan' },
      { host: '127.0.0.1', kind: 'loopback' },
    ],
  }
  try {
    env.setFetcher(async () => json(snapshot))
    page.mount()
    await page.flush()

    const text = textOf(page.tree)
    const tailscale = text.indexOf('Tailscale · 100.64.1.2')
    const lan = text.indexOf('局域网 · 192.168.1.5')
    const loopback = text.indexOf('仅本机 · 127.0.0.1')
    const wildcard = text.indexOf('全部网卡（0.0.0.0）')
    assert.ok(tailscale >= 0 && lan >= 0 && loopback >= 0 && wildcard >= 0, text)
    assert.ok(tailscale < lan && lan < loopback && loopback < wildcard, 'candidates follow snapshot order')

    ;(nodeByProp(page.tree, 'data-dsh-mobile-candidate', '100.64.1.2').props.onClick as () => void)()
    await page.flush()
    assert.equal(nodeByProp(page.tree, 'data-dsh-mobile-host-input').props.value, '100.64.1.2')

    ;(nodeByProp(page.tree, 'data-dsh-mobile-host-input').props.onChange as (event: unknown) => void)({
      target: { value: '10.0.0.9' },
    })
    await page.flush()
    assert.equal(nodeByProp(page.tree, 'data-dsh-mobile-host-input').props.value, '10.0.0.9')

    ;(nodeByProp(page.tree, 'data-dsh-mobile-candidate', '0.0.0.0').props.onClick as () => void)()
    await page.flush()
    assert.equal(nodeByProp(page.tree, 'data-dsh-mobile-host-input').props.value, '0.0.0.0')
    assert.match(textOf(nodeByProp(page.tree, 'data-dsh-mobile-wildcard-warning')), /局域网可见/)
    assert.doesNotMatch(textOf(page.tree), /http:\/\/0\.0\.0\.0/)
  } finally {
    page.unmount()
    env.restore()
  }
})

test('saving requires inline confirmation, posts host/port as JSON to CONFIG_PATH, and refreshes to the new snapshot', async () => {
  const env = installTimerAndFetch()
  const page = makePage((await loadClient()).factory)
  const savedSnapshot = {
    ...listening,
    host: '100.64.1.2',
    url: 'http://100.64.1.2:39884',
    appUrls: ['http://100.64.1.2:39884'],
  }
  let saved = false
  const posts: Array<{ input: unknown; init: unknown }> = []
  try {
    env.setFetcher(async (input, init) => {
      if (input === STATUS_PATH) return json(saved ? savedSnapshot : listening)
      if (input === CONFIG_PATH) {
        posts.push({ input, init })
        saved = true
        return json({ ok: true, host: '100.64.1.2', port: 39884 })
      }
      throw new Error(`unexpected fetch: ${String(input)}`)
    })
    page.mount()
    await page.flush()

    ;(nodeByProp(page.tree, 'data-dsh-mobile-host-input').props.onChange as (event: unknown) => void)({
      target: { value: '100.64.1.2' },
    })
    await page.flush()
    ;(nodeByProp(page.tree, 'data-dsh-mobile-save').props.onClick as () => void)()
    await page.flush()
    assert.equal(posts.length, 0, 'clicking save only opens the inline confirmation')
    assert.match(textOf(nodeByProp(page.tree, 'data-dsh-mobile-confirm')), /重启/)

    ;(nodeByProp(page.tree, 'data-dsh-mobile-confirm-cancel').props.onClick as () => void)()
    await page.flush()
    assert.equal(posts.length, 0, 'cancel closes the confirmation without posting')
    assert.equal(findNode(page.tree, node => 'data-dsh-mobile-confirm' in node.props), undefined)
    ;(nodeByProp(page.tree, 'data-dsh-mobile-save').props.onClick as () => void)()
    await page.flush()

    ;(nodeByProp(page.tree, 'data-dsh-mobile-confirm-save').props.onClick as () => void)()
    await page.flush()
    assert.equal(posts.length, 1)
    assert.equal(posts[0]!.input, CONFIG_PATH)
    const init = posts[0]!.init as { method: string; credentials: string; headers: Record<string, string>; body: string }
    assert.equal(init.method, 'POST')
    assert.equal(init.credentials, 'same-origin')
    assert.equal(init.headers['content-type'], 'application/json')
    assert.deepEqual(JSON.parse(init.body), { host: '100.64.1.2', port: '39884' })

    assert.equal(nodeByProp(page.tree, 'data-dsh-mobile-host-input').props.value, '100.64.1.2')
    assert.match(textOf(page.tree), /http:\/\/100\.64\.1\.2:39884/)
    assert.equal(findNode(page.tree, node => 'data-dsh-mobile-confirm' in node.props), undefined)
  } finally {
    page.unmount()
    env.restore()
  }
})

test('saving disables the form, ignores extra confirm clicks and pauses polling until the save settles', async () => {
  const env = installTimerAndFetch()
  const page = makePage((await loadClient()).factory)
  let resolvePost: ((response: Response) => void) | undefined
  let statusCalls = 0
  let postCalls = 0
  try {
    env.setFetcher((input, init) => {
      if (input === STATUS_PATH) { statusCalls += 1; return Promise.resolve(json(listening)) }
      if (input === CONFIG_PATH) {
        postCalls += 1
        return new Promise<Response>(resolve => { resolvePost = resolve })
      }
      throw new Error(`unexpected fetch: ${String(input)} ${String(init)}`)
    })
    page.mount()
    await page.flush()
    const before = statusCalls
    ;(nodeByProp(page.tree, 'data-dsh-mobile-save').props.onClick as () => void)()
    await page.flush()
    ;(nodeByProp(page.tree, 'data-dsh-mobile-confirm-save').props.onClick as () => void)()
    await page.flush()

    assert.equal(postCalls, 1)
    assert.equal(nodeByProp(page.tree, 'data-dsh-mobile-host-input').props.disabled, true)
    const confirmSave = nodeByProp(page.tree, 'data-dsh-mobile-confirm-save')
    assert.equal(confirmSave.props.disabled, true)
    assert.match(textOf(confirmSave), /保存中/)
    ;(confirmSave.props.onClick as () => void)()
    await page.flush()
    assert.equal(postCalls, 1, 'a repeated confirm click is ignored while saving')

    ;[...env.timers.values()][0]!.fn()
    await page.flush()
    assert.equal(statusCalls, before, 'polling is paused while the save is in flight')

    assert.ok(resolvePost, 'the POST fetch is pending')
    resolvePost!(json({ ok: true, host: '127.0.0.1', port: 39884 }))
    await page.flush()
    assert.ok(statusCalls > before, 'a status refresh follows a successful save')
    assert.equal(nodeByProp(page.tree, 'data-dsh-mobile-host-input').props.disabled, false)
  } finally {
    page.unmount()
    env.restore()
  }
})

test('a poll does not overwrite an edited draft and still refreshes the candidate list', async () => {
  const env = installTimerAndFetch()
  const page = makePage((await loadClient()).factory)
  let current: Record<string, unknown> = listening
  try {
    env.setFetcher(async () => json(current))
    page.mount()
    await page.flush()
    ;(nodeByProp(page.tree, 'data-dsh-mobile-host-input').props.onChange as (event: unknown) => void)({
      target: { value: '10.0.0.9' },
    })
    ;(nodeByProp(page.tree, 'data-dsh-mobile-port-input').props.onChange as (event: unknown) => void)({
      target: { value: '39999' },
    })
    await page.flush()

    current = {
      ...listening,
      host: '192.168.1.5',
      candidates: [
        { host: '192.168.1.5', kind: 'lan' },
        { host: '10.0.0.5', kind: 'lan' },
        { host: '127.0.0.1', kind: 'loopback' },
      ],
    }
    ;[...env.timers.values()][0]!.fn()
    await page.flush()
    assert.equal(nodeByProp(page.tree, 'data-dsh-mobile-host-input').props.value, '10.0.0.9')
    assert.equal(nodeByProp(page.tree, 'data-dsh-mobile-port-input').props.value, '39999')
    assert.ok(findNode(page.tree, node => node.props['data-dsh-mobile-candidate'] === '10.0.0.5'))

    ;(nodeByProp(page.tree, 'data-dsh-mobile-cancel').props.onClick as () => void)()
    await page.flush()
    assert.equal(nodeByProp(page.tree, 'data-dsh-mobile-host-input').props.value, '192.168.1.5')
  } finally {
    page.unmount()
    env.restore()
  }
})

test('save failures show a localized reason and never claim success', async () => {
  const cases: Array<{
    name: string
    response: () => Response | Promise<Response>
    expected: RegExp
    field?: string
  }> = [
    { name: 'invalid host', response: () => json({ error: 'invalid-host' }, 400), expected: /IPv4/, field: 'host' },
    { name: 'invalid port', response: () => json({ error: 'invalid-port' }, 400), expected: /65535/, field: 'port' },
    { name: 'invalid body', response: () => json({ error: 'invalid-body' }, 400), expected: /不完整/ },
    { name: 'body too large', response: () => json({ error: 'body-too-large' }, 413), expected: /过大/ },
    { name: 'unsupported type', response: () => json({ error: 'unsupported-media-type' }, 415), expected: /格式/ },
    { name: 'not editable', response: () => json({ error: 'not-editable' }, 503), expected: /不可编辑/ },
    {
      name: 'save failed',
      response: () => json({ error: 'save-failed', message: 'profile overlay is overriding this entry' }, 500),
      expected: /profile overlay is overriding this entry/,
    },
    { name: 'unauthorized', response: () => new Response('unauthorized', { status: 401 }), expected: /登录已失效/ },
    { name: 'network error', response: () => Promise.reject(new Error('network down')), expected: /保存结果未确认/ },
  ]
  for (const entry of cases) {
    const env = installTimerAndFetch()
    const page = makePage((await loadClient()).factory)
    try {
      env.setFetcher(async (input) => {
        if (input === STATUS_PATH) return json(listening)
        if (input === CONFIG_PATH) return entry.response()
        throw new Error(`unexpected fetch: ${String(input)}`)
      })
      page.mount()
      await page.flush()
      ;(nodeByProp(page.tree, 'data-dsh-mobile-save').props.onClick as () => void)()
      await page.flush()
      ;(nodeByProp(page.tree, 'data-dsh-mobile-confirm-save').props.onClick as () => void)()
      await page.flush()

      const text = textOf(page.tree)
      assert.match(text, entry.expected, entry.name)
      assert.equal(nodeByProp(page.tree, 'data-dsh-mobile-state').props['data-dsh-mobile-state'], 'listening')
      if (entry.field !== undefined) {
        assert.match(textOf(nodeByProp(page.tree, 'data-dsh-mobile-field-error', entry.field)), entry.expected, entry.name)
      }
    } finally {
      page.unmount()
      env.restore()
    }
  }
})

test('a failed refresh shows the error without dropping the last snapshot', async () => {
  const env = installTimerAndFetch()
  const page = makePage((await loadClient()).factory)
  let fail = false
  try {
    env.setFetcher(async () => {
      if (fail) throw new Error('socket hang up')
      return json(listening)
    })
    page.mount()
    await page.flush()
    assert.equal(nodeByProp(page.tree, 'data-dsh-mobile-state').props['data-dsh-mobile-state'], 'listening')
    fail = true
    ;[...env.timers.values()][0]!.fn()
    await page.flush()
    assert.match(textOf(page.tree), /刷新失败：socket hang up/)
    assert.equal(nodeByProp(page.tree, 'data-dsh-mobile-state').props['data-dsh-mobile-state'], 'listening')
  } finally {
    page.unmount()
    env.restore()
  }
})

test('unknown snapshot versions are rejected rather than rendered', async () => {
  for (const snapshot of [
    { ...listening, version: 1 },
    { ...listening, version: 3 },
    (() => { const copy: Record<string, unknown> = { ...listening }; delete copy.version; return copy })(),
  ]) {
    const env = installTimerAndFetch()
    const page = makePage((await loadClient()).factory)
    try {
      env.setFetcher(async () => json(snapshot))
      page.mount()
      await page.flush()
      assert.match(textOf(page.tree), /无法识别的状态响应/)
      assert.equal(findNode(page.tree, node => 'data-dsh-mobile-state' in node.props), undefined)
    } finally {
      page.unmount()
      env.restore()
    }
  }
})

test('client colors use DSH theme tokens rather than raw color literals', () => {
  const source = readFileSync(CLIENT, 'utf8')
  assert.doesNotMatch(source, /#[0-9a-fA-F]{3,8}\b/)
  assert.doesNotMatch(source, /\b(?:rgb|rgba|hsl|hsla)\(/)
  assert.ok((source.match(/var\(--dsw-alias-[a-z0-9-]+\)/g) ?? []).length > 10)
})
