extends RefCounted

## TTW SR §3.3a–c、§3.4。集团军隶属、方面军标记与免费射击范围。

const Result := preload("res://scripts/core/result.gd")
const Supply := preload("res://works/third-winter/rules/dnieper_supply.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")

const ASSIGN := "assign-campaign-army-hq"
const PLACE := "spend-campaign-barrage-marker"
const CLOSE := "complete-campaign-front-barrage"
const COMMAND_RADIUS := 10
const RECOVERY_TURNS := 9


static func assignment_window(state: Dictionary, actor: String) -> bool:
	var cursor: Dictionary = state.get("cursor", {})
	return actor == "soviet" and cursor.get("phasing") == actor and cursor.get("phase") == "reinforcement" \
		and state.get("reinforcement", {}).get("stage") in ["opening", "ordinary", "closing"]


static func is_army_hq(unit: Dictionary) -> bool:
	return unit.get("side") == "soviet" and unit.get("kind") == "hq" and unit.get("hqKind") == "army" \
		and str(unit.get("hex", "")) != ""


static func fronts(state: Dictionary, data: Dictionary) -> Array:
	return state.get("campaign", {}).get("fronts", data.get("campaign", {}).get("fronts", []))


static func markers(state: Dictionary, data: Dictionary) -> Array:
	return state.get("campaign", {}).get("barrageMarkers", data.get("campaign", {}).get("barrageMarkers", []))


static func active(state: Dictionary) -> Dictionary:
	return state.get("campaign", {}).get("frontBarrage", {})


static func assignment_of(state: Dictionary, army_id: String) -> int:
	return int(state.get("campaign", {}).get("frontAssignments", {}).get(army_id, 0))


