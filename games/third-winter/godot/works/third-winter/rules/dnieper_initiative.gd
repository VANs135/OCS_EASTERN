extends RefCounted

## OCS 2.3 — 先手判定：第 1 回合由剧本指定；第 2 回合起双方各 2d6，高者选先/后，平局重掷。
## TTW 1.9 的 C-16/C-21 可让指定一方“视同赢得先手骰”（仍由胜者选择先/后）。
## 事件在天气之后、先手之前结算；本模块从预回合的 initiative 段接管。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")

const TYPE_ROLL := "roll-campaign-initiative"
const TYPE_ELECT := "elect-campaign-initiative"


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	var kind := str(action.get("type", ""))
	if kind == TYPE_ROLL:
		return roll(state, actor)
	if kind == TYPE_ELECT:
		return elect(state, actor, action)
	return Result.failure("campaign_action_unavailable", "这项先手操作尚未迁移")


static func roll(state: Dictionary, actor: String) -> Dictionary:
	var gate := _gate(state)
	if not gate.ok:
		return gate
	if state.get("initiativePending") is Dictionary:
		return Result.failure("initiative_pending", "先手已经掷过，等胜者选择先后")
	var next: Dictionary = state.duplicate(true)
	var auto := str(next.get("initiativeAuto", ""))
	if auto in ["axis", "soviet"]:
		next.erase("initiativeAuto")
		next["initiativePending"] = {"winner": auto, "source": "event", "scores": {}}
		return Result.success(next)
	var rng: Dictionary = next.rng
	var rolls: Array = next.preTurnRolls
	var turn := int(next.get("turn", 1))
	var scores := {"soviet": 0, "axis": 0}
	var attempts := 0
	while attempts < 50:
		attempts += 1
		for side: String in ["soviet", "axis"]:
			var total := 0
			for _index in 2:
				var draw := _die(rng, rolls, turn, "initiative-%s" % side)
				if not draw.ok:
					return draw
				rng = draw.value.rng
				total += int(draw.value.value)
			scores[side] = total
		if int(scores.soviet) != int(scores.axis):
			break
	if int(scores.soviet) == int(scores.axis):
		return Result.failure("initiative_tie", "先手连续平局")
	next.rng = rng
	next.preTurnRolls = rolls
	var winner := "soviet" if int(scores.soviet) > int(scores.axis) else "axis"
	next["initiativePending"] = {"winner": winner, "source": "roll",
		"scores": {"soviet": int(scores.soviet), "axis": int(scores.axis)}}
	return Result.success(next)


static func elect(state: Dictionary, actor: String, action: Dictionary) -> Dictionary:
	var gate := _gate(state)
	if not gate.ok:
		return gate
	var pending: Variant = state.get("initiativePending")
	if not pending is Dictionary:
		return Result.failure("initiative_not_rolled", "先掷先手骰")
	var winner := str((pending as Dictionary).get("winner", ""))
	if winner == "" or actor != winner:
		return Result.failure("initiative_wrong_side", "只有先手骰胜者可以选择先后")
	var choice := str(action.get("choice", ""))
	if not choice in ["first", "second"]:
		return Result.failure("initiative_choice", "请选择先手或后手")
	var first := winner if choice == "first" else _opponent(winner)
	var next: Dictionary = state.duplicate(true)
	next.erase("initiativePending")
	next["initiative"] = {"lastFirst": str(state.get("cursor", {}).get("first", "")),
		"winner": winner, "election": choice, "turn": int(state.get("turn", 1))}
	next["cursor"] = {"first": first, "phasing": first, "phase": "aircraft-refit"}
	return Result.success(next)


## 只有预回合先手段、且不是第 1 回合（剧本固定先手）时才接。
static func _gate(state: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "pre-turn" \
			or str(cursor.get("segment", "")) != "initiative":
		return Result.failure("initiative_phase", "当前不是先手判定步骤")
	if int(state.get("turn", 1)) <= 1:
		return Result.failure("initiative_fixed", "第 1 回合先手由剧本固定")
	return Result.success(true)


static func _die(rng: Dictionary, rolls: Array, turn: int, check: String) -> Dictionary:
	var before := int(rng.drawCount)
	var draw := Rng.roll_die(rng)
	if not draw.ok:
		return draw
	var next_rng: Dictionary = draw.value.rng
	var face := int(draw.value.value)
	if not rolls.is_empty() and str(rolls.back().check) == check:
		var previous: Dictionary = rolls.back()
		previous.dice.faces.append(face)
		previous.dice.count += 1
		previous.dice.total += face
		previous.after = int(next_rng.drawCount)
	else:
		rolls.append({
			"turn": turn, "phase": "pre-turn", "segment": "random-event",
			"check": check, "before": before, "after": int(next_rng.drawCount),
			"dice": {"faces": [face], "count": 1, "total": face},
		})
	return Result.success({"rng": next_rng, "value": face})


static func _opponent(side: String) -> String:
	return "axis" if side == "soviet" else "soviet"
