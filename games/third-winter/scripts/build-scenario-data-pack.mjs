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

const scenarios = [
  { scenarioId: '02-gotterdammerung', number: 2, turns: 27, panels: ['A', 'B', 'C', 'D'] },
  { scenarioId: '03-red-thunder', number: 3, turns: 6, panels: ['A', 'C'] },
  { scenarioId: '04-mansteins-fire-brigade', number: 4, turns: 9, panels: ['A'] },
  { scenarioId: '05-ii-ss-pz-corps-strike', number: 5, turns: 6, panels: ['A'] },
  { scenarioId: '06-rumanian-finish', number: 6, turns: 6, panels: ['C'] },
  { scenarioId: '07-hubes-pocket', number: 7, turns: 8, panels: ['A'] },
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

async function buildMapSlices(sourceRoot, panels) {
  const hexTable = await readJson(sourceRoot, '地图数据库/map_hexes.json')
  const edgeTable = await readJson(sourceRoot, '地图数据库/map_edges.json')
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
  const mapSlices = await buildMapSlices(sourceRoot, panels)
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
      'map_hexes.deferred_fields.supply_source：supply_sources.json 未建，补给源不在本包',
      'map_hexes.deferred_fields.entry_letter：entry_hexes.json 未建，入场格字母不在本包',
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

    const missingObjectives = requiredObjectiveKeys.filter((key) => sourceObjectives[key] === undefined)
    const gaps = [...oob.data.gaps, ...terrainGaps.map((gap) => `地形：${gap}`)]
    if (missingObjectives.length) gaps.push(`胜利条件缺字段：${missingObjectives.join('、')}`)

    const relativeFiles = {
      setup: `${scenario.scenarioId}/setup.json`,
      reinforcements: `${scenario.scenarioId}/reinforcements.json`,
      objectives: `${scenario.scenarioId}/objectives.json`,
      terrain: `${scenario.scenarioId}/terrain.json`,
      oob: `${scenario.scenarioId}/oob.json`,
    }
    files.set(relativeFiles.setup, setupText)
    files.set(relativeFiles.reinforcements, reinforcementsText)
    files.set(relativeFiles.objectives, objectivesText)
    files.set(relativeFiles.terrain, terrainText)
    files.set(relativeFiles.oob, oobText)

    const contents = { setup: setupText, reinforcements: reinforcementsText, objectives: objectivesText, terrain: terrainText, oob: oobText }
    const fingerprint = sha(['setup', 'reinforcements', 'objectives', 'terrain', 'oob'].map((key) => `${key}\n${contents[key]}`).join('\n'))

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
