extends RefCounted

## 剧本 01 突破段收口与普通地面移动：TTW 6.0 / 6.1。
## 本切片只开放步行单位；机械化/轮式/履带单位必须先有燃油，燃油命令尚未迁移。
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
	var unit_id := str(action.get("unitId", ""))
	var path := []
	var movers: Variant = action.get("movers")
	if movers is Array and not (movers as Array).is_empty() and (movers as Array)[0] is Dictionary:
		if (movers as Array).size() != 1:
			return Result.failure("movement_stack_unsupported", "本版只接单枚移动，堆叠行军尚未迁移")
		unit_id = str((movers as Array)[0].get("id", ""))
	var raw_path: Variant = action.get("path")
	if not raw_path is Array:
		return Result.failure("movement_path", "请选择移动路线")
	for hex: Variant in raw_path:
		path.append(str(hex))
	var checked := check(state, actor, unit_id, path, data)
	if not checked.ok:
		return Result.failure(str(checked.errorCode), str(checked.message))
	var next: Dictionary = state.duplicate(true)
	var to := str(checked.to)
	next.opening.units[unit_id].hex = to
	var controls: Dictionary = next.opening.get("hexControl", {})
	for hex: String in path:
		if controls.has(hex) and not checked.enemyCombat.has(hex):
			controls[hex] = actor
	next.opening.hexControl = controls
	var progress_value: Variant = next.get("groundMovement")
	var progress: Dictionary = progress_value if progress_value is Dictionary else {"moved": [], "zocLocks": []}
	var moved: Array = (progress.get("moved", []) as Array).duplicate()
	if not moved.has(unit_id):
		moved.append(unit_id)
	progress["moved"] = moved
	next["groundMovement"] = progress
	return Result.success(next)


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
