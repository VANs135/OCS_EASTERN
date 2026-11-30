extends RefCounted

## OCS v4.3 §12.9a–c — 专门补给等级：非战斗单位不需要追溯或燃料补给；
## 指挥部与战斗单位一样需要补给；空军基地整备飞机需要图上补给（直拖或 HQ 投送）。
## 判定在 `scripts/rules/series/supply_requirements.gd`；具体支付与状态写入留在作品层。

const SupplyRequirements := preload("res://scripts/rules/series/supply_requirements.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const SupplyPhase := preload("res://works/third-winter/rules/supply_phase.gd")

const WORK_SUPPLY_PATH := "res://works/third-winter/rules/supply_phase.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_noncombat(expect)
	_test_combat_and_hq(expect)
	_test_refit_supply(expect)
	_test_work_delegates(expect)


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("supply.special")
	expect.call(not clause.is_empty(), "规则集登记专门补给等级条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §12.9a–c", "专门补给条款覆盖 12.9a–c")
	expect.call(not SeriesRules.RULES.has("supply.special"), "仅 Godot 侧落地的专门补给不冒充两侧能力点")


static func _test_noncombat(expect: Callable) -> void:
	for kind: String in ["sp", "transport_point", "supply_extender", "hedgehog", "port", "air_base"]:
		var unit := {"combat": false, "noncombatKind": kind}
		expect.call(not SupplyRequirements.requires_trace(unit), "12.9a 非战斗单位 %s 不需要追溯" % kind)
		expect.call(not SupplyRequirements.requires_fuel(unit), "12.9a 非战斗单位 %s 不需要燃料" % kind)
	expect.call(not SupplyRequirements.requires_trace({"kind": "aircraft", "combat": true}),
		"12.9c 飞机不需要追溯补给")
	expect.call(not SupplyRequirements.requires_trace({}), "普通空白单位不要求补给")


static func _test_combat_and_hq(expect: Callable) -> void:
	expect.call(SupplyRequirements.requires_trace({"combat": true}), "12.9b 战斗单位需要追溯补给")
	expect.call(SupplyRequirements.requires_trace({"combat": false, "headquarters": {"range": 5}}),
		"12.9b 指挥部与战斗单位一样需要补给")
	expect.call(SupplyRequirements.requires_fuel({"combat": true}), "战斗单位需要燃料补给")


static func _test_refit_supply(expect: Callable) -> void:
	expect.call(SupplyRequirements.refit_supply_methods() == ["direct", "hq"],
		"12.9c 整备只能用图上补给：直拖或 HQ 投送")
	expect.call(SupplyRequirements.refit_supply_allowed("direct"), "12.9c 允许直拖")
	expect.call(SupplyRequirements.refit_supply_allowed("hq"), "12.9c 允许 HQ 投送")
	expect.call(not SupplyRequirements.refit_supply_allowed("trace"), "12.9c 不允许抽象追溯补给")
	expect.call(not SupplyRequirements.refit_supply_allowed("none"), "12.9c 无来源不可整备")


static func _test_work_delegates(expect: Callable) -> void:
	var source := FileAccess.get_file_as_string(WORK_SUPPLY_PATH)
	expect.call(source.contains("res://scripts/rules/series/supply_requirements.gd"),
		"作品补给阶段引用通规专门补给模块")
	expect.call(source.contains("SupplyRequirements.requires_trace"),
		"作品补给阶段用通规判定筛选需要追溯的战斗单位与指挥部")
	expect.call(SupplyPhase.requires_supply({"combat": true}), "作品补给阶段公开通规的补给需求判定")
	expect.call(not SupplyPhase.requires_supply({"combat": false, "noncombatKind": "sp"}),
		"作品补给阶段不改写非战斗单位免补给")
