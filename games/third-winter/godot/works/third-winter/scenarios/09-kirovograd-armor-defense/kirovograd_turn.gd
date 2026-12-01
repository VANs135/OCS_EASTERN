extends RefCounted

## TTW S09 p.62–64 — 玩家回合骨架：飞机整备 → 增援 → 移动 → 补给入口。
## 增援按 13.6 的印刷入场格落子；移动按 OCS 6.0 与 TTW TEC，29 坦克军按 p.62 在释放前不得移动。
## 补给之后、战斗与终局尚未迁入，明确拒绝而不是静默推进。

const Result := preload("res://scripts/core/result.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")
const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")
const DnieperSupply := preload("res://works/third-winter/rules/dnieper_supply.gd")
const DnieperFuel := preload("res://works/third-winter/rules/dnieper_fuel.gd")
const SupplyStage := preload("res://works/third-winter/rules/dnieper_supply_stage.gd")

## p.62：29 坦克军在被释放前不得移动。父标记不进 units，按印面名识别。
const TANK_CORPS_HOLD := "ttw-scenario-9:29th-tank-corps"
const TANK_CORPS_PREFIX := "Sov 29.Tk"
const RELEASE_RADIUS := 5
## p.62 增援入场格 13.23；数据包只给回合/编成，入场格沿用原文。
const DEFAULT_ENTRY_HEX := "D13.23"

const TYPE_REFIT := "complete-refit"
const TYPE_ARRIVAL := "place-arrival"
const TYPE_REINFORCEMENT := "complete-reinforcement"
const TYPE_MOVE := "ground-move"
const TYPE_FUEL := "fuel-campaign-unit"
const TYPE_END_MOVEMENT := "complete-movement"
const MOVE_TYPES := [TYPE_MOVE, TYPE_FUEL, TYPE_END_MOVEMENT]


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var kind := str(action.get("type", ""))
	_canonical(state)
	# 12.6/12.8/12.10e 补给段：恢复 → trace/喂食 → 损耗 → 收口；收口后停在 reaction 入口。
	if str(state.get("cursor", {}).get("phase", "")) == "supply":
		return SupplyStage.apply(state, actor, action, data)
	match kind:
		TYPE_REFIT:
			return _complete_refit(state, actor)
		TYPE_ARRIVAL:
			return _place_arrival(state, actor, action, data)
		TYPE_REINFORCEMENT:
			return _complete_reinforcement(state, actor, data)
		TYPE_MOVE:
			return _move(state, actor, action, data)
		TYPE_FUEL:
			var fueled := DnieperFuel.apply(state, actor, action, data)
			if fueled.ok and fueled.value is Dictionary:
				# DnieperFuel 只改 opening.units；回合骨架以 units 为准，重新合流。
				(fueled.value as Dictionary)["units"] = (fueled.value as Dictionary)["opening"]["units"]
			return fueled
		TYPE_END_MOVEMENT:
			return _complete_movement(state, actor)
	return Result.failure("unsupported_action", "该机制尚未接入原生 09 对局")


## 外层 CommandLog 深拷贝会把 units 与 opening.units 拆成两份；本层以 units 为准重新合流。
static func _canonical(state: Dictionary) -> void:
	var opening: Variant = state.get("opening")
	var units: Variant = state.get("units")
	if opening is Dictionary and units is Dictionary:
		(opening as Dictionary)["units"] = units


