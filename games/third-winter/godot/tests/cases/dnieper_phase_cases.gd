extends RefCounted

## 剧本 01 移动阶段收口：先结束普通移动段进入 barrage，再关闭整个移动阶段并
## 按 playerPhases 推进到补给阶段。01 的补给规则尚未接通，必须显式拒绝。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 阶段数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record := _record(data)
	var early: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "phase-early", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-movement-phase"}}, data)
	expect.call(not early.ok and early.errorCode == "movement_barrage_open",
		"普通移动段未结束前不能关闭移动阶段")
	var closed: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "segment-close", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-ground-movement"}}, data)
	expect.call(closed.ok, closed.get("errorMessage", "普通移动段可结束"))
	if not closed.ok:
		return
	record = closed.value.record
	expect.call(str(record.state.movementSegment) == "barrage", "结束移动段后进入 barrage")

	var wrong: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "phase-wrong-side", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-movement-phase"}}, data)
	expect.call(wrong.ok, wrong.get("errorMessage", "本方可以关闭移动阶段"))
	if not wrong.ok:
		return
	record = wrong.value.record
	expect.call(str(record.state.cursor.phase) == "supply", "关闭移动阶段后进入补给阶段")
	expect.call(record.state.cursor.phasing == "soviet", "阶段推进保持当前行动方")
	expect.call(not record.state.has("movementSegment"), "关闭移动阶段后清空 movementSegment")

	var supply: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "supply-open", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-supply"}}, data)
	expect.call(not supply.ok and supply.errorCode == "campaign_supply_recovery_open",
		"补给阶段先要求结算内部补给恢复")

	var barrage_view := DnieperView.project(_record_at(data, "barrage"), {}, data, "soviet")
	var movement_view := DnieperView.project(_record(data), {}, data, "soviet")
	expect.call(_has_action(barrage_view, "complete-campaign-movement-phase"),
		"barrage 段侧栏给出结束移动阶段")
	expect.call(not _has_action(movement_view, "complete-campaign-movement-phase"),
		"普通移动段侧栏不给结束移动阶段")
	expect.call(_has_action(movement_view, "complete-campaign-ground-movement"),
		"普通移动段侧栏给出结束移动段")

	var axis: Dictionary = DnieperMovement.apply(_record_at(data, "barrage").state, "axis",
		{"type": "complete-campaign-movement-phase"}, data)
	expect.call(not axis.ok and axis.errorCode == "movement_wrong_side", "非行动方不能关闭移动阶段")


static func _record(data: Dictionary) -> Dictionary:
	return _record_at(data, "movement")


static func _record_at(data: Dictionary, segment: String) -> Dictionary:
	var created := DnieperCampaign.create_record(data.opening, 9.0)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	record.state.movementSegment = segment
	record.state.weather = {"ground": "dry", "flight": "normal"}
	return record


static func _has_action(view: Dictionary, kind: String) -> bool:
	for row: Dictionary in view.get("actions", []):
		for action: Dictionary in row.get("actions", []):
			if str(action.get("type", "")) == kind:
				return true
	return false
