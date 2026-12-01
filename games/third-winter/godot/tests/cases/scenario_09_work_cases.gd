extends RefCounted

## TTW S09 基洛沃格勒装甲防御 — 作品层接线用例。
## 覆盖：原生初设记录、八步初设计划（放置/抽签/确认）、首回合规定天气、会话分支与菜单声明。

const KirovogradMatch := preload("res://works/third-winter/scenarios/09-kirovograd-armor-defense/kirovograd_match.gd")
const KirovogradOpening := preload("res://works/third-winter/scenarios/09-kirovograd-armor-defense/opening.gd")
const KirovogradView := preload("res://scripts/view/kirovograd_view.gd")
const SupplyStage := preload("res://works/third-winter/rules/dnieper_supply_stage.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")

const S09 := "09-kirovograd-armor-defense"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_opening(expect)
	_test_setup_flow(expect)
	_test_first_turn(expect)
	_test_view(expect)
	_test_session_branch(expect)
	_test_declarations(expect)
	_test_turn_flow(expect)
	_test_supply(expect)
	_test_arrival_placement(expect)


static func _unit(definition: String, side: String, hex: String) -> Dictionary:
	return {"definition": definition, "side": side, "kind": "land", "hex": hex, "combat": true,
		"mobility": "leg", "allowance": 4, "printedRe": 2, "currentRe": 2, "actionRating": 3,
		"strength": 4, "stepsLost": 0, "mode": "combat"}


static func _facts() -> Dictionary:
	var placed := _unit("land:id:1", "axis", "D10.30")
	var available := _unit("land:id:2", "axis", "")
	available.hex = ""
	var soviet := _unit("land:id:3", "soviet", "D14.30")
	var alert := _unit("land:id:4013", "axis", "")
	alert.hex = ""
	return {
		"scenarioId": S09,
		"rulesVersion": "4.3",
		"requiredSeriesRules": [],
		"opening": {
			"units": {"u-axis": placed, "u-sov": soviet},
			"availableUnits": {"u-place": available},
			"pieces": [],
			"dumps": {"supply:axis:D5.23": {"side": "axis", "tokens": 4, "location": "on-map", "hex": "D5.23"}},
			"alertPool": [{"id": "09:alert:land:id:4013:1", "definition": "land:id:4013"}],
			"alertProfiles": {"land:id:4013": alert},
			"weather": {"ground": "freeze", "flight": "limited"},
			"first": "soviet",
			"dates": ["1944-01-05", "1944-01-08", "1944-01-12", "1944-01-15", "1944-01-19"],
		},
		"setup": {
			"order": ["axis", "soviet"],
			"kirovogradHex": "D16.28",
			"steps": [
				{"id": "place:u-place", "side": "axis", "kind": "place", "counterId": "u-place",
					"destinations": ["D10.30", "D11.30"]},
				{"id": "draw:1", "side": "axis", "kind": "draw", "count": 1, "hex": "D5.23"},
				{"id": "confirm:axis", "side": "axis", "kind": "confirm"},
				{"id": "confirm:soviet", "side": "soviet", "kind": "confirm"},
			],
		},
		"hexIds": ["D10.30", "D11.30", "D14.30", "D5.23", "D16.28"],
		"deployment": {"airBases": []},
		"view": {
			"scenario": {"title": "基洛沃格勒装甲防御", "turns": 5, "maps": "D 图 1.23–31.35", "first": "soviet"},
			"dates": ["1944-01-05", "1944-01-08", "1944-01-12", "1944-01-15", "1944-01-19"],
			"catalog": {"definitions": {
				"land:id:1": {"name": "Axis 1", "side": "axis", "kind": "land", "re": 2, "faces": {}},
				"land:id:2": {"name": "Axis 2", "side": "axis", "kind": "land", "re": 2, "faces": {}},
				"land:id:3": {"name": "Sov 3", "side": "soviet", "kind": "land", "re": 2, "faces": {}},
				"land:id:4013": {"name": "Ge Alert", "side": "axis", "kind": "land", "re": 1, "faces": {}},
			}, "markers": {}},
			"hexLayout": {"scale": 1.0, "radius": 40.0, "width": 800, "height": 600,
				"hexes": {"D10.30": [100, 100], "D11.30": [180, 100], "D14.30": [420, 100],
					"D5.23": [60, 40], "D16.28": [520, 180]}},
			"model": {"width": 800, "height": 600, "map": "", "imageDirectory": "", "boxes": []},
		},
	}


