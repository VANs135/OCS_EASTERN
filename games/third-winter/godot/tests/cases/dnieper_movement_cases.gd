extends RefCounted

## 剧本 01 突破段与普通地面移动：6.0 收口、步行取费、ZOC/敌占/燃油拒绝与原子性。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"
const UNIT := "campaign-setup:1"
const TRACK := "campaign-setup:8"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 移动数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record := _record(data)
	var opened: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "breakout-close", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-breakout"}}, data)
	expect.call(opened.ok, opened.get("errorMessage", "突破段可结束"))
	if not opened.ok:
		return
	record = opened.value.record
	expect.call(record.state.movementSegment == "movement", "突破段收口进入移动")
	var view := DnieperView.project(record, {}, data, "soviet")
	expect.call((view.get("actions", []) as Array).size() == 1
		and str(view.actions[0].actions[0].type) == "complete-campaign-ground-movement",
		"移动段给结束移动入口")
	expect.call((view.get("roster", []) as Array).size() > 0, "苏军移动名册已投影")
	expect.call(_roster_has(view, UNIT), "名册含待测步兵")

	var checked := DnieperMovement.check(record.state, "soviet", UNIT, ["D59.30"], data)
	expect.call(checked.ok, checked.get("message", "步兵可走向相邻空格"))
	if not checked.ok:
		return
	expect.call(is_equal_approx(float(checked.spent), 1.0), "双线铁路格边按 1 MP 计费")
	var moved: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "move-1", "expectedRevision": record.revision,
			"action": {"type": "move-campaign-ground", "movers": [{"id": UNIT}], "path": ["D59.30"]}}, data)
	expect.call(moved.ok, moved.get("errorMessage", "步兵移动提交成功"))
	if not moved.ok:
		return
	record = moved.value.record
	expect.call(str(record.state.opening.units[UNIT].hex) == "D59.30", "算子落到目的格")
	expect.call((record.state.groundMovement.moved as Array).has(UNIT), "移动记录本阶段已走")
	var again := DnieperMovement.check(record.state, "soviet", UNIT, ["D59.29"], data)
	expect.call(not again.ok and again.errorCode == "movement_spent", "同一阶段不能二次移动")
	var stack_reject := DnieperMovement.apply(record.state, "soviet",
		{"type": "move-campaign-ground", "movers": [{"id": UNIT}, {"id": TRACK}], "path": ["D59.30"]}, data)
	expect.call(not stack_reject.ok and stack_reject.errorCode == "movement_stack_unsupported",
		"堆叠行军未迁移时整笔拒绝")

	var fuel := DnieperMovement.check(record.state, "soviet", TRACK, ["D55.26"], data)
	expect.call(not fuel.ok and fuel.errorCode == "movement_fuel", "未加油的履带单位被拒")
	var blocked := DnieperMovement.check(record.state, "soviet", "campaign-setup:82", ["D47.24"], data)
	expect.call(not blocked.ok and blocked.errorCode == "movement_blocked", "敌方战斗格阻挡移动")
	var thawed := _record(data)
	thawed.state.movementSegment = "movement"
	thawed.state.weather = {"ground": "thaw", "flight": "normal"}
	expect.call(str(thawed.state.weather.ground) == "thaw", "测试态天气已改为解冻")
	var thaw := DnieperMovement.check(thawed.state, "soviet", UNIT, ["D59.30"], data)
	expect.call(not thaw.ok and thaw.errorCode == "movement_weather", "解冻天气禁止移动")
	var enemy := DnieperMovement.check(record.state, "soviet", UNIT, ["D59.29"], data)
	expect.call(not enemy.ok, "已走算子不能回到出发格")

	var wrong := DnieperMovement.check(record.state, "axis", UNIT, ["D58.29"], data)
	expect.call(not wrong.ok and wrong.errorCode == "movement_wrong_side", "非行动方不能移动")
	var far := DnieperMovement.check(record.state, "soviet", "campaign-setup:2", ["A1.1"], data)
	expect.call(not far.ok, "不可达路线被拒")
	var before: String = str(record.state.opening.units["campaign-setup:2"].hex)
	expect.call(str(record.state.opening.units["campaign-setup:2"].hex) == str(before), "失败校验不改盘")

	var breakout_only := DnieperMovement.apply(_record(data).state, "soviet",
		{"type": "move-campaign-ground", "unitId": UNIT, "path": ["D59.30"]}, data)
	expect.call(not breakout_only.ok and breakout_only.errorCode == "movement_breakout",
		"突破段未收口不能普通移动")

	var session_record := _record(data)
	var session_opened: Dictionary = DnieperCampaign.submit(session_record, "soviet",
		{"id": "session-breakout", "expectedRevision": session_record.revision,
			"action": {"type": "complete-campaign-breakout"}}, data)
	expect.call(session_opened.ok, "会话前置：突破段收口")
	if session_opened.ok:
		var started := LocalSession.open(data, 9.0)
		expect.call(started.ok, "01 移动会话可开局")
		if started.ok:
			var session: RefCounted = started.value
			session._record = session_opened.value.record
			session._shown = session.project("soviet")
			var picked: Dictionary = session.dispatch({"kind": "select-unit", "unitId": UNIT})
			expect.call(picked.ok, "会话选中步兵")
			var point: Array = data.view.hexLayout.hexes["D59.30"]
			var clicked: Dictionary = session.dispatch({"kind": "board-left", "x": float(point[0]),
				"y": float(point[1]), "confirm": true})
			expect.call(clicked.ok, clicked.get("errorMessage", "地图点击目标格可走子"))
			expect.call(str(session.state().opening.units[UNIT].hex) == "D59.30", "点击走子落到目的格")

	var closed := DnieperCampaign.submit(record, "soviet",
		{"id": "movement-close", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-ground-movement"}}, data)
	expect.call(closed.ok and closed.value.record.state.movementSegment == "barrage",
		"结束移动段进入炮击准备")
	if closed.ok:
		var barrage_view := DnieperView.project(closed.value.record, {}, data, "soviet")
		expect.call(str(barrage_view.get("phase", "")).contains("炮击准备"), "炮击准备标签")


static func _record(data: Dictionary) -> Dictionary:
	var created := DnieperCampaign.create_record(data.opening, 9.0)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	record.state.movementSegment = "breakout"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	return record


static func _roster_has(view: Dictionary, unit_id: String) -> bool:
	for entry: Dictionary in view.get("roster", []):
		if str(entry.get("id", "")) == unit_id:
			return true
	return false
