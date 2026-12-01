extends RefCounted

## 剧本 01 突破段收口与普通地面移动：TTW 6.0 / 6.1。
## 支持单枚或同格堆叠一起行军；每枚各自付 MP，任一失败整次移动不改盘。
## 路线一次校验完再改盘，失败不留下半格移动。

const Result := preload("res://scripts/core/result.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")
const DnieperSupply := preload("res://works/third-winter/rules/dnieper_supply.gd")
const DnieperVolga := preload("res://works/third-winter/rules/dnieper_volga.gd")
const Reserve := preload("res://works/third-winter/rules/dnieper_reserve.gd")
const FrontBarrage := preload("res://works/third-winter/rules/dnieper_front_barrage.gd")
const DnieperFortress := preload("res://works/third-winter/rules/dnieper_fortress.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")

const TYPE_MOVE := "move-campaign-ground"
const TYPE_MODE := "set-campaign-mode"
const TYPE_END_BREAKOUT := "complete-campaign-breakout"
const TYPE_END_MOVEMENT := "complete-campaign-ground-movement"
const TYPE_END_PHASE := "complete-campaign-movement-phase"
const MODES := ["combat", "move", "strat", "reserve"]


## OCS 2.2：反应阶段由非行动方行动，`cursor.phasing` 保持不变。
static func acting_side(cursor: Dictionary) -> String:
	var phasing := str(cursor.get("phasing", ""))
	if str(cursor.get("phase", "")) != "reaction":
		return phasing
	return "soviet" if phasing == "axis" else "axis"


## reaction=true 时改走反应阶段的放行口径：非行动方、lateTurnSegment 仍为 movement。
static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary,
		reaction: bool = false) -> Dictionary:
	var kind := str(action.get("type", ""))
	var opening_cursor: Dictionary = state.get("cursor", {})
	if str(opening_cursor.get("phase", "")) == "movement" \
			and str(opening_cursor.get("phasing", "")) == actor:
		# TTW 1.5b：第五个移动阶段开始时启用修好的桥；敌占桥端则清空进度。
		DnieperVolga.begin_movement_phase(state, actor, data)
	if reaction and kind != TYPE_MOVE:
		return Result.failure("campaign_action_unavailable", "反应阶段只接地面移动与阶段收口")
	if kind == DnieperVolga.TYPE_DEPLOY_FERRY:
		return DnieperVolga.deploy_ferry(state, actor, action, data)
	if kind == DnieperVolga.TYPE_REMOVE_FERRY:
		return DnieperVolga.remove_ferry(state, actor, action, data)
	if kind == DnieperVolga.TYPE_REPAIR_BRIDGE:
		return DnieperVolga.declare_repair(state, actor, action, data)
	if kind == TYPE_END_BREAKOUT:
		return _complete_breakout(state, actor)
	if kind == TYPE_END_MOVEMENT:
		return _complete_movement(state, actor, data)
	if kind == TYPE_END_PHASE:
		return _complete_phase(state, actor, data)
	if kind == TYPE_MODE:
		return _set_mode(state, actor, action, data)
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
	var checked := check_stack(state, actor, unit_ids, path, data, reaction)
	if not checked.ok:
		return Result.failure(str(checked.errorCode), str(checked.message))
	# TTW 1.4a：苏军战斗单位首次进入伏尔加桥端时，轴心须当场选择炸或不炸。
	var settled := state
	var mover: Dictionary = state.get("opening", {}).get("units", {}).get(unit_ids[0], {})
	var offers := DnieperVolga.decisions_for_path(state, data.get("view", {}).get("mapGraph", {}),
		mover, path)
	if not offers.is_empty():
		var decided := DnieperVolga.settle_decisions(state, offers, action.get("bridgeDecisions"))
		if not decided.ok:
			return decided
		settled = decided.value
	var next: Dictionary = settled.duplicate(true)
	var to := str(checked.to)
	var controls: Dictionary = next.opening.get("hexControl", {})
	for hex: String in path:
		if controls.has(hex) and not checked.enemyCombat.has(hex):
			controls[hex] = actor
	next.opening.hexControl = controls
	var progress_value: Variant = next.get("groundMovement")
	var progress: Dictionary = progress_value if progress_value is Dictionary else {"moved": [], "zocLocks": []}
	var charges: Dictionary = checked.get("ferryCharges", {})
	if not charges.is_empty():
		var ledger: Dictionary = (progress.get("crossedReByHexside", {}) as Dictionary).duplicate()
		for key: String in charges:
			ledger[key] = int(ledger.get(key, 0)) + int(charges[key])
		progress["crossedReByHexside"] = ledger
	var moved: Array = (progress.get("moved", []) as Array).duplicate()
	for unit_id: String in unit_ids:
		next.opening.units[unit_id].hex = to
		if not moved.has(unit_id):
			moved.append(unit_id)
	progress["moved"] = moved
	next["groundMovement"] = progress
	# TTW 1.5b：可攻单位占桥端会清空对方修复进度。
	DnieperVolga.reconcile_repairs(next, data)
	return Result.success(next)


