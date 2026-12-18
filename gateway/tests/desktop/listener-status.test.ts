import assert from 'node:assert/strict'
import test from 'node:test'

import { appUrlsFor, candidateHosts, readSnapshotWithAddresses } from '../../src/desktop/addresses.ts'
import { ListenerStatus, normalizeHost, type ListenerSnapshot } from '../../src/desktop/listener-status.ts'

function errno(code: string | undefined, message = 'boom'): NodeJS.ErrnoException {
  const error = new Error(message) as NodeJS.ErrnoException
  if (code !== undefined) error.code = code
  return error
}

function plain(snapshot: ListenerSnapshot | null): Record<string, unknown> {
  assert.notEqual(snapshot, null)
  return { ...snapshot } as unknown as Record<string, unknown>
}

test('a host-less status is unconfigured with the whole field contract', () => {
  const status = new ListenerStatus(undefined, 3081)
  assert.deepEqual(plain(status.snapshot()), {
    version: 2,
    state: 'unconfigured',
    host: null,
    port: 3081,
    attempts: 0,
    stage: null,
    code: null,
    message: null,
    url: null,
    appUrls: [],
    candidates: [],
  })
})

test('normalizeHost only accepts a non-blank string', () => {
  assert.equal(normalizeHost(' 100.64.1.2 '), '100.64.1.2')
  for (const value of [undefined, null, '', '   ', 42, {}]) {
    assert.equal(normalizeHost(value), undefined)
  }
})

test('a configured host has no S2 state until the first callback', () => {
  const status = new ListenerStatus('127.0.0.1', 3081)
  assert.equal(status.snapshot(), null, 'a null observation is not a fifth state')

  status.onListening(1)
  assert.deepEqual(plain(status.snapshot(['http://127.0.0.1:3081'])), {
    version: 2,
    state: 'listening',
    host: '127.0.0.1',
    port: 3081,
    attempts: 1,
    stage: null,
    code: null,
    message: null,
    url: 'http://127.0.0.1:3081',
    appUrls: ['http://127.0.0.1:3081'],
    candidates: [],
  })
})

test('onRetry carries the code, message and attempt count', () => {
  const status = new ListenerStatus('100.64.1.2', 3081)
  status.onRetry(errno('EADDRNOTAVAIL', 'address not available'), 3)
  assert.deepEqual(plain(status.snapshot()), {
    version: 2,
    state: 'retrying',
    host: '100.64.1.2',
    port: 3081,
    attempts: 3,
    stage: 'bind',
    code: 'EADDRNOTAVAIL',
    message: 'address not available',
    url: null,
    appUrls: [],
    candidates: [],
  })
})

test('onListening clears the previous failure and uses the callback attempt count', () => {
  const status = new ListenerStatus('127.0.0.1', 3081)
  status.onRetry(errno('EADDRNOTAVAIL'), 3)
  status.onListening(4)
  const snapshot = status.snapshot()
  assert.equal(snapshot?.state, 'listening')
  assert.equal(snapshot?.attempts, 4)
  assert.equal(snapshot?.code, null)
  assert.equal(snapshot?.message, null)
  assert.equal(snapshot?.stage, null)
})

test('all failure entrypoints normalize an absent code and empty message', () => {
  for (const path of ['retry', 'giveUp', 'runtime'] as const) {
    const status = new ListenerStatus('127.0.0.1', 3081)
    if (path === 'runtime') status.onListening(1)
    if (path === 'retry') status.onRetry(errno(undefined, ''), 2)
    if (path === 'giveUp') status.onGiveUp(errno(undefined, ''), 2)
    if (path === 'runtime') status.onFailureAfterListening(errno(undefined, ''))
    const snapshot = status.snapshot()
    assert.equal(snapshot?.state, path === 'retry' ? 'retrying' : 'failed')
    assert.equal(snapshot?.stage, path === 'retry' ? 'bind' : path === 'giveUp' ? 'bind' : 'runtime')
    assert.equal(snapshot?.code, 'UNKNOWN')
    assert.equal(typeof snapshot?.message, 'string')
    assert.notEqual(snapshot?.message, '')
  }
})

test('runtime failure keeps the last attempt count and drops the URL', () => {
  const status = new ListenerStatus('127.0.0.1', 3081)
  status.onListening(4)
  status.onFailureAfterListening(errno('ECONNRESET', 'listener error'))
  const snapshot = status.snapshot()
  assert.equal(snapshot?.state, 'failed')
  assert.equal(snapshot?.stage, 'runtime')
  assert.equal(snapshot?.attempts, 4)
  assert.equal(snapshot?.url, null)
  assert.deepEqual(snapshot?.appUrls, [])
})

test('give up is a failed bind with the callback attempts', () => {
  const status = new ListenerStatus('127.0.0.1', 3081)
  status.onGiveUp(errno('EACCES'), 2)
  const snapshot = status.snapshot()
  assert.equal(snapshot?.state, 'failed')
  assert.equal(snapshot?.stage, 'bind')
  assert.equal(snapshot?.attempts, 2)
  assert.equal(snapshot?.code, 'EACCES')
})

test('0.0.0.0 never gets a URL; candidate URLs sort tailnet first and skip loopback', () => {
  assert.deepEqual(appUrlsFor('0.0.0.0', 3081, [
    '192.168.1.5',
    '127.0.0.1',
    '100.64.1.2',
    '100.100.1.2',
    '100.127.255.254',
    '100.128.0.1',
    '100.64.1.2',
  ]), [
    'http://100.64.1.2:3081',
    'http://100.100.1.2:3081',
    'http://100.127.255.254:3081',
    'http://192.168.1.5:3081',
    'http://100.128.0.1:3081',
  ])
  assert.deepEqual(appUrlsFor('0.0.0.0', 3081, []), [])
  assert.deepEqual(appUrlsFor('0.0.0.0', 3081, ['127.0.0.1']), [])
})

