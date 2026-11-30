import test from 'node:test'
import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import { TTW_SCENARIO_SUPPLY_ADAPTERS, scenarioSupplySourcesForTurn } from '../src/ttw/campaign/scenario-supply-adapters.ts'

const packRoot = new URL('../data/scenario-pack/', import.meta.url)

async function readSupply(scenarioId) {
  return JSON.parse(await readFile(new URL(`${scenarioId}/supply-sources.json`, packRoot), 'utf8'))
}

function sorted(values) {
  return [...values].sort()
}

test('02–07 剧本适配器全部登记且开局源可复算', async () => {
  const ids = [
    '02-gotterdammerung',
    '03-red-thunder',
    '04-mansteins-fire-brigade',
    '05-ii-ss-pz-corps-strike',
    '06-rumanian-finish',
    '07-hubes-pocket',
  ]
  assert.deepEqual(Object.keys(TTW_SCENARIO_SUPPLY_ADAPTERS).sort(), [...ids].sort())
  for (const scenarioId of ids) {
    const entry = await readSupply(scenarioId)
    const adapter = TTW_SCENARIO_SUPPLY_ADAPTERS[scenarioId]
    const sources = adapter(entry, { date: entry.start })
    assert.deepEqual(sorted(sources.axis), sorted(sources.axis))
    assert.ok(Array.isArray(sources.axis))
    assert.ok(Array.isArray(sources.soviet))
  }
})

test('02 适配器复现开局：A25.35 仍属轴心，A50.34/A50.35 已转苏', async () => {
  const entry = await readSupply('02-gotterdammerung')
  const sources = TTW_SCENARIO_SUPPLY_ADAPTERS[entry.scenarioId](entry, { date: '1944-01-26' })
  assert.deepEqual(sorted(sources.axis), sorted(entry.initial.axis))
  assert.deepEqual(sorted(sources.soviet), sorted(entry.initial.soviet))
  assert.ok(sources.axis.includes('A25.35'))
  assert.ok(!sources.soviet.includes('A25.35'))
  assert.ok(sources.soviet.includes('A50.34'))
  assert.ok(sources.soviet.includes('A50.35'))
})

test('02 适配器在 1944-02-05 把 A25.35/A38.35/A42.35 转苏', async () => {
  const entry = await readSupply('02-gotterdammerung')
  const sources = TTW_SCENARIO_SUPPLY_ADAPTERS[entry.scenarioId](entry, { date: '1944-02-05' })
  for (const hex of ['A25.35', 'A38.35', 'A42.35']) {
    assert.ok(sources.soviet.includes(hex), `${hex} 未转苏`)
    assert.ok(!sources.axis.includes(hex), `${hex} 仍属轴心`)
  }
})

test('04 适配器开局只给 A62.20/A62.26，不提前加 1944-01-01 源', async () => {
  const entry = await readSupply('04-mansteins-fire-brigade')
  const sources = TTW_SCENARIO_SUPPLY_ADAPTERS[entry.scenarioId](entry, { date: '1943-12-26' })
  assert.deepEqual(sources.soviet, ['A62.20', 'A62.26'])
  assert.ok(!sources.soviet.includes('A50.34'))
})

test('05/06 适配器按开局日期裁掉已转苏的 2.1a 北缘格', async () => {
  const five = await readSupply('05-ii-ss-pz-corps-strike')
  const fiveSources = TTW_SCENARIO_SUPPLY_ADAPTERS[five.scenarioId](five, { date: '1944-04-08' })
  for (const hex of ['A25.35', 'A38.35', 'A42.35', 'A50.35']) {
    assert.ok(!fiveSources.axis.includes(hex), `05 ${hex} 仍属轴心`)
    assert.ok(fiveSources.soviet.includes(hex), `05 ${hex} 未转苏`)
  }
  assert.ok(fiveSources.axis.includes('A7.01'))
  const six = await readSupply('06-rumanian-finish')
  const sixSources = TTW_SCENARIO_SUPPLY_ADAPTERS[six.scenarioId](six, { date: '1944-04-08' })
  assert.ok(sixSources.soviet.every((hex) => hex.startsWith('C')))
  assert.ok(sixSources.axis.length > 0)
})

test('07 适配器保留轴心七个明确格', async () => {
  const entry = await readSupply('07-hubes-pocket')
  const sources = TTW_SCENARIO_SUPPLY_ADAPTERS[entry.scenarioId](entry, { date: '1944-03-22' })
  assert.deepEqual(sources.axis,
    ['A1.22', 'A1.24', 'A4.18', 'A7.16', 'A11.11', 'A21.07', 'A33.03'])
  assert.ok(sources.soviet.includes('A50.34'))
})

test('按回合取日期的适配器入口接到 turn', async () => {
  const entry = await readSupply('02-gotterdammerung')
  const byTurn = scenarioSupplySourcesForTurn(entry, (turn) => turn === 1 ? '1944-01-26' : '1944-02-05')
  assert.ok(byTurn(1).axis.includes('A25.35'))
  assert.ok(!byTurn(2).axis.includes('A25.35'))
  assert.ok(byTurn(2).soviet.includes('A25.35'))
})