## 同格堆叠校验：每枚都走同一路线，各付各的 MP；任何一枚不合格整次拒绝。
static func check_stack(state: Dictionary, actor: String, unit_ids: Array, path: Array, data: Dictionary,
		reaction: bool = false) -> Dictionary:
	var first_hex := ""
	var enemy_combat := {}
	var to := ""
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for unit_id: String in unit_ids:
		var unit: Dictionary = units.get(unit_id, {})
		var hex := str(unit.get("hex", ""))
		if first_hex == "":
			first_hex = hex
		elif hex != first_hex:
			return _refuse("movement_stack_mixed", "整堆移动的单位必须在同一格")
		var checked := check(state, actor, unit_id, path, data, reaction)
		if not checked.ok:
			return checked
		enemy_combat = checked.enemyCombat
		to = str(checked.to)
	if first_hex == "":
		return _refuse("movement_unit", "请选择移动单位")
	if Reserve.hexes(units, actor, unit_ids, to).size() > Reserve.marker_limit(data, actor):
		return _refuse("movement_reserve_limit", "移动后的预备格数超过本方标记额度")
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var movers := []
	for id: String in unit_ids:
		movers.append(units.get(id, {}))
	var charges := DnieperVolga.ferry_charges(state, graph, actor, movers, path)
	if DnieperVolga.ferry_capacity_error(state, charges) != "":
		return _refuse("movement_ferry_capacity", "该渡口河岸本阶段已满 3 RE")
	return {"ok": true, "to": to, "enemyCombat": enemy_combat, "ferryCharges": charges}


