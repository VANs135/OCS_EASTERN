extends RefCounted

## TTW Terrain Effects Chart and OCS 6.1d/6.2 step costs
## (src/ttw/ground-terrain.ts and src/ttw/scorpion/terrain-cost.ts).
## Columns of the TEC are Track, Truck and Leg; Axis Player Booklet p.8.

const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const SeriesEngineering := preload("res://scripts/rules/series/engineering.gd")
const MOBILITY_INDEX := {"track": 0, "truck": 1, "leg": 2}

const DRY := {
	"Open": [1, 1, 1], "Hills": [1, 2, 1], "Woods": [2, 3, 1], "Forest": [3, 4, 2],
	"Rough": [3, 5, 2], "Mountain": [null, null, "all"], "Swamp": [null, null, 3],
	"Village": [0, 0, 0], "Minor City": [1, 1, 1], "Major City": [1, 1, 1],
}
const FREEZE := {
	"Open": [1, 1, 1], "Hills": [1, 2, 1], "Woods": [2, 3, 1], "Forest": [3, 4, 2],
	"Rough": [3, 5, 2], "Mountain": [null, null, "all"], "Swamp": [5, 6, 3],
	"Village": [0, 0, 0], "Minor City": [1, 1, 1], "Major City": [1, 1, 1],
}
const MUD := {
	"Open": [3, 8, 2], "Hills": [2, 6, 1], "Woods": [6, "all", 2], "Forest": ["all", "all", 2],
	"Rough": [4, 6, 2], "Mountain": [null, null, "all"], "Swamp": [null, null, 4],
	"Village": [0, 0, 0], "Minor City": [1, 1, 1], "Major City": [1, 1, 1],
}
const GROUND_COSTS := {"dry": DRY, "freeze": FREEZE, "mud": MUD}

const MINOR_DRY := [3, 5, 1]
const MINOR_FREEZE := [2, 3, 0]
const MAJOR_DRY := [null, null, "all"]
const MAJOR_FREEZE := [4, 6, 2]


## TTW 1.5 — a pontoon track bridges an ordinary river with no printed crossing.
static func admits_pontoon_track_bridge(barrier: String, routes: Array) -> bool:
	return SeriesEngineering.admits_bridge(barrier, routes)


static func ground_cell_cost(terrains: Array, mobility: String, ground: String, data: Dictionary = {}) -> Variant:
	var costs := []
	for terrain: String in terrains:
		costs.append(GROUND_COSTS[ground].get(terrain)[MOBILITY_INDEX[mobility]])
	var rules := SeriesRules.implementation(data, SeriesRules.GROUND_TERRAIN)
	return rules.most_expensive(costs)


## Ordinary hexsides; Volga-class and ferry traffic keep separate TTW crossing rules.
static func ordinary_terrain_cost(terrains: Array, barrier: String, routes: Array,
		mobility: String, ground: String, data: Dictionary = {}) -> Variant:
	var index: int = MOBILITY_INDEX[mobility]
	# src/ttw/ground-terrain.ts：只有 blocked 格边不加成，其余未列名格边一律按 0 计。
	var hexside: Variant = 0
	if barrier == "minor":
		hexside = (MINOR_FREEZE if ground == "freeze" else MINOR_DRY)[index]
	elif barrier == "major":
		hexside = (MAJOR_FREEZE if ground == "freeze" else MAJOR_DRY)[index]
	elif barrier == "blocked":
		hexside = null
	# TTW TEC — a rail line used for ground movement costs the same MP as a track.
	var route_costs := []
	for route: String in routes:
		if route == "road":
			route_costs.append(2 if ground == "mud" and mobility == "truck" else (1 if ground == "mud" else 0.5))
		else:
			route_costs.append(4 if ground == "mud" and mobility == "truck" else 1)
	var rules := SeriesRules.implementation(data, SeriesRules.GROUND_TERRAIN)
	return rules.select_cost(ground_cell_cost(terrains, mobility, ground, data), hexside, route_costs)


