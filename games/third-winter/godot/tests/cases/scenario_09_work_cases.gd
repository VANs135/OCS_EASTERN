extends RefCounted

## TTW S09 基洛沃格勒装甲防御 — 作品层接线用例。
## 覆盖：原生初设记录、八步初设计划（放置/抽签/确认）、首回合规定天气、会话分支与菜单声明。

const KirovogradMatch := preload("res://works/third-winter/scenarios/09-kirovograd-armor-defense/kirovograd_match.gd")
const KirovogradOpening := preload("res://works/third-winter/scenarios/09-kirovograd-armor-defense/opening.gd")
const KirovogradView := preload("res://scripts/view/kirovograd_view.gd")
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