## 纯校验：视图的“移动到 X”与规则落地共用。
static func check(state: Dictionary, actor: String, unit_id: String, path: Array, data: Dictionary,
		reaction: bool = false) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if reaction:
		if str(cursor.get("phase", "")) != "reaction":
			return _refuse("movement_phase", "当前不是反应阶段")
		if acting_side(cursor) != actor:
			return _refuse("movement_wrong_side", "反应阶段只有非行动方可以移动")
		if str(state.get("lateTurnSegment", "")) != "movement":
			return _refuse("movement_breakout", "反应阶段的移动段已经结束")
	else:
		var phase := str(cursor.get("phase", ""))
		if phase == "movement":
			if str(cursor.get("phasing", "")) != actor:
				return _refuse("movement_wrong_side", "只有当前行动方可以移动")
			if str(state.get("movementSegment", "")) != "movement":
				return _refuse("movement_breakout", "突破段尚未结束")
		elif phase == "exploitation":
			if str(cursor.get("phasing", "")) != actor:
				return _refuse("movement_wrong_side", "只有当前行动方可以进击移动")
			if str(state.get("lateTurnSegment", "")) != "movement":
				return _refuse("movement_breakout", "进击移动段已经结束")
		else:
			return _refuse("movement_phase", "当前不是移动阶段")
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != actor:
		return _refuse("movement_unit", "请选择本方的地面算子")
	if unit.get("combat") != true or not (str(unit.get("kind", "")) in ["land", "hq"]):
		return _refuse("movement_unit", "只有地面战斗算子可以移动")
	if unit.get("hqKind") == "front":
		for front: Dictionary in FrontBarrage.fronts(state, data):
			if str(front.get("hqId", "")) == unit_id and front.get("posture") == "offensive":
				return _refuse("movement_offensive_front", "攻势姿态的方面军 HQ 不能移动")
	# OCS 7.0a：反应阶段只有已释放的预备可以移动。
	if reaction and unit.get("released", false) != true:
		return _refuse("movement_reserve_release", "反应阶段只有已释放的预备可以移动")
	# OCS 11.0a：进击移动只限带进击标记的单位或本阶段释放的预备。
	if not reaction and str(cursor.get("phase", "")) == "exploitation" \
			and unit.get("exploit", false) != true and unit.get("released", false) != true:
		return _refuse("movement_exploit", "进击阶段只有带进击标记或已释放的预备可以移动")
	# TTW 1.5a：渡口未撤除前，舟桥单位不能移动。
	if DnieperVolga.ferry_of(state, unit_id) != null:
		return _refuse("movement_ferry_lock", "舟桥须先撤除渡口才能移动")
	var progress_value: Variant = state.get("groundMovement")
	var progress: Dictionary = progress_value if progress_value is Dictionary else {}
	if (progress.get("moved", []) as Array).has(unit_id):
		return _refuse("movement_spent", "该算子本阶段已经移动")
	var profile := movement_profile(unit, data, reaction)
	var allowance := float(profile.get("allowance", 0))
	# OCS 11.0a：进击模式半 MA；本阶段释放的预备全 MA。
	if not reaction and str(cursor.get("phase", "")) == "exploitation" \
			and unit.get("released", false) != true:
		allowance *= 0.5
	var mobility := str(profile.get("mobility", "leg"))
	var mode := str(profile.get("mode", "combat"))
	if allowance <= 0:
		return _refuse("movement_allowance", "该算子没有移动力")
	if mobility != "leg" and unit.get("fueled") != true:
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
	var spent := 0.0
	var must_stop := false
	for index in path.size():
		var to := str(path[index])
		var last := index == path.size() - 1
		# TTW 2.4a：要塞城内的轴心地面单位不得自愿移出城市。
		if DnieperFortress.exit_refusal(state, unit_id, from, to) != "":
			return _refuse("fortress_city_no_exit", "要塞城内的轴心单位不得移出城市")
		if enemy_combat.has(to):
			return _refuse("movement_blocked", "敌方战斗算子阻挡移动")
		if must_stop and not last:
			return _refuse("movement_must_stop", "上一格已要求停下")
		# OCS v4.3 §4.5b、§5.8a：友方抵消不解除战略模式的原始敌方 ZOC 限制。
		if mode == "strat" and to in facts.enemyZoc:
			return _refuse("movement_strategic_zoc", "战略模式不能进入敌方 ZOC")
		var step: Variant
		if DnieperVolga.is_volga(graph, from, to):
			step = DnieperVolga.crossing_cost(state, graph, actor, from, to, mobility, weather, data)
		else:
			step = TerrainCost.campaign_ordinary_step_cost(graph, from, to, mobility, weather, data)
		if step == null:
			return _refuse("movement_passable", "没有可通行的格边")
		# TTW 1.5a：每阶段每渡口河岸两侧合计 ≤3 RE。
		if DnieperVolga.ferry_crossing(state, graph, actor, from, to, mobility):
			var key := TerrainCost.edge_key(from, to)
			var re := int(unit.get("currentRe", unit.get("printedRe", 0)))
			if DnieperVolga.ferry_capacity_error(state, {key: re}) != "":
				return _refuse("movement_ferry_capacity", "该渡口河岸本阶段已满 3 RE")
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
	if mode == "strat":
		var network := DnieperSupply.network_for(state, data, actor)
		if not network.has_trace(from, _trace_mobility(unit)):
			return _refuse("movement_strategic_trace", "战略模式必须在有补给 trace 的格结束移动")
	return {"ok": true, "spent": spent, "to": from, "enemyCombat": enemy_combat}


## OCS 5.7：预备在普通移动阶段只走 1/4 MA；5.7b：反应阶段已释放预备走 1/2 MA。
static func movement_profile(unit: Dictionary, data: Dictionary, reaction: bool = false) -> Dictionary:
	var mode := str(unit.get("mode", "combat"))
	var face := "move" if mode == "move" or mode == "strat" else "combat"
	var view_value: Variant = data.get("view")
	var view: Dictionary = view_value if view_value is Dictionary else {}
	var catalog_value: Variant = view.get("catalog")
	var catalog: Dictionary = catalog_value if catalog_value is Dictionary else {}
	var definitions_value: Variant = catalog.get("definitions")
	var definitions: Dictionary = definitions_value if definitions_value is Dictionary else {}
	var definition_value: Variant = definitions.get(str(unit.get("definition", "")))
	var definition := {}
	if definition_value is Dictionary:
		definition = definition_value
	var profile_value: Variant = definition.get("moveFaceProfile" if face == "move" else "moveProfile")
	var profile := {}
	if profile_value is Dictionary:
		profile = profile_value
	var allowance := float(profile.get("allowance", unit.get("allowance", 0)))
	var mobility := str(profile.get("mobility", unit.get("mobility", "leg")))
	if mode == "strat" or reaction or unit.has("reserve"):
		var rules := SeriesRules.implementation(data, SeriesRules.GROUND_MODES)
		if mode == "strat":
			allowance *= rules.ground_mode_movement_factor({"face": face, "marker": "strat"}, "movement")
		# 反应移动调用方已检查释放资格。保留阶段倍率与普通移动模式倍率分开。
		if reaction:
			allowance *= rules.ground_mode_movement_factor({"face": face, "released": true}, "reaction")
		elif unit.has("reserve"):
			allowance *= rules.ground_mode_movement_factor({"face": face, "marker": "reserve"}, "movement")
	return {"ok": allowance > 0.0, "mode": mode, "face": face, "allowance": allowance, "mobility": mobility}


