import assert from 'node:assert/strict'
import { test } from 'node:test'
import { indexTtwCampaignMap } from '../src/import/campaign-map-index.ts'
import { prepareCampaignSetup } from '../src/import/campaign-setup.ts'
import { campaignMapInPlayArea } from '../src/ttw/campaign/play-area.ts'

const map = indexTtwCampaignMap({ items: [
  { hex_id: 'A2.00', seam_twin: 'C2.34', seam_primary: true },
  { hex_id: 'C2.34', seam_twin: 'A2.00', seam_primary: false },
  { hex_id: 'D1.1' },
] }, { items: [] })
const aliases = new Map([
  ['Example Division', [{ key: 'land:id:12', kind: 'land', source: { side: 'axis', re: 3 } }]],
  ['Step Loss 3', [{ key: 'marker:id:3', kind: 'marker', source: { side: null } }]],
])
const row = (fields = {}) => ({
  ref: 'Example Division', side: 'axis', at: { map: 'C', col: 2, row: 34 }, face: null, ...fields,
})

test('setup prepares canonical placements with distinct row identities and keeps marker-only rows pending', () => {
  const result = prepareCampaignSetup({
    units: [
      row({ src: 'Inf Div (EX; -2 steps)' }),
      row({ ref: 'Step Loss 3', src: 'Mtn Div (NW; -1 step)' }),
      row(),
    ],
    random_draws: [{ side: 'axis', pool: 'example', hex: 'C2.34' }],
  }, aliases, map, campaignMapInPlayArea(map, { kind: 'all-map' }))

  assert.deepEqual(result.counters.map(({ id, hex, stepsLost }) => [id, hex, stepsLost]), [
    ['campaign-setup:1', 'A2.0', 2],
    ['campaign-setup:3', 'A2.0', undefined],
  ])
  assert.deepEqual(result.pendingMarkerRows, [
    { row: 2, ref: 'Step Loss 3', side: 'axis', printedHex: 'C2.34', lossHint: 1 },
  ])
  assert.deepEqual(result.drawOrders, [{ row: 1, pool: 'example', hex: 'A2.0', side: 'axis' }])
})

test('fixed setup Hedgehog markers become initial hedgehogs; non-hedgehog markers stay untouched', () => {
  const area = campaignMapInPlayArea(map, { kind: 'hex-list', hexes: ['A2.00'] })
  const result = prepareCampaignSetup({ units: [], markers: [
    { ref: 'Hedgehog 1', side: 'axis', at: { map: 'C', col: 2, row: 34 }, count: 1 },
    { ref: 'Supply Point', side: 'soviet', at: { map: 'C', col: 2, row: 34 }, count: 1 },
    { ref: 'Hedgehog 2', side: 'axis', at: { map: 'D', col: 1, row: 1 }, count: 1 },
    { ref: 'Hedgehog 3', side: 'axis', at: { map: 'C', col: 2, row: 34 }, count: 1 },
    { ref: 'Hedgehog 1', side: 'axis', at: { map: 'C', col: 2, row: 34 }, count: 2 },
  ] }, aliases, map, area)
  assert.deepEqual(result.initialHedgehogs, [{ hex: 'A2.0', side: 'axis', level: 1 }])
  assert.deepEqual(result.unresolvedHedgehogs.map(({ row, issue }) => [row, issue]), [
    [3, 'outside-scenario'], [4, 'invalid-hedgehog-level'], [5, 'invalid-hedgehog-count'],
  ])
})

test('setup reports loss ambiguity, out-of-scope locations and wrong-side references separately', () => {
  const area = campaignMapInPlayArea(map, { kind: 'hex-list', hexes: ['A2.00'] })
  const result = prepareCampaignSetup({ units: [
    row({ src: 'Inf Div (EX; -1 step) Inf Div (NW; -2 steps)' }),
    row({ src: 'Inf Div (EX; -3 steps)' }),
    row({ at: { map: 'D', col: 1, row: 1 } }),
    row({ side: 'soviet' }),
  ] }, aliases, map, area)
  assert.deepEqual(result.counters, [])
  assert.deepEqual(result.unresolvedLosses.map(({ issue }) => issue), ['ambiguous-loss-source', 'invalid-loss-capacity'])
  assert.deepEqual(result.outsideSetupArea.map(({ row }) => row), [3])
  assert.deepEqual(result.unresolvedSetup.map(({ issue }) => issue), ['wrong-side'])
})

test('减员写法：单算子与 both 直接解析，one is 生成可序列化的初设选择并可回放', () => {
  const area = campaignMapInPlayArea(map, { kind: 'hex-list', hexes: ['A2.00'] })
  const single = prepareCampaignSetup({ units: [row({ src: 'Inf Div (359, -2 steps)' })] }, aliases, map, area)
  assert.equal(single.counters[0].stepsLost, 2)
  const both = prepareCampaignSetup({ units: [row({ src: 'Inf Div (68, 254; both -1 step)' })] }, aliases, map, area)
  assert.equal(both.counters[0].stepsLost, 1)

  const source = 'Inf Div (248, 267; one is -1 step)'
  const raw = { units: [row({ src: source }), row({ src: source })] }
  const pending = prepareCampaignSetup(raw, aliases, map, area)
  assert.deepEqual(pending.unresolvedLosses, [])
  assert.deepEqual(pending.pendingLossChoices.map(({ id, candidates }) => [id, candidates.map((c) => c.row)]),
    [['campaign-loss:1', [1, 2]]])
  const save = { 'campaign-loss:1': 2 }
  const replayA = prepareCampaignSetup(raw, aliases, map, area, save)
  const replayB = prepareCampaignSetup(raw, aliases, map, area, save)
  assert.deepEqual(replayA.counters.map(({ row, stepsLost }) => [row, stepsLost]), [[1, undefined], [2, 1]])
  assert.deepEqual(replayA.counters, replayB.counters)
  assert.deepEqual(replayA.pendingLossChoices, [])
})

test('revised setup reads explicit losses and separates formation headings and draw quantities', () => {
  const definitions = new Map(aliases)
  definitions.set('Group heading', [{ key: 'formation:id:10', kind: 'formation', source: { side: 'axis' } }])
  const result = prepareCampaignSetup({ units: [
    row({ steps_lost: 1, src: '减1军力' }),
    row({ ref: 'Group heading', note: '编队本级，非算子' }),
    row({ steps_lost: -1 }),
  ], random_draws: [{ side: 'axis', pool: 'alert', hex: 'C2.34', count: 2 }] }, definitions, map)
  assert.deepEqual(result.counters.map(({ stepsLost }) => stepsLost), [1])
  assert.equal(result.formationHeadings[0].ref, 'Group heading')
  assert.equal(result.unresolvedLosses[0].issue, 'invalid-explicit-loss')
  assert.equal(result.drawOrders[0].count, 2)
})
