extends RefCounted

## 剧本 01 常规增援日程的原生验收：672 条真实增援令、首回合到达格 oracle、
## 日程关闭与补给点落格。对照 tests/scenario-01-reinforcement-supply.test.mjs。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperReinforcement := preload("res://works/third-winter/rules/dnieper_reinforcement.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 增援数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_schedule(expect, data)
	_check_axis_window(expect, data)


static func _check_schedule(expect: Callable, data: Dictionary) -> void:
	var view: Dictionary = data.view.get("reinforcement", {})
	expect.call(int(view.get("groups", 0)) == 274, "274 组真实增援令")
	var total := 0
	for turn: String in view.get("schedule", {}):
		var window: Dictionary = view.schedule[turn]
		total += (window.get("axis", []) as Array).size() + (window.get("soviet", []) as Array).size()
	expect.call(total == 672, "672 条增援令全部入包")
	expect.call((view.get("bindings", {}) as Dictionary).size() == 653, "653 条已分类订单逐条绑定")
	expect.call(int(view.get("counts", {}).get("1", {}).get("axis", 0)) == 3
		and int(view.get("counts", {}).get("1", {}).get("soviet", 0)) == 1,
		"首回合轴心 3 令、苏军 1 令")
	expect.call(DnieperReinforcement.due(data, 1, "soviet").size() == 1, "取当窗只返回本回合本方")
	expect.call(DnieperReinforcement.due(data, 999, "soviet").is_empty(), "越界回合无令")


