#!/usr/bin/env node
// 从外部资料根抽取 02–07 剧本数据，生成仓库内 JSON 数据包。
// 只搬运与索引数据，不写规则/场景 TS，不补原文没有的字段；缺口登记在 manifest 与各剧本 gaps 中。
import { createHash } from 'node:crypto'
import { mkdir, readFile, writeFile } from 'node:fs/promises'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const scriptDir = dirname(fileURLToPath(import.meta.url))
const workRoot = resolve(scriptDir, '..')
const outputRoot = resolve(workRoot, 'data', 'scenario-pack')
const defaultSourceRoot = 'D:/war game/OCS各作数据库/OCS第三个冬天'
const projectMapRoot = resolve(workRoot, 'godot', 'data', 'map')

const scenarios = [
  { scenarioId: '02-gotterdammerung', number: 2, turns: 27, panels: ['A', 'B', 'C', 'D'], rule: 'TTW S02 pp.12–22', start: '1944-01-26' },
  { scenarioId: '03-red-thunder', number: 3, turns: 6, panels: ['A', 'C'], rule: 'TTW S03 pp.23–33', start: '1944-04-08' },
  { scenarioId: '04-mansteins-fire-brigade', number: 4, turns: 9, panels: ['A'], rule: 'TTW S04 pp.34–37', start: '1943-12-26' },
  { scenarioId: '05-ii-ss-pz-corps-strike', number: 5, turns: 6, panels: ['A'], rule: 'TTW S05 pp.38–43', start: '1944-04-08' },
  { scenarioId: '06-rumanian-finish', number: 6, turns: 6, panels: ['C'], rule: 'TTW S06 pp.44–49', start: '1944-04-08' },
  { scenarioId: '07-hubes-pocket', number: 7, turns: 8, panels: ['A'], rule: 'TTW S07 pp.50–53', start: '1944-03-22' },
]

const unitTables = [
  ['units_inf_div.json', 'units'],
  ['units_hq.json', 'units'],
  ['units_formation.json', 'units'],
  ['units_transport.json', 'units'],
  ['units_air.json', 'units'],
  ['units_air_army_hq.json', 'units'],
  ['units_luftflotte_hq.json', 'units'],
  ['units_markers.json', 'markers'],
]

const requiredSetupMeta = ['id', 'title', 'first_turn', 'last_turn', 'turns', 'first_player', 'setup_order', 'maps']
const requiredSetupKeys = ['meta', 'units', 'markers', 'air', 'pools', 'dead_pile', 'random_draws', 'unresolved', 'totals', 'notes']
const requiredObjectiveKeys = ['scenario', 'title', 'type', 'vp', 'terminal', 'vpSources']

function usage() {
  return `用法：node scripts/build-scenario-data-pack.mjs [--source <资料根>] [--out <输出目录>] [--check]

默认资料根：${defaultSourceRoot}
默认输出：games/third-winter/data/scenario-pack
--check  不写盘，逐文件比对已入库的数据包，发现陈旧即失败。`
}

function parseArgs(argv) {
  const args = { sourceRoot: defaultSourceRoot, outRoot: outputRoot, check: false }
  for (let index = 0; index < argv.length; index += 1) {
    const arg = argv[index]
    if (arg === '--check') args.check = true
    else if (arg === '--source') args.sourceRoot = resolve(argv[++index] ?? '')
    else if (arg === '--out') args.outRoot = resolve(argv[++index] ?? '')
    else if (arg === '--help' || arg === '-h') { console.log(usage()); process.exit(0) }
    else throw new Error(`未知参数：${arg}\n${usage()}`)
  }
  return args
}

const sha = (text) => 'sha256:' + createHash('sha256').update(text).digest('hex').slice(0, 16)

async function readJson(root, relativePath) {
  return JSON.parse(await readFile(join(root, relativePath), 'utf8'))
}

// 递归去掉 null / undefined / 空串 / 空数组 / false，保留 0 与有内容的字符串。
function prune(value) {
  if (Array.isArray(value)) {
    const list = value.map(prune).filter((item) => item !== undefined)
    return list.length ? list : undefined
  }
  if (value && typeof value === 'object') {
    const out = {}
    for (const [key, item] of Object.entries(value)) {
      const next = prune(item)
      if (next !== undefined) out[key] = next
    }
    return Object.keys(out).length ? out : undefined
  }
  if (value === null || value === undefined || value === '' || value === false) return undefined
  return value
}

function sortedObject(entries) {
  const out = {}
  for (const key of [...entries.keys()].sort()) out[key] = entries.get(key)
  return out
}

function normalizeImage(name) {
  return name ? String(name).replace(/B(\.[a-zA-Z]+)$/, '$1') : ''
}

function frontImage(definition) {
  const front = definition.front && typeof definition.front === 'object' ? definition.front.file : undefined
  return normalizeImage(front ?? definition.image ?? definition.back ?? '')
}

