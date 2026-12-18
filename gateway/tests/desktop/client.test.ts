import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import test from 'node:test'
import { fileURLToPath, pathToFileURL } from 'node:url'

const CLIENT = join(dirname(fileURLToPath(import.meta.url)), '../../client/index.js')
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

async function loadClient(): Promise<{ id: string; factory: (require: (name: string) => unknown) => unknown; slots: Registration[] }> {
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
  }) as { apply(ctx: unknown): void }
  const slots: Registration[] = []
  module.apply({
    slots: {
      inject(_key: string, callback: () => unknown) { callback() },
      register(registration: Record<string, unknown>, component: unknown) {
        slots.push({ registration, component })
      },
    },
  })
  return { id: spec!.id, factory, slots }
}

test('the client module is lazy, needs only react, and registers the same panel id in both slots', async () => {
  const { id, slots } = await loadClient()
  assert.equal(id, 'dsh-mobile-gateway')
  assert.deepEqual(slots.map(slot => slot.registration.name), ['sidebar.panellist', 'main'])
  const sidebar = slots[0]!.registration
  const main = slots[1]!.registration
  assert.equal(sidebar.id, 'dsh-mobile')
  assert.equal(main.key, 'dsh-mobile')
  assert.equal(sidebar.label, 'DSH Mobile')
  assert.equal(sidebar.order, 20)
  assert.equal(typeof slots[0]!.component, 'function')
  assert.equal(typeof slots[1]!.component, 'function')
})

test('the client source has no Node import and is plain browser JS', () => {
  const source = readFileSync(CLIENT, 'utf8')
  assert.doesNotMatch(source, /\bfrom\s+['"]node:/)
  assert.doesNotMatch(source, /\brequire\(\s*['"]node:/)
  assert.doesNotMatch(source, /\bimport\s*\(/)
})
