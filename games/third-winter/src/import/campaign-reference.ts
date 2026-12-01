import type { Side } from '@ocs-eastern/series/state-types'
import type { BackupUnit } from './unit-backup.ts'
import type { Definition } from './unit-catalog.ts'

export type CampaignAliases = ReadonlyMap<string, readonly Definition<BackupUnit>[]>
export type CampaignReferenceIssue = 'ambiguous' | 'wrong-side' | 'missing'

// 通用名族里，带阵营前缀的条目是规范名（如 `Axis Truck`）。编内卡车（organic_truck）
// 属于某个编队的 TO&E 运输点，不是通用运输点；通用名解析只在非编内成员里选，
// 绝不落到编内条目上。
const CANONICAL_PREFIX: Record<Side, string> = { axis: 'Axis ', soviet: 'Sov ' }

export function resolveCampaignReference(aliases: CampaignAliases, ref: string, side: Side):
  { definition: Definition<BackupUnit> } | { family: readonly Definition<BackupUnit>[] } | { issue: CampaignReferenceIssue } {
  const definitions = aliases.get(ref) ?? []
  const friendly = definitions.filter(({ kind, source }) => source.side === side || (kind === 'marker' && source.side === null))
  // 别名族：成员多于一个且未指明具体编号时，返回候选集给落位规则/玩家选择，不随机取一个。
  if (definitions.length > 1 && definitions.every(({ family }) => family)) {
    const generic = friendly.filter(({ source }) => source.organicTruck !== true)
    const canonical = generic.filter(({ source }) => source.name.startsWith(CANONICAL_PREFIX[side]))
    if (canonical.length === 1) return { definition: canonical[0]! }
    if (generic.length === 1) return { definition: generic[0]! }
    if (generic.length > 1) return { family: generic }
    return { issue: friendly.length ? 'missing' : 'wrong-side' }
  }
  if (friendly.length === 1) return { definition: friendly[0]! }
  return { issue: friendly.length > 1 ? 'ambiguous' : definitions.length ? 'wrong-side' : 'missing' }
}
