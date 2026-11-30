extends RefCounted

## 剧本 01 补员段：TTW 1.7a 主补员表与 1.7b 特殊补员表。
## 对照 src/match/campaign-replacement-rolls.ts；只记奖励和掷骰，不花费/重建。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Tables := preload("res://works/third-winter/rules/campaign_replacement_tables.gd")
const ReplacementBank := preload("res://works/third-winter/rules/dnieper_replacement_bank.gd")


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var kind := str(action.get("type", ""))
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reinforcement":
		return Result.failure("campaign_replacement_not_due", "当前不是增援阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_replacement_wrong_side", "只有当前行动方可以结算补员")
	var reinforcement: Dictionary = state.get("reinforcement", {})
	if str(reinforcement.get("stage", "")) != "ordinary":
		return Result.failure("campaign_replacement_not_due", "当前不是常规增援")
	var window: Dictionary = reinforcement.get("window", {})
	if str(window.get("segment", "")) != "variable-replacements":
		return Result.failure("campaign_replacement_wrong_segment", "当前不是补员段")
	if kind == "roll-campaign-replacements":
		return _roll_main(state, actor)
	if kind == "roll-campaign-special-replacement":
		return _roll_special(state, actor)
	return Result.failure("campaign_action_unavailable", "这项补员操作尚未迁移")


## TTW S01 Axis Arrival Schedule，5 Oct 43 和 5 Apr 44。
## 抽象 Eq 在日程关闭时到账。日程单骰先于随后的补给和主表骰。
static func credit_scheduled(state: Dictionary, actor: String, data: Dictionary) -> Dictionary:
	var turn := int(state.get("turn", 1))
	var window: Dictionary = state.reinforcement.window
	var rolls: Array = window.get("rolls", [])
	for award: Dictionary in data.get("campaign", {}).get("replacementSchedule", []):
		if int(award.turn) != turn or award.side != actor:
			continue
		var quantity := int(award.get("quantity", 0))
		if award.has("quantities"):
			var draw := Rng.roll_dice(state.get("rng", {}), 1)
			if not draw.ok:
				return draw
			var dice: Dictionary = draw.value.value
			var before := int(state.rng.drawCount)
			state.rng = draw.value.rng
			quantity = int(award.quantities[int(dice.total) - 1])
			rolls.append({"check": "scheduled-replacement", "side": actor, "turn": turn,
				"phase": "reinforcement", "segment": "scheduled", "step": "complete-scheduled-reinforcements",
				"dice": dice, "before": before, "after": int(state.rng.drawCount)})
		var eq: Array = []
		for _index in range(quantity):
			eq.append(int(award.rating))
		ReplacementBank.credit(state, actor, {"eq": eq})
	window.rolls = rolls
	return Result.success(state)


static func _roll_main(state: Dictionary, actor: String) -> Dictionary:
	var window: Dictionary = state.get("reinforcement", {}).get("window", {})
	if window.get("replacementAward") != null:
		return Result.failure("campaign_replacement_already_rolled", "本回合补员表已经掷过")
	var draw := Rng.roll_dice(state.get("rng", {}), 2)
	if not draw.ok:
		return draw
	var faces: Dictionary = draw.value.value
	var row := Tables.replacements(actor, int(faces.total))
	if row.is_empty():
		return Result.failure("campaign_replacement_table_missing", "当前骰点没有补员表行")
	var next: Dictionary = state.duplicate(true)
	var before := int(state.get("rng", {}).get("drawCount", 0))
	next.rng = draw.value.rng
	var rolls: Array = (window.get("rolls", []) as Array).duplicate(true)
	rolls.append({"check": "replacements", "side": actor, "turn": int(state.get("turn", 1)),
		"phase": "reinforcement", "segment": "variable-replacements", "step": "roll-replacements",
		"dice": faces, "before": before, "after": int(next.rng.drawCount)})
	next.reinforcement.window.rolls = rolls
	ReplacementBank.credit(next, actor, row)
	next.reinforcement.window.replacementAward = row
	next.reinforcement.window.specialReplacements = []
	if not bool(row.get("special", false)):
		next.reinforcement.window.segment = "rebuild-consolidate"
	return Result.success(next)


static func _roll_special(state: Dictionary, actor: String) -> Dictionary:
	var window: Dictionary = state.get("reinforcement", {}).get("window", {})
	var award: Variant = window.get("replacementAward")
	if not award is Dictionary or bool((award as Dictionary).get("special", false)) != true:
		return Result.failure("campaign_replacement_special_unavailable", "主补员表没有开出特殊补员")
	if not (window.get("specialReplacements", []) as Array).is_empty():
		return Result.failure("campaign_replacement_special_already_rolled", "特殊补员已经掷过")
	for roll: Dictionary in window.get("rolls", []):
		if str(roll.get("check", "")) == "special-replacement":
			return Result.failure("campaign_replacement_special_already_rolled", "特殊补员已经掷过")
	var draw := Rng.roll_dice(state.get("rng", {}), 1)
	if not draw.ok:
		return draw
	var faces: Dictionary = draw.value.value
	var results := Tables.special(actor, int(faces.total))
	if results.is_empty():
		return Result.failure("campaign_replacement_special_table_missing", "当前骰点没有特殊补员表行")
	var next: Dictionary = state.duplicate(true)
	var before := int(state.get("rng", {}).get("drawCount", 0))
	next.rng = draw.value.rng
	var rolls: Array = (window.get("rolls", []) as Array).duplicate(true)
	rolls.append({"check": "special-replacement", "side": actor, "turn": int(state.get("turn", 1)),
		"phase": "reinforcement", "segment": "variable-replacements", "step": "roll-special-replacement",
		"dice": faces, "before": before, "after": int(next.rng.drawCount)})
	next.reinforcement.window.rolls = rolls
	ReplacementBank.credit_special(next, actor, results)
	next.reinforcement.window.specialReplacements = results
	next.reinforcement.window.segment = "rebuild-consolidate"
	return Result.success(next)
