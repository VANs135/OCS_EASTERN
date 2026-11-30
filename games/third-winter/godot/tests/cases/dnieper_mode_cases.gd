extends RefCounted

## 剧本 01 地面模式：战斗面/移动面 MA 取值、战略模式 ×2、战略 ZOC 与结束 trace。
## 数据点来自真实 campaign-setup；D55.25 的单位 8 战斗面 6、移动面 14。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperFuel := preload("res://works/third-winter/rules/dnieper_fuel.gd")
const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")
const DnieperSupply := preload("res://works/third-winter/rules/dnieper_supply.gd")
const CombatTerrain := preload("res://works/third-winter/rules/combat_terrain.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"
const UNIT := "campaign-setup:8"
const UNIT_HEX := "D55.25"
const ZOC_UNIT := "campaign-setup:84"
const ZOC_UNIT_HEX := "D48.24"
const ZOC_HEX := "D47.25"
const FUEL_SOURCE := "dump:D53.25"
const LONG_PATH := ["D54.24", "D53.24", "D53.23", "D53.22", "D53.21", "D53.20", "D53.19", "D53.18",
	"D54.17", "D54.16", "D54.15", "D55.15"]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 模式数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record := _record(data)
	var unit: Dictionary = record.state.opening.units[UNIT]
	expect.call(str(unit.get("mode", "combat")) == "combat", "初设单位默认战斗面")
	var combat := DnieperMovement.movement_profile(unit, data)
	expect.call(is_equal_approx(float(combat.allowance), 6.0), "战斗面 MA=6")
	expect.call(str(combat.mobility) == "track", "战斗面机动类型为履带")

	var switched := _switch(record, data, UNIT, "move")
	expect.call(switched.ok, switched.get("errorMessage", "可切换到移动面"))
	if not switched.ok:
		return
	record = switched.value.record
	var moved_profile := DnieperMovement.movement_profile(record.state.opening.units[UNIT], data)
	expect.call(is_equal_approx(float(moved_profile.allowance), 14.0), "移动面 MA=14")
	expect.call(str(moved_profile.face) == "move", "移动面朝向")

	var options := DnieperMovement.mode_options(record.state, data, "soviet", UNIT)
	expect.call(_has_mode(options, "strat"), "移动面可选战略模式")
	expect.call(not _has_mode(options, "move"), "当前移动面不再列出切换移动面")

	var strat := _switch(record, data, UNIT, "strat")
	expect.call(strat.ok, strat.get("errorMessage", "可进入战略模式"))
	if strat.ok:
		record = strat.value.record
		var strat_profile := DnieperMovement.movement_profile(record.state.opening.units[UNIT], data)
		expect.call(is_equal_approx(float(strat_profile.allowance), 28.0), "战略模式 MA 为移动面 2 倍")
		var strategic_unit: Dictionary = record.state.opening.units[UNIT]
		expect.call(CombatTerrain.combat_rating(strategic_unit) == 0 and not DnieperSupply.projects_zoc(strategic_unit),
			"战略行动值为零且不投射 ZOC")

	# 付油后：移动面 14 足以走到 D55.15；切回战斗面 6 不够。
	var move_record := _fueled(data, UNIT)
	var to_move := _switch(move_record, data, UNIT, "move")
	expect.call(to_move.ok, "付油后可切移动面")
	if not to_move.ok:
		return
	move_record = to_move.value.record
	var long_move := DnieperMovement.check(move_record.state, "soviet", UNIT, LONG_PATH, data)
	expect.call(long_move.ok, long_move.get("message", "移动面 14 MP 可走 12 MP 路线"))
	expect.call(is_equal_approx(float(long_move.get("spent", 0.0)), 12.0), "路线取费为 12 MP")
	var to_combat := _switch(move_record, data, UNIT, "combat")
	expect.call(to_combat.ok, "可切回战斗面")
	if to_combat.ok:
		var combat_record: Dictionary = to_combat.value.record
		var short_move := DnieperMovement.check(combat_record.state, "soviet", UNIT, LONG_PATH, data)
		expect.call(not short_move.ok and short_move.errorCode == "movement_must_stop",
			"战斗面 6 MP 不足以走完 12 MP 路线")

	# 战略模式：同样 12 MP 路线可走，但终点必须在 trace 格。
	var strat_record := _fueled(data, UNIT)
	var to_strat := _switch(strat_record, data, UNIT, "strat")
	expect.call(to_strat.ok, "付油后可进入战略模式")
	if not to_strat.ok:
		return
	strat_record = to_strat.value.record
	var long_strat := DnieperMovement.check(strat_record.state, "soviet", UNIT, LONG_PATH, data)
	expect.call(long_strat.ok, long_strat.get("message", "战略 28 MP 可走 12 MP 路线"))
	var off_trace := DnieperMovement.check(strat_record.state, "soviet", UNIT, ["D54.24"], data)
	expect.call(not off_trace.ok and off_trace.errorCode == "movement_strategic_trace",
		"战略模式不能在无 trace 格结束")

	# 01 实图中 D48.24 与 D47.25 都受原始敌方 ZOC。前者有友军抵消。
	var zoc_record := _fueled(data, ZOC_UNIT)
	var to_zoc_strat := _switch(zoc_record, data, ZOC_UNIT, "strat")
	expect.call(not to_zoc_strat.ok and to_zoc_strat.errorCode == "movement_mode_zoc",
		"友军抵消的原始敌方 ZOC 仍不能切入战略模式")
	# OCS v4.3 §5.8a：敌人后来走到相邻格时，已有战略模式仍在，但不能再进入敌方 ZOC 格。
	zoc_record.state.opening.units[ZOC_UNIT]["mode"] = "strat"
	var into_zoc := DnieperMovement.check(zoc_record.state, "soviet", ZOC_UNIT, [ZOC_HEX], data)
	expect.call(not into_zoc.ok and into_zoc.errorCode == "movement_strategic_zoc",
		"已在战略模式时也不能走入另一个敌方 ZOC 格")
	var in_zoc := _record(data)
	in_zoc.state.opening.units[ZOC_UNIT].hex = ZOC_HEX
	var bad_switch := _switch(in_zoc, data, ZOC_UNIT, "strat")
	expect.call(not bad_switch.ok and bad_switch.errorCode == "movement_mode_zoc",
		"敌方 ZOC 内不能切换战略模式")

	var spent := _record(data)
	spent.state.groundMovement = {"moved": [UNIT], "zocLocks": []}
	var after_move := _switch(spent, data, UNIT, "move")
	expect.call(not after_move.ok and after_move.errorCode == "movement_mode_moved",
		"已移动单位不能再切换模式")

	var rail := _record(data)
	rail.state.groundMovement = {"moved": [], "zocLocks": [], "railRepairRides": {UNIT: {"spent": 0, "usedNewTrack": false}}}
	var after_rail := _switch(rail, data, UNIT, "move")
	expect.call(not after_rail.ok and after_rail.errorCode == "movement_mode_rail",
		"铁路修理后的单位不能再切换模式")

	var broken := _record(data)
	broken.state.opening.units[UNIT].disorganized = true
	var broken_switch := _switch(broken, data, UNIT, "strat")
	expect.call(not broken_switch.ok and broken_switch.errorCode == "movement_mode_disorganized",
		"混乱单位不能进入战略模式")

	var view := DnieperView.project(_record(data), {"unitId": UNIT}, data, "soviet")
	var mode_rows := 0
	for row: Dictionary in view.get("actions", []):
		if not (row.get("actions", []) as Array).is_empty() \
				and str(row.actions[0].get("type", "")) == "set-campaign-mode":
			mode_rows += 1
	expect.call(mode_rows == 4, "选中战斗面单位时列出移动、战略及两面预备")
	expect.call(_roster_allowance(view, UNIT) == 6.0, "侧栏投战斗面 MA=6")

	var started := LocalSession.open(data, 9.0)
	expect.call(started.ok, "01 模式会话可开局")
	if started.ok:
		var session: RefCounted = started.value
		session._record = _fueled(data, UNIT)
		session._shown = session.project("soviet")
		var picked: Dictionary = session.dispatch({"kind": "select-unit", "unitId": UNIT})
		expect.call(picked.ok, "会话选中单位")
		var key := ""
		for row: Dictionary in session._shown.get("actions", []):
			if not (row.get("actions", []) as Array).is_empty() \
					and str(row.actions[0].get("type", "")) == "set-campaign-mode" \
					and str(row.actions[0].get("mode", "")) == "move":
				key = str(row.key)
				break
		expect.call(not key.is_empty(), "侧栏给出切移动面行")
		if not key.is_empty():
			var fired: Dictionary = session.dispatch({"kind": "apply", "key": key})
			expect.call(fired.ok, fired.get("errorMessage", "模式切换可提交"))
			expect.call(str(session.state().opening.units[UNIT].get("mode", "")) == "move",
				"会话提交后单位为移动面")
			expect.call(str(session._selection.get("unitId", "")) == UNIT, "模式切换保留选中")


static func _record(data: Dictionary) -> Dictionary:
	var created := DnieperCampaign.create_record(data.opening, 9.0)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	record.state.movementSegment = "movement"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	return record


static func _fueled(data: Dictionary, unit_id: String) -> Dictionary:
	var record := _record(data)
	var paid: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "mode-fuel-%s" % unit_id, "expectedRevision": record.revision,
			"action": {"type": "fuel-campaign-unit", "unitId": unit_id, "sourceKey": FUEL_SOURCE}}, data)
	assert(paid.ok, str(paid.get("errorMessage", "模式测试付油失败")))
	return paid.value.record


static func _switch(record: Dictionary, data: Dictionary, unit_id: String, mode: String) -> Dictionary:
	return DnieperCampaign.submit(record, "soviet",
		{"id": "mode-%s-%s" % [unit_id, mode], "expectedRevision": record.revision,
			"action": {"type": "set-campaign-mode", "unitId": unit_id, "mode": mode}}, data)


static func _has_mode(options: Array, mode: String) -> bool:
	for option: Dictionary in options:
		if str(option.get("mode", "")) == mode:
			return true
	return false


static func _roster_allowance(view: Dictionary, unit_id: String) -> float:
	for row: Dictionary in view.get("roster", []):
		if str(row.get("id", "")) == unit_id:
			return float(row.get("allowance", 0.0))
	return -1.0
