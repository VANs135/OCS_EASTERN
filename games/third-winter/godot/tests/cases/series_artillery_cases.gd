extends RefCounted

## OCS v4.3 §13.4 — 炮兵通用资格：炮击面识别、预备/战略不能炮击、防御值为括号 1。
## 射程、弹种、RB/RE 费用与阶段时点留在作品层。

const SeriesArtillery := preload("res://scripts/rules/series/artillery.gd")
const SeriesModes := preload("res://scripts/rules/series/modes.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")

const WORK_BARRAGE_PATH := "res://works/third-winter/rules/barrage.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_face(expect)
	_test_barrage_eligibility(expect)
	_test_defense(expect)
	_test_work_delegates(expect)


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("artillery")
	expect.call(not clause.is_empty(), "规则集登记炮兵条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §13.4a–b", "炮兵条款覆盖 13.4a–b")
	expect.call(not SeriesRules.RULES.has("artillery"), "仅 Godot 侧落地的炮兵条款不冒充两侧能力点")


static func _test_face(expect: Callable) -> void:
	expect.call(SeriesArtillery.barrage_face({"artillery": {"strength": 3, "range": 2}}) != null, "炮兵面是字典")
	expect.call(SeriesArtillery.barrage_face({"combat": true}) == null, "无 artillery 字段不是炮兵")
	expect.call(SeriesArtillery.barrage_face({"artillery": true}) == null, "artillery 布尔值不是炮击面")


static func _test_barrage_eligibility(expect: Callable) -> void:
	var gun := {"artillery": {"strength": 3, "range": 2}}
	expect.call(SeriesArtillery.can_barrage(gun, SeriesModes.base_effect()), "战斗模式炮兵可炮击")
	expect.call(not SeriesArtillery.can_barrage(gun, SeriesModes.MARKER_EFFECTS["reserve"]), "预备模式炮兵不能炮击")
	expect.call(not SeriesArtillery.can_barrage(gun, SeriesModes.MARKER_EFFECTS["strat"]), "战略模式炮兵不能炮击")
	expect.call(SeriesArtillery.can_barrage(gun, SeriesModes.MARKER_EFFECTS["dg"]), "混乱模式炮兵仍可炮击（强度减半）")
	expect.call(not SeriesArtillery.can_barrage({"combat": true}, {}), "无炮击面的单位不能炮击")


static func _test_defense(expect: Callable) -> void:
	expect.call(SeriesArtillery.defense_strength({"artillery": {"strength": 3}}) == 1.0, "炮兵防御值为括号 1")
	expect.call(SeriesArtillery.defense_strength({"combat": true}) == 0.0, "非炮兵不套用炮兵防御值")


static func _test_work_delegates(expect: Callable) -> void:
	var source := FileAccess.get_file_as_string(WORK_BARRAGE_PATH)
	expect.call(source.contains("res://scripts/rules/series/artillery.gd"), "作品炮击引用通规炮兵模块")
	expect.call(source.contains("SeriesArtillery.can_barrage"), "作品炮击资格调用通规判定")
	expect.call(source.contains("SeriesArtillery.barrage_face"), "作品炮击面调用通规判定")
