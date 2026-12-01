import type { Side } from '@ocs-eastern/series/state-types'
import type { BackupFace, BackupUnit } from './unit-backup.ts'
import { unitCatalog } from './unit-catalog.ts'
import type { CatalogKind } from './unit-catalog.ts'

const tables = [
  ['units_inf_div.json', 'land', 'units'],
  ['units_hq.json', 'hq', 'units'],
  ['units_transport.json', 'transport', 'units'],
  ['units_air.json', 'aircraft', 'units'],
  ['units_air_army_hq.json', 'air-army-hq', 'units'],
  ['units_luftflotte_hq.json', 'luftflotte-hq', 'units'],
  ['units_formation.json', 'formation', 'units'],
  ['units_markers.json', 'marker', 'markers'],
] as const

/** Adapt the local TTW catalog to the existing runtime unit shape at the file boundary. */
export async function loadThirdWinterV2Units(readJson: (file: string) => Promise<unknown>) {
  const splitRecords = await Promise.all(tables.map(async ([file, kind, key]) => {
    const document = record(await readJson(file), file)
    const meta = record(document.meta, `${file}: meta`)
    const rows = document[key]
    if (meta.schema !== 'ocs-wargame-db-v2' || meta.game !== 'Third Winter' ||
      !Array.isArray(rows) || rows.length === 0 || meta.count !== rows.length) {
      throw new Error(`无效的第三冬 v2 算子库：${file}（检查版本、作品及 ${key} 条目数）`)
    }
    return { file, kind, rows: rows.map((row: unknown) => readUnit(row, kind, file)) }
  }))
  // README/manifest 约定的主库回退：拆分表没有的名称回退 units.json，不补名也不脑补数值。
  const splitNames = new Set(splitRecords.flatMap(({ rows }) => rows.map(({ name }) => name)))
  const records = [...splitRecords, ...await readMasterFallback(readJson, splitNames)]
  const catalog = unitCatalog(records)
  // 别名族来自 units_manifest.json：通用名指向多个同族条目，解析时交给落位规则/玩家选择。
  let manifest: unknown = null
  try { manifest = await readJson('units_manifest.json') } catch { manifest = null }
  const familyTable = (manifest as { alias_families?: Record<string, unknown> } | null)?.alias_families ?? {}
  for (const [alias, members] of Object.entries(familyTable)) {
    if (!Array.isArray(members)) continue
    const definitions = members.flatMap((name) => typeof name === 'string' ? catalog.aliases.get(name) ?? [] : [])
    if (definitions.length) catalog.aliases.set(alias, definitions.map((item) => ({ ...item, family: alias })))
  }
  return catalog
}

/** units.json 主库只提供身份（名称/编号/兵种/阵营）；缺的印值保持 null，不猜。 */
async function readMasterFallback(
  readJson: (file: string) => Promise<unknown>, splitNames: ReadonlySet<string>,
): Promise<{ kind: CatalogKind; file: string; rows: BackupUnit[] }[]> {
  let document: unknown
  try { document = await readJson('units.json') } catch { return [] }
  if (document === null || typeof document !== 'object' || Array.isArray(document)) return []
  const pieces = (document as { pieces?: unknown }).pieces
  if (!Array.isArray(pieces)) return []
  const byKind = new Map<CatalogKind, BackupUnit[]>()
  const seen = new Set<string>()
  for (const raw of pieces) {
    if (raw === null || typeof raw !== 'object' || Array.isArray(raw)) continue
    const piece = raw as Record<string, unknown>
    const name = typeof piece.name === 'string' ? piece.name.trim() : ''
    if (!name || splitNames.has(name) || seen.has(name)) continue
    seen.add(name)
    const kind = legacyKind(piece)
    const rows = byKind.get(kind) ?? []
    rows.push({ id: '', name, side: legacySide(piece, kind), re: null, faces: { combat: null, move: null }, abilities: [] })
    byKind.set(kind, rows)
  }
  return [...byKind].map(([kind, rows]) => ({ kind, file: 'units.json', rows }))
}

function legacyKind(piece: Record<string, unknown>): CatalogKind {
  const category = typeof piece.category === 'string' ? piece.category : ''
  if (category === 'marker') return 'marker'
  if (category === 'air') return 'aircraft'
  if (category === 'transport') return 'transport'
  if (category === 'hq') return 'hq'
  if (category === 'formation') return 'formation'
  if (category === 'air-army-hq') return 'air-army-hq'
  return 'land'
}