static func _submit(record: Dictionary, seat: String, action: Dictionary, data: Dictionary, id: String) -> Dictionary:
	return KirovogradMatch.submit(record, seat,
		{"id": id, "expectedRevision": record.revision, "action": action}, data)


static func _test_opening(expect: Callable) -> void:
	var facts: Dictionary = _facts()
	var opened: Dictionary = KirovogradOpening.create_record(facts, 21.0)
	expect.call(opened.ok, "09 初设记录可创建")
	if not opened.ok:
		return
	expect.call(str(opened.value.state.kind) == "setup", "09 初设从 setup 开始")
	expect.call(str(opened.value.state.opening.seat) == "axis", "09 轴心先初设")
	var wrong: Dictionary = _submit(opened.value, "soviet", {"type": "setup-confirm", "stepId": "confirm:axis"}, facts, "wrong")
	expect.call(str(wrong.get("errorCode", "")) == "wrong_actor", "09 拒绝非当前初设方")


static func _test_setup_flow(expect: Callable) -> void:
	var facts: Dictionary = _facts()
	var record: Dictionary = KirovogradOpening.create_record(facts, 21.0).value
	var bad: Dictionary = _submit(record, "axis", {"type": "setup-place", "stepId": "place:u-place", "hex": "D16.28"}, facts, "bad-hex")
	expect.call(str(bad.get("errorCode", "")) == "invalid_destination", "09 拒绝非候选到达格")
	var placed: Dictionary = _submit(record, "axis", {"type": "setup-place", "stepId": "place:u-place", "hex": "D11.30"}, facts, "place")
	expect.call(placed.ok, "09 轴心可按候选格放置初设单位")
	record = placed.value.record
	expect.call(str(record.state.opening.units.get("u-place", {}).get("hex", "")) == "D11.30",
		"09 放置后单位进入盘面格")
	var drawn: Dictionary = _submit(record, "axis", {"type": "setup-draw", "stepId": "draw:1"}, facts, "draw")
	expect.call(drawn.ok, "09 轴心可抽取警戒营")
	record = drawn.value.record
	expect.call(record.state.opening.drawnAlerts.size() == 1, "09 抽签记录一枚警戒营")
	var axis_done: Dictionary = _submit(record, "axis", {"type": "setup-confirm", "stepId": "confirm:axis"}, facts, "confirm-axis")
	expect.call(axis_done.ok, "09 轴心结束初设")
	expect.call(str(axis_done.value.record.state.opening.seat) == "soviet", "09 轴心结束后轮到苏军")
	var started: Dictionary = _submit(axis_done.value.record, "soviet", {"type": "setup-confirm", "stepId": "confirm:soviet"}, facts, "confirm-soviet")
	expect.call(started.ok, "09 苏军结束初设后进入首回合")
	expect.call(started.ok and str(started.value.record.state.kind) == "playing", "09 初设完成后状态为 playing")


static func _test_first_turn(expect: Callable) -> void:
	var facts: Dictionary = _facts()
	var record: Dictionary = KirovogradOpening.create_record(facts, 21.0).value
	for step: Dictionary in facts.setup.steps:
		var action := {}
		match str(step.kind):
			"place":
				action = {"type": "setup-place", "stepId": step.id, "hex": step.destinations[0]}
			"draw":
				action = {"type": "setup-draw", "stepId": step.id}
			_:
				action = {"type": "setup-confirm", "stepId": step.id}
		var outcome: Dictionary = _submit(record, str(step.side), action, facts, str(step.id))
		expect.call(outcome.ok, "09 初设步骤可执行 · %s" % step.id)
		if not outcome.ok:
			return
		record = outcome.value.record
	var draws_before: int = int(record.state.rng.drawCount)
	var weather: Dictionary = _submit(record, "soviet", {"type": "determine-campaign-weather"}, facts, "weather")
	expect.call(weather.ok, "09 首回合可确定规定天气")
	if not weather.ok:
		return
	record = weather.value.record
	expect.call(str(record.state.weather.ground) == "freeze" and str(record.state.weather.flight) == "limited",
		"09 首回合天气为封冻/有限飞行")
	expect.call(str(record.state.cursor.phase) == "aircraft-refit", "09 规定天气后进入飞机整备")
	expect.call(int(record.state.rng.drawCount) == draws_before, "09 规定天气不消耗随机抽取")
	expect.call(int(record.state.totalTurns) == 5, "09 回合数为 5")


