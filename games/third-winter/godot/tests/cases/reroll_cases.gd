extends RefCounted
const JsonFile := preload("res://scripts/data/json_file.gd")
const Match := preload("res://works/third-winter/scenarios/08-korsun-pocket/scorpion_match.gd")
const Compare := preload("res://tests/cases/logistics_cases.gd")
const Session := preload("res://scripts/session/local_session.gd")
const View := preload("res://scripts/view/scorpion_view.gd")

static func run(ctx: Dictionary) -> void:
	var bundle := _read("08-opening-data.json")
	var fixture := _read("08-reroll.json")
	ctx.expect.call(not fixture.is_empty(), "重掷 oracle 可读")
	if fixture.is_empty():
		return
	ctx.compare.call(fixture.fingerprint, bundle.fingerprint, "重掷同指纹")
	_menu_and_corruption(ctx, fixture.scenarios[0], bundle)
	for scenario: Dictionary in fixture.scenarios:
		if str(scenario.get("name", "")) == "air-flak":
			_menu_and_corruption(ctx, scenario, bundle)
			ctx.expect.call(str(scenario.steps[0].expected.reroll.current.site.kind) == "flak",
				"08 空军 Flak 骰进入重掷窗口")
			ctx.expect.call(scenario.steps[0].expected.rerollHolder == "soviet",
				"08 空军重掷窗口归持有方")
		if str(scenario.get("name", "")) == "air-combat":
			var saw_air_combat := false
			for step: Dictionary in scenario.steps:
				var reroll: Variant = step.expected.get("reroll")
				if reroll is Dictionary \
						and str((reroll.get("current", {}) as Dictionary).get("site", {}).get("kind", "")) == "air-combat":
					saw_air_combat = true
			ctx.expect.call(saw_air_combat, "08 空军空战骰进入重掷窗口")
		var record := {"state": scenario.base.duplicate(true), "revision": 0, "receipts": []}
		for step: Dictionary in scenario.steps:
			var before := record.duplicate(true)
			var command: Dictionary = step.command.duplicate(true)
			command.expectedRevision = int(command.expectedRevision)
			var result := Match.submit(record, str(step.actor), command, bundle)
			ctx.expect.call(result.ok, scenario.name + " 重掷命令 " + str(result.get("errorCode")))
			ctx.compare.call(record, before, "重掷不改输入")
			if not result.ok:
				break
			record = result.value.record
			# JSON numbers share one representation in the TS fixtures.
			var actual: Dictionary = JsonFile._normalize_numbers(_slice(record.state).duplicate(true))
			var diff: String = Compare._difference(actual, step.expected, "")
			if not diff.is_empty():
				printerr(str(command.id) + " " + diff)
			ctx.compare.call(actual, step.expected, scenario.name + " 骰序/盘面/窗口 TS 差分")
			var retry := Match.submit(record, str(step.actor), command, bundle)
			ctx.expect.call(retry.ok and retry.value.duplicate, "重掷重试只回执")
			if record.state.get("reroll") is Dictionary:
				var holder := str(record.state.rerollHolder)
				var wrong := "axis" if holder == "soviet" else "soviet"
				var snapshot := record.duplicate(true)
				var denied := Match.submit(record, wrong, {"id": "wrong:" + str(record.revision), "expectedRevision": record.revision,
					"action": {"type": "resolve-reroll", "decision": "keep"}}, bundle)
				ctx.expect.call(not denied.ok, "错方不能应答")
				var blocked := Match.submit(record, holder, {"id": "blocked:" + str(record.revision), "expectedRevision": record.revision,
					"action": {"type": "complete-combat"}}, bundle)
				ctx.expect.call(not blocked.ok, "待决不能绕过")
				ctx.compare.call(record, snapshot, "错误应答保留盘面和骰序")
				ctx.expect.call(View.decision_side(record.state) == holder, "行动方转为持有方")
				ctx.expect.call(View.menu_entries(record.state, holder, {}, bundle).size() == 2, "持有方有保留/重掷两项")
				var holder_view := View.project(record, {}, bundle, holder)
				var other_view := View.project(record, {}, bundle, wrong)
				ctx.expect.call(holder_view.get("menu", []).size() == 2 and holder_view.get("actions", []).is_empty(),
					"持有方投影仅提供应答")
				ctx.expect.call(other_view.get("menu", []).is_empty() and other_view.get("actions", []).is_empty(),
					"另一方投影无应答菜单")

static func _slice(state: Dictionary) -> Dictionary:
	return {"combat": state.get("combat"), "rng": state.rng, "units": state.units, "dumps": state.dumps,
				"reroll": state.get("reroll"), "rerollHolder": state.get("rerollHolder"), "rerollHistory": state.get("rerollHistory", []),
		"barrage": state.get("barrage"), "barrageHistory": state.get("barrageHistory", []),
		"window": state.get("window"), "pax": state.get("pax", {}), "supply": state.get("supply"),
		"arrival": state.get("arrival"), "pieces": state.get("pieces", []),
		"airMission": state.get("airMission"), "airHistory": state.get("airHistory", []),
		"trainbusting": state.get("trainbusting", []), "airfieldCapacityChoice": state.get("airfieldCapacityChoice")}

static func _read(name: String) -> Dictionary:
	var path := (ProjectSettings.globalize_path("res://") + "/../../../dist/godot/" + name).simplify_path()
	var result: Dictionary = JsonFile.read(path)
	return result.value.document if result.ok else {}


static func _menu_and_corruption(ctx: Dictionary, scenario: Dictionary, bundle: Dictionary) -> void:
	var record := {"state": scenario.base.duplicate(true), "revision": 0, "receipts": []}
	var opening: Dictionary = scenario.steps[0].command.duplicate(true)
	opening.expectedRevision = 0
	var offered := Match.submit(record, str(scenario.steps[0].actor), opening, bundle)
	if not offered.ok:
		ctx.expect.call(false, "菜单测试建立重掷窗口")
		return
	record = offered.value.record
	var session: RefCounted = Session.new(bundle)
	session._record = record.duplicate(true)
	session._shown = session.project(str(record.state.rerollHolder))
	var controls: Array = session.view().get("menu", [])
	ctx.expect.call(controls.size() == 2, "本地投影有重掷按钮")
	if not controls.is_empty():
		var result: Dictionary = session.dispatch({"kind": "apply", "key": controls[0].key, "revision": record.revision})
		ctx.expect.call(result.ok and session.revision() == 2, "菜单保留骰面通过正常会话重放")
	var malformed := record.duplicate(true)
	malformed.state.reroll.accepted = [malformed.state.reroll.current.duplicate(true)]
	malformed.state.reroll.accepted[0].before = -1
	var snapshot := malformed.duplicate(true)
	var failed := Match.submit(malformed, str(malformed.state.rerollHolder), {
		"id": "corrupt", "expectedRevision": malformed.revision,
		"action": {"type": "resolve-reroll", "decision": "keep"}}, bundle)
	ctx.expect.call(not failed.ok and failed.get("errorCode") == "reroll_sequence", "拒绝损坏的已确认骰序")
	ctx.compare.call(malformed, snapshot, "坏骰序保留原记录")
	var invalid := Match.submit(record, str(record.state.rerollHolder), {"id": "invalid", "expectedRevision": record.revision,
		"action": {"type": "resolve-reroll", "decision": "other"}}, bundle)
	ctx.expect.call(not invalid.ok, "拒绝未知重掷选项")
