extends RefCounted

## TTW SR Common Event 41–42; src/match/scorpion-reroll.ts.
## Keep eligible dice on the replay stream. Direct attrition, capture and pool draws retain their own timing.
const Rng := preload("res://scripts/core/rng.gd")
const Result := preload("res://scripts/core/result.gd")

const OFFER_ACTIONS := ["choose-combat-terrain", "choose-barrage-terrain", "finish-scheduled-arrivals",
	"launch-air-mission", "respond-interception", "choose-air-aborts", "choose-air-combat-unit"]
## 空军动作也会产生 Flak、空战与设施表骰；列入后演练会保留骰序，普通无骰动作仍直接通过。

var accepted: Array = []
var consumed: int = 0
var pending: Dictionary = {}


func draw(rng: Dictionary, site: Dictionary, count: int) -> Dictionary:
	if consumed >= accepted.size():
		var rolled := Rng.roll_dice(rng, count)
		if not rolled.ok:
			return rolled
		pending = {"site": site.duplicate(true), "before": rng.drawCount, "draw": rolled.value}
		return Result.failure("reroll_offer", "等待重掷持有方确认骰面")
	var prior: Dictionary = accepted[consumed]
	consumed += 1
	if prior.before != rng.drawCount or prior.draw.rng.seed != rng.seed or prior.draw.value.count != count:
		return Result.failure("reroll_sequence", "重放骰序与原命令不符")
	for key: String in ["kind", "hex", "unitId", "side"]:
		if prior.site.get(key) != site.get(key):
			return Result.failure("reroll_sequence", "重放掷骰位置与原命令不符")
	return Result.success(prior.draw.duplicate(true))


## The same draw result is used by direct callers and by command replay.
static func roll(probe: RefCounted, rng: Dictionary, site: Dictionary, count: int) -> Dictionary:
	if probe == null:
		return Rng.roll_dice(rng, count)
	return probe.draw(rng, site, count)


static func apply(state: Dictionary, actor: String, action: Dictionary, execute: Callable) -> Dictionary:
	var waiting: Variant = state.get("reroll")
	if action.get("type") == "resolve-reroll":
		if not waiting is Dictionary or actor != state.get("rerollHolder"):
			return Result.failure("reroll_actor", "只有重掷持有方可以应答当前骰面")
		if action.get("decision") == "reroll":
			var rolled := Rng.roll_dice(waiting.current.draw.rng, int(waiting.current.draw.value.count))
			if not rolled.ok:
				return rolled
			var next := state.duplicate(true)
			next.rerollHolder = "axis" if actor == "soviet" else "soviet"
			next.reroll.current.draw = rolled.value
			var history: Array = next.get("rerollHistory", []).duplicate(true)
			history.append({"side": actor, "site": waiting.current.site.duplicate(true),
				"previous": waiting.current.draw.value.faces.duplicate(), "replacement": rolled.value.value.faces.duplicate()})
			next.rerollHistory = history
			return Result.success(next)
		if action.get("decision") != "keep":
			return Result.failure("reroll_decision", "请选择保留原骰或重掷")
		var base := state.duplicate(true)
		base.erase("reroll")
		var approved: Array = waiting.accepted.duplicate(true)
		approved.append(waiting.current.duplicate(true))
		return _run(base, str(waiting.actor), waiting.action, approved, execute)
	if waiting is Dictionary:
		return Result.failure("reroll_pending", "须先由持有方应答当前重掷窗口")
	if state.get("rerollHolder") == null or action.get("type") not in OFFER_ACTIONS:
		return execute.call(state, actor, action, null)
	return _run(state, actor, action, [], execute)


static func _run(state: Dictionary, actor: String, action: Dictionary, approved: Array, execute: Callable) -> Dictionary:
	var probe: RefCounted = load("res://works/third-winter/rules/reroll.gd").new()
	probe.accepted = approved
	var result: Dictionary = execute.call(state.duplicate(true), actor, action, probe)
	if result.get("errorCode") == "reroll_offer" and not probe.pending.is_empty():
		var next := state.duplicate(true)
		next.reroll = {"actor": actor, "action": action.duplicate(true), "accepted": approved.duplicate(true),
			"current": probe.pending.duplicate(true)}
		return Result.success(next)
	if result.ok and probe.consumed != approved.size():
		return Result.failure("reroll_sequence", "原命令未使用全部已确认骰面")
	return result
