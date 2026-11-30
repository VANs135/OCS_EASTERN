extends RefCounted

## 剧本 01 地图右键菜单：初设预备、地面战斗宣告/结算、炮击宣告与守方后续。
## 菜单只产出操作结构，真正提交仍走 DnieperCampaign.submit。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperCombat := preload("res://works/third-winter/rules/dnieper_combat.gd")
const DnieperSetup := preload("res://works/third-winter/rules/dnieper_setup.gd")
const DnieperSupply := preload("res://works/third-winter/rules/dnieper_supply.gd")
const DnieperMenu := preload("res://scripts/view/dnieper_menu.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 菜单数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_setup_menu(ctx, data)
	_check_combat_menu(ctx, data)
	_check_barrage_menu(ctx, data)


static func _check_setup_menu(ctx: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var created := DnieperCampaign.create_record(data.opening, 5.0)
	var record: Dictionary = created.value
	var unit_id := ""
	for id: String in record.state.opening.units:
		if bool(DnieperSetup.reserve_check(record.state, "soviet", id, data).get("ok", false)):
			unit_id = id
			break
	expect.call(unit_id != "", "初设找得到可标预备的苏军算子")
	if unit_id == "":
		return
	var session_start := LocalSession.resume(data, record)
	var session: RefCounted = session_start.value
	session.dispatch({"kind": "select-unit", "unitId": unit_id})
	var point: Array = data.view.hexLayout.hexes[str(record.state.opening.units[unit_id].hex)]
	var menu: Dictionary = session.dispatch({"kind": "board-menu", "x": float(point[0]),
		"y": float(point[1]), "revision": int(session.revision())})
	expect.call(menu.ok, menu.get("errorMessage", "初设右键出菜单"))
	var mark := _find_menu(menu.value, "mark-campaign-reserve")
	expect.call(not mark.is_empty(), "初设右键给出标为预备")
	if not mark.is_empty():
		var applied: Dictionary = session.dispatch({"kind": "apply", "key": str(mark.key)})
		expect.call(applied.ok, applied.get("errorMessage", "菜单项可提交预备"))
		expect.call(bool(session.state().opening.units[unit_id].get("reserve", false)),
			"菜单提交后算子进入预备")


static func _check_combat_menu(ctx: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var record := _record(data, "ground-combat")
	var pick := _find_combat(record.state, data)
	expect.call(not pick.is_empty(), "地面战斗菜单找得到攻击组合")
	if pick.is_empty():
		return
	var session_start := LocalSession.resume(data, record)
	var session: RefCounted = session_start.value
	var picked: Dictionary = session.dispatch({"kind": "select-unit", "unitId": str(pick.attackers[0])})
	expect.call(picked.ok, picked.get("errorMessage", "可选中攻方"))
	var point: Array = data.view.hexLayout.hexes[str(pick.target)]
	var menu: Dictionary = session.dispatch({"kind": "board-menu", "x": float(point[0]),
		"y": float(point[1]), "revision": int(session.revision())})
	var declare := _find_menu(menu.value, "declare-campaign-combat")
	expect.call(not declare.is_empty(), "右键敌格给出地面战斗")
	if declare.is_empty():
		return
	var applied: Dictionary = session.dispatch({"kind": "apply", "key": str(declare.key)})
	expect.call(applied.ok, applied.get("errorMessage", "右键菜单可宣告战斗"))
	expect.call(session.state().get("combat") != null, "菜单提交后进入待结算战斗")
	var menu2: Dictionary = session.dispatch({"kind": "board-menu", "x": float(point[0]),
		"y": float(point[1]), "revision": int(session.revision())})
	var resolve := _find_menu(menu2.value, "resolve-campaign-combat")
	expect.call(not resolve.is_empty(), "待结算战斗右键给出结算")
	if not resolve.is_empty():
		var resolved: Dictionary = session.dispatch({"kind": "apply", "key": str(resolve.key)})
		expect.call(resolved.ok, resolved.get("errorMessage", "右键菜单可结算战斗"))
		# 守方结果与推进由各自席位提交（菜单由对应 viewer 生成）。
		if session.state().get("combat") != null and str(session.state().combat.step) == "defender-result":
			var defender_menu := DnieperMenu.build(session.state(), {}, data, "axis",
				str(pick.target), "", int(session.revision()))
			var settle := _first_menu(defender_menu, "settle-campaign-combat-defender")
			expect.call(not settle.is_empty(), "守方右键给出损失/撤退结算")
			if not settle.is_empty():
				var settled: Dictionary = session.dispatch({"kind": "command", "seat": "axis",
					"action": settle.actions[0]})
				expect.call(settled.ok, settled.get("errorMessage", "守方结果可提交"))
		if session.state().get("combat") != null and str(session.state().combat.step) == "advance":
			var advance_menu := DnieperMenu.build(session.state(), {}, data, "soviet",
				str(pick.target), "", int(session.revision()))
			var advance := _first_menu(advance_menu, "advance-campaign-combat")
			if not advance.is_empty():
				session.dispatch({"kind": "command", "seat": "soviet", "action": advance.actions[0]})
		expect.call(session.state().get("combat") == null, "结算后战斗收口")


static func _check_barrage_menu(ctx: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var record := _record(data, "shooting")
	var pick := _find_barrage(record.state, data)
	expect.call(not pick.is_empty(), "炮击菜单找得到火炮/目标/补给组合")
	if pick.is_empty():
		return
	var selection := {"unitId": str(pick.unitId), "unitIds": [str(pick.unitId)]}
	var menu := DnieperMenu.build(record.state, selection, data, "soviet",
		str(pick.target), "", int(record.revision))
	var declare := _find_menu({"menu": menu}, "declare-campaign-barrage")
	expect.call(not declare.is_empty(), "右键敌格给出炮击")
	if declare.is_empty():
		return
	var tokens_before := int(record.state.supplyDumps.soviet[str(pick.dump)])
	var fired := _submit(record, data, "soviet", declare.actions[0])
	expect.call(fired.ok, fired.get("errorMessage", "炮击菜单项可提交"))
	if not fired.ok:
		return
	record = fired.value.record
	expect.call(record.state.get("barrage") != null, "炮击宣告后进入待结算")
	expect.call(int(record.state.supplyDumps.soviet.get(str(pick.dump), 0)) < tokens_before,
		"炮击扣除具象堆补给")
	var defender_menu := DnieperMenu.build(record.state, {}, data, "axis",
		str(pick.target), "", int(record.revision))
	var terrain_row := _first_menu(defender_menu, "choose-campaign-barrage-terrain")
	expect.call(not terrain_row.is_empty(), "守方右键目标格给出地形选择")
	if terrain_row.is_empty():
		return
	var terrain := _submit(record, data, "axis", terrain_row.actions[0])
	expect.call(terrain.ok, terrain.get("errorMessage", "守方地形可提交"))
	if not terrain.ok:
		return
	record = terrain.value.record
	var remaining: Variant = record.state.get("barrage")
	if remaining is Dictionary and int(remaining.get("lossesDue", 0)) > 0:
		var loss_menu := DnieperMenu.build(record.state, {}, data, "axis",
			str(pick.target), "", int(record.revision))
		var loss_row := _first_menu(loss_menu, "assign-campaign-barrage-loss")
		expect.call(not loss_row.is_empty(), "有损失时守方右键给出损失分配")
		if not loss_row.is_empty():
			var assigned := _submit(record, data, "axis", loss_row.actions[0])
			expect.call(assigned.ok, assigned.get("errorMessage", "守方损失可提交"))
			expect.call(assigned.ok and assigned.value.record.state.get("barrage") == null,
				"损失分配后炮击收口")
	else:
		expect.call(record.state.get("barrage") == null, "无损失时炮击自动收口")


static func _record(data: Dictionary, segment: String) -> Dictionary:
	var created := DnieperCampaign.create_record(data.opening, 11.0)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "combat"}
	record.state.lateTurnSegment = segment
	record.state.weather = {"ground": "dry", "flight": "normal"}
	return record


static func _find_menu(view: Dictionary, kind: String) -> Dictionary:
	for row: Dictionary in view.get("menu", []):
		for action: Dictionary in row.get("actions", []):
			if str(action.get("type", "")) == kind:
				return row
	return {}


static func _first_menu(rows: Array, kind: String) -> Dictionary:
	for row: Dictionary in rows:
		for action: Dictionary in row.get("actions", []):
			if str(action.get("type", "")) == kind:
				return row
	return {}


static func _submit(record: Dictionary, data: Dictionary, seat: String, action: Dictionary) -> Dictionary:
	return DnieperCampaign.submit(record, seat, {"id": "menu-%d-%s" % [int(record.revision), str(action.type)],
		"expectedRevision": int(record.revision), "action": action}, data)


static func _find_combat(state: Dictionary, data: Dictionary) -> Dictionary:
	var units: Dictionary = state.opening.units
	var neighbors: Dictionary = data.view.mapGraph.neighbors
	var by_hex := _units_by_hex(units)
	for target: String in by_hex:
		var defenders := []
		for id: String in by_hex[target]:
			if str(units[id].get("side", "")) == "axis" and units[id].get("combat") == true:
				defenders.append(id)
		if defenders.is_empty():
			continue
		var attackers := []
		for near: String in neighbors.get(target, []):
			for id: String in by_hex.get(near, []):
				var unit: Dictionary = units[id]
				if str(unit.get("side", "")) == "soviet" and unit.get("attackCapable") == true:
					attackers.append(id)
		if not attackers.is_empty():
			return {"target": target, "attackers": attackers}
	return {}


static func _find_barrage(state: Dictionary, data: Dictionary) -> Dictionary:
	var table_res := _barrage_table()
	if not table_res.ok:
		return {}
	var table: Dictionary = table_res.value
	var units: Dictionary = state.opening.units
	var definitions: Dictionary = data.view.catalog.definitions
	var neighbors: Dictionary = data.view.mapGraph.neighbors
	var by_hex := _units_by_hex(units)
	var network := DnieperSupply.network_for(state, data, "soviet")
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != "soviet" or unit.get("combat") != true:
			continue
		var face: Dictionary = DnieperCombat._face_stats(unit, definitions)
		var raw_strength: Variant = face.get("barrage")
		if not (raw_strength is int or raw_strength is float):
			continue
		var strength := float(raw_strength)
		var printed_range := int(face.get("range", -1))
		if strength < 1 or printed_range < 0:
			continue
		var printed_re := maxi(1, int(unit.get("printedRe", 1)))
		var column: int = DnieperCombat._barrage_column(table, roundi(strength / float(printed_re)))
		if column < 0:
			continue
		var cost := int((table.costs as Array)[column])
		for target: String in by_hex:
			if int(DnieperCombat._distance(neighbors, str(unit.hex), target, printed_range)) > printed_range:
				continue
			var defenders := []
			for other: String in by_hex[target]:
				if str(units[other].get("side", "")) == "axis" and units[other].get("combat") == true:
					defenders.append(other)
			if defenders.is_empty() or not DnieperCombat._has_spotter(state, "soviet", target, neighbors):
				continue
			for dump_hex: String in state.get("supplyDumps", {}).get("soviet", {}):
				if int(state.supplyDumps.soviet[dump_hex]) < cost:
					continue
				if not network.can_use_dump(str(unit.hex), dump_hex, str(unit.get("mobility", "leg"))):
					continue
				return {"unitId": id, "target": target, "dump": dump_hex, "cost": cost}
	return {}


static func _barrage_table() -> Dictionary:
	return DnieperCombat._load_table("ocs-v43-barrage.json")


static func _units_by_hex(units: Dictionary) -> Dictionary:
	var by_hex := {}
	for id: String in units:
		var hex := str(units[id].get("hex", ""))
		if hex == "":
			continue
		if not by_hex.has(hex):
			by_hex[hex] = []
		by_hex[hex].append(id)
	return by_hex
