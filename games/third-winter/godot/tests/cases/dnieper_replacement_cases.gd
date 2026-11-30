extends RefCounted

## 剧本 01 补员段验收：TTW 1.7a 主补员表、1.7b 特殊补员表与段推进。
## 对照 src/match/campaign-replacement-rolls.ts 与 scenario-01 补员流程测试。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const Tables := preload("res://works/third-winter/rules/campaign_replacement_tables.gd")
const ReplacementBank := preload("res://works/third-winter/rules/dnieper_replacement_bank.gd")
const Reinforcement := preload("res://works/third-winter/rules/dnieper_reinforcement.gd")
const Rng := preload("res://scripts/core/rng.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 补员段数据包可读"))
	if not bundle.ok:
		return
	_check_tables(expect)
	_check_axis_special(expect, bundle.value)
	_check_axis_plain(expect, bundle.value)
	_check_soviet_special(expect, bundle.value)
	_check_scheduled(expect, bundle.value)


static func _check_tables(expect: Callable) -> void:
	expect.call(Tables.replacements("axis", 4) == {"pax": 0, "eq": [], "air": 0, "ally": 0, "special": false},
		"轴心 2–4 无补员")
	expect.call(Tables.replacements("axis", 8) == {"pax": 1, "eq": [5], "air": 1, "ally": 0, "special": true},
		"轴心 8：1 PAX / Eq5 / 1 Air / 特殊")
	expect.call(Tables.replacements("soviet", 11) == {"pax": 3, "eq": [4, 4, 5], "air": 2, "ally": 0, "special": true},
		"苏军 11：3 PAX / Eq4,4,5 / 2 Air / 特殊")
	expect.call(Tables.special("axis", 2) == ["flak", "tiger"], "轴心特殊 2：Flak + Tiger")
	expect.call(Tables.special("soviet", 4) == ["hq"], "苏军特殊 4：HQ")


static func _check_axis_special(expect: Callable, data: Dictionary) -> void:
	var record := _record(data, "axis", 4.0)
	var rolled: Dictionary = DnieperCampaign.submit(record, "axis",
		{"id": "replacement-roll", "expectedRevision": record.revision,
			"action": {"type": "roll-campaign-replacements"}}, data)
	expect.call(rolled.ok, rolled.get("errorMessage", "轴心补员表可掷"))
	if not rolled.ok:
		return
	record = rolled.value.record
	var window: Dictionary = record.state.reinforcement.window
	expect.call(int(window.replacementAward.pax) == 1 and window.replacementAward.eq == [5]
		and int(window.replacementAward.air) == 1 and bool(window.replacementAward.special),
		"seed 4 轴心主补员奖励")
	expect.call(window.segment == "variable-replacements", "开特殊补员时留在补员段")
	expect.call(int(record.state.rng.drawCount) == 2, "主补员表消耗两骰")

	var special: Dictionary = DnieperCampaign.submit(record, "axis",
		{"id": "special-roll", "expectedRevision": record.revision,
			"action": {"type": "roll-campaign-special-replacement"}}, data)
	expect.call(special.ok, special.get("errorMessage", "轴心特殊补员可掷"))
	if not special.ok:
		return
	record = special.value.record
	window = record.state.reinforcement.window
	expect.call(window.specialReplacements == ["flak", "tiger"], "seed 4 特殊骰 2")
	expect.call(window.segment == "rebuild-consolidate", "特殊补员后进入重建段")
	expect.call(int(record.state.rng.drawCount) == 3, "特殊补员只消耗一骰")
	var repeat: Dictionary = DnieperCampaign.submit(record, "axis",
		{"id": "special-repeat", "expectedRevision": record.revision,
			"action": {"type": "roll-campaign-special-replacement"}}, data)
	expect.call(not repeat.ok, "重建段不能再掷特殊补员")


static func _check_axis_plain(expect: Callable, data: Dictionary) -> void:
	var record := _record(data, "axis", 5.0)
	var rolled: Dictionary = DnieperCampaign.submit(record, "axis",
		{"id": "replacement-low", "expectedRevision": record.revision,
			"action": {"type": "roll-campaign-replacements"}}, data)
	expect.call(rolled.ok, rolled.get("errorMessage", "低骰补员表可掷"))
	if not rolled.ok:
		return
	record = rolled.value.record
	var window: Dictionary = record.state.reinforcement.window
	expect.call(int(window.replacementAward.pax) == 0 and not bool(window.replacementAward.special),
		"seed 5 轴心 2–4 行无补员")
	expect.call(window.segment == "rebuild-consolidate", "无特殊补员直接进入重建段")
	expect.call(int(record.state.rng.drawCount) == 2, "低骰仍消耗两骰")