static func mode_options(state: Dictionary, data: Dictionary, side: String, unit_id: String) -> Array:
	var rows := []
	for target: String in MODES:
		var faces := ["combat", "move"] if target == "reserve" else [""]
		for face: String in faces:
			var verdict := _mode_check(state, data, side, unit_id, target, face)
			if bool(verdict.get("ok", false)) and target != str(verdict.get("current", "")):
				rows.append({"mode": target, "orientation": face, "label": _mode_label(target, face)})
	return rows


static func _mode_check(state: Dictionary, data: Dictionary, side: String, unit_id: String,
		target: String, orientation := "") -> Dictionary:
	if not (target in MODES):
		return {"ok": false, "errorCode": "movement_mode", "message": "未知的地面模式"}
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement":
		return {"ok": false, "errorCode": "movement_phase", "message": "只有移动阶段才能切换模式"}
	if str(cursor.get("phasing", "")) != side:
		return {"ok": false, "errorCode": "movement_wrong_side", "message": "不是该方行动"}
	if str(state.get("movementSegment", "")) != "movement":
		return {"ok": false, "errorCode": "movement_mode_segment", "message": "突破段不能切换模式"}
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != side:
		return {"ok": false, "errorCode": "movement_unit", "message": "找不到该地面单位"}
	if unit.get("combat", false) != true or not (str(unit.get("kind", "")) in ["land", "hq"]):
		return {"ok": false, "errorCode": "movement_unit", "message": "该单位不是地面战斗单位"}
	if str(unit.get("hex", "")) == "":
		return _refuse("movement_unit", "只能切换在图单位的模式")
	var current := "reserve" if unit.has("reserve") else str(unit.get("mode", "combat"))
	if target == current:
		return {"ok": true, "current": current}
	var progress: Dictionary = state.get("groundMovement", {})
	var repairs: Dictionary = progress.get("railRepairRides", {}) if progress.get("railRepairRides") is Dictionary else {}
	if repairs.has(unit_id):
		return {"ok": false, "errorCode": "movement_mode_rail", "message": "铁路修理后的单位不能再切换模式"}
	if (progress.get("moved", []) as Array).has(unit_id):
		return {"ok": false, "errorCode": "movement_mode_moved", "message": "已移动的单位不能再切换模式"}
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
	var face := orientation if target == "reserve" else ("move" if target in ["move", "strat"] else "combat")
	if face not in ["combat", "move"]:
		return _refuse("movement_mode_face", "请选择预备单位的战斗面或移动面")
	var profile_key := "moveFaceProfile" if face == "move" else "moveProfile"
	if not definition.has(profile_key):
		return {"ok": false, "errorCode": "movement_mode_face", "message": "该单位没有对应的模式面"}
	if target in ["strat", "reserve"]:
		if unit.get("disorganized", false) == true:
			return _refuse("movement_mode_disorganized", "混乱单位不能进入战略或预备模式")
		var facts := DnieperSupply.facts(data, side, units, state.get("opening", {}).get("hexControl", {}))
		if str(unit.hex) in facts.enemyZoc:
			return _refuse("movement_mode_zoc", "敌方 ZOC 内不能进入战略或预备模式")
	if target == "reserve" and not Reserve.can_add(units, data, side, str(unit.hex)):
		return _refuse("movement_reserve_limit", "本方预备标记已用完")
	var probe := unit.duplicate(true)
	_apply_mode(probe, target, face)
	var profile := movement_profile(probe, data)
	if not bool(profile.get("ok", false)):
		return {"ok": false, "errorCode": "movement_mode_allowance", "message": "该模式没有可用移动力"}
	return {"ok": true, "current": current}


