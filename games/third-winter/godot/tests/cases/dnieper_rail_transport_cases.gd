extends RefCounted

## 剧本 01 铁路运输 13.3a/e/f 原生用例：运力表、RE 当量、复线/破路倍率、
## 逐格路线合法性。登车/卸货/货载占用仍属未迁移的 campaign-rail-transport。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperRailTransport := preload("res://works/third-winter/rules/dnieper_rail_transport.gd")
const RailTransport := preload("res://works/third-winter/rules/rail_transport.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"
const BROAD_PATH := ["D55.5", "D56.5", "D56.6", "D56.7", "D55.8", "D55.9"]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_check_capacity(expect)
	_check_cargo(expect)
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 铁路运输数据包可读"))
	if not bundle.ok:
		return
	var graph: Dictionary = bundle.value.view.mapGraph
	_check_routes(expect, graph)


static func _check_capacity(expect: Callable) -> void:
	expect.call(DnieperRailTransport.capacity("axis", 1) == 10.0, "轴心第 1 回合运力 10")
	expect.call(DnieperRailTransport.capacity("axis", 63) == 10.0, "轴心运力全程固定 10")
	var soviet := [1, 5, 6, 23, 24, 57, 58, 63]
	var values := [7.0, 7.0, 7.5, 7.5, 8.0, 8.0, 8.5, 8.5]
	for index: int in soviet.size():
		expect.call(DnieperRailTransport.capacity("soviet", soviet[index]) == values[index],
			"苏军第 %d 回合运力 %.1f" % [soviet[index], values[index]])
	expect.call(DnieperRailTransport.capacity("soviet", 0) == -1.0, "第 0 回合越界")
	expect.call(DnieperRailTransport.capacity("soviet", 64) == -1.0, "第 64 回合越界")


static func _check_cargo(expect: Callable) -> void:
	expect.call(RailTransport.transport_equivalent(
		{"kind": "unit", "re": 2.0, "mobility": "leg", "moveMa": 3}) == 1.0,
		"步行单位 MA 1–6 按 RE/2")
	expect.call(RailTransport.transport_equivalent(
		{"kind": "unit", "re": 2.0, "mobility": "leg", "moveMa": 7}) == 2.0,
		"步行单位 MA 超过 6 不折半")
	expect.call(RailTransport.transport_equivalent(
		{"kind": "unit", "re": 3.0, "mobility": "tracked", "moveMa": 4}) == 3.0,
		"机械化单位按整 RE")
	expect.call(RailTransport.transport_equivalent({"kind": "sp", "amount": 2.5}) == 2.5, "SP 按点数")
	expect.call(RailTransport.transport_equivalent({"kind": "transportPoint", "size": 1}) == 1.0,
		"运输点按自身大小")

	var cargo := [
		{"kind": "unit", "re": 1.0, "mobility": "leg", "moveMa": 4},
		{"kind": "unit", "re": 1.0, "mobility": "truck", "moveMa": 6},
	]
	var single := RailTransport.capacity_cost(cargo, false, false)
	expect.call(single.equivalent == 1.5 and single.factor == 1.0 and single.cost == 1.5,
		"单线无破路：1.5 RE × 1.0")
	var doubled := RailTransport.capacity_cost(cargo, false, true)
	expect.call(doubled.factor == 0.5 and doubled.cost == 0.75, "全程复线减半")
	var busted := RailTransport.capacity_cost(cargo, true, false)
	expect.call(busted.factor == 2.0 and busted.cost == 3.0, "破路区翻倍")
	var both := RailTransport.capacity_cost(cargo, true, true)
	expect.call(both.factor == 1.0 and both.cost == 1.5, "复线与破路相乘，只作用一次")


static func _check_routes(expect: Callable, graph: Dictionary) -> void:
	var broad := DnieperRailTransport.inspect(BROAD_PATH, graph, {}, "soviet")
	expect.call(broad.get("ok") == true, "D55.5→…→D55.9 全程宽轨可通")
	expect.call(broad.get("entirePathMultiTrack") == false, "该通道全程单线")
	expect.call(broad.get("hasTrainbustingZone") == false, "无破路区")

	var short := DnieperRailTransport.inspect(["D55.5"], graph, {}, "soviet")
	expect.call(short.get("reason") == "rail-route-too-short", "单格路线拒绝")
	var disconnected := DnieperRailTransport.inspect(["D55.5", "D55.4"], graph, {}, "soviet")
	expect.call(disconnected.get("reason") == "rail-not-connected" and disconnected.get("hex") == "D55.4",
		"无铁路边拒绝并报格")
	var wrong_gauge := DnieperRailTransport.inspect(["D55.5", "D54.5"], graph, {}, "soviet")
	expect.call(wrong_gauge.get("reason") == "rail-wrong-gauge" and wrong_gauge.get("hex") == "D54.5",
		"苏军走标准轨拒绝")
	var axis_wrong := DnieperRailTransport.inspect(BROAD_PATH, graph, {}, "axis")
	expect.call(axis_wrong.get("reason") == "rail-wrong-gauge", "轴心走宽轨拒绝")

	expect.call(DnieperRailTransport.inspect(["D54.5", "D53.5"], graph, {},
		"axis").get("ok") == true, "轴心标准轨短段可通")
	expect.call(DnieperRailTransport.inspect(["D55.5", "D54.5"], graph, {}, "axis").get("ok") == true,
		"轴心标准轨 D55.5→D54.5 可通")

	var zoc := DnieperRailTransport.inspect(BROAD_PATH, graph, {}, "soviet", {"enemyZoc": {"D56.6": true}})
	expect.call(zoc.get("reason") == "rail-enemy-zoc" and zoc.get("hex") == "D56.6", "敌 ZOC 阻断")
	var combat := DnieperRailTransport.inspect(BROAD_PATH, graph, {}, "soviet",
		{"enemyCombat": {"D55.8": true}})
	expect.call(combat.get("reason") == "rail-enemy-combat", "敌战斗格拒绝，先于 ZOC")
	var control := DnieperRailTransport.inspect(BROAD_PATH, graph, {}, "soviet",
		{"controlBlocked": {"D56.7": true}})
	expect.call(control.get("reason") == "rail-control-blocked", "控制点阻断")
	var busted := DnieperRailTransport.inspect(BROAD_PATH, graph, {}, "soviet",
		{"trainbusting": {"D56.5": true}})
	expect.call(busted.get("ok") == true and busted.get("hasTrainbustingZone") == true,
		"破路区不阻断路线，只记倍率")

	var axis_double := DnieperRailTransport.inspect(["A10.26", "A10.25", "A11.25"], graph, {}, "axis")
	expect.call(axis_double.get("ok") == true and axis_double.get("entirePathMultiTrack") == true,
		"A10.26→A10.25→A11.25 全程复线")
