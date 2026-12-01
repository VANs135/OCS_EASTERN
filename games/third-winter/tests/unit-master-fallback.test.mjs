import assert from 'node:assert/strict'
import { test } from 'node:test'
import { loadThirdWinterV2Units } from '../src/import/unit-v2.ts'

const table = (units) => async () => ({
  meta: { schema: 'ocs-wargame-db-v2', game: 'Third Winter', count: units.length }, units, markers: units,
})
const tables = {
  'units_inf_div.json': table([{ id: '1', name: 'Ge 8 Jg Bde', faction: 'AXIS', RE: '3' }]),
  'units_hq.json': table([{ id: '2', name: 'Ge HQ 4 Corps', faction: 'AXIS', RE: '1' }]),
  'units_transport.json': table([{ id: '3', name: 'Axis Truck', faction: 'AXIS', RE: null }]),
  'units_air.json': table([{ id: '4', name: 'Ge He.177', faction: 'AXIS', RE: '1' }]),
  'units_air_army_hq.json': table([{ id: '5', name: 'Sov 2 Air Army HQ', faction: 'SOV', RE: '1' }]),
  'units_luftflotte_hq.json': table([{ id: '6', name: 'Ge Luftflotte 4', faction: 'AXIS', RE: '1' }]),
  'units_formation.json': table([{ id: '7', name: 'Hun 2.Pz Div', faction: 'AXIS', RE: null }]),
  'units_markers.json': table([{ id: '8', name: 'Test marker', faction: null, side: 'Axis', RE: null }]),
  'units.json': async () => ({ count: 1, pieces: [
    { id: '99', name: 'Master Only Marker', category: 'marker', base_color: null },
    { id: '1', name: 'Ge 8 Jg Bde', category: 'land', base_color: 'heer' },
  ] }),
}
const read = async (file) => {
  const make = tables[file]
  if (!make) throw new Error(`unexpected ${file}`)
  return make()
}

test('拆分表没有的名称回退 units.json，拆分表已有名称不重复收录', async () => {
  const catalog = await loadThirdWinterV2Units(read)
  const master = catalog.aliases.get('Master Only Marker')
  assert.ok(master)
  assert.equal(master.length, 1)
  assert.equal(master[0].kind, 'marker')
  assert.equal(master[0].sourceFile, 'units.json')
  const split = catalog.aliases.get('Ge 8 Jg Bde')
  assert.equal(split.length, 1)
  assert.equal(split[0].sourceFile, 'units_inf_div.json')
})
