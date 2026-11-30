extends RefCounted

## OCS v4.3 §4.8a 通规堆叠：上限与超堆判定在 `scripts/rules/series/stacking.gd`，
## `works/third-winter/rules/stacking.gd` 只保留专规覆盖点，不写死数值。

const SeriesStacking := preload("res://scripts/rules/series/stacking.gd")
const Constants := preload("res://scripts/rules/series/constants.gd")
const WorkStacking := preload("res://works/third-winter/rules/stacking.gd")

const SERIES_PATH := "res://scripts/rules/series/stacking.gd"
const WORK_PATH := "res://works/third-winter/rules/stacking.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_constant(expect)
	_test_overstack(expect)
	_test_override_point(expect)


## 通规从契约常量取上限，条款来源写在 constants.gd；本模块不再持有字面量。
static func _test_constant(expect: Callable) -> void:
	var source := FileAccess.get_file_as_string(SERIES_PATH)
	var entry: Dictionary = Constants.entry("stacking.combatReLimit")
	expect.call(int(entry.get("value", -1)) == 10, "契约常量登记堆叠上限 10 RE")
	expect.call(str(entry.get("rule", "")) == "OCS v4.3 §4.8a", "契约常量的条款指向 OCS v4.3 §4.8a")
	expect.call((entry.get("overridableAt", null) as Array).is_empty(), "堆叠上限为通规固定值")
	expect.call(source.contains("stacking.combatReLimit"), "通规堆叠模块按契约键取上限")
	expect.call(not source.contains("LIMIT := 10"), "通规堆叠模块不再写上限字面量")
	expect.call(int(SeriesStacking.limit()) == 10, "通规堆叠上限读取为 10 RE")
	var work_source := FileAccess.get_file_as_string(WORK_PATH)
	expect.call(work_source.contains("res://scripts/rules/series/stacking.gd"),
		"工作层覆盖点引用通规堆叠模块")


## 每格 10 RE 为限；只计战斗力单位的印刷 RE 减步损，非战斗算子免费堆叠，按方分算。
static func _test_overstack(expect: Callable) -> void:
	expect.call(SeriesStacking.overstacked_hexes(_state({}, {}), "axis").is_empty(), "空盘面无超堆")
	var exact := _state({"a": _unit("s1.01", 6, 0), "b": _unit("s1.01", 4, 0)}, {})
	expect.call(SeriesStacking.overstacked_hexes(exact, "axis").is_empty(), "恰好 10 RE 不超堆")
	var over := _state({"a": _unit("s1.01", 6, 0), "b": _unit("s1.01", 5, 0)}, {})
	var illegal: Array = SeriesStacking.overstacked_hexes(over, "axis")
	expect.call(illegal.size() == 1, "11 RE 报出一格超堆")
	if illegal.size() == 1:
		var row: Dictionary = illegal[0]
		expect.call(str(row.hex) == "s1.01" and int(row.re) == 11 and int(row.limit) == 10,
			"超堆格返回格号、11 RE 与 10 RE 上限")
	var stepped := _state({"a": _unit("s1.01", 6, 2), "b": _unit("s1.01", 6, 0)}, {})
	expect.call(SeriesStacking.overstacked_hexes(stepped, "axis").is_empty(), "步损从印刷 RE 中扣除")
	var civilian := _state({"a": _unit("s1.01", 10, 0), "b": _unit("s1.01", 10, 0, false)}, {})
	expect.call(SeriesStacking.overstacked_hexes(civilian, "axis").is_empty(), "非战斗算子免费堆叠")
	var both := _state({"a": _unit("s1.01", 10, 0), "b": _unit("s1.01", 10, 0, true, "soviet")}, {})
	expect.call(SeriesStacking.overstacked_hexes(both, "axis").is_empty(), "只统计指定方")


## 阶段收束判定与工作层覆盖点：返回同一份结果，工作层不再持有上限常量。
static func _test_override_point(expect: Callable) -> void:
	var exact := _state({"a": _unit("s1.01", 10, 0)}, {})
	var settled := SeriesStacking.assert_phase_stacking(exact, "axis")
	expect.call(settled.ok, "10 RE 阶段收束通过")
	var over := _state({"a": _unit("s1.01", 7, 0), "b": _unit("s1.01", 4, 0)}, {})
	var refused := SeriesStacking.assert_phase_stacking(over, "axis")
	expect.call(not refused.ok and str(refused.get("errorCode")) == "stacking_limit",
		"11 RE 阶段收束以 stacking_limit 拒绝")
	if not refused.ok:
		expect.call(str(refused.get("errorMessage")).contains("s1.01") \
			and str(refused.get("errorMessage")).contains("11/10"),
			"拒绝信息带格号与 11/10 RE")
	expect.call(WorkStacking.overstacked_hexes(over, "axis") == SeriesStacking.overstacked_hexes(over, "axis"),
		"工作层覆盖点委托通规超堆判定")
	expect.call(WorkStacking.assert_phase_stacking(over, "axis") == refused, "工作层覆盖点委托通规阶段判定")
	var script: Script = load(WORK_PATH)
	var constants: Dictionary = script.get_script_constant_map()
	expect.call(not constants.has("LIMIT"), "工作层不再写死堆叠上限常量")


static func _unit(hex: String, printed_re: int, steps_lost: int, combat := true,
		side := "axis") -> Dictionary:
	return {"side": side, "hex": hex, "combat": combat, "printedRe": printed_re,
		"stepsLost": steps_lost}


static func _state(units: Dictionary, extra: Dictionary) -> Dictionary:
	var state := {"units": units}
	state.merge(extra)
	return state
