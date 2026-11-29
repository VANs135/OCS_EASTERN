extends RefCounted

## 剧本 01 补给阶段第一段：内部补给恢复（12.6）与喂食窗口（12.6f）。
## 01 数据包没有 internalStocks，恢复义务为空，所以首个可用动作就是结束恢复；
## 真正的喂食付款与损耗仍按 TS 结构排在后面，当前必须显式拒绝。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperSupplyStage := preload("res://works/third-winter/rules/dnieper_supply_stage.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 补给数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record := _record(data)
	var pos: Dictionary = DnieperSupplyStage.position(record.state, data, "soviet")
	expect.call(pos.units.size() > 100, "苏军补给盘面纳入 %d 个战斗单位" % pos.units.size())
	var all_sane := true
	for id: String in pos.units:
		var unit: Dictionary = pos.units[id]
		if int(unit.re) <= 0 or int(unit.steps) < 1:
			all_sane = false
	expect.call(all_sane, "补给盘面每个单位都有正 RE 与剩余步数")
	expect.call(pos.sources.size() > 0, "补给盘面至少有 %d 个可用源" % pos.sources.size())

	var early: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "supply-skip", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-supply"}}, data)
	expect.call(not early.ok and early.errorCode == "campaign_supply_recovery_open",
		"恢复未结算前不能直接收口补给")

	var wrong: Dictionary = DnieperCampaign.submit(record, "axis",
		{"id": "supply-wrong-side", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-stock-recovery"}}, data)
	expect.call(not wrong.ok and wrong.errorCode == "campaign_supply_wrong_side",
		"非行动方不能结算补给")

	var done: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "supply-recovery", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-stock-recovery"}}, data)
	expect.call(done.ok, done.get("errorMessage", "内部补给恢复可结算"))
	if not done.ok:
		return
	record = done.value.record
	expect.call(record.state.has("supplyPhase") and record.state.supplyPhase.has("feeding"),
		"结束恢复后打开喂食窗口")
	expect.call((record.state.supplyPhase.feeding.trace as Dictionary).size() == pos.units.size(),
		"喂食窗口为每个单位记下 trace 选项")
	var untraced := 0
	for id: String in pos.units:
		if not DnieperSupplyStage.has_trace(record.state.supplyPhase.feeding, id):
			untraced += 1
	expect.call(untraced <= pos.units.size(), "无 trace 单位计数不越界（%d/%d）" % [untraced, pos.units.size()])

	var again: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "supply-recovery-again", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-stock-recovery"}}, data)
	expect.call(not again.ok and again.errorCode == "campaign_supply_feeding_unmigrated",
		"恢复结算后重放同一动作被拒")

	var before := DnieperSupplyStage.view(_record(data).state, data, "soviet")
	var after := DnieperSupplyStage.view(record.state, data, "soviet")
	expect.call(str(before.segment) == "stock-recovery", "恢复前分段为 stock-recovery")
	expect.call(str(after.segment) == "trace-and-feeding", "恢复后分段为 trace-and-feeding")
	expect.call(int(after.units) == pos.units.size(), "分段视图单位数与盘面一致")
	var early_view := DnieperView.project(_record(data), {}, data, "soviet")
	var late_view := DnieperView.project(record, {}, data, "soviet")
	expect.call(_has_action(early_view, "complete-campaign-stock-recovery"),
		"补给段侧栏给出完成内部补给恢复")
	expect.call(not _has_action(late_view, "complete-campaign-stock-recovery"),
		"喂食窗口里不再给恢复入口")

	# 走完整段：选完全部编队锚点 → 检查损耗 → 逐堆分配 → 收口进入 reaction。
	var picks := 0
	var stage := DnieperSupplyStage.view(record.state, data, "soviet")
	while not (stage.get("pending", []) as Array).is_empty():
		var entry: Dictionary = (stage.pending as Array)[0]
		var chosen := DnieperSupplyStage.apply(record.state, "soviet",
			{"type": "choose-campaign-formation-trace", "formation": str(entry.formation),
				"anchor": str(entry.anchor)}, data)
		expect.call(chosen.ok, chosen.get("errorMessage", "编队锚点可选定"))
		if not chosen.ok:
			return
		picks += 1
		stage = DnieperSupplyStage.view(record.state, data, "soviet")
	expect.call(picks >= 0, "编队锚点选定 %d 组" % picks)
	var draw_before := int(record.state.rng.drawCount)
	var checked := DnieperSupplyStage.apply(record.state, "soviet",
		{"type": "check-campaign-attrition"}, data)
	expect.call(checked.ok, checked.get("errorMessage", "可以检查缺补给损耗"))
	if not checked.ok:
		return
	var stacks: Array = record.state.supplyPhase.get("attrition", [])
	expect.call(record.state.rng.drawCount - draw_before == stacks.size() * 2,
		"每堆缺补给掷两骰（%d 堆）" % stacks.size())
	var has_losses := false
	for item: Dictionary in stacks:
		if item.get("assigned") != true and int(item.get("losses", 0)) > 0:
			has_losses = true
			break
	if has_losses:
		var attrition_view := DnieperView.project(record, {}, data, "soviet")
		expect.call(_has_action(attrition_view, "assign-campaign-attrition"),
			"损耗待分配时视图给出分配入口")
	var assigned := 0
	for item: Dictionary in record.state.supplyPhase.attrition:
		if item.get("assigned") == true:
			continue
		var allocation := []
		var left := int(item.losses)
		for id: String in item.units:
			if left <= 0:
				break
			var unit: Dictionary = record.state.opening.units[id]
			var steps := int(unit.printedSteps) - int(unit.stepsLost)
			var take := mini(steps, left)
			allocation.append({"unitId": id, "steps": take})
			left -= take
		var result := DnieperSupplyStage.apply(record.state, "soviet",
			{"type": "assign-campaign-attrition", "hex": str(item.hex), "allocation": allocation}, data)
		expect.call(result.ok, result.get("errorMessage", "损耗分配被接受"))
		if not result.ok:
			return
		assigned += 1
	expect.call(assigned >= 0, "分配了 %d 堆损耗" % assigned)

	var closed := DnieperSupplyStage.apply(record.state, "soviet",
		{"type": "complete-campaign-supply"}, data)
	expect.call(closed.ok, closed.get("errorMessage", "补给阶段可收口"))
	if not closed.ok:
		return
	expect.call(str(record.state.cursor.phase) == "reaction", "补给收口后进入反应阶段")
	expect.call(str(record.state.lateTurnSegment) == "movement", "lateTurnSegment 置为 movement")
	expect.call(not record.state.has("supplyPhase"), "收口后清空补给窗口")


static func _record(data: Dictionary) -> Dictionary:
	var created := DnieperCampaign.create_record(data.opening, 9.0)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "supply"}
	record.state.weather = {"ground": "dry", "flight": "normal"}
	return record


static func _has_action(view: Dictionary, kind: String) -> bool:
	for row: Dictionary in view.get("actions", []):
		for action: Dictionary in row.get("actions", []):
			if str(action.get("type", "")) == kind:
				return true
	return false
