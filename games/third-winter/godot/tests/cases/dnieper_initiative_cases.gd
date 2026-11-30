extends RefCounted

## OCS 2.3 先手 2d6 / TTW 5.0 终局（63 回合、VP 阈值、突然死亡、4 月三连 Mud）。

const Rng := preload("res://scripts/core/rng.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperInitiative := preload("res://works/third-winter/rules/dnieper_initiative.gd")
const DnieperVictory := preload("res://works/third-winter/rules/dnieper_victory.gd")
const DnieperCombat := preload("res://works/third-winter/rules/dnieper_combat.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_check_initiative(expect)
	_check_victory(expect)
	_check_endgame(expect)


static func _check_initiative(expect: Callable) -> void:
	var fixed := DnieperInitiative.roll(_initiative_state(1), "soviet")
	expect.call(not fixed.ok and fixed.errorCode == "initiative_fixed",
		"2.3：第 1 回合先手由剧本固定")
	var state := _initiative_state(2)
	var rolled := DnieperInitiative.roll(state, "soviet")
	expect.call(rolled.ok, rolled.get("errorMessage", "先手可掷 2d6"))
	if not rolled.ok:
		return
	var pending: Dictionary = rolled.value.initiativePending
	expect.call(str(pending.get("source", "")) == "roll"
		and int(pending.scores.soviet) != int(pending.scores.axis),
		"2.3：双方各 2d6，平局重掷后分出高低")
	var again := DnieperInitiative.roll(rolled.value, "soviet")
	expect.call(not again.ok and again.errorCode == "initiative_pending",
		"2.3：掷过之后等胜者选择")
	var loser := "axis" if str(pending.winner) == "soviet" else "soviet"
	var wrong := DnieperInitiative.elect(rolled.value, loser, {"choice": "first"})
	expect.call(not wrong.ok and wrong.errorCode == "initiative_wrong_side",
		"2.3：只有胜者可选先后")
	var elected := DnieperInitiative.elect(rolled.value, str(pending.winner), {"choice": "second"})
	expect.call(elected.ok, elected.get("errorMessage", "胜者可选择后手"))
	if elected.ok:
		expect.call(str(elected.value.cursor.first) == loser \
			and str(elected.value.cursor.phase) == "aircraft-refit",
			"2.3：胜者选后手则由对方先行动")
		expect.call(str(elected.value.initiative.lastFirst) == "soviet",
			"先手记录保留上回合先手")
	var auto := _initiative_state(2)
	auto["initiativeAuto"] = "axis"
	var before := int(auto.rng.drawCount)
	var auto_rolled := DnieperInitiative.roll(auto, "soviet")
	expect.call(auto_rolled.ok and str(auto_rolled.value.initiativePending.winner) == "axis" \
		and str(auto_rolled.value.initiativePending.source) == "event" \
		and int(auto_rolled.value.rng.drawCount) == before,
		"C-16/C-21：自动先手不掷骰")


static func _check_victory(expect: Callable) -> void:
	expect.call(DnieperVictory.result_for(12) == "soviet", "5.0：VP 12 苏军胜")
	expect.call(DnieperVictory.result_for(6) == "axis", "5.0：VP 6 轴心胜")
	expect.call(DnieperVictory.result_for(7) == "draw", "5.0：VP 7–11 平局")
	expect.call(DnieperVictory.sudden_death(16) == "soviet", "5.0b：VP 16 苏军立即胜")
	expect.call(DnieperVictory.sudden_death(-2) == "axis", "5.0b：VP −2 轴心立即胜")
	expect.call(DnieperVictory.sudden_death(15) == "", "5.0b：VP 15 不触发突然死亡")


static func _check_endgame(expect: Callable) -> void:
	var last := _cleanup_state(63, 12)
	var ended := DnieperCombat.apply(last, "axis", {"type": "complete-campaign-cleanup"}, {})
	expect.call(ended.ok and str(ended.value.cursor.phase) == "ended" \
		and str(ended.value.victory.reason) == "turn-63" \
		and str(ended.value.victory.winner) == "soviet",
		"5.0：第 63 回合结束按 VP 判苏军胜")
	var axis := _cleanup_state(63, 6)
	var axis_end := DnieperCombat.apply(axis, "axis", {"type": "complete-campaign-cleanup"}, {})
	expect.call(axis_end.ok and str(axis_end.value.victory.winner) == "axis",
		"5.0：VP 6 轴心胜")
	var draw := _cleanup_state(63, 9)
	var draw_end := DnieperCombat.apply(draw, "axis", {"type": "complete-campaign-cleanup"}, {})
	expect.call(draw_end.ok and str(draw_end.value.victory.winner) == "draw",
		"5.0：7–11 为平局")
	var sudden := _cleanup_state(20, 16)
	var sudden_end := DnieperCombat.apply(sudden, "axis", {"type": "complete-campaign-cleanup"}, {})
	expect.call(sudden_end.ok and str(sudden_end.value.cursor.phase) == "ended" \
		and str(sudden_end.value.victory.reason) == "sudden-death",
		"5.0b：任意时点 VP 达 16 结束")
	var first := _cleanup_state(63, 12)
	first.cursor = {"first": "soviet", "phasing": "soviet", "phase": "cleanup"}
	var midway := DnieperCombat.apply(first, "soviet", {"type": "complete-campaign-cleanup"}, {})
	expect.call(midway.ok and str(midway.value.cursor.phase) == "aircraft-refit",
		"第一玩家清理后仍要交给第二玩家，不能提前终局")
	# 4 月三连 Mud：找出能让地骰落在 Mud（3–6）的种子。
	var seed := 1.0
	for index in range(1, 200):
		var probe := Rng.roll_die(Rng.create_rng_state(float(index)))
		if int(probe.value.value) >= 3:
			seed = float(index)
			break
	var april := {"kind": "campaign", "turn": 58, "totalTurns": 63, "vp": 12,
		"when": {"date": "1944-04-08"},
		"opening": {"first": "soviet", "units": {}, "pieces": [], "dumps": {},
			"weather": {"ground": "dry", "flight": "normal"}},
		"cursor": {"phase": "pre-turn", "segment": "weather", "first": "soviet"},
		"rng": Rng.create_rng_state(seed), "preTurnRolls": [],
		"weatherHistory": {"freezeRun": 0, "thawRun": 0, "aprilMudRun": 2,
			"ice": false, "iceNextTurn": false}}
	var mud := DnieperCampaign.apply(april, "soviet", {"type": "determine-campaign-weather"}, {})
	expect.call(mud.ok and str(mud.value.cursor.phase) == "ended" \
		and str(mud.value.victory.reason) == "april-mud" \
		and str(mud.value.victory.winner) == "soviet",
		"1.8：4 月第三个连续 Mud 立即终局并按 5.0 判胜")


static func _initiative_state(turn: int) -> Dictionary:
	return {"kind": "campaign", "turn": turn, "totalTurns": 63, "vp": 0,
		"opening": {"first": "soviet", "units": {}, "pieces": []},
		"cursor": {"phase": "pre-turn", "segment": "initiative", "first": "soviet"},
		"rng": Rng.create_rng_state(17.0), "preTurnRolls": [],
		"weather": {"ground": "dry", "flight": "normal"}}


static func _cleanup_state(turn: int, vp: int) -> Dictionary:
	return {"kind": "campaign", "turn": turn, "totalTurns": 63, "vp": vp,
		"when": {"date": "1944-04-26"},
		"opening": {"first": "soviet", "units": {}, "pieces": [], "hexControl": {}},
		"cursor": {"first": "soviet", "phasing": "axis", "phase": "cleanup"},
		"weather": {"ground": "dry", "flight": "normal"}, "rng": {}}
