extends RefCounted

## 剧本 01 开局补给 trace 原生用例。
## 对照 TS dnieperGroundMovementBoard.traceSupply：824 枚地面单位逐枚同布尔。
## 只读初设包，不推进回合；覆盖边缘源、初设控制、HQ 投送、Kessel、可卸载格、
## Kherson 铁路轮渡与未抵消敌 ZOC。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperSupply := preload("res://works/third-winter/rules/dnieper_supply.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"

const AXIS_SOURCES := 59
const SOVIET_SOURCES := 21
# 随源库验收基线：初设控制格随地图库改动同步更新，不是规则常量。
const AXIS_CONTROLLED := 159
const SOVIET_CONTROLLED := 52
const AXIS_HQ := 27
const SOVIET_HQ := 27
const DETRAINABLE := 62
const GROUND_UNITS := 824


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 补给数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_facts(expect, data)
	_check_trace(expect, data)


static func _check_facts(expect: Callable, data: Dictionary) -> void:
	var axis := DnieperSupply.facts(data, "axis")
	var soviet := DnieperSupply.facts(data, "soviet")
	var axis_sources: Array = axis.sources
	var soviet_sources: Array = soviet.sources
	var axis_controlled: Array = axis.controlled
	var soviet_controlled: Array = soviet.controlled
	var axis_hq: Array = axis.headquarters
	var soviet_hq: Array = soviet.headquarters
	var axis_combat: Array = axis.enemyCombat
	var axis_zoc: Array = axis.unnegatedEnemyZoc
	expect.call(axis_sources.size() == AXIS_SOURCES,
		"01 轴心边缘补给源 %d · 实 %d" % [AXIS_SOURCES, axis_sources.size()])
	expect.call(soviet_sources.size() == SOVIET_SOURCES,
		"01 苏军边缘补给源 %d · 实 %d" % [SOVIET_SOURCES, soviet_sources.size()])
	expect.call(axis_controlled.size() == AXIS_CONTROLLED,
		"01 轴心初设控制 %d 格 · 实 %d" % [AXIS_CONTROLLED, axis_controlled.size()])
	expect.call(soviet_controlled.size() == SOVIET_CONTROLLED,
		"01 苏军初设控制 %d 格 · 实 %d" % [SOVIET_CONTROLLED, soviet_controlled.size()])
	expect.call(axis_hq.size() == AXIS_HQ,
		"01 轴心可投送 HQ %d · 实 %d" % [AXIS_HQ, axis_hq.size()])
	expect.call(soviet_hq.size() == SOVIET_HQ,
		"01 苏军可投送 HQ %d · 实 %d" % [SOVIET_HQ, soviet_hq.size()])
	var unload := DnieperSupply.detrainable_hexes(data)
	expect.call(unload.size() == DETRAINABLE, "01 可卸载格 %d · 实 %d" % [DETRAINABLE, unload.size()])
	expect.call(unload.has("D55.5") and unload.has("D55.9"),
		"Village 上的书明 Railhead 仍是可卸载格")
	expect.call(not unload.has("A10.16"), "普通 Village 不是可卸载格")

	var kessel := false
	for hq: Dictionary in axis.headquarters:
		if hq.get("kessel") == true:
			kessel = true
	expect.call(kessel, "轴心 Kessel HQ 作为 selfContained 源并入")
	var soviet_kessel := false
	for hq: Dictionary in soviet.headquarters:
		if hq.get("kessel") == true:
			soviet_kessel = true
	expect.call(not soviet_kessel, "苏军不并入 Kessel 源")
	expect.call(axis_combat.size() > 0 and axis_zoc.size() > 0,
		"01 轴心面对敌战斗格与未抵消 ZOC")


## 824 枚单位逐枚比对；只报前五个差异，避免刷屏。
static func _check_trace(expect: Callable, data: Dictionary) -> void:
	var expected: Dictionary = data.view.get("supply", {})
	var total := 0
	var wrong := 0
	var samples := []
	for side: String in ["axis", "soviet"]:
		var want: Dictionary = expected.get(side, {})
		var net := DnieperSupply.network(data, side)
		var units: Dictionary = data.opening.units
		for id: String in want:
			var unit: Dictionary = units.get(id, {})
			var hex := str(unit.get("hex", ""))
			var mobility := str(unit.get("traceDrawMobility", unit.get("mobility", "leg")))
			var actual: bool = net.has_trace(hex, mobility)
			total += 1
			if actual != bool(want[id]):
				wrong += 1
				if samples.size() < 5:
					samples.append("%s %s@%s=%s" % [side, id, hex, str(actual)])
	expect.call(total == GROUND_UNITS, "01 补给 trace 覆盖 %d 枚地面单位 · 实 %d" % [GROUND_UNITS, total])
	expect.call(wrong == 0, "01 开局补给 trace 与 TS 全量一致%s" % (" · " + ", ".join(samples) if not samples.is_empty() else ""))

	var summary := {}
	for side: String in ["axis", "soviet"]:
		var count := 0
		var inside: Dictionary = DnieperSupply.trace_units(data, side)
		for value: bool in inside.values():
			if value:
				count += 1
		summary[side] = [count, inside.size()]
	expect.call(summary.axis == [323, 334], "01 轴心开局在补给 323/334 · 实 %s" % str(summary.axis))
	expect.call(summary.soviet == [236, 490], "01 苏军开局在补给 236/490 · 实 %s" % str(summary.soviet))