static func _test_view(expect: Callable) -> void:
	var facts: Dictionary = _facts()
	var record: Dictionary = KirovogradOpening.create_record(facts, 21.0).value
	var view: Dictionary = KirovogradView.project(record, {}, facts, "axis")
	expect.call(str(view.get("actor", "")) == "axis", "09 初设投影行动方为轴心")
	expect.call(str(view.get("phaseId", "")) == "setup", "09 初设投影阶段为 setup")
	expect.call((view.get("actions", []) as Array).size() >= 2, "09 初设投影给出候选放置动作")
	expect.call(view.has("frame") and view.frame.has("mapStacks"), "09 初设投影带地图叠层")


static func _test_session_branch(expect: Callable) -> void:
	var facts: Dictionary = _facts()
	facts["workId"] = "third-winter"
	facts["scenarioId"] = S09
	var opened: Dictionary = LocalSession.open(facts, 21.0)
	expect.call(opened.ok, "09 会话分支可打开")
	if not opened.ok:
		return
	var view: Dictionary = opened.value.view()
	expect.call(str(view.get("actor", "")) == "axis", "09 会话投影行动方为轴心")
	var command: Dictionary = opened.value.dispatch({"kind": "command", "seat": "axis",
		"action": {"type": "setup-place", "stepId": "place:u-place", "hex": "D10.30"}})
	expect.call(command.ok, "09 会话可提交初设放置")
	var placed := false
	for row: Dictionary in (command.value.get("roster", []) as Array):
		if str(row.get("id", "")) == "u-place" and str(row.get("hex", "")) == "D10.30":
			placed = true
	expect.call(command.ok and placed, "09 会话返回放置后的新投影")


static func _test_declarations(expect: Callable) -> void:
	var root := ProjectSettings.globalize_path("res://")
	var scenario := FileAccess.get_file_as_string(root + "../scenarios/%s/scenario.json" % S09)
	var scenario_data: Variant = JSON.parse_string(scenario)
	expect.call(scenario_data is Dictionary, "09 scenario.json 可读")
	if scenario_data is Dictionary:
		expect.call(str(scenario_data.get("status", "")) == "playable", "09 scenario.json 状态为 playable")
		expect.call((scenario_data.get("provides", []) as Array).has("reinforcements"), "09 provides 含 reinforcements")
		expect.call(str(scenario_data.get("data", {}).get("fingerprint", "")) != "pending", "09 指纹已做实")
	var menu := FileAccess.get_file_as_string("res://scripts/menu.gd")
	var entry := menu.find('"id": "09-kirovograd-armor-defense"')
	expect.call(entry >= 0, "09 菜单登记剧本")
	if entry >= 0:
		var window := menu.substr(entry, 420)
		expect.call(window.contains('"bridge": "interactive"'), "09 菜单入口为 interactive")
	var session := FileAccess.get_file_as_string("res://scripts/session/local_session.gd")
	expect.call(session.contains("Kirovograd"), "09 会话分支已接入 local_session")


