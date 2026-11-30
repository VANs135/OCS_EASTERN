extends RefCounted

## 剧本 01 进击收口 → 清整 → 换手/下一回合的最小闭环（OCS 2.2 H、13.8、12.5b）。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 清整数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record := _record(data)
	record.state.lateTurnSegment = "movement"
	var early := _submit(record, data, "soviet", {"type": "complete-campaign-exploitation"})
	expect.call(not early.ok and early.errorCode == "campaign_exploitation_segment_open",
		"进击还在移动段时不能收口")
	record.state.lateTurnSegment = "ground-combat"
	var wrong := _submit(record, data, "axis", {"type": "complete-campaign-exploitation"})
	expect.call(not wrong.ok and wrong.errorCode == "campaign_exploitation_wrong_side",
		"非行动方不能结束进击")

	var probe := _first_unit(record.state, "soviet")
	record.state.opening.units[probe]["disorganized"] = true
	record.state.opening.units[probe]["fueled"] = true
	var closed := _submit(record, data, "soviet", {"type": "complete-campaign-exploitation"})
	expect.call(closed.ok, closed.get("errorMessage", "进击地面段可收口进清整"))
	if not closed.ok:
		return
	record = closed.value.record
	expect.call(str(record.state.cursor.phase) == "cleanup", "进击收口进入清整")
	expect.call(not record.state.has("lateTurnSegment"), "清整没有回合末环节")
	expect.call(not record.state.has("combatTargets"), "清整前清空攻击记录")
	expect.call(bool(record.state.opening.units[probe].get("disorganized", false)),
		"DG 保留到清整收口才解除")
	var view := DnieperView.project(record, {}, data, "soviet")
	expect.call(str(view.get("phase", "")) == "清整", "轴心视角前显示清整阶段")
	expect.call(_has_action(view, "complete-campaign-cleanup"), "清整给出换手入口")
	var observer := DnieperView.project(record, {}, data, "axis")
	expect.call(not _has_action(observer, "complete-campaign-cleanup"), "非行动方没有清整入口")

	var advanced := _submit(record, data, "soviet", {"type": "complete-campaign-cleanup"})
	expect.call(advanced.ok, advanced.get("errorMessage", "苏军先手后换轴心行动"))
	if not advanced.ok:
		return
	record = advanced.value.record
	expect.call(str(record.state.cursor.phase) == "aircraft-refit", "换手从第二玩家飞机整备开始")
	expect.call(str(record.state.cursor.phasing) == "axis", "苏军先手后轮到轴心")
	expect.call(int(record.state.turn) == 1, "同一回合内不翻回合")
	expect.call(not record.state.opening.units[probe].has("fueled"), "清整清掉本方油料标记")
	expect.call(not record.state.opening.units[probe].has("disorganized"), "清整解除本方 DG")

	var date_before := str(record.state.get("when", {}).get("date", ""))
	record.state.cursor = {"first": "soviet", "phasing": "axis", "phase": "cleanup"}
	var next_turn := _submit(record, data, "axis", {"type": "complete-campaign-cleanup"})
	expect.call(next_turn.ok, next_turn.get("errorMessage", "轴心后手收口进下一回合"))
	if next_turn.ok:
		record = next_turn.value.record
		expect.call(int(record.state.turn) == 2, "轴心后手收口翻到第 2 回合")
		expect.call(str(record.state.cursor.phasing) == "soviet", "新回合仍由苏军先手")
		expect.call(str(record.state.cursor.phase) == "pre-turn"
			and str(record.state.cursor.segment) == "weather", "新回合从天气判定开始")
		expect.call(str(record.state.get("when", {}).get("date", "")) != date_before,
			"新游戏回合推进日期")
		expect.call(not record.state.has("weather"), "新回合作废上一回合天气")
	_check_poltava_vp(expect, data)


static func _check_poltava_vp(expect: Callable, data: Dictionary) -> void:
	var created := DnieperCampaign.create_record(data.opening, 9.0, data.campaign)
	var record: Dictionary = created.value
	var state: Dictionary = record.state
	state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "cleanup"}
	state.turn = 4
	state.when.date = "1943-10-05"
	state.opening.units["test:poltava"] = {"side": "axis", "combat": true, "hex": "B41.6"}
	var action := {"type": "complete-campaign-cleanup"}
	var done := _submit(record, data, "soviet", action)
	expect.call(done.ok, done.get("errorMessage", "苏军清整结算波尔塔瓦"))
	if not done.ok:
		return
	var after: Dictionary = done.value.record.state
	var vp: Dictionary = after.campaign.vp
	expect.call(vp.sources.size() == 14 and vp.score == -1 and vp.ledger.size() == 1
		and vp.ledger[0].source == "occupation_timed", "VP 账本读取来源并记波尔塔瓦 −1")
	after.cursor = {"first": "soviet", "phasing": "soviet", "phase": "cleanup"}
	var repeat := _submit(done.value.record, data, "soviet", action)
	expect.call(repeat.ok and repeat.value.record.state.campaign.vp.score == -1,
		"单次来源重复进入窗口也只记一次")
	state.campaign.vp.score = -1
	var sudden := _submit(record, data, "soviet", action)
	expect.call(sudden.ok and sudden.value.record.state.victory.winner == "axis"
		and sudden.value.record.state.victory.vp == -2,
		"清整记分触发立即突然死亡")


static func _record(data: Dictionary) -> Dictionary:
	var created := DnieperCampaign.create_record(data.opening, 9.0)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "exploitation"}
	record.state.lateTurnSegment = "ground-combat"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	return record


static func _first_unit(state: Dictionary, side: String) -> String:
	for id: String in state.opening.units:
		if str(state.opening.units[id].get("hex", "")) != "" \
				and str(state.opening.units[id].get("side", "")) == side:
			return id
	return ""


static func _submit(record: Dictionary, data: Dictionary, seat: String, action: Dictionary) -> Dictionary:
	return DnieperCampaign.submit(record, seat, {"id": "late-%d-%s" % [int(record.revision), str(action.type)],
		"expectedRevision": int(record.revision), "action": action}, data)


static func _find_axis_move(state: Dictionary, data: Dictionary) -> Dictionary:
	var neighbors: Dictionary = data.view.get("mapGraph", {}).get("neighbors", {})
	for id: String in state.opening.units:
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != "axis" or str(unit.get("hex", "")) == "" \
				or unit.get("combat") != true or not (str(unit.get("kind", "")) in ["land", "hq"]):
			continue
		for raw: Variant in neighbors.get(str(unit.hex), []):
			var to := str(raw)
			if DnieperMovement.check(state, "axis", id, [to], data).ok:
				return {"unitId": id, "hex": to}
	return {}


static func _has_action(view: Dictionary, kind: String) -> bool:
	for row: Dictionary in view.get("actions", []):
		for action: Dictionary in row.get("actions", []):
			if str(action.get("type", "")) == kind:
				return true
	return false
