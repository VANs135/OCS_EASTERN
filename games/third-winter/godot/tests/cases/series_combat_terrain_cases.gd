extends RefCounted

## OCS v4.3 §9.3–§9.4 通规战斗地形与反坦克：地形倍率按单位类别独立计算、
## 守方括号读作 ×1、攻方 ×2 遇同级或更高 AT 降为 ×1.5，都在
## `scripts/rules/series/combat_terrain.gd`；TTW 地形效果表留在作品层。

const SeriesCombat := preload("res://scripts/rules/series/combat_terrain.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const Constants := preload("res://scripts/rules/series/constants.gd")
const WorkCombat := preload("res://works/third-winter/rules/combat_terrain.gd")

const SERIES_PATH := "res://scripts/rules/series/combat_terrain.gd"
const WORK_PATH := "res://works/third-winter/rules/combat_terrain.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_constant(expect)
	_test_registration(expect)
	_test_class_and_columns(expect)
	_test_anti_tank(expect)
	_test_strength_halves(expect)
	_test_work_strength(expect)
	_test_work_delegates(expect)


static func _test_constant(expect: Callable) -> void:
	var entry: Dictionary = Constants.entry("combat.antiTank.downgradeFactor")
	expect.call(is_equal_approx(float(entry.get("value", -1)), 1.5), "契约常量登记 AT 降档 ×1.5")
	expect.call(str(entry.get("rule", "")) == "OCS v4.3 §9.4e", "AT 降档条款指向 OCS v4.3 §9.4e")
	expect.call((entry.get("overridableAt", null) as Array).is_empty(), "AT 降档为通规固定值")


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("combat.terrain")
	expect.call(not clause.is_empty(), "规则集登记战斗地形条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §9.3–§9.4", "战斗地形条款覆盖 9.3–9.4")
	expect.call(not SeriesRules.RULES.has("combat.terrain"), "仅 Godot 侧落地的战斗地形不冒充两侧能力点")


static func _test_class_and_columns(expect: Callable) -> void:
	expect.call(SeriesCombat.class_index("armor") == 0, "装甲取第 0 列")
	expect.call(SeriesCombat.class_index("mech") == 1, "机械化取第 1 列")
	expect.call(SeriesCombat.class_index("other") == 2, "其他取第 2 列")
	expect.call(SeriesCombat.class_index("unknown") == 2, "未知类别归入其他")
	expect.call(is_equal_approx(SeriesCombat.column_factor([2, 2, 1], "armor"), 2.0), "开阔地装甲攻方 ×2")
	expect.call(is_equal_approx(SeriesCombat.column_factor([2, 2, 1], "mech"), 2.0), "开阔地机步攻方 ×2")
	expect.call(is_equal_approx(SeriesCombat.column_factor([2, 2, 1], "other"), 1.0), "开阔地其他攻方 ×1")
	var open := {"attack": [2, 2, 1]}
	expect.call(is_equal_approx(SeriesCombat.entry_factor(open, false, "armor"), 1.0),
		"守方缺 defense 列读作 ×1（9.4d）")
	var forest := {"attack": [0.5, 1, 1], "defense": [0.5, 1, 1]}
	expect.call(is_equal_approx(SeriesCombat.entry_factor(forest, false, "armor"), 0.5), "守方按 defense 列取值")
	expect.call(is_equal_approx(SeriesCombat.column_factor(null, "armor"), 1.0), "缺列读作 ×1")
	expect.call(is_equal_approx(SeriesCombat.column_factor([null, 1, 1], "armor"), 1.0), "空列读作 ×1")


static func _test_anti_tank(expect: Callable) -> void:
	expect.call(is_equal_approx(SeriesCombat.anti_tank_factor(2.0, 2, 2), 1.5), "重 AT 对重 AT ×2 降为 ×1.5")
	expect.call(is_equal_approx(SeriesCombat.anti_tank_factor(2.0, 1, 2), 1.5), "轻 AT 遇重 AT 降为 ×1.5")
	expect.call(is_equal_approx(SeriesCombat.anti_tank_factor(2.0, 2, 1), 2.0), "重 AT 遇轻 AT 保持 ×2")
	expect.call(is_equal_approx(SeriesCombat.anti_tank_factor(2.0, 0, 2), 2.0), "无 AT 攻方不受降档")
	expect.call(is_equal_approx(SeriesCombat.anti_tank_factor(1.0, 2, 2), 1.0), "非 ×2 地形效果不受 AT 影响")


static func _test_strength_halves(expect: Callable) -> void:
	expect.call(SeriesCombat.step_loss_halves(true, 1, 4.0, false), "攻方任何步损减半")
	expect.call(not SeriesCombat.step_loss_halves(true, 0, 4.0, false), "攻方无步损不折半")
	expect.call(SeriesCombat.step_loss_halves(false, 2, 4.0, false), "守方步损达到印刷一半减半")
	expect.call(not SeriesCombat.step_loss_halves(false, 1, 4.0, false), "守方步损不足一半不折半")
	expect.call(not SeriesCombat.step_loss_halves(false, 2, 4.0, true), "炮兵师防御不叠步损减半")
	expect.call(is_equal_approx(SeriesCombat.supply_factor(true, true), 0.5), "断补 ×½")
	expect.call(is_equal_approx(SeriesCombat.supply_factor(false, false), 0.5), "无战斗补给 ×½")
	expect.call(is_equal_approx(SeriesCombat.supply_factor(false, true), 1.0), "有补给不折半")


static func _test_work_strength(expect: Callable) -> void:
	var base := {"attacking": true, "combatClass": "armor", "strength": 6, "printedRe": 4,
		"stepLoss": 0, "stepsLost": 0, "supplied": true}
	var open := _facts(base, {"terrain": "Open"})
	expect.call(is_equal_approx(WorkCombat.combat_strength(open), 12.0), "作品开阔地装甲攻方 ×2 行为不变")
	var at := _facts(base, {"terrain": "Open", "antiTank": 2, "enemyAntiTank": 2})
	expect.call(is_equal_approx(WorkCombat.combat_strength(at), 9.0), "作品 AT 降档后 ×1.5 行为不变")
	var forest := _facts(base, {"terrain": "Forest"})
	expect.call(is_equal_approx(WorkCombat.combat_strength(forest), 3.0), "作品森林装甲攻方 ×½ 行为不变")
	var defending := _facts({"attacking": false, "combatClass": "armor", "strength": 6, "printedRe": 4,
		"stepLoss": 0, "stepsLost": 0, "supplied": true}, {"terrain": "Forest"})
	expect.call(is_equal_approx(WorkCombat.combat_strength(defending), 3.0), "作品森林装甲守方按 defense 列")
	var hills := _facts({"attacking": false, "combatClass": "armor", "strength": 6, "printedRe": 4,
		"stepLoss": 0, "stepsLost": 0, "supplied": true}, {"terrain": "Hills"})
	expect.call(is_equal_approx(WorkCombat.combat_strength(hills), 6.0), "作品守方缺 defense 列读作 ×1")
	var minor := _facts(base, {"terrain": "minor-river"})
	expect.call(is_equal_approx(WorkCombat.combat_strength(minor), 3.0), "作品小河封冻前装甲攻方 ×½")
	var lost := _facts(base, {"terrain": "Open", "stepsLost": 1})
	expect.call(is_equal_approx(WorkCombat.combat_strength(lost), 6.0), "作品攻方步损减半行为不变")


static func _facts(base: Dictionary, overrides: Dictionary) -> Dictionary:
	var facts: Dictionary = base.duplicate(true)
	facts.merge(overrides, true)
	return facts


static func _test_work_delegates(expect: Callable) -> void:
	var work_source := FileAccess.get_file_as_string(WORK_PATH)
	expect.call(work_source.contains("res://scripts/rules/series/combat_terrain.gd"), "作品战斗地形引用通规模块")
	expect.call(work_source.contains("SeriesCombat."), "作品战斗强度调用通规判定")
	expect.call(not work_source.contains("const CLASS_INDEX"), "作品不再保留第二份类别索引")
	expect.call(not work_source.contains("terrain_factor = 1.5"), "作品不再写死 AT 降档值")
