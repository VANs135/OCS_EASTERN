extends RefCounted

## TTW 1.4 伏尔加级河段几何与 1.4a 桥瞬毁。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")
const DnieperVolga := preload("res://works/third-winter/rules/dnieper_volga.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"
const BRIDGE := "D24.4|D25.4"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 伏尔加数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_geometry(expect, data)
	_decisions(expect, data)
	_movement(expect, data)


static func _geometry(expect: Callable, data: Dictionary) -> void:
	var graph: Dictionary = data.view.mapGraph
	var volga := 0
	var major := 0
	for key: String in graph.edges:
		var parts := key.split("|")
		if parts.size() != 2:
			continue
		if DnieperVolga.is_volga(graph, parts[0], parts[1]):
			volga += 1
		elif DnieperVolga.is_major(graph, parts[0], parts[1]):
			major += 1
	expect.call(volga == 147, "01 伏尔加级河格边 147 · 实 %d" % volga)
	expect.call(major == 448, "01 Major 河格边 448 · 实 %d" % major)
	expect.call(DnieperVolga.is_volga(graph, "D11.2", "D11.3"), "D11.02 段属伏尔加级")
	var bridges: Array = DnieperVolga.printed_bridges(graph)
	expect.call(bridges.size() == 9, "01 印刷伏尔加级桥 9 座 · 实 %d" % bridges.size())
	expect.call(bridges.has(BRIDGE), "D24.4–D25.4 是印刷伏尔加级桥")
	expect.call(not DnieperVolga.printed_bridges(graph).has("D14.3|D15.3"),
		"Kherson 铁路渡口不是可炸的印刷桥")


static func _decisions(expect: Callable, data: Dictionary) -> void:
	var graph: Dictionary = data.view.mapGraph
	var soviet := {"side": "soviet", "combat": true}
	expect.call(DnieperVolga.decisions_at({}, graph, soviet, "D24.4") == [BRIDGE],
		"苏军战斗单位进入桥端提出炸桥")
	expect.call(DnieperVolga.decisions_at({}, graph, soviet, "D25.4") == [BRIDGE],
		"桥另一端同样提出炸桥")
	expect.call(DnieperVolga.decisions_at({}, graph, {"side": "axis", "combat": true}, "D24.4").is_empty(),
		"轴心单位进入桥端不提出")
	expect.call(DnieperVolga.decisions_at({}, graph, {"side": "soviet", "combat": false}, "D24.4").is_empty(),
		"苏军非战斗单位进入桥端不提出")
	expect.call(DnieperVolga.decisions_at({}, graph, soviet, "D24.5").is_empty(),
		"远离桥端不提出")

	var declined := DnieperVolga.settle_decisions({}, [BRIDGE], {BRIDGE: "decline"})
	expect.call(declined.ok, declined.get("message", "可不炸桥"))
	if declined.ok:
		expect.call(DnieperVolga.condition(declined.value, graph, "D24.4", "D25.4") == "intact",
			"不炸保持完好")
		expect.call(DnieperVolga.decisions_at(declined.value, graph, soviet, "D24.4").is_empty(),
			"拒绝后该桥机会用尽，不能再炸")
	var destroyed := DnieperVolga.settle_decisions({}, [BRIDGE], {BRIDGE: "destroy"})
	expect.call(destroyed.ok, destroyed.get("message", "可炸桥"))
	if destroyed.ok:
		expect.call(DnieperVolga.condition(destroyed.value, graph, "D24.4", "D25.4") == "destroyed",
			"炸毁后桥况为 destroyed")
		expect.call(DnieperVolga.decisions_at(destroyed.value, graph, soviet, "D24.4").is_empty(),
			"炸毁后不再重复提出")
	expect.call(not DnieperVolga.settle_decisions({}, [BRIDGE], {}).ok, "必须对全部提出的桥作答")
	expect.call(not DnieperVolga.settle_decisions({}, [BRIDGE], {"D11.2|D11.3": "destroy"}).ok,
		"不能对未提出的桥作答")


static func _movement(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	record.state.opening.units = {
		"campaign-setup:1": _unit(data.opening.units["campaign-setup:1"], "D24.5"),
		"campaign-setup:2": _unit(data.opening.units["campaign-setup:2"], "D24.5"),
	}
	var offered := DnieperCampaign.submit(record, "soviet", {"id": "bridge-0",
		"expectedRevision": record.revision, "action": {"type": "move-campaign-ground",
			"movers": [{"id": "campaign-setup:1"}], "path": ["D24.4"]}}, data)
	expect.call(not offered.ok and offered.errorCode == "movement_bridge_decision",
		"未给炸桥决定时移动被拒")
	if offered.ok:
		return
	record.state.opening.units["campaign-setup:1"].hex = "D24.5"
	var blown := DnieperCampaign.submit(record, "soviet", {"id": "bridge-1",
		"expectedRevision": record.revision, "action": {"type": "move-campaign-ground",
			"movers": [{"id": "campaign-setup:1"}], "path": ["D24.4"],
			"bridgeDecisions": {BRIDGE: "destroy"}}}, data)
	expect.call(blown.ok, blown.get("message", "带炸桥决定的移动可提交"))
	if not blown.ok:
		return
	expect.call(str(blown.value.record.state.opening.units["campaign-setup:1"].hex) == "D24.4",
		"移动落到桥端")
	expect.call(str(blown.value.record.state.volgaBridges[BRIDGE].condition) == "destroyed",
		"桥况随移动落账")
	var again := DnieperCampaign.submit(blown.value.record, "soviet", {"id": "bridge-2",
		"expectedRevision": blown.value.record.revision, "action": {"type": "move-campaign-ground",
			"movers": [{"id": "campaign-setup:2"}], "path": ["D24.4"]}}, data)
	expect.call(again.ok, again.get("message", "第二次进入不再要求炸桥决定"))


static func _record(data: Dictionary) -> Dictionary:
	var record: Dictionary = DnieperCampaign.create_record(data.opening, 9.0).value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	record.state.movementSegment = "movement"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	record.state.opening.hexControl = {}
	record.state.groundMovement = {"moved": [], "zocLocks": []}
	return record


static func _unit(template: Dictionary, hex: String) -> Dictionary:
	var unit: Dictionary = template.duplicate(true)
	unit["hex"] = hex
	unit.erase("reserve")
	unit.erase("mode")
	return unit
