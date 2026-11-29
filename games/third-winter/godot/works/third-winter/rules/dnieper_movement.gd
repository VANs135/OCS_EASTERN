extends RefCounted

## 剧本 01 突破段收口与普通地面移动：TTW 6.0 / 6.1。
## 支持单枚或同格堆叠一起行军；每枚各自付 MP，任一失败整次移动不改盘。
## 路线一次校验完再改盘，失败不留下半格移动。

const Result := preload("res://scripts/core/result.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")
const DnieperSupply := preload("res://works/third-winter/rules/dnieper_supply.gd")

const TYPE_MOVE := "move-campaign-ground"
const TYPE_END_BREAKOUT := "complete-campaign-breakout"
const TYPE_END_MOVEMENT := "complete-campaign-ground-movement"


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var kind := str(action.get("type", ""))
	if kind == TYPE_END_BREAKOUT:
		return _complete_breakout(state, actor)
	if kind == TYPE_END_MOVEMENT:
		return _complete_movement(state, actor)
	if kind != TYPE_MOVE:
		return Result.failure("campaign_action_unavailable", "这项移动操作尚未迁移")
	var unit_ids := []
	var movers: Variant = action.get("movers")
	if movers is Array and not (movers as Array).is_empty():
		for mover: Variant in movers:
			if not mover is Dictionary or str((mover as Dictionary).get("id", "")) == "":
				return Result.failure("movement_mover", "无法识别的移动单位")
			unit_ids.append(str((mover as Dictionary).get("id", "")))
	else:
		unit_ids.append(str(action.get("unitId", "")))
	if unit_ids.is_empty() or str(unit_ids[0]).is_empty():
		return Result.failure("movement_unit", "请选择移动单位")
	if _has_duplicate(unit_ids):
		return Result.failure("movement_stack_duplicate", "同一枚单位不能重复出现在堆叠里")
	var raw_path: Variant = action.get("path")
	if not raw_path is Array:
		return Result.failure("movement_path", "请选择移动路线")
	var path := []
	for hex: Variant in raw_path:
		path.append(str(hex))
	var checked := check_stack(state, actor, unit_ids, path, data)
	if not checked.ok:
		return Result.failure(str(checked.errorCode), str(checked.message))
	var next: Dictionary = state.duplicate(true)
	var to := str(checked.to)
	var controls: Dictionary = next.opening.get("hexControl", {})
	for hex: String in path:
		if controls.has(hex) and not checked.enemyCombat.has(hex):
			controls[hex] = actor
	next.opening.hexControl = controls
	var progress_value: Variant = next.get("groundMovement")
	var progress: Dictionary = progress_value if progress_value is Dictionary else {"moved": [], "zocLocks": []}
	var moved: Array = (progress.get("moved", []) as Array).duplicate()
	for unit_id: String in unit_ids:
		next.opening.units[unit_id].hex = to
		if not moved.has(unit_id):
			moved.append(unit_id)
	progress["moved"] = moved
	next["groundMovement"] = progress
	return Result.success(next)


## 同格堆叠校验：每枚都走同一路线，各付各的 MP；任何一枚不合格整次拒绝。
static func check_stack(state: Dictionary, actor: String, unit_ids: Array, path: Array, data: Dictionary) -> Dictionary:
	var first_hex := ""
	var enemy_combat := {}
	var to := ""
	for unit_id: String in unit_ids:
		var unit: Dictionary = state.get("opening", {}).get("units", {}).get(unit_id, {})
		var hex := str(unit.get("hex", ""))
		if first_hex == "":
			first_hex = hex
		elif hex != first_hex:
			return _refuse("movement_stack_mixed", "整堆移动的单位必须在同一格")
		var checked := check(state, actor, unit_id, path, data)
		if not checked.ok:
			return checked
		enemy_combat = checked.enemyCombat
		to = str(checked.to)
	if first_hex == "":
		return _refuse("movement_unit", "请选择移动单位")
	return {"ok": true, "to": to, "enemyCombat": enemy_combat}


