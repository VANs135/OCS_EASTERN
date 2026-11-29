extends RefCounted

## 剧本 01 重建/合并段与增援关闭：TTW 1.7a 未花 PAX/Ally 入账，
## 关闭增援阶段后进入当前方移动段（breakout）。实际重建候选/合并尚未迁移。

const Result := preload("res://scripts/core/result.gd")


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
		return _bank_and_close(state, actor, reinforcement)
	if kind == "complete-campaign-reinforcement":
		return _close_phase(state, actor, reinforcement)
	return Result.failure("campaign_action_unavailable", "这项重建操作尚未迁移")


static func _bank_and_close(state: Dictionary, actor: String, reinforcement: Dictionary) -> Dictionary:
	if str(reinforcement.get("stage", "")) != "ordinary" \
			or str(reinforcement.get("window", {}).get("segment", "")) != "rebuild-consolidate":
		return Result.failure("campaign_rebuild_wrong_segment", "当前不是重建/合并段")
	var award: Variant = reinforcement.window.get("replacementAward")
	var pax := 0
	var ally := 0
	if award is Dictionary:
		var spent_value: Variant = reinforcement.window.get("replacementSpent")
		var spent: Dictionary = spent_value if spent_value is Dictionary else {}
		pax = maxi(0, int((award as Dictionary).get("pax", 0)) - int(spent.get("pax", 0)))
		ally = maxi(0, int((award as Dictionary).get("ally", 0)) - int(spent.get("ally", 0)))
	var next: Dictionary = state.duplicate(true)
	var holdings: Dictionary = next.get("replacementHoldings",
		{"axis": {"pax": 0, "ally": 0}, "soviet": {"pax": 0, "ally": 0}})
	if not holdings.has(actor):
		holdings[actor] = {"pax": 0, "ally": 0}
	holdings[actor].pax = int(holdings[actor].get("pax", 0)) + pax
	holdings[actor].ally = int(holdings[actor].get("ally", 0)) + ally
	next["replacementHoldings"] = holdings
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
