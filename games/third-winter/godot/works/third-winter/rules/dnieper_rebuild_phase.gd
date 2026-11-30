extends RefCounted

## 剧本 01 重建与整编窗口。TTW SR §1.7a 的 Pax/Ally 余额跨回合结转。

const Result := preload("res://scripts/core/result.gd")
const Rebuild := preload("res://works/third-winter/rules/dnieper_rebuild.gd")
const ACTION_TYPES := ["rebuild-campaign-unit", "apply-campaign-special-replacement",
	"consolidate-campaign-units", "place-campaign-hq-recovery",
	"complete-campaign-rebuilds", "complete-campaign-reinforcement"]


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var kind := str(action.get("type", ""))
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reinforcement":
		return Result.failure("campaign_rebuild_not_due", "当前不是增援阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_rebuild_wrong_side", "只有当前行动方可以关闭增援")
	var reinforcement: Dictionary = state.get("reinforcement", {})
	if str(reinforcement.get("stage", "")) not in ["ordinary", "closing"]:
		return Result.failure("campaign_rebuild_not_due", "当前不是常规增援")
	if kind == "complete-campaign-rebuilds":
		return _bank_and_close(state, actor, reinforcement, data)
	if kind == "complete-campaign-reinforcement":
		return _close_phase(state, actor, reinforcement)
	return Rebuild.apply(state, actor, action, data)


static func _bank_and_close(state: Dictionary, actor: String, reinforcement: Dictionary, data: Dictionary) -> Dictionary:
	if str(reinforcement.get("stage", "")) != "ordinary" \
			or str(reinforcement.get("window", {}).get("segment", "")) != "rebuild-consolidate":
		return Result.failure("campaign_rebuild_wrong_segment", "当前不是重建/合并段")
	var remaining := Rebuild.remaining_points(state, actor)
	var next: Dictionary = state.duplicate(true)
	var holdings: Dictionary = next.get("replacementHoldings",
		{"axis": {"pax": 0, "ally": 0}, "soviet": {"pax": 0, "ally": 0}})
	holdings[actor] = {"pax": int(remaining.pax), "ally": int(remaining.ally)}
	if actor == "axis":
		holdings[actor].tiger = Rebuild.remaining_tiger(state, actor, data)
	next["replacementHoldings"] = holdings
	next.reinforcement.window.replacementAward = null
	next.reinforcement.window.erase("replacementSpent")
	next.reinforcement.window.specialReplacements = []
	next.reinforcement.stage = "closing"
	return Result.success(next)


static func _close_phase(state: Dictionary, actor: String, reinforcement: Dictionary) -> Dictionary:
	if str(reinforcement.get("stage", "")) != "closing":
		return Result.failure("campaign_reinforcement_closing_not_active", "重建/合并尚未关闭")
	var next: Dictionary = state.duplicate(true)
	var cursor: Dictionary = state.get("cursor", {})
	next.cursor = {"first": str(cursor.get("first", "soviet")), "phasing": actor, "phase": "movement"}
	next.movementSegment = "breakout"
	return Result.success(next)
