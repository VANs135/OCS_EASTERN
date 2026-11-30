extends RefCounted

const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")

## 对应 src/match/scorpion-ground-activity.ts：地面活动记录（本阶段已空运单位、已花点数）。
## TS 只在记录与本方当前 回合/席位/阶段 一致时才认；换阶段后旧记录一律作废。


static func activity(state: Dictionary) -> Dictionary:
	var stored: Variant = state.get("groundActivity")
	var cursor: Dictionary = state.get("cursor", {})
	if stored is Dictionary and _same_phase(cursor, stored):
		return stored
	return {"turn": int(cursor.get("turn", 0)), "phasing": str(cursor.get("phasing", "")),
		"phase": str(cursor.get("phase", "")), "spent": {}, "airlifted": []}


static func airlifted(state: Dictionary) -> Array:
	var list: Variant = activity(state).get("airlifted", [])
	return list if list is Array else []


static func _same_phase(cursor: Dictionary, record: Dictionary) -> bool:
	return int(record.get("turn", -1)) == int(cursor.get("turn", -2)) \
		and str(record.get("phasing", "")) == str(cursor.get("phasing", "")) \
		and str(record.get("phase", "")) == str(cursor.get("phase", ""))


## OCS v4.3 §5.7–5.10 / §6.1: phase eligibility and the existing shared mode multiplier.
static func can_move(unit: Dictionary, phase: String) -> bool:
	return unit.get("extender") == null and (phase == "movement" \
		or (phase == "reaction" and unit.get("released") == true) \
		or (phase == "exploitation" and (unit.get("released") == true or unit.get("exploit") == true)))


static func allowance(unit: Dictionary, phase: String, data: Dictionary = {}) -> float:
	var marker: Variant = null
	if unit.get("disorganized") == true:
		marker = "dg"
	elif unit.get("exploit") == true:
		marker = "exploit"
	elif unit.get("reserve") != null:
		marker = "reserve"
	var modes := SeriesRules.implementation(data, SeriesRules.GROUND_MODES)
	return float(unit.get("allowance", 0)) * modes.ground_mode_movement_factor(
		{"face": "move" if unit.get("moveMode") == true else "combat",
		 "marker": marker, "released": unit.get("released", false)}, phase)


## OCS v4.3 §2.2 / §10.0e: ordinary barrage ends the movement segment of its own phase.
static func movement_segment_closed(state: Dictionary) -> bool:
	for report: Dictionary in state.get("barrageHistory", []):
		var air: Dictionary = report.air if report.get("air") is Dictionary else {}
		if _same_phase(state.get("cursor", {}), report) and air.get("hipShoot") != true:
			return true
	for report: Dictionary in state.get("airHistory", []):
		if _same_phase(state.get("cursor", {}), report) and report.get("kind") in ["barrage", "trainbusting"] \
				and report.get("target", {}).get("kind") == "hex":
			return true
	return false