test('a concrete host gets exactly its own URL, not the candidate list', () => {
  assert.deepEqual(appUrlsFor('100.64.1.2', 3081, ['10.0.0.2']), ['http://100.64.1.2:3081'])
})

test('0.0.0.0 app URLs omit link-local, multicast and broadcast addresses', () => {
  assert.deepEqual(appUrlsFor('0.0.0.0', 3081, [
    '169.254.1.9',
    '224.0.0.1',
    '255.255.255.255',
    '192.168.1.5',
  ]), ['http://192.168.1.5:3081'])
})

test('candidate hosts order tailscale, lan, loopback and drop unusable IPv4', () => {
  assert.deepEqual(candidateHosts([
    '192.168.1.5',
    '127.0.0.1',
    '100.64.1.2',
    '169.254.1.9',
    '224.0.0.1',
    '255.255.255.255',
    '100.128.0.1',
    '100.64.1.2',
    '0.0.0.0',
  ]), [
    { host: '100.64.1.2', kind: 'tailscale' },
    { host: '192.168.1.5', kind: 'lan' },
    { host: '100.128.0.1', kind: 'lan' },
    { host: '127.0.0.1', kind: 'loopback' },
  ])
  assert.deepEqual(candidateHosts([]), [{ host: '127.0.0.1', kind: 'loopback' }])
  assert.deepEqual(candidateHosts(['127.0.0.1']), [{ host: '127.0.0.1', kind: 'loopback' }])
})

test('snapshot returns a fresh object and does not keep a caller-owned appUrls array', () => {
  const status = new ListenerStatus('0.0.0.0', 3081)
  status.onListening(1)
  const urls = ['http://192.168.1.5:3081']
  const first = status.snapshot(urls)
  urls.push('http://10.0.0.2:3081')
  assert.deepEqual(first?.appUrls, ['http://192.168.1.5:3081'])
  assert.notEqual(first, status.snapshot([]))
})

test('each snapshot read re-reads the interface list for a wildcard host', () => {
  const status = new ListenerStatus('0.0.0.0', 3081)
  status.onListening(1)
  let addresses = ['192.168.1.5']
  const first = readSnapshotWithAddresses(status, () => addresses)
  assert.deepEqual(first?.appUrls, ['http://192.168.1.5:3081'])
  assert.deepEqual(first?.candidates, [
    { host: '192.168.1.5', kind: 'lan' },
    { host: '127.0.0.1', kind: 'loopback' },
  ])

  addresses = ['100.64.1.2', '192.168.1.5']
  const second = readSnapshotWithAddresses(status, () => addresses)
  assert.deepEqual(second?.appUrls, ['http://100.64.1.2:3081', 'http://192.168.1.5:3081'])
  assert.deepEqual(second?.candidates, [
    { host: '100.64.1.2', kind: 'tailscale' },
    { host: '192.168.1.5', kind: 'lan' },
    { host: '127.0.0.1', kind: 'loopback' },
  ])
})

test('readSnapshotWithAddresses carries candidates for non-listening states too', () => {
  const status = new ListenerStatus(undefined, 3081)
  const snapshot = readSnapshotWithAddresses(status, () => ['192.168.1.5'])
  assert.equal(snapshot?.version, 2)
  assert.equal(snapshot?.state, 'unconfigured')
  assert.deepEqual(snapshot?.candidates, [
    { host: '192.168.1.5', kind: 'lan' },
    { host: '127.0.0.1', kind: 'loopback' },
  ])

  const retrying = new ListenerStatus('100.64.1.2', 3081)
  retrying.onRetry(errno('EADDRNOTAVAIL'), 2)
  assert.deepEqual(readSnapshotWithAddresses(retrying, () => ['100.64.1.2'])?.candidates, [
    { host: '100.64.1.2', kind: 'tailscale' },
    { host: '127.0.0.1', kind: 'loopback' },
  ])

  const failedBind = new ListenerStatus('127.0.0.1', 3081)
  failedBind.onGiveUp(errno('EACCES'), 2)
  const failedBindSnapshot = readSnapshotWithAddresses(failedBind, () => ['192.168.1.5'])
  assert.equal(failedBindSnapshot?.version, 2)
  assert.equal(failedBindSnapshot?.state, 'failed')
  assert.deepEqual(failedBindSnapshot?.candidates, [
    { host: '192.168.1.5', kind: 'lan' },
    { host: '127.0.0.1', kind: 'loopback' },
  ])

  const failedRuntime = new ListenerStatus('127.0.0.1', 3081)
  failedRuntime.onListening(1)
  failedRuntime.onFailureAfterListening(errno('ECONNRESET', 'listener error'))
  const failedRuntimeSnapshot = readSnapshotWithAddresses(failedRuntime, () => ['192.168.1.5'])
  assert.equal(failedRuntimeSnapshot?.version, 2)
  assert.equal(failedRuntimeSnapshot?.state, 'failed')
  assert.deepEqual(failedRuntimeSnapshot?.candidates, [
    { host: '192.168.1.5', kind: 'lan' },
    { host: '127.0.0.1', kind: 'loopback' },
  ])
})