static func _set_mode(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var unit_id := str(action.get("unitId", ""))
	var target := str(action.get("mode", ""))
	var orientation := str(action.get("orientation", ""))
	var verdict := _mode_check(state, data, actor, unit_id, target, orientation)
	if not bool(verdict.get("ok", false)):
		return Result.failure(str(verdict.get("errorCode", "movement_mode")), str(verdict.get("message", "模式切换失败")))
	var next := state.duplicate(true)
	if target == str(verdict.current):
		return Result.success(next)
	_apply_mode(next.opening.units[unit_id], target, orientation)
	if target == "strat":
		var movement: Dictionary = next.get("groundMovement", {})
		var entered: Array = movement.get("enteredStrategic", [])
		if not entered.has(unit_id):
			entered.append(unit_id)
		movement["enteredStrategic"] = entered
		next["groundMovement"] = movement
	return Result.success(next)


static func _apply_mode(unit: Dictionary, mode: String, orientation: String) -> void:
	if mode == "reserve":
		unit["mode"] = orientation
		unit["reserve"] = true
		return
	unit["mode"] = mode
	unit.erase("reserve")


static func _trace_mobility(unit: Dictionary) -> String:
	return str(unit.get("traceDrawMobility", unit.get("mobility", "leg")))


static func _mode_label(mode: String, orientation: String = "") -> String:
	match mode:
		"move":
			return "切换移动面（5.4）"
		"strat":
			return "进入战略模式（5.8）"
		"reserve":
			return "进入预备（移动面）" if orientation == "move" else "进入预备（战斗面）"
		_:
			return "切换战斗面（5.4）"


static func _complete_breakout(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != actor:
		return Result.failure("movement_wrong_side", "只有当前行动方可以结束突破段")
	if str(state.get("movementSegment", "")) != "breakout":
		return Result.failure("movement_breakout_closed", "当前不是突破段")
	var next: Dictionary = state.duplicate(true)
	next.movementSegment = "movement"
	# 8.1：记下移动段开始时的格，供“本阶段开始时就同堆”的突袭判定。
	var origins := {}
	for id: String in next.get("opening", {}).get("units", {}):
		var hex := str(next.opening.units[id].get("hex", ""))
		if hex != "":
			origins[id] = hex
	next["groundMovement"] = {"moved": [], "zocLocks": [], "origins": origins}
	return Result.success(next)


## 6.0：结束移动段进入炮击准备。炮击本身与战斗仍未迁移。
static func _complete_movement(state: Dictionary, actor: String, data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != actor:
		return Result.failure("movement_wrong_side", "只有当前行动方可以结束移动段")
	if str(state.get("movementSegment", "")) != "movement":
		return Result.failure("movement_segment_closed", "当前不是普通移动段")
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var progress: Dictionary = state.get("groundMovement", {})
	var network: RefCounted
	for id: String in progress.get("enteredStrategic", []):
		var unit: Dictionary = units.get(id, {})
		if unit.get("mode") != "strat" or id in progress.get("moved", []):
			continue
		if network == null:
			network = DnieperSupply.network_for(state, data, actor)
		if not network.has_trace(str(unit.get("hex", "")), _trace_mobility(unit)):
			return Result.failure("movement_strategic_trace", "新切换战略模式的单位必须在有追溯补给的格结束移动")
	var next: Dictionary = state.duplicate(true)
	next.movementSegment = "barrage"
	return Result.success(next)


## TS campaign-match：移动阶段只能在 barrage 子段结束（炮击义务先清），
## 结束后按 playerPhases 推进到补给阶段；01 未迁移炮击，barrage 无待办。
static func _complete_phase(state: Dictionary, actor: String, data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != actor:
		return Result.failure("movement_wrong_side", "只有当前行动方可以结束移动阶段")
	if str(state.get("movementSegment", "")) != "barrage":
		return Result.failure("movement_barrage_open", "先结束普通移动段再关闭移动阶段")
	if state.get("barrage") != null or not FrontBarrage.active(state).is_empty():
		return Result.failure("front_barrage_pending", "先结束方面军炮兵标记及待决炮击")
	var next: Dictionary = state.duplicate(true)
	# TTW 1.5b：整段未移动的舟桥使修复进度 +1，四回合后于下个移动阶段启用。
	DnieperVolga.finish_repair_phase(next, actor, data)
	next.erase("movementSegment")
	next.erase("khersonFerryPhase")
	next.erase("supplyPhase")
	next.erase("breakdownAbsorb")
	# resetCampaignCombatLedgers：炮击/攻击账本随阶段关闭。
	next.erase("combatTargets")
	next.erase("combatAttackers")
	next.erase("overrunMarch")
	next.erase("barrageHistory")
	next.erase("volgaAdvance")
	next.cursor = {"first": str(cursor.get("first", actor)), "phasing": actor, "phase": "supply"}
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
