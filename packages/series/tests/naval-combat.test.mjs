import assert from 'node:assert/strict'
import { test } from 'node:test'
import {
  antiShipTargetRule, antiShipVolleyStrength, canNavalBombard, canTargetShipThisPhase,
  hexShipAa, navalGroundBarrageResult, resolveShipBombardVsCoastalArtillery, torpedoBomberTargetAllowed,
} from '../src/naval/combat.ts'

// OCS v4.3 18.3 海军战斗与舰炮支援。

test('18.3a/10.0e-C/E 海军轰炸只在移动/反应/进击的轰炸环节，战斗阶段禁止', () => {
  const base = { source: 'ship', target: 'groundUnit', usedBarrageThisPhase: false, usedGroundBarrageThisTurn: false }
  assert.equal(canNavalBombard({ phase: 'movement', ...base }).ok, true)
  assert.equal(canNavalBombard({ phase: 'reaction', ...base }).ok, true)
  assert.equal(canNavalBombard({ phase: 'exploitation', ...base }).ok, true)
  assert.equal(canNavalBombard({ phase: 'combat', ...base }).ok, false)
})

test('18.3a 每舰每阶段一次；18.3a-B 每舰每回合对地面单位一次', () => {
  assert.equal(canNavalBombard({ phase: 'movement', source: 'ship', target: 'groundUnit', usedBarrageThisPhase: true }).ok, false)
  assert.equal(canNavalBombard({ phase: 'movement', source: 'ship', target: 'groundUnit', usedGroundBarrageThisTurn: true }).ok, false)
  // 设施目标不受 18.3a-B 的「对地面单位」限制；🔶 原文未裁定设施是否属于地面目标，登记留白。
  const facility = canNavalBombard({ phase: 'movement', source: 'ship', target: 'facility', usedGroundBarrageThisTurn: true })
  assert.equal(facility.ok, true)
  assert.equal(facility.blank, 'naval-facility-turn-limit')
})

test('18.3g 岸防火炮：对舰不耗补且不得同时对地；对地按正常火炮规则并耗补', () => {
  assert.equal(canNavalBombard({ phase: 'movement', source: 'coastalArtillery', target: 'ship' }).ok, true)
  assert.equal(canNavalBombard({
    phase: 'movement', source: 'coastalArtillery', target: 'ship', usedGroundBarrageThisTurn: true,
  }).ok, false)
  assert.equal(canNavalBombard({ phase: 'movement', source: 'coastalArtillery', target: 'groundUnit' }).ok, false)
  assert.equal(canNavalBombard({ phase: 'combat', source: 'coastalArtillery', target: 'groundUnit' }).ok, true)
  assert.equal(canNavalBombard({
    phase: 'combat', source: 'coastalArtillery', target: 'groundUnit', usedAgainstShipsThisPhase: true,
  }).ok, false)
})

test('18.3b Charts 对地减损：1/2 与 [1/2] 改 DG、1 改 1/2、2 改 1；设施不降效', () => {
  assert.deepEqual(navalGroundBarrageResult('1/2', 'groundUnit'), { code: 'DG', converted: true })
  assert.deepEqual(navalGroundBarrageResult('[1/2]', 'groundUnit'), { code: 'DG', converted: true })
  assert.deepEqual(navalGroundBarrageResult('1', 'groundUnit'), { code: '1/2', converted: true })
  assert.deepEqual(navalGroundBarrageResult('2', 'groundUnit'), { code: '1', converted: true })
  assert.deepEqual(navalGroundBarrageResult('DG', 'groundUnit'), { code: 'DG', converted: false })
  assert.deepEqual(navalGroundBarrageResult('1', 'facility'), { code: '1', converted: false })
})

test('18.3c 反舰强度：飞机轰炸值 ×2，汇总后除以目标防护值（未印 = 1）', () => {
  assert.equal(antiShipVolleyStrength([{ source: 'air', bombardment: 4 }, { source: 'ship', bombardment: 6 }], 2), 7)
  assert.equal(antiShipVolleyStrength([{ source: 'ship', bombardment: 6 }]), 6)
  assert.equal(antiShipVolleyStrength([{ source: 'coastalArtillery', bombardment: 3 }], 0.5), 6)
})

test('18.3c-D 舰船目标由攻击方选，登陆艇随机且整堆视为一艘；每舰每阶段只被选一次', () => {
  assert.deepEqual(antiShipTargetRule({ kind: 'ship' }), { selectBy: 'attacker' })
  assert.deepEqual(antiShipTargetRule({ kind: 'lst' }), { selectBy: 'random', consolidatedAsOneShip: true })
  assert.equal(canTargetShipThisPhase({ targetedThisPhase: false }).ok, true)
  assert.equal(canTargetShipThisPhase({ targetedThisPhase: true }).ok, false)
})

test('18.3e 鱼雷机只能炸舰、不能炸陆地；登陆艇是否算舰登记留白', () => {
  assert.equal(torpedoBomberTargetAllowed({ target: 'groundUnit' }).ok, false)
  assert.equal(torpedoBomberTargetAllowed({ target: 'facility' }).ok, false)
  assert.equal(torpedoBomberTargetAllowed({ target: 'ship' }).ok, true)
  const craft = torpedoBomberTargetAllowed({ target: 'landingCraft' })
  assert.equal(craft.ok, false)
  assert.equal(craft.blank, 'torpedo-vs-landingcraft')
  assert.equal(torpedoBomberTargetAllowed({ target: 'landingCraft', landingCraftCountsAsShip: true }).ok, true)
})

test('18.3f 舰船 AA 计入该格所有空军任务；同格多舰叠加方式未定，须注入', () => {
  assert.equal(hexShipAa([]).value, 0)
  assert.equal(hexShipAa([3]).value, 3)
  const stacked = hexShipAa([3, 4])
  assert.equal(stacked.ok, false)
  assert.equal(stacked.blank, 'ship-aa-stacking')
  assert.equal(hexShipAa([3, 4], (values) => values.reduce((a, b) => a + b, 0)).value, 7)
})

test('18.3g-C 舰船炸岸防火炮：视为有观察员；军力损失摧毁单位，DG 忽略', () => {
  assert.deepEqual(resolveShipBombardVsCoastalArtillery({ stepLoss: 1 }), { destroyed: true, dgIgnored: false })
  assert.deepEqual(resolveShipBombardVsCoastalArtillery({ dg: true }), { destroyed: false, dgIgnored: true })
})