function mergeCandidates(candidates) {
  // 同一印刷算子可能同时出现在主库与拆分库：同 id 或同正图视为同一枚，保留拆分库（rich）版本。
  const parent = candidates.map((_, index) => index)
  const find = (index) => {
    let root = index
    while (parent[root] !== root) root = parent[root]
    while (parent[index] !== index) { const next = parent[index]; parent[index] = root; index = next }
    return root
  }
  const union = (left, right) => {
    const rootLeft = find(left)
    const rootRight = find(right)
    if (rootLeft !== rootRight) parent[rootRight] = rootLeft
  }
  const byId = new Map()
  const byImage = new Map()
  candidates.forEach((candidate, index) => {
    const { definition } = candidate
    if (definition.id) {
      const key = String(definition.id)
      if (byId.has(key)) union(byId.get(key), index)
      else byId.set(key, index)
    }
    const image = frontImage(definition)
    if (image) {
      if (byImage.has(image)) union(byImage.get(image), index)
      else byImage.set(image, index)
    }
  })
  const groups = new Map()
  candidates.forEach((candidate, index) => {
    const root = find(index)
    const group = groups.get(root) ?? []
    group.push(candidate)
    groups.set(root, group)
  })
  return [...groups.values()].map((group) => (group.find((candidate) => candidate.rich) ?? group[0]).definition)
}

async function buildDefinitionIndex(sourceRoot) {
  const candidatesByName = new Map()
  const add = (definition, rich) => {
    if (!definition.name) return
    const list = candidatesByName.get(definition.name) ?? []
    list.push({ definition, rich })
    candidatesByName.set(definition.name, list)
  }
  for (const [file, key] of unitTables) {
    const table = await readJson(sourceRoot, `data/${file}`)
    for (const definition of table[key]) add(definition, true)
  }
  const master = await readJson(sourceRoot, 'data/units.json')
  for (const definition of master.pieces) add(definition, false)
  const byName = new Map()
  for (const [name, candidates] of candidatesByName) byName.set(name, mergeCandidates(candidates))
  return byName
}

function compactFace(face) {
  if (!face || typeof face !== 'object') return undefined
  return prune({
    file: face.file,
    A: face.A,
    AR: face.AR,
    MA: face.MA,
    ma_color: face.ma_color,
    barrage: face.barrage,
    range: face.range,
    air_combat: face.air_combat,
    bombing: face.bombing,
    transport: face.transport,
    note: face.note,
  })
}

function compactDefinition(definition) {
  return prune({
    id: definition.id || null,
    name: definition.name,
    type: definition.type,
    nation: definition.nation,
    number: definition.number,
    RE: definition.RE,
    category: definition.category ?? definition.combat_category,
    combat_category: definition.combat_category,
    base_color: definition.base_color,
    side: definition.side,
    name_zh: definition.name_zh,
    front: compactFace(definition.front),
    back: compactFace(definition.back),
    ooa: definition.ooa,
    abilities: definition.abilities,
    parent_unit: definition.parent_unit,
    formation: definition.formation,
    formation_level: definition.formation_level,
    formation_id: definition.formation_id,
    is_formation_unit: definition.is_formation_unit,
    alert_pool: definition.alert_pool,
    multi_instance: definition.multi_instance,
    instance_pool: definition.instance_pool,
    carry_sp: definition.carry_sp,
    capacity: definition.capacity,
    command_radius: definition.command_radius,
    kessel: definition.kessel,
    defensiveOnly: definition.defensiveOnly,
    note: definition.note,
  })
}

function collectRefs(setup, reinforcements) {
  const refs = new Map()
  const use = (ref, source) => {
    if (typeof ref !== 'string') throw new Error(`ref 不是字符串：${JSON.stringify(ref)}`)
    const entry = refs.get(ref) ?? { uses: 0, sources: new Set() }
    entry.uses += 1
    entry.sources.add(source)
    refs.set(ref, entry)
  }
  for (const unit of setup.units ?? []) use(unit.ref, 'setup.units')
  for (const marker of setup.markers ?? []) use(marker.ref, 'setup.markers')
  for (const air of setup.air ?? []) use(air.ref, 'setup.air')
  for (const [pool, entries] of Object.entries(setup.pools ?? {})) {
    for (const entry of entries) {
      // 补给池按 SP/吨数记，不带 ref；只解析有算子名的池条目。
      if (typeof entry.ref === 'string') use(entry.ref, `setup.pools.${pool}`)
    }
  }
  for (const entry of setup.dead_pile ?? []) use(entry.ref, 'setup.dead_pile')
  for (const group of reinforcements) for (const entry of group.entries ?? []) use(entry.ref, `reinforcements.turn${group.turn}`)
  return refs
}

