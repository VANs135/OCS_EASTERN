extends RefCounted

## OCS v4.3 §7.0 — 反应阶段环节链（作品/剧本中立）。
## 结构照斯摩棱斯克 `src/engine/rules/sop-segments.ts` 的 `SOP_SEGMENT_CHAINS[reaction]`：
## 段名原文「E. Reaction Phase: Movement / Barrage」，两环依次为反应移动 / 反应轰炸。
## 判定在 `scripts/rules/series/reaction_phase.gd`；进入条件与状态写入留在作品层。

const ReactionPhase := preload("res://scripts/rules/series/reaction_phase.gd")
const PhaseFlow := preload("res://works/third-winter/rules/phase_flow.gd")

const WORK_PATH := "res://works/third-winter/rules/phase_flow.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_chain(expect)
	_test_lookup(expect)
	_test_actions(expect)
	_test_work_wiring(expect)


static func _test_chain(expect: Callable) -> void:
	var chain: Dictionary = ReactionPhase.chain()
	expect.call(str(chain.get("phase", "")) == "reaction", "7.0 反应链标识为 reaction")
	expect.call(str(chain.get("label", "")) == "E 反应", "7.0 反应链段名为 E 反应")
	expect.call(str(chain.get("sop_text", "")) == "E. Reaction Phase: Movement / Barrage",
		"2.2 反应段原文照录")
	var steps: Array = chain.get("steps", [])
	expect.call(steps.size() == 2, "7.0 反应链两环")
	expect.call(_ids(steps) == ["reaction.movement", "reaction.barrage"], "7.0 反应环节次序")
	var movement: Dictionary = steps[0] if steps.size() > 0 else {}
	var barrage: Dictionary = steps[1] if steps.size() > 1 else {}
	expect.call(str(movement.get("label", "")) == "反应移动", "7.0 首环为反应移动")
	expect.call(str(movement.get("rule", "")) == "7.0a / 5.7b / 8.0", "7.0a/5.7b/8.0 反应移动出处")
	expect.call(str(movement.get("driver", "")) == "player", "7.0 反应移动由玩家驱动")
	expect.call(movement.get("actions", []) == ["reserveRelease", "move", "overrun"],
		"7.0a/7.0b 反应移动许可释放、移动与突袭")
	expect.call(str(barrage.get("label", "")) == "反应轰炸", "7.0 次环为反应轰炸")
	expect.call(str(barrage.get("rule", "")) == "10.0", "7.0b/10.0 反应轰炸出处")
	expect.call(str(barrage.get("driver", "")) == "player", "7.0 反应轰炸由玩家驱动")
	expect.call(barrage.get("actions", []) == ["barrage"], "7.0b 反应轰炸许可轰炸")


static func _test_lookup(expect: Callable) -> void:
	expect.call(_step_id(ReactionPhase.step_by_id("reaction.movement")) == "reaction.movement",
		"7.0 按 id 取反应移动")
	expect.call(_step_id(ReactionPhase.step_by_id("reaction.barrage")) == "reaction.barrage",
		"7.0 按 id 取反应轰炸")
	expect.call(ReactionPhase.step_by_id("reaction.combat") == null, "7.0 反应阶段没有战斗环")
	expect.call(_step_id(ReactionPhase.step_for_action("move")) == "reaction.movement",
		"7.0a 移动归反应移动环")
	expect.call(_step_id(ReactionPhase.step_for_action("overrun")) == "reaction.movement",
		"7.0b 突袭归反应移动环")
	expect.call(_step_id(ReactionPhase.step_for_action("reserveRelease")) == "reaction.movement",
		"5.7b 释放预备归反应移动环")
	expect.call(_step_id(ReactionPhase.step_for_action("barrage")) == "reaction.barrage",
		"7.0b 轰炸归反应轰炸环")
	expect.call(ReactionPhase.step_for_action("attack") == null, "7.0 反应阶段不许可攻击")


static func _test_actions(expect: Callable) -> void:
	expect.call(ReactionPhase.actions() == ["reserveRelease", "move", "overrun", "barrage"],
		"7.0 反应链动作族并集")
	var release: Dictionary = ReactionPhase.reaction_can_act({"side": "soviet", "activeSide": "axis",
		"state": {"marker": "reserve"}, "action": "reserveRelease"})
	expect.call(release.get("ok", false), "5.7b 反应阶段非行动方可释放预备")
	var wrong: Dictionary = ReactionPhase.reaction_can_act({"side": "axis", "activeSide": "axis",
		"state": {"released": true}, "action": "move"})
	expect.call(not wrong.get("ok", false) and str(wrong.get("rule", "")) == "6.3a",
		"6.3a 反应阶段行动方不能移动")
	var unreleased: Dictionary = ReactionPhase.reaction_can_act({"side": "soviet", "activeSide": "axis",
		"state": {}, "action": "move"})
	expect.call(not unreleased.get("ok", false) and str(unreleased.get("rule", "")) == "7.0a",
		"7.0a 反应阶段只有已释放预备可移动")
	var attack: Dictionary = ReactionPhase.reaction_can_act({"side": "soviet", "activeSide": "axis",
		"state": {"released": true}, "action": "attack"})
	expect.call(not attack.get("ok", false) and str(attack.get("rule", "")) == "7.0",
		"7.0 反应阶段没有攻击环节")
	expect.call(is_equal_approx(ReactionPhase.reaction_movement_factor({"released": true}), 0.5),
		"5.7b-B 反应阶段已释放预备半 MA")


static func _test_work_wiring(expect: Callable) -> void:
	var source := FileAccess.get_file_as_string(WORK_PATH)
	expect.call(source.contains("res://scripts/rules/series/reaction_phase.gd"),
		"作品阶段流引用反应链模块")
	expect.call(source.contains("ReactionPhase"), "作品阶段流调用反应链判定")
	expect.call(PhaseFlow.acting_side({"phase": "reaction", "phasing": "axis"}) == "soviet",
		"2.2 反应阶段由非行动方行动")
	expect.call(PhaseFlow.acting_side({"phase": "movement", "phasing": "axis"}) == "axis",
		"2.2 非反应阶段行动方不变")
	expect.call(PhaseFlow._generic_phase("reaction"), "阶段流按反应链放行反应阶段")
	expect.call(not PhaseFlow._generic_phase("supply"), "阶段流不放行无反应链的阶段")


static func _ids(steps: Array) -> Array:
	var ids := []
	for step: Dictionary in steps:
		ids.append(str(step.get("id", "")))
	return ids


static func _step_id(step: Variant) -> String:
	if step is Dictionary:
		return str((step as Dictionary).get("id", ""))
	return ""
