extends RefCounted

## TTW 1.9 — 随机事件结算：类别 1–5 的首骰与 d66 查表、一次性/前置、可结算原语与事件日志。
## 事件表本体由数据线补入 view.events；这里用合成表验机制。

const Rng := preload("res://scripts/core/rng.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const ReplacementBank := preload("res://works/third-winter/rules/dnieper_replacement_bank.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var data := _events({"16": {"id": "C-16", "effects": [
		{"kind": "autoInitiative", "side": "lastFirst", "when": "this"}]}})
	var resolved := DnieperCampaign.apply(_event_state(2), "soviet",
		{"type": "resolve-campaign-event"}, data)
	expect.call(resolved.ok, resolved.get("errorMessage", "随机事件可结算"))
	if not resolved.ok:
		return
	expect.call(str(resolved.value.cursor.segment) == "initiative", "1.9：结算后进入先手段")
	expect.call(str(resolved.value.get("initiativeAuto", "")) == "soviet",
		"C-16：上回合先手本回合自动赢得先手")
	expect.call((resolved.value.eventLog as Array).size() == 1
		and str(resolved.value.eventLog[0].outcome) == "settled" \
		and str(resolved.value.eventLog[0].id) == "C-16", "1.9：事件写入日志")
	var turn1 := _event_state(1)
	var first := DnieperCampaign.apply(turn1, "soviet", {"type": "resolve-campaign-event"}, data)
	expect.call(first.ok and str(first.value.cursor.phase) == "aircraft-refit",
		"1.9：第 1 回合结算后直接进飞机整备")
	var once_data := _events({"23": {"id": "C-23", "once": true, "effects": [
		{"kind": "eventFlag", "flag": "fw190"}]}})
	var once := DnieperCampaign.apply(_event_state(2, 23), "soviet",
		{"type": "resolve-campaign-event"}, once_data)
	expect.call(once.ok and once.value.eventFlags.get("fw190", 0) == 2,
		"1.9：一次性事件可落标记")
	if once.ok:
		var replay: Dictionary = once.value.duplicate(true)
		replay.cursor = {"phase": "pre-turn", "segment": "random-event", "first": "soviet",
			"event": {"table": "common", "code": 23}}
		var again := DnieperCampaign.apply(replay, "soviet",
			{"type": "resolve-campaign-event"}, once_data)
		expect.call(again.ok and str(again.value.eventLog.back().outcome) == "already-used",
			"1.9：一次性事件不能重复结算")
	var gated := _events({"16": {"id": "C-16", "fromTurn": 5, "effects": [
		{"kind": "autoInitiative", "side": "lastFirst"}]}})
	var blocked := DnieperCampaign.apply(_event_state(2), "soviet",
		{"type": "resolve-campaign-event"}, gated)
	expect.call(blocked.ok and str(blocked.value.eventLog.back().outcome) == "precondition-turn"
		and not blocked.value.has("initiativeAuto"), "1.9：前置不满足时不结算效果")
	var supply_data := _events({"44": {"id": "C-44", "effects": [
		{"kind": "supply", "side": "axis", "hex": "x0", "tokens": 2},
		{"kind": "vp", "delta": -1},
		{"kind": "kgReaction", "delta": 1},
		{"kind": "trainbusting", "hex": "x1"}]}})
	var mixed := DnieperCampaign.apply(_event_state(2, 44), "soviet",
		{"type": "resolve-campaign-event"}, supply_data)
	expect.call(mixed.ok, mixed.get("errorMessage", "多效果事件可结算"))
	if mixed.ok:
		expect.call(int(mixed.value.supplyDumps.axis.get("x0", 0)) == 2,
			"1.9：事件可加补给")
		var vp: Dictionary = mixed.value.campaign.vp
		expect.call(int(vp.score) == -1 and vp.ledger.back().reference == "C-44",
			"1.9：事件的 VP 增减和来源入账")
		expect.call(int(mixed.value.kgReactionModifier) == 1,
			"C-63-64：事件可给 KG 反应配额 +1")
		expect.call((mixed.value.eventLog.back().pending as Array).size() == 1,
			"1.9：暂不能结算的效果原语记入 pending")
	var missing := DnieperCampaign.apply(_event_state(2), "soviet",
		{"type": "resolve-campaign-event"}, {"view": {}})
	expect.call(missing.ok and str(missing.value.eventLog.back().outcome) == "event-table-unavailable" \
		and str(missing.value.cursor.segment) == "initiative", "1.9：缺事件表时记日志并继续")
	var sudden_data := _events({"43": {"id": "R-43", "effects": [{"kind": "vp", "delta": 16}]}})
	var sudden := DnieperCampaign.apply(_event_state(2, 43), "soviet",
		{"type": "resolve-campaign-event"}, sudden_data)
	expect.call(sudden.ok and str(sudden.value.cursor.phase) == "ended" \
		and str(sudden.value.victory.winner) == "soviet"
		and str(sudden.value.victory.reason) == "sudden-death",
		"5.0b：VP 达 16 立即苏军胜利")
	_check_printed_replacements(expect)


