extends RefCounted

## OCS v4.3 §13.8b — 架桥资格：普通河流（minor/major）且无印刷通道时才可由架桥/浮桥跨越。
## Volga 级、渡口与具体跨河取费留在作品/专规层。

const SeriesEngineering := preload("res://scripts/rules/series/engineering.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_bridge_eligibility(expect)
	_test_work_delegates(expect)


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("engineering")
	expect.call(not clause.is_empty(), "规则集登记架桥条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §13.8b", "架桥条款覆盖 13.8b")
	expect.call(not SeriesRules.RULES.has("engineering"), "仅 Godot 侧落地的架桥条款不冒充两侧能力点")


static func _test_bridge_eligibility(expect: Callable) -> void:
	expect.call(SeriesEngineering.admits_bridge("minor", []), "无印刷通道的小河可架桥")
	expect.call(SeriesEngineering.admits_bridge("major", []), "无印刷通道的大河可架桥")
	expect.call(not SeriesEngineering.admits_bridge("none", []), "无河流格边不需要架桥")
	expect.call(not SeriesEngineering.admits_bridge("volga", []), "伏尔加级格边不走普通架桥")
	expect.call(not SeriesEngineering.admits_bridge("minor", ["road"]), "已有印刷通道的小河不再架桥")
	expect.call(not SeriesEngineering.admits_bridge("major", ["rail"]), "已有印刷通道的大河不再架桥")


static func _test_work_delegates(expect: Callable) -> void:
	var source := FileAccess.get_file_as_string("res://works/third-winter/rules/terrain_cost.gd")
	expect.call(source.contains("res://scripts/rules/series/engineering.gd"), "作品地形引用通规工程模块")
	expect.call(source.contains("SeriesEngineering.admits_bridge"), "作品浮桥资格调用通规判定")
	expect.call(TerrainCost.admits_pontoon_track_bridge("minor", []) == true, "作品包装保持小河可架桥")
	expect.call(TerrainCost.admits_pontoon_track_bridge("minor", ["road"]) == false, "作品包装保持有通道不架桥")
