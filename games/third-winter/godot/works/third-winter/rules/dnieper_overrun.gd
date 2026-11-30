extends RefCounted

## OCS 8.0/8.1 — 突袭（overrun）：移动段内同堆出发的攻方花 3 MP 攻击相邻敌格。
## 与普通战斗共用 `dnieper_combat` 的宣告与结算，但：
## - 只在移动段（movement / reaction / exploitation 的移动段）宣告；
## - 进格成本按格与格边计，公路/桥梁不参与降成本（8.1c），地形 All 不可突袭（8.1b）；
## - 永不给进击标记（8.1e）；攻方选项撤退即结束本阶段移动（8.1f）；
## - 守方撤退或被消灭时，全体攻击单位无额外成本进入该格（8.0）。

const Result := preload("res://scripts/core/result.gd")
const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")
const DnieperCombat := preload("res://works/third-winter/rules/dnieper_combat.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")
const SeriesOverrun := preload("res://scripts/rules/series/overrun.gd")

const TYPE_OVERRUN := "declare-campaign-overrun"


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary,
		reaction: bool = false) -> Dictionary:
	if str(action.get("type", "")) != TYPE_OVERRUN:
		return Result.failure("campaign_action_unavailable", "这项突袭操作尚未迁移")
	var checked := check(state, actor, action, data, reaction)
	if not bool(checked.get("ok", false)):
		return Result.failure(str(checked.get("errorCode", "overrun_unavailable")),
			str(checked.get("message", "这次突袭不合法")))
	var combat_action := {"type": "declare-campaign-combat", "overrun": true,
		"target": str(action.get("target", "")), "attackers": action.get("attackers", []),
		"supply": action.get("supply", {}), "terrain": str(action.get("terrain", ""))}
	var declared := DnieperCombat.apply(state, actor, combat_action, data)
	if not declared.ok:
		return declared
	var next: Dictionary = declared.value
	# 8.1a：每枚突袭攻方花费 3 MP；本版每阶段一次移动账，落地即记已动。
	var progress_value: Variant = next.get("groundMovement")
	var progress: Dictionary = progress_value if progress_value is Dictionary \
		else {"moved": [], "zocLocks": []}
	var moved: Array = (progress.get("moved", []) as Array).duplicate()
	for raw: Variant in action.get("attackers", []):
		var unit_id := str(raw)
		if not moved.has(unit_id):
			moved.append(unit_id)
	progress["moved"] = moved
	next["groundMovement"] = progress
	return Result.success(next)


