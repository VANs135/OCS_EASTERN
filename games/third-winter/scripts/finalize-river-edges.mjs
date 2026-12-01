#!/usr/bin/env node
// 地图河边封版：把 `river_class_status=auto_pending_visual` 的边落成正式状态，
// 同时保留可再编辑入口（river_overrides.json）与可回滚动作（--rollback）。
//
//   node scripts/finalize-river-edges.mjs <资料根> --check
//   node scripts/finalize-river-edges.mjs <资料根> --apply
//   node scripts/finalize-river-edges.mjs <资料根> --rollback
//
// 只改 `auto_pending_visual` 这一种状态；其它用户裁定状态一律不动。
// 备份、台账、覆盖文件都放在 <资料根>/地图数据库/ 下，不进仓库。
import { copyFile, readFile, writeFile, rm, access } from 'node:fs/promises'
import { join } from 'node:path'

const PENDING = 'auto_pending_visual'
const CONFIRMED = 'confirmed_visual'
const STAMP = new Date().toISOString().slice(0, 10).replace(/-/g, '')

const root = process.argv[2]
if (!root) throw new Error('请提供第三冬资料库目录')
const action = process.argv[3] ?? '--check'
if (!['--check', '--apply', '--rollback'].includes(action)) throw new Error(`未知动作：${action}`)

const dir = join(root, '地图数据库')
const dbPath = join(dir, 'map_edges.json')
const backupPath = join(dir, 'map_edges.json.pre-river-finalize.bak')
const ledgerPath = join(dir, 'river_finalize_ledger.json')
const overridesPath = join(dir, 'river_overrides.json')

const readJson = async (path) => JSON.parse((await readFile(path, 'utf8')).replace(/^\uFEFF/, ''))
const writeJson = async (path, value) => writeFile(path, `${JSON.stringify(value, null, 2)}\n`, 'utf8')
const exists = async (path) => { try { await access(path); return true } catch { return false } }

function statusCounts(items) {
  const counts = {}
  for (const edge of items) counts[edge.river_class_status ?? '(none)'] = (counts[edge.river_class_status ?? '(none)'] ?? 0) + 1
  return counts
}

async function readOverrides() {
  if (!await exists(overridesPath)) return {}
  const raw = await readJson(overridesPath)
  const edges = raw?.edges && typeof raw.edges === 'object' ? raw.edges : raw
  return edges && typeof edges === 'object' && !Array.isArray(edges) ? edges : {}
}

async function check() {
  const db = await readJson(dbPath)
  const counts = statusCounts(db.items)
  const overrides = await readOverrides()
  console.log('map_edges:', db.items.length, 'river_state:', db.meta.river_state)
  console.log('counts:', JSON.stringify(counts))
  console.log('overrides:', Object.keys(overrides).length)
  console.log('ledger:', await exists(ledgerPath) ? 'present' : 'absent',
    'backup:', await exists(backupPath) ? 'present' : 'absent')
}

async function apply() {
  const db = await readJson(dbPath)
  if (!await exists(backupPath)) await copyFile(dbPath, backupPath)
  const edges = []
  for (const edge of db.items) {
    if (edge.river_class_status === PENDING) { edge.river_class_status = CONFIRMED; edges.push(edge.edge_key) }
  }
  // 可再编辑入口：覆盖文件里的每条边在封版后重新应用，允许用户逐边改回或改判。
  const overrides = await readOverrides()
  for (const [edgeKey, status] of Object.entries(overrides)) {
    const edge = db.items.find(({ edge_key }) => edge_key === edgeKey)
    if (edge) edge.river_class_status = String(status)
  }
  const remaining = db.items.filter(({ river_class_status }) => river_class_status === PENDING).length
  const previousMeta = { river_state: db.meta.river_state, river_state_detail: db.meta.river_state_detail ?? null }
  db.meta.river_state = remaining ? 'pending' : 'resolved'
  db.meta.river_state_detail = {
    date: STAMP, state: db.meta.river_state, pending_edges: remaining,
    finalized_edges: edges.length, from: PENDING, to: CONFIRMED, pending_field: `river_class_status=${PENDING}`,
    source: 'scripts/finalize-river-edges.mjs',
    rollback: 'node scripts/finalize-river-edges.mjs <资料根> --rollback',
    overrides: Object.keys(overrides).length,
  }
  await writeJson(ledgerPath, { finalizedAt: new Date().toISOString(), db: '地图数据库/map_edges.json',
    count: edges.length, from: PENDING, to: CONFIRMED, edges, previousMeta })
  await writeJson(dbPath, db)
  console.log(`finalized ${edges.length} edges; pending left ${remaining}; river_state=${db.meta.river_state}`)
}

async function rollback() {
  if (!await exists(ledgerPath)) {
    // 台账丢失时才退回整文件备份；正常回滚按台账逐边撤销，保留用户后续编辑。
    if (await exists(backupPath)) { await copyFile(backupPath, dbPath); console.log('restored map_edges.json from backup') }
    else console.log('nothing to roll back')
    return
  }
  const ledger = await readJson(ledgerPath)
  const db = await readJson(dbPath)
  const target = new Set(ledger.edges)
  let restored = 0
  for (const edge of db.items) {
    if (target.has(edge.edge_key) && edge.river_class_status === CONFIRMED) { edge.river_class_status = PENDING; restored++ }
  }
  db.meta.river_state = ledger.previousMeta?.river_state ?? 'pending'
  if (ledger.previousMeta?.river_state_detail) db.meta.river_state_detail = ledger.previousMeta.river_state_detail
  else delete db.meta.river_state_detail
  await writeJson(dbPath, db)
  await rm(ledgerPath)
  console.log(`rolled back ${restored} edges; river_state=${db.meta.river_state}`)
}

if (action === '--check') await check()
else if (action === '--apply') await apply()
else await rollback()
