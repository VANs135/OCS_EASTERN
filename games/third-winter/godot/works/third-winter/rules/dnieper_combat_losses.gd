extends RefCounted

## 剧本 01 战斗/炮击损失落账（campaign-combat-losses.ts 的 GDScript 版）。
## OCS 4.3「4.6 团级当量」：多军力单位每损 1 点军力 RE 减 1，`currentRe = printedRe - stepsLost`。
## 整枚消灭进死人堆；轴心 Army/Army Group HQ 记苏军歼灭 VP，Corps HQ 掷 1 骰定恢复。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Victory := preload("res://works/third-winter/rules/dnieper_victory.gd")

const ARMY_HQ_DESTROYED_VP := 1
const ARMY_GROUP_HQ_DESTROYED_VP := 2
const ARMY_HQ_KINDS := ["army", "pz_army"]
const ARMY_GROUP_HQ_KINDS := ["ags"]
const CORPS_HQ_KINDS := ["corps", "pz_corps"]


static func remaining(unit: Dictionary) -> int:
	return maxi(0, int(unit.get("printedSteps", 1)) - int(unit.get("stepsLost", 0)))


static func current_re_after(unit: Dictionary, losses: int) -> int:
	return int(unit.get("printedRe", 0)) - int(unit.get("stepsLost", 0)) - losses


## allocation: {unitId: steps}。校验全部通过才落地，失败不改盘也不消耗骰。
static func apply(state: Dictionary, allocation: Dictionary) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	var units: Dictionary = next.get("opening", {}).get("units", {})
	var recoveries: Array = (next.get("hqRecoveries", []) as Array).duplicate(true)
	var destroyed: Array = (next.get("destroyedUnits", []) as Array).duplicate(true)
	var rng: Dictionary = next.get("rng", {})
	for raw_id: Variant in allocation:
		var unit_id := str(raw_id)
		var steps := int(allocation[raw_id])
		if not units.has(unit_id):
			return Result.failure("loss_unit", "承受损失的算子不在盘面：%s" % unit_id)
		var unit: Dictionary = units[unit_id]
		var left := remaining(unit)
		if steps < 1 or steps > left:
			return Result.failure("loss_steps", "损失步数不合法：%s" % unit_id)
		if steps < left:
			var re := current_re_after(unit, steps)
			if re <= 0:
				return Result.failure("loss_re", "损失后剩余 RE 不合法：%s" % unit_id)
			unit["stepsLost"] = int(unit.get("stepsLost", 0)) + steps
			unit["currentRe"] = re
			continue
		var kind := str(unit.get("hqKind", ""))
		if str(unit.get("side", "")) == "axis" and str(unit.get("kind", "")) == "hq":
			if kind in ARMY_GROUP_HQ_KINDS:
				Victory.credit(next, "ag_south_hq_destroyed", ARMY_GROUP_HQ_DESTROYED_VP, unit_id)
				recoveries.append(_recovery(unit_id, unit, kind, "free-rebuild", 0, next))
			elif kind in ARMY_HQ_KINDS:
				Victory.credit(next, "hq_eliminated", ARMY_HQ_DESTROYED_VP, unit_id)
				recoveries.append(_recovery(unit_id, unit, kind, "free-rebuild", 0, next))
			elif kind in CORPS_HQ_KINDS:
				var draw: Dictionary = Rng.roll_die(rng)
				if not draw.get("ok", false):
					return draw
				rng = draw.value.rng
				var die := int(draw.value.value)
				recoveries.append(_recovery(unit_id, unit, kind,
					"free-rebuild" if die <= 3 else "dead-pile", die, next))
		unit["hex"] = ""
		unit["deadPile"] = true
		unit["outOfSupply"] = false
		unit["currentRe"] = 0
		unit["stepsLost"] = int(unit.get("printedSteps", 1))
		destroyed.append({"id": unit_id, "definition": str(unit.get("definition", "")),
			"side": str(unit.get("side", "")), "kind": str(unit.get("kind", "")),
			"turn": int(next.get("turn", 1))})
	next["hqRecoveries"] = recoveries
	next["destroyedUnits"] = destroyed
	next["rng"] = rng
	return Result.success(next)


## TTW 2.3b/d：下一个轴心增援阶段可免费重建；苏军先手的苏军回合内当回合即可用。
static func _recovery(unit_id: String, unit: Dictionary, kind: String, outcome: String, die: int,
		state: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	var same_turn := str(cursor.get("phasing", "")) == "soviet" and str(cursor.get("first", "")) == "soviet"
	var entry := {"id": unit_id, "definition": str(unit.get("definition", "")),
		"kind": kind, "result": outcome, "turn": int(state.get("turn", 1)),
		"availableTurn": int(state.get("turn", 1)) + (0 if same_turn else 1)}
	if die > 0:
		entry["die"] = die
	return entry
