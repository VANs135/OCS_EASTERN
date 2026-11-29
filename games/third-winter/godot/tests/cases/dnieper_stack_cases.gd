extends RefCounted

## 剧本 01 同格堆叠行军：两枚履带单位各付 1T 油后一起走；任一不合格整堆不动。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"
const A := "campaign-setup:336"
const B := "campaign-setup:337"
const HOME := "B15.14"
const DEST := "B16.14"
const FUEL_SOURCE := "dump:B13.17"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 堆叠数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record := _record(data)
	var blocked := DnieperMovement.check_stack(record.state, "soviet", [A, B], [DEST], data)
	expect.call(not blocked.ok and blocked.errorCode == "movement_fuel", "未加油的整堆走不动")

	var one := _fuel(record, A, data)
	expect.call(one.ok, one.get("errorMessage", "第一枚加油"))
	if not one.ok:
		return
	var partial := DnieperCampaign.submit(one.value.record, "soviet",
		{"id": "stack-partial", "expectedRevision": one.value.record.revision,
			"action": {"type": "move-campaign-ground", "movers": [{"id": A}, {"id": B}], "path": [DEST]}}, data)
	expect.call(not partial.ok and partial.errorCode == "movement_fuel", "整堆中一枚未加油即整堆拒绝")
	expect.call(str(record.state.opening.units[A].hex) == HOME \
		and str(record.state.opening.units[B].hex) == HOME, "整堆失败不改盘")

	var two := _fuel(one.value.record, B, data)
	expect.call(two.ok, two.get("errorMessage", "第二枚加油"))
	if not two.ok:
		return
	record = two.value.record
	var checked := DnieperMovement.check_stack(record.state, "soviet", [A, B], [DEST], data)
	expect.call(checked.ok, checked.get("message", "两枚履带可整堆移动"))
	var view := DnieperView.project(record, {"unitId": A}, data, "soviet")
	var stack_row: Dictionary = {}
	for row: Dictionary in view.get("actions", []):
		if not (row.get("actions", []) as Array).is_empty() \
				and str(row.actions[0].type) == "select-campaign-stack":
			stack_row = row
	expect.call(not stack_row.is_empty(), "侧栏给出整堆开关")
	if not stack_row.is_empty():
		expect.call((stack_row.actions[0].unitIds as Array).size() == 2, "整堆开关只列两枚同格单位")
	var moved: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "stack-move", "expectedRevision": record.revision,
			"action": {"type": "move-campaign-ground", "movers": [{"id": A}, {"id": B}], "path": [DEST]}}, data)
	expect.call(moved.ok, moved.get("errorMessage", "整堆移动提交"))
	if not moved.ok:
		return
	record = moved.value.record
	expect.call(str(record.state.opening.units[A].hex) == DEST, "第一枚落到目的格")
	expect.call(str(record.state.opening.units[B].hex) == DEST, "第二枚落到目的格")
	expect.call((record.state.groundMovement.moved as Array).has(A), "第一枚记入已移动")
	expect.call((record.state.groundMovement.moved as Array).has(B), "第二枚记入已移动")

	var duplicate: Dictionary = DnieperCampaign.submit(_record(data), "soviet",
		{"id": "stack-dup", "expectedRevision": 0,
			"action": {"type": "move-campaign-ground", "movers": [{"id": A}, {"id": A}], "path": [DEST]}}, data)
	expect.call(not duplicate.ok and duplicate.errorCode == "movement_stack_duplicate", "重复单位被拒")
	var mixed_record := _fuel(_record(data), A, data)
	expect.call(mixed_record.ok, "混合堆前置：第一枚加油")
	var mixed: Dictionary = DnieperCampaign.submit(mixed_record.value.record, "soviet",
		{"id": "stack-mixed", "expectedRevision": mixed_record.value.record.revision,
			"action": {"type": "move-campaign-ground", "movers": [{"id": A}, {"id": "campaign-setup:334"}],
				"path": [DEST]}}, data)
	expect.call(not mixed.ok and mixed.errorCode == "movement_stack_mixed", "不同格单位不能整堆")

	var session_record := _record(data)
	var start := LocalSession.open(data, 9.0)
	expect.call(start.ok, "01 堆叠会话可开局")
	if start.ok:
		var session: RefCounted = start.value
		var fuel_a := _fuel(session_record, A, data)
		var fuel_b := _fuel(fuel_a.value.record, B, data) if fuel_a.ok else {}
		expect.call(fuel_b.get("ok", false), "会话前置：两枚加油")
		if fuel_b.get("ok", false):
			session._record = fuel_b.value.record
			session._shown = session.project("soviet")
			var picked: Dictionary = session.dispatch({"kind": "select-unit", "unitId": A})
			expect.call(picked.ok, "会话选中堆叠单位")
			var key := ""
			for row: Dictionary in session._shown.get("actions", []):
				if not (row.get("actions", []) as Array).is_empty() \
						and str(row.actions[0].type) == "select-campaign-stack":
					key = str(row.key)
					break
			expect.call(key != "", "会话侧栏找到整堆开关")
			if key != "":
				var toggled: Dictionary = session.dispatch({"kind": "apply", "key": key})
				expect.call(toggled.ok, toggled.get("errorMessage", "整堆开关可点"))
				var point: Array = data.view.hexLayout.hexes[DEST]
				var clicked: Dictionary = session.dispatch({"kind": "board-left", "x": float(point[0]),
					"y": float(point[1]), "confirm": true})
				expect.call(clicked.ok, clicked.get("errorMessage", "点目的格整堆走子"))
				expect.call(str(session.state().opening.units[A].hex) == DEST, "会话第一枚已落格")
				expect.call(str(session.state().opening.units[B].hex) == DEST, "会话第二枚已落格")


static func _fuel(record: Dictionary, unit_id: String, data: Dictionary) -> Dictionary:
	return DnieperCampaign.submit(record, "soviet",
		{"id": "fuel:" + unit_id, "expectedRevision": record.revision,
			"action": {"type": "fuel-campaign-unit", "unitId": unit_id, "sourceKey": FUEL_SOURCE}}, data)


static func _record(data: Dictionary) -> Dictionary:
	var created := DnieperCampaign.create_record(data.opening, 9.0)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	record.state.movementSegment = "movement"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	return record
