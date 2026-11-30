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


# ── 1.5 / 1.5a 舟桥与渡口 ────────────────────────────────────────

const TYPE_DEPLOY_FERRY := "deploy-campaign-ferry"
const TYPE_REMOVE_FERRY := "remove-campaign-ferry"
const FERRY_RE_LIMIT := 3


static func is_pontoon(unit: Dictionary) -> bool:
	if unit.get("combat") != true or not (str(unit.get("kind", "")) in ["land", "hq"]):
		return false
	var abilities: Variant = unit.get("abilities", [])
	return abilities is Array and (abilities as Array).has("pontoon")


static func adjacent_to_volga(graph: Dictionary, hex: String) -> bool:
	for raw: Variant in graph.get("neighbors", {}).get(hex, []):
		if is_volga(graph, hex, str(raw)):
			return true
	return false


static func ferry_of(state: Dictionary, unit_id: String) -> Variant:
	for raw: Variant in state.get("ferries", []):
		if raw is Dictionary and str((raw as Dictionary).get("pontoonId", "")) == unit_id:
			return raw
	return null


## TTW 1.5 A：战斗面舟桥在紧邻伏尔加级河的格可免费放置渡口，立即供 Leg 使用。
static func deploy_ferry(state: Dictionary, actor: String, action: Dictionary,
		data: Dictionary) -> Dictionary:
	var checked := _pontoon_action(state, actor, action, data)
	if not checked.ok:
		return checked
	var unit: Dictionary = checked.value.unit
	var hex := str(unit.get("hex", ""))
	if str(checked.value.ferry) != "":
		return Result.failure("pontoon_ferry_exists", "该舟桥已有渡口标记")
	if ice(state):
		return Result.failure("pontoon_ice", "冰面期不能放置渡口")
	if not adjacent_to_volga(data.get("view", {}).get("mapGraph", {}), hex):
		return Result.failure("pontoon_volga_adjacent", "舟桥必须紧邻伏尔加级河才能放置渡口")
	var next: Dictionary = state.duplicate(true)
	var ferries: Array = (next.get("ferries", []) as Array).duplicate(true)
	ferries.append({"id": "ferry:%s" % str(checked.value.unit_id), "hex": hex,
		"side": actor, "pontoonId": str(checked.value.unit_id)})
	next["ferries"] = ferries
	return Result.success(next)


## TTW 1.5 B：撤除本方渡口；本阶段该渡口不能再用于过河。
static func remove_ferry(state: Dictionary, actor: String, action: Dictionary,
		data: Dictionary) -> Dictionary:
	var checked := _pontoon_action(state, actor, action, data)
	if not checked.ok:
		return checked
	if str(checked.value.ferry) == "":
		return Result.failure("pontoon_ferry_missing", "该舟桥没有可撤除的渡口")
	var next: Dictionary = state.duplicate(true)
	var kept := []
	for raw: Variant in next.get("ferries", []):
		if raw is Dictionary and str((raw as Dictionary).get("pontoonId", "")) == str(checked.value.unit_id):
			continue
		kept.append(raw)
	next["ferries"] = kept
	var progress: Dictionary = next.get("groundMovement", {})
	var used: Array = (progress.get("usedFerryIds", []) as Array).duplicate()
	used.append(str(checked.value.ferry))
	progress["usedFerryIds"] = used
	next["groundMovement"] = progress
	return Result.success(next)


