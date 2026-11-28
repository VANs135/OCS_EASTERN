extends RefCounted

## TS oracle replay through the authoritative native command log, then the actual local-session menu.
const JsonFile := preload("res://scripts/data/json_file.gd")
const ScorpionMatch := preload("res://works/third-winter/scenarios/08-korsun-pocket/scorpion_match.gd")
const SupplyPhase := preload("res://works/third-winter/rules/supply_phase.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const ScorpionView := preload("res://scripts/view/scorpion_view.gd")
const Logistics := preload("res://scripts/rules/series/ground_logistics.gd")
const StockRecovery := preload("res://works/third-winter/rules/stock_recovery.gd")
const GroundMode := preload("res://works/third-winter/rules/ground_mode_actions.gd")


static func run(ctx: Dictionary) -> void:
	var bundle := _read("08-opening-data.json")
	var fixture := _read("08-logistics.json")
	ctx.expect.call(not bundle.is_empty() and not fixture.is_empty(), "08 后勤对照与数据包可读")
	if bundle.is_empty() or fixture.is_empty():
		return
	ctx.compare.call(fixture.fingerprint, bundle.fingerprint, "后勤向量与运行数据同指纹")
	for scenario: Dictionary in fixture.scenarios:
		_replay(ctx, scenario, bundle)
	_menu(ctx, fixture.scenarios[0].base, "A", "load-transport", bundle)
	var stock: Dictionary = {}
	for scenario: Dictionary in fixture.scenarios:
		if scenario.name == "stocks-two-levels":
			stock = scenario.base
	_menu(ctx, stock, "division", "recover-internal-stocks", bundle)
	_guards(ctx, fixture.scenarios[0].base, stock, bundle)
	_move_menu(ctx, fixture.scenarios, bundle)
	_recovery_choices(ctx, stock, bundle)
	ctx.expect.call(Logistics.transport_handling_cost(45) == 5, "OCS v4.3 §13.2f：45 MA 每次装卸花 5 MP")
	ctx.expect.call(Logistics.transport_handling_cost(10) == 1, "OCS v4.3 §13.2f：10 MA 每次装卸花 1 MP")


static func _replay(ctx: Dictionary, scenario: Dictionary, data: Dictionary) -> void:
	var record := {"state": scenario.base.duplicate(true), "revision": 0, "receipts": []}
	for row: Dictionary in scenario.steps:
		var label := "%s · %s" % [scenario.name, row.command.id]
		var snapshot: Dictionary = record.duplicate(true)
		var command: Dictionary = row.command.duplicate(true)
		command.expectedRevision = int(command.expectedRevision)
		var result := ScorpionMatch.submit(record, str(row.actor), command, data)
		ctx.expect.call(bool(result.get("ok")) == bool(row.accepted),
			label + " 接受/拒绝 · " + str(result.get("errorCode", "")))
		ctx.compare.call(record, snapshot, label + " 原记录保持不变")
		if result.ok:
			record = result.value.record
			var duplicate := ScorpionMatch.submit(record, str(row.actor), command, data)
			ctx.expect.call(duplicate.ok and duplicate.value.duplicate, label + " 同 ID 仅回执")
			if duplicate.ok:
				ctx.compare.call(duplicate.value.record, record, label + " 重试不重复搬运或支付")
			var stale: Dictionary = command.duplicate(true)
			stale.id += ":stale"
			var rejected := ScorpionMatch.submit(record, str(row.actor), stale, data)
			ctx.expect.call(not rejected.ok and rejected.get("errorCode") == "stale_revision", label + " 旧修订拒绝")
		ctx.compare.call(int(record.revision), int(row.revision), label + " 修订与 TS 一致")
		var actual := _slice(record.state, data)
		var difference := _difference(actual, row.expected, "")
		if not difference.is_empty():
			printerr(label + " 差异 " + difference)
		ctx.compare.call(actual, row.expected, label + " 盘面/MP/内储/骰序与 TS 一致")
		var before_query: Dictionary = record.duplicate(true)
		ScorpionView.menu_entries(record.state, str(row.actor), {}, data)
		ctx.compare.call(record, before_query, label + " 菜单查询不改权威记录")


static func _slice(state: Dictionary, data: Dictionary) -> Dictionary:
	return {"units": state.units, "dumps": state.dumps, "moved": state.moved,
		"groundActivity": state.get("groundActivity"), "cursor": state.cursor, "rng": state.rng,
		"supply": state.get("supply"),
		"decision": SupplyPhase.decision(state, "soviet", data) if state.cursor.phase == "supply" else null}


static func _menu(ctx: Dictionary, state: Dictionary, id: String, action_type: String, data: Dictionary) -> void:
	var session: RefCounted = LocalSession.new(data)
	session._record = {"state": state.duplicate(true), "revision": 0, "receipts": []}
	session._shown = session.project("soviet")
	var picked: Dictionary = session.dispatch({"kind": "select-unit", "unitId": id})
	ctx.expect.call(picked.ok, action_type + " 本地会话选子")
	if not picked.ok:
		return
	var control := {}
	for row: Dictionary in picked.value.get("menu", []):
		for action: Dictionary in row.get("actions", []):
			if action.get("type") == action_type:
				control = row
				break
		if not control.is_empty():
			break
	ctx.expect.call(not control.is_empty(), action_type + " 菜单提供完整命令")
	if control.is_empty():
		return
	var accepted: Dictionary = session.dispatch({"kind": "apply", "key": control.key, "revision": 0})
	ctx.expect.call(accepted.ok and session.revision() == 1, action_type + " 从菜单按键经会话成功结算")
	if accepted.ok:
		if action_type == "load-transport":
			ctx.expect.call(int(session.state().units[id].transportCargoTokens) > 0, "菜单装载写入运输货载")
		else:
			ctx.expect.call(session.state().units[id].get("internalStocks") != "exhausted", "菜单恢复改变部队储备")
	var before: Dictionary = session.record().duplicate(true)
	var stale: Dictionary = session.dispatch({"kind": "apply", "key": control.key, "revision": 0})
	ctx.expect.call(not stale.ok, action_type + " 旧菜单拒绝重复支付")
	ctx.compare.call(session.record(), before, action_type + " 旧菜单不改盘面/骰序/回执")


static func _guards(ctx: Dictionary, transport: Dictionary, stocks: Dictionary, data: Dictionary) -> void:
	var record := {"state": transport.duplicate(true), "revision": 0, "receipts": []}
	for bad: Variant in ["1", null, true, 0.5]:
		var snapshot: Dictionary = record.duplicate(true)
		var result := ScorpionMatch.submit(record, "soviet", {"id": "invalid:" + str(bad), "expectedRevision": 0,
			"action": {"type": "load-transport", "unitId": "A", "tokens": bad}}, data)
		ctx.expect.call(not result.ok, "拒绝非整数补给数量 " + str(bad))
		ctx.compare.call(record, snapshot, "非法数量不改记录")
	var late: Dictionary = stocks.duplicate(true)
	late.supply.fed = ["other"]
	var rejected := StockRecovery.recover(late, "soviet", {"unitId": "division",
		"payments": [{"dumpId": "soviet:hex:s1.14", "tokens": 4}]}, data)
	ctx.expect.call(not rejected.ok, "给养后不能倒回部队储备恢复")
	var preview: Dictionary = stocks.duplicate(true)
	var plan := StockRecovery.plan(stocks, data)
	ctx.expect.call(plan.kind == "required" and not plan.unitIds.is_empty(), "恢复义务只查询有能力恢复的本方单位")
	ctx.compare.call(stocks, preview, "恢复义务预演不扣补给")
	var empty := stocks.duplicate(true)
	empty.dumps = {}
	ctx.expect.call(StockRecovery.plan(empty, data).kind == "settled", "无可用补给时恢复不阻塞")
	var oriented: Variant = GroundMode.project_face(stocks.units.division, str(stocks.units.division.definition), "move", data)
	ctx.expect.call(oriented is Dictionary and oriented.get("internalStocks") == "exhausted", "换面保留部队储备档位")


## 侧栏移动行回归：reaction 阶段 released 运输、已移动暂停运输续走、已移动战斗算子不出行。
static func _move_menu(ctx: Dictionary, scenarios: Array, data: Dictionary) -> void:
	var reaction: Dictionary = {}
	var chain: Dictionary = {}
	for scenario: Dictionary in scenarios:
		if scenario.name == "next-phase":
			reaction = scenario.base
		elif scenario.name == "transport-chain":
			chain = scenario.base
	if reaction.is_empty() or chain.is_empty():
		ctx.expect.call(false, "移动菜单回归基座可读")
		return
	var rows: Array = ScorpionView.menu_entries(reaction, "soviet", {"unitId": "A", "hex": "s2.14"}, data)
	ctx.expect.call(_has_move(rows, "A"), "反应阶段 released 运输出移动行")
	var record := {"state": chain.duplicate(true), "revision": 0, "receipts": []}
	for action: Dictionary in [{"type": "load-transport", "unitId": "A", "tokens": 4},
			{"type": "ground-move", "unitId": "A", "path": ["s2.14"]}]:
		var result := ScorpionMatch.submit(record, "soviet", {"id": "menu:" + str(action.type) + ":" + str(action.unitId),
			"expectedRevision": record.revision, "action": action}, data)
		ctx.expect.call(result.ok, "移动菜单回归前置命令 " + str(action.type) + " " + str(action.unitId))
		if not result.ok:
			return
		record = result.value.record
	var paused: Array = ScorpionView.menu_entries(record.state, "soviet", {"unitId": "A", "hex": "s1.14"}, data)
	ctx.expect.call(_has_move(paused, "A"), "暂停运输在已移动后仍出续走移动行")
	var tank_move := ScorpionMatch.submit(record, "soviet", {"id": "menu:ground-move:tank",
		"expectedRevision": record.revision, "action": {"type": "ground-move", "unitId": "tank",
			"path": ["s2.13"], "fuelDumpId": "soviet:hex:s2.14"}}, data)
	ctx.expect.call(tank_move.ok, "移动菜单回归前置命令 ground-move tank")
	if not tank_move.ok:
		return
	record = tank_move.value.record
	## 单槽 groundActivity.transport 被他单位移动清除是 TS oracle 锁定语义（transport-chain 第 7 步），此处只核对视图同口径。
	var cleared: Array = ScorpionView.menu_entries(record.state, "soviet", {"unitId": "A", "hex": "s1.14"}, data)
	ctx.expect.call(not _has_move(cleared, "A"), "单槽被清除后暂停运输不再出续走行（锁定语义）")
	var spent: Array = ScorpionView.menu_entries(record.state, "soviet", {"unitId": "tank", "hex": "s2.14"}, data)
	ctx.expect.call(not _has_move(spent, "tank"), "已移动战斗算子不出移动行")


static func _has_move(rows: Array, id: String) -> bool:
	for row: Dictionary in rows:
		for action: Dictionary in row.get("actions", []):
			if action.get("type") == "ground-move" and action.get("unitId") == id:
				return true
	return false


## 强制恢复回归：选中无关算子时主行动清单仍给出恢复行，且预览不扣补给。
static func _recovery_choices(ctx: Dictionary, stock: Dictionary, data: Dictionary) -> void:
	if stock.is_empty():
		ctx.expect.call(false, "储备恢复回归基座可读")
		return
	var snapshot: Dictionary = stock.duplicate(true)
	var rows: Array = ScorpionView.playing_choices(stock, "soviet", {"unitId": "other"}, data)
	var found := false
	for row: Dictionary in rows:
		if row.get("type") == "recover-internal-stocks" and row.get("unitId") == "division":
			found = true
	ctx.expect.call(found, "选中无关算子时强制恢复仍进入主行动清单")
	ctx.compare.call(stock, snapshot, "恢复行动预览不扣补给")


static func _read(name: String) -> Dictionary:
	var path := (ProjectSettings.globalize_path("res://").trim_suffix("/") + "/../../../dist/godot/" + name).simplify_path()
	var result: Dictionary = JsonFile.read(path)
	return result.value.document if result.ok else {}


static func _difference(actual: Variant, expected: Variant, path: String) -> String:
	if actual is Dictionary and expected is Dictionary:
		var keys: Dictionary = actual.duplicate()
		for key: Variant in expected:
			keys[key] = true
		for key: Variant in keys:
			var found := _difference(actual.get(key), expected.get(key), path + "." + str(key))
			if not found.is_empty():
				return found
		return ""
	if actual is Array and expected is Array:
		if actual.size() != expected.size():
			return path + " length " + str(actual.size()) + " != " + str(expected.size())
		for index in actual.size():
			var found := _difference(actual[index], expected[index], path + "[%d]" % index)
			if not found.is_empty():
				return found
		return ""
	if actual != expected:
		return path + " " + JSON.stringify(actual) + " != " + JSON.stringify(expected)
	if JSON.stringify(actual, "", true, true) != JSON.stringify(expected, "", true, true):
		return path + " encoding " + JSON.stringify(actual, "", true, true) + " != " + JSON.stringify(expected, "", true, true)
	return ""
