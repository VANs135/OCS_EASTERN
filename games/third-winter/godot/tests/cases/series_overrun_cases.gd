extends RefCounted

## OCS v4.3 §8.0–§8.1 通规突袭判定：3 MP 门槛、天气、攻方资格、目标与进格成本、
## 续走 ZOC／余量都在 `scripts/rules/series/overrun.gd`；08 与 01 作品层只回填
## 各自的错误码、消息和盘面字段，不保留第二份判定。

const SeriesOverrun := preload("res://scripts/rules/series/overrun.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const Constants := preload("res://scripts/rules/series/constants.gd")
const WorkOverrun := preload("res://works/third-winter/rules/overrun.gd")
const DnieperOverrun := preload("res://works/third-winter/rules/dnieper_overrun.gd")

const SERIES_PATH := "res://scripts/rules/series/overrun.gd"
const WORK_PATH := "res://works/third-winter/rules/overrun.gd"
const DNIPER_PATH := "res://works/third-winter/rules/dnieper_overrun.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_constant(expect)
	_test_registration(expect)
	_test_attacker(expect)
	_test_target_and_entry(expect)
	_test_continuation(expect)
	_test_work_delegates(expect)


static func _test_constant(expect: Callable) -> void:
	var entry: Dictionary = Constants.entry("overrun.costMp")
	expect.call(int(entry.get("value", -1)) == 3, "契约常量登记突袭 3 MP")
	expect.call(str(entry.get("rule", "")) == "OCS v4.3 §8.1a", "突袭成本条款指向 OCS v4.3 §8.1a")
	expect.call((entry.get("overridableAt", null) as Array).is_empty(), "突袭成本为通规固定值")
	expect.call(SeriesOverrun.cost_mp() == 3, "通规突袭成本读取为 3 MP")


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("overrun")
	expect.call(not clause.is_empty(), "规则集登记突袭条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §8.0–§8.1", "突袭条款覆盖 8.0–8.1")
	expect.call(not SeriesRules.RULES.has("overrun"), "仅 Godot 侧落地的突袭不冒充两侧能力点")


static func _test_attacker(expect: Callable) -> void:
	var attacker := _unit()
	expect.call(SeriesOverrun.attacker_refusal(attacker, "soviet") == "", "本方可攻击单位通过资格")
	expect.call(SeriesOverrun.attacker_refusal(attacker, "axis") == "attacker", "非本方单位被拒")
	expect.call(SeriesOverrun.attacker_refusal(_unit({"attackCapable": false}), "soviet") == "attacker",
		"不可攻击单位被拒")
	expect.call(SeriesOverrun.attacker_refusal(_unit({"combat": false}), "soviet") == "",
		"突袭资格默认不强制战斗面")
	expect.call(SeriesOverrun.attacker_refusal(_unit({"combat": false}), "soviet", true) == "attacker",
		"01 可要求战斗面资格")
	expect.call(SeriesOverrun.on_map_refusal(_unit({"hex": ""})) == "attacker", "不在盘面的攻方被拒")
	expect.call(SeriesOverrun.disorganized_refusal(_unit({"disorganized": true})) == "disorganized",
		"混乱单位被拒")
	expect.call(SeriesOverrun.mode_refusal(_unit({"mode": "strat"})) == "mode", "战略模式被拒")
	expect.call(SeriesOverrun.mode_refusal(_unit({"mode": "move"})) == "", "移动面允许突袭")
	expect.call(SeriesOverrun.reserve_refusal({"reserve": false}) == "reserve", "带预备字段即按预备处理")
	expect.call(SeriesOverrun.reaction_refusal(_unit()) == "reaction", "反应阶段未释放的单位被拒")
	expect.call(SeriesOverrun.exploitation_refusal(_unit()) == "exploit", "进击阶段无标记的单位被拒")
	expect.call(SeriesOverrun.exploitation_refusal(_unit({"released": true})) == "", "已释放预备可在进击突袭")
	expect.call(SeriesOverrun.moved_refusal("a1", ["a1"]) == "moved", "本阶段已动被拒")
	expect.call(SeriesOverrun.moved_refusal("a1", ["a1"], true) == "", "突袭余量续走不算重复已动")
	expect.call(SeriesOverrun.fuel_refusal(_unit({"mobility": "truck"})) == "fuel", "机械化未加油被拒")
	expect.call(SeriesOverrun.fuel_refusal(_unit({"mobility": "truck", "fueled": true})) == "", "已加油机械化放行")
	expect.call(SeriesOverrun.allowance_refusal(2) == "mp", "不足 3 MP 被拒")
	expect.call(SeriesOverrun.allowance_refusal(3.0) == "", "恰好 3 MP 放行")
	expect.call(SeriesOverrun.same_origin("", "x0"), "首枚攻方确定出发点")
	expect.call(not SeriesOverrun.same_origin("x1", "x0"), "攻方须从同一格出发")
	expect.call(SeriesOverrun.stack_start_refusal({"a1": "x0", "a2": "x8"}, "a2", "a1") == "stack_start",
		"本阶段开始不同堆的攻方被拒")
	expect.call(SeriesOverrun.origins_missing({"a1": "x0"}, "a2"), "缺少开始堆叠记录被拒")


static func _test_target_and_entry(expect: Callable) -> void:
	var neighbors := {"x0": ["x1"], "x1": ["x0", "x2"]}
	expect.call(SeriesOverrun.target_refusal("x0", "x1", neighbors, true) == "", "相邻敌格可作为目标")
	expect.call(SeriesOverrun.target_refusal("x0", "x2", neighbors, true) == "target", "非相邻格被拒")
	expect.call(SeriesOverrun.target_refusal("x0", "x1", neighbors, false) == "defender", "无守方被拒")
	expect.call(SeriesOverrun.target_refusal("x0", "x1", neighbors, true, true) == "enemy_source",
		"敌补给源格被拒")
	expect.call(SeriesOverrun.entry_refusal(3.0) == "", "3 MP 进格成本放行")
	expect.call(SeriesOverrun.entry_refusal(4) == "entry", "超过 3 MP 的进格成本被拒")
	expect.call(SeriesOverrun.entry_refusal("all") == "entry", "非数值进格成本被拒")
	expect.call(SeriesOverrun.entry_refusal(null) == "entry", "缺失进格成本被拒")
	expect.call(SeriesOverrun.weather_refusal("thaw") == "weather", "解冻天气禁止突袭")
	expect.call(SeriesOverrun.weather_refusal("freeze") == "", "非解冻天气放行")


static func _test_continuation(expect: Callable) -> void:
	expect.call(SeriesOverrun.march_refusal([], ["x1"]) == "path", "无攻方余量不能续走")
	expect.call(SeriesOverrun.march_refusal(["a1"], []) == "path", "空路线不能续走")
	expect.call(SeriesOverrun.march_refusal(["a1"], ["x1"]) == "", "有攻方与路线可续走")
	expect.call(SeriesOverrun.continuation_refusal({}) == "march", "已离场的攻方不能续走")
	expect.call(SeriesOverrun.continuation_refusal(_unit({"disorganized": true})) == "disorganized",
		"混乱单位不能续走")
	expect.call(SeriesOverrun.continuation_refusal(_unit({"mobility": "truck"})) == "fuel", "缺油机械化不能续走")
	expect.call(SeriesOverrun.path_blocked("x1", ["x1"], []), "敌战斗格阻断续走")
	expect.call(SeriesOverrun.path_blocked("x1", [], ["x1"]), "敌补给源阻断续走")
	expect.call(not SeriesOverrun.path_blocked("x1", ["x2"], []), "普通格放行")
	expect.call(SeriesOverrun.truck_zoc_blocked("truck", "x0", ["x0"]), "卡车停在未抵消 ZOC")
	expect.call(not SeriesOverrun.truck_zoc_blocked("leg", "x0", ["x0"]), "腿式不受 ZOC 停步限制")
	expect.call(SeriesOverrun.remaining_refusal(2, 3), "余量不足被拒")
	expect.call(not SeriesOverrun.remaining_refusal(3, 3), "余量恰好够走")


static func _test_work_delegates(expect: Callable) -> void:
	var work_source := FileAccess.get_file_as_string(WORK_PATH)
	expect.call(work_source.contains("res://scripts/rules/series/overrun.gd"), "08 突袭引用通规模块")
	expect.call(work_source.contains("SeriesOverrun.cost_mp()"), "08 突袭成本取通规契约")
	expect.call(not work_source.contains("const COST := 3"), "08 突袭不再写死 3 MP")
	var dnieper_source := FileAccess.get_file_as_string(DNIPER_PATH)
	expect.call(dnieper_source.contains("res://scripts/rules/series/overrun.gd"), "01 突袭引用通规模块")
	expect.call(not dnieper_source.contains("const COST := 3.0"), "01 突袭不再写死 3 MP")
	expect.call(SeriesOverrun.cost_mp() == int(Constants.value_of("overrun.costMp")),
		"作品与通规共用同一突袭成本")


static func _unit(overrides := {}) -> Dictionary:
	var unit := {"side": "soviet", "hex": "x0", "combat": true, "attackCapable": true,
		"mode": "combat", "mobility": "leg", "allowance": 4}
	unit.merge(overrides, true)
	return unit
