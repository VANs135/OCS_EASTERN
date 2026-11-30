extends RefCounted

## 08 地面单位空运（src/match/scorpion-ground-airlift.ts）。
## 装载按移动面投影计算运输当量：移动面 allowance 1–6 时每步 2T，7–10 时每步 4T；
## 卸载把单位放到目标格、撤掉 moved、记入本阶段 airlifted，并保留空运后剩余移动额度。

const Result := preload("res://scripts/core/result.gd")
const GroundModeActions := preload("res://works/third-winter/rules/ground_mode_actions.gd")
const GroundActivity := preload("res://works/third-winter/rules/ground_activity.gd")
const Capture := preload("res://works/third-winter/rules/capture.gd")
const CombatLosses := preload("res://works/third-winter/rules/combat_losses.gd")
const StepLoss := preload("res://scripts/rules/series/step_loss.gd")


## 返回 Result.success({cargo, units})；无地面单位时原样返回。
static func prepare(state: Dictionary, side: String, source: Dictionary, ids: Array, data: Dictionary) -> Dictionary:
	if ids.is_empty():
		return Result.success({"cargo": [], "units": state.get("units", {})})
	if str(source.get("kind", "")) != "hex":
		return Result.failure("air_cargo_units", "地面单位只能从地图上的出发机场装载")
	var seen := {}
	for id: Variant in ids:
		if seen.has(str(id)):
			return Result.failure("air_cargo_units", "空运地面单位不能重复")
		seen[str(id)] = true
	var units: Dictionary = (state.get("units", {}) as Dictionary).duplicate(true)
	var activity := GroundActivity.activity(state)
	var phase := str(state.get("cursor", {}).get("phase", ""))
	var cargo: Array = []
	var moved: Array = state.get("moved", [])
	for raw_id: Variant in ids:
		var id := str(raw_id)
		var unit: Dictionary = units.get(id, {})
		if unit.is_empty() or unit.get("combat") != true or str(unit.get("side", "")) != side \
				or str(unit.get("hex", "")) != str(source.get("hex", "")) or unit.get("reserve") != null:
			return Result.failure("air_cargo_units", "只能装载出发机场内、非预备状态的本方战斗单位")
		if phase == "movement":
			var trace: Variant = state.get("dropTrace")
			if trace is Dictionary and str(trace.get("unitId", "")) == id \
					and int(trace.get("turn", 0)) == int(state.get("cursor", {}).get("turn", 0)):
				return Result.failure("air_cargo_units", "该单位本阶段已空投完毕，不能再空运")
		if unit.get("moveMode") != true and (phase != "movement" or moved.has(id) \
				or (activity.get("airlifted", []) as Array).has(id)):
			return Result.failure("air_cargo_units", "已移动或非移动阶段的单位须先处于移动面")
		var loaded: Variant = GroundModeActions.project_face(unit, str(unit.get("definition", "")), "move", data)
		if not loaded is Dictionary:
			return Result.failure("air_cargo_units", "该单位没有可用的移动面")
		if str(loaded.get("mobility", "")) != "leg" or float(loaded.get("allowance", 0)) < 0 \
				or float(loaded.get("allowance", 0)) > 10:
			return Result.failure("air_cargo_units", "空运要求移动面为步行且 allowance 不超过 10")
		var spent := float((activity.get("spent", {}) as Dictionary).get(id, 0))
		var limit := 0.0
		if phase == "movement" or loaded.get("released") == true:
			limit = GroundActivity.allowance(loaded, phase, data) / 2.0
		if (moved.has(id) and not (activity.get("spent", {}) as Dictionary).has(id)) or spent > limit:
			return Result.failure("air_cargo_units", "该单位已经用掉超过空运允许的地面移动")
		units[id] = loaded
		var re := int(loaded.get("printedRe", 0)) - int(loaded.get("stepsLost", 0))
		var allowance := float(loaded.get("allowance", 0))
		var tokens := re * (2 if allowance >= 1.0 and allowance <= 6.0 else 4)
		if tokens <= 0:
			return Result.failure("air_cargo_units", "地面单位缺少有效运输当量")
		cargo.append({"id": id, "tokens": tokens})
	return Result.success({"cargo": cargo, "units": units})


## 卸载：交付单位落到目标格；损失单位按剩余步数进入 CombatLosses。
## 返回 Result.success(state)；损失若需要残部选择，暂按 CombatLosses 的失败原样返回。
static func unload(state: Dictionary, side: String, hex: String, delivered: Array, lost: Array,
		data: Dictionary) -> Dictionary:
	if delivered.is_empty() and lost.is_empty():
		return Result.success(state)
	var units: Dictionary = (state.get("units", {}) as Dictionary).duplicate(true)
	for raw_id: Variant in delivered + lost:
		var id := str(raw_id)
		var unit: Dictionary = units.get(id, {})
		if unit.is_empty():
			return Result.failure("air_cargo_units", "卸载单位不在盘面")
		unit["hex"] = hex
		units[id] = unit
	var activity := GroundActivity.activity(state).duplicate(true)
	var moved: Array = []
	for id: Variant in (state.get("moved", []) as Array):
		if not delivered.has(id):
			moved.append(id)
	activity["airlifted"] = _unique(activity.get("airlifted", []) + delivered)
	var next: Dictionary = state.duplicate(true)
	next["units"] = units
	next["moved"] = moved
	next["groundActivity"] = activity
	if not delivered.is_empty():
		next = Capture.record_control(next, side, hex, data)
	if lost.is_empty():
		return Result.success(next)
	var allocation := {}
	for raw_id: Variant in lost:
		var id := str(raw_id)
		allocation[id] = StepLoss.remaining(units[id])
	var applied := CombatLosses.apply_losses(next, allocation, data)
	if not applied.ok:
		return applied
	next = applied.value.state
	return Result.success(next)


static func _unique(values: Array) -> Array:
	var seen := {}
	var result: Array = []
	for value: Variant in values:
		var key := str(value)
		if seen.has(key):
			continue
		seen[key] = true
		result.append(key)
	return result
