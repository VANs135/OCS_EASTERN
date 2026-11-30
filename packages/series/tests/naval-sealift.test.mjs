import assert from 'node:assert/strict'
import { test } from 'node:test'
import { applySealift, canSealift, sealiftCost } from '../src/naval/sealift.ts'

// OCS v4.3 19.0f 海运。

const port = (patch = {}) => ({ friendly: true, capacityT: 8, enemyZoc: false, ...patch })
const base = {
  phase: 'movement',
  seaCap: 2,
  mode: 'move',
  origin: port(),
  destination: port(),
  cargo: [{ kind: 'sp', amount: 1 }],
}

test('19.0f 海运：Sea Cap > 0、移动阶段、移动模式、友方港口且无敌方 ZOC', () => {
  assert.equal(canSealift(base).ok, true)
  assert.equal(canSealift({ ...base, seaCap: 0 }).ok, false)
  assert.equal(canSealift({ ...base, phase: 'reaction' }).ok, false)
  assert.equal(canSealift({ ...base, mode: 'combat' }).ok, false)
  assert.equal(canSealift({ ...base, origin: port({ friendly: false }) }).ok, false)
  assert.equal(canSealift({ ...base, destination: port({ friendly: false }) }).ok, false)
  assert.equal(canSealift({ ...base, origin: port({ enemyZoc: true }) }).ok, false)
  assert.equal(canSealift({ ...base, destination: port({ enemyZoc: true }) }).ok, false)
})

test('19.0f-C 单位海运前后都不能移动', () => {
  assert.equal(canSealift({ ...base, movedBefore: true }).ok, false)
  assert.equal(canSealift({ ...base, movedAfter: true }).ok, false)
})

test('19.0f-D/E 每点海运容量运 1SP 当量，受两港容量与剩余 Sea Cap 限制', () => {
  assert.equal(sealiftCost([{ kind: 'sp', amount: 2 }]), 2)
  assert.equal(sealiftCost([{ kind: 'unit', re: 3, mobility: 'leg', moveMa: 4 }]), 1.5)
  assert.equal(sealiftCost([{ kind: 'transportPoint', size: 1 }]), 1)

  assert.equal(canSealift({ ...base, cargo: [{ kind: 'sp', amount: 2 }] }).ok, true)
  assert.equal(canSealift({ ...base, cargo: [{ kind: 'sp', amount: 3 }] }).ok, false)
  assert.equal(canSealift({ ...base, seaCap: 3, seaCapUsed: 2, cargo: [{ kind: 'sp', amount: 2 }] }).ok, false)
  assert.equal(canSealift({ ...base, origin: port({ capacityT: 1 }), cargo: [{ kind: 'sp', amount: 2 }] }).ok, false)
  assert.equal(canSealift({ ...base, destination: port({ capacityT: 1 }), cargo: [{ kind: 'sp', amount: 2 }] }).ok, false)
})

test('19.0f 海运容量记账', () => {
  assert.equal(applySealift(0, 2), 2)
  assert.equal(applySealift(1, 0.5), 1.5)
})