async function buildOob(sourceRoot, scenario, setup, reinforcements, definitionIndex) {
  const refs = collectRefs(setup, reinforcements)
  const definitions = new Map()
  const outputRefs = new Map()
  const unresolved = []
  const ambiguous = []
  for (const ref of [...refs.keys()].sort()) {
    const usage = refs.get(ref)
    const candidates = definitionIndex.get(ref) ?? []
    if (candidates.length === 1) {
      const definition = candidates[0]
      let definitionId = definition.id ? String(definition.id) : `name:${definition.name}`
      const compact = compactDefinition(definition)
      if (definitions.has(definitionId) && definitions.get(definitionId).name !== compact.name) definitionId = `${definitionId}~${definition.name}`
      definitions.set(definitionId, compact)
      outputRefs.set(ref, {
        definitionId,
        uses: usage.uses,
        sources: [...usage.sources].sort(),
      })
    } else {
      const reason = candidates.length > 1 ? 'ambiguous-definition' : 'not-in-unit-db'
      if (candidates.length > 1) ambiguous.push(`${ref}（${candidates.length} 个候选）`)
      else unresolved.push(ref)
      outputRefs.set(ref, {
        definitionId: null,
        uses: usage.uses,
        sources: [...usage.sources].sort(),
        reason,
      })
    }
  }
  const formations = await readJson(sourceRoot, 'data/formation_groups.json')
  const usedFormations = formations.groups
    .filter((group) => (group.members ?? []).some((member) => refs.has(member)))
    .sort((a, b) => String(a.id).localeCompare(String(b.id)))
    .map((group) => prune(group))

  const gaps = []
  if (unresolved.length) gaps.push(`${unresolved.length} 个 ref 未在算子库找到定义：${unresolved.join('、')}`)
  if (ambiguous.length) gaps.push(`${ambiguous.length} 个 ref 在算子库有多个候选且无别名：${ambiguous.join('、')}`)
  const missingMeta = requiredSetupMeta.filter((key) => setup.meta?.[key] === undefined)
  if (missingMeta.length) gaps.push(`初设 meta 缺字段：${missingMeta.join('、')}`)
  const missingSetup = requiredSetupKeys.filter((key) => setup[key] === undefined)
  if (missingSetup.length) gaps.push(`初设缺顶层字段：${missingSetup.join('、')}`)
  if ((setup.unresolved ?? []).length) gaps.push(`初设自带 unresolved ${setup.unresolved.length} 条`)

  const resolvedRefs = outputRefs.size - unresolved.length - ambiguous.length
  return {
    data: {
      schema: 'ttw-scenario-oob-v1',
      scenarioId: scenario.scenarioId,
      counts: {
        refs: refs.size,
        resolvedRefs,
        unresolvedRefs: unresolved.length + ambiguous.length,
        definitions: definitions.size,
        formations: usedFormations.length,
      },
      refs: sortedObject(outputRefs),
      definitions: sortedObject(definitions),
      formations: usedFormations,
      gaps,
    },
    counts: {
      oobDefinitions: definitions.size,
      oobResolvedRefs: resolvedRefs,
      oobUnresolvedRefs: unresolved.length + ambiguous.length,
      oobFormations: usedFormations.length,
    },
  }
}

function compactHex(hex) {
  return prune({
    hex_id: hex.hex_id,
    col: hex.col,
    row: hex.row,
    terrain: hex.terrain,
    movement_terrain: hex.movement_terrain,
    terrains_present: hex.terrains_present,
    state: hex.state === 'full' ? undefined : hex.state,
    cut_edges: hex.cut_edges,
    city_hex: hex.city_hex,
    city_level: hex.city_level,
    city_name: hex.city_name,
    printed_facility: hex.printed_facility,
    seam_dup_of: hex.seam_dup_of,
  })
}

function hasEdgeFeature(edge) {
  return Boolean(edge.road_present || edge.rail_present || edge.edge_terrain !== 'none' || edge.lake_edge || edge.bridge || edge.blocked_kind)
}

function compactEdge(edge) {
  return prune({
    edge_key: edge.edge_key,
    hex_a: edge.hex_a,
    hex_b: edge.hex_b,
    dir_a: edge.dir_a,
    road_present: edge.road_present,
    road_subclass: edge.road_subclass,
    rail_present: edge.rail_present,
    rail_class: edge.rail_class,
    edge_terrain: edge.edge_terrain === 'none' ? undefined : edge.edge_terrain,
    river_class: edge.river_class,
    river_pending: edge.river_pending,
    lake_edge: edge.lake_edge,
    bridge: edge.bridge,
    blocked_kind: edge.blocked_kind,
  })
}

// TTW SR §2.1a / §3.1a 的基线图缘。只列规则原文点名的边；
// 日期换手与剧本专属额外格在 supply-sources.json 的 transfers / 显式来源中表达。
const RULE_2_1A_EDGES = { A: ['north', 'west'], C: ['west', 'south'], D: ['south'] }
const RULE_3_1A_EDGES = { B: ['east', 'north'], D: ['east'] }