function legacySide(piece: Record<string, unknown>, kind: CatalogKind): Side | null {
  if (kind === 'marker') return null
  const base = String(piece.base_color ?? '').toLowerCase()
  const name = String(piece.name ?? '')
  if (/heer|axis|german|luftwaffe|hung|rum/.test(base) || /^(Ge|Hun|Rum)\b/.test(name)) return 'axis'
  if (/soviet|red|guard/.test(base) || /^Sov\b/.test(name)) return 'soviet'
  return null
}
function readUnit(value: unknown, kind: CatalogKind, file: string): BackupUnit {
  const row = record(value, file)
  if (typeof row.id !== 'string' || (!row.id.trim() && kind !== 'marker') ||
    typeof row.name !== 'string' || !row.name.trim()) {
    throw new Error(`无效的 v2 算子编号或名称：${file}`)
  }
  const label = `${file} · ${row.name}`
  const side = unitSide(row, kind, label)
  const nation = row.nation == null ? '' : typeof row.nation === 'string' ? row.nation.trim() : ''
  if (row.nation != null && !nation) throw new Error(`无效的算子国籍：${label}`)
  const abilities: unknown = row.abilities ?? []
  if (!Array.isArray(abilities) || !abilities.every((value: unknown) => typeof value === 'string')) {
    throw new Error(`无效的算子能力：${label}`)
  }
  const declaredAbilities: string[] = abilities
  const runtimeAbilities = new Set(declaredAbilities)
  if (row.instance_pool === 'alert' || row.alert_pool === true) runtimeAbilities.add('alert_battalion')
  if (kind === 'hq' && row.kessel === true) runtimeAbilities.add('kessel_supply')
  return {
    id: row.id, name: row.name, side, ...(nation ? { nation } : {}), re: numberField(row.RE, `${label} · RE`),
    category: row.combat_category === 'inf' ? 'infantry' : asString(row.combat_category) ?? undefined,
    ...(asString(row.hq_kind) ? { hqKind: asString(row.hq_kind)! } : {}),
    ...(row.rail_only === true ? { railOnly: true } : {}),
    ...(typeof row.rail_cap_RE === 'number' && Number.isFinite(row.rail_cap_RE) ? { railCapRe: row.rail_cap_RE } : {}),
    ...(row.must_be_city === true ? { mustBeCity: true } : {}),
    org: { parentFmt: asString(row.formation), airGroup: asString(row.air_group) },
    abilities: [...runtimeAbilities],
    ...(typeof row.multi_instance === 'boolean' ? { multiInstance: row.multi_instance } : {}),
    ...(typeof row.instance_pool === 'string' ? { instancePool: row.instance_pool } : {}),
    ...(row.organic_truck === true ? { organicTruck: true } : {}),
    faces: {
      combat: readFace(row.front, row.defensiveOnly === true, `${label} · front`),
      move: readFace(row.back, row.defensiveOnly === true, `${label} · back`),
    },
  }
}

function unitSide(row: Record<string, unknown>, kind: CatalogKind, label: string): Side | null {
  if (row.faction === 'AXIS') return 'axis'
  if (row.faction === 'SOV') return 'soviet'
  if (row.faction === null && kind === 'marker') {
    // Allied and Neutral markers have no exclusive owner in the runtime catalog.
    if (row.side === 'Axis') return 'axis'
    if (row.side === 'Soviet') return 'soviet'
    return null
  }
  throw new Error(`无效的算子阵营：${label}`)
}

function readFace(value: unknown, defensiveOnly: boolean, label: string): BackupFace | null {
  if (value == null) return null
  const face = record(value, label)
  const attack = asString(face.A)
  const move = asString(face.MA)
  const stat = (key: string) => numberField(face[key], `${label} · ${key}`)
  return {
    asset: asString(face.file),
    maColor: asString(face.ma_color),
    stats: {
      attack: stat('A'), artRange: stat('AR'),
      move: move === '-' || move === 'rr' ? null : stat('MA'),
      barrage: stat('barrage'), range: stat('range'), aaMod: asString(face.aa_mod),
      dropRange: stat('drop_range'), transport: stat('transport'),
      airCombat: stat('air_combat'), bombing: stat('bombing'),
      defensiveOnly: face.defensive_only === true || defensiveOnly || attack?.startsWith('(') === true,
    },
  }
}

function numberField(raw: unknown, label: string): number | null {
  if (raw == null || raw === '') return null
  if (raw === '1/2') return 0.5
  if (typeof raw === 'string') {
    const value = raw.replace(/^\((.+)\)$/, '$1')
    if (/^\d+(?:\.\d+)?$/.test(value)) return Number(value)
  }
  throw new Error(`无效的算子数值：${label}`)
}

function record(value: unknown, label: string): Record<string, unknown> {
  if (value === null || typeof value !== 'object' || Array.isArray(value)) {
    throw new Error(`无效的 v2 数据对象：${label}`)
  }
  return value as Record<string, unknown>
}

function asString(value: unknown) {
  return typeof value === 'string' && value !== '' ? value : null
}
