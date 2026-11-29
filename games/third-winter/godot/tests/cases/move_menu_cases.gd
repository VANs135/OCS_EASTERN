extends RefCounted

## 移动阶段侧栏走子：`scorpion_view._append_move_menu` 的行必须与「原始地形/阻挡」推出的可达邻格
## 一致——两步各自独立算（视图走 GroundMove.check，用例走 TerrainCost + 敌情），任何漂移都会红。

const JsonFile := preload("res://scripts/data/json_file.gd")
const ScorpionView := preload("res://scripts/view/scorpion_view.gd")
const ScorpionMatch := preload("res://works/third-winter/scenarios/08-korsun-pocket/scorpion_match.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")
const SpPayment := preload("res://works/third-winter/rules/sp_payment.gd")
const Fuel := preload("res://works/third-winter/rules/fuel.gd")
const GroundMove := preload("res://works/third-winter/rules/ground_move.gd")
const PhaseFlow := preload("res://works/third-winter/rules/phase_flow.gd")

const OPENING_REL := "../../../dist/godot/08-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := _read_json(OPENING_REL)
	if bundle.is_empty():
		expect.call(false, "08 数据包可读（移动侧栏）")
		return
	var opening: Dictionary = bundle.get("opening", {})
	var state := {
		"kind": "playing",
		"turn": {"number": 1, "weather": {"ground": "freeze", "flight": "clear"}},
		"cursor": {"turn": 1, "phasing": "axis", "phase": "movement", "retention": 0},
		"units": (opening.get("units", {}) as Dictionary).duplicate(true),
		"dumps": (opening.get("dumps", {}) as Dictionary).duplicate(true),
		"pieces": [],
		"moved": [],
		"railControl": {},
		"rng": {"seed": 19440126, "state": 3682571752, "drawCount": 0},
	}
	var blocked := _blocked_hexes(state, bundle, "axis")
	var picked := _pick_unit(state, bundle, blocked)
	if picked.is_empty():
		expect.call(false, "初设里有能在移动阶段走一格的轴心步兵")
		return
	var unit_id := str(picked.get("id", ""))
	var from := str(picked.get("hex", ""))
	var expected: Array = _expected_targets(bundle, picked, from, blocked)
	expect.call(expected.size() > 0, "样例单位至少有一个可达邻格")
	var menu: Array = ScorpionView.menu_entries(state, "axis", {"unitId": unit_id, "hex": str(expected[0])}, bundle)
	var offers: Array = _move_offers(menu)
	expect.call(offers.size() == 1 and str((offers[0].get("path", []) as Array)[0]) == str(expected[0]),
		"点可达邻格给出唯一移动行 · %s" % str(expected[0]))
	## 点不可达的邻格与点自身格都不出移动行。
	var blocked_neighbor := _blocked_neighbor(state, bundle, picked, blocked)
	if not blocked_neighbor.is_empty():
		var blocked_menu: Array = ScorpionView.menu_entries(state, "axis",
			{"unitId": unit_id, "hex": blocked_neighbor}, bundle)
		expect.call(_move_offers(blocked_menu).is_empty(), "点被挡邻格不列移动行 · " + blocked_neighbor)
	var own_menu: Array = ScorpionView.menu_entries(state, "axis", {"unitId": unit_id, "hex": from}, bundle)
	expect.call(_move_offers(own_menu).is_empty(), "点自身格不列移动行")
	for hex: String in expected:
		var res := _submit(state, bundle, {"type": "ground-move", "unitId": unit_id, "path": [hex]})
		expect.call(bool(res.get("ok", false)), "侧栏行可直接提交 · %s → %s %s"
			% [from, hex, str(res.get("errorCode", ""))])
		if not res.get("ok", false):
			break
	## 已动过的算子不再列行。
	var spent := state.duplicate(true)
	(spent["moved"] as Array).append(unit_id)
	var spent_menu: Array = ScorpionView.menu_entries(spent, "axis", {"unitId": unit_id, "hex": str(expected[0])}, bundle)
	expect.call(_move_offers(spent_menu).is_empty(), "已移动算子不列移动行")
	## 解冻天气（非 freeze）不列行，规则也会拒。
	var thaw := state.duplicate(true)
	(thaw["turn"]["weather"] as Dictionary)["ground"] = "thaw"
	var thaw_menu: Array = ScorpionView.menu_entries(thaw, "axis", {"unitId": unit_id, "hex": str(expected[0])}, bundle)
	expect.call(_move_offers(thaw_menu).is_empty(), "解冻天气不列移动行")
	_capture_on_entry(ctx, bundle, state.duplicate(true), blocked)
	_fuel_rows(ctx, bundle, state, blocked)
	_trainbusting_movement(ctx, bundle, state, blocked)
	_trainbusting_cleanup(ctx, bundle, state)
	_hedgehog_markers(ctx, bundle, state)