static func _check_axis_window(expect: Callable, data: Dictionary) -> void:
	var record := _axis_record(data)
	var progress := DnieperReinforcement.progress(record.state, data, "axis")
	expect.call(progress.size() == 3, "首回合轴心日程有三条待办")
	var by_id := {}
	for entry: Dictionary in progress:
		by_id[str(entry.id)] = entry
	var first: Dictionary = by_id.get("campaign-reinforcement:1:1", {})
	var second: Dictionary = by_id.get("campaign-reinforcement:1:2", {})
	var supply: Dictionary = by_id.get("campaign-reinforcement:2:1", {})
	expect.call(str(first.get("status", "")) == "ready" and str(second.get("status", "")) == "ready",
		"2.Pz 师与 II-3 营可到达")
	expect.call(str(supply.get("status", "")) == "ready" and int(supply.get("supply", 0)) == 4,
		"4 SP 补给点可落格")
	var oracle: Dictionary = data.view.reinforcement.firstTurn.candidates.axis
	expect.call(_candidate_keys(first) == oracle.get("campaign-reinforcement:1:1", []),
		"2.Pz 师到达格与 TS oracle 一致")
	expect.call(_candidate_keys(second) == oracle.get("campaign-reinforcement:1:2", []),
		"II-3 营到达格与 TS oracle 一致")
	expect.call(_candidate_keys(first).size() == 4 and not _candidate_keys(first).has("B14.5"),
		"B14.5 不可卸载，不能作集团军到达格")

	var before := record.duplicate(true)
	var wrong: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "wrong-side", "expectedRevision": record.revision,
			"action": {"type": "execute-scheduled-reinforcement",
				"orderId": "campaign-reinforcement:1:1",
				"placements": [{"counterId": "campaign-reinforcement:1:1", "hex": "D25.19"}]}}, data)
	expect.call(not wrong.ok and str(wrong.get("errorCode", "")) == "campaign_reinforcement_wrong_side",
		"非行动方不能执行增援")
	expect.call(record == before, "拒绝的增援命令不改盘面与修订")

	var bad: Dictionary = DnieperCampaign.submit(record, "axis",
		{"id": "bad-hex", "expectedRevision": record.revision,
			"action": {"type": "execute-scheduled-reinforcement",
				"orderId": "campaign-reinforcement:1:1",
				"placements": [{"counterId": "campaign-reinforcement:1:1", "hex": "B14.5"}]}}, data)
	expect.call(not bad.ok and str(bad.get("errorCode", "")) == "campaign_reinforcement_bad_placement",
		"不可卸载格拒绝到达")
	expect.call(record == before, "非法到达格不改盘面")

	var closed_early: Dictionary = DnieperCampaign.submit(record, "axis",
		{"id": "close-early", "expectedRevision": record.revision,
			"action": {"type": "complete-scheduled-reinforcements"}}, data)
	expect.call(not closed_early.ok
		and str(closed_early.get("errorCode", "")) == "campaign_reinforcement_outstanding",
		"未结算完不能关闭日程")

	record = _execute(expect, record, data, "campaign-reinforcement:1:1", "D25.19")
	record = _execute(expect, record, data, "campaign-reinforcement:1:2", "D25.19")
	expect.call(record.state.opening.units.has("campaign-reinforcement:1:1")
		and str(record.state.opening.units["campaign-reinforcement:1:1"].hex) == "D25.19",
		"2.Pz 师落到 D25.19")
	expect.call(record.state.opening.units.has("campaign-reinforcement:1:2"),
		"II-3 营生成同名算子")
	var ii3: Dictionary = record.state.opening.units.get("campaign-reinforcement:1:2", {})
	expect.call(int(ii3.get("strength", 0)) == 6 and int(ii3.get("actionRating", 0)) == 5
		and ii3.get("attackCapable") == true and str(ii3.get("combatClass", "")) == "armor"
		and str(ii3.get("mobility", "")) == "track" and int(ii3.get("allowance", 0)) == 7,
		"到达算子继承印刷战斗/移动面")

	var supply_before := int(record.state.supplyDumps.axis.get("D25.19", 0))
	var supplied: Dictionary = DnieperCampaign.submit(record, "axis",
		{"id": "supply-point", "expectedRevision": record.revision,
			"action": {"type": "execute-scheduled-reinforcement",
				"orderId": "campaign-reinforcement:2:1", "hex": "D25.19"}}, data)
	expect.call(supplied.ok, supplied.get("errorMessage", "4 SP 补给点可落格"))
	if not supplied.ok:
		return
	record = supplied.value.record
	expect.call(int(record.state.supplyDumps.axis.get("D25.19", 0)) == supply_before + 16,
		"4 SP = 16T 记入 D25.19")
	expect.call(int(record.state.opening.dumps["supply:axis:D25.19"].tokens) == supply_before + 16,
		"地图补给堆同步 16T")

	var done: Array = DnieperReinforcement.progress(record.state, data, "axis")
	expect.call(DnieperReinforcement.outstanding(done).is_empty(), "三条日程全部结算")
	var closed: Dictionary = DnieperCampaign.submit(record, "axis",
		{"id": "close", "expectedRevision": record.revision,
			"action": {"type": "complete-scheduled-reinforcements"}}, data)
	expect.call(closed.ok, closed.get("errorMessage", "日程可以关闭"))
	if not closed.ok:
		return
	expect.call(closed.value.record.state.reinforcement.window.segment == "supply",
		"关闭日程进入补给段")


static func _axis_record(data: Dictionary) -> Dictionary:
	var created := DnieperCampaign.create_record(data.opening, 2.0)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "axis", "phasing": "axis", "phase": "reinforcement"}
	record.state.reinforcement = {"stage": "ordinary",
		"window": {"settledOrders": [], "segment": "scheduled", "rolls": []}}
	return record


static func _execute(expect: Callable, record: Dictionary, data: Dictionary, order_id: String,
		hex: String) -> Dictionary:
	var bound: Array = data.view.reinforcement.bindings.get(order_id, [])
	var placements := []
	for counter_id: String in bound:
		placements.append({"counterId": counter_id, "hex": hex})
	var outcome: Dictionary = DnieperCampaign.submit(record, "axis",
		{"id": "arrive:%s:%d" % [order_id, record.revision], "expectedRevision": record.revision,
			"action": {"type": "execute-scheduled-reinforcement", "orderId": order_id,
				"placements": placements}}, data)
	expect.call(outcome.ok, outcome.get("errorMessage", "增援令可执行：%s" % order_id))
	return outcome.value.record if outcome.ok else record


static func _candidate_keys(entry: Dictionary) -> Array:
	var keys := []
	for hex: String in entry.get("candidates", {}):
		keys.append(hex)
	keys.sort()
	return keys
