extends RefCounted

## 剧本 01 重建/合并段收口：未花 PAX/Ally 入账、关闭增援并进入移动突破段。
## 实际重建/合并候选仍待损失与 dead pile 模型；本用例只覆盖空盘收口。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 重建段数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record := _record(data, "soviet")
	var banked: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "rebuild-close", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-rebuilds"}}, data)
	expect.call(banked.ok, banked.get("errorMessage", "重建段可关闭"))
	if not banked.ok:
		return
	record = banked.value.record
	expect.call(record.state.reinforcement.stage == "closing", "关闭重建后进入增援收尾")
	expect.call(int(record.state.replacementHoldings.soviet.pax) == 2
		and int(record.state.replacementHoldings.soviet.ally) == 1,
		"未花 2 PAX / 1 Ally 入账")
	expect.call(int(record.state.replacementHoldings.axis.pax) == 0, "不污染对方持有")

	var moved: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "reinforcement-finish", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-reinforcement"}}, data)
	expect.call(moved.ok, moved.get("errorMessage", "增援收尾可关闭"))
	if not moved.ok:
		return
	record = moved.value.record
	expect.call(record.state.cursor.phase == "movement"
		and record.state.cursor.phasing == "soviet"
		and record.state.movementSegment == "breakout",
		"进入苏军移动突破段")
	var view := DnieperView.project(record, {}, data, "soviet")
	expect.call(str(view.get("phase", "")).contains("移动 · 突破"), "视图标签显示移动突破")
	var actions: Array = view.get("actions", [])
	expect.call(actions.size() == 1 and str(actions[0].actions[0].type) == "complete-campaign-breakout",
		"突破段给结束突破入口")
	expect.call((view.get("roster", []) as Array).size() > 0, "移动名册已投影")


static func _record(data: Dictionary, side: String) -> Dictionary:
	var created := DnieperCampaign.create_record(data.opening, 9.0)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": side, "phase": "reinforcement"}
	record.state.reinforcement = {"stage": "ordinary",
		"window": {"settledOrders": [], "segment": "rebuild-consolidate",
			"replacementAward": {"pax": 2, "eq": [4], "air": 1, "ally": 1, "special": true},
			"specialReplacements": ["hq"], "rolls": []}}
	return record