## 纯校验：视图的“移动到 X”与规则落地共用。
static func check(state: Dictionary, actor: String, unit_id: String, path: Array, data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement":
		return _refuse("movement_phase", "当前不是移动阶段")
	if str(cursor.get("phasing", "")) != actor:
		return _refuse("movement_wrong_side", "只有当前行动方可以移动")
	if str(state.get("movementSegment", "")) != "movement":
		return _refuse("movement_breakout", "突破段尚未结束")
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != actor:
		return _refuse("movement_unit", "请选择本方的地面算子")
	if unit.get("combat") != true or str(unit.get("kind", "")) not in ["land", "hq"]:
		return _refuse("movement_unit", "只有地面战斗算子可以移动")
	var progress_value: Variant = state.get("groundMovement")
	var progress: Dictionary = progress_value if progress_value is Dictionary else {}
	if (progress.get("moved", []) as Array).has(unit_id):
		return _refuse("movement_spent", "该算子本阶段已经移动")
	var allowance := float(unit.get("allowance", 0))
	if allowance <= 0:
		return _refuse("movement_allowance", "该算子没有移动力")
	if str(unit.get("mobility", "leg")) != "leg" and unit.get("fueled") != true:
		return _refuse("movement_fuel", "机械化/轮式/履带单位需要先加油")
	var weather := "dry"
	var weather_state: Variant = state.get("weather")
	if weather_state is Dictionary:
		weather = str((weather_state as Dictionary).get("ground", "dry"))
	if weather == "thaw":
		return _refuse("movement_weather", "解冻天气禁止移动")
	if path.is_empty():
		return _refuse("movement_path", "请选择移动路线")
	var facts := DnieperSupply.facts(data, actor, units, state.get("opening", {}).get("hexControl", {}))
	var enemy_combat := {}
	for hex: Variant in facts.get("enemyCombat", []):
		enemy_combat[str(hex)] = true
	var zoc := {}
	for hex: Variant in facts.get("unnegatedEnemyZoc", []):
		zoc[str(hex)] = true
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var from := str(unit.get("hex", ""))
	var mobility := str(unit.get("mobility", "leg"))
	var spent := 0.0
	var must_stop := false
	for index in path.size():
		var to := str(path[index])
		var last := index == path.size() - 1
		if enemy_combat.has(to):
			return _refuse("movement_blocked", "敌方战斗算子阻挡移动")
		if must_stop and not last:
			return _refuse("movement_must_stop", "上一格已要求停下")
		var step: Variant = TerrainCost.campaign_ordinary_step_cost(graph, from, to, mobility, weather)
		if step == null:
			return _refuse("movement_passable", "没有可通行的格边")
		# OCS 地面移动：第一步不够付时可耗尽剩余 MP，但只能停在那一格。
		if step is String:
			if not last:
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
	return {"ok": true, "spent": spent, "to": from, "enemyCombat": enemy_combat}


static func _complete_breakout(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != actor:
		return Result.failure("movement_wrong_side", "只有当前行动方可以结束突破段")
	if str(state.get("movementSegment", "")) != "breakout":
		return Result.failure("movement_breakout_closed", "当前不是突破段")
	var next: Dictionary = state.duplicate(true)
	next.movementSegment = "movement"
	next["groundMovement"] = {"moved": [], "zocLocks": []}
	return Result.success(next)


## 6.0：结束移动段进入炮击准备。炮击本身与战斗仍未迁移。
static func _complete_movement(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != actor:
		return Result.failure("movement_wrong_side", "只有当前行动方可以结束移动段")
	if str(state.get("movementSegment", "")) != "movement":
		return Result.failure("movement_segment_closed", "当前不是普通移动段")
	var next: Dictionary = state.duplicate(true)
	next.movementSegment = "barrage"
	return Result.success(next)


static func _refuse(code: String, message: String) -> Dictionary:
	return {"ok": false, "errorCode": code, "message": message}


static func _has_duplicate(ids: Array) -> bool:
	var seen := {}
	for id: String in ids:
		if seen.has(id):
			return true
		seen[id] = true
	return false
