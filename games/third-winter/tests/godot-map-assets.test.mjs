import assert from 'node:assert/strict'
import { existsSync, readFileSync } from 'node:fs'
import { test } from 'node:test'

const distDir = new URL('../../../dist/godot/', import.meta.url)
const assetsDir = new URL('../godot/assets/images/', import.meta.url)
const mapDbDir = new URL('../godot/data/map/', import.meta.url)
const projectDir = new URL('../godot/', import.meta.url)
const openingFiles = [
  '01-opening-data.json', '02-opening-data.json', '03-opening-data.json',
  '04-opening-data.json', '05-opening-data.json', '06-opening-data.json',
  '07-opening-data.json', '08-opening-data.json', '09-opening-data.json',
]

test('开局包的地图与辅助图都指向项目内 assets/images', () => {
  for (const file of openingFiles) {
    const bundle = JSON.parse(readFileSync(new URL(file, distDir), 'utf8'))
    const model = bundle.view.model
    assert.equal(model.imageDirectory, 'res://assets/images', file)
    assert.ok(existsSync(new URL(model.map, assetsDir)), `${file} 地图存在：${model.map}`)
    assert.ok(!JSON.stringify(model).includes('war game'), `${file} 不再写外部素材根`)
    const assets = []
    if (model.aid) assets.push(model.aid.asset)
    for (const card of model.cards ?? []) assets.push(card.asset)
    for (const asset of assets) {
      assert.ok(existsSync(new URL(asset, assetsDir)), `${file} 辅助图存在：${asset}`)
      assert.equal(new URL(asset, assetsDir).pathname.includes('..'), false,
        `${file} 辅助图不得越出 assets/images：${asset}`)
    }
  }
})

test('地图库与桥接默认路径都在项目内', () => {
  for (const file of [
    '地图数据库/map_hexes.json', '地图数据库/map_edges.json',
    '地图数据库/map_hexes_scorpion.json', '地图数据库/map_edges_scorpion.json',
    '地图标定/hex-calib-瓶中蝎.json',
  ]) {
    assert.ok(existsSync(new URL(file, mapDbDir)), `地图库文件存在：${file}`)
  }
  const config = JSON.parse(readFileSync(new URL('bridge.config.json', projectDir), 'utf8'))
  assert.equal(config.map_root, 'data/map')
  assert.equal(config.asset_root, 'assets/images')
  assert.ok(existsSync(new URL('地图数据库/map_hexes.json', new URL(`${config.map_root}/`, projectDir))))
  assert.ok(existsSync(new URL('4-Map-Composite-Final.png', new URL(`${config.asset_root}/`, projectDir))))
})