static func _check_soviet_special(expect: Callable, data: Dictionary) -> void:
	var record := _record(data, "soviet", 8.0)
	var rolled: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "replacement-soviet", "expectedRevision": record.revision,
			"action": {"type": "roll-campaign-replacements"}}, data)
	expect.call(rolled.ok, rolled.get("errorMessage", "苏军补员表可掷"))
	if not rolled.ok:
		return
	record = rolled.value.record
	var award: Dictionary = record.state.reinforcement.window.replacementAward
	expect.call(int(award.pax) == 2 and award.eq == [3, 3, 4] and int(award.air) == 2,
		"seed 8 苏军主补员奖励")
	var special: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "special-soviet", "expectedRevision": record.revision,
			"action": {"type": "roll-campaign-special-replacement"}}, data)
	expect.call(special.ok, special.get("errorMessage", "苏军特殊补员可掷"))
	if not special.ok:
		return
	expect.call(special.value.record.state.reinforcement.window.specialReplacements == ["artillery"],
		"seed 8 苏军特殊骰 2：炮兵")


static func _record(data: Dictionary, side: String, seed: float) -> Dictionary:
	var created := DnieperCampaign.create_record(data.opening, seed)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": side, "phase": "reinforcement"}
	record.state.reinforcement = {"stage": "ordinary",
		"window": {"settledOrders": [], "segment": "variable-replacements",
			"replacementAward": null, "specialReplacements": [], "rolls": []}}
	return record


static func _check_scheduled(expect: Callable, data: Dictionary) -> void:
	for turn: int in [4, 57]:
		var record := _record(data, "axis", 4.0)
		var initial_rng: Dictionary = record.state.rng
		var window: Dictionary = record.state.reinforcement.window
		record.state.turn = turn
		window.segment = "scheduled"
		for order: Dictionary in Reinforcement.due(data, turn, "axis"):
			window.settledOrders.append(order.id)
		ReplacementBank.credit(record.state, "axis", {"eq": [4], "air": 2})
		var command := {"id": "schedule-close", "expectedRevision": 0,
			"action": {"type": "complete-scheduled-reinforcements"}}
		var done := DnieperCampaign.submit(record, "axis", command, data)
		expect.call(done.ok, done.get("errorMessage", "日程补员到账"))
		if not done.ok:
			continue
		record = done.value.record
		var expected: Array = [4, 4, 5] if turn == 4 else [4]
		if turn == 57:
			var expected_draw := Rng.roll_dice(initial_rng, 1)
			for _index in range(int(expected_draw.value.value.total) - 1):
				expected.append(5)
		var balance := ReplacementBank.available(record.state, "axis")
		expect.call(balance.eq == expected and balance.air == 2,
			"回合 %d 日程 Eq 叠加已有的事件奖励" % turn)
		expect.call(int(record.state.rng.drawCount) == (1 if turn == 57 else 0),
			"回合 %d 日程骰数正确" % turn)
		var retry := DnieperCampaign.submit(record, "axis", command, data)
		expect.call(retry.ok and retry.value.duplicate and retry.value.record == record,
			"重试增援日程关闭不重复奖励或掷骰")
		record.state.reinforcement.window.segment = "variable-replacements"
		var roll := DnieperCampaign.submit(record, "axis",
			{"id": "main", "expectedRevision": 1, "action": {"type": "roll-campaign-replacements"}}, data)
		expect.call(roll.ok, roll.get("errorMessage", "主表可以在日程奖励后结算"))
		if roll.ok:
			var after: Dictionary = roll.value.record.state
			var award: Dictionary = after.reinforcement.window.replacementAward
			expected.append_array(award.eq)
			expected.sort()
			var total := ReplacementBank.available(after, "axis")
			expect.call(total.eq == expected and total.air == 2 + int(award.air),
				"主表奖励加到既有点数行")