## 回合骨架夹具：两条苏军步行、一枚被扣 29 坦克军、一枚履带，外加轴心占位与具象补给站。
static func _movement_facts() -> Dictionary:
	var sov := _unit("land:id:3", "soviet", "D14.30")
	var held := _unit("land:id:29", "soviet", "D13.30")
	var mech := _unit("land:id:31", "soviet", "D15.30")
	mech.mobility = "track"
	mech.allowance = 6
	var axis := _unit("land:id:1", "axis", "D10.30")
	var hexes := ["D10.30", "D13.23", "D13.30", "D13.31", "D14.30", "D14.31", "D14.32",
		"D15.30", "D15.31", "D16.28"]
	var terrains := {}
	for hex: String in hexes:
		terrains[hex] = ["Open"]
	return {
		"scenarioId": S09, "rulesVersion": "4.3", "requiredSeriesRules": [],
		"opening": {
			"units": {"u-sov": sov, "u-held": held, "u-mech": mech, "u-axis": axis},
			"availableUnits": {}, "pieces": [],
			"dumps": {"supply:soviet:D15.30": {"side": "soviet", "tokens": 4,
				"location": "on-map", "hex": "D15.30"}},
			"alertPool": [], "alertProfiles": {},
			"weather": {"ground": "freeze", "flight": "limited"},
			"first": "soviet",
			"dates": ["1944-01-05", "1944-01-08", "1944-01-12", "1944-01-15", "1944-01-19"],
		},
		"setup": {
			"order": ["axis", "soviet"], "kirovogradHex": "D16.28",
			"steps": [
				{"id": "confirm:axis", "side": "axis", "kind": "confirm"},
				{"id": "confirm:soviet", "side": "soviet", "kind": "confirm"},
			],
		},
		"hexIds": hexes,
		"deployment": {"airBases": []},
		"view": {
			"scenario": {"title": "基洛沃格勒装甲防御", "turns": 5, "first": "soviet"},
			"dates": ["1944-01-05", "1944-01-08", "1944-01-12", "1944-01-15", "1944-01-19"],
			"catalog": {"definitions": {
				"land:id:1": {"name": "Axis 1", "side": "axis", "kind": "land", "re": 2, "faces": {}},
				"land:id:3": {"name": "Sov Rifle", "side": "soviet", "kind": "land", "re": 2, "faces": {}},
				"land:id:29": {"name": "Sov 29.Tk 25 Tk Bde", "side": "soviet", "kind": "land",
					"re": 1, "faces": {}},
				"land:id:31": {"name": "Sov Mech", "side": "soviet", "kind": "land", "re": 1, "faces": {}},
			}, "markers": {}},
			"mapGraph": {
				"neighbors": {
					"D10.30": [], "D13.23": [],
					"D13.30": ["D13.31"], "D13.31": ["D13.30"],
					"D14.30": ["D14.31"], "D14.31": ["D14.30", "D14.32"], "D14.32": ["D14.31"],
					"D15.30": ["D15.31"], "D15.31": ["D15.30"], "D16.28": [],
				},
				"terrains": terrains,
				"edges": {"D13.30|D13.31": {}, "D14.30|D14.31": {}, "D14.31|D14.32": {},
					"D15.30|D15.31": {}},
			},
			"supplySources": {"axis": ["D10.30"], "soviet": ["D15.30"]},
			"reinforcement": {"entryHex": "D13.23", "schedule": {"1": {
				"axis": [{"id": "r1", "definition": "land:id:1", "side": "axis"}], "soviet": []}}},
		},
	}


