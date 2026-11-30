extends RefCounted

## OCS v4.3 §12.9a–d — 特殊的补给，结构照搬 Smolensk：
##   · `trace-supply.ts` 的 `requiresTraceSupply(unit)` = `unit.isCombat`（12.9a/b）；
##   · `workbench-fuel.ts` 的燃料候选用同一判据过滤（12.9a 非战斗单位不需燃料）；
##   · `trace-supply.ts` 的 `UnitSupplyAssessment.status` 四档分类（非战斗 ⇒ `notRequired`）；
##   · `workbench-air.ts` 的 `airRefitPayDumps`：12.9c 整备只用图上补给 =
##     12.3a 直拖可达 ∪ 12.3b 指挥部投递可达。
## 判定在 `scripts/rules/series/supply_requirements.gd`；具体支付与状态写入留在作品层。

const SupplyRequirements := preload("res://scripts/rules/series/supply_requirements.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const SupplyPhase := preload("res://works/third-winter/rules/supply_phase.gd")

const WORK_SUPPLY_PATH := "res://works/third-winter/rules/supply_phase.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_requires_trace_supply(expect)
	_test_supply_status(expect)
	_test_refit_supply_sources(expect)
	_test_work_delegates(expect)


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("supply.special")
	expect.call(not clause.is_empty(), "规则集登记专门补给等级条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §12.9a–c", "专门补给条款覆盖 12.9a–c")
	expect.call(not SeriesRules.RULES.has("supply.special"), "仅 Godot 侧落地的专门补给不冒充两侧能力点")


static func _test_requires_trace_supply(expect: Callable) -> void:
	for kind: String in ["sp", "transport_point", "supply_extender", "hedgehog", "port", "air_base"]:
		var unit := {"combat": false, "noncombatKind": kind}
		expect.call(not SupplyRequirements.requires_trace_supply(unit),
			"12.9a 非战斗单位 %s 不需要追溯" % kind)
		expect.call(not SupplyRequirements.requires_fuel(unit),
			"12.9a 非战斗单位 %s 不需要燃料" % kind)
	expect.call(not SupplyRequirements.requires_trace_supply({"kind": "aircraft"}),
		"12.9c 飞机不按地面单位追溯（整备另算）")
	expect.call(not SupplyRequirements.requires_trace_supply({}), "空白单位不要求补给")
	expect.call(SupplyRequirements.requires_trace_supply({"combat": true}),
		"12.9b 战斗单位需要追溯补给")
	expect.call(SupplyRequirements.requires_trace_supply(
		{"combat": true, "kind": "hq", "headquarters": {"throwRange": 5}}),
		"12.9b 指挥部与战斗单位同口径（单位库里 HQ 记 combat=true）")
	expect.call(SupplyRequirements.requires_fuel({"combat": true, "kind": "hq"}),
		"12.9b 指挥部需要燃料补给")
	expect.call(not SupplyRequirements.requires_trace_supply(
		{"combat": false, "headquarters": {"throwRange": 5}}),
		"判据与 Smolensk requiresTraceSupply 一致：只认 combat，不另开 HQ 分支")


static func _test_supply_status(expect: Callable) -> void:
	var noncombat := {"combat": false, "noncombatKind": "sp"}
	expect.call(SupplyRequirements.supply_status(noncombat, false, true) == "notRequired",
		"12.9a 非战斗单位归类 notRequired（Smolensk UnitSupplyAssessment.status）")
	var combat := {"combat": true}
	expect.call(SupplyRequirements.supply_status(combat, true) == "inSupply",
		"12.9b 有追溯的战斗单位归类 inSupply")
	expect.call(SupplyRequirements.supply_status(combat, false, true) == "canEatOffTheMap",
		"12.6c 无追溯但可吃图上补给归类 canEatOffTheMap")
	expect.call(SupplyRequirements.supply_status(combat, false, false) == "outOfSupply",
		"12.6d 无追溯且无图上补给归类 outOfSupply")
	expect.call(SupplyRequirements.STATUS_NOT_REQUIRED == "notRequired"
		and SupplyRequirements.STATUS_IN_SUPPLY == "inSupply"
		and SupplyRequirements.STATUS_CAN_EAT_OFF_MAP == "canEatOffTheMap"
		and SupplyRequirements.STATUS_OUT_OF_SUPPLY == "outOfSupply",
		"状态常量与 Smolensk 状态字面一致")


static func _test_refit_supply_sources(expect: Callable) -> void:
	expect.call(SupplyRequirements.refit_supply_sources(["A"], ["B"]) == ["A", "B"],
		"12.9c 整备来源 = 12.3a 直拖 ∪ 12.3b HQ 投递")
	expect.call(SupplyRequirements.refit_supply_sources(["A"], ["A", "B"]) == ["A", "B"],
		"12.9c 两路来源合并去重")
	expect.call(SupplyRequirements.refit_supply_sources(["A"], []).size() == 1,
		"12.9c 直拖可达即可整备")
	expect.call(SupplyRequirements.refit_supply_sources([], []).is_empty(),
		"12.9c 没有图上补给站不能整备：抽象追溯不算图上补给")


static func _test_work_delegates(expect: Callable) -> void:
	var source := FileAccess.get_file_as_string(WORK_SUPPLY_PATH)
	expect.call(source.contains("res://scripts/rules/series/supply_requirements.gd"),
		"作品补给阶段引用通规专门补给模块")
	expect.call(source.contains("SupplyRequirements.requires_trace_supply"),
		"作品补给阶段用通规判定筛选需要追溯的战斗单位与指挥部")
	expect.call(SupplyPhase.requires_supply({"combat": true}), "作品补给阶段公开通规的补给需求判定")
	expect.call(not SupplyPhase.requires_supply({"combat": false, "noncombatKind": "sp"}),
		"作品补给阶段不改写非战斗单位免补给")
