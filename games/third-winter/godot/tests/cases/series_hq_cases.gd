extends RefCounted

## OCS v4.3 §13.1 — 司令部（HQ）的通用资格：谁是司令部、当前模式能否投送补给、
## 投送距离按当前面从作品定义读取。部队番号、Kessel 与具体 HQ 表留在作品层。

const SeriesHq := preload("res://scripts/rules/series/hq.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")

const SERIES_PATH := "res://scripts/rules/series/hq.gd"
const WORK_SUPPLY_PATH := "res://works/third-winter/rules/dnieper_supply.gd"
const WORK_FUEL_PATH := "res://works/third-winter/rules/fuel.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_classification(expect)
	_test_throw(expect)
	_test_range(expect)
	_test_work_delegates(expect)


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("hq")
	expect.call(not clause.is_empty(), "规则集登记 HQ 条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §13.1a–d", "HQ 条款覆盖 13.1a–d")
	expect.call(not SeriesRules.RULES.has("hq"), "仅 Godot 侧落地的 HQ 条款不冒充两侧能力点")


static func _test_classification(expect: Callable) -> void:
	expect.call(SeriesHq.is_headquarters({"headquarters": {"throwRange": 10}}), "字典 headquarters 是司令部")
	expect.call(SeriesHq.is_headquarters({"headquarters": true}), "布尔 headquarters 是司令部")
	expect.call(not SeriesHq.is_headquarters({"combat": true}), "普通战斗单位不是司令部")
	expect.call(not SeriesHq.is_headquarters({}), "空算子不是司令部")


static func _test_throw(expect: Callable) -> void:
	var hq := {"headquarters": {"throwRange": 10}, "mode": "combat"}
	expect.call(SeriesHq.can_throw(hq), "战斗模式 HQ 可投送")
	hq["mode"] = "move"
	expect.call(SeriesHq.can_throw(hq), "移动模式 HQ 可投送")
	hq["mode"] = "strat"
	expect.call(not SeriesHq.can_throw(hq), "战略模式 HQ 不能投送")
	expect.call(not SeriesHq.can_throw({"combat": true, "mode": "combat"}), "非 HQ 不投送")


static func _test_range(expect: Callable) -> void:
	var definitions := {"hq:x": {"combatStats": {"dropRange": 10}, "moveStats": {"dropRange": 7}}}
	var hq := {"headquarters": {"throwRange": 10}, "definition": "hq:x", "mode": "combat"}
	expect.call(SeriesHq.delivery_range(hq, definitions) == 10.0, "战斗面取 combatStats.dropRange")
	hq["mode"] = "move"
	expect.call(SeriesHq.delivery_range(hq, definitions) == 7.0, "移动面取 moveStats.dropRange")
	var cached := {"headquarters": {"throwRange": 2}, "definition": "hq:missing", "mode": "combat"}
	expect.call(SeriesHq.delivery_range(cached, {}) == 2.0, "缺定义时退回缓存的 throwRange")
	var unknown := {"headquarters": {}, "definition": "hq:missing", "mode": "combat"}
	expect.call(SeriesHq.delivery_range(unknown, {}) == null, "既无印刷也无缓存时没有投送距离")


static func _test_work_delegates(expect: Callable) -> void:
	var supply_source := FileAccess.get_file_as_string(WORK_SUPPLY_PATH)
	expect.call(supply_source.contains("res://scripts/rules/series/hq.gd"), "作品补给引用通规 HQ 模块")
	expect.call(supply_source.contains("SeriesHq.can_throw"), "作品补给投送资格调用通规判定")
	expect.call(supply_source.contains("SeriesHq.delivery_range"), "作品投送距离调用通规判定")
	var fuel_source := FileAccess.get_file_as_string(WORK_FUEL_PATH)
	expect.call(fuel_source.contains("SeriesHq.is_headquarters"), "作品燃油复用通规 HQ 分类")