static func _test_turn_flow(expect: Callable) -> void:
	var facts: Dictionary = _movement_facts()
	var record: Dictionary = KirovogradOpening.create_record(facts, 21.0).value
	for step: Dictionary in facts.setup.steps:
		var outcome: Dictionary = _submit(record, str(step.side),
			{"type": "setup-confirm", "stepId": str(step.id)}, facts, str(step.id))
		expect.call(outcome.ok, "09 回合骨架初设 · %s" % step.id)
		if not outcome.ok:
			return
		record = outcome.value.record
	var weather: Dictionary = _submit(record, "soviet", {"type": "determine-campaign-weather"}, facts, "w")
	expect.call(weather.ok, "09 回合骨架确定天气")
	if not weather.ok:
		return
	record = weather.value.record
	var early: Dictionary = _submit(record, "soviet",
		{"type": "ground-move", "unitId": "u-sov", "path": ["D14.31"]}, facts, "early")
	expect.call(str(early.get("errorCode", "")) == "movement_phase", "09 整备前拒绝移动")
	var refit: Dictionary = _submit(record, "soviet", {"type": "complete-refit"}, facts, "refit")
	expect.call(refit.ok and str(refit.value.record.state.cursor.phase) == "reinforcement",
		"09 飞机整备收口进入增援")
	if not refit.ok:
		return
	record = refit.value.record
	var reinforce: Dictionary = _submit(record, "soviet", {"type": "complete-reinforcement"}, facts, "reinforce")
	expect.call(reinforce.ok and str(reinforce.value.record.state.cursor.phase) == "movement",
		"09 苏军无增援，收口进入移动")
	if not reinforce.ok:
		return
	record = reinforce.value.record
	var move: Dictionary = _submit(record, "soviet",
		{"type": "ground-move", "unitId": "u-sov", "path": ["D14.31"]}, facts, "move")
	expect.call(move.ok, "09 步行单位可走一格")
	if not move.ok:
		return
	record = move.value.record
	expect.call(str(record.state.units["u-sov"].hex) == "D14.31", "09 走子写回盘面格")
	expect.call((record.state.moved as Array).has("u-sov"), "09 走子记入本阶段已动")
	var spent: Dictionary = _submit(record, "soviet",
		{"type": "ground-move", "unitId": "u-sov", "path": ["D14.30"]}, facts, "spent")
	expect.call(str(spent.get("errorCode", "")) == "movement_spent", "09 同一单位本阶段不能再走")
	var held: Dictionary = _submit(record, "soviet",
		{"type": "ground-move", "unitId": "u-held", "path": ["D13.31"]}, facts, "held")
	expect.call(str(held.get("errorCode", "")) == "movement_hold", "09 未释放的 29 坦克军不能移动")
	var dry: Dictionary = _submit(record, "soviet",
		{"type": "ground-move", "unitId": "u-mech", "path": ["D15.31"]}, facts, "mech")
	expect.call(str(dry.get("errorCode", "")) == "movement_fuel", "09 履带未加油不能移动")
	var fuel: Dictionary = _submit(record, "soviet",
		{"type": "fuel-campaign-unit", "unitId": "u-mech", "sourceKey": "dump:D15.30"}, facts, "fuel")
	expect.call(fuel.ok, "09 履带可从具象补给站加油")
	if not fuel.ok:
		return
	record = fuel.value.record
	expect.call(record.state.units["u-mech"].fueled == true, "09 加油后履带记 fueled")
	expect.call(int(record.state.supplyDumps.soviet.get("D15.30", 0)) == 3, "09 加油从补给站扣 1T")
	var moved: Dictionary = _submit(record, "soviet",
		{"type": "ground-move", "unitId": "u-mech", "path": ["D15.31"]}, facts, "mech-move")
	expect.call(moved.ok, "09 加油后的履带可移动")
	if not moved.ok:
		return
	record = moved.value.record
	var stopped: Dictionary = _submit(record, "soviet", {"type": "complete-movement"}, facts, "end")
	expect.call(stopped.ok and str(stopped.value.record.state.cursor.phase) == "supply",
		"09 结束移动进入补给入口")


