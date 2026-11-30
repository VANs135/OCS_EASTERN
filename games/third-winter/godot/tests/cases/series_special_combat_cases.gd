extends RefCounted

## OCS v4.3 §9.14b/d/e/f — 特殊战斗：补给站被攻、延补队崩溃、环形工事与空军基地被夺取。
## 判定上提到 `scripts/rules/series/special_combat.gd`；格号、骰序、控制记录与作品例外留在作品层。

const SpecialCombat := preload("res://scripts/rules/series/special_combat.gd")
const SeriesCapture := preload("res://scripts/rules/series/capture.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const WorkCapture := preload("res://works/third-winter/rules/capture.gd")
const WorkExtender := preload("res://works/third-winter/rules/extender.gd")

const WORK_CAPTURE_PATH := "res://works/third-winter/rules/capture.gd"
const WORK_EXTENDER_PATH := "res://works/third-winter/rules/extender.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_entry(expect)
	_test_dump(expect)
	_test_extender(expect)
	_test_hedgehog(expect)
	_test_airbase(expect)
	_test_work_delegates(expect)


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("combat.special")
	expect.call(not clause.is_empty(), "规则集登记特殊战斗条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §9.14b–f", "特殊战斗条款覆盖 9.14b–f")
	expect.call(not SeriesRules.RULES.has("combat.special"), "仅 Godot 侧落地的特殊战斗不冒充两侧能力点")


static func _test_entry(expect: Callable) -> void:
	expect.call(not SpecialCombat.requires_attack_capable_entry({}), "空目标格不要求可攻击单位")
	expect.call(SpecialCombat.requires_attack_capable_entry({"dump": {"tokens": 3}}),
		"有敌方补给站时进入需要可攻击单位")
	expect.call(SpecialCombat.requires_attack_capable_entry({"transports": ["t1"]}),
		"有敌方运输队时进入需要可攻击单位")
	expect.call(SpecialCombat.requires_attack_capable_entry({"hedgehog": {"level": 2}}),
		"有敌方环形工事时进入需要可攻击单位")
	expect.call(SpecialCombat.requires_attack_capable_entry({"airBase": true}),
		"有敌方空军基地时进入需要可攻击单位")
	expect.call(SpecialCombat.requires_attack_capable_entry({"aircraft": [{"id": "a1"}]}),
		"有敌方停机飞机时进入需要可攻击单位")


static func _test_dump(expect: Callable) -> void:
	for die: int in range(1, 7):
		expect.call(SpecialCombat.dump_capture(7, die) == SeriesCapture.dump_settlement(7, die),
			"9.14b 补给站夺取复用通规夺取表 · 骰 %d" % die)


static func _test_extender(expect: Callable) -> void:
	expect.call(SpecialCombat.extender_destination_allowed({"distance": 3, "reach": 3,
		"hasTrace": true, "sameHex": false}), "9.14d 射程内且有补给的格可作崩溃落点")
	expect.call(not SpecialCombat.extender_destination_allowed({"distance": 4, "reach": 3,
		"hasTrace": true, "sameHex": false}), "9.14d 超出特殊拖取距离不可崩溃")
	expect.call(not SpecialCombat.extender_destination_allowed({"distance": 2, "reach": 3,
		"hasTrace": false, "sameHex": false}), "9.14d 落点必须拥有追溯补给")
	expect.call(not SpecialCombat.extender_destination_allowed({"distance": 0, "reach": 3,
		"hasTrace": true, "sameHex": true}), "9.14d 不能原地崩溃")
	expect.call(SpecialCombat.extender_collapses_on_entry(), "9.14d 可攻击单位进格时延补队必须崩溃")


static func _test_hedgehog(expect: Callable) -> void:
	var intact: Dictionary = SpecialCombat.hedgehog_after_capture(2, 0)
	expect.call(int(intact.level) == 2 and intact.captured == true, "9.14e 通规夺取后工事保持原级")
	var reduced: Dictionary = SpecialCombat.hedgehog_after_capture(2, 1)
	expect.call(int(reduced.level) == 1 and reduced.captured == true, "9.14e 作品可叠加夺取降级")
	var gone: Dictionary = SpecialCombat.hedgehog_after_capture(1, 1)
	expect.call(int(gone.level) == 0 and gone.captured == false, "9.14e 一级工事降级后不再存在")


static func _test_airbase(expect: Callable) -> void:
	expect.call(SpecialCombat.air_base_capture_loss(2, false, false), "9.14f 骰 2 的停机飞机损失")
	expect.call(SpecialCombat.air_base_capture_loss(4, true, false), "9.14f 激活飞机 +2")
	expect.call(SpecialCombat.air_base_capture_loss(4, false, true), "9.14f 战后 +2")
	expect.call(not SpecialCombat.air_base_capture_loss(7, false, false), "9.14f 骰 7 不损失")
	expect.call(SpecialCombat.aircraft_can_displace_to({"distance": 20, "printedRange": 10,
		"friendlyBase": true, "sameHex": false}), "9.14f 2 倍航程内的友方机场可接收")
	expect.call(not SpecialCombat.aircraft_can_displace_to({"distance": 21, "printedRange": 10,
		"friendlyBase": true, "sameHex": false}), "9.14f 超出 2 倍航程不可接收")
	expect.call(not SpecialCombat.aircraft_can_displace_to({"distance": 5, "printedRange": 10,
		"friendlyBase": false, "sameHex": false}), "9.14f 只能转移到友方机场")
	expect.call(not SpecialCombat.aircraft_can_displace_to({"distance": 0, "printedRange": 10,
		"friendlyBase": true, "sameHex": true}), "9.14f 飞机不能留在被夺取格")
	var lost: Dictionary = SpecialCombat.aircraft_after_capture({"active": true, "reduced": false}, true)
	expect.call(lost.active == false and lost.reduced == true, "9.14f 损失后飞机变为非激活且减编")
	var kept: Dictionary = SpecialCombat.aircraft_after_capture({"active": true, "reduced": false}, false)
	expect.call(kept.active == false and kept.reduced == false, "9.14f 无损失也变为非激活")


static func _test_work_delegates(expect: Callable) -> void:
	for die: int in range(1, 8):
		for active: bool in [false, true]:
			for after: bool in [false, true]:
				expect.call(WorkCapture.air_base_capture_loss(die, active, after)
					== SpecialCombat.air_base_capture_loss(die, active, after),
					"作品空军基地损失骰复用通规判定 · %d/%s/%s" % [die, str(active), str(after)])
	var capture_source := FileAccess.get_file_as_string(WORK_CAPTURE_PATH)
	expect.call(capture_source.contains("res://scripts/rules/series/special_combat.gd"),
		"作品夺取引用通规特殊战斗模块")
	expect.call(capture_source.contains("SpecialCombat.hedgehog_after_capture"),
		"作品工事夺取调用通规判定")
	expect.call(capture_source.contains("SpecialCombat.aircraft_can_displace_to"),
		"作品飞机位移调用通规判定")
	var extender_source := FileAccess.get_file_as_string(WORK_EXTENDER_PATH)
	expect.call(extender_source.contains("res://scripts/rules/series/special_combat.gd"),
		"作品延补队引用通规特殊战斗模块")
	expect.call(extender_source.contains("SpecialCombat.extender_destination_allowed"),
		"作品延补队崩溃调用通规判定")