static func assign(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	if not assignment_window(state, actor):
		return Result.failure("front_assignment_phase", "仅苏军能在本方增援阶段调整集团军隶属")
	var army_id := str(action.get("armyId", ""))
	if not is_army_hq(_units(state).get(army_id, {})):
		return Result.failure("front_assignment_hq", "请选择在图苏军集团军 HQ")
	var number := int(action.get("front", 0))
	if _front(state, data, number).is_empty():
		return Result.failure("front_assignment_front", "请选择剧本中的方面军")
	var next := state.duplicate(true)
	var campaign: Dictionary = next.get("campaign", {})
	var assignments: Dictionary = campaign.get("frontAssignments", {})
	assignments[army_id] = number
	campaign["frontAssignments"] = assignments
	next["campaign"] = campaign
	return Result.success(next)


## TTW SR §3.4b：到期的标记在苏军增援阶段恢复。
static func recover(state: Dictionary, actor: String, data: Dictionary) -> void:
	if actor != "soviet":
		return
	var next_markers := markers(state, data).duplicate(true)
	for marker: Dictionary in next_markers:
		var due: Variant = marker.get("readyTurn")
		if due == null:
			due = marker.get("trackSlot")
		if marker.get("state") == "track" and due != null and int(state.get("turn", 1)) >= int(due):
			marker.state = "ready"
			marker.trackSlot = null
			marker.readyTurn = null
	_set_campaign_field(state, "barrageMarkers", next_markers)


static func window_open(state: Dictionary, actor: String) -> bool:
	var cursor: Dictionary = state.get("cursor", {})
	return actor == "soviet" and cursor.get("phasing") == actor and cursor.get("phase") == "movement" \
		and state.get("movementSegment") == "barrage"


static func place(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var number := int(action.get("front", 0))
	var center := str(action.get("targetHex", ""))
	var checked := placement(state, actor, data, number, center)
	if not checked.ok:
		return checked
	var next := state.duplicate(true)
	_set_campaign_field(next, "frontBarrage", {"front": number, "center": center, "armyId": checked.value,
		"targets": [], "firingHexes": []})
	return Result.success(next)


static func placement(state: Dictionary, actor: String, data: Dictionary, number: int, center: String) -> Dictionary:
	if not window_open(state, actor):
		return Result.failure("front_barrage_phase", "方面军标记只在苏军移动阶段的空海军射击段使用")
	if not active(state).is_empty() or state.get("barrage") != null:
		return Result.failure("front_barrage_pending", "请先结算当前炮击标记")
	var front := _front(state, data, number)
	var marker := _marker(state, data, number)
	if front.get("posture") != "offensive" or marker.get("state") != "ready":
		return Result.failure("front_barrage_not_ready", "需要攻势姿态且炮兵标记已就绪")
	var units := _units(state)
	var front_hq: Dictionary = units.get(str(front.get("hqId", "")), {})
	var origin := str(front_hq.get("hex", ""))
	if origin == "" or front_hq.get("side") != actor:
		return Result.failure("front_barrage_hq", "方面军 HQ 必须在图")
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var adjacent: Array = graph.get("neighbors", {}).get(center, [])
	var spotter := false
	var assigned: Array = []
	for id: String in units:
		var unit: Dictionary = units[id]
		if unit.get("combat") == true and unit.get("side") == actor and unit.get("hex") in adjacent:
			spotter = true
		if is_army_hq(unit) and assignment_of(state, id) == number:
			assigned.append(id)
	if not spotter:
		return Result.failure("front_barrage_target", "标记目标格须与苏军战斗单位相邻")
	if assigned.is_empty():
		return Result.failure("front_barrage_assignment", "请在苏军增援阶段指定该方面军的集团军 HQ")
	var command := _command_hexes(state, data, origin)
	var network := Supply.network_for(state, data, actor)
	for id: String in assigned:
		if command.has(str(units[id].hex)) and network.in_throw_range(id, center):
			return Result.success(id)
	return Result.failure("front_barrage_throw", "没有在指挥半径内且能投送到目标格的隶属集团军 HQ")


static func check_volley(state: Dictionary, data: Dictionary, target: String, origins: Array) -> Dictionary:
	var run := active(state)
	var center := str(run.get("center", ""))
	var targets: Array = run.get("targets", [])
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var adjacent_fired := targets.size() - (1 if center in targets else 0)
	if center == "" or origins.is_empty() or target in targets or (target != center \
			and (adjacent_fired >= 2 or target not in neighbors.get(center, []))):
		return Result.failure("front_barrage_area", "只能炮击标记格及至多两个相邻格")
	var positions: Array = run.get("firingHexes", []).duplicate()
	for hex: String in origins:
		if hex not in positions:
			positions.append(hex)
	var connected: Array = [positions[0]]
	var index := 0
	while index < connected.size():
		for hex: String in neighbors.get(connected[index], []):
			if hex in positions and hex not in connected:
				connected.append(hex)
		index += 1
	if connected.size() != positions.size():
		return Result.failure("front_barrage_contiguous", "参加本标记的火炮须在同一格或相连格")
	return Result.success(positions)


static func record_volley(state: Dictionary, target: String, positions: Array) -> void:
	var run := active(state)
	run.targets.append(target)
	run.firingHexes = positions


static func close(state: Dictionary, actor: String, data: Dictionary) -> Dictionary:
	var run := active(state)
	if not window_open(state, actor) or run.is_empty() or state.get("barrage") != null:
		return Result.failure("front_barrage_close", "先结算标记范围内已宣告的炮击")
	var next := state.duplicate(true)
	if not run.targets.is_empty():
		var next_markers := markers(state, data).duplicate(true)
		for marker: Dictionary in next_markers:
			if int(marker.front) == int(run.front):
				var due := int(state.get("turn", 1)) + RECOVERY_TURNS
				marker.state = "track"
				marker.trackSlot = due
				marker.readyTurn = due
				break
		_set_campaign_field(next, "barrageMarkers", next_markers)
	next.campaign.erase("frontBarrage")
	return Result.success(next)


static func _command_hexes(state: Dictionary, data: Dictionary, start: String) -> Dictionary:
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var neighbors: Dictionary = graph.get("neighbors", {})
	var facts := Supply.facts(data, "soviet", _units(state), state.get("opening", {}).get("hexControl", {}))
	var weather_value: Variant = state.get("weather")
	var weather := str(weather_value.get("ground", "dry")) if weather_value is Dictionary else "dry"
	var visited := {start: true}
	var layer := [start]
	for _distance in range(COMMAND_RADIUS):
		var next: Array = []
		for source: String in layer:
			for hex: String in neighbors.get(source, []):
				if visited.has(hex) or hex in facts.enemyCombat or hex in facts.unnegatedEnemyZoc:
					continue
				if TerrainCost.campaign_ordinary_step_cost(graph, source, hex, "truck", weather, data) == null:
					continue
				visited[hex] = true
				next.append(hex)
		layer = next
	return visited


static func _front(state: Dictionary, data: Dictionary, number: int) -> Dictionary:
	for front: Dictionary in fronts(state, data):
		if int(front.get("front", 0)) == number:
			return front
	return {}


static func _marker(state: Dictionary, data: Dictionary, number: int) -> Dictionary:
	for marker: Dictionary in markers(state, data):
		if int(marker.get("front", 0)) == number:
			return marker
	return {}


static func _units(state: Dictionary) -> Dictionary:
	return state.get("opening", {}).get("units", {})


static func _set_campaign_field(state: Dictionary, key: String, value: Variant) -> void:
	var campaign: Dictionary = state.get("campaign", {})
	campaign[key] = value
	state["campaign"] = campaign