## 1.5/1.5a 的公共入口校验：移动阶段、本方、尚未移动、战斗面舟桥。
static func _pontoon_action(state: Dictionary, actor: String, action: Dictionary,
		_data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != actor:
		return Result.failure("pontoon_phase", "只有本方移动阶段可以操作渡口")
	if str(state.get("movementSegment", "")) != "movement":
		return Result.failure("pontoon_segment", "突破段不能操作渡口")
	var unit_id := str(action.get("unitId", ""))
	var unit: Dictionary = state.get("opening", {}).get("units", {}).get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != actor or not is_pontoon(unit):
		return Result.failure("pontoon_unit", "请选择本方的舟桥单位")
	if str(unit.get("hex", "")) == "":
		return Result.failure("pontoon_unit", "舟桥必须在图上")
	if unit.get("reserve", false) == true or str(unit.get("mode", "combat")) != "combat" \
			or unit.get("moveMode", false) == true:
		return Result.failure("pontoon_mode", "舟桥须以战斗面执行架桥作业")
	if (state.get("groundMovement", {}).get("moved", []) as Array).has(unit_id):
		return Result.failure("pontoon_moved", "本阶段已移动的舟桥不能再作业")
	var marker: Variant = ferry_of(state, unit_id)
	return Result.success({"unit": unit, "unit_id": unit_id,
		"ferry": str((marker as Dictionary).get("id", "")) if marker is Dictionary else ""})


## 只有无印刷桥的伏尔加级河岸才按渡口过河（有炸桥时走桥，不受渡口 3 RE 限制）。
static func ferry_crossing(state: Dictionary, graph: Dictionary, side: String, from: String,
		to: String, mobility: String) -> bool:
	if mobility != "leg" or not is_volga(graph, from, to) or ice(state):
		return false
	if condition(state, graph, from, to) != NONE:
		return false
	return ferry_at(state, side, from) or ferry_at(state, side, to)


## 本次移动在各渡口河岸的 RE 占用；同堆一起过河时按整堆 RE 计。
static func ferry_charges(state: Dictionary, graph: Dictionary, side: String, units: Array,
		path: Array) -> Dictionary:
	var charges := {}
	if units.is_empty() or path.is_empty():
		return charges
	var total_re := 0
	for raw: Variant in units:
		var unit: Dictionary = raw
		if str(unit.get("mobility", "leg")) != "leg":
			return charges
		total_re += int(unit.get("currentRe", unit.get("printedRe", 0)))
	var from := str((units[0] as Dictionary).get("hex", ""))
	for raw: Variant in path:
		var to := str(raw)
		if ferry_crossing(state, graph, side, from, to, "leg"):
			var key := TerrainCost.edge_key(from, to)
			charges[key] = int(charges.get(key, 0)) + total_re
		from = to
	return charges


static func ferry_capacity_error(state: Dictionary, charges: Dictionary) -> String:
	var ledger: Dictionary = state.get("groundMovement", {}).get("crossedReByHexside", {})
	for key: String in charges:
		if int(ledger.get(key, 0)) + int(charges[key]) > FERRY_RE_LIMIT:
			return key
	return ""


static func settle_ferry_charges(state: Dictionary, charges: Dictionary) -> void:
	if charges.is_empty():
		return
	var progress: Dictionary = state.get("groundMovement", {})
	var ledger: Dictionary = (progress.get("crossedReByHexside", {}) as Dictionary).duplicate()
	for key: String in charges:
		ledger[key] = int(ledger.get(key, 0)) + int(charges[key])
	progress["crossedReByHexside"] = ledger
	state["groundMovement"] = progress


## 1.5a：舟桥被毁或在战斗中被逼撤退时，其渡口立即移除。
static func drop_ferries(state: Dictionary) -> void:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var kept := []
	for raw: Variant in state.get("ferries", []):
		if not raw is Dictionary:
			continue
		var marker: Dictionary = raw
		var pontoon := str(marker.get("pontoonId", ""))
		if units.has(pontoon) and str(units[pontoon].get("hex", "")) != "":
			kept.append(marker)
	state["ferries"] = kept


static func remove_ferries_of(state: Dictionary, unit_ids: Array) -> void:
	var kept := []
	for raw: Variant in state.get("ferries", []):
		if raw is Dictionary and (unit_ids as Array).has(str((raw as Dictionary).get("pontoonId", ""))):
			continue
		kept.append(raw)
	state["ferries"] = kept


# ── 1.5b 伏尔加级桥修复 ──────────────────────────────────────────

const TYPE_REPAIR_BRIDGE := "repair-campaign-volga-bridge"
const REPAIR_PHASES := 4


static func destroyed_bridges_at(state: Dictionary, graph: Dictionary, hex: String) -> Array:
	var found := []
	for raw: Variant in graph.get("neighbors", {}).get(hex, []):
		var near := str(raw)
		if is_printed_bridge(graph, hex, near) and condition(state, graph, hex, near) == DESTROYED:
			found.append(TerrainCost.edge_key(hex, near))
	found.sort()
	return found


## TTW 1.5b：战斗面舟桥在本方移动段于被毁桥任一端下达修复令（免费，不掷骰）。
static func declare_repair(state: Dictionary, actor: String, action: Dictionary,
		data: Dictionary) -> Dictionary:
	var checked := _pontoon_action(state, actor, action, data)
	if not checked.ok:
		return checked
	var unit: Dictionary = checked.value.unit
	var hex := str(unit.get("hex", ""))
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var key := str(action.get("bridgeId", ""))
	if key == "":
		var found := destroyed_bridges_at(state, graph, hex)
		if found.size() != 1:
			return Result.failure("pontoon_repair_bridge", "请指定舟桥所在端的被毁伏尔加桥")
		key = str(found[0])
	var parts := key.split("|")
	if parts.size() != 2 or not (hex == parts[0] or hex == parts[1]) \
			or not is_printed_bridge(graph, parts[0], parts[1]) \
			or condition(state, graph, parts[0], parts[1]) != DESTROYED:
		return Result.failure("pontoon_repair_bridge", "舟桥必须位于该被毁伏尔加桥的任一端")
	var repairs: Dictionary = state.get("volgaBridgeRepairs", {})
	var entry: Dictionary = repairs.get(key, {"side": actor, "phases": 0, "orders": [], "readyTurn": 0})
	if str(entry.get("side", actor)) != actor:
		return Result.failure("pontoon_repair_side", "该桥已由对方开始修复")
	var turn := int(state.get("turn", 1))
	for raw: Variant in entry.get("orders", []):
		if int((raw as Dictionary).get("turn", 0)) == turn:
			return Result.failure("pontoon_repair_ordered", "本回合已为该桥下达修复令")
	var next: Dictionary = state.duplicate(true)
	var orders: Array = (entry.get("orders", []) as Array).duplicate(true)
	orders.append({"turn": turn, "pontoonId": str(checked.value.unit_id)})
	entry["orders"] = orders
	repairs[key] = entry
	next["volgaBridgeRepairs"] = repairs
	return Result.success(next)


## 移动阶段收口时结算：整段未被移动且仍在桥端的舟桥使进度 +1；四回合后待启动。
static func finish_repair_phase(state: Dictionary, actor: String, data: Dictionary) -> void:
	reconcile_repairs(state, data)
	var repairs: Dictionary = state.get("volgaBridgeRepairs", {})
	if repairs.is_empty():
		return
	var turn := int(state.get("turn", 1))
	var moved: Array = state.get("groundMovement", {}).get("moved", [])
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	for key: String in repairs.keys():
		var entry: Dictionary = repairs[key]
		if str(entry.get("side", "")) != actor:
			continue
		var pending: Array = []
		var counted := false
		for raw: Variant in entry.get("orders", []):
			var order: Dictionary = raw
			if int(order.get("turn", 0)) != turn:
				pending.append(order)
				continue
			var unit_id := str(order.get("pontoonId", ""))
			var unit: Dictionary = units.get(unit_id, {})
			var parts := key.split("|")
			var at_end: bool = parts.size() == 2 \
				and (str(unit.get("hex", "")) == parts[0] or str(unit.get("hex", "")) == parts[1])
			if at_end and not moved.has(unit_id) \
					and not _enemy_adjacent(units, actor, str(unit.get("hex", "")), graph):
				counted = true
		entry["orders"] = pending
		if counted:
			entry["phases"] = int(entry.get("phases", 0)) + 1
			if int(entry["phases"]) >= REPAIR_PHASES:
				entry["readyTurn"] = turn + 1
		repairs[key] = entry
	state["volgaBridgeRepairs"] = repairs


## 完成于第五个移动阶段开始时；期间敌方可攻单位占任一端则全部进度作废。
static func begin_movement_phase(state: Dictionary, actor: String, data: Dictionary) -> void:
	reconcile_repairs(state, data)
	var repairs: Dictionary = state.get("volgaBridgeRepairs", {})
	if repairs.is_empty():
		return
	var turn := int(state.get("turn", 1))
	var records: Dictionary = state.get("volgaBridges", {})
	var changed := false
	for key: String in repairs.keys():
		var entry: Dictionary = repairs[key]
		if str(entry.get("side", "")) != actor:
			continue
		var ready := int(entry.get("readyTurn", 0))
		if ready <= 0 or ready > turn:
			continue
		var record: Dictionary = records.get(key, {"condition": DESTROYED})
		record["condition"] = REPAIRED
		records[key] = record
		repairs.erase(key)
		changed = true
	if changed:
		state["volgaBridges"] = records
		state["volgaBridgeRepairs"] = repairs


static func reconcile_repairs(state: Dictionary, data: Dictionary) -> void:
	var repairs: Dictionary = state.get("volgaBridgeRepairs", {})
	if repairs.is_empty():
		return
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for key: String in repairs.keys():
		var parts := key.split("|")
		if parts.size() != 2:
			repairs.erase(key)
			continue
		var side := str(repairs[key].get("side", ""))
		if _enemy_attack_capable_at(units, side, parts[0]) or _enemy_attack_capable_at(units, side, parts[1]):
			repairs.erase(key)
	state["volgaBridgeRepairs"] = repairs


static func _enemy_attack_capable_at(units: Dictionary, side: String, hex: String) -> bool:
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("hex", "")) != hex or str(unit.get("side", "")) == side:
			continue
		if unit.get("combat") == true and unit.get("attackCapable", true) == true:
			return true
	return false


static func _enemy_adjacent(units: Dictionary, side: String, hex: String, graph: Dictionary) -> bool:
	for raw: Variant in graph.get("neighbors", {}).get(hex, []):
		var near := str(raw)
		for id: String in units:
			var unit: Dictionary = units[id]
			if str(unit.get("hex", "")) != near or str(unit.get("side", "")) == side:
				continue
			if unit.get("combat") == true:
				return true
	return false
