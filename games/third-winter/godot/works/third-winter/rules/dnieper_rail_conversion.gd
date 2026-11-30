extends RefCounted

## 剧本 01 铁路工兵 13.3f-B 整格换轨（TS campaign-rail-conversion.ts）。
##
## 换轨按“进入的铁路格”整格改所有相邻铁路边，不按选定子集；分边改写会在同一
## 分界留下两个假端头。这里只做纯规则与拒绝原因，单位是否具备 rail_repair
## 由 is_repair_unit 单独判定，回合计数/MA 由调用方提供。

const DnieperRail := preload("res://works/third-winter/rules/dnieper_rail.gd")
const SeriesRailConversion := preload("res://scripts/rules/series/rail_conversion.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")


## OCS 13.3f-B / 5.10e：判定在通规 rail_conversion.gd；本文件只把剧本事实接上。
static func refusal(mode: Dictionary, current_ma: float, converted: int, raw_enemy_zoc: bool,
		used_newly_converted: bool) -> String:
	return SeriesRailConversion.refusal(mode, current_ma, converted, raw_enemy_zoc, used_newly_converted)


static func is_repair_unit(unit: Dictionary) -> bool:
	return SeriesRailConversion.is_repair_unit(unit)


## 成功返回 {ok:true, ledger, changed, gauge}；失败返回 {ok:false, reason, hex}。
static func plan(graph: Dictionary, ledger: Dictionary, hex: String, side: String, connections: Array,
		mode: Dictionary, current_ma: float, converted: int, raw_enemy_zoc: bool,
		used_newly_converted := false) -> Dictionary:
	var reason := refusal(mode, current_ma, converted, raw_enemy_zoc, used_newly_converted)
	if reason != "":
		return {"ok": false, "reason": reason, "hex": hex}

	var rail_edges := []
	for to: String in graph.get("neighbors", {}).get(hex, []):
		var edge := DnieperRail.edge(graph, ledger, hex, to)
		if not edge.is_empty():
			rail_edges.append({"to": to, "gauge": str(edge.gauge)})
	if rail_edges.is_empty():
		return {"ok": false, "reason": "rail-edge-not-convertible", "hex": hex}
	for connection: String in connections:
		var found := false
		for item: Dictionary in rail_edges:
			if str(item.get("to", "")) == connection:
				found = true
				break
		if not found:
			return {"ok": false, "reason": "rail-edge-not-convertible", "hex": hex}

	var gauge := DnieperRail.side_gauge(side)
	var edges: Dictionary = ledger.duplicate()
	var changed := []
	for item: Dictionary in rail_edges:
		if str(item.get("gauge", "")) == gauge:
			continue
		var to := str(item.get("to", ""))
		edges[TerrainCost.edge_key(hex, to)] = gauge
		changed.append(to)
	if changed.is_empty():
		return {"ok": false, "reason": "rail-edge-not-convertible", "hex": hex}
	changed.sort()
	return {"ok": true, "hex": hex, "ledger": edges, "changed": changed, "gauge": gauge}
