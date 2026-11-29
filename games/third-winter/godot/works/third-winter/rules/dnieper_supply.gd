extends RefCounted

## 剧本 01 开局补给态势：把 TS dnieperGroundMovementBoard 的 traceSupply 事实
## （边缘补给源、初设控制、HQ 投送、可卸载格、Kessel、Kherson 铁路轮渡、ZOC）
## 接到原生 SupplyTrace 上。只读初设包，不推进回合。
##
## 01 的逐边轨距是 standard/broad；SupplyTrace 已在 rail_can_trace 内归一为阵营。

const SupplyTrace := preload("res://works/third-winter/rules/supply_trace.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")

const KHERSON_WEST := "D14.3"
const KHERSON_EAST := "D15.3"


## OCS 4.5a：战斗面、有补给、可攻击的地面单位投射 ZOC；DG/预备/战略/移动面不投射。
static func projects_zoc(unit: Dictionary) -> bool:
	if unit.get("attackCapable") != true or unit.get("outOfSupply") == true:
		return false
	if unit.get("moveMode") == true:
		return false
	return unit.get("disorganized") != true and unit.get("reserve") != true


## TS campaignGroundPosition 的 01 开局快照：敌我战斗格、未抵消敌 ZOC 与可投送 HQ。
static func facts(data: Dictionary, side: String) -> Dictionary:
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var opening: Dictionary = data.get("opening", {})
	var units: Dictionary = opening.get("units", {})
	var neighbors: Dictionary = graph.get("neighbors", {})
	var friendly_combat := {}
	var enemy_combat := {}
	var enemy_zoc := {}
	for id: String in units:
		var unit: Dictionary = units[id]
		if unit.get("combat") != true:
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		if str(unit.get("side", "")) == side:
			friendly_combat[hex] = true
			continue
		enemy_combat[hex] = true
		if not projects_zoc(unit):
			continue
		for near: String in neighbors.get(hex, []):
			enemy_zoc[near] = true
	var unnegated := {}
	for hex: String in enemy_zoc:
		if not friendly_combat.has(hex):
			unnegated[hex] = true

	var headquarters := []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != side:
			continue
		var hq: Variant = unit.get("headquarters")
		if not hq is Dictionary:
			continue
		var head: Dictionary = hq
		# 2.3a Kessel HQ 只作轴心的 selfContained 源；苏军不并入普通投送。
		if head.get("kessel") == true and side != "axis":
			continue
		var copy := head.duplicate()
		copy["id"] = id
		copy["hex"] = str(unit.get("hex", ""))
		headquarters.append(copy)

	var sources := []
	for hex: Variant in data.get("view", {}).get("supplySources", {}).get(side, []):
		sources.append(str(hex))
	var controlled := []
	for hex: String in opening.get("hexControl", {}):
		if str(opening.hexControl[hex]) == side:
			controlled.append(hex)

	return {
		"sources": sources,
		"controlled": controlled,
		"enemyCombat": _keys(enemy_combat),
		"unnegatedEnemyZoc": _keys(unnegated),
		"headquarters": headquarters,
		"extenders": [],
	}


## TTW 1.2b / 13.3c：可卸载格是 Minor/Major City 与书明 Railhead，不含 Village。
static func detrainable_hexes(data: Dictionary) -> Dictionary:
	var result := {}
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	for hex: String in graph.get("cities", {}):
		var level := str(graph.cities[hex].get("level", ""))
		if level == "Minor City" or level == "Major City":
			result[hex] = true
	for marker: Variant in data.get("opening", {}).get("railheads", []):
		if marker is Dictionary:
			var head: Dictionary = marker
			var hex := str(head.get("hex", ""))
			if hex != "":
				result[hex] = true
	return result


static func network(data: Dictionary, side: String, ice := false) -> RefCounted:
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var weather := str(data.get("opening", {}).get("weather", {}).get("ground", "dry"))
	var unload := detrainable_hexes(data)
	var cost := func(from: String, to: String, mobility: String) -> Variant:
		return TerrainCost.campaign_trace_step_cost(graph, from, to, mobility, weather)
	var can_trace := func(from: String, to: String) -> bool:
		return _rail_can_trace(graph, from, to, side, ice)
	var rail_neighbors := func(hex: String) -> Array:
		return _rail_neighbors(graph, hex, ice)
	var detrainable := func(hex: String) -> bool: return unload.has(hex)
	return SupplyTrace.network(graph, facts(data, side), side, weather, cost, can_trace, rail_neighbors, detrainable)


## 逐枚初设单位判定；返回 id → bool，供 oracle 对照与侧栏补给态势。
static func trace_units(data: Dictionary, side: String, ice := false) -> Dictionary:
	var net := network(data, side, ice)
	var result := {}
	var units: Dictionary = data.get("opening", {}).get("units", {})
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != side:
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		var mobility := str(unit.get("traceDrawMobility", unit.get("mobility", "leg")))
		result[id] = net.has_trace(hex, mobility)
	return result


## TTW 1.4d：Kherson 永久铁路轮渡在非冰面时连接两岸，但不产生地面格边或铁路运输线。
static func _rail_can_trace(graph: Dictionary, from: String, to: String, side: String, ice: bool) -> bool:
	if not ice and _kherson_opposite(from) == to:
		return true
	return SupplyTrace.rail_can_trace(graph, from, to, side)


static func _rail_neighbors(graph: Dictionary, hex: String, ice: bool) -> Array:
	var neighbors: Array = (graph.get("neighbors", {}).get(hex, []) as Array).duplicate()
	var opposite := _kherson_opposite(hex)
	if not ice and opposite != "" and not neighbors.has(opposite):
		neighbors.append(opposite)
	return neighbors


static func _kherson_opposite(hex: String) -> String:
	if hex == KHERSON_WEST:
		return KHERSON_EAST
	if hex == KHERSON_EAST:
		return KHERSON_WEST
	return ""


static func _keys(source: Dictionary) -> Array:
	var result := []
	for key: String in source:
		result.append(key)
	result.sort()
	return result