## OCS 16.0 — 盘面工事等级要画成标记，等级和归属都不能丢。
static func _hedgehog_markers(ctx: Dictionary, bundle: Dictionary, state: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var hex := "s15.14"
	var marked: Dictionary = state.duplicate(true)
	marked["hedgehogs"] = {hex: {"side": "axis", "level": 2}}
	var shown: Dictionary = {}
	for stack: Dictionary in ScorpionView.map_stacks(marked, bundle):
		if str(stack.get("hex", "")) != hex:
			continue
		for page: Array in stack.get("pages", []):
			for counter: Dictionary in page:
				if str(counter.get("id", "")) == "hedgehog:" + hex:
					shown = counter
	expect.call(not shown.is_empty() and str(shown.get("label", "")) == "轴心 2 级工事",
		"工事标记出现在地图 %s · %s" % [hex, str(shown.get("label", ""))])
	expect.call(not str(shown.get("asset", "")).is_empty(), "工事标记带印刷面")


## OCS 14.8b-c — 破路标记只妨碍对方：地面移动进格多付 1 MP，同一格多枚标记也只加一次。
static func _trainbusting_movement(ctx: Dictionary, bundle: Dictionary, state: Dictionary, blocked: Array) -> void:
	var expect: Callable = ctx.expect
	var picked := _pick_unit(state, bundle, blocked)
	if picked.is_empty():
		expect.call(false, "初设里有可移动单位，用于破路取费")
		return
	var unit_id := str(picked.get("id", ""))
	var from := str(picked.get("hex", ""))
	var targets := _expected_targets(bundle, picked, from, blocked)
	if targets.is_empty():
		expect.call(false, "破路取费需要至少一个可达邻格")
		return
	var target := str(targets[0])
	var base := GroundMove.check(state, "axis", unit_id, [target], bundle)
	if not base.ok or not (base.spent is int or base.spent is float):
		expect.call(false, "破路取费基线应是一步数值移动")
		return
	var marked := state.duplicate(true)
	marked["trainbusting"] = [{"hex": target, "side": "soviet"}]
	var with_marker := GroundMove.check(marked, "axis", unit_id, [target], bundle)
	expect.call(with_marker.ok and float(with_marker.spent) == float(base.spent) + 1.0,
		"敌方破路标记使进格多付 1 MP · %s → %s" % [base.spent, with_marker.spent])
	## 多枚同格标记不叠加。
	marked["trainbusting"] = [{"hex": target, "side": "soviet"}, {"hex": target, "side": "soviet"}]
	var doubled := GroundMove.check(marked, "axis", unit_id, [target], bundle)
	expect.call(doubled.ok and float(doubled.spent) == float(base.spent) + 1.0,
		"同格多枚破路标记仍只加 1 MP")
	## 自家标记不妨碍自家移动。
	marked["trainbusting"] = [{"hex": target, "side": "axis"}]
	var own := GroundMove.check(marked, "axis", unit_id, [target], bundle)
	expect.call(own.ok and float(own.spent) == float(base.spent),
		"己方破路标记不妨碍己方移动")
	# OCS 14.8b — 标记是盘面计数器，地图叠层要能画出来。
	marked["trainbusting"] = [{"hex": target, "side": "soviet"}]
	var shown := false
	for stack: Dictionary in ScorpionView.map_stacks(marked, bundle):
		for counter: Dictionary in (stack.get("pages", []) as Array)[0]:
			if str(counter.get("id", "")) == "trainbusting:soviet:" + target:
				shown = true
	expect.call(shown, "敌方破路标记出现在地图 %s 的叠层" % target)


## OCS 14.8d — 清理阶段移除对方放的破路标记，保留己方放的标记。
static func _trainbusting_cleanup(ctx: Dictionary, bundle: Dictionary, state: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var cleanup := state.duplicate(true)
	cleanup.cursor = {"turn": 1, "first": "axis", "phasing": "axis", "phase": "cleanup", "retention": 0}
	cleanup.turn = {"number": 1, "weather": {"ground": "freeze", "flight": "clear"},
		"step": {"kind": "player-turn"}}
	cleanup["trainbusting"] = [{"hex": "s5.12", "side": "axis"}, {"hex": "s5.11", "side": "soviet"}]
	var res: Dictionary = PhaseFlow.apply(cleanup, "axis", {"type": "complete-cleanup"}, bundle)
	expect.call(res.ok, "清理阶段可推进 · " + str(res.get("errorCode", "")))
	if not res.ok:
		return
	var kept: Array = res.value.get("trainbusting", [])
	expect.call(kept.size() == 1 and str((kept[0] as Dictionary).get("side", "")) == "axis",
		"清理移除对方破路标记、保留己方标记")


## 9.14 — 走到敌方补给堆格必须当场挂起夺取窗口，结算后堆消失、历史留痕。
static func _capture_on_entry(ctx: Dictionary, bundle: Dictionary, state: Dictionary, blocked: Array) -> void:
	var expect: Callable = ctx.expect
	var graph: Dictionary = bundle.get("view", {}).get("mapGraph", {})
	var neighbors: Dictionary = graph.get("neighbors", {})
	## 初设里未必有「攻击单位贴着敌堆」的局面，这里把一个合格单位摆到邻格、再在邻格放一堆敌方补给，
	## 只补局面不碰规则：刻意造出的正是 9.14「走进有敌堆的格」。
	for id: String in state.get("units", {}):
		var unit: Dictionary = state.units[id]
		if str(unit.get("side", "")) != "axis" or unit.get("attackCapable") != true \
				or unit.get("reserve") != null or int(unit.get("allowance", 0)) <= 0:
			continue
		for near: Variant in neighbors.get(str(unit.get("hex", "")), []):
			var target := str(near)
			if blocked.has(target) or (state.get("dumps", {}) as Dictionary).has("soviet:hex:" + target):
				continue
			var probe := state.duplicate(true)
			probe.units[id].fueled = true
			probe.dumps["soviet:hex:" + target] = {"side": "soviet", "tokens": 2, "location": "on-map"}
			if not GroundMove.check(probe, "axis", id, [target], bundle).ok:
				continue
			var res := _submit(probe, bundle, {"type": "ground-move", "unitId": id, "path": [target]})
			expect.call(bool(res.get("ok", false)), "踩敌堆的移动成功并挂起夺取 · "
				+ str(res.get("errorCode", "")))
			if not res.get("ok", false):
				return
			var next: Dictionary = res.value.record.state
			expect.call(next.get("capture") == null, "只有补给堆的夺取当场结清，不留待决窗口")
			expect.call(not (next.get("dumps", {}) as Dictionary).has("soviet:hex:" + target),
				"夺取后敌方补给堆立即消失")
			var history: Array = next.get("captureHistory", [])
			expect.call(history.size() == 1 and str((history[0] as Dictionary).get("hex", "")) == target
				and (history[0] as Dictionary).get("dump") != null, "夺取历史记下该格与补给堆结果")
			expect.call(next.get("moved", []).has(id), "进格夺取后算子仍计入本阶段已动")
			expect.call(str(next.units.get(id, {}).get("hex", "")) == target, "算子停在夺取格")
			return
	expect.call(false, "初设里找不到可贴着敌方补给堆的攻击单位")


## 机械面：需油单位只列带 `fuelDumpId` 的行，付 1T 后能走、油源少 1T；不需要油时回到普通行。
static func _fuel_rows(ctx: Dictionary, bundle: Dictionary, state: Dictionary, blocked: Array) -> void:
	var expect: Callable = ctx.expect
	var picked := _pick_fuel_unit(state, bundle, blocked)
	if picked.is_empty():
		expect.call(false, "初设里有需要付油的机械化战斗面算子，且至少一个油源可追")
		return
	var unit_id := str(picked.get("id", ""))
	var fuel_hex := str(picked.get("hex", ""))
	var menu: Array = ScorpionView.menu_entries(state, "axis", {"unitId": unit_id, "hex": fuel_hex}, bundle)
	var offers: Array = _move_offers(menu)
	expect.call(offers.size() > 0, "需油单位点可达邻格给出付油行")
	var plain := 0
	var fueled_rows := 0
	for act: Dictionary in offers:
		if act.get("fuelDumpId") != null:
			fueled_rows += 1
		else:
			plain += 1
	expect.call(fueled_rows > 0 and plain == 0, "需油单位不出无油普通行（付油 %d 条）" % fueled_rows)
	if fueled_rows == 0:
		return
	var row := {}
	for act: Dictionary in offers:
		if act.get("fuelDumpId") != null:
			row = act
			break
	var dump_id := str(row.get("fuelDumpId", ""))
	var before := int(SpPayment.new(state, "axis", bundle).source(dump_id).get("tokens", 0))
	var res := _submit(state, bundle, row)
	expect.call(bool(res.get("ok", false)), "付油并移动一次过 · " + str(res.get("errorCode", "")))
	if not res.get("ok", false):
		return
	var next: Dictionary = res.value.record.state
	var moved_unit: Dictionary = next.units.get(unit_id, {})
	expect.call(moved_unit.get("fueled") == true, "付油后算子标为 fueled")
	expect.call(str(moved_unit.get("hex", "")) == fuel_hex, "付油后算子停在目标格 · %s" % fuel_hex)
	if not dump_id.is_empty():
		var after := int(next.get("dumps", {}).get(dump_id, {}).get("tokens", 0))
		expect.call(after == before - 1, "油源扣 1T · %d → %d" % [before, after])
	## 已经加过油：不再要第二笔，恢复普通行。
	var fueled_state := state.duplicate(true)
	fueled_state.units[unit_id].fueled = true
	var fueled_menu: Array = ScorpionView.menu_entries(fueled_state, "axis",
		{"unitId": unit_id, "hex": fuel_hex}, bundle)
	var fueled_offers: Array = _move_offers(fueled_menu)
	expect.call(fueled_offers.size() > 0 and fueled_offers[0].get("fuelDumpId") == null,
		"已加油的算子恢复普通移动行")
	## 批量油标记覆盖：同样不收第二笔，普通行直接可走。
	var bulk := state.duplicate(true)
	bulk["formationFuel"] = [{"side": "axis", "formation": str(state.units[unit_id].get("formation", "")),
		"recipients": [unit_id]}]
	var bulk_menu: Array = ScorpionView.menu_entries(bulk, "axis", {"unitId": unit_id, "hex": fuel_hex}, bundle)
	var bulk_offers: Array = _move_offers(bulk_menu)
	expect.call(bulk_offers.size() > 0 and bulk_offers[0].get("fuelDumpId") == null, "批量油覆盖时不列付油行")
	var bulk_row := {"type": "ground-move", "unitId": unit_id, "path": [fuel_hex]}
	var bulk_res := _submit(bulk, bundle, bulk_row)
	expect.call(bool(bulk_res.get("ok", false)), "批量油覆盖可无油直接走 · "
		+ str(bulk_res.get("errorCode", "")))
	var over_bulk := _submit(bulk, bundle, {"type": "ground-move", "unitId": unit_id,
		"path": [fuel_hex], "fuelDumpId": str(row.get("fuelDumpId", ""))})
	expect.call(not over_bulk.ok and str(over_bulk.get("errorCode", "")) == "fuel_not_needed",
		"批量油覆盖的算子再塞油源被拒")
	## 不需要油的算子被硬塞油源：规则拒，且不让油白流。
	var wrong := _submit(state, bundle, {"type": "ground-move", "unitId": unit_id,
		"path": [fuel_hex], "fuelDumpId": "axis:hex:zz.99"})
	expect.call(not wrong.ok, "无效油源被拒 · " + str(wrong.get("errorCode", "")))
	## 未付油硬走：规则仍按 movement_fuel 拒。
	var raw := _submit(state, bundle, {"type": "ground-move", "unitId": unit_id, "path": [fuel_hex]})
	expect.call(not raw.ok and str(raw.get("errorCode", "")) == "movement_fuel", "不付油原地走被 movement_fuel 拒")


## 与视图无关的可达性推断：邻格 → 去掉敌方战斗算子/敌方补给源 → 去掉无可通行格边。
static func _expected_targets(bundle: Dictionary, unit: Dictionary, from: String, blocked: Array) -> Array:
	var graph: Dictionary = bundle.get("view", {}).get("mapGraph", {})
	var neighbors: Array = (graph.get("neighbors", {}) as Dictionary).get(from, [])
	var result: Array = []
	for hex: Variant in neighbors:
		var to := str(hex)
		if blocked.has(to):
			continue
		if TerrainCost.step_cost(graph, from, to, str(unit.get("mobility")), "freeze") == null:
			continue
		## 用例只挑 leg 单位，卡车 ZOC 与横渡耗尽在此不触发；若挑到别样单位就跳过该用例单位。
		result.append(to)
	return result


static func _blocked_hexes(state: Dictionary, bundle: Dictionary, actor: String) -> Array:
	var opponent := "axis" if actor == "soviet" else "soviet"
	var sources: Array = bundle.get("view", {}).get("supplySources", {}).get(opponent, [])
	var blocked: Array = (sources as Array).duplicate()
	for id: String in state.get("units", {}):
		var unit: Dictionary = state.units[id]
		if str(unit.get("side", "")) != actor and unit.get("combat") == true:
			blocked.append(str(unit.get("hex", "")))
	return blocked


## 首个能走的轴心步兵：移动面、leg、有移动力、未被标记为延补队。
static func _pick_unit(state: Dictionary, bundle: Dictionary, blocked: Array) -> Dictionary:
	for id: String in state.get("units", {}):
		var unit: Dictionary = state.units[id]
		if str(unit.get("side", "")) != "axis" or unit.get("extender") != null:
			continue
		if unit.get("moveMode") == true or str(unit.get("mobility")) != "leg":
			continue
		if int(unit.get("allowance", 0)) <= 0:
			continue
		var from := str(unit.get("hex", ""))
		if _expected_targets(bundle, unit, from, blocked).is_empty():
			continue
		var picked: Dictionary = unit.duplicate(true)
		picked["id"] = id
		return picked
	return {}


## 首个需要付油、且「邻格可走 + 至少一个油源可追」的轴心战斗面算子。
static func _pick_fuel_unit(state: Dictionary, bundle: Dictionary, blocked: Array) -> Dictionary:
	var graph: Dictionary = bundle.get("view", {}).get("mapGraph", {})
	for id: String in state.get("units", {}):
		var unit: Dictionary = state.units[id]
		if str(unit.get("side", "")) != "axis" or unit.get("extender") != null:
			continue
		if not Fuel.needs_fuel(unit, "axis") or int(unit.get("allowance", 0)) <= 0:
			continue
		var from := str(unit.get("hex", ""))
		for hex: Variant in (graph.get("neighbors", {}) as Dictionary).get(from, []):
			var to := str(hex)
			if blocked.has(to):
				continue
			if not GroundMove.check(state, "axis", id, [to], bundle, true).ok:
				continue
			var ledger := SpPayment.new(state, "axis", bundle)
			for source: Dictionary in ledger.available([unit]):
				var source_id := str(source.get("dumpId", ""))
				if int(source.get("tokens", 0)) >= Fuel.SINGLE_UNIT_FUEL_COST and ledger.can_use(unit, source_id):
					return {"id": id, "hex": to}
	return {}


static func _blocked_neighbor(state: Dictionary, bundle: Dictionary, unit: Dictionary, blocked: Array) -> String:
	var graph: Dictionary = bundle.get("view", {}).get("mapGraph", {})
	var neighbors: Array = (graph.get("neighbors", {}) as Dictionary).get(str(unit.get("hex", "")), [])
	for hex: Variant in neighbors:
		if blocked.has(str(hex)):
			return str(hex)
	return ""


static func _move_offers(menu: Array) -> Array:
	var offers: Array = []
	for entry: Dictionary in menu:
		for act: Dictionary in entry.get("actions", []):
			if str(act.get("type", "")) == "ground-move":
				offers.append(act)
	return offers


static func _submit(state: Dictionary, bundle: Dictionary, action: Dictionary) -> Dictionary:
	var record := {"state": state.duplicate(true), "revision": 0, "receipts": []}
	return ScorpionMatch.submit(record, "axis",
		{"id": "move:" + str(action.get("type", "")), "expectedRevision": 0, "action": action}, bundle)


static func _read_json(relative: String) -> Dictionary:
	var base := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var path := (base + "/" + relative).simplify_path()
	var read: Dictionary = JsonFile.read(path)
	if read.get("ok", false):
		return read.value.document
	return {}
