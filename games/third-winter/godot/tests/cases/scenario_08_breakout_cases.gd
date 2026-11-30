extends RefCounted

## TTW S08 瓶中蝎 p.54 — 本剧本不允许 Breakout（OCS 12.8e）。
## 通规突围资格在 series/breakout.gd；作品层只声明剧本关闭并薄委托。

const CompiledRuleset := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const ScenarioJudges := preload("res://works/third-winter/rules/scenario_judges.gd")
const SeriesBreakout := preload("res://scripts/rules/series/breakout.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")

const S08 := "08-korsun-pocket"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_series_eligibility(expect)
	_test_scorpion_forbids(expect)
	_test_overlay_veto(expect)
	_test_work_delegates(expect)


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("breakout")
	expect.call(not clause.is_empty(), "规则集登记 Breakout 条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §12.8e", "Breakout 条款覆盖 12.8e")


static func _test_series_eligibility(expect: Callable) -> void:
	var base := {"baseMA": 3, "isCombatUnit": true}
	var first_turn := base.duplicate(true)
	first_turn.isFirstTurnOutOfSupply = true
	expect.call(SeriesBreakout.can_attempt(first_turn), "断补首回合可无条件尝试突围")
	var traced := base.duplicate(true)
	traced.hasTraceSupply = true
	expect.call(not SeriesBreakout.can_attempt(traced), "有追溯补给不能突围")
	var immobile := base.duplicate(true)
	immobile.baseMA = 0
	expect.call(not SeriesBreakout.can_attempt(immobile), "印刷 MA 为 0 不能突围")
	var non_combat := base.duplicate(true)
	non_combat.isCombatUnit = false
	expect.call(not SeriesBreakout.can_attempt(non_combat), "非战斗单位非首回合不能突围")
	var eligible := base.duplicate(true)
	eligible.hasPathToSuppliedUnit = true
	eligible.within15HexesOfSuppliedUnit = true
	expect.call(SeriesBreakout.can_attempt(eligible), "满足路径与 15 格可突围")
	var no_path := eligible.duplicate(true)
	no_path.hasPathToSuppliedUnit = false
	expect.call(not SeriesBreakout.can_attempt(no_path), "无通往补给单位的路径不能突围")
	var far := eligible.duplicate(true)
	far.within15HexesOfSuppliedUnit = false
	expect.call(not SeriesBreakout.can_attempt(far), "超出 15 格不能突围")
	var wheel_zoc := eligible.duplicate(true)
	wheel_zoc.moveClass = "wheel"
	wheel_zoc.pathHasUnnegatedEZOC = true
	expect.call(not SeriesBreakout.can_attempt(wheel_zoc), "轮式单位路径有未抵消 EZOC 不能突围")
	var leg_zoc := wheel_zoc.duplicate(true)
	leg_zoc.moveClass = "leg"
	expect.call(SeriesBreakout.can_attempt(leg_zoc), "非轮式单位不受路径 EZOC 限制")


static func _test_scorpion_forbids(expect: Callable) -> void:
	var denied: Variant = ScenarioJudges.scorpion_breakout_refusal({})
	expect.call(denied is Dictionary and str(denied.get("code", "")) == "s08:breakout-forbidden",
		"08 恒定禁止 Breakout")


static func _test_overlay_veto(expect: Callable) -> void:
	var compiled: Dictionary = CompiledRuleset.compile("4.3", [ScenarioJudges.overlay(S08)])
	expect.call(compiled.ok, "08 剧本覆盖层可编译")
	if not compiled.ok:
		return
	var allowed := CompiledRuleset.constant(compiled.value, "ttw.s08.breakoutAllowed")
	expect.call(allowed.ok and allowed.value.value == false, "08 覆盖层登记 breakoutAllowed=false")
	var denied: Dictionary = CompiledRuleset.veto(compiled.value, "breakout", {})
	expect.call(denied.ok and denied.value != null
		and str(denied.value.get("code", "")) == "s08:breakout-forbidden", "08 否决链拒绝 Breakout")
	if denied.ok and denied.value != null:
		expect.call(str(denied.value.get("layer", "")) == "scenario"
			and str(denied.value.get("rule", "")) == "TTW S08 p.54", "08 Breakout 否决带剧本层来源")


static func _test_work_delegates(expect: Callable) -> void:
	var source := FileAccess.get_file_as_string("res://works/third-winter/rules/scenario_judges.gd")
	expect.call(source.contains("res://scripts/rules/series/breakout.gd"), "作品规则引用通规 Breakout 模块")
	expect.call(source.contains("SeriesBreakout.can_attempt"), "08 突围资格调用通规 12.8e")
