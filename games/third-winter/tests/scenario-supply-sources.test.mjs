import test from 'node:test'
import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'

const packRoot = new URL('../data/scenario-pack/', import.meta.url)

async function readJson(relative) {
  return JSON.parse(await readFile(new URL(relative, packRoot), 'utf8'))
}

function hexesOf(side) {
  return side.sources.flatMap((source) => source.hexes ?? [])
}

test('04–07 剧本补给源入库且保留来源', async () => {
  const manifest = await readJson('manifest.json')
  for (const entry of manifest.scenarios) {
    assert.equal(typeof entry.files.supplySources, 'string', `${entry.scenarioId} 缺 supplySources 文件`)
    const supply = await readJson(entry.files.supplySources)
    assert.equal(supply.schema, 'ttw-scenario-supply-sources-v1')
    assert.equal(supply.scenarioId, entry.scenarioId)
    assert.equal(supply.number, entry.number)
    for (const side of ['axis', 'soviet']) {
      const record = supply.sides[side]
      assert.ok(record, `${entry.scenarioId} 缺 ${side} 补给源`)
      assert.equal(record.side, side)
      assert.ok(Array.isArray(record.sources), `${entry.scenarioId} ${side} sources`)
      assert.ok(Array.isArray(record.hexes), `${entry.scenarioId} ${side} hexes`)
      assert.ok(Array.isArray(record.gaps), `${entry.scenarioId} ${side} gaps`)
      for (const source of record.sources) {
        assert.ok(['explicit', 'map-edge', 'rule'].includes(source.kind), `${entry.scenarioId} ${side} 来源类型`)
        assert.equal(typeof source.rule, 'string')
        assert.ok(Array.isArray(source.hexes))
      }
      assert.deepEqual([...record.hexes].sort(), [...new Set(hexesOf(record))].sort(),
        `${entry.scenarioId} ${side} 汇总格与来源格不一致`)
    }
  }
})

test('04 苏军补给源为 A62.20 与 A62.26', async () => {
  const manifest = await readJson('manifest.json')
  const entry = manifest.scenarios.find((item) => item.number === 4)
  const supply = await readJson(entry.files.supplySources)
  assert.deepEqual(supply.sides.soviet.hexes, ['A62.20', 'A62.26'])
  assert.ok(supply.sides.soviet.sources.some((source) => source.kind === 'explicit'))
  assert.ok(supply.sides.axis.gaps.some((gap) => gap.includes('2.1a')))
})

test('05 双方补给源：苏军 A 图东缘，轴心 2.1a＋A7.01/A12.01', async () => {
  const manifest = await readJson('manifest.json')
  const entry = manifest.scenarios.find((item) => item.number === 5)
  const supply = await readJson(entry.files.supplySources)
  assert.ok(supply.sides.axis.hexes.includes('A7.01'))
  assert.ok(supply.sides.axis.hexes.includes('A12.01'))
  assert.ok(supply.sides.axis.sources.some((source) => source.kind === 'map-edge' && source.panel === 'A'))
  assert.ok(supply.sides.soviet.sources.some((source) => source.kind === 'map-edge' && source.panel === 'A' && source.edges.includes('east')))
  assert.ok(supply.sides.soviet.hexes.length > 0)
})

test('06 双方补给源：Only Map C', async () => {
  const manifest = await readJson('manifest.json')
  const entry = manifest.scenarios.find((item) => item.number === 6)
  const supply = await readJson(entry.files.supplySources)
  assert.ok(supply.sides.axis.sources.some((source) => source.kind === 'map-edge' && source.panel === 'C'))
  assert.ok(supply.sides.soviet.sources.some((source) => source.kind === 'map-edge' && source.panel === 'C' && source.edges.includes('east')))
  assert.ok(supply.sides.soviet.hexes.every((hex) => hex.startsWith('C')))
})

