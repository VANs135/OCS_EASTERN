// 源库聚落格的一致性读取：测试用它独立于生成器从 map_hexes.json 推出聚落格集合，
// 再与数据包（bundle.view.mapGraph.cities / 开局控制）对比。
// 源库会持续人工修正，因此测试锁定的是“数据包与源库一致”，不是固定的 210/211。
import { campaignHexKey } from '../src/import/hex-id.ts'

export function sourceCitySites(rawHexes) {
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
