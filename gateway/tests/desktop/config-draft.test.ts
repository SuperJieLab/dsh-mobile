import assert from 'node:assert/strict'
import test from 'node:test'

import { parseListenerDraft } from '../../src/desktop/config-draft.ts'

test('accepts an IPv4 literal host and a trimmed port inside 1..65535', () => {
  assert.deepEqual(parseListenerDraft({ host: ' 127.0.0.1 ', port: ' 3081 ' }), {
    ok: true,
    draft: { host: '127.0.0.1', port: 3081 },
  })
  for (const host of ['0.0.0.0', '127.0.0.1', '100.64.1.2', '192.168.1.5']) {
    assert.deepEqual(parseListenerDraft({ host, port: '1' }), {
      ok: true,
      draft: { host, port: 1 },
    })
  }
  assert.deepEqual(parseListenerDraft({ host: '127.0.0.1', port: '65535' }), {
    ok: true,
    draft: { host: '127.0.0.1', port: 65535 },
  })
})

test('rejects anything that is not an IPv4 literal as the host', () => {
  for (const host of ['', '   ', 'localhost', '1.2.3', '999.1.1.1', '1.2.3.4.5', '::1', '1.2.3.4:80', '10.0.0.01']) {
    assert.deepEqual(parseListenerDraft({ host, port: '3081' }), {
      ok: false,
      error: 'invalid-host',
    }, host)
  }
})

test('rejects ports that are not a decimal integer inside 1..65535', () => {
  for (const port of ['0', '65536', '1.5', 'abc', '-1', '+1', '1e3', '', '   ']) {
    assert.deepEqual(parseListenerDraft({ host: '127.0.0.1', port }), {
      ok: false,
      error: 'invalid-port',
    }, port)
  }
})

test('rejects a body that is not an object with string host and port fields', () => {
  for (const input of [null, undefined, [], {}, { host: 1, port: '3081' }, { host: '127.0.0.1' }, { host: '127.0.0.1', port: 3081 }, 'x']) {
    assert.deepEqual(parseListenerDraft(input), {
      ok: false,
      error: 'invalid-body',
    }, JSON.stringify(input))
  }
})