static func _check_printed_replacements(expect: Callable) -> void:
	var bundle := ScorpionData.read_for("../../../dist/godot/01-opening-data.json", "01-dnepr-battles")
	expect.call(bundle.ok, bundle.get("errorMessage", "读取印刷事件表"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_printed_rows(expect, data)
	var cases := [
		["common", 11, "axis", {"pax": 0, "ally": 0, "air": 2, "eq": []}],
		["common", 26, "soviet", {"pax": 0, "ally": 0, "air": 2, "eq": []}],
		["common", 35, "soviet", {"pax": 0, "ally": 0, "air": 0, "eq": []}],
		["rare", 13, "axis", {"pax": 5, "ally": 3, "air": 0, "eq": []}],
		["rare", 15, "axis", {"pax": 8, "ally": 0, "air": 1, "eq": []}],
		["rare", 24, "axis", {"pax": 0, "ally": 0, "air": 0, "eq": [4, 4, 5, 5]}],
		["rare", 51, "soviet", {"pax": 0, "ally": 0, "air": 0, "eq": [4, 5]}],
	]
	for entry: Array in cases:
		var state := _event_state(2, entry[1])
		state.cursor.event.table = entry[0]
		var settled := DnieperCampaign.apply(state, "soviet", {"type": "resolve-campaign-event"}, data)
		expect.call(settled.ok and ReplacementBank.available(settled.value, entry[2]) == entry[3],
			"印刷事件 %s:%d 奖励正确入账" % [entry[0], entry[1]])
		if settled.ok and entry[0] == "common" and entry[1] == 35:
			expect.call(settled.value.campaign.events.pending[0].effect.ref == "Sov B-25",
				"C-35 记录算子到达义务，独立于 Air 点数")
	var surrendered := _event_state(45, 14)
	surrendered.cursor.event.table = "rare"
	surrendered["rumaniaSurrendered"] = true
	var settled := DnieperCampaign.apply(surrendered, "soviet", {"type": "resolve-campaign-event"}, data)
	expect.call(settled.ok and ReplacementBank.available(settled.value, "axis").pax == 5
		and ReplacementBank.available(settled.value, "axis").ally == 0,
		"罗马尼亚投降后 R-13/14 仍发德国 Pax")


static func _check_printed_rows(expect: Callable, data: Dictionary) -> void:
	var tables: Dictionary = data.campaign.events.table
	var total := 0
	for table: String in ["common", "rare"]:
		for row: Dictionary in tables[table]:
			var state := _event_state(50, int(row.codes[0]))
			state.when.date = "1944-03-12"
			state.cursor.event.table = table
			var settled := DnieperCampaign.apply(state, "soviet", {"type": "resolve-campaign-event"}, data)
			var logged: Dictionary = settled.value.eventLog.back() if settled.ok else {}
			expect.call(logged.get("id") == row.id and str(logged.get("outcome")) in
				["settled", "pending", "partially-settled"], "印刷事件 %s 有明确结算状态" % row.id)
			total += 1
	expect.call(total == 46, "普通与稀有表的 46 条事件均经结算入口")


static func _events(rows: Dictionary) -> Dictionary:
	return {"view": {"events": {"common": rows, "rare": {}}}}


static func _event_state(turn: int, code := 16) -> Dictionary:
	return {"kind": "campaign", "turn": turn, "when": {"date": "1943-10-01"}, "vp": 0,
		"totalTurns": 63,
		"opening": {"first": "soviet", "units": {}, "pieces": [], "hexControl": {},
			"weather": {"ground": "dry", "flight": "normal"}},
		"cursor": {"phase": "pre-turn", "segment": "random-event", "first": "soviet",
			"event": {"table": "common", "code": code}},
		"weather": {"ground": "dry", "flight": "normal"},
		"rng": Rng.create_rng_state(3.0), "preTurnRolls": [],
		"supplyDumps": {"soviet": {}, "axis": {}}}
