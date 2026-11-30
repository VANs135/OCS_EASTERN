extends RefCounted

## OCS v4.3 §12.11 — 进格夺取敌方补给堆：按骰面查夺取百分比（四舍五入到整 T），
## 剩余补给销毁。夺取表与结算在 `scripts/rules/series/capture.gd`；
## 进格资格、控制记录、位移窗口与历史写入留在作品层。

const SeriesCapture := preload("res://scripts/rules/series/capture.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const WorkCapture := preload("res://works/third-winter/rules/capture.gd")

const SERIES_PATH := "res://scripts/rules/series/capture.gd"
const WORK_PATH := "res://works/third-winter/rules/capture.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_table(expect)
	_test_settlement(expect)
	_test_work(expect)
	_test_work_delegates(expect)


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("supply.capture")
	expect.call(not clause.is_empty(), "规则集登记补给堆夺取条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §12.11", "补给堆夺取条款覆盖 12.11")
	expect.call(not SeriesRules.RULES.has("supply.capture"), "仅 Godot 侧落地的补给堆夺取不冒充两侧能力点")


static func _test_table(expect: Callable) -> void:
	var table: Array = SeriesCapture.DUMP_CAPTURE_PERCENT
	expect.call(table == [0, 25, 25, 50, 50, 75], "补给堆夺取百分比按骰面 1–6 为 0/25/25/50/50/75")
	expect.call(SeriesCapture.dump_taken(4, 1) == 0, "骰 1 不夺取")
	expect.call(SeriesCapture.dump_taken(4, 2) == 1, "骰 2 取 25% → 1T")
	expect.call(SeriesCapture.dump_taken(4, 4) == 2, "骰 4 取 50% → 2T")
	expect.call(SeriesCapture.dump_taken(4, 6) == 3, "骰 6 取 75% → 3T")
	expect.call(SeriesCapture.dump_taken(3, 4) == 2, "1.5T 按四舍五入进位到 2T")
	expect.call(SeriesCapture.dump_taken(1, 4) == 1, "0.5T 按四舍五入进位到 1T")
	expect.call(SeriesCapture.dump_taken(4, 0) == 0, "骰面 0 不夺取")
	expect.call(SeriesCapture.dump_taken(4, 7) == 0, "骰面 7 不夺取")


static func _test_settlement(expect: Callable) -> void:
	var four: Dictionary = SeriesCapture.dump_settlement(4, 4)
	expect.call(int(four.taken) == 2 and int(four.destroyed) == 2, "4T 夺取 2T、销毁 2T")
	var exact: Dictionary = SeriesCapture.dump_settlement(4, 6)
	expect.call(int(exact.taken) == 3 and int(exact.destroyed) == 1, "4T 夺取 3T、销毁 1T")
	var zero: Dictionary = SeriesCapture.dump_settlement(4, 1)
	expect.call(int(zero.taken) == 0 and int(zero.destroyed) == 4, "骰 1 全部销毁")
	var empty: Dictionary = SeriesCapture.dump_settlement(0, 4)
	expect.call(int(empty.taken) == 0 and int(empty.destroyed) == 0, "空堆结算为零")


static func _test_work(expect: Callable) -> void:
	for die: int in range(1, 7):
		expect.call(WorkCapture.captured_amount(7, "dump", die) == SeriesCapture.dump_taken(7, die),
			"作品补给堆夺取量复用通规表 · 骰 %d" % die)
	expect.call(not WorkCapture.CAPTURE_PERCENT.has("dump"), "作品表不再保留补给堆行")
	expect.call(WorkCapture.CAPTURE_PERCENT.has("trucks") and WorkCapture.CAPTURE_PERCENT.has("wagons"),
		"运输队夺取表仍留在作品层")


static func _test_work_delegates(expect: Callable) -> void:
	var source := FileAccess.get_file_as_string(WORK_PATH)
	expect.call(source.contains("res://scripts/rules/series/capture.gd"), "作品夺取引用通规捕获模块")
	expect.call(source.contains("SeriesCapture.dump_taken"), "作品补给堆夺取量调用通规判定")
	expect.call(source.contains("SpecialCombat.resolve_special_combat"),
		"作品补给堆结算经通规 9.14 整体判定")
	expect.call(not source.contains("\"dump\": [0, 25, 25, 50, 50, 75]"), "作品不再保留第二份补给堆夺取表")
