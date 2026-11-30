extends RefCounted

## OCS v4.3 §15.2–§15.4、§13.8d 机场施工与降级：判定在
## `scripts/rules/series/airfield_work.gd`，费用与上限取 `constants.gd` 契约常量。

const SeriesAirfield := preload("res://scripts/rules/series/airfield_work.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const Constants := preload("res://scripts/rules/series/constants.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_constants(expect)
	_test_refusals(expect)
	_test_token_cost(expect)
	_test_next_level(expect)
	_test_registration(expect)


static func _test_constants(expect: Callable) -> void:
	for entry: Array in [
		["airbase.maxLevel", 3],
		["airbase.buildCostTokens", 4],
		["airbase.buildOnStripCostTokens", 3],
		["airbase.stripBuildCostTokens", 1],
	]:
		var row: Dictionary = Constants.entry(str(entry[0]))
		expect.call(int(row.get("value", -1)) == int(entry[1]), "契约常量 %s 为 %d" % [entry[0], entry[1]])
		expect.call(str(row.get("rule", "")) == "OCS v4.3 §15.2–15.4", "契约常量 %s 条款指向 §15.2–15.4" % entry[0])


static func _test_refusals(expect: Callable) -> void:
	expect.call(SeriesAirfield.work_refusal(_facts({"operation": "dig"})) == "airfield-operation-invalid",
		"未知施工动作拒绝")
	expect.call(SeriesAirfield.work_refusal(_facts({"on_map": false})) == "airfield-hex-off-map",
		"图外格不能施工")
	expect.call(SeriesAirfield.work_refusal(_facts({"enemy_in_hex": true})) == "airfield-enemy-in-hex",
		"敌单位同格拒绝")
	expect.call(SeriesAirfield.work_refusal(_facts({"current": _field("soviet", 2)})) == "airfield-enemy-owned",
		"敌方机场不能施工")
	expect.call(SeriesAirfield.work_refusal(_facts({"changed_this_turn": true})) == "airfield-once-per-turn",
		"每格每回合只能施工一次")
	expect.call(SeriesAirfield.work_refusal(_facts({"engineer_within2": false})) == "airfield-engineer-required",
		"施工需要两格内工兵")
	expect.call(SeriesAirfield.work_refusal(_facts({"current": _field("axis", 3)})) == "airfield-max-level",
		"机场已达三级上限")
	expect.call(SeriesAirfield.work_refusal(_facts()) == "", "工兵在侧可修建机场")
	expect.call(SeriesAirfield.work_refusal(_facts({"operation": "reduce"})) == "airfield-level-illegal",
		"无机场不能降级")
	expect.call(SeriesAirfield.work_refusal(_facts({"operation": "reduce", "current": _field("axis", 1)})) == "airfield-level-illegal",
		"一级机场不能继续降级")
	expect.call(SeriesAirfield.work_refusal(_facts({"operation": "reduce", "current": _field("axis", 2),
		"engineer_within2": false, "local_re": 0})) == "airfield-workers-required",
		"无工兵且无本格战斗 RE 不能降级")
	expect.call(SeriesAirfield.work_refusal(_facts({"operation": "reduce", "current": _field("axis", 2),
		"engineer_within2": false, "local_re": 2})) == "", "本格战斗 RE 可降级机场")
	expect.call(SeriesAirfield.work_refusal(_facts({"operation": "build-strip", "side": "soviet"})) == "airfield-strip-axis-only",
		"只有轴心国可修简易跑道")
	expect.call(SeriesAirfield.work_refusal(_facts({"operation": "build-strip", "engineer_within2": false})) == "airfield-engineer-required",
		"修跑道需要工兵")
	expect.call(SeriesAirfield.work_refusal(_facts({"operation": "build-strip", "current": _field("axis", 1)})) == "airfield-strip-needs-empty-hex",
		"已有机场的格不能再修跑道")
	expect.call(SeriesAirfield.work_refusal(_facts({"operation": "build-strip", "strip_in_pool": false})) == "airfield-strip-pool-empty",
		"跑道库存为空时拒绝")
	expect.call(SeriesAirfield.work_refusal(_facts({"operation": "build-strip"})) == "", "轴心工兵在空格可修跑道")


static func _test_token_cost(expect: Callable) -> void:
	expect.call(SeriesAirfield.token_cost("build") == 4, "新建机场需要 4T")
	expect.call(SeriesAirfield.token_cost("build", _field("axis", 0, true)) == 3, "在跑道上升级机场需要 3T")
	expect.call(SeriesAirfield.token_cost("build-strip") == 1, "修简易跑道需要 1T")
	expect.call(SeriesAirfield.token_cost("reduce", _field("axis", 2)) == 0, "降级免费")


static func _test_next_level(expect: Callable) -> void:
	expect.call(SeriesAirfield.next_level("build", 1) == 2, "新建后等级加一")
	expect.call(SeriesAirfield.next_level("build", 3) == 3, "升级不超过三级")
	expect.call(SeriesAirfield.next_level("reduce", 3) == 2, "降级减一")
	expect.call(SeriesAirfield.next_level("reduce", 1) == 1, "降级不低于一级")
	expect.call(SeriesAirfield.next_level("build-strip", 2) == 0, "简易跑道按零级机场")


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("airbase.work")
	expect.call(str(clause.get("source", "")).begins_with("OCS v4.3 §15.2"), "§15.2–15.4 已登记通规条款")
	expect.call(not SeriesRules.RULES.has("airbase.work"), "未进入 TS 对外面的模块不登记为 RULES")


static func _facts(overrides := {}) -> Dictionary:
	var facts := {
		"operation": "build",
		"side": "axis",
		"on_map": true,
		"current": null,
		"enemy_in_hex": false,
		"changed_this_turn": false,
		"engineer_within2": true,
		"local_re": 0,
		"strip_in_pool": true,
	}
	facts.merge(overrides, true)
	return facts


static func _field(side: String, level: int, strip := false) -> Dictionary:
	return {"side": side, "level": level, "strip": strip}
