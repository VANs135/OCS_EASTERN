extends RefCounted

## OCS v4.3 §18.1 通用海军 / §18.2 航母（作品／剧本中立）。
## TypeScript 对照：packages/series/tests/naval-ships.test.mjs。

const Ships := preload("res://scripts/rules/series/naval/ships.gd")
const Carriers := preload("res://scripts/rules/series/naval/carriers.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_no_supply(expect)
	_test_stacking(expect)
	_test_terrain(expect)
	_test_phases(expect)
	_test_movement_budget(expect)
	_test_dg_cleanup(expect)
	_test_dg_transition(expect)
	_test_hit_transition(expect)
	_test_carrier_refit(expect)
	_test_carrier_bombard(expect)


## 18.1a、12.0：舰船（含登陆艇等海军单位）永远不需要补给。
static func _test_no_supply(expect: Callable) -> void:
	for kind: String in ["ship", "carrier", "landingCraft", "dukw", "lst"]:
		expect.call(not Ships.ship_needs_supply(kind), "%s 不需要补给" % kind)


## 18.1b、4.8c：数量不限，不得与敌方舰船或敌方战斗单位同格。
static func _test_stacking(expect: Callable) -> void:
	expect.call(Ships.ship_stacking_verdict({}).ok, "同格无敌方单位时允许")
	expect.call(not Ships.ship_stacking_verdict({"enemyShips": true}).ok, "不能与敌方舰船同格")
	expect.call(not Ships.ship_stacking_verdict({"enemyCombatUnits": true}).ok, "不能与敌方战斗单位同格")
	expect.call(Ships.ship_stacking_verdict({"enemyShips": false, "enemyCombatUnits": false}).ok,
		"敌方非战斗单位与空军不影响堆叠")


## 18.1c：舰船只能进全海域格；登陆艇可进沿海格与河口相邻格。
static func _test_terrain(expect: Callable) -> void:
	expect.call(Ships.ship_terrain_allowed({"kind": "ship", "isAllSeaHex": true}).ok, "舰船进入全海域格")
	var coastal := Ships.ship_terrain_allowed({"kind": "ship", "isAllSeaHex": false, "isCoastalHex": true})
	expect.call(not coastal.ok and coastal.blank == "sea-hex-definitions", "舰船进入沿海格登记留白")
	expect.call(Ships.ship_terrain_allowed({"kind": "landingCraft", "isAllSeaHex": false,
		"isCoastalHex": true}).ok, "登陆艇进入沿海格")
	expect.call(Ships.ship_terrain_allowed({"kind": "dukw", "isAllSeaHex": false,
		"isRiverMouthAdjacent": true}).ok, "DUKW 进入河口相邻格")
	expect.call(not Ships.ship_terrain_allowed({"kind": "lst", "isAllSeaHex": false}).ok,
		"登陆艇不能进入普通陆地格")


## 18.1e：移动／反应／进击阶段可移动，每格 1MP。
static func _test_phases(expect: Callable) -> void:
	expect.call(Ships.can_naval_move_in_phase({"phase": "movement", "side": "soviet",
		"actingSide": "soviet"}).ok, "本方移动阶段可移动")
	expect.call(Ships.can_naval_move_in_phase({"phase": "reaction", "side": "soviet",
		"actingSide": "axis"}).ok, "反应阶段由非阶段玩家移动")
	expect.call(not Ships.can_naval_move_in_phase({"phase": "reaction", "side": "soviet",
		"actingSide": "soviet"}).ok, "反应阶段阶段玩家不能移动")
	expect.call(Ships.can_naval_move_in_phase({"phase": "exploitation", "side": "soviet",
		"actingSide": "soviet"}).ok, "进击阶段可移动")
	expect.call(not Ships.can_naval_move_in_phase({"phase": "combat", "side": "soviet",
		"actingSide": "soviet"}).ok, "战斗阶段不能移动")
	expect.call(Ships.ship_step_cost() == 1, "每格 1MP")


## 18.1f：普通 20、慢速 10；受损单舰转慢速，受损多舰保持原速。
static func _test_movement_budget(expect: Callable) -> void:
	expect.call(Ships.ship_movement_budget({"speedClass": "fast", "damage": "none"}) == 20, "普通舰 20")
	expect.call(Ships.ship_movement_budget({"speedClass": "slow", "damage": "none"}) == 10, "慢速舰 10")
	expect.call(Ships.ship_movement_budget({"speedClass": "fast", "damage": "damaged"}) == 10,
		"受损单舰转慢速")
	expect.call(Ships.ship_movement_budget({"speedClass": "fast", "damage": "damaged",
		"multiShip": true}) == 20, "受损多舰保持原速")
	expect.call(Ships.ship_movement_budget({"speedClass": "fast", "damage": "sunk"}) == 0, "沉没舰 0")


## 18.1d：DG 只在清理阶段清除，且不改变印刷数值。
static func _test_dg_cleanup(expect: Callable) -> void:
	expect.call(Ships.clear_ship_dg_in_cleanup({"phase": "cleanup", "dg": true}), "清理阶段清除 DG")
	expect.call(not Ships.clear_ship_dg_in_cleanup({"phase": "movement", "dg": true}),
		"移动阶段不清除 DG")


## 18.3d-C：第一次 DG 只放标记；第二次 DG 转为一次命中。
static func _test_dg_transition(expect: Callable) -> void:
	var first := Ships.ship_after_dg(_ship())
	expect.call(not first.convertedToHit and first.ship.dg == true and first.ship.damage == "none",
		"第一次 DG 只放标记")
	var second := Ships.ship_after_dg(_ship({"dg": true}))
	expect.call(second.convertedToHit and second.ship.damage == "damaged",
		"第二次 DG 转为一次命中")


## 18.3d-A：第一次命中翻面并附带 DG，第二次沉没；受损舰不可修理。
static func _test_hit_transition(expect: Callable) -> void:
	var first := Ships.ship_after_hit(_ship())
	expect.call(not first.sunk and first.ship.damage == "damaged" and first.ship.dg == true
		and first.dgApplied, "第一次命中翻面并附带 DG")
	var second := Ships.ship_after_hit(_ship({"damage": "damaged"}))
	expect.call(second.sunk and second.ship.damage == "sunk", "第二次命中沉没")
	expect.call(not Ships.ship_repairable(), "受损舰不可修理")


## 18.2b：正常按容量，受损只整备 2 架。
static func _test_carrier_refit(expect: Callable) -> void:
	expect.call(Carriers.carrier_refit_limit({"damage": "none", "capacity": 5}) == 5, "正常按印值容量")
	expect.call(Carriers.carrier_refit_limit({"damage": "damaged", "capacity": 5}) == 2, "受损只整备 2 架")
	expect.call(Carriers.can_carrier_refit({"damage": "none", "capacity": 2,
		"aircraftOnboard": 2}).ok, "未满载可整备")
	expect.call(not Carriers.can_carrier_refit({"damage": "none", "capacity": 2,
		"aircraftOnboard": 3}).ok, "超出容量拒绝")
	expect.call(not Carriers.can_carrier_refit({"damage": "damaged", "capacity": 5,
		"aircraftOnboard": 3}).ok, "受损航母超出 2 架拒绝")
	expect.call(not Carriers.can_carrier_refit({"damage": "none", "capacity": 2,
		"aircraftOnboard": 2, "typeAllowed": false}).ok, "机型不符拒绝")


## 18.2d：射程内有非航母水面舰时，水面舰不能炮击航母；岸防火炮不受限。
static func _test_carrier_bombard(expect: Callable) -> void:
	expect.call(not Carriers.surface_ship_may_bombard_carrier({"source": "ship",
		"nonCarrierSurfaceShipsInRange": true}).ok, "有非航母水面舰时不能炮击航母")
	expect.call(Carriers.surface_ship_may_bombard_carrier({"source": "ship",
		"nonCarrierSurfaceShipsInRange": false}).ok, "无非航母水面舰时允许")
	expect.call(Carriers.surface_ship_may_bombard_carrier({"source": "coastalArtillery",
		"nonCarrierSurfaceShipsInRange": true}).ok, "岸防火炮不受限")


static func _ship(overrides := {}) -> Dictionary:
	var ship := {"kind": "ship", "side": "axis", "hex": "h", "speedClass": "fast", "damage": "none"}
	ship.merge(overrides, true)
	return ship