function hexParts(printed) {
  const match = /^([A-D])(\d{1,3})\.(\d{1,2})$/.exec(printed)
  if (!match) return undefined
  return { panel: match[1], col: Number(match[2]), row: Number(match[3]) }
}

function compareHex(left, right) {
  const a = hexParts(left)
  const b = hexParts(right)
  if (!a || !b) return String(left).localeCompare(String(right))
  return a.panel.localeCompare(b.panel) || a.col - b.col || a.row - b.row
}

function normalizeHex(printed) {
  const parts = hexParts(printed)
  if (!parts) return undefined
  return `${parts.panel}${parts.col}.${String(parts.row).padStart(2, '0')}`
}

function parseHexes(text) {
  const seen = new Set()
  for (const match of String(text).matchAll(/\b([A-D]\d{1,3}\.\d{1,2})\b/g)) {
    const hex = normalizeHex(match[1])
    if (hex) seen.add(hex)
  }
  return [...seen].sort(compareHex)
}

function detectPanels(text) {
  const panels = new Set()
  for (const match of String(text).matchAll(/Map\s*([A-D])/gi)) panels.add(match[1].toUpperCase())
  for (const match of String(text).matchAll(/([A-D])\s*图/g)) panels.add(match[1].toUpperCase())
  return [...panels].sort()
}

function detectEdges(text) {
  const edges = []
  if (/东(缘|图缘)/.test(text)) edges.push('east')
  if (/西(缘|图缘)/.test(text)) edges.push('west')
  if (/南(缘|图缘)/.test(text)) edges.push('south')
  if (/北(缘|图缘)/.test(text)) edges.push('north')
  return edges
}

function panelBounds(hexTable) {
  const bounds = new Map()
  for (const hex of hexTable.items) {
    const current = bounds.get(hex.panel) ?? { minCol: Infinity, maxCol: -Infinity, minRow: Infinity, maxRow: -Infinity }
    current.minCol = Math.min(current.minCol, hex.col)
    current.maxCol = Math.max(current.maxCol, hex.col)
    current.minRow = Math.min(current.minRow, hex.row)
    current.maxRow = Math.max(current.maxRow, hex.row)
    bounds.set(hex.panel, current)
  }
  return bounds
}

function edgeHexes(edges, hexTable, bounds, scenarioPanels, panel, edge) {
  const limit = bounds.get(panel)
  if (!limit) return []
  const target = edge === 'east' ? limit.maxCol : edge === 'west' ? limit.minCol : edge === 'north' ? limit.maxRow : limit.minRow
  const panelSet = new Set(scenarioPanels)
  const seen = new Set()
  for (const item of edges.items) {
    const parts = hexParts(item.hex_a)
    if (!parts || parts.panel !== panel) continue
    if ((edge === 'east' || edge === 'west' ? parts.col : parts.row) !== target) continue
    if (!item.road_present && !item.rail_present) continue
    const outside = !item.hex_b || !panelSet.has(item.hex_b[0])
    if (!outside) continue
    seen.add(item.hex_a)
  }
  return [...seen].sort(compareHex)
}

function ruleEdgeSources(rule, panels, key, hexTable, bounds, edgeTable, scenarioPanels) {
  const sources = []
  const gaps = []
  for (const panel of panels) {
    const panelEdges = key[panel] ?? []
    if (!panelEdges.length) {
      gaps.push(`${rule} 未给 ${panel} 图图缘；不臆造`)
      continue
    }
    sources.push({
      kind: 'map-edge',
      rule,
      panel,
      edges: panelEdges,
      derivedFrom: '地图数据库/map_edges.json 边界/接缝路铁边',
      hexes: [...new Set(panelEdges.flatMap((edge) => edgeHexes(edgeTable, hexTable, bounds, scenarioPanels, panel, edge)))].sort(compareHex),
    })
  }
  return { sources, gaps }
}

