extends RefCounted

## TTW S08 瓶中蝎 p.54 — 剧本专属限制：
## 第 1 回合双方不收 SP 或可变增援；不使用 Front HQ，苏军全部按第 1/2 乌克兰
## 进攻姿态；苏军两个弹幕标记仅第 1 回合可用；随机事件仅普通事件 41–42，
## 且苏军开局持有重掷计数器。

const CompiledRuleset := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const ScenarioJudges := preload("res://works/third-winter/rules/scenario_judges.gd")

const S08 := "08-korsun-pocket"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_first_turn_awards(expect)
	_test_front_hq(expect)
	_test_front_posture(expect)
	_test_barrage_markers(expect)
	_test_random_events(expect)
	_test_overlay(expect)


static func _test_first_turn_awards(expect: Callable) -> void:
	expect.call(_code(ScenarioJudges.scorpion_first_turn_award_refusal(1, "sp", true)) == "s08:first-turn-award",
		"08 第 1 回合不收 SP")
	expect.call(_code(ScenarioJudges.scorpion_first_turn_award_refusal(1, "variable-reinforcement", true)) == "s08:first-turn-award",
		"08 第 1 回合不收可变增援")
	expect.call(ScenarioJudges.scorpion_first_turn_award_refusal(1, "sp", false) == null,
		"08 第 1 回合未发放时放行")
	expect.call(ScenarioJudges.scorpion_first_turn_award_refusal(2, "sp", true) == null,
		"08 第 2 回合起可正常收 SP")
	expect.call(ScenarioJudges.scorpion_first_turn_award_refusal(1, "fixed-reinforcement", true) == null,
		"08 第 1 回合固定增援不受限")


static func _test_front_hq(expect: Callable) -> void:
	expect.call(_code(ScenarioJudges.scorpion_front_hq_refusal(true)) == "s08:front-hq-unused",
		"08 不使用 Front HQ")
	expect.call(ScenarioJudges.scorpion_front_hq_refusal(false) == null, "08 未使用 Front HQ 时放行")


static func _test_front_posture(expect: Callable) -> void:
	var offensive := [
		{"front": 1, "posture": "offensive"},
		{"front": 2, "posture": "offensive"},
	]
	expect.call(ScenarioJudges.scorpion_front_posture_refusal(offensive) == null,
		"08 苏军按第 1/2 乌克兰进攻姿态")
	var regrouping: Array = offensive.duplicate(true)
	regrouping[1].posture = "regrouping"
	expect.call(_code(ScenarioJudges.scorpion_front_posture_refusal(regrouping)) == "s08:front-posture",
		"08 苏军方面军必须保持进攻姿态")
	var third: Array = offensive.duplicate(true)
	third[1].front = 3
	expect.call(_code(ScenarioJudges.scorpion_front_posture_refusal(third)) == "s08:front-posture",
		"08 苏军只归属第 1/2 乌克兰方面军")
	var missing: Array = offensive.slice(0, 1)
	expect.call(_code(ScenarioJudges.scorpion_front_posture_refusal(missing)) == "s08:front-posture",
		"08 必须同时登记第 1/2 乌克兰方面军")


static func _test_barrage_markers(expect: Callable) -> void:
	expect.call(ScenarioJudges.scorpion_barrage_marker_refusal(1) == null, "08 第 1 回合可用弹幕标记")
	expect.call(_code(ScenarioJudges.scorpion_barrage_marker_refusal(2)) == "s08:barrage-turn",
		"08 弹幕标记第 2 回合起不可用")


static func _test_random_events(expect: Callable) -> void:
	expect.call(ScenarioJudges.scorpion_random_event_refusal({"category": "common", "roll": 41}) == null,
		"08 允许普通事件 41")
	expect.call(ScenarioJudges.scorpion_random_event_refusal({"category": "common", "roll": 42}) == null,
		"08 允许普通事件 42")
	expect.call(_code(ScenarioJudges.scorpion_random_event_refusal({"category": "common", "roll": 43})) == "s08:random-event",
		"08 拒绝其他普通事件")
	expect.call(_code(ScenarioJudges.scorpion_random_event_refusal({"category": "campaign", "roll": 41})) == "s08:random-event",
		"08 拒绝战役随机事件")


static func _test_overlay(expect: Callable) -> void:
	var compiled: Dictionary = CompiledRuleset.compile("4.3", [ScenarioJudges.overlay(S08)])
	expect.call(compiled.ok, "08 剧本覆盖层可编译")
	if not compiled.ok:
		return
	var turn := CompiledRuleset.constant(compiled.value, "ttw.s08.barrageMarkerLastTurn")
	expect.call(turn.ok and int(turn.value.value) == 1, "08 覆盖层登记弹幕标记仅第 1 回合")
	var rolls := CompiledRuleset.constant(compiled.value, "ttw.s08.randomEventRolls")
	expect.call(rolls.ok and rolls.value.value == [41, 42], "08 覆盖层登记普通事件 41–42")
	var reroll := CompiledRuleset.constant(compiled.value, "ttw.s08.sovietRerollCounter")
	expect.call(reroll.ok and reroll.value.value == true, "08 覆盖层登记苏军开局重掷计数器")
	var denied: Dictionary = CompiledRuleset.veto(compiled.value, "barrageMarker", {"turn": 2})
	expect.call(denied.ok and denied.value != null
		and str(denied.value.get("code", "")) == "s08:barrage-turn"
		and str(denied.value.get("layer", "")) == "scenario"
		and str(denied.value.get("rule", "")) == "TTW S08 p.54",
		"08 弹幕时点否决带剧本层来源")


static func _code(refusal: Variant) -> String:
	if refusal is Dictionary:
		return str(refusal.get("code", ""))
	return ""
