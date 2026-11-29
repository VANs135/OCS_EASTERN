extends RefCounted

## 剧本 01 反应阶段（OCS 2.2 / 图表 p1 E）：补给收口后由非行动方（actingSide）行动。
## 覆盖：轴心地面移动、行动方拒绝、视图/会话投影、`complete-campaign-reaction` 推进到战斗。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")
const DnieperSupplyStage := preload("res://works/third-winter/rules/dnieper_supply_stage.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 反应数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record := _closed_supply_record(data, expect)
	if record.is_empty():
		return
	expect.call(str(record.state.cursor.phase) == "reaction", "补给收口后进入反应阶段")
	expect.call(str(record.state.lateTurnSegment) == "movement", "反应阶段从移动段开始")
	expect.call((record.state.groundMovement.moved as Array).is_empty(), "反应阶段移动账本为空")

	var axis_view := DnieperView.project(record, {}, data, "axis")
	expect.call(str(axis_view.get("phase", "")).contains("反应"), "轴心视图显示反应阶段")
	expect.call((axis_view.get("roster", []) as Array).size() > 0, "轴心反应名册已投影")
	expect.call(_has_action(axis_view, "complete-campaign-late-segment"), "反应移动段给进入射击入口")
	var soviet_view := DnieperView.project(record, {}, data, "soviet")
	expect.call((soviet_view.get("roster", []) as Array).is_empty(), "行动方在反应段没有名册")
	expect.call(not _has_action(soviet_view, "complete-campaign-reaction"), "行动方不能结束反应段")

	var pick := _find_axis_move(record, data)
	expect.call(not pick.is_empty(), "至少有一枚轴心地面算子可以移动")
	if pick.is_empty():
		return
	var unit_id := str(pick.unitId)
	var to := str(pick.hex)
	record.state.opening.units[unit_id]["reserve"] = true
	var released := _submit(record, data, "axis", {"type": "release-campaign-reserve", "unitId": unit_id})
	expect.call(released.ok, released.get("errorMessage", "轴心预备可释放"))
	if released.ok:
		record = released.value.record
	var legal := DnieperMovement.check(record.state, "axis", unit_id, [to], data, true)
	expect.call(legal.ok, "轴心单位在反应段可移动一格（%s）" % str(legal.get("errorCode", "")))
	var wrong_side := DnieperMovement.check(record.state, "soviet", unit_id, [to], data, true)
	expect.call(not wrong_side.ok and wrong_side.errorCode == "movement_wrong_side",
		"行动方不能用反应移动口径走子")
	var wrong_phase := DnieperMovement.check(record.state, "axis", unit_id, [to], data)
	expect.call(not wrong_phase.ok and wrong_phase.errorCode == "movement_phase",
		"反应阶段不走普通移动口径")

	var moved := _submit(record, data, "axis", {"type": "move-campaign-ground",
		"movers": [{"id": unit_id}], "path": [to]})
	expect.call(moved.ok, moved.get("errorMessage", "轴心单位反应移动提交成功"))
	if not moved.ok:
		return
	record = moved.value.record
	expect.call(str(record.state.opening.units[unit_id].hex) == to, "算子落到反应目的格")
	expect.call((record.state.groundMovement.moved as Array).has(unit_id), "反应移动写入本段账本")
	var again := DnieperMovement.check(record.state, "axis", unit_id, [to], data, true)
	expect.call(not again.ok and again.errorCode == "movement_spent", "同一单位反应段只能移动一次")

	var hostile := _submit(record, data, "soviet",
		{"type": "complete-campaign-late-segment", "segment": "shooting"})
	expect.call(not hostile.ok and hostile.errorCode == "campaign_segment_wrong_side",
		"行动方不能推进反应环节")

	# 会话点击需要一枚仍可移动、且已实际释放的预备：另找一枚轴心单位释放。
	var second := _find_axis_move_from(record.state, data)
	if not second.is_empty():
		record.state.opening.units[str(second.unitId)]["reserve"] = true
		var released_second := _submit(record, data, "axis",
			{"type": "release-campaign-reserve", "unitId": str(second.unitId)})
		expect.call(released_second.ok, released_second.get("errorMessage", "第二枚轴心预备可释放"))
		if released_second.ok:
			record = released_second.value.record
	var session_start := LocalSession.resume(data, record.duplicate(true))
	expect.call(session_start.ok, session_start.get("errorMessage", "反应记录可恢复为会话"))
	if session_start.ok:
		var session: RefCounted = session_start.value
		var view: Dictionary = session.view()
		expect.call((view.get("roster", []) as Array).size() > 0, "会话在反应段投影轴心名册")
		var next_pick := _find_axis_move_from(session.state(), data)
		if not next_pick.is_empty():
			var picked: Dictionary = session.dispatch({"kind": "select-unit",
				"unitId": str(next_pick.unitId)})
			expect.call(picked.ok, picked.get("errorMessage", "会话可选中轴心单位"))
			var point: Array = data.view.hexLayout.hexes[str(next_pick.hex)]
			var clicked: Dictionary = session.dispatch({"kind": "board-left", "x": float(point[0]),
				"y": float(point[1]), "confirm": true})
			expect.call(clicked.ok, clicked.get("errorMessage", "地图点击可让轴心单位反应移动"))
			expect.call(str(session.state().opening.units[str(next_pick.unitId)].hex) == str(next_pick.hex),
				"点击走子落到反应目的格")
		view = session.view()
		var shooting_key := _find_action_key(view, "complete-campaign-late-segment")
		expect.call(shooting_key != "", "会话视图给出结束反应移动键")
		if shooting_key != "":
			var shooting: Dictionary = session.dispatch({"kind": "apply", "key": shooting_key})
			expect.call(shooting.ok, shooting.get("errorMessage", "会话可进入反应射击段"))
			expect.call(str(session.state().lateTurnSegment) == "shooting", "会话进入反应射击段")
		view = session.view()
		var close_key := _find_action_key(view, "complete-campaign-reaction")
		expect.call(close_key != "", "会话视图给出反应收口键")
		if close_key != "":
			var closed: Dictionary = session.dispatch({"kind": "apply", "key": close_key})
			expect.call(closed.ok, closed.get("errorMessage", "会话可结束反应阶段"))
			expect.call(str(session.state().cursor.phase) == "combat", "会话收口后进入战斗")

	var shooting_done := _submit(record, data, "axis",
		{"type": "complete-campaign-late-segment", "segment": "shooting"})
	expect.call(shooting_done.ok, shooting_done.get("errorMessage", "反应可进入射击段"))
	if shooting_done.ok:
		record = shooting_done.value.record
	var done := _submit(record, data, "axis", {"type": "complete-campaign-reaction"})
	expect.call(done.ok, done.get("errorMessage", "反应段可收口"))
	if not done.ok:
		return
	record = done.value.record
	expect.call(str(record.state.cursor.phase) == "combat", "反应收口推进到战斗")
	expect.call(str(record.state.cursor.phasing) == "soviet", "反应收口不换行动方")
	expect.call(str(record.state.lateTurnSegment) == "shooting", "战斗从炮击段开始")
	expect.call(not record.state.has("groundMovement"), "反应收口清空移动账本")
	var replay := _submit(record, data, "axis", {"type": "complete-campaign-reaction"})
	expect.call(not replay.ok, "反应段不能重复收口")


## 从补给阶段真实入口一路收口到 reaction。
static func _closed_supply_record(data: Dictionary, expect: Callable) -> Dictionary:
	var created := DnieperCampaign.create_record(data.opening, 9.0)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "supply"}
	record.state.weather = {"ground": "dry", "flight": "normal"}
	var recovery := _submit(record, data, "soviet", {"type": "complete-campaign-stock-recovery"})
	expect.call(recovery.ok, recovery.get("errorMessage", "补给恢复可结算"))
	if not recovery.ok:
		return {}
	record = recovery.value.record
	while true:
		var stage := DnieperSupplyStage.view(record.state, data, "soviet")
		var pending: Array = stage.get("pending", [])
		if pending.is_empty():
			break
		var entry: Dictionary = pending[0]
		var chosen := _submit(record, data, "soviet", {"type": "choose-campaign-formation-trace",
			"formation": str(entry.formation), "anchor": str(entry.anchor)})
		expect.call(chosen.ok, chosen.get("errorMessage", "编队锚点可选定"))
		if not chosen.ok:
			return {}
		record = chosen.value.record
	var checked := _submit(record, data, "soviet", {"type": "check-campaign-attrition"})
	expect.call(checked.ok, checked.get("errorMessage", "可以检查缺补给损耗"))
	if not checked.ok:
		return {}
	record = checked.value.record
	while true:
		var target := _unassigned_stack(record.state)
		if target.is_empty():
			break
		var allocation := []
		var left := int(target.losses)
		for id: String in target.units:
			if left <= 0:
				break
			var unit: Dictionary = record.state.opening.units[id]
			var steps := int(unit.printedSteps) - int(unit.stepsLost)
			var take := mini(steps, left)
			allocation.append({"unitId": id, "steps": take})
			left -= take
		var assigned := _submit(record, data, "soviet", {"type": "assign-campaign-attrition",
			"hex": str(target.hex), "allocation": allocation})
		expect.call(assigned.ok, assigned.get("errorMessage", "损耗分配被接受"))
		if not assigned.ok:
			return {}
		record = assigned.value.record
	var closed := _submit(record, data, "soviet", {"type": "complete-campaign-supply"})
	expect.call(closed.ok, closed.get("errorMessage", "补给阶段可收口"))
	if not closed.ok:
		return {}
	return closed.value.record


