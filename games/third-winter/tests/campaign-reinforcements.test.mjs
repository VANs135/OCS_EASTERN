import assert from 'node:assert/strict'
import { test } from 'node:test'
import { indexTtwCampaignMap } from '../src/import/campaign-map-index.ts'
import { prepareCampaignReinforcements } from '../src/import/campaign-reinforcements.ts'
import { supportsCampaignArrival, campaignRuleArrivalHexes } from '../src/ttw/campaign/arrival-sites.ts'
import { campaignMapInPlayArea } from '../src/ttw/campaign/play-area.ts'
import { campaignReinforcementWindow } from '../src/ttw/campaign/reinforcement.ts'

const map = indexTtwCampaignMap({ items: [{ hex_id: 'D14.3' }, { hex_id: 'A1.1' }] }, { items: [] })
const aliases = new Map([
  ['Axis Unit', [{ key: 'land:id:1', kind: 'land', source: { side: 'axis' } }]],
  ['Soviet Unit', [{ key: 'land:id:2', kind: 'land', source: { side: 'soviet' } }]],
  ['Reserve Marker', [{ key: 'marker:id:3', kind: 'marker', source: { side: null } }]],
])

const group = (channel, entries, fields = {}) => ({
  turn: 1, phase: 'reinforce', side: 'axis', date: '1943-10-01', raw_date: '1 October', channel, entries, ...fields,
})
const axisUnit = { ref: 'Axis Unit' }
const cursor = { turn: 1, phasing: 'axis', phase: 'reinforcement' }

test('reinforcement window selects only the matching turn, phase and side in printed order', () => {
  const { schedule } = prepareCampaignReinforcements([
    group('kherson d14.03', [{ ...axisUnit, note: 'example source note' }]),
    group('any front hq', [{ ref: 'Soviet Unit' }], { side: 'soviet' }),
    group('withdraw', [axisUnit]),
    group('add to dead pile', [axisUnit], { turn: 2, date: '1943-10-05' }),
  ], aliases, map)

  const axis = campaignReinforcementWindow(schedule, cursor)
  assert.deepEqual(axis.map(({ id, operation }) => [id, operation]), [
    ['campaign-reinforcement:1:1', { kind: 'arrival', channel: { kind: 'fixed-hex', hex: 'D14.3', printedHex: 'D14.03' } }],
    ['campaign-reinforcement:3:1', { kind: 'withdraw' }],
  ])
  assert.equal(axis[0].note, 'example source note')
  assert.equal(axis[0].sourceDate, '1 October')
  assert.equal(campaignReinforcementWindow(schedule, { ...cursor, phasing: 'soviet' })[0].operation.channel.kind, 'front-hq')
  assert.equal(campaignReinforcementWindow(schedule, { ...cursor, turn: 2 })[0].operation.kind, 'dead-pile')
  assert.deepEqual(campaignReinforcementWindow(schedule, { ...cursor, turn: 3 }), [])
  assert.deepEqual(campaignReinforcementWindow(schedule, { ...cursor, phase: 'reaction' }), [])
})

test('reinforcements keep unrecognized rows pending and report invalid fixed hexes separately', () => {
  const area = campaignMapInPlayArea(map, { kind: 'hex-list', hexes: ['A1.1'] })
  const input = [
    group('any army or army group hq（map a/b 上的匈牙利单位）', [axisUnit]),
    group('kherson d14.03', [axisUnit]),
    group('any airbase', [{ ref: 'Soviet Unit' }, { ref: 'missing' }]),
    group('at any detrainable hex', [{ ref: null, note: 'example supply' }]),
    group('available', [{ ref: 'Reserve Marker' }]),
    group('special arrival', [axisUnit]),
    group('withdraw', []),
  ]
  const { entries, declarations } = prepareCampaignReinforcements(input, aliases, map, area)
  assert.deepEqual(entries[0].operation.channel, { kind: 'army-or-army-group-hq', panels: 'AB', nation: 'hungarian' })
  assert.deepEqual(entries.slice(1).map(({ status, issue }) => [status, issue]), [
    ['pending', 'outside-scenario'], ['pending', 'wrong-side'], ['pending', 'missing'],
    ['pending', 'narrative'], ['classified', undefined], ['pending', 'unclassified-channel'],
  ])
  // 空组不再算解析失败，单独登记为声明。
  assert.deepEqual(declarations.map(({ kind, sourceChannel }) => [kind, sourceChannel]), [['empty-group', 'withdraw']])
  const croppedMap = indexTtwCampaignMap({ items: [{ hex_id: 'A1.1' }] }, { items: [] })
  assert.equal(prepareCampaignReinforcements([input[1]], aliases, croppedMap).entries[0].issue, 'missing-entry-hex')
})

test('malformed dates and missing references identify the invalid source row', () => {
  assert.throws(() => prepareCampaignReinforcements([group('withdraw', [axisUnit], { date: null })], aliases, map), /group at row 1/)
  assert.throws(() => prepareCampaignReinforcements([group('withdraw', [{}])], aliases, map), /entry at 1\.1/)
})