## 宣告前纯校验，菜单与规则层共用。
static func check(state: Dictionary, actor: String, action: Dictionary, data: Dictionary,
		reaction: bool = false) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	var gate := _phase_gate(state, cursor, actor, reaction)
	if not gate.is_empty():
		return gate
	if state.get("barrage") != null or state.get("combat") != null:
		return _refuse("overrun_pending", "先结算待决的炮击或战斗")
	var raw_ids: Variant = action.get("attackers")
	if not raw_ids is Array or (raw_ids as Array).is_empty():
		return _refuse("overrun_attacker", "突袭至少需要一枚攻方单位")
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var progress_value: Variant = state.get("groundMovement")
	var progress: Dictionary = progress_value if progress_value is Dictionary else {}
	var origins: Dictionary = progress.get("origins", {}) if progress.get("origins") is Dictionary \
		else {}
	var moved: Array = progress.get("moved", []) if progress.get("moved") is Array else []
	var origin := ""
	var seen := {}
	for raw: Variant in raw_ids:
		var unit_id := str(raw)
		if unit_id == "" or SeriesOverrun.duplicate_refusal(seen, unit_id) != "":
			return _refuse("overrun_attacker", "突袭攻方名单重复或为空")
		seen[unit_id] = true
		var unit: Dictionary = units.get(unit_id, {})
		if SeriesOverrun.attacker_refusal(unit, actor, true) != "":
			return _refuse("overrun_attacker", "突袭攻方资格不符：%s" % unit_id)
		if SeriesOverrun.disorganized_refusal(unit) != "":
			return _refuse("overrun_attacker", "混乱单位不能突袭：%s" % unit_id)
		if SeriesOverrun.mode_refusal(unit) != "":
			return _refuse("overrun_mode", "只有战斗/移动模式的单位可以突袭：%s" % unit_id)
		if SeriesOverrun.reserve_refusal(unit) != "":
			return _refuse("overrun_reserve", "预备单位未释放前不能突袭：%s" % unit_id)
		if reaction and SeriesOverrun.reaction_refusal(unit) != "":
			return _refuse("overrun_reaction", "反应阶段只有已释放的预备可以突袭：%s" % unit_id)
		if not reaction and phase == "exploitation" \
				and SeriesOverrun.exploitation_refusal(unit) != "":
			return _refuse("overrun_mode", "进击阶段只有带进击标记或已释放的预备可以突袭")
		if SeriesOverrun.moved_refusal(unit_id, moved) != "":
			return _refuse("overrun_moved", "该单位本阶段已经动过：%s" % unit_id)
		if SeriesOverrun.origins_missing(origins, unit_id):
			return _refuse("overrun_stack_start", "缺少本阶段开始时的堆叠记录：%s" % unit_id)
		var profile := DnieperMovement.movement_profile(unit, data, reaction)
		var allowance := float(profile.get("allowance", 0))
		if not reaction and phase == "exploitation" and unit.get("released", false) != true:
			allowance *= 0.5
		if SeriesOverrun.allowance_refusal(allowance) != "":
			return _refuse("overrun_mp", "每枚突袭攻方至少要有 3 MP：%s" % unit_id)
		var mobility := str(profile.get("mobility", unit.get("mobility", "leg")))
		if SeriesOverrun.mobility_fuel_refusal(mobility, unit.get("fueled", false)) != "":
			return _refuse("overrun_fuel", "机械化突袭须先加油：%s" % unit_id)
		var hex := str(unit.get("hex", ""))
		if SeriesOverrun.on_map_refusal(unit) != "":
			return _refuse("overrun_attacker", "突袭攻方不在盘面：%s" % unit_id)
		if origin == "":
			origin = hex
		elif not SeriesOverrun.same_origin(origin, hex):
			return _refuse("overrun_attacker", "突袭攻方必须从同一格出发")
		if SeriesOverrun.stack_start_refusal(origins, unit_id, str(raw_ids[0])) != "":
			return _refuse("overrun_stack_start", "只有本阶段开始时就同堆的单位可以一起突袭")
	var target := str(action.get("target", ""))
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var target_reason := SeriesOverrun.target_refusal(origin, target, neighbors,
		_has_defender(units, actor, target))
	if target_reason == "defender":
		return _refuse("overrun_target", "突袭目标格须有敌战斗单位")
	if target_reason != "":
		return _refuse("overrun_target", "突袭目标须是与出发点相邻的一格")
	var weather := "dry"
	var weather_value: Variant = state.get("weather")
	if weather_value is Dictionary:
		weather = str((weather_value as Dictionary).get("ground", "dry"))
	if SeriesOverrun.weather_refusal(weather) != "":
		return _refuse("overrun_weather", "解冻天气禁止突袭")
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	for unit_id: String in seen:
		var unit: Dictionary = units[unit_id]
		var mobility := str(unit.get("mobility", "leg"))
		var step: Variant = entry_cost(graph, origin, target, mobility, weather, data)
		if SeriesOverrun.entry_refusal(step) != "":
			return _refuse("overrun_entry", "突袭进格成本须为数值且不超过 3 MP：%s" % unit_id)
	return {"ok": true, "origin": origin, "target": target}


## 8.1c：只用目的格与格边取费，公路/桥梁不参与（routes 为空）。
static func entry_cost(graph: Dictionary, from: String, to: String, mobility: String,
		weather: String, data: Dictionary = {}) -> Variant:
	if not (mobility in ["track", "truck", "leg"]):
		return null
	var edge: Variant = TerrainCost.edge_between(graph, from, to)
	if edge == null:
		return null
	var raw: Variant = graph.get("terrains", {}).get(to)
	if not raw is Array:
		return null
	var cell := []
	for terrain: Variant in raw:
		if str(terrain) != "Village":
			cell.append(str(terrain))
	var river: Variant = (edge as Dictionary).get("river")
	return TerrainCost.ordinary_terrain_cost(cell, "none" if river == null else str(river), [],
		mobility, weather, data)


static func _phase_gate(state: Dictionary, cursor: Dictionary, actor: String,
		reaction: bool) -> Dictionary:
	var phase := str(cursor.get("phase", ""))
	if reaction:
		if phase != "reaction":
			return _refuse("overrun_phase", "当前不是反应阶段")
		if DnieperMovement.acting_side(cursor) != actor:
			return _refuse("overrun_phase", "反应阶段只有非行动方可以突袭")
		if str(state.get("lateTurnSegment", "")) != "movement":
			return _refuse("overrun_phase", "反应移动段已经结束")
		return {}
	if phase == "movement":
		if str(cursor.get("phasing", "")) != actor \
				or str(state.get("movementSegment", "")) != "movement":
			return _refuse("overrun_phase", "只有行动方在当前移动段突袭")
		return {}
	if phase == "exploitation":
		if str(cursor.get("phasing", "")) != actor \
				or str(state.get("lateTurnSegment", "")) != "movement":
			return _refuse("overrun_phase", "只有行动方在进击移动段突袭")
		return {}
	return _refuse("overrun_phase", "突袭只在移动段进行")


static func _has_defender(units: Dictionary, actor: String, target: String) -> bool:
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != actor and unit.get("combat") == true \
				and str(unit.get("hex", "")) == target:
			return true
	return false


static func _refuse(code: String, message: String) -> Dictionary:
	return {"ok": false, "errorCode": code, "message": message}