function buildSupplySide(side, raw, scenario, mapTables) {
  const gaps = []
  const sources = []
  if (typeof raw !== 'string' || !raw.trim()) {
    gaps.push('原始库无 supply_sources 字段；按 2.1a 的基线图缘待补')
    return { side, raw: null, status: 'missing', rule: scenario.rule, sources, hexes: [], gaps }
  }
  const text = raw.trim()
  const hexes = parseHexes(text)
  if (hexes.length) sources.push({ kind: 'explicit', rule: scenario.rule, hexes })
  const panels = detectPanels(text)
  const effectivePanels = panels.length ? panels : scenario.panels
  if (/2\.1a/.test(text)) {
    const derived = ruleEdgeSources('TTW SR §2.1a', effectivePanels, RULE_2_1A_EDGES, mapTables.hexTable, mapTables.bounds, mapTables.edgeTable, scenario.panels)
    sources.push(...derived.sources)
    gaps.push(...derived.gaps)
  } else if (/3\.1a/.test(text)) {
    const derived = ruleEdgeSources('TTW SR §3.1a', effectivePanels, RULE_3_1A_EDGES, mapTables.hexTable, mapTables.bounds, mapTables.edgeTable, scenario.panels)
    sources.push(...derived.sources)
    gaps.push(...derived.gaps)
  } else {
    const edgeNames = detectEdges(text)
    if (edgeNames.length) {
      for (const panel of effectivePanels) {
        sources.push({
          kind: 'map-edge',
          rule: scenario.rule,
          panel,
          edges: edgeNames,
          derivedFrom: '地图数据库/map_edges.json 边界/接缝路铁边',
          hexes: [...new Set(edgeNames.flatMap((edge) => edgeHexes(mapTables.edgeTable, mapTables.hexTable, mapTables.bounds, scenario.panels, panel, edge)))].sort(compareHex),
        })
      }
      if (!panels.length) gaps.push(`原文未点名图幅，按剧本 ${scenario.panels.join(',')} 图派生`)
    }
  }
  if (scenario.number === 7 && side === 'soviet') {
    gaps.push('“前线以东”条件未数据化；东/北缘源未按前线裁剪')
  }
  for (const source of sources) if (!source.hexes.length) gaps.push(`${source.kind} 来源派生 0 格`)
  const allHexes = [...new Set(sources.flatMap((source) => source.hexes))].sort(compareHex)
  return {
    side,
    raw: text,
    status: sources.length ? 'parsed' : 'missing',
    rule: scenario.rule,
    sources,
    hexes: allHexes,
    gaps,
  }
}

function unionHexes(...lists) {
  return [...new Set(lists.flat())].sort(compareHex)
}

function applyTransfers(baseline, transfers, throughDate) {
  const sides = { axis: new Set(baseline.axis), soviet: new Set(baseline.soviet) }
  for (const transfer of [...transfers].sort((a, b) => a.date.localeCompare(b.date))) {
    if (transfer.date > throughDate) continue
    for (const hex of transfer.hexes) {
      sides[transfer.from].delete(hex)
      sides[transfer.to].add(hex)
    }
  }
  return { axis: [...sides.axis].sort(compareHex), soviet: [...sides.soviet].sort(compareHex) }
}

