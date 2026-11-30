import assert from 'node:assert/strict'
import { test } from 'node:test'
import {
  applyPortHits, applyPortUsage, canReducePort, canRepairPort, canUsePortCapacity, capturePort,
  emptyPortLedger, lstPortDestroyedOnEnemyEntry, portCapacityForAction, portCapacitySp, portCapacityT,
  portIsBombardable, portShutdown, portSupplySourceHexes, repairPort, PORT_MAX_HITS,
} from '../src/naval/ports.ts'

// OCS v4.3 19.0a–e 港口容量/伤害/修理/补给源。

const port = (patch = {}) => ({ hex: 'p', control: 'axis', printedCapacitySp: 1, hits: 0, ...patch })

test('19.0b 命中 0–4 按 100/80/60/40/20% 降容并取整到最近 T；上限 4', () => {
  assert.equal(portCapacityT(port()), 4)
  assert.equal(portCapacityT(port({ hits: 1 })), 3)
  assert.equal(portCapacityT(port({ hits: 2 })), 2)
  assert.equal(portCapacityT(port({ hits: 3 })), 2)
  assert.equal(portCapacityT(port({ hits: 4 })), 1)
  assert.equal(portCapacitySp(port({ hits: 2 })), 0.5)
  assert.equal(PORT_MAX_HITS, 4)
  assert.equal(applyPortHits(port(), 9).hits, 4)
})

test('19.0b 有专属伤害记录轨的港口按记录轨，不用通用百分比', () => {
  const tracked = port({ printedCapacitySp: 5, hits: 2, damageTrack: [10, 8, 6, 4, 2] })
  assert.equal(portCapacityT(tracked), 6)
})

test('19.0a 港口格敌方 ZOC 停运容量为 0；追溯补给可用己方单位抵消，海运不可抵消', () => {
  assert.equal(portShutdown({ enemyZoc: true }), true)
  assert.equal(portCapacityForAction({ port: port(), enemyZoc: true, action: 'sealift' }), 0)
  assert.equal(portCapacityForAction({ port: port(), enemyZoc: true, zocNegatedByFriendly: true, action: 'sealift' }), 0)
  assert.equal(portCapacityForAction({ port: port(), enemyZoc: true, zocNegatedByFriendly: true, action: 'trace' }), 4)
  assert.equal(portCapacityForAction({ port: port(), enemyZoc: true, action: 'trace' }), 0)
})

test('19.0a 装载与卸载共用一个阶段额度，不能同时装满同一 T', () => {
  const ledger = applyPortUsage(emptyPortLedger(), { direction: 'load', cargoT: 4 })
  assert.equal(canUsePortCapacity({
    port: port({ printedCapacitySp: 2 }), ledger, cargoT: 4, direction: 'unload',
  }).ok, true)
  assert.equal(canUsePortCapacity({
    port: port({ printedCapacitySp: 2 }), ledger, cargoT: 5, direction: 'unload',
  }).ok, false)
  assert.equal(canUsePortCapacity({
    port: port({ printedCapacitySp: 1 }), ledger, cargoT: 1, direction: 'unload',
  }).ok, false)
})

test('19.0a 容量 >0 时可单体超容一次，且该阶段不能再做其他装卸', () => {
  const allowed = canUsePortCapacity({
    port: port(), ledger: emptyPortLedger(), cargoT: 6, cargoIsSingleCombatUnit: true, direction: 'load',
  })
  assert.equal(allowed.ok, true)
  assert.equal(allowed.singleUnitException, true)

  const ledger = applyPortUsage(emptyPortLedger(), { direction: 'load', cargoT: 6, singleUnitException: true })
  assert.equal(canUsePortCapacity({
    port: port(), ledger, cargoT: 1, direction: 'unload',
  }).ok, false)
  assert.equal(canUsePortCapacity({
    port: port(), ledger: emptyPortLedger(), cargoT: 6, cargoIsSingleCombatUnit: false, direction: 'load',
  }).ok, false)
})

test('19.0e 补给源：须由剧本指定；容量 <1SP 或停运则失去资格', () => {
  const listed = port({ isSupplySource: true })
  assert.deepEqual(portSupplySourceHexes([listed]), ['p'])
  assert.deepEqual(portSupplySourceHexes([listed, port({ hex: 'q', isSupplySource: false })]), ['p'])
  assert.deepEqual(portSupplySourceHexes([port({ isSupplySource: true, hits: 1 })]), [])
  assert.deepEqual(portSupplySourceHexes([listed], { enemyZocAt: () => true }), [])
  assert.deepEqual(portSupplySourceHexes([listed], { enemyZocAt: () => true, negatedAt: () => true }), ['p'])
})

test('19.0c/d 主动缩减与修理：仅移动阶段、每港每回合一次、修理 1SP', () => {
  const rival = { re: 1, mode: 'combat', moved: false }
  assert.equal(canReducePort({ phase: 'movement', unit: rival }).ok, true)
  assert.equal(canReducePort({ phase: 'reaction', unit: rival }).ok, false)
  assert.equal(canReducePort({ phase: 'movement', unit: { ...rival, re: 0 } }).ok, false)
  assert.equal(canReducePort({ phase: 'movement', unit: { ...rival, moved: true } }).ok, false)
  assert.equal(canReducePort({ phase: 'movement', unit: rival, reducedThisTurn: true }).ok, false)
  assert.equal(canReducePort({ phase: 'movement', unit: { re: 0, mode: 'move', moved: false, engineer: true } }).ok, true)

  assert.equal(canRepairPort({ phase: 'movement', engineer: true, spAvailable: 1 }).ok, true)
  assert.equal(canRepairPort({ phase: 'movement', engineer: false, spAvailable: 1 }).ok, false)
  assert.equal(canRepairPort({ phase: 'movement', engineer: true, spAvailable: 0 }).ok, false)
  assert.equal(canRepairPort({ phase: 'movement', engineer: true, spAvailable: 1, repairedThisTurn: true }).ok, false)
  assert.equal(canRepairPort({ phase: 'exploitation', engineer: true, spAvailable: 1 }).ok, false)

  assert.deepEqual(repairPort(port({ hits: 2 })), { port: port({ hits: 1 }), spSpent: 1 })
})

test('9.14h 夺取港口：控制方变更；命中/容量是否重置原文未说，保留并登记留白', () => {
  const captured = capturePort(port({ hits: 2 }), 'soviet')
  assert.equal(captured.control, 'soviet')
  assert.equal(captured.hits, 2)
  assert.equal(captured.blank, 'port-capture-reset')
})

test('18.4f LST 港口不可轰炸、敌方可攻击单位进入即摧毁', () => {
  assert.equal(portIsBombardable({ lstPort: false }), true)
  assert.equal(portIsBombardable({ lstPort: true }), false)
  assert.equal(lstPortDestroyedOnEnemyEntry({ lstPort: true }), true)
  assert.equal(lstPortDestroyedOnEnemyEntry({ lstPort: false }), false)
})