static func _submit(record: Dictionary, data: Dictionary, seat: String, action: Dictionary) -> Dictionary:
	return DnieperCampaign.submit(record, seat, {"id": "reaction-%d-%s" % [int(record.revision), str(action.type)],
		"expectedRevision": int(record.revision), "action": action}, data)


static func _unassigned_stack(state: Dictionary) -> Dictionary:
	for item: Dictionary in state.get("supplyPhase", {}).get("attrition", []):
		if item.get("assigned") != true:
			return item
	return {}


static func _find_axis_move(record: Dictionary, data: Dictionary) -> Dictionary:
	return _find_axis_move_from(record.state, data)


## 找一枚轴心地面算子与一条单格合法反应路线；优先选未移动过的单位。
static func _find_axis_move_from(state: Dictionary, data: Dictionary) -> Dictionary:
	var neighbors: Dictionary = data.view.get("mapGraph", {}).get("neighbors", {})
	var moved: Array = state.get("groundMovement", {}).get("moved", [])
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != "axis" or str(unit.get("hex", "")) == "" \
				or unit.get("combat") != true or not (str(unit.get("kind", "")) in ["land", "hq"]):
			continue
		if moved.has(id):
			continue
		for raw: Variant in neighbors.get(str(unit.hex), []):
			var to := str(raw)
			var probe: Dictionary = state.duplicate(true)
			probe.opening.units[id]["released"] = true
			var checked := DnieperMovement.check(probe, "axis", id, [to], data, true)
			if checked.ok:
				return {"unitId": id, "hex": to}
	return {}


static func _has_action(view: Dictionary, kind: String) -> bool:
	return _find_action_key(view, kind) != ""


static func _find_action_key(view: Dictionary, kind: String) -> String:
	for row: Dictionary in view.get("actions", []):
		for action: Dictionary in row.get("actions", []):
			if str(action.get("type", "")) == kind:
				return str(row.get("key", ""))
	return ""