test('07 轴心七个明确格逐个落，苏军东缘＋北缘', async () => {
  const manifest = await readJson('manifest.json')
  const entry = manifest.scenarios.find((item) => item.number === 7)
  const supply = await readJson(entry.files.supplySources)
  assert.deepEqual(supply.sides.axis.hexes,
    ['A1.22', 'A1.24', 'A4.18', 'A7.16', 'A11.11', 'A21.07', 'A33.03'])
  assert.equal(supply.sides.axis.sources.filter((source) => source.kind === 'explicit').length, 1)
  const soviet = supply.sides.soviet.sources.find((source) => source.kind === 'map-edge')
  assert.ok(soviet)
  assert.deepEqual([...soviet.edges].sort(), ['east', 'north'])
  assert.ok(supply.sides.soviet.gaps.some((gap) => gap.includes('前线')))
})

test('03 苏军补给源从 A、C 图东缘路铁边派生', async () => {
  const manifest = await readJson('manifest.json')
  const entry = manifest.scenarios.find((item) => item.number === 3)
  const supply = await readJson(entry.files.supplySources)
  const soviet = supply.sides.soviet
  assert.equal(soviet.status, 'parsed')
  assert.deepEqual([...new Set(soviet.sources.flatMap((source) => source.panel ?? []))].sort(), ['A', 'C'])
  const edges = soviet.sources.filter((source) => source.kind === 'map-edge')
  assert.equal(edges.length, 2)
  for (const source of edges) {
    assert.deepEqual(source.edges, ['east'])
    assert.ok(source.derivedFrom.includes('map_edges'))
    assert.ok(source.hexes.length > 0)
  }
  assert.ok(soviet.hexes.includes('A62.20'))
  assert.ok(soviet.hexes.includes('C62.14'))
})

test('02 按 2.1a/3.1a 生成开局源与两处换手', async () => {
  const manifest = await readJson('manifest.json')
  const entry = manifest.scenarios.find((item) => item.number === 2)
  const supply = await readJson(entry.files.supplySources)
  assert.equal(supply.sides.axis.status, 'parsed')
  assert.equal(supply.sides.soviet.status, 'parsed')
  assert.ok(supply.initial)
  assert.ok(supply.initial.axis.includes('A25.35'))
  assert.ok(!supply.initial.soviet.includes('A25.35'))
  assert.ok(supply.initial.soviet.includes('A50.34'))
  assert.ok(supply.initial.soviet.includes('A50.35'))
  assert.ok(supply.initial.soviet.includes('D59.00'))
  assert.ok(!supply.initial.axis.includes('D59.00'))
  const jan = supply.transfers.find((transfer) => transfer.date === '1944-01-01')
  const feb = supply.transfers.find((transfer) => transfer.date === '1944-02-05')
  assert.ok(jan, '缺 1944-01-01 换手')
  assert.ok(jan.hexes.includes('A50.34'))
  assert.ok(feb, '缺 1944-02-05 换手')
  assert.ok(feb.hexes.includes('A25.35'))
  assert.deepEqual([...new Set(supply.sides.axis.sources.map((source) => source.panel).filter(Boolean))].sort(), ['A', 'C', 'D'])
  assert.deepEqual([...new Set(supply.sides.soviet.sources.map((source) => source.panel).filter(Boolean))].sort(), ['B', 'D'])
  assert.ok(supply.gaps.some((gap) => gap.includes('及其以东')))
})

test('三条未补项写入剧本 gaps 与 manifest gaps', async () => {
  const manifest = await readJson('manifest.json')
  const entries = new Map(manifest.scenarios.map((entry) => [entry.number, entry]))
  for (const number of [3, 4]) {
    const supply = await readJson(entries.get(number).files.supplySources)
    assert.ok(supply.gaps.some((gap) => gap.startsWith(`${number} 轴心：`) && gap.includes('supply_sources')),
      `${number} 轴心缺口未入包`)
    assert.ok(entries.get(number).gaps.some((gap) => gap.includes(`${number} 轴心：`)), `${number} manifest 缺轴心缺口`)
  }
  const two = await readJson(entries.get(2).files.supplySources)
  assert.ok(two.gaps.some((gap) => gap.startsWith('2 轴心：') && gap.includes('A25.35 及其以东道路格')))
  assert.ok(entries.get(2).gaps.some((gap) => gap.includes('A25.35 及其以东道路格')))
  const seven = await readJson(entries.get(7).files.supplySources)
  assert.ok(seven.gaps.some((gap) => gap.startsWith('7 苏军：') && gap.includes('前线以东')))
  assert.ok(entries.get(7).gaps.some((gap) => gap.includes('前线以东')))
})
