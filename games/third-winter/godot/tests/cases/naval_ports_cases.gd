extends RefCounted

## OCS v4.3 §19.0a–e 港口容量、伤害、修理与补给源；§18.4f LST 港口。
## TypeScript 对照：packages/series/tests/naval-ports.test.mjs（9 条，逐条对应）。

const Ports := preload("res://scripts/rules/series/naval/ports.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_capacity(expect)
	_test_damage_track(expect)
	_test_shutdown(expect)
	_test_shared_capacity(expect)
	_test_single_unit(expect)
	_test_supply_sources(expect)
	_test_reduce_repair(expect)
	_test_capture(expect)
	_test_port_kind(expect)


## 19.0b：命中 0–4 按 100/80/60/40/20% 降容并取整到最近 T；上限 4。
static func _test_capacity(expect: Callable) -> void:
	expect.call(Ports.port_capacity_t(_port()) == 4, "无命中 1SP = 4T")
	expect.call(Ports.port_capacity_t(_port({"hits": 1})) == 3, "命中 1 次约 3T")
	expect.call(Ports.port_capacity_t(_port({"hits": 2})) == 2, "命中 2 次约 2T")
	expect.call(Ports.port_capacity_t(_port({"hits": 3})) == 2, "命中 3 次约 2T")
	expect.call(Ports.port_capacity_t(_port({"hits": 4})) == 1, "命中上限约 1T")
	expect.call(Ports.port_capacity_sp(_port({"hits": 2})) == 0.5, "命中 2 次为 0.5SP")
	expect.call(Ports.port_max_hits() == 4, "港口命中上限 4")
	expect.call(Ports.port_after_hits(_port(), 9).hits == 4, "命中超过上限夹取")


## 19.0b：有专属伤害记录轨的港口按记录轨，不用通用百分比。
static func _test_damage_track(expect: Callable) -> void:
	var tracked := _port({"printedCapacitySp": 5, "hits": 2,
		"damageTrack": [10, 8, 6, 4, 2]})
	expect.call(Ports.port_capacity_t(tracked) == 6, "记录轨按命中取 6T")


## 19.0a：港口格敌方 ZOC 停运容量为 0；追溯补给可用己方单位抵消，海运不可抵消。
static func _test_shutdown(expect: Callable) -> void:
	expect.call(Ports.port_shutdown({"enemyZoc": true}), "敌 ZOC 关闭港口")
	expect.call(Ports.port_capacity_for_action({"port": _port(), "enemyZoc": true,
		"action": "sealift"}) == 0, "海运遇敌 ZOC 容量归零")
	expect.call(Ports.port_capacity_for_action({"port": _port(), "enemyZoc": true,
		"zocNegatedByFriendly": true, "action": "sealift"}) == 0, "海运不可被抵消")
	expect.call(Ports.port_capacity_for_action({"port": _port(), "enemyZoc": true,
		"zocNegatedByFriendly": true, "action": "trace"}) == 4, "抵消后追溯补给恢复 4T")
	expect.call(Ports.port_capacity_for_action({"port": _port(), "enemyZoc": true,
		"action": "trace"}) == 0, "未抵消的追溯补给归零")


## 19.0a：装载与卸载共用一个阶段额度，不能同时装满同一 T。
static func _test_shared_capacity(expect: Callable) -> void:
	var ledger := Ports.port_ledger_after_usage(Ports.empty_port_ledger(),
		{"direction": "load", "cargoT": 4})
	expect.call(Ports.can_use_port_capacity({"port": _port({"printedCapacitySp": 2}),
		"ledger": ledger, "cargoT": 4, "direction": "unload"}).ok, "装 4T 后仍可卸 4T")
	expect.call(not Ports.can_use_port_capacity({"port": _port({"printedCapacitySp": 2}),
		"ledger": ledger, "cargoT": 5, "direction": "unload"}).ok, "装 4T 后不能再卸 5T")
	expect.call(not Ports.can_use_port_capacity({"port": _port({"printedCapacitySp": 1}),
		"ledger": ledger, "cargoT": 1, "direction": "unload"}).ok, "1SP 港口装 4T 后无余额")


## 19.0a：容量 >0 时可单体超容一次，且该阶段不能再做其他装卸。
static func _test_single_unit(expect: Callable) -> void:
	var allowed := Ports.can_use_port_capacity({"port": _port(), "ledger": Ports.empty_port_ledger(),
		"cargoT": 6, "cargoIsSingleCombatUnit": true, "direction": "load"})
	expect.call(allowed.ok and allowed.singleUnitException == true, "单体超容例外放行")
	var ledger := Ports.port_ledger_after_usage(Ports.empty_port_ledger(),
		{"direction": "load", "cargoT": 6, "singleUnitException": true})
	expect.call(not Ports.can_use_port_capacity({"port": _port(), "ledger": ledger,
		"cargoT": 1, "direction": "unload"}).ok, "例外使用后不能再装卸")
	expect.call(not Ports.can_use_port_capacity({"port": _port(), "ledger": Ports.empty_port_ledger(),
		"cargoT": 6, "cargoIsSingleCombatUnit": false, "direction": "load"}).ok, "非单体不能超容")


## 19.0e：补给源须由剧本指定；容量 <1SP 或停运则失去资格。
static func _test_supply_sources(expect: Callable) -> void:
	var listed := _port({"hex": "p", "isSupplySource": true})
	expect.call(Ports.port_supply_source_hexes([listed]) == ["p"], "指定港口作为补给源")
	expect.call(Ports.port_supply_source_hexes([listed,
		_port({"hex": "q", "isSupplySource": false})]) == ["p"], "未指定港口不算补给源")
	expect.call(Ports.port_supply_source_hexes([_port({"isSupplySource": true, "hits": 1})]).is_empty(),
		"容量 <1SP 失去资格")
	expect.call(Ports.port_supply_source_hexes([listed], {
		"enemyZocAt": func(_port_value: Dictionary) -> bool: return true}).is_empty(),
		"停运失去资格")
	expect.call(Ports.port_supply_source_hexes([listed], {
		"enemyZocAt": func(_port_value: Dictionary) -> bool: return true,
		"negatedAt": func(_port_value: Dictionary) -> bool: return true}) == ["p"],
		"ZOC 被抵消后恢复资格")


## 19.0c/d：主动缩减与修理：仅移动阶段、每港每回合一次、修理 1SP。
static func _test_reduce_repair(expect: Callable) -> void:
	var rival := {"re": 1, "mode": "combat", "moved": false}
	expect.call(Ports.can_reduce_port({"phase": "movement", "unit": rival}).ok, "1RE 战斗单位可降容")
	expect.call(not Ports.can_reduce_port({"phase": "reaction", "unit": rival}).ok, "反应阶段不能降容")
	expect.call(not Ports.can_reduce_port({"phase": "movement",
		"unit": {"re": 0, "mode": "combat", "moved": false}}).ok, "0RE 非工兵不能降容")
	expect.call(not Ports.can_reduce_port({"phase": "movement",
		"unit": {"re": 1, "mode": "combat", "moved": true}}).ok, "移动过的单位不能降容")
	expect.call(not Ports.can_reduce_port({"phase": "movement", "unit": rival,
		"reducedThisTurn": true}).ok, "每港口每回合一次")
	expect.call(Ports.can_reduce_port({"phase": "movement",
		"unit": {"re": 0, "mode": "move", "moved": false, "engineer": true}}).ok, "工兵不受 RE 与模式限制")
	expect.call(Ports.can_repair_port({"phase": "movement", "engineer": true,
		"spAvailable": 1}).ok, "工兵 + 1SP 可修理")
	expect.call(not Ports.can_repair_port({"phase": "movement", "engineer": false,
		"spAvailable": 1}).ok, "无工兵不能修理")
	expect.call(not Ports.can_repair_port({"phase": "movement", "engineer": true,
		"spAvailable": 0}).ok, "无 SP 不能修理")
	expect.call(not Ports.can_repair_port({"phase": "movement", "engineer": true,
		"spAvailable": 1, "repairedThisTurn": true}).ok, "每港口每回合一次修理")
	expect.call(not Ports.can_repair_port({"phase": "exploitation", "engineer": true,
		"spAvailable": 1}).ok, "非移动阶段不能修理")
	var repaired := Ports.port_after_repair(_port({"hits": 2}))
	expect.call(repaired.port.hits == 1 and repaired.spSpent == 1, "修理后命中 -1 并耗 1SP")


## 9.14h：夺取港口控制方变更；命中/容量是否重置原文未说，保留原值并登记留白。
static func _test_capture(expect: Callable) -> void:
	var captured := Ports.port_after_capture(_port({"hits": 2}), "soviet")
	expect.call(captured.port.control == "soviet", "控制方变更")
	expect.call(captured.port.hits == 2, "命中保留原值")
	expect.call(captured.blank == "port-capture-reset", "重置问题登记留白")


## 18.4f：LST 港口不可轰炸，敌方可攻击单位进入即摧毁。
static func _test_port_kind(expect: Callable) -> void:
	expect.call(Ports.port_is_bombardable({"lstPort": false}), "普通港口可轰炸")
	expect.call(not Ports.port_is_bombardable({"lstPort": true}), "LST 港口不可轰炸")
	expect.call(Ports.lst_port_destroyed_on_enemy_entry({"lstPort": true}), "LST 港口敌军进入即毁")
	expect.call(not Ports.lst_port_destroyed_on_enemy_entry({"lstPort": false}), "普通港口不适用")


static func _port(patch := {}) -> Dictionary:
	var port := {"hex": "p", "control": "axis", "printedCapacitySp": 1, "hits": 0}
	port.merge(patch, true)
	return port
