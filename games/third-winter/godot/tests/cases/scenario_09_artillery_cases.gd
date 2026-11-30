extends RefCounted

## TTW S09 基洛沃格勒 p.62 — 轴心国炮兵开火费用减半（向下取整），但至少 1T。
## 通规 10.1b 只给轰炸表费用；折算比例与下限由剧本覆盖点提供。

const ScenarioJudges := preload("res://works/third-winter/rules/scenario_judges.gd")
const SeriesArtillery := preload("res://scripts/rules/series/artillery.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_series_scaling(expect)
	_test_kirovograd_cost(expect)
	_test_work_delegates(expect)


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("barrage.supply")
	expect.call(not clause.is_empty(), "规则集登记火炮轰炸补给条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §10.1b", "火炮补给条款覆盖 10.1b")


static func _test_series_scaling(expect: Callable) -> void:
	expect.call(SeriesArtillery.supply_cost(3, 0.5, 1) == 1, "3T 减半向下取整为 1T")
	expect.call(SeriesArtillery.supply_cost(5, 0.5, 1) == 2, "5T 减半向下取整为 2T")
	expect.call(SeriesArtillery.supply_cost(1, 0.5, 1) == 1, "1T 减半后仍至少 1T")
	expect.call(SeriesArtillery.supply_cost(0, 0.5, 1) == 0, "无基础费用不收费")
	expect.call(SeriesArtillery.supply_cost(6, 1.0, 0) == 6, "不打折时保持表值")


static func _test_kirovograd_cost(expect: Callable) -> void:
	expect.call(ScenarioJudges.kirovograd_artillery_cost(3, "axis") == 1, "09 轴心 3T 减半为 1T")
	expect.call(ScenarioJudges.kirovograd_artillery_cost(5, "axis") == 2, "09 轴心 5T 减半为 2T")
	expect.call(ScenarioJudges.kirovograd_artillery_cost(1, "axis") == 1, "09 轴心 1T 至少 1T")
	expect.call(ScenarioJudges.kirovograd_artillery_cost(3, "soviet") == 3, "09 苏军不打折")


static func _test_work_delegates(expect: Callable) -> void:
	var source := FileAccess.get_file_as_string("res://works/third-winter/rules/scenario_judges.gd")
	expect.call(source.contains("res://scripts/rules/series/artillery.gd"), "作品规则引用通规炮兵模块")
	expect.call(source.contains("SeriesArtillery.supply_cost"), "09 费用折算调用通规 10.1b")
