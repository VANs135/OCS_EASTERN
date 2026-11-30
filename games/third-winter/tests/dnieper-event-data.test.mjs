import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { mkdtemp, readFile, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { after, before, test } from 'node:test'

const GAME = dirname(dirname(fileURLToPath(import.meta.url)))
const GENERATOR = join(GAME, 'scripts', 'godot-dnieper-opening-data.mjs')
const ROOT = 'D:/war game/OCS各作数据库/OCS第三个冬天'

let scratch = ''
let bundle = null

before(async () => {
  scratch = await mkdtemp(join(tmpdir(), 'ttw-01-event-data-'))
  const output = join(scratch, '01-opening-data.json')
  execFileSync(process.execPath, ['--experimental-strip-types', GENERATOR, ROOT, output], {
    cwd: GAME, stdio: 'pipe', timeout: 240000,
  })
  bundle = JSON.parse(await readFile(output, 'utf8'))
})

after(async () => {
  if (scratch) await rm(scratch, { recursive: true, force: true })
})

test('01 map graph carries printed city names instead of empty strings', () => {
  const cities = bundle.view.mapGraph.cities
  assert.equal(Object.keys(cities).length, 210)
  assert.equal(cities['A1.30'].name, 'Lvov')
  assert.equal(cities['B4.24'].name, 'Kiev')
  assert.equal(cities['C55.4'].name, 'Odessa')
  for (const [hex, city] of Object.entries(cities)) {
    assert.equal(typeof city.name, 'string', `${hex} city name is a string`)
    assert.notEqual(city.name, '', `${hex} city name is printed`)
    assert.ok(typeof city.level === 'string' && city.level !== '', `${hex} city level`)
  }
})

test('01 map graph keeps the printed Dnieper identity and a derived downstream endpoint', () => {
  const edges = bundle.view.mapGraph.edges
  const named = Object.entries(edges).filter(([, edge]) => edge.riverName === 'dnieper')
  assert.ok(named.length >= 150, `Dnieper edges: ${named.length}`)
  for (const [key, edge] of named) {
    const [a, b] = key.split('|')
    if (edge.riverFlow === 'estuary') continue
    assert.ok(edge.riverDownstreamHex === a || edge.riverDownstreamHex === b,
      `${key} downstream endpoint belongs to the edge`)
    assert.ok(String(edge.riverFlowBasis).startsWith('derived:map-graph-distance-to-estuary'),
      `${key} flow basis`)
  }
  assert.ok(named.some(([, edge]) => edge.riverFlow === 'estuary'), 'estuary edges are explicit')
  assert.equal(edges['D43.24|D43.25'].riverName, 'dnieper',
    'Dnepropetrovsk is the event C-24/25 upstream anchor')
  assert.ok(bundle.campaign.gaps.some((gap) => gap.code === 'dnestr-river-identity'),
    'Dnestr identity has no map-database source and is registered as a gap')
})

test('01 catalog contains the two unreferenced event units', () => {
  const definitions = Object.values(bundle.view.catalog.definitions)
  const b25 = definitions.find((definition) => definition.name === 'Sov B-25')
  const mountain = definitions.find((definition) => definition.name === 'Ge 1 Mtn Div')
  assert.ok(b25, 'B-25 definition for event C-35')
  assert.equal(b25.kind, 'aircraft')
  assert.ok(mountain, '1st Mountain Division definition for event R-15')
  assert.equal(mountain.kind, 'land')
  assert.equal(mountain.re, 3)
})
