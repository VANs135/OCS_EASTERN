extends RefCounted

## TTW S08 p.54 — 可选秘密竞价：双方秘密出 0–4 VP，胜方选边，
## 初设 VP 标记向对手方向调整两价之差的点数；同价随机选边且不调整。

const CompiledRuleset := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const ScenarioJudges := preload("res://works/third-winter/rules/scenario_judges.gd")

const S08 := "08-korsun-pocket"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_axis_wins(expect)
	_test_soviet_wins(expect)
	_test_winner_chooses_other_side(expect)
	_test_tie(expect)
	_test_range_refusals(expect)
	_test_side_refusals(expect)
	_test_overlay_constant(expect)


static func _test_axis_wins(expect: Callable) -> void:
	var resolved: Dictionary = ScenarioJudges.scorpion_resolve_bid(3, 1, "", "axis")
	expect.call(resolved.ok, "08 竞价轴心 3 比 1 可结算")
	if not resolved.ok:
		return
	expect.call(str(resolved.value.side) == "axis", "08 竞价胜方取自己所选边")
	expect.call(str(resolved.value.winner) == "axis", "08 竞价胜方为出价高者")
	expect.call(str(resolved.value.favoredSide) == "soviet", "08 VP 调整给对手方")
	expect.call(int(resolved.value.vpAdjustment) == 2, "08 VP 调整等于两价之差")


static func _test_soviet_wins(expect: Callable) -> void:
	var resolved: Dictionary = ScenarioJudges.scorpion_resolve_bid(0, 4, "", "soviet")
	expect.call(resolved.ok, "08 竞价苏军 4 比 0 可结算")
	if not resolved.ok:
		return
	expect.call(str(resolved.value.side) == "soviet" and str(resolved.value.winner) == "soviet",
		"08 竞价苏军胜方选边")
	expect.call(str(resolved.value.favoredSide) == "axis", "08 VP 调整给轴心方")
	expect.call(int(resolved.value.vpAdjustment) == 4, "08 竞价上限 4 可整额调整")


static func _test_winner_chooses_other_side(expect: Callable) -> void:
	var resolved: Dictionary = ScenarioJudges.scorpion_resolve_bid(2, 0, "", "soviet")
	expect.call(resolved.ok, "08 竞价胜方可选对方边")
	if not resolved.ok:
		return
	expect.call(str(resolved.value.side) == "soviet", "08 胜方选边后按所选边记")
	expect.call(str(resolved.value.favoredSide) == "axis", "08 VP 仍调整给所选边的对手")
	expect.call(int(resolved.value.vpAdjustment) == 2, "08 选边不改变差额")


static func _test_tie(expect: Callable) -> void:
	var resolved: Dictionary = ScenarioJudges.scorpion_resolve_bid(2, 2, "soviet", "")
	expect.call(resolved.ok, "08 竞价同价可结算")
	if not resolved.ok:
		return
	expect.call(str(resolved.value.side) == "soviet", "08 同价按随机结果选边")
	expect.call(str(resolved.value.winner) == "", "08 同价没有胜方")
	expect.call(str(resolved.value.favoredSide) == "", "08 同价没有 VP 受益方")
	expect.call(int(resolved.value.vpAdjustment) == 0, "08 同价不调整 VP")


static func _test_range_refusals(expect: Callable) -> void:
	for bid: Variant in [5, -1, 2.5, "2", true]:
		var resolved: Dictionary = ScenarioJudges.scorpion_resolve_bid(bid, 1, "", "axis")
		expect.call(not resolved.ok and str(resolved.errorCode) == "s08:bid-range",
			"08 竞价拒绝越界或非整数出价 %s" % str(bid))


static func _test_side_refusals(expect: Callable) -> void:
	var bad_choice: Dictionary = ScenarioJudges.scorpion_resolve_bid(3, 0, "", "neutral")
	expect.call(not bad_choice.ok and str(bad_choice.errorCode) == "s08:bid-side",
		"08 竞价拒绝无效选边")
	var bad_random: Dictionary = ScenarioJudges.scorpion_resolve_bid(1, 1, "", "")
	expect.call(not bad_random.ok and str(bad_random.errorCode) == "s08:bid-side",
		"08 竞价同价必须给出随机选边")


static func _test_overlay_constant(expect: Callable) -> void:
	var compiled: Dictionary = CompiledRuleset.compile("4.3", [ScenarioJudges.overlay(S08)])
	expect.call(compiled.ok, "08 竞价覆盖层可编译")
	if not compiled.ok:
		return
	var max_vp := CompiledRuleset.constant(compiled.value, "ttw.s08.bidMaxVp")
	expect.call(max_vp.ok and int(max_vp.value.value) == 4, "08 覆盖层登记竞价上限 4 VP")
	expect.call(max_vp.ok and str(max_vp.value.layer) == "scenario"
		and str(max_vp.value.rule) == "TTW S08 p.54", "08 竞价上限带剧本层来源")
