import type { Side } from '@ocs-eastern/series/state-types'
import type { BackupUnit } from './unit-backup.ts'
import type { Definition } from './unit-catalog.ts'

export type CampaignAliases = ReadonlyMap<string, readonly Definition<BackupUnit>[]>
export type CampaignReferenceIssue = 'ambiguous' | 'wrong-side' | 'missing'

export function resolveCampaignReference(aliases: CampaignAliases, ref: string, side: Side):
  { definition: Definition<BackupUnit> } | { family: readonly Definition<BackupUnit>[] } | { issue: CampaignReferenceIssue } {
  const definitions = aliases.get(ref) ?? []
  const friendly = definitions.filter(({ kind, source }) => source.side === side || (kind === 'marker' && source.side === null))
  // 别名族：成员多于一个且未指明具体编号时，返回候选集给落位规则/玩家选择，不随机取一个。
  if (definitions.length > 1 && definitions.every(({ family }) => family)) {
    return friendly.length === 1 ? { definition: friendly[0]! } : { family: friendly.length ? friendly : definitions }
  }
  if (friendly.length === 1) return { definition: friendly[0]! }
  return { issue: friendly.length > 1 ? 'ambiguous' : definitions.length ? 'wrong-side' : 'missing' }
}
