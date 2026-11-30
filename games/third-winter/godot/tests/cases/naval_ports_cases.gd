extends RefCounted

## OCS v4.3 §19.0a–f 港口与海运。
## TypeScript 对照：packages/series/tests/naval-ports.test.mjs 与 naval-sealift.test.mjs。

const Ports := preload("res://scripts/rules/series/naval/ports.gd")
const Sealift := preload("res://scripts/rules/series/naval/sealift.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_capacity(expect)
	_test_capacity_units(expect)
	_test_shutdown(expect)
	_test_single_unit(expect)
	_test_ledger(expect)
	_test_hits(expect)
	_test_reduce(expect)
	_test_repair(expect)
	_test_supply_sources(expect)
	_test_port_kind(expect)
	_test_sealift_cost(expect)
	_test_can_sealift(expect)
	_test_sealift_ledger(expect)


## 19.0a：容量 = 印值 SP × 4T × 降容比例；命中 4 次后约 1/5；LST 港口固定 1SP。
static func _test_capacity(expect: Callable) -> void:
	expect.call(Ports.port_capacity_t({"printedCapacitySp": 4}) == 16, "无命中 4SP = 16T")
	expect.call(Ports.port_capacity_t({"printedCapacitySp": 4, "hits": 2}) == 10, "命中 2 次降至 10T")
	expect.call(Ports.port_capacity_t({"printedCapacitySp": 4, "hits": 4}) == 3, "命中上限降至 3T")
	expect.call(Ports.port_capacity_t({"printedCapacitySp": 9, "lstPort": true}) == 4, "LST 港口固定 1SP")


## 19.0a：SP 容量按 4T/SP 换算，允许半 SP。
static func _test_capacity_units(expect: Callable) -> void:
	expect.call(Ports.port_capacity_sp({"printedCapacitySp": 1}) == 1, "1SP 港口为 1SP")
	expect.call(Ports.port_capacity_sp({"printedCapacitySp": 1, "hits": 2}) == 0.5,
		"命中 2 次的 1SP 港口为 0.5SP")


## 19.0a/4.5a：敌 ZOC 关闭港口；海运豁免未抵消 ZOC，港口补给不豁免。
static func _test_shutdown(expect: Callable) -> void:
	expect.call(Ports.port_shutdown({"rawEnemyZoc": true}), "敌 ZOC 关闭港口")
	var shipping := Ports.port_capacity_for_action({"printedCapacitySp": 4, "action": "sealift",
		"rawEnemyZoc": true, "zocNegated": true})
	expect.call(shipping == 0, "海运不受抵消后 ZOC 影响但仍归零")
	var supply := Ports.port_capacity_for_action({"printedCapacitySp": 4, "action": "trace",
		"rawEnemyZoc": true, "zocNegated": true})
	expect.call(supply == 16, "港口补给在 ZOC 被抵消后恢复容量")


## 19.0a：容量用满时，仍允许一个单独战斗单位使用港口。
static func _test_single_unit(expect: Callable) -> void:
	var empty := Ports.empty_port_ledger()
	var exception := Ports.can_use_port_capacity({"port": {"printedCapacitySp": 1},
		"ledger": empty, "cargoT": 4.5, "cargoIsSingleCombatUnit": true})
	expect.call(exception.ok and exception.singleUnitException == true, "单战斗单位例外放行")
	expect.call(not Ports.can_use_port_capacity({"port": {"printedCapacitySp": 1},
		"ledger": empty, "cargoT": 5, "cargoIsSingleCombatUnit": false}).ok, "超出容量拒绝")
	expect.call(not empty.singleUnitExceptionUsed, "判定不改写原账本")


## 19.0a：装货与卸货分别记账，单单位例外一次性。
static func _test_ledger(expect: Callable) -> void:
	var loaded := Ports.port_ledger_after_usage(Ports.empty_port_ledger(),
		{"direction": "load", "cargoT": 3})
	expect.call(loaded.loadUsedT == 3 and loaded.unloadUsedT == 0, "装货记 loadUsedT")
	var both := Ports.port_ledger_after_usage(loaded, {"direction": "unload", "cargoT": 1})
	expect.call(both.loadUsedT == 3 and both.unloadUsedT == 1, "卸货记 unloadUsedT")
	var exception := Ports.port_ledger_after_usage(both, {"direction": "load", "cargoT": 0,
		"singleUnitException": true})
	expect.call(exception.singleUnitExceptionUsed, "单单位例外记账")


## 19.0b：命中上限 4，超过夹取。
static func _test_hits(expect: Callable) -> void:
	expect.call(Ports.port_max_hits() == 4, "港口命中上限 4")
	expect.call(Ports.port_after_hits({"hits": 0}, 2).hits == 2, "命中累计")
	expect.call(Ports.port_after_hits({"hits": 2}, 9).hits == 4, "命中超过上限夹取")


## 19.0c：移动阶段由未移动的 1RE+ 战斗单位或工兵降容。
static func _test_reduce(expect: Callable) -> void:
	expect.call(Ports.can_reduce_port({"phase": "movement",
		"unit": {"re": 2, "mode": "combat"}}).ok, "战斗单位可降容")
	expect.call(not Ports.can_reduce_port({"phase": "movement",
		"unit": {"re": 2, "mode": "move"}}).ok, "移动模式不能降容")
	expect.call(not Ports.can_reduce_port({"phase": "movement",
		"unit": {"re": 0, "mode": "combat"}}).ok, "0RE 非工兵不能降容")
	expect.call(Ports.can_reduce_port({"phase": "movement",
		"unit": {"re": 0, "mode": "combat", "engineer": true}}).ok, "工兵可降容")
	expect.call(not Ports.can_reduce_port({"phase": "movement",
		"unit": {"re": 2, "mode": "combat", "moved": true}}).ok, "移动过的单位不能降容")
	expect.call(not Ports.can_reduce_port({"phase": "movement", "reducedThisTurn": true,
		"unit": {"re": 2, "mode": "combat"}}).ok, "每港口每回合一次")


## 19.0d：工兵 + 1SP 在移动阶段修理，命中减 1。
static func _test_repair(expect: Callable) -> void:
	expect.call(Ports.can_repair_port({"phase": "movement", "engineer": true,
		"spAvailable": 1}).ok, "工兵与 SP 齐备可修理")
	expect.call(not Ports.can_repair_port({"phase": "movement", "engineer": false,
		"spAvailable": 1}).ok, "无工兵拒绝")
	expect.call(not Ports.can_repair_port({"phase": "movement", "engineer": true,
		"spAvailable": 0}).ok, "无 SP 拒绝")
	expect.call(not Ports.can_repair_port({"phase": "movement", "engineer": true,
		"spAvailable": 1, "repairedThisTurn": true}).ok, "每港口每回合一次")
	var repaired := Ports.port_after_repair({"hits": 2}, {})
	expect.call(repaired.port.hits == 1 and repaired.spSpent == 1, "修理后命中 -1 并耗 1SP")


## 19.0e：健康且未被关闭的港口可作为补给源；9.14h 夺取重置需留白。
static func _test_supply_sources(expect: Callable) -> void:
	var ports := [
		{"hex": "a", "printedCapacitySp": 1, "isSupplySource": true},
		{"hex": "b", "printedCapacitySp": 2, "isSupplySource": true},
		{"hex": "c", "printedCapacitySp": 0, "isSupplySource": true},
		{"hex": "d", "printedCapacitySp": 4, "isSupplySource": true, "enemyZoc": true},
		{"hex": "e", "printedCapacitySp": 2, "isSupplySource": true, "negated": true},
	]
	var sources := Ports.port_supply_source_hexes(ports, {
		"enemyZocAt": func(port: Dictionary) -> bool: return port.get("enemyZoc") == true,
		"negatedAt": func(port: Dictionary) -> bool: return port.get("negated") == true,
	})
	expect.call(sources == ["a", "b", "e"], "补给源按容量与 ZOC 过滤")
	var captured := Ports.port_after_capture({"hits": 2, "control": "axis"}, "soviet")
	expect.call(captured.port.hits == 0 and captured.port.control == "soviet"
		and captured.blank == "port-capture-reset", "夺取重置登记留白")


## 18.4f：LST 港口不可轰炸，敌军进入即摧毁。
static func _test_port_kind(expect: Callable) -> void:
	expect.call(Ports.port_is_bombardable({}), "普通港口可轰炸")
	expect.call(not Ports.port_is_bombardable({"lstPort": true}), "LST 港口不可轰炸")
	expect.call(Ports.lst_port_destroyed_on_enemy_entry({"lstPort": true}), "LST 港口敌军进入即毁")
	expect.call(not Ports.lst_port_destroyed_on_enemy_entry({}), "普通港口不适用")


## 19.0f：海运按 4.7 RE 当量计费。
static func _test_sealift_cost(expect: Callable) -> void:
	expect.call(Sealift.sealift_cost([{"kind": "sp", "amount": 1.5},
		{"kind": "transportPoint", "size": 2},
		{"kind": "unit", "re": 3, "mobility": "leg", "moveMa": 4}]) == 5.0, "海运当量 5")


## 19.0f：只在移动阶段、两港可用、不涉敌 ZOC、不超两港容量。
static func _test_can_sealift(expect: Callable) -> void:
	var base := {"phase": "movement", "loadingPortUsable": true, "unloadingPortUsable": true,
		"loadingPortCapacityT": 10, "unloadingPortCapacityT": 10,
		"rawEnemyZoc": false, "zocNegated": false, "enemyCombatAtEndpoint": false,
		"cargo": [{"kind": "sp", "amount": 4}]}
	expect.call(Sealift.can_sealift(base).ok, "合规海运")
	expect.call(not Sealift.can_sealift(_with(base, "phase", "combat")).ok, "只在移动阶段")
	expect.call(not Sealift.can_sealift(_with(base, "loadingPortUsable", false)).ok, "装货港不可用拒绝")
	expect.call(not Sealift.can_sealift(_with(base, "unloadingPortUsable", false)).ok, "卸货港不可用拒绝")
	expect.call(not Sealift.can_sealift(_with(base, "rawEnemyZoc", true)).ok, "敌 ZOC 阻断海运")
	expect.call(not Sealift.can_sealift(_with(base, "enemyCombatAtEndpoint", true)).ok, "终点有敌战斗单位拒绝")
	expect.call(not Sealift.can_sealift(_with(base, "loadingPortCapacityT", 3)).ok, "超装货港容量拒绝")


## 19.0f：海运账本分别记录装/卸，使用量按当量累计。
static func _test_sealift_ledger(expect: Callable) -> void:
	var loaded := Sealift.sealift_ledger_after(Sealift.empty_sealift_ledger(),
		{"direction": "load", "cost": 5})
	var both := Sealift.sealift_ledger_after(loaded, {"direction": "unload", "cost": 2})
	expect.call(both.loadUsedT == 5 and both.unloadUsedT == 2, "海运装/卸分别记账")
	expect.call(Sealift.sealift_used_after(0, 3) == 3, "海运使用量累计")


static func _with(source: Dictionary, key: String, value: Variant) -> Dictionary:
	var copy := source.duplicate(true)
	copy[key] = value
	return copy