test('fixed entry rows bind to the cropped map and skip only marked formation headings', () => {
  const definitions = new Map(aliases)
  definitions.set('Group heading', [{ key: 'formation:id:5', kind: 'formation', source: { side: 'axis' } }])
  const area = campaignMapInPlayArea(map, { kind: 'hex-list', hexes: ['D14.03'] })
  const result = prepareCampaignReinforcements([group('reinforce hex', [
    { ref: 'Group heading', entry: 'D14.03', note: '编队本级，非算子' },
    { ...axisUnit, entry: 'D14.03' }, { ...axisUnit, entry: 'A1.1' },
  ])], definitions, map, area)
  assert.equal(result.formationHeadings.length, 1)
  assert.deepEqual(result.entries[0].operation.channel, { kind: 'fixed-hex', hex: 'D14.3', printedHex: 'D14.03' })
  assert.equal(result.entries[1].issue, 'outside-scenario')
})

test('剧本把图幅或落位写进渠道名时按契约解析', () => {
  const { entries } = prepareCampaignReinforcements([
    group('any army or army group hq (on map C or D)', [axisUnit]),
    group('at specified hex A1.1', [axisUnit]),
  ], aliases, map)
  assert.deepEqual(entries.map(({ status, operation }) => [status, operation]), [
    ['classified', { kind: 'arrival', channel: { kind: 'army-or-army-group-hq', panels: 'CD' } }],
    ['classified', { kind: 'arrival', channel: { kind: 'fixed-hex', hex: 'A1.1', printedHex: 'A1.1' } }],
  ])
})

test('规则驱动通道只声明参数，合法落点集由地图与可玩区算出', () => {
  const cityMap = indexTtwCampaignMap({ items: [
    { hex_id: 'A1.1', city_hex: true, city_name: 'Uman', city_level: 'city' },
    { hex_id: 'A1.2' }, { hex_id: 'A2.25' }, { hex_id: 'A1.22' }, { hex_id: 'A1.24' },
  ] }, { items: [] })
  const area = campaignMapInPlayArea(cityMap,
    { kind: 'hex-list', hexes: ['A1.1', 'A1.2', 'A2.25', 'A1.22', 'A1.24'] })
  const { entries, declarations } = prepareCampaignReinforcements([
    group('Uman', [axisUnit]),
    group('A1.22 or A1.24', [axisUnit]),
    group('any road or rail hex on east edge of Map A or on the xx.25 hex row east of the front lines', [axisUnit]),
    group('variable', [axisUnit]),
    group('special arrival', []),
  ], aliases, cityMap, area)
  assert.deepEqual(entries.map(({ operation }) => operation.channel.kind), ['city', 'either-of', 'edge-or-row', 'variable'])
  assert.equal(entries[0].operation.channel.city, 'UMAN')
  assert.deepEqual(entries[1].operation.channel.printedHexes, ['A1.22', 'A1.24'])
  assert.equal(entries[2].operation.channel.row, 25)
  assert.deepEqual([...campaignRuleArrivalHexes(entries[0].operation.channel, cityMap, area)], ['A1.1'])
  assert.deepEqual([...campaignRuleArrivalHexes(entries[1].operation.channel, cityMap, area)].sort(), ['A1.22', 'A1.24'])
  assert.deepEqual([...campaignRuleArrivalHexes(entries[2].operation.channel, cityMap, area)].sort(), ['A2.25'])
  assert.equal(campaignRuleArrivalHexes(entries[3].operation.channel, cityMap, area), undefined)
  assert.deepEqual(declarations.map(({ kind, sourceChannel }) => [kind, sourceChannel]), [['empty-group', 'special arrival']])
})

test('the revised arrival table names the Lvov optional rule and binds a mixed group to its Hungarian units', () => {
  const definitions = new Map(aliases)
  definitions.set('German Unit', [{ key: 'land:id:8', kind: 'land', source: { side: 'axis', nation: 'Ge' } }])
  definitions.set('Hungarian Unit', [{ key: 'land:id:9', kind: 'land', source: { side: 'axis', nation: 'Hun' } }])
  const { entries } = prepareCampaignReinforcements([
    group('any army or army group hq (Hungarian units on maps A/B)',
      [{ ref: 'German Unit' }, { ref: 'Hungarian Unit' }, axisUnit]),
    group('Lviv or within 10 hexes of Lviv, western map edge (optional rule 4.1)', [{ ref: 'German Unit' }],
      { turn: 59, date: '1944-04-12' }),
  ], definitions, map)
  assert.deepEqual(entries.map(({ operation }) => operation), [
    { kind: 'arrival', channel: { kind: 'army-or-army-group-hq' } },
    { kind: 'arrival', channel: { kind: 'army-or-army-group-hq', panels: 'AB', nation: 'hungarian' } },
    // A definition without a nation keeps the restriction of its group.
    { kind: 'arrival', channel: { kind: 'army-or-army-group-hq', panels: 'AB', nation: 'hungarian' } },
    { kind: 'arrival', channel: { kind: 'lvov-west-edge', radius: 10 } },
  ])
  // Both special channels still lack placement, but their orders are no longer data-pending.
  assert.equal(supportsCampaignArrival(entries[1].operation), false)
  assert.equal(supportsCampaignArrival(entries[3].operation), false)
})
