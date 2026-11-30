extends RefCounted

## TTW 1.4 伏尔加级河与 1.4a 桥瞬毁。
## 对照 src/ttw/campaign/volga-movement.ts、bridge.ts 与 src/match/campaign-volga-bridges.ts。
## 数据事实：mapGraph.edges 的 river=="volga" 格边属于 D32.33–D11.02 段；
## 河上有 road/rail 且 bridge==true 的格边就是印刷伏尔加级桥（剧本 01 开局全为 intact）。

const Result := preload("res://scripts/core/result.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")

const VOLGA := "volga"
const MAJOR := "major"
const INTACT := "intact"
const DESTROYED := "destroyed"
const REPAIRED := "repaired"
const NONE := "none"
const UNSEEN := "unseen"
const PENDING := "pending"
const RESOLVED := "resolved"


static func river_of(graph: Dictionary, from: String, to: String) -> String:
	var edge: Variant = TerrainCost.edge_between(graph, from, to)
	if not edge is Dictionary:
		return ""
	return str((edge as Dictionary).get("river", ""))


## TTW 1.4：第聂伯河分 Major（D31.34 及以北）与 Volga-Class（D32.33–D11.02 段）。
static func is_volga(graph: Dictionary, from: String, to: String) -> bool:
	return river_of(graph, from, to) == VOLGA


static func is_major(graph: Dictionary, from: String, to: String) -> bool:
	return river_of(graph, from, to) == MAJOR


## TTW 1.4a：有公路或铁路跨过伏尔加级河格边处才是可炸的伏尔加级桥。
static func is_printed_bridge(graph: Dictionary, from: String, to: String) -> bool:
	var edge: Variant = TerrainCost.edge_between(graph, from, to)
	if not edge is Dictionary:
		return false
	var facts: Dictionary = edge
	return str(facts.get("river", "")) == VOLGA and facts.get("bridge") == true \
		and (facts.get("road") != null or facts.get("rail") != null)


static func printed_bridges(graph: Dictionary) -> Array:
	var result := []
	var edges: Dictionary = graph.get("edges", {})
	for key: String in edges:
		var parts := key.split("|")
		if parts.size() == 2 and is_printed_bridge(graph, parts[0], parts[1]):
			result.append(key)
	result.sort()
	return result


## 当前桥况；未记录时印刷桥按剧本 01「All Volga Class Bridges are intact」处理。
static func condition(state: Dictionary, graph: Dictionary, from: String, to: String) -> String:
	if not is_volga(graph, from, to):
		return NONE
	var key := TerrainCost.edge_key(from, to)
	var records: Dictionary = state.get("volgaBridges", {})
	var record: Variant = records.get(key)
	if record is Dictionary:
		return str((record as Dictionary).get("condition", INTACT))
	if is_printed_bridge(graph, from, to):
		return INTACT
	return NONE


static func first_approach(state: Dictionary, key: String) -> String:
	var record: Variant = state.get("volgaBridges", {}).get(key)
	if record is Dictionary:
		return str((record as Dictionary).get("firstApproach", UNSEEN))
	return UNSEEN


## TTW 1.4a：仅第一枚苏军战斗单位进入桥任一端时，才向轴心提出炸桥机会。
static func decisions_at(state: Dictionary, graph: Dictionary, unit: Dictionary, destination: String) -> Array:
	if str(unit.get("side", "")) != "soviet" or unit.get("combat") != true:
		return []
	var offers := []
	var neighbors: Array = graph.get("neighbors", {}).get(destination, [])
	for raw: Variant in neighbors:
		var near := str(raw)
		var key := TerrainCost.edge_key(destination, near)
		if not is_printed_bridge(graph, destination, near):
			continue
		if condition(state, graph, destination, near) != INTACT:
			continue
		if first_approach(state, key) != UNSEEN:
			continue
		offers.append(key)
	offers.sort()
	return offers


## 沿整条路线逐个进入格收集首次接近的桥；同一格可同时位于两座桥端。
static func decisions_for_path(state: Dictionary, graph: Dictionary, mover: Dictionary, path: Array) -> Array:
	var offers := []
	for raw: Variant in path:
		for key: Variant in decisions_at(state, graph, mover, str(raw)):
			if not offers.has(key):
				offers.append(key)
	offers.sort()
	return offers


## answers 形如 {edgeKey: "destroy" | "decline"}；必须恰好覆盖本步提出的全部桥。
## 无论炸与不炸，该桥的首次接近机会都立即用掉（bridge.ts resolveBridgeDecision）。
static func settle_decisions(state: Dictionary, offers: Array, answers: Variant) -> Dictionary:
	if not answers is Dictionary:
		return Result.failure("movement_bridge_decision",
			"苏军战斗单位首次进入伏尔加桥端，轴心须立即选择炸桥：%s" % ", ".join(offers))
	var chosen: Dictionary = answers
	for key: Variant in chosen:
		if not offers.has(str(key)):
			return Result.failure("movement_bridge_decision", "该格边不是本次提出的伏尔加桥：%s" % str(key))
	for key: String in offers:
		if not chosen.has(key):
			return Result.failure("movement_bridge_decision", "尚未选择是否炸毁伏尔加桥：%s" % key)
		var answer := str(chosen[key])
		if answer != "destroy" and answer != "decline":
			return Result.failure("movement_bridge_decision", "伏尔加桥决定只能是 destroy 或 decline")
	var next: Dictionary = state.duplicate(true)
	var records: Dictionary = next.get("volgaBridges", {})
	for key: String in offers:
		var record: Dictionary = records.get(key, {"condition": INTACT})
		if str(chosen[key]) == "destroy":
			record["condition"] = DESTROYED
		record["firstApproach"] = RESOLVED
		records[key] = record
	next["volgaBridges"] = records
	return Result.success(next)


