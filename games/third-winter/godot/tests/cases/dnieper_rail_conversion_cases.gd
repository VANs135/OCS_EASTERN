extends RefCounted

## 剧本 01 铁路工兵 13.3f-B 整格换轨原生用例。
## 对照 TS campaign-rail-conversion：拒绝原因顺序、整格改所有相邻铁路边、
## 选定连接必须真实存在、同格已全为本方轨距时不可重复换轨。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const RailConversion := preload("res://works/third-winter/rules/dnieper_rail_conversion.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"
const COMBAT := {"face": "combat", "marker": ""}


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 换轨数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_units(expect, data)
	_check_refusals(expect)
	_check_plan(expect, data.view.mapGraph)


static func _check_units(expect: Callable, data: Dictionary) -> void:
	var units: Dictionary = data.opening.units
	expect.call(RailConversion.is_repair_unit(units.get("campaign-setup:5", {})),
		"Sov 4.Ukr Rail Repair 带 rail_repair")
	expect.call(not RailConversion.is_repair_unit(units.get("campaign-setup:4", {})),
		"同格普通苏军地面单位不能换轨")
	var hq := ""
	for id: String in units:
		if units[id].get("kind") == "hq":
			hq = id
			break
	expect.call(hq != "" and not RailConversion.is_repair_unit(units[hq]), "HQ 不能换轨")


static func _check_refusals(expect: Callable) -> void:
	expect.call(RailConversion.refusal(COMBAT, 4.0, 0, true, false) == "rail-conversion-enemy-zoc",
		"原始敌 ZOC 先于面/上限拒绝")
	expect.call(RailConversion.refusal({"face": "move", "marker": ""}, 4.0, 0, false, false)
		== "rail-conversion-combat-face-required", "移动面不能换轨")
	expect.call(RailConversion.refusal({"face": "combat", "marker": "reserve"}, 4.0, 0, false, false)
		== "rail-conversion-combat-face-required", "预备模式不能换轨")
	expect.call(RailConversion.refusal({"face": "combat", "marker": "dg"}, 4.0, 0, false, false) == "",
		"DG 标记不阻止换轨")
	expect.call(RailConversion.refusal({"face": "combat", "marker": null}, 4.0, 0, false, false) == "",
		"无标记按普通战斗面处理")
	expect.call(RailConversion.refusal(COMBAT, 4.0, 3, false, false) == "",
		"第 4 格换轨仍在上限内")
	expect.call(RailConversion.refusal(COMBAT, 4.0, 4, false, false) == "rail-conversion-limit",
		"每行动最多换 4 格")
	expect.call(RailConversion.refusal(COMBAT, 2.0, 2, false, false) == "rail-conversion-limit",
		"当前 MA 为 2 时第 3 格换轨拒绝")
	expect.call(RailConversion.refusal(COMBAT, 4.0, 0, false, true) == "rail-conversion-no-leapfrog",
		"新换轨当回合不能继续接力")


static func _check_plan(expect: Callable, graph: Dictionary) -> void:
	var planned := RailConversion.plan(graph, {}, "D54.5", "soviet", ["D53.5"], COMBAT, 4.0, 0, false)
	expect.call(planned.get("ok") == true, "苏军铁路工兵可把 D54.5 整格换宽轨")
	if planned.get("ok") == true:
		var changed: Array = planned.changed
		expect.call(changed == ["D53.5", "D55.5"],
			"整格改 D54.5 的两条铁路边，不只改选定连接 · 实 %s" % str(changed))
		var ledger: Dictionary = planned.ledger
		expect.call(ledger.get("D53.5|D54.5") == "broad" and ledger.get("D54.5|D55.5") == "broad",
			"进入边与另一侧出边同时变宽轨")
		expect.call(planned.gauge == "broad", "苏军换轨目标为宽轨")

	var bad_connection := RailConversion.plan(graph, {}, "D54.5", "soviet", ["D54.4"], COMBAT, 4.0, 0, false)
	expect.call(bad_connection.get("reason") == "rail-edge-not-convertible",
		"选定连接不是该格铁路边时拒绝")
	var no_rail := RailConversion.plan(graph, {}, "D54.4", "soviet", [], COMBAT, 4.0, 0, false)
	expect.call(no_rail.get("reason") == "rail-edge-not-convertible", "无铁路格不能换轨")
	var already := {"D53.5|D54.5": "broad", "D54.5|D55.5": "broad"}
	var repeat := RailConversion.plan(graph, already, "D54.5", "soviet", [], COMBAT, 4.0, 0, false)
	expect.call(repeat.get("reason") == "rail-edge-not-convertible", "同格已全为宽轨时不可重复换轨")

	var axis := RailConversion.plan(graph, already, "D54.5", "axis", [], COMBAT, 4.0, 0, false)
	expect.call(axis.get("ok") == true and axis.gauge == "standard",
		"轴心铁路工兵可把已换宽的 D54.5 改回标准轨")
	if axis.get("ok") == true:
		var axis_ledger: Dictionary = axis.ledger
		expect.call(axis_ledger.get("D53.5|D54.5") == "standard"
			and axis_ledger.get("D54.5|D55.5") == "standard", "轴心整格改回标准轨")