static func _test_supply(expect: Callable) -> void:
	var facts: Dictionary = _movement_facts()
	var record: Dictionary = KirovogradOpening.create_record(facts, 21.0).value
	for step: Dictionary in facts.setup.steps:
		var setup: Dictionary = _submit(record, str(step.side),
			{"type": "setup-confirm", "stepId": str(step.id)}, facts, str(step.id))
		if not setup.ok:
			expect.call(false, "09 补给用例初设失败")
			return
		record = setup.value.record
	for action: Dictionary in [{"type": "determine-campaign-weather"},
			{"type": "complete-refit"}, {"type": "complete-reinforcement"},
			{"type": "complete-movement"}]:
		var outcome: Dictionary = _submit(record, "soviet", action, facts,
			"sup-" + str(action.type))
		expect.call(outcome.ok, "09 补给前推进 · %s" % str(action.type))
		if not outcome.ok:
			return
		record = outcome.value.record
	expect.call(str(record.state.cursor.phase) == "supply", "09 结束移动进入补给")
	var early: Dictionary = _submit(record, "soviet",
		{"type": "complete-campaign-supply"}, facts, "sup-early")
	expect.call(str(early.get("errorCode", "")) == "campaign_supply_recovery_open",
		"09 内部补给恢复前不能收口")
	var recovery: Dictionary = _submit(record, "soviet",
		{"type": "complete-campaign-stock-recovery"}, facts, "sup-recovery")
	expect.call(recovery.ok, recovery.get("errorMessage", "09 可完成内部补给恢复"))
	if not recovery.ok:
		return
	record = recovery.value.record
	var stage: Dictionary = SupplyStage.view(record.state, facts, "soviet")
	expect.call(str(stage.get("segment", "")) == "trace-and-feeding",
		"09 恢复后进入 trace/喂食段")
	var picks := 0
	while picks < 20:
		var pending: Array = stage.get("pending", [])
		if pending.is_empty():
			break
		var entry: Dictionary = pending[0]
		var chosen: Dictionary = _submit(record, "soviet",
			{"type": "choose-campaign-formation-trace", "formation": str(entry.formation),
				"anchor": str(entry.anchor)}, facts, "sup-anchor-%d" % picks)
		expect.call(chosen.ok, "09 可选编队 trace 锚点")
		if not chosen.ok:
			return
		record = chosen.value.record
		picks += 1
		stage = SupplyStage.view(record.state, facts, "soviet")
	var checked: Dictionary = _submit(record, "soviet",
		{"type": "check-campaign-attrition"}, facts, "sup-check")
	expect.call(checked.ok, checked.get("errorMessage", "09 可检查缺补给损耗"))
	if not checked.ok:
		return
	record = checked.value.record
	for item: Dictionary in record.state.supplyPhase.attrition:
		if item.get("assigned") == true:
			continue
		var allocation := []
		var left := int(item.losses)
		for raw: Variant in item.units:
			if left <= 0:
				break
			var id := str(raw)
			var unit: Dictionary = record.state.opening.units[id]
			var steps := maxi(1, int(unit.get("printedSteps", 1))) - int(unit.get("stepsLost", 0))
			var take := mini(steps, left)
			allocation.append({"unitId": id, "steps": take})
			left -= take
		var assigned: Dictionary = _submit(record, "soviet",
			{"type": "assign-campaign-attrition", "hex": str(item.hex),
				"allocation": allocation}, facts, "sup-assign-" + str(item.hex))
		expect.call(assigned.ok, assigned.get("errorMessage", "09 可分配断补损耗"))
		if not assigned.ok:
			return
		record = assigned.value.record
	var closed: Dictionary = _submit(record, "soviet",
		{"type": "complete-campaign-supply"}, facts, "sup-close")
	expect.call(closed.ok and str(closed.value.record.state.cursor.phase) == "reaction",
		"09 补给收口后停在 reaction 入口")
	if not closed.ok:
		return
	record = closed.value.record
	var after: Dictionary = _submit(record, "soviet",
		{"type": "ground-move", "unitId": "u-sov", "path": ["D14.31"]}, facts, "sup-after")
	expect.call(str(after.get("errorCode", "")) == "movement_phase",
		"09 补给后 ground-move 被拒（已不在移动阶段）")
	var unknown: Dictionary = _submit(record, "soviet",
		{"type": "reaction-move", "unitId": "u-sov", "path": ["D14.31"]}, facts, "sup-reaction")
	expect.call(str(unknown.get("errorCode", "")) == "unsupported_action",
		"09 reaction 动作尚未接入，明确拒绝")


static func _test_arrival_placement(expect: Callable) -> void:
	var facts: Dictionary = _movement_facts()
	var state := {
		"kind": "playing", "turn": 1,
		"when": {"date": "1944-01-05", "scenarioId": S09},
		"opening": {"units": {}, "dumps": {}}, "units": {},
		"cursor": {"phase": "reinforcement", "phasing": "axis", "first": "soviet"},
		"window": {"stage": "opening", "turn": 1, "side": "axis", "placed": []},
		"weather": {"ground": "freeze", "flight": "limited"}, "moved": [],
	}
	var record := {"state": state, "revision": 0, "receipts": []}
	var wrong: Dictionary = _submit(record, "axis",
		{"type": "place-arrival", "arrivalId": "r1", "hex": "D14.30"}, facts, "arr-wrong")
	expect.call(str(wrong.get("errorCode", "")) == "arrival_destination", "09 增援只能落到印刷入场格")
	var placed: Dictionary = _submit(record, "axis",
		{"type": "place-arrival", "arrivalId": "r1", "hex": "D13.23"}, facts, "arr")
	expect.call(placed.ok, "09 轴心增援可落到 D13.23")
	if not placed.ok:
		return
	expect.call(placed.value.record.state.units.has("r1"), "09 增援落子生成算子")
	expect.call((placed.value.record.state.window.placed as Array).has("r1"), "09 增援记入本回合已落位")
	var done: Dictionary = _submit(placed.value.record, "axis", {"type": "complete-reinforcement"}, facts, "arr-done")
	expect.call(done.ok and str(done.value.record.state.cursor.phase) == "movement",
		"09 落完增援后可进入移动")
