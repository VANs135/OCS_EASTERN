// 源库聚落格/可玩格/第聂伯河格边的一致性读取：测试用它独立于生成器从地图库推出集合，
// 再与数据包（bundle.view.mapGraph / 剧本可玩区域）对比。
// 源库会持续人工修正，因此测试锁定的是“数据包与源库一致”，不是固定数字。
import { campaignHexKey } from '../src/import/hex-id.ts'

function canonicalHexMap(rawHexes) {
  const items = Array.isArray(rawHexes) ? rawHexes : rawHexes.items
  const byHex = new Map(items.map((hex) => [campaignHexKey(hex.hex_id), hex]))
  const canonical = new Map()
  for (const [key, hex] of byHex) {
    canonical.set(key, key)
    if (!hex.seam_twin) continue
    const peerKey = campaignHexKey(hex.seam_twin)
    const peer = byHex.get(peerKey)
    if (peer?.seam_twin && campaignHexKey(peer.seam_twin) === key && key !== peerKey &&
      typeof hex.seam_primary === 'boolean' && peer.seam_primary === !hex.seam_primary && !hex.seam_primary) {
      canonical.set(key, peerKey)
    }
  }
  const onMap = new Set([...byHex]
    .filter(([, hex]) => hex.on_map !== false)
    .map(([key]) => canonical.get(key)))
  return { byHex, canonical, onMap }
}

export function sourceOnMapHexes(rawHexes) {
  return canonicalHexMap(rawHexes).onMap
}

export function sourceCitySites(rawHexes) {
  const { byHex, canonical, onMap } = canonicalHexMap(rawHexes)
  const sites = new Map()
  for (const [key, hex] of byHex) {
    if (hex.city_hex !== true || !hex.city_name) continue
    const id = canonical.get(key)
    if (!onMap.has(id)) continue
    const site = sites.get(id) ?? { names: new Set(), levels: new Set() }
    site.names.add(hex.city_name)
    if (hex.city_level) site.levels.add(hex.city_level)
    sites.set(id, site)
  }
  return sites
}

// 第聂伯河格边：按源库 river_class 取记录，接缝双胞胎归并后按无向格边去重。
// 生成器逐边导出 riverName，因此这里锁的是“数据包河名格边集合 = 源库去重后的第聂伯河格边”。
export function sourceDnieperEdges(rawHexes, rawEdges) {
  const { canonical, onMap } = canonicalHexMap(rawHexes)
  const items = Array.isArray(rawEdges) ? rawEdges : rawEdges.items
  const edges = new Set()
  for (const edge of items) {
    if (edge.river_class !== 'dnieper' || edge.hex_a == null || edge.hex_b == null) continue
    const a = canonical.get(campaignHexKey(edge.hex_a))
    const b = canonical.get(campaignHexKey(edge.hex_b))
    if (!a || !b || a === b || !onMap.has(a) || !onMap.has(b)) continue
    edges.add(a < b ? `${a}|${b}` : `${b}|${a}`)
  }
  return edges
}
