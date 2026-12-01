import assert from 'node:assert/strict'
import { test } from 'node:test'
import { resolveCampaignReference } from '../src/import/campaign-reference.ts'
import { pickFamilyMember } from '../src/import/campaign-reinforcements.ts'

const definition = (key, name, kind, side, family) => ({
  key, kind, sourceFile: 'test', sourceId: null, source: { name, side }, family,
})
const organicTransport = (key, name, family) => ({
  ...definition(key, name, 'transport', 'axis', family),
  source: { name, side: 'axis', organicTruck: true },
})
const supply = ['Supply Point 1', 'Supply Point 2', 'Supply Point 3', 'Supply Point 4', 'Supply Point 5', 'Supply Point 15/10']
  .map((name, index) => definition(`marker:id:${index}`, name, 'marker', null, 'Supply Point'))

test('别名族返回候选集而不是 ambiguous 或随机取一个', () => {
  const aliases = new Map([['Supply Point', supply], ...supply.map((item) => [item.source.name, [item]])])
  const result = resolveCampaignReference(aliases, 'Supply Point', 'axis')
  assert.ok('family' in result)
  assert.equal(result.family.length, 6)
  assert.equal(resolveCampaignReference(aliases, 'Supply Point 2', 'axis').definition.source.name, 'Supply Point 2')
})

test('同族按面值挑成员；对不上或多成员时交给玩家', () => {
  assert.equal(pickFamilyMember(supply, 4).source.name, 'Supply Point 4')
  assert.equal(pickFamilyMember(supply, 2).source.name, 'Supply Point 2')
  assert.equal(pickFamilyMember(supply, 10).source.name, 'Supply Point 15/10')
  assert.equal(pickFamilyMember(supply, 15).source.name, 'Supply Point 15/10')
  assert.equal(pickFamilyMember(supply, undefined), undefined)
  const trucks = [definition('transport:id:1', 'Axis Truck', 'transport', 'axis', 'Truck Points'),
    definition('transport:id:2', 'Ge Truck', 'transport', 'axis', 'Truck Points')]
  assert.equal(pickFamilyMember(trucks, 2), undefined)
  assert.equal(pickFamilyMember(trucks, undefined), undefined)
})

test('轴心通用名优先取 Axis 前缀的规范成员，不进入 family-choice', () => {
  const trucks = [definition('transport:id:1', 'Axis Truck', 'transport', 'axis', 'Truck Points'),
    organicTransport('transport:id:2', 'Ge Truck', 'Truck Points')]
  const aliases = new Map([['Truck Points', trucks], ...trucks.map((item) => [item.source.name, [item]])])
  const result = resolveCampaignReference(aliases, 'Truck Points', 'axis')
  assert.equal(result.definition.source.name, 'Axis Truck')
})

test('通用名族排除编内卡车，只在非编内成员里选', () => {
  const generic = definition('transport:id:3', 'Truck', 'transport', 'axis', 'Truck Points')
  const organic = organicTransport('transport:id:4', 'Ge Truck 2/45', 'Truck Points')
  const aliases = new Map([['Truck Points', [generic, organic]],
    [generic.source.name, [generic]], [organic.source.name, [organic]]])
  assert.equal(resolveCampaignReference(aliases, 'Truck Points', 'axis').definition.source.name, 'Truck')
})

test('通用名族若只剩编内成员则不落位', () => {
  const organics = [organicTransport('transport:id:5', 'Ge Truck', 'Organic'),
    organicTransport('transport:id:6', 'Ge Truck 2/45', 'Organic')]
  const aliases = new Map([['Organic', organics], ...organics.map((item) => [item.source.name, [item]])])
  const result = resolveCampaignReference(aliases, 'Organic', 'axis')
  assert.ok('issue' in result)
})