static func edge_key(a: String, b: String) -> String:
	return "%s|%s" % [a, b] if a < b else "%s|%s" % [b, a]


static func _edge(graph: Dictionary, from: String, to: String) -> Variant:
	return graph.get("edges", {}).get(edge_key(from, to), null)


## 公开边表查询（战斗地形校验用）。
static func edge_between(graph: Dictionary, from: String, to: String) -> Variant:
	return _edge(graph, from, to)


static func _terrains(graph: Dictionary, hex: String) -> Variant:
	return graph.get("terrains", {}).get(hex, null)


## OCS 6.1d and 6.2 — scorpionStepCost. Callers may ask for the Normal (dry) column.
static func step_cost(graph: Dictionary, from: String, to: String, mobility: String, weather: String,
		use_routes := true, data: Dictionary = {}) -> Variant:
	var edge: Variant = _edge(graph, from, to)
	if edge == null:
		return null
	var a: Variant = _terrains(graph, from)
	var b: Variant = _terrains(graph, to)
	if a == null or b == null:
		return null
	var river: Variant = edge.get("river")
	var route: Variant = null
	if use_routes and (river == null or edge.get("bridge") == true):
		route = edge.get("road")
		if route == null and edge.get("rail") != null:
			route = "rail"
	if route == null and ground_cell_cost(a, mobility, weather, data) == null:
		return null
	var routes := [] if route == null else [route]
	return ordinary_terrain_cost(b, "none" if river == null else river, routes, mobility, weather, data)


## 01 战役层的普通地形取费：src/match/campaign-movement-board.ts 的 cost 普通分支。
## 只结算目的格（Village 不另计费）与格边通行事实；出发格不设门槛——01 的 TS 板
## 允许单位离开任何格，scorpionStepCost 的出发格 null 检查只属于 08。
## 伏尔加格边由 volga 专规（ttwVolgaMovementCost、渡口/冰面）单独处理，不在此列。
static func campaign_ordinary_step_cost(graph: Dictionary, from: String, to: String, mobility: String,
		weather: String, data: Dictionary = {}) -> Variant:
	if not GROUND_COSTS.has(weather):
		return null
	var edge: Variant = _edge(graph, from, to)
	if edge == null:
		return null
	var terrains: Variant = _terrains(graph, to)
	if terrains == null:
		return null
	var cell := []
	for terrain: String in terrains:
		if terrain != "Village":
			cell.append(terrain)
	var river: Variant = edge.get("river")
	var route: Variant = null
	if river == null or edge.get("bridge") == true:
		route = edge.get("road")
		if route == null and edge.get("rail") != null:
			route = "rail"
	var routes := [] if route == null else [route]
	return ordinary_terrain_cost(cell, "none" if river == null else str(river), routes, mobility, weather, data)


## 01 补给 trace 的逐边取费：src/match/dnieper-ground-movement.ts 的 dnieperTraceCost。
## 与普通移动同表，但 trace 只接受 dry/freeze/mud，且伏尔加格边由专规另行处理。
static func campaign_trace_step_cost(graph: Dictionary, from: String, to: String, mobility: String,
		weather: String, data: Dictionary = {}) -> Variant:
	if weather != "dry" and weather != "freeze" and weather != "mud":
		return null
	var edge: Variant = _edge(graph, from, to)
	if edge == null:
		return null
	if str(edge.get("river", "")) == "volga":
		return null
	return campaign_ordinary_step_cost(graph, from, to, mobility, weather, data)


## Freeze weather lets a hexside keep whichever of the normal or frozen costs is lower.
static func trace_step_cost(graph: Dictionary, from: String, to: String, mobility: String,
		weather: String, data: Dictionary = {}) -> Variant:
	var normal: Variant = step_cost(graph, from, to, mobility, "dry", true, data)
	if weather != "freeze":
		return normal
	var reduced: Variant = step_cost(graph, from, to, mobility, "freeze", true, data)
	if not (reduced is float or reduced is int):
		return normal
	if normal is float or normal is int:
		return minf(float(normal), float(reduced))
	return reduced
