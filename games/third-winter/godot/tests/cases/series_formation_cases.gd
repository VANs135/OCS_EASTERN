extends RefCounted

## OCS v4.3 §13.7a 编队补给：同编队成员若没有共同追溯来源，整队须选一个来源。
## 判定在 `scripts/rules/series/formation.gd`，作品层只收集成员与来源事实。

const SeriesFormation := preload("res://scripts/rules/series/formation.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_no_split(expect)
	_test_split(expect)
	_test_empty_sources(expect)
	_test_registration(expect)


static func _test_no_split(expect: Callable) -> void:
	var members := {"PG": ["a", "b"]}
	var anchors := {"a": ["direct:dump"], "b": ["direct:dump"]}
	var splits := SeriesFormation.split_formation_groups(members, anchors)
	expect.call(splits.is_empty(), "编队成员共用同一来源时不需选择")

	var partial := {"PG": ["a", "b", "c"]}
	var shared := {"a": ["direct:dump", "hq:HQ1"], "b": ["direct:dump"], "c": ["direct:dump", "hq:HQ1"]}
	expect.call(SeriesFormation.split_formation_groups(partial, shared).is_empty(),
		"存在全员共用的来源时不需选择")


static func _test_split(expect: Callable) -> void:
	var members := {"PG": ["a", "b"]}
	var anchors := {"a": ["direct:dump-z"], "b": ["direct:dump-a"]}
	var splits := SeriesFormation.split_formation_groups(members, anchors)
	expect.call(splits.size() == 1, "无共同来源的编队生成一个待选分组")
	if splits.size() == 1:
		var split: Dictionary = splits[0]
		expect.call(str(split.formation) == "PG", "待选分组带编队名")
		expect.call(split.members == ["a", "b"], "待选分组保留成员顺序")
		expect.call(split.anchors == ["direct:dump-a", "direct:dump-z"], "待选来源排序后登记")
	var many := {"PG": ["a", "b"], "Pz": ["c", "d"]}
	var separated := {"a": ["direct:x"], "b": ["direct:y"], "c": ["hq:HQ"], "d": ["hq:HQ"]}
	var groups := SeriesFormation.split_formation_groups(many, separated)
	expect.call(groups.size() == 1 and str(groups[0].formation) == "PG",
		"只登记没有共同来源的编队")


static func _test_empty_sources(expect: Callable) -> void:
	var members := {"PG": ["a", "b"]}
	expect.call(SeriesFormation.split_formation_groups(members, {"a": [], "b": ["direct:x"]}).size() == 1,
		"有成员无来源但队伍存在来源时仍生成待选分组")
	expect.call(SeriesFormation.split_formation_groups(members, {"a": [], "b": []}).is_empty(),
		"整队都没有来源时不生成待选分组")
	expect.call(SeriesFormation.split_formation_groups({}, {}).is_empty(), "空编队集合返回空")


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("formation.splitSources")
	expect.call(str(clause.get("source", "")).begins_with("OCS v4.3 §13.7a"), "§13.7a 已登记通规条款")
	expect.call(not SeriesRules.RULES.has("formation.splitSources"), "未进入 TS 对外面的模块不登记为 RULES")
