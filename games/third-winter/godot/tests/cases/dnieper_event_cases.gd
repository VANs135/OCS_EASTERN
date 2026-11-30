extends RefCounted

## TTW 1.9 — 随机事件结算：类别 1–5 的首骰与 d66 查表、一次性/前置、可结算原语与事件日志。
## 事件表本体由数据线补入 view.events；这里用合成表验机制。

const Rng := preload("res://scripts/core/rng.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")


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
		expect.call(int(mixed.value.vp) == -1, "1.9：事件可改 VP")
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