async function buildSupplySources(sourceRoot, scenariosList, mapTables) {
  const db = await readJson(sourceRoot, 'TTBDATA NEW/ttw_scenarios_db.json')
  const out = new Map()
  for (const scenario of scenariosList) {
    const record = db[`scenario_${scenario.number}`] ?? {}
    let supplyInitial
    let supplyTransfers
    const sides = {
      axis: buildSupplySide('axis', record.axis_setup?.supply_sources, scenario, mapTables),
      soviet: buildSupplySide('soviet', record.soviet_setup?.supply_sources, scenario, mapTables),
    }
    if (scenario.number === 3 && sides.soviet.status === 'missing') {
      // TTW S03 pp.23–33：仅用 A、C 两图；苏军补给源为任何道路或铁路进入两图东缘的格。
      const raw = (record.special_rules ?? []).find((line) => typeof line === 'string' && line.includes('东缘')) ?? record.general_info?.maps
      const sources = ['A', 'C'].map((panel) => ({
        kind: 'map-edge',
        rule: scenario.rule,
        panel,
        edges: ['east'],
        derivedFrom: '地图数据库/map_edges.json 边界/接缝路铁边',
        hexes: edgeHexes(mapTables.edgeTable, mapTables.hexTable, mapTables.bounds, scenario.panels, panel, 'east'),
      }))
      sides.soviet = {
        side: 'soviet',
        raw,
        status: 'parsed',
        rule: scenario.rule,
        sources,
        hexes: [...new Set(sources.flatMap((source) => source.hexes))].sort(compareHex),
        gaps: ['逐格清单由 map_edges 派生；剧本原文只给东缘规则'],
      }
    }
    if (scenario.number === 2) {
      // TTW SR §2.1a / §3.1a：02 使用 A–D 全图；按图缘生成基线，再按规则日期换手。
      const mapEdge = (rule, panel, edges) => ({
        kind: 'map-edge',
        rule,
        panel,
        edges,
        derivedFrom: '地图数据库/map_edges.json 边界/接缝路铁边',
        hexes: unionHexes(...edges.map((edge) => edgeHexes(mapTables.edgeTable, mapTables.hexTable, mapTables.bounds, scenario.panels, panel, edge))),
      })
      const axisSources = [
        mapEdge('TTW SR §2.1a', 'A', ['north', 'west']),
        mapEdge('TTW SR §2.1a', 'C', ['west', 'south']),
        mapEdge('TTW SR §2.1a', 'D', ['south']),
        { kind: 'explicit', rule: 'TTW SR §2.1a', hexes: ['A50.34'] },
      ]
      const sovietSources = [
        mapEdge('TTW SR §3.1a', 'B', ['east', 'north']),
        mapEdge('TTW SR §3.1a', 'D', ['east']),
      ]
      const axisBaseline = unionHexes(...axisSources.map((source) => source.hexes))
      const sovietBaseline = unionHexes(...sovietSources.map((source) => source.hexes))
      const dSouth = axisSources[2].hexes
      const transfers = [
        { date: '1943-10-08', from: 'axis', to: 'soviet', rule: 'TTW SR §3.1a', hexes: ['B2.35'] },
        { date: '1944-01-01', from: 'axis', to: 'soviet', rule: 'TTW SR §2.1a/§3.1a', hexes: ['A50.34', 'A50.35'] },
        { date: '1944-01-08', from: 'axis', to: 'soviet', rule: 'TTW SR §2.1a/§3.1a', hexes: dSouth },
        { date: '1944-02-05', from: 'axis', to: 'soviet', rule: 'TTW SR §2.1a/§3.1a', hexes: ['A25.35', 'A38.35', 'A42.35'] },
      ]
      const initial = applyTransfers({ axis: axisBaseline, soviet: sovietBaseline }, transfers, scenario.start)
      sides.axis = {
        side: 'axis',
        raw: null,
        status: 'parsed',
        rule: 'TTW SR §2.1a',
        sources: axisSources,
        hexes: axisBaseline,
        gaps: ['原始库无结构化字段；按 2.1a 图缘生成'],
      }
      sides.soviet = {
        side: 'soviet',
        raw: null,
        status: 'parsed',
        rule: 'TTW SR §3.1a',
        sources: sovietSources,
        hexes: sovietBaseline,
        gaps: ['原始库无结构化字段；按 3.1a 图缘生成'],
      }
      sides.axis.gaps.push('2.1a “A25.35 及其以东道路格” 只落 3.1a 点名的 A25.35/A38.35/A42.35；其余东侧道路格未逐格列明')
      supplyInitial = initial
      supplyTransfers = transfers
    }
    const gaps = [
      ...sides.axis.gaps.map((gap) => `${scenario.number} 轴心：${gap}`),
      ...sides.soviet.gaps.map((gap) => `${scenario.number} 苏军：${gap}`),
    ]
    out.set(scenario.number, {
      schema: 'ttw-scenario-supply-sources-v1',
      scenarioId: scenario.scenarioId,
      number: scenario.number,
      source: 'TTBDATA NEW/ttw_scenarios_db.json scenario_N.axis_setup/soviet_setup.supply_sources',
      rule: scenario.rule,
      panels: scenario.panels,
      start: scenario.start,
      sides,
      ...(supplyInitial ? { initial: supplyInitial } : {}),
      ...(supplyTransfers ? { transfers: supplyTransfers } : {}),
      gaps,
    })
  }
  return out
}

async function buildMapSlices(hexTable, edgeTable, panels) {
  const slices = new Map()
  for (const panel of panels) {
    const hexes = hexTable.items.filter((hex) => hex.panel === panel).map(compactHex)
    const allEdges = edgeTable.items.filter((edge) => edge.hex_a[0] === panel)
    const edges = allEdges.filter(hasEdgeFeature).map(compactEdge)
    const counts = {
      hexes: hexes.length,
      edges: allEdges.length,
      featureEdges: edges.length,
      openEdges: allEdges.length - edges.length,
    }
    const pendingRiver = allEdges.filter((edge) => edge.river_class_status === 'auto_pending_visual').length
    const data = {
      schema: 'ttw-map-slice-v1',
      panel,
      source: '地图数据库/map_hexes.json + 地图数据库/map_edges.json',
      defaults: {
        hex_state: 'full',
        edge: '未列入 edges 的格边均为无路、无轨、无河湖、无桥；道路/铁路/河流/湖泊/桥只出现在 edges 中',
      },
      counts,
      hexes,
      edges,
    }
    slices.set(panel, { data, counts, pendingRiver })
  }
  return slices
}

