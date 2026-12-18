/**
 * 给 DSH Desktop 的候选地址：只负责把本机接口变成 `http://<ip>:<port>`。
 *
 * 不缓存 `os.networkInterfaces()`：Tailscale 地址会随网络晚到/消失，快照是按每次
 * 请求取的（见 index 的 readSnapshot 闭包）。不启动 `tailscale` 子进程。
 */
import { networkInterfaces } from 'node:os'
import type { ListenerSnapshot, ListenerStatus } from './listener-status.ts'

export type CandidateKind = 'tailscale' | 'lan' | 'loopback'

export interface CandidateHost {
  readonly host: string
  readonly kind: CandidateKind
}

function isUsableCandidate(address: string): boolean {
  const octets = address.split('.').map(Number)
  if (octets.length !== 4 || octets.some(octet => !Number.isInteger(octet) || octet < 0 || octet > 255)) {
    return false
  }
  if (octets[0] === 127 || octets.every(octet => octet === 0)) return false
  if (octets[0] === 169 && octets[1] === 254) return false
  if (octets[0] >= 224) return false
  return true
}

/** Tailscale 的 IPv4 池：100.64.0.0/10。 */
function isTailscaleIPv4(address: string): boolean {
  const octets = address.split('.').map(Number)
  return octets[0] === 100 && (octets[1] ?? 0) >= 64 && (octets[1] ?? 0) <= 127
}

/** 非内部 IPv4 地址；不保证顺序（`appUrlsFor` 会按 Tailscale 优先排）。 */
export function localIPv4Addresses(): string[] {
  const found: string[] = []
  for (const entries of Object.values(networkInterfaces())) {
    for (const entry of entries ?? []) {
      if (entry.family === 'IPv4' && !entry.internal) found.push(entry.address)
    }
  }
  return [...new Set(found)]
}

/**
 * 给 App 的 URL。具体 host 直接给一个；`0.0.0.0` 不能给 App，换成候选地址
 * （去重、剔除回环，Tailscale 池排前）。
 */
export function appUrlsFor(
  host: string,
  port: number,
  localIPv4s: readonly string[] = localIPv4Addresses(),
): string[] {
  if (host !== '0.0.0.0') return [`http://${host}:${port}`]
  const usable = [...new Set(localIPv4s)].filter(isUsableCandidate)
  const sorted = [
    ...usable.filter(isTailscaleIPv4),
    ...usable.filter(address => !isTailscaleIPv4(address)),
  ]
  return sorted.map(address => `http://${address}:${port}`)
}

/**
 * 给配置表单的候选地址：Tailscale 池 → 其它可用非回环 IPv4 → 仅本机。
 * 127.0.0.1 固定作为 loopback 候选出现；不把它当手机地址（appUrls 仍不含它）。
 */
export function candidateHosts(localIPv4s: readonly string[] = localIPv4Addresses()): CandidateHost[] {
  const usable = [...new Set(localIPv4s)].filter(isUsableCandidate)
  const tailscale = usable.filter(isTailscaleIPv4).map(host => ({ host, kind: 'tailscale' as const }))
  const lan = usable.filter(address => !isTailscaleIPv4(address)).map(host => ({ host, kind: 'lan' as const }))
  return [...tailscale, ...lan, { host: '127.0.0.1', kind: 'loopback' }]
}

/**
 * 读一份带新鲜候选地址的快照。`readAddresses` 每个请求重读（默认真的
 * `os.networkInterfaces()`）：0.0.0.0 下 Tailscale 接口晚到/消失，不能缓存上一次的列表。
 */
export function readSnapshotWithAddresses(
  status: ListenerStatus,
  readAddresses: () => readonly string[] = localIPv4Addresses,
): ListenerSnapshot | null {
  const snapshot = status.snapshot()
  if (snapshot === null) return null
  const addresses = readAddresses()
  const appUrls = snapshot.state === 'listening'
    ? appUrlsFor(snapshot.host ?? '', snapshot.port, addresses)
    : []
  return status.snapshot(appUrls, candidateHosts(addresses))
}
