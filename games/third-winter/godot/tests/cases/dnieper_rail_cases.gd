extends RefCounted

## 剧本 01 铁路轨距与当前 Railhead 原生用例。
## 对照 TS：dnieperInitialRailGauge / dnieperRailNetwork / campaignRailheads。
## 初设 railhead 标记只给轨距图起点；当前端头必须从空 ledger 重新推导，得到 15 个。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperRail := preload("res://works/third-winter/rules/dnieper_rail.gd")
const SupplyTrace := preload("res://works/third-winter/rules/supply_trace.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"
const BUNDLE_08_REL := "../../../dist/godot/08-opening-data.json"
const SCENARIO_08 := "08-korsun-pocket"

# 随源库验收基线：铁路边数随地图库改动同步更新，不是规则常量。
const RAIL_EDGES := 1833
const SINGLE_EDGES := 1480
const DOUBLE_EDGES := 353
const STANDARD_EDGES := 1547
const BROAD_EDGES := 286
const OPENING_MARKERS := 8

# TS campaignRailheads(空 ledger) 的实测输出：格 → "邻格:轨距"。
const EXPECTED_HEADS := {
	"B16.28": ["B16.27:standard", "B17.29:broad"],
	"B20.28": ["B20.27:standard", "B20.29:broad"],
	"B20.30": ["B20.29:broad", "B20.31:standard"],
	"B32.18": ["B32.17:standard", "B32.19:broad", "B33.18:broad"],
	"B46.3": ["B45.4:standard", "B47.4:broad"],
	"B50.1": ["B49.1:standard", "B51.2:broad"],
	"B54.0": ["B53.1:broad", "D54.33:standard"],
	"B54.9": ["B53.10:standard", "B55.10:broad"],
	"B59.0": ["B59.1:broad", "D59.33:standard"],
	"D51.21": ["D50.21:standard", "D52.20:broad"],
	"D54.33": ["D54.32:broad", "B54.0:standard"],
	"D55.26": ["D54.25:standard", "D56.26:broad"],
	"D55.5": ["D54.5:standard", "D56.5:broad", "D56.4:standard"],
	"D55.9": ["D54.9:standard", "D55.8:broad", "D56.8:broad"],
	"D59.33": ["D59.32:broad", "B59.0:standard"],
}


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 铁路数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var graph: Dictionary = data.view.mapGraph
	_check_gauge(expect, data, graph)
	_check_heads(expect, data, graph)
	_check_trace(expect, graph)
	_check_ledger(expect, graph, data)


static func _check_gauge(expect: Callable, data: Dictionary, graph: Dictionary) -> void:
	var counts := {"single": 0, "double": 0}
	var gauges := {"standard": 0, "broad": 0}
	var rail := 0
	var missing_gauge := ""
	var extra_gauge := ""
	var bad_value := ""
	var bad_gauge := ""
	var edges: Dictionary = graph.get("edges", {})
	var ledger: Dictionary = graph.get("railGauge", {})
	for key: String in edges:
		var edge: Dictionary = edges[key]
		var track: Variant = edge.get("rail")
		if track == null:
			if ledger.has(key) and extra_gauge == "":
				extra_gauge = key
			continue
		rail += 1
		var value := str(track)
		if counts.has(value):
			counts[value] += 1
		elif bad_value == "":
			bad_value = "%s=%s" % [key, value]
		if not ledger.has(key):
			if missing_gauge == "":
				missing_gauge = key
			continue
		var gauge := str(ledger[key])
		if gauges.has(gauge):
			gauges[gauge] += 1
		elif bad_gauge == "":
			bad_gauge = "%s=%s" % [key, gauge]

	expect.call(rail == RAIL_EDGES, "01 印刷铁路 %d 条 · 实 %d" % [RAIL_EDGES, rail])
	expect.call(counts.single == SINGLE_EDGES and counts.double == DOUBLE_EDGES,
		"01 单/双线 %d/%d · 实 %d/%d" % [SINGLE_EDGES, DOUBLE_EDGES, counts.single, counts.double])
	expect.call(bad_value == "", "01 铁路只有 single/double%s" % (" · " + bad_value if bad_value else ""))
	expect.call(missing_gauge == "", "01 每条铁路都有初始轨距%s" % (" · " + missing_gauge if missing_gauge else ""))
	expect.call(extra_gauge == "", "01 轨距表只含铁路边%s" % (" · " + extra_gauge if extra_gauge else ""))
	expect.call(bad_gauge == "", "01 轨距只有 standard/broad%s" % (" · " + bad_gauge if bad_gauge else ""))
	expect.call(gauges.standard == STANDARD_EDGES and gauges.broad == BROAD_EDGES,
		"01 标准/宽轨 %d/%d · 实 %d/%d" % [STANDARD_EDGES, BROAD_EDGES, gauges.standard, gauges.broad])
	expect.call(DnieperRail.gauge_side("standard") == "axis"
		and DnieperRail.gauge_side("broad") == "soviet"
		and DnieperRail.gauge_side("axis") == "axis"
		and DnieperRail.gauge_side("soviet") == "soviet",
		"01 书明轨距归一到阵营，08 的 axis/soviet 原样保留")
	expect.call(DnieperRail.side_gauge("axis") == "standard" and DnieperRail.side_gauge("soviet") == "broad",
		"阵营期望轨距：轴心标准轨、苏军宽轨")
	var double_edge := DnieperRail.edge(graph, {}, "A1.30", "A2.29")
	expect.call(not double_edge.is_empty() and double_edge.multiTrack == true and double_edge.gauge == "standard",
		"双线铁路边带 multiTrack，双向同一个值")


static func _check_heads(expect: Callable, data: Dictionary, graph: Dictionary) -> void:
	var markers: Array = data.opening.get("railheads", [])
	expect.call(markers.size() == OPENING_MARKERS, "01 初设 Railhead 标记 %d 个 · 实 %d" % [OPENING_MARKERS, markers.size()])
	var junctions := []
	for marker: Dictionary in markers:
		junctions.append(str(marker.get("hex", "")))
	var heads := DnieperRail.railheads(graph, junctions)
	expect.call(heads.size() == EXPECTED_HEADS.size(),
		"01 当前 Railhead %d 个 · 实 %d" % [EXPECTED_HEADS.size(), heads.size()])
	var seen := {}
	for head: Dictionary in heads:
		var hex := str(head.get("hex", ""))
		seen[hex] = true
		var expected: Array = EXPECTED_HEADS.get(hex, [])
		var actual := []
		for track: Dictionary in head.get("tracks", []):
			actual.append("%s:%s" % [str(track.get("to", "")), str(track.get("gauge", ""))])
		actual.sort()
		var want := expected.duplicate()
		want.sort()
		expect.call(not expected.is_empty() and actual == want,
			"Railhead %s 的邻轨 %s · 实 %s" % [hex, str(want), str(actual)])
	var extra := ""
	for hex: String in EXPECTED_HEADS:
		if not seen.has(hex):
			extra = hex
			break
	expect.call(extra == "", "01 当前 Railhead 覆盖全部端头%s" % (" · 缺 " + extra if extra else ""))


## 01 的 standard/broad 与 08 的 axis/soviet 都必须能直接用于铁路 trace。
static func _check_trace(expect: Callable, graph: Dictionary) -> void:
	expect.call(SupplyTrace.rail_can_trace(graph, "B43.20", "B44.19", "soviet")
		and not SupplyTrace.rail_can_trace(graph, "B43.20", "B44.19", "axis"),
		"01 宽轨边只给苏军铁路 trace")
	expect.call(SupplyTrace.rail_can_trace(graph, "A1.11", "A2.11", "axis")
		and not SupplyTrace.rail_can_trace(graph, "A1.11", "A2.11", "soviet"),
		"01 标准轨边只给轴心铁路 trace")
	expect.call(not SupplyTrace.rail_can_trace(graph, "D14.3", "D15.3", "soviet"),
		"01 Kherson 铁路轮渡不是铁路 trace 边")
	expect.call(not SupplyTrace.rail_can_trace(graph, "A1.0", "A1.1", "axis"),
		"01 无印刷铁路的格边不能铁路 trace")

	var bundle := ScorpionData.read_for(BUNDLE_08_REL, SCENARIO_08)
	expect.call(bundle.ok, bundle.get("errorMessage", "08 铁路数据包可读"))
	if not bundle.ok:
		return
	var graph_08: Dictionary = bundle.value.view.mapGraph
	expect.call(SupplyTrace.rail_can_trace(graph_08, "s15.01", "s15.02", "axis")
		and not SupplyTrace.rail_can_trace(graph_08, "s15.01", "s15.02", "soviet"),
		"08 axis 轨距边行为不变")
	expect.call(SupplyTrace.rail_can_trace(graph_08, "s21.09", "s21.10", "soviet")
		and not SupplyTrace.rail_can_trace(graph_08, "s21.09", "s21.10", "axis"),
		"08 soviet 轨距边行为不变")


## 13.3f 换轨后 ledger 覆盖印刷轨距；端头随轨距边界移动。
static func _check_ledger(expect: Callable, graph: Dictionary, data: Dictionary) -> void:
	var junctions := []
	for marker: Dictionary in data.opening.get("railheads", []):
		junctions.append(str(marker.get("hex", "")))
	var ledger := {"B43.20|B44.19": "standard"}
	var edge := DnieperRail.edge(graph, ledger, "B44.19", "B43.20")
	expect.call(not edge.is_empty() and edge.gauge == "standard", "ledger 覆盖印刷宽轨为 standard")
	var heads := DnieperRail.railheads(graph, junctions, ledger)
	var hexes := []
	for head: Dictionary in heads:
		hexes.append(str(head.get("hex", "")))
	expect.call(heads.size() == EXPECTED_HEADS.size() + 1,
		"单边换轨后当前 Railhead %d 个 · 实 %d" % [EXPECTED_HEADS.size() + 1, heads.size()])
	expect.call(hexes.has("B44.19") and not hexes.has("B43.20"),
		"轨距边界移到 B44.19，B43.20 变成中间站")
