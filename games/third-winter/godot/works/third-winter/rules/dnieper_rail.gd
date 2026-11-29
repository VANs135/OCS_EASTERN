extends RefCounted

## 剧本 01 铁路轨距与 Railhead 推导（TS src/match/campaign-rail-network.ts）。
##
## 印刷铁路只在 mapGraph.edges[*].rail 出现，逐边初始轨距在 mapGraph.railGauge：
## 01 用 standard/broad，08 用 axis/soviet。本模块不改数据，只把书明轨距名归一成
## 阵营比较用值，并复刻 campaignRailheads 的“当前端头”推导。
##
## 初始 railhead 标记只负责给轨距图一个起点；当前 railhead 必须从轨距 ledger
## 重新推导，不能把 opening.railheads 当作当前位置（campaign-rail-network.ts 注释）。

const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")

## TTW 1.4d 永久铁路轮渡：地图上即便有铁路线，也不得作为铁路 trace 边。
const KHERSON_RAIL_FERRY := "D14.3|D15.3"


## TTW 1.2 国籍轨距：轴心=标准轨、苏军=宽轨。
static func gauge_side(gauge: String) -> String:
	if gauge == "standard":
		return "axis"
	if gauge == "broad":
		return "soviet"
	return gauge


static func side_gauge(side: String) -> String:
	return "standard" if side == "axis" else "broad"


## campaignRailEdge：邻居、印刷铁路与轮渡排除后，用当前 ledger 覆盖印刷轨距。
## 返回空字典表示该 hexside 不是可用的铁路边。
static func edge(graph: Dictionary, ledger: Dictionary, from: String, to: String) -> Dictionary:
	var key := TerrainCost.edge_key(from, to)
	if key == KHERSON_RAIL_FERRY:
		return {}
	var neighbors: Array = graph.get("neighbors", {}).get(from, [])
	if not neighbors.has(to):
		return {}
	var printed: Variant = graph.get("edges", {}).get(key, null)
	if printed == null or printed.get("rail") == null:
		return {}
	var raw := str(ledger.get(key, graph.get("railGauge", {}).get(key, "axis")))
	return {"gauge": raw, "multiTrack": str(printed.get("rail")) == "double"}


## 当前铁路 trace 是否可由 side 使用：印刷铁路 + 当前轨距属于该阵营。
static func can_trace(graph: Dictionary, ledger: Dictionary, from: String, to: String, side: String) -> bool:
	var found := edge(graph, ledger, from, to)
	return not found.is_empty() and gauge_side(str(found.gauge)) == side


## campaignRailheads：从 ledger 涉及格与初始 junction 出发，遍历连通印刷铁路。
## 一格同时接触两种轨距、且至少一种轨距只经一条边到达，才是当前 railhead。
static func railheads(graph: Dictionary, junctions: Array, ledger := {}) -> Array:
	var adjacency := {}
	var queued := {}
	var queue := []
	var enqueue := func(hex: String) -> void:
		if hex == "" or queued.has(hex):
			return
		queued[hex] = true
		queue.append(hex)
	for key: String in ledger.keys():
		var ends := key.split("|")
		if ends.size() == 2:
			enqueue.call(ends[0])
			enqueue.call(ends[1])
	for hex: String in junctions:
		enqueue.call(hex)

	var index := 0
	while index < queue.size():
		var hex: String = queue[index]
		index += 1
		for to: String in graph.get("neighbors", {}).get(hex, []):
			var found := edge(graph, ledger, hex, to)
			if found.is_empty():
				continue
			enqueue.call(to)
			var tracks: Array = adjacency.get(hex, [])
			var seen := false
			for track: Dictionary in tracks:
				if str(track.get("to", "")) == to:
					seen = true
					break
			if not seen:
				tracks.append({"to": to, "gauge": found.gauge})
			adjacency[hex] = tracks

	var result := []
	for hex: String in adjacency:
		var tracks: Array = adjacency[hex]
		var counts := {}
		for track: Dictionary in tracks:
			var gauge := str(track.get("gauge", ""))
			counts[gauge] = int(counts.get(gauge, 0)) + 1
		if counts.size() < 2:
			continue
		var branch_end := false
		for count: int in counts.values():
			if count == 1:
				branch_end = true
				break
		if branch_end:
			result.append({"hex": hex, "tracks": tracks})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("hex", "")) < str(b.get("hex", "")))
	return result
