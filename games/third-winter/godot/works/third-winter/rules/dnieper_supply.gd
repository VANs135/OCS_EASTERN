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
	if unit.get("moveMode") == true or str(unit.get("mode", "combat")) != "combat":
		return false
	return unit.get("disorganized") != true and unit.get("reserve") != true


## OCS 4.6 / 9.11 团级当量折算：多军力单位每损失 1 点军力，RE 规模减 1；
## 其他战斗单位承受军力损失时视为只有 1 点军力（即整枚消灭），所以这里只做减法。
## extra_losses 是本阶段新落的损失；返回 0 表示该单位已不再保有 RE（应进 Dead Pile）。
static func current_re(unit: Dictionary, extra_losses := 0) -> int:
	var printed := int(unit.get("printedRe", 0)) if unit.get("printedRe") != null else 0
	var base := int(unit.get("currentRe", printed)) if unit.get("currentRe") != null else printed
	return maxi(0, base - maxi(0, extra_losses))


## TS campaignGroundPosition 的 01 开局快照：敌我战斗格、未抵消敌 ZOC 与可投送 HQ。
## units_override / control_override 让战役层用当前盘面而非初设快照重算。
static func facts(data: Dictionary, side: String, units_override: Variant = null,
		control_override: Variant = null) -> Dictionary:
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var opening: Dictionary = data.get("opening", {})
	var units: Dictionary = units_override if units_override is Dictionary else opening.get("units", {})
	var hex_control: Dictionary = control_override if control_override is Dictionary else opening.get("hexControl", {})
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

	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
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
		var mode := str(unit.get("mode", "combat"))
		# 12.3b-C：战略模式的 HQ 不投送补给（TS campaignThrowHeadquarters 直接跳过）。
		if mode == "strat":
			continue
		var copy := head.duplicate()
		copy["id"] = id
		copy["hex"] = str(unit.get("hex", ""))
		# 投送范围是印刷值且随面变化（combatStats/moveStats.dropRange），
		# 初设缓存的 throwRange 只是 combat 面值，换面后必须重算。
		var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
		var stats: Dictionary = definition.get("moveStats" if mode == "move" else "combatStats", {})
		var printed: Variant = stats.get("dropRange")
		if printed is float or printed is int:
			copy["throwRange"] = float(printed)
		if head.get("kessel") == true:
			copy["selfContained"] = true
		headquarters.append(copy)

	var sources := []
	for hex: Variant in data.get("view", {}).get("supplySources", {}).get(side, []):
		sources.append(str(hex))
	var controlled := []
	for hex: String in hex_control:
		if str(hex_control[hex]) == side:
			controlled.append(hex)

	return {
		"sources": sources,
		"controlled": controlled,
		"enemyCombat": _keys(enemy_combat),
		"enemyZoc": _keys(enemy_zoc),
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


static func network(data: Dictionary, side: String, ice := false, units_override: Variant = null,
		control_override: Variant = null, weather_override := "") -> RefCounted:
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var weather := weather_override if weather_override != "" \
		else str(data.get("opening", {}).get("weather", {}).get("ground", "dry"))
	var unload := detrainable_hexes(data)
	var cost := func(from: String, to: String, mobility: String) -> Variant:
		return TerrainCost.campaign_trace_step_cost(graph, from, to, mobility, weather, data)
	var can_trace := func(from: String, to: String) -> bool:
		return _rail_can_trace(graph, from, to, side, ice)
	var rail_neighbors := func(hex: String) -> Array:
		return _rail_neighbors(graph, hex, ice)
	var detrainable := func(hex: String) -> bool: return unload.has(hex)
	return SupplyTrace.network_for(data, graph, facts(data, side, units_override, control_override), side, weather,
		cost, can_trace, rail_neighbors, detrainable)


## 具象补给同时写战役账与地图投影；两者同源，避免只更新一侧。
static func credit_dump(state: Dictionary, side: String, hex: String, tokens: int) -> void:
	var dumps: Dictionary = state.get("supplyDumps", {})
	if not dumps.has(side):
		dumps[side] = {}
	var by_hex: Dictionary = dumps[side]
	by_hex[hex] = int(by_hex.get(hex, 0)) + tokens
	state["supplyDumps"] = dumps
	var opening_dumps: Dictionary = state.get("opening", {}).get("dumps", {})
	var dump_id := "supply:%s:%s" % [side, hex]
	if opening_dumps.has(dump_id):
		opening_dumps[dump_id].tokens = int(opening_dumps[dump_id].get("tokens", 0)) + tokens
	else:
		opening_dumps[dump_id] = {"side": side, "tokens": tokens, "location": "on-map", "hex": hex}


## 从具象补给堆扣 T；不足时不改账。返回是否扣款成功。
static func debit_dump(state: Dictionary, side: String, hex: String, tokens: int) -> bool:
	if tokens <= 0:
		return false
	var dumps: Dictionary = state.get("supplyDumps", {})
	var by_hex: Dictionary = dumps.get(side, {})
	var have := int(by_hex.get(hex, 0))
	if have < tokens:
		return false
	if have == tokens:
		by_hex.erase(hex)
	else:
		by_hex[hex] = have - tokens
	dumps[side] = by_hex
	state["supplyDumps"] = dumps
	var opening_dumps: Dictionary = state.get("opening", {}).get("dumps", {})
	var dump_id := "supply:%s:%s" % [side, hex]
	if opening_dumps.has(dump_id):
		var left := int(opening_dumps[dump_id].get("tokens", 0)) - tokens
		if left <= 0:
			opening_dumps.erase(dump_id)
		else:
			opening_dumps[dump_id].tokens = left
	return true


## 当前战役盘面的网络：初设以后移动/夺取的单位与控制必须进入 trace。
static func network_for(state: Dictionary, data: Dictionary, side: String, ice := false) -> RefCounted:
	var weather_value: Variant = state.get("weather")
	var weather := str((weather_value as Dictionary).get("ground", "")) if weather_value is Dictionary else ""
	return network(data, side, ice, state.get("opening", {}).get("units", {}),
		state.get("opening", {}).get("hexControl", {}), weather)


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
