extends RefCounted

## 剧本 01 单枚燃油：1T 只从具象补给站支付，付后机械化单位可移动。
## 边缘补给源是抽象 trace 源，不能当油款；直拖须满足 12.3a/12.3c。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperFuel := preload("res://works/third-winter/rules/dnieper_fuel.gd")
const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"
const TRACK := "campaign-setup:8"
const EDGE_UNIT := "campaign-setup:10"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 燃油数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record := _record(data)
	var sources := DnieperFuel.sources(record.state, data, "soviet", TRACK)
	expect.call(_source_has(sources, "dump:D53.25"), "名册含 D53.25 具象补给站")
	expect.call(not _source_has(sources, "edge:B16.35"), "抽象边缘源不作为油款来源")
	expect.call(not _source_has(sources, "dump:B13.17"), "5 MP 直拖范围外的补给站不列入")

	var paid: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "fuel-dump", "expectedRevision": record.revision,
			"action": {"type": "fuel-campaign-unit", "unitId": TRACK, "sourceKey": "dump:D53.25"}}, data)
	expect.call(paid.ok, paid.get("errorMessage", "具象补给堆可付油"))
	if not paid.ok:
		return
	record = paid.value.record
	expect.call(record.state.opening.units[TRACK].fueled == true, "付油后标记 fueled")
	expect.call(int(record.state.supplyDumps.soviet["D53.25"]) == 3, "补给堆扣 1T")
	expect.call(int(record.state.opening.dumps["supply:soviet:D53.25"].tokens) == 3, "地图投影同步扣 1T")
	var moved := DnieperMovement.check(record.state, "soviet", TRACK, ["D54.24"], data)
	expect.call(moved.ok, moved.get("message", "付油后履带单位可移动"))

	var again: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "fuel-again", "expectedRevision": record.revision,
			"action": {"type": "fuel-campaign-unit", "unitId": TRACK, "sourceKey": "dump:D53.25"}}, data)
	expect.call(not again.ok and again.errorCode == "fuel_not_needed", "已付油单位不能重复付油")
	var leg: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "fuel-leg", "expectedRevision": record.revision,
			"action": {"type": "fuel-campaign-unit", "unitId": "campaign-setup:1", "sourceKey": "dump:D53.25"}}, data)
	expect.call(not leg.ok and leg.errorCode == "fuel_not_needed", "步行单位不需要付油")
	var bad: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "fuel-bad", "expectedRevision": record.revision,
			"action": {"type": "fuel-campaign-unit", "unitId": EDGE_UNIT, "sourceKey": "dump:X99.99"}}, data)
	expect.call(not bad.ok and bad.errorCode == "fuel_source", "不存在的补给堆被拒")
	expect.call(record.state.opening.units[EDGE_UNIT].fueled == false, "失败付油不改盘")

	var before_dump := int(record.state.supplyDumps.soviet["D53.25"])
	var edge: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "fuel-edge", "expectedRevision": record.revision,
			"action": {"type": "fuel-campaign-unit", "unitId": EDGE_UNIT, "sourceKey": "edge:B16.35"}}, data)
	expect.call(not edge.ok and edge.errorCode == "fuel_source", "抽象边缘源不能付油")
	expect.call(record.state.opening.units[EDGE_UNIT].fueled == false, "边缘源拒绝后不加油")
	expect.call(int(record.state.supplyDumps.soviet["D53.25"]) == before_dump,
		"边缘源拒绝后不动具象堆")

	var far: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "fuel-far", "expectedRevision": record.revision,
			"action": {"type": "fuel-campaign-unit", "unitId": EDGE_UNIT, "sourceKey": "dump:B13.17"}}, data)
	expect.call(not far.ok and far.errorCode == "fuel_source", "5 MP 直拖范围外的补给站被拒")
	expect.call(record.state.opening.units[EDGE_UNIT].fueled == false, "远站拒绝后不加油")

	var view := DnieperView.project(record, {"unitId": TRACK}, data, "soviet")
	var fuel_rows := 0
	var has_close := false
	for row: Dictionary in view.get("actions", []):
		var kind := str((row.get("actions", []) as Array)[0].get("type", "")) \
			if not (row.get("actions", []) as Array).is_empty() else ""
		if kind == "fuel-campaign-unit":
			fuel_rows += 1
		if kind == "complete-campaign-ground-movement":
			has_close = true
	expect.call(fuel_rows == 0, "已付油单位的侧栏不再列油源")
	expect.call(has_close, "移动段保留结束移动入口")
	var fresh := DnieperView.project(_record(data), {"unitId": EDGE_UNIT}, data, "soviet")
	var fresh_fuel := 0
	for row: Dictionary in fresh.get("actions", []):
		if not (row.get("actions", []) as Array).is_empty() \
				and str(row.actions[0].type) == "fuel-campaign-unit":
			fresh_fuel += 1
	expect.call(fresh_fuel > 0, "未付油单位的侧栏列出油源")

	var session_record := _record(data)
	var started := LocalSession.open(data, 9.0)
	expect.call(started.ok, "01 燃油会话可开局")
	if started.ok:
		var session: RefCounted = started.value
		session._record = session_record
		session._shown = session.project("soviet")
		var picked: Dictionary = session.dispatch({"kind": "select-unit", "unitId": TRACK})
		expect.call(picked.ok, "会话选中履带单位")
		var first_fuel := ""
		for row: Dictionary in session._shown.get("actions", []):
			if not (row.get("actions", []) as Array).is_empty() \
					and str(session._shown.actions[0].actions[0].type) == "fuel-campaign-unit":
				first_fuel = str(row.key)
				break
		expect.call(not first_fuel.is_empty(), "侧栏给出可点燃油行")
		if not first_fuel.is_empty():
			var fired: Dictionary = session.dispatch({"kind": "apply", "key": first_fuel})
			expect.call(fired.ok, fired.get("errorMessage", "侧栏燃油可提交"))
			expect.call(session.state().opening.units[TRACK].fueled == true, "会话提交后单位已加油")


static func _record(data: Dictionary) -> Dictionary:
	var created := DnieperCampaign.create_record(data.opening, 9.0)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	record.state.movementSegment = "movement"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	return record


static func _source_has(sources: Array, key: String) -> bool:
	for row: Dictionary in sources:
		if str(row.get("key", "")) == key:
			return true
	return false