async function renderPack(sourceRoot) {
  const definitionIndex = await buildDefinitionIndex(sourceRoot)
  const panels = [...new Set(scenarios.flatMap((scenario) => scenario.panels))].sort()
  const hexTable = await readJson(projectMapRoot, '地图数据库', 'map_hexes.json')
  const edgeTable = await readJson(projectMapRoot, '地图数据库', 'map_edges.json')
  const mapTables = { hexTable, edgeTable, bounds: panelBounds(hexTable) }
  const mapSlices = await buildMapSlices(hexTable, edgeTable, panels)
  const supplySources = await buildSupplySources(sourceRoot, scenarios, mapTables)
  const files = new Map()
  const mapEntries = []
  const mapFingerprints = {}
  for (const [panel, slice] of mapSlices) {
    const text = JSON.stringify(slice.data, null, 2) + '\n'
    files.set(`maps/${panel}.json`, text)
    const fingerprint = sha(text)
    mapFingerprints[panel] = fingerprint
    mapEntries.push(prune({ panel, path: `maps/${panel}.json`, ...slice.counts, fingerprint }))
  }

  const manifestScenarios = []
  const totalHexes = hexTable.items.length
  const countField = (key) => hexTable.items.filter((hex) => Object.prototype.hasOwnProperty.call(hex, key)).length
  const countNull = (key) => hexTable.items.filter((hex) => hex[key] == null).length
  for (const scenario of scenarios) {
    const scenarioDir = `scenarios/${scenario.scenarioId}`
    const sourceSetup = await readJson(sourceRoot, `${scenarioDir}/setup.json`)
    const sourceReinforcements = await readJson(sourceRoot, `${scenarioDir}/reinforcements.json`)
    const sourceObjectives = await readJson(sourceRoot, `${scenarioDir}/objectives.json`)

    if (sourceSetup.meta?.id !== scenario.number) throw new Error(`${scenario.scenarioId} setup.meta.id=${sourceSetup.meta?.id}，期望 ${scenario.number}`)
    if (sourceSetup.meta?.turns !== scenario.turns) throw new Error(`${scenario.scenarioId} setup.meta.turns=${sourceSetup.meta?.turns}，期望 ${scenario.turns}`)
    const placedPanels = [...new Set([...(sourceSetup.units ?? []), ...(sourceSetup.markers ?? [])].filter((piece) => piece.at).map((piece) => piece.at.map))].sort()
    if (JSON.stringify(placedPanels) !== JSON.stringify([...scenario.panels].sort())) {
      throw new Error(`${scenario.scenarioId} 落位地图 ${placedPanels.join(',')} 与声明 ${scenario.panels.join(',')} 不一致`)
    }
    const usedSides = [...new Set([
      ...(sourceSetup.units ?? []).map((unit) => unit.side),
      ...(sourceSetup.markers ?? []).map((marker) => marker.side),
      sourceSetup.meta?.first_player,
      sourceSetup.meta?.setup_order,
    ].filter(Boolean))].sort()
    if (usedSides.join(',') !== 'axis,soviet') throw new Error(`${scenario.scenarioId} 双方阵营异常：${usedSides.join(',')}`)

    const pan = (data) => JSON.stringify(data, null, 2) + '\n'
    const setupText = pan(sourceSetup)
    const reinforcementsText = pan(sourceReinforcements)
    const objectivesText = pan(sourceObjectives)

    const terrainGaps = [
      `map_hexes.meta.fields 不含 supply_source；items.supply_source 字段 ${countField('supply_source')}/${totalHexes} 条存在、${countNull('supply_source')} 条为 null；未建 supply_sources.json`,
      `map_hexes.meta.fields 不含 entry_letter；items.entry_letter 字段 ${countField('entry_letter')}/${totalHexes} 条存在、${countNull('entry_letter')} 条为 null；未建 entry_hexes.json`,
    ]
    const pendingRiver = scenario.panels.reduce((sum, panel) => sum + mapSlices.get(panel).pendingRiver, 0)
    if (pendingRiver) terrainGaps.push(`map_edges.river_class_status=auto_pending_visual 共 ${pendingRiver} 条，河流走向未目检`)
    const slices = scenario.panels.map((panel) => {
      const slice = mapSlices.get(panel)
      return prune({
        panel,
        path: `../maps/${panel}.json`,
        hexes: slice.counts.hexes,
        edges: slice.counts.edges,
        featureEdges: slice.counts.featureEdges,
        fingerprint: mapFingerprints[panel],
      })
    })
    const terrainCounts = {
      panels: scenario.panels.length,
      hexes: scenario.panels.reduce((sum, panel) => sum + mapSlices.get(panel).counts.hexes, 0),
      edges: scenario.panels.reduce((sum, panel) => sum + mapSlices.get(panel).counts.edges, 0),
      featureEdges: scenario.panels.reduce((sum, panel) => sum + mapSlices.get(panel).counts.featureEdges, 0),
    }
    const terrainText = pan(prune({
      schema: 'ttw-scenario-terrain-v1',
      scenarioId: scenario.scenarioId,
      number: scenario.number,
      panels: scenario.panels,
      mapsText: sourceSetup.meta?.maps,
      slices,
      counts: terrainCounts,
      gaps: terrainGaps,
    }))

    const oob = await buildOob(sourceRoot, scenario, sourceSetup, sourceReinforcements, definitionIndex)
    const oobText = pan(oob.data)
    const supply = supplySources.get(scenario.number)
    const supplyText = pan(supply)

    const missingObjectives = requiredObjectiveKeys.filter((key) => sourceObjectives[key] === undefined)
    const gaps = [...oob.data.gaps, ...supply.gaps.map((gap) => `补给源：${gap}`), ...terrainGaps.map((gap) => `地形：${gap}`)]
    if (missingObjectives.length) gaps.push(`胜利条件缺字段：${missingObjectives.join('、')}`)

    const relativeFiles = {
      setup: `${scenario.scenarioId}/setup.json`,
      reinforcements: `${scenario.scenarioId}/reinforcements.json`,
      objectives: `${scenario.scenarioId}/objectives.json`,
      terrain: `${scenario.scenarioId}/terrain.json`,
      oob: `${scenario.scenarioId}/oob.json`,
      supplySources: `${scenario.scenarioId}/supply-sources.json`,
    }
    files.set(relativeFiles.setup, setupText)
    files.set(relativeFiles.reinforcements, reinforcementsText)
    files.set(relativeFiles.objectives, objectivesText)
    files.set(relativeFiles.terrain, terrainText)
    files.set(relativeFiles.oob, oobText)
    files.set(relativeFiles.supplySources, supplyText)

    const contents = { setup: setupText, reinforcements: reinforcementsText, objectives: objectivesText, terrain: terrainText, oob: oobText, supplySources: supplyText }
    const fingerprint = sha(['setup', 'reinforcements', 'objectives', 'terrain', 'oob', 'supplySources'].map((key) => `${key}\n${contents[key]}`).join('\n'))

    manifestScenarios.push(prune({
      scenarioId: scenario.scenarioId,
      number: scenario.number,
      title: sourceSetup.meta?.title,
      turns: scenario.turns,
      firstTurn: sourceSetup.meta?.first_turn,
      lastTurn: sourceSetup.meta?.last_turn,
      sides: usedSides,
      firstPlayer: sourceSetup.meta?.first_player,
      setupOrder: sourceSetup.meta?.setup_order,
      panels: scenario.panels,
      counts: {
        setupUnits: (sourceSetup.units ?? []).length,
        setupMarkers: (sourceSetup.markers ?? []).length,
        setupAir: (sourceSetup.air ?? []).length,
        setupPools: Object.keys(sourceSetup.pools ?? {}).length,
        setupDeadPile: (sourceSetup.dead_pile ?? []).length,
        setupRandomDraws: (sourceSetup.random_draws ?? []).length,
        reinforcementGroups: sourceReinforcements.length,
        reinforcementEntries: sourceReinforcements.reduce((sum, group) => sum + (group.entries ?? []).length, 0),
        ...oob.counts,
        terrainHexes: terrainCounts.hexes,
        terrainFeatureEdges: terrainCounts.featureEdges,
      },
      files: relativeFiles,
      fingerprint,
      gaps,
    }))
  }

  const scenarioFingerprints = manifestScenarios.map((entry) => `${entry.scenarioId}:${entry.fingerprint}`).join('\n')
  const mapFingerprintLines = Object.keys(mapFingerprints).sort().map((panel) => `${panel}:${mapFingerprints[panel]}`).join('\n')
  const manifest = prune({
    schema: 'ttw-scenario-data-pack-v1',
    workId: 'third-winter',
    source: {
      scenarioRoot: 'scenarios',
      mapRoot: '地图数据库',
      unitRoot: 'data',
      date: '2026-11-30',
    },
    scenarioIds: scenarios.map((scenario) => scenario.scenarioId),
    scenarios: manifestScenarios,
    maps: mapEntries,
    packFingerprint: sha(`${scenarioFingerprints}\n${mapFingerprintLines}`),
  })
  files.set('manifest.json', JSON.stringify(manifest, null, 2) + '\n')
  return files
}

async function writePack(outRoot, files) {
  for (const [relativePath, text] of files) {
    const target = join(outRoot, relativePath)
    await mkdir(dirname(target), { recursive: true })
    await writeFile(target, text)
  }
}

async function checkPack(outRoot, files) {
  const stale = []
  for (const [relativePath, text] of files) {
    const target = join(outRoot, relativePath)
    let existing
    try {
      existing = await readFile(target, 'utf8')
    } catch {
      stale.push(`${relativePath}（缺失）`)
      continue
    }
    if (existing !== text) stale.push(relativePath)
  }
  if (stale.length) {
    console.error(`数据包与生成器不一致，共 ${stale.length} 个文件：`)
    for (const path of stale.slice(0, 20)) console.error(`  - ${path}`)
    process.exit(1)
  }
  console.log(`数据包为最新：${files.size} 个文件。`)
}

const args = parseArgs(process.argv.slice(2))
const files = await renderPack(args.sourceRoot)
if (args.check) await checkPack(args.outRoot, files)
else {
  await writePack(args.outRoot, files)
  console.log(`已生成 ${files.size} 个文件 → ${args.outRoot}`)
}