## TTW 1.4b：河面连续三个 Freeze 回合后为 Ice；冰情由战役天气历史维护。
static func ice(state: Dictionary) -> bool:
	return bool(state.get("weatherHistory", {}).get("ice", false))


static func ferry_at(state: Dictionary, side: String, hex: String) -> bool:
	for raw: Variant in state.get("ferries", []):
		if not raw is Dictionary:
			continue
		var marker: Dictionary = raw
		if str(marker.get("side", "")) == side and str(marker.get("hex", "")) == hex:
			return true
	return false


static func _routes(graph: Dictionary, from: String, to: String) -> Array:
	var edge: Variant = TerrainCost.edge_between(graph, from, to)
	if not edge is Dictionary:
		return []
	var facts: Dictionary = edge
	if facts.get("road") != null:
		return ["road"]
	if facts.get("rail") != null:
		return ["rail"]
	return []


## TTW 1.4b / 1.5a：非完好桥只有 Leg 可过——经炸桥、渡口或冰面；完好/修复桥按 Major 河取费。
## 返回数值、\"all\"（耗尽当步移动力）或 null（不可通行），与 campaign_ordinary_step_cost 同口径。
static func crossing_cost(state: Dictionary, graph: Dictionary, side: String, from: String, to: String,
		mobility: String, ground: String, data: Dictionary = {}) -> Variant:
	if not is_volga(graph, from, to):
		return null
	if not ground in ["dry", "freeze", "mud"]:
		return null
	var terrains: Variant = graph.get("terrains", {}).get(to)
	if not terrains is Array:
		return null
	var cell := []
	for terrain: String in terrains:
		if terrain != "Village":
			cell.append(terrain)
	var bridge := condition(state, graph, from, to)
	if bridge == INTACT or bridge == REPAIRED:
		var routes := _routes(graph, from, to)
		if routes.is_empty():
			return null
		return TerrainCost.ordinary_terrain_cost(cell, "major", routes, mobility, ground, data)
	if mobility != "leg":
		return null
	var frozen := ice(state)
	var ferry: bool = not frozen and (ferry_at(state, side, from) or ferry_at(state, side, to))
	if not (frozen or bridge == DESTROYED or ferry):
		return null
	if TerrainCost.ground_cell_cost(cell, mobility, ground, data) == null:
		return null
	return "all"


const KHERSON_EDGE := "D14.3|D15.3"
const ADVANCE_RE_LIMIT := 3


static func is_kherson(graph: Dictionary, from: String, to: String) -> bool:
	return TerrainCost.edge_key(from, to) == KHERSON_EDGE


## TTW 1.4c：完好/修复桥任何单位可攻；炸桥、渡口仅 Leg；无桥无渡口还须冰面；
## 赫尔松铁路渡口仅 Leg 可攻（Q02）。
static func attack_eligible(state: Dictionary, graph: Dictionary, side: String, from: String, to: String,
		mobility: String) -> bool:
	if not is_volga(graph, from, to):
		return true
	if is_kherson(graph, from, to):
		return mobility == "leg"
	var bridge := condition(state, graph, from, to)
	if bridge == INTACT or bridge == REPAIRED:
		return true
	if mobility != "leg":
		return false
	if bridge == DESTROYED:
		return true
	var ferry: bool = not ice(state) and (ferry_at(state, side, from) or ferry_at(state, side, to))
	return ferry or ice(state)


## TTW 1.4c（p.33 规则复述框）：跨渡口攻击力 ×¼；完好/修复桥不享此减力。
static func ferry_attack_factor(state: Dictionary, graph: Dictionary, side: String, from: String,
		to: String) -> float:
	if not is_volga(graph, from, to):
		return 1.0
	var bridge := condition(state, graph, from, to)
	if bridge == INTACT or bridge == REPAIRED or ice(state):
		return 1.0
	if ferry_at(state, side, from) or ferry_at(state, side, to):
		return 0.25
	return 1.0


## TTW 1.4c：完好/修复桥任何单位可撤；冻结时仅 Leg 可撤；渡口与赫尔松铁路渡口不可撤退。
static func retreat_eligible(state: Dictionary, graph: Dictionary, from: String, to: String,
		mobility: String) -> bool:
	if not is_volga(graph, from, to):
		return true
	if is_kherson(graph, from, to):
		return false
	var bridge := condition(state, graph, from, to)
	if bridge == INTACT or bridge == REPAIRED:
		return true
	return mobility == "leg" and ice(state)
