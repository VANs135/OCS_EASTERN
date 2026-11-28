import assert from 'node:assert/strict'
import { test } from 'node:test'
import { ttwSupplyTable, ttwReplacementTable, ttwSpecialReplacementTable } from '../src/ttw/campaign/reinforcement-tables.ts'

test('TTW original Player Booklets p.2: both complete Supply Tables, 1944 DRM and occupied cities', () => {
  const axisHq = [8, 8, 9, 9, 10, 10, 10, 11, 11, 12, 12]
  const soviet = [14, 14, 16, 16, 18, 18, 20, 20, 20, 22, 22]
  for (let total = 2; total <= 12; total++) {
    assert.deepEqual(ttwSupplyTable('axis', total, 1943), { citiesSp: 5, headquartersSp: axisHq[total - 2] })
    assert.deepEqual(ttwSupplyTable('soviet', total, 1943), { sovietSp: soviet[total - 2] })
  }
  assert.deepEqual(ttwSupplyTable('axis', 8, 1944, 3), { citiesSp: 5, headquartersSp: 9 })
  assert.deepEqual(ttwSupplyTable('axis', 2, 1943, 3), { citiesSp: 5, headquartersSp: 8 })
  assert.deepEqual(ttwSupplyTable('soviet', 3, 1944), { sovietSp: 16 })
  assert.deepEqual(ttwSupplyTable('soviet', 12, 1944), { sovietSp: 22 })
  assert.equal(ttwSupplyTable('axis', 6, 1943, 4), undefined)
  assert.equal(ttwSupplyTable('soviet', 13, 1944), undefined)
})

test('TTW original Player Booklets p.2: low Axis rolls receive nothing; Eq AR and Soviet multiple points survive', () => {
  for (const total of [2, 3, 4]) assert.deepEqual(ttwReplacementTable('axis', total),
    { pax: 0, eq: [], air: 0, ally: 0, special: false })
  assert.deepEqual(ttwReplacementTable('axis', 5), { pax: 1, eq: [4], air: 1, ally: 0, special: true })
  assert.deepEqual(ttwReplacementTable('axis', 8), { pax: 1, eq: [5], air: 1, ally: 0, special: true })
  assert.deepEqual(ttwReplacementTable('axis', 12), { pax: 2, eq: [5], air: 1, ally: 1, special: true })
  assert.deepEqual([2, 4, 6, 8, 11].map((roll) => ttwReplacementTable('soviet', roll)), [
    { pax: 1, eq: [], air: 1, ally: 0, special: false },
    { pax: 1, eq: [2], air: 1, ally: 0, special: false },
    { pax: 1, eq: [2, 3], air: 1, ally: 0, special: false },
    { pax: 2, eq: [3, 3, 4], air: 2, ally: 0, special: true },
    { pax: 3, eq: [4, 4, 5], air: 2, ally: 0, special: true },
  ])
  assert.equal(ttwReplacementTable('axis', 1), undefined)
})

test('TTW SR §1.7b: Special Replacements retain the paired Axis results and six Soviet results', () => {
  assert.deepEqual([1, 2, 3, 4, 5, 6].map((face) => ttwSpecialReplacementTable('axis', face)),
    [['artillery', 'tiger'], ['flak', 'tiger'], ['hq'], ['hedgehog', 'alert'], ['hedgehog', 'alert'], ['hedgehog', 'alert']])
  assert.deepEqual([1, 2, 3, 4, 5, 6].map((face) => ttwSpecialReplacementTable('soviet', face)),
    [['hedgehog'], ['artillery'], ['aa'], ['hq'], ['pontoon'], ['assault']])
  assert.equal(ttwSpecialReplacementTable('soviet', 7), undefined)
})
