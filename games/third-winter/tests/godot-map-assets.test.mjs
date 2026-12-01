import assert from 'node:assert/strict'
import { existsSync, readFileSync } from 'node:fs'
import { test } from 'node:test'

const distDir = new URL('../../../dist/godot/', import.meta.url)
const assetsDir = new URL('../godot/assets/images/', import.meta.url)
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