static func _complete_refit(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "aircraft-refit":
		return Result.failure("refit_phase", "当前不是飞机整备阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("wrong_actor", "只有当前行动方可以结束飞机整备")
	state["cursor"] = {"phase": "reinforcement", "phasing": actor, "first": str(cursor.get("first", actor))}
	state["window"] = {"stage": "opening", "turn": int(state.get("turn", 1)), "side": actor, "placed": []}
	return Result.success(state)


static func _complete_reinforcement(state: Dictionary, actor: String, data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reinforcement":
		return Result.failure("reinforcement_phase", "当前不是增援阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("wrong_actor", "只有当前行动方可以结束增援")
	var window: Dictionary = state.get("window", {})
	if str(window.get("stage", "")) != "opening":
		return Result.failure("reinforcement_closed", "增援阶段已经结束")
	var pending := pending_arrivals(state, data, actor)
	if not pending.is_empty():
		return Result.failure("arrivals_pending", "先落位本回合的增援算子")
	state["cursor"] = {"phase": "movement", "phasing": actor, "first": str(cursor.get("first", actor))}
	state["moved"] = []
	return Result.success(state)


## 本回合尚未落位的增援条目；苏军无增援时为空。
static func pending_arrivals(state: Dictionary, data: Dictionary, side: String) -> Array:
	var schedule: Dictionary = data.get("view", {}).get("reinforcement", {}).get("schedule", {})
	var turn_entries: Variant = schedule.get(str(int(state.get("turn", 1))), {})
	if not turn_entries is Dictionary:
		return []
	var entries: Variant = (turn_entries as Dictionary).get(side, [])
	if not entries is Array:
		return []
	var placed: Array = state.get("window", {}).get("placed", [])
	var pending := []
	for entry: Variant in entries:
		if entry is Dictionary and not placed.has(str((entry as Dictionary).get("id", ""))):
			pending.append(entry)
	return pending


static func _place_arrival(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reinforcement" or str(cursor.get("phasing", "")) != actor:
		return Result.failure("reinforcement_phase", "只能在本方增援阶段落位")
	var window: Dictionary = state.get("window", {})
	if str(window.get("stage", "")) != "opening":
		return Result.failure("reinforcement_closed", "增援阶段已经结束")
	var arrival_id := str(action.get("arrivalId", ""))
	var entry := {}
	for candidate: Variant in pending_arrivals(state, data, actor):
		if str((candidate as Dictionary).get("id", "")) == arrival_id:
			entry = candidate
			break
	if entry.is_empty():
		return Result.failure("unknown_arrival", "这条增援令不属于当前回合或已经落位")
	var hex := str(action.get("hex", ""))
	var arrival_hex := entry_hex(data)
	if hex != arrival_hex:
		return Result.failure("arrival_destination", "该增援只能在 %s 入场" % arrival_hex)
	if not (data.get("hexIds", []) as Array).has(hex):
		return Result.failure("arrival_destination", "入场格不在可玩区域")
	var definition := str(entry.get("definition", ""))
	var templates: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var template: Variant = templates.get(definition)
	if not template is Dictionary:
		return Result.failure("unknown_arrival", "缺少增援算子档案：%s" % definition)
	for unit: Dictionary in state.get("units", {}).values():
		if unit.get("combat") == true and str(unit.get("hex", "")) == hex \
				and str(unit.get("side", "")) != actor:
			return Result.failure("arrival_destination", "入场格有敌方战斗算子")
	var unit := _counter(actor, hex, definition, template)
	state["units"][arrival_id] = unit
	window["placed"] = (window.get("placed", []) as Array).duplicate()
	window.placed.append(arrival_id)
	state["window"] = window
	return Result.success(state)


## 增援只带 definition/side；印刷值从 definition 可导出字段装配，AR 未导出时登记缺项。
static func _counter(side: String, hex: String, definition: String, template: Dictionary) -> Dictionary:
	var kind := str(template.get("kind", "land"))
	var move_stats: Variant = template.get("moveProfile")
	var move_profile: Dictionary = move_stats if move_stats is Dictionary else {}
	var combat_stats: Variant = template.get("combatStats")
	var combat: Dictionary = combat_stats if combat_stats is Dictionary else {}
	var unit := {
		"definition": definition, "side": side, "kind": kind, "hex": hex,
		"combat": kind in ["land", "hq"],
		"mobility": str(move_profile.get("mobility", "leg")),
		"allowance": move_profile.get("allowance", 0),
		"printedRe": int(template.get("re", 1)), "currentRe": int(template.get("re", 1)),
		"stepsLost": 0, "strength": combat.get("attack", 0), "mode": "combat",
		"antiTank": int(template.get("antiTank", 0)), "combatClass": str(template.get("combatClass", "")),
		"fueled": false,
	}
	if template.get("abilities") is Array:
		unit["abilities"] = (template.abilities as Array).duplicate()
	if template.get("hqKind") != null:
		unit["hqKind"] = str(template.hqKind)
	if template.has("actionRating"):
		unit["actionRating"] = int(template.actionRating)
	return unit


static func _complete_movement(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement":
		return Result.failure("movement_phase", "当前不是移动阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("wrong_actor", "只有当前行动方可以结束移动阶段")
	# 补给阶段（12.6/12.8）尚未迁移；先把回合光标停在入口，后续切片从这里接。
	state["cursor"] = {"phase": "supply", "phasing": actor, "first": str(cursor.get("first", actor))}
	return Result.success(state)


static func _move(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var unit_id := str(action.get("unitId", ""))
	var path := []
	for hex: Variant in action.get("path", []):
		path.append(str(hex))
	var checked := check_move(state, actor, unit_id, path, data)
	if not checked.get("ok", false):
		return Result.failure(str(checked.get("errorCode", "movement")), str(checked.get("message", "移动失败")))
	state["units"][unit_id]["hex"] = str(checked.to)
	var moved: Array = (state.get("moved", []) as Array).duplicate()
	if not moved.has(unit_id):
		moved.append(unit_id)
	state["moved"] = moved
	return Result.success(state)


## 视图与规则共用同一套校验；不改盘面。
static func check_move(state: Dictionary, actor: String, unit_id: String, path: Array, data: Dictionary) -> Dictionary:
	if str(state.get("kind", "")) != "playing":
		return _refuse("match_not_started", "请先完成初设")
	if state.get("victory") != null:
		return _refuse("match_over", "对局已结束")
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement":
		return _refuse("movement_phase", "当前不是移动阶段")
	if str(cursor.get("phasing", "")) != actor:
		return _refuse("wrong_actor", "只有当前行动方可以移动")
	var weather := _ground(state)
	if weather == "thaw":
		return _refuse("movement_weather", "解冻天气禁止移动")
	if weather not in ["dry", "freeze", "mud"]:
		return _refuse("movement_weather", "当前天气不允许地面移动")
	var units: Dictionary = state.get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != actor:
		return _refuse("movement_unit", "请选择本方的地面算子")
	if unit.get("combat") != true or not (str(unit.get("kind", "")) in ["land", "hq"]):
		return _refuse("movement_unit", "只有地面战斗算子可以移动")
	if str(unit.get("hex", "")) == "":
		return _refuse("movement_unit", "该算子不在盘面")
	if is_held(unit, data) and not corps_released(state, data):
		return _refuse("movement_hold", "29 坦克军尚未释放")
	if (state.get("moved", []) as Array).has(unit_id):
		return _refuse("movement_spent", "该算子本阶段已经移动")
	var profile := DnieperMovement.movement_profile(unit, data)
	var allowance := float(profile.get("allowance", 0))
	var mobility := str(profile.get("mobility", "leg"))
	if allowance <= 0:
		return _refuse("movement_allowance", "该算子没有移动力")
	if mobility != "leg" and unit.get("fueled") != true:
		return _refuse("movement_fuel", "机械化单位需要先加油")
	if path.is_empty():
		return _refuse("movement_path", "请选择移动路线")
	var facts := DnieperSupply.facts(data, actor, units, state.get("opening", {}).get("hexControl", {}))
	var enemy_combat := _hex_set(facts.get("enemyCombat", []))
	var zoc := _hex_set(facts.get("unnegatedEnemyZoc", []))
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var from := str(unit.get("hex", ""))
	var spent := 0.0
	var must_stop := false
	for index in path.size():
		var to := str(path[index])
		var last := index == path.size() - 1
		if enemy_combat.has(to):
			return _refuse("movement_blocked", "敌方战斗算子阻挡移动")
		if must_stop and not last:
			return _refuse("movement_must_stop", "上一格已要求停下")
		var step: Variant = TerrainCost.campaign_ordinary_step_cost(graph, from, to, mobility, weather, data)
		if step == null:
			return _refuse("movement_passable", "没有可通行的格边")
		if step is String:
			if index != 0 or not last:
				return _refuse("movement_crossing", "该横渡必须作为路线终点")
			spent = allowance
		elif spent + float(step) > allowance:
			if index != 0 or spent > 0.0:
				return _refuse("movement_allowance", "移动力不足以继续走到该格")
			spent = allowance
			must_stop = true
			if not last:
				return _refuse("movement_must_stop", "最低移动只能走到该格")
		else:
			spent += float(step)
		if mobility == "truck" and zoc.has(to):
			must_stop = true
			if not last:
				return _refuse("movement_zoc", "轮式单位进入敌方控制区必须停下")
		if spent >= allowance:
			must_stop = true
			if not last:
				return _refuse("movement_must_stop", "移动力已用尽")
		from = to
	return {"ok": true, "spent": spent, "to": from}


## p.62：基洛沃格勒解放（苏军战斗算子进占 D16.28），或有德军单位进入任一枚被扣坦克军算子的 5 格范围。
static func corps_released(state: Dictionary, data: Dictionary) -> bool:
	var city := str(state.get("kirovogradHex", ""))
	if city == "":
		city = str(data.get("setup", {}).get("kirovogradHex", "D16.28"))
	for unit: Dictionary in state.get("units", {}).values():
		if str(unit.get("side", "")) == "soviet" and unit.get("combat") == true \
				and str(unit.get("hex", "")) == city:
			return true
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var held_hexes := []
	for unit: Dictionary in state.get("units", {}).values():
		if is_held(unit, data) and str(unit.get("hex", "")) != "":
			held_hexes.append(str(unit.hex))
	if held_hexes.is_empty():
		return false
	var near := {}
	for hex: String in held_hexes:
		for reachable: String in _within(neighbors, hex, RELEASE_RADIUS):
			near[reachable] = true
	for unit: Dictionary in state.get("units", {}).values():
		if str(unit.get("side", "")) == "axis" and unit.get("combat") == true \
				and near.has(str(unit.get("hex", ""))):
			return true
	return false


static func is_held(unit: Dictionary, data: Dictionary) -> bool:
	if str(unit.get("held", "")) == TANK_CORPS_HOLD:
		return true
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var definition: Variant = definitions.get(str(unit.get("definition", "")))
	if not definition is Dictionary:
		return false
	return str((definition as Dictionary).get("name", "")).begins_with(TANK_CORPS_PREFIX)


## 地图拓扑上的 BFS 半径；与 TS campaignHexesWithin 同口径。
static func _within(neighbors: Dictionary, origin: String, radius: int) -> Array:
	var seen := {origin: true}
	var frontier := [origin]
	var result := [origin]
	for _step in radius:
		var next := []
		for hex: Variant in frontier:
			for to: Variant in neighbors.get(str(hex), []):
				var key := str(to)
				if seen.has(key):
					continue
				seen[key] = true
				result.append(key)
				next.append(key)
		frontier = next
		if frontier.is_empty():
			break
	return result


static func entry_hex(data: Dictionary) -> String:
	var configured: Variant = data.get("view", {}).get("reinforcement", {}).get("entryHex", "")
	if configured is String and str(configured) != "":
		return str(configured)
	return DEFAULT_ENTRY_HEX


static func _ground(state: Dictionary) -> String:
	var weather: Variant = state.get("weather")
	if weather is Dictionary:
		return str((weather as Dictionary).get("ground", ""))
	return ""


static func _hex_set(values: Array) -> Dictionary:
	var result := {}
	for value: Variant in values:
		result[str(value)] = true
	return result


static func _refuse(code: String, message: String) -> Dictionary:
	return {"ok": false, "errorCode": code, "message": message}
