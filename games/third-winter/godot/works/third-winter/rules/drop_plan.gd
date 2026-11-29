extends RefCounted

## 08 空投计划（src/match/scorpion-drop-plan.ts，OCS 14.10b–c、TTW 2.2d/3.2e）。
## 只有苏军 1 近卫空降旅可以规划一次战斗单位空投；计划在本方整备阶段或开局设置时变更。

const Result := preload("res://scripts/core/result.gd")
const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")


## mayPlanTtwCombatAirDrop：定义必须是苏军 4301（1 Gd Abn Bde AR4）。
static func eligible_definition(definition: Dictionary) -> bool:
	return str(definition.get("kind", "")) == "land" \
		and str(definition.get("sourceId", "")) == "4301" \
		and str(definition.get("side", "")) == "soviet"


static func eligible_unit(unit: Dictionary, data: Dictionary) -> bool:
	if unit.is_empty():
		return false
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	return eligible_definition(definitions.get(str(unit.get("definition", "")), {}))


static func apply(state: Dictionary, side: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var setup := str(state.get("kind", "")) == "setup"
	if side != "soviet":
		return Result.failure("drop_plan_actor", "只有苏军可以在整备阶段规划空投")
	if setup:
		var opening: Dictionary = state.get("opening", {})
		if str(opening.get("seat", "")) != side:
			return Result.failure("drop_plan_actor", "当前不是苏军设置席位")
	else:
		var cursor: Dictionary = state.get("cursor", {})
		if str(state.get("turn", {}).get("step", {}).get("kind", "")) != "player-turn" \
				or str(cursor.get("phasing", "")) != side \
				or str(cursor.get("phase", "")) != "aircraft-refit":
			return Result.failure("drop_plan_phase", "苏军只能在本方整备阶段规划空投")
	var position: Dictionary = state.get("opening", {}) if setup else state
	var units: Dictionary = position.get("units", {})
	var current_turn := 0 if setup else int(state.get("cursor", {}).get("turn", 0))
	var plan_value: Variant = position.get("dropPlan")
	var plan: Dictionary = plan_value if plan_value is Dictionary else {}
	var pending := not plan.is_empty() and int(plan.get("turn", 0)) >= current_turn \
		and units.has(str(plan.get("unitId", "")))
	var action_type := str(action.get("type", ""))
	var next: Variant = null
	if action_type == "plan-air-drop":
		var unit_id := str(action.get("unitId", ""))
		var unit: Dictionary = units.get(unit_id, {}) if units.has(unit_id) else {}
		if unit.is_empty() or str(unit.get("side", "")) != side or not eligible_unit(unit, data):
			return Result.failure("drop_plan_unit", "TTW 只允许苏军 1 近卫空降旅规划战斗单位空投")
		if pending:
			return Result.failure("drop_plan_pending", "请先取消现有空投计划")
		var target := HexGrid.hex_id(str(action.get("target", "")))
		var terrains: Dictionary = data.get("view", {}).get("mapGraph", {}).get("terrains", {})
		var axis_sources: Array = data.get("view", {}).get("supplySources", {}).get("axis", [])
		if target.is_empty() or not terrains.has(target) or axis_sources.has(target):
			return Result.failure("drop_plan_target", "选择合法的地图内空投格")
		var earliest := 1 if setup else current_turn + 2
		var dates: Array = data.get("view", {}).get("dates", [])
		var raw_turn: Variant = action.get("turn")
		if not (raw_turn is int or raw_turn is float):
			return Result.failure("airdrop_plan_turn", "空投回合须为整数")
		var turn := int(raw_turn)
		if absf(float(raw_turn) - float(turn)) > 0.0001 or turn < earliest or turn > dates.size():
			return Result.failure("airdrop_plan_turn", "空投回合须至少提前两回合，且在本剧本范围内")
		next = {"unitId": unit_id, "target": target, "turn": turn}
	else:
		if setup or not pending or plan.is_empty():
			return Result.failure("drop_plan_pending", "只能在整备阶段修改待决空投计划")
		if action_type == "delay-air-drop":
			var dates: Array = data.get("view", {}).get("dates", [])
			if int(plan.get("turn", 0)) >= dates.size():
				return Result.failure("airdrop_plan_turn", "延后后的空投仍须在本剧本范围内")
			next = plan.duplicate(true)
			next["turn"] = int(plan.get("turn", 0)) + 1
		elif action_type == "cancel-air-drop":
			next = null
		else:
			return Result.failure("drop_plan_action", "未知的空投计划命令")
	var resolved: Dictionary = state.duplicate(true)
	if setup:
		var opening: Dictionary = resolved.get("opening", {}).duplicate(true)
		opening["dropPlan"] = next
		resolved["opening"] = opening
	else:
		resolved["dropPlan"] = next
	return Result.success(resolved)
