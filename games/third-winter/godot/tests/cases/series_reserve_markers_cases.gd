extends RefCounted

## OCS v4.3 §5.4a、§5.7 — 预备模式与预备标记额度。
## 结构对照斯摩棱斯克已验收的 reserve-markers：一枚标记覆盖一格内的预备单位；
## 剧本给几枚＝可同时保持几格处于预备；额度 0 即没有预备权。
## 判定在 `scripts/rules/series/reserve_markers.gd`；剧本额度与状态留在作品层。

const ReserveMarkers := preload("res://scripts/rules/series/reserve_markers.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const WorkReserve := preload("res://works/third-winter/rules/dnieper_reserve.gd")

const WORK_PATH := "res://works/third-winter/rules/dnieper_reserve.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_quarter_ma(expect)
	_test_hexes(expect)
	_test_entry(expect)
	_test_work_delegates(expect)


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("modes.reserve")
	expect.call(not clause.is_empty(), "规则集登记预备标记额度条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §5.4a、§5.7", "预备标记条款覆盖 5.4a 与 5.7")
	expect.call(not SeriesRules.RULES.has("modes.reserve"), "仅 Godot 侧落地的预备额度不冒充两侧能力点")


static func _test_quarter_ma(expect: Callable) -> void:
	expect.call(is_equal_approx(ReserveMarkers.reserve_quarter_ma(5.0), 1.25),
		"5.4a 25% 移动力不取整 · MA 5")
	expect.call(is_equal_approx(ReserveMarkers.reserve_quarter_ma(7.0), 1.75),
		"5.4a 25% 移动力不取整 · MA 7")
	expect.call(is_equal_approx(ReserveMarkers.reserve_quarter_ma(4.0), 1.0),
		"5.4a 25% 移动力 · MA 4")


static func _test_hexes(expect: Callable) -> void:
	var views := [
		{"hex": "1.1", "side": "soviet", "inReserve": true},
		{"hex": "1.1", "side": "soviet", "inReserve": true},
		{"hex": "2.2", "side": "soviet", "inReserve": true},
		{"hex": "3.3", "side": "axis", "inReserve": true},
		{"hex": "4.4", "side": "soviet", "inReserve": false},
	]
	expect.call(ReserveMarkers.reserve_hexes_in_use(views, "soviet") == ["1.1", "2.2"],
		"5.4a 同格多枚预备单位只占一个格额度")
	expect.call(ReserveMarkers.reserve_hexes_in_use(views, "axis") == ["3.3"],
		"5.4a 按方统计预备格")


static func _test_entry(expect: Callable) -> void:
	expect.call(not ReserveMarkers.allow_reserve_entry_at_hex({"side": "soviet", "cap": 0,
		"hex": "1.1", "occupiedHexes": []}).ok, "5.4a 额度 0 时没有预备权")
	expect.call(ReserveMarkers.allow_reserve_entry_at_hex({"side": "soviet", "cap": 1,
		"hex": "1.1", "occupiedHexes": ["1.1"]}).ok, "5.4a 同格已有预备单位不额外占额度")
	expect.call(not ReserveMarkers.allow_reserve_entry_at_hex({"side": "soviet", "cap": 1,
		"hex": "2.2", "occupiedHexes": ["1.1"]}).ok, "5.4a 达到额度后不能再开新格")
	expect.call(ReserveMarkers.allow_reserve_entry_at_hex({"side": "soviet", "cap": 2,
		"hex": "2.2", "occupiedHexes": ["1.1"]}).ok, "5.4a 未达额度时允许新格转入预备")
	expect.call(str(ReserveMarkers.allow_reserve_entry_at_hex({"side": "soviet", "cap": 0,
		"hex": "1.1", "occupiedHexes": []}).reason) == "noReserveMarkerAvailable:soviet",
		"5.4a 无标记时给出可读原因")


static func _test_work_delegates(expect: Callable) -> void:
	var data := {"view": {"scenario": {"reserveMarkers": {"soviet": 1}}}}
	var units := {"u1": {"side": "soviet", "reserve": true, "hex": "1.1"}}
	expect.call(WorkReserve.can_add(units, data, "soviet", "1.1"),
		"作品同格预备不额外占额度")
	expect.call(not WorkReserve.can_add(units, data, "soviet", "2.2"),
		"作品达到剧本额度后拒绝新格")
	var source := FileAccess.get_file_as_string(WORK_PATH)
	expect.call(source.contains("res://scripts/rules/series/reserve_markers.gd"),
		"作品预备额度引用通规模块")
	expect.call(source.contains("reserve_entry_at_hex") or source.contains("allow_reserve_entry_at_hex"),
		"作品预备额度调用通规判定")
