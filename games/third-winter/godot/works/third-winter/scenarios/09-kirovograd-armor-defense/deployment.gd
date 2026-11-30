extends RefCounted

## TTW S09 p.62–64 — 初设流程：按 setupPlan 顺序执行放置、警戒营抽签与双方确认。
## 放置候选格、警戒池和算子模板均来自 09 导出包；规则层只做步骤与席位门禁。

const FirstTurn := preload("res://works/third-winter/scenarios/09-kirovograd-armor-defense/first_turn.gd")
const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")


static func active_step(state: Dictionary) -> Dictionary:
	var setup: Dictionary = state.get("setup", {})
	var steps: Array = setup.get("steps", [])
	var index := int(setup.get("stepIndex", 0))
	if index < 0 or index >= steps.size():
		return {}
	var step: Variant = steps[index]
	return step if step is Dictionary else {}


static func apply_action(state: Dictionary, actor: String, action: Dictionary, _data: Dictionary = {}) -> Dictionary:
	if str(state.get("kind", "")) != "setup":
		return Result.failure("setup_closed", "初设已经结束")
	var step := active_step(state)
	if step.is_empty():
		return Result.failure("setup_complete", "初设步骤已经走完")
	if str(step.get("side", "")) != actor:
		return Result.failure("wrong_actor", "请由当前初设方提交")
	match str(action.get("type", "")):
		"setup-place":
			return _place(state, step, action)
		"setup-draw":
			return _draw(state, step, action)
		"setup-confirm":
			return _confirm(state, step, action)
	return Result.failure("unsupported_action", "当前初设步骤不可执行此操作")


static func _place(state: Dictionary, step: Dictionary, action: Dictionary) -> Dictionary:
	if str(step.get("kind", "")) != "place":
		return Result.failure("setup_step", "当前步骤不是放置")
	if str(action.get("stepId", "")) != str(step.get("id", "")):
		return Result.failure("setup_step", "初设步骤已变更，请重新选择")
	var hex := str(action.get("hex", ""))
	if not (step.get("destinations", []) as Array).has(hex):
		return Result.failure("invalid_destination", "该格不是本步骤的候选到达格")
	var counter_id := str(step.get("counterId", ""))
	var available: Dictionary = state.opening.availableUnits
	var unit: Variant = available.get(counter_id)
	if not unit is Dictionary:
		return Result.failure("invalid_counter", "该初设算子不在待放置池")
	var placed: Dictionary = (unit as Dictionary).duplicate(true)
	placed["hex"] = hex
	state.opening.units[counter_id] = placed
	available.erase(counter_id)
	return _advance(state)


static func _draw(state: Dictionary, step: Dictionary, action: Dictionary) -> Dictionary:
	if str(step.get("kind", "")) != "draw":
		return Result.failure("setup_step", "当前步骤不是抽签")
	if str(action.get("stepId", "")) != str(step.get("id", "")):
		return Result.failure("setup_step", "初设步骤已变更，请重新选择")
	var pool: Array = state.opening.alertPool
	if pool.is_empty():
		return Result.failure("invalid_alert_pool", "警戒营池已空")
	var pick: Dictionary = Rng.pick_index(state.opening.rng, pool.size())
	if not pick.ok:
		return pick
	var index := int(pick.value.value)
	var entry: Variant = pool[index]
	if not entry is Dictionary:
		return Result.failure("invalid_alert_pool", "警戒营池条目无效")
	var definition := str((entry as Dictionary).get("definition", ""))
	var profiles: Dictionary = state.opening.alertProfiles
	var profile: Variant = profiles.get(definition)
	if not profile is Dictionary:
		return Result.failure("invalid_alert_profile", "缺少警戒营算子模板：%s" % definition)
	pool.remove_at(index)
	state.opening.rng = pick.value.rng
	var unit: Dictionary = (profile as Dictionary).duplicate(true)
	unit["hex"] = str(step.get("hex", ""))
	var id := "09:alert:%s:%d" % [definition, state.opening.drawnAlerts.size() + 1]
	state.opening.units[id] = unit
	state.opening.drawnAlerts.append({"id": id, "definition": definition, "hex": unit.hex})
	state.setup.draws.append({"id": id, "definition": definition, "hex": unit.hex})
	return _advance(state)


static func _confirm(state: Dictionary, step: Dictionary, action: Dictionary) -> Dictionary:
	if str(step.get("kind", "")) != "confirm":
		return Result.failure("setup_step", "当前步骤不是确认")
	if str(action.get("stepId", "")) != str(step.get("id", "")):
		return Result.failure("setup_step", "初设步骤已变更，请重新选择")
	return _advance(state)


static func _advance(state: Dictionary) -> Dictionary:
	var setup: Dictionary = state.setup
	setup["stepIndex"] = int(setup.get("stepIndex", 0)) + 1
	var next := active_step(state)
	if next.is_empty():
		return FirstTurn.start(state)
	state.opening.seat = str(next.get("side", ""))
	return Result.success(state)
