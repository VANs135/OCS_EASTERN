extends RefCounted

## 剧本 01 地图右键菜单：只产出操作结构（type + 参数），由会话提交给规则层。
## 不可用项直接不出现；不写描述文字，条款号留给界面 tooltip/帮助。

const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")
const DnieperCombat := preload("res://works/third-winter/rules/dnieper_combat.gd")
const DnieperOverrun := preload("res://works/third-winter/rules/dnieper_overrun.gd")
const DnieperSetup := preload("res://works/third-winter/rules/dnieper_setup.gd")
const DnieperSupply := preload("res://works/third-winter/rules/dnieper_supply.gd")
const Losses := preload("res://works/third-winter/rules/dnieper_combat_losses.gd")
const DnieperRebuild := preload("res://works/third-winter/rules/dnieper_rebuild.gd")
const RebuildView := preload("res://scripts/view/dnieper_rebuild_view.gd")
const FrontBarrage := preload("res://works/third-winter/rules/dnieper_front_barrage.gd")


static func build(state: Dictionary, selection: Dictionary, data: Dictionary,
		viewer: String, hex: String, unit_id: String, revision: int) -> Array:
	if hex == "":
		return []
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	var rows := []
	if phase == "setup":
		rows = _setup_rows(state, data, viewer, hex, unit_id, revision)
	elif phase == "reinforcement":
		var options: Variant = DnieperRebuild.options(state, viewer, data)
		if options is Dictionary:
			var selected := str(selection.get("unitId", ""))
			if selected != unit_id:
				rows = RebuildView.actions(options, state, data, selected, revision, hex)
			if unit_id != "":
				rows.append_array(RebuildView.actions(options, state, data, unit_id, revision))
			for index in range(rows.size()):
				rows[index].key = "action:%d:rebuild-menu:%d" % [revision, index]
	elif phase == "movement" and str(state.get("movementSegment", "")) == "movement":
		rows = _overrun_rows(state, selection, data, viewer, hex, unit_id, revision)
	elif FrontBarrage.window_open(state, viewer) and state.get("barrage") == null:
		rows = _front_barrage_rows(state, selection, data, viewer, hex, unit_id, revision)
	elif phase == "reaction" and str(state.get("lateTurnSegment", "")) == "movement":
		rows = _release_rows(state, viewer, hex, unit_id, revision)
		rows.append_array(_overrun_rows(state, selection, data, viewer, hex, unit_id, revision))
	elif phase == "exploitation" and str(state.get("lateTurnSegment", "")) == "movement":
		rows = _release_rows(state, viewer, hex, unit_id, revision)
		rows.append_array(_overrun_rows(state, selection, data, viewer, hex, unit_id, revision))
	elif phase in ["reaction", "combat", "exploitation"]:
		if str(state.get("lateTurnSegment", "")) == "shooting":
			rows = _barrage_rows(state, selection, data, viewer, hex, unit_id, revision)
		elif str(state.get("lateTurnSegment", "")) == "ground-combat":
			rows = _combat_rows(state, selection, data, viewer, hex, unit_id, revision)
	rows.append_array(_pending_rows(state, data, viewer, hex, revision))
	return rows


static func _front_barrage_rows(state: Dictionary, selection: Dictionary, data: Dictionary,
		viewer: String, hex: String, unit_id: String, revision: int) -> Array:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var rows: Array = []
	if FrontBarrage.active(state).is_empty():
		for marker: Dictionary in FrontBarrage.markers(state, data):
			var number := int(marker.front)
			if FrontBarrage.placement(state, viewer, data, number, hex).ok:
				rows.append(_row(revision, rows.size(), "放置第 %d 方面军炮兵标记" % number,
					[{"type": FrontBarrage.PLACE, "front": number, "targetHex": hex}]))
		return rows
	var draft: Array = selection.get("frontBatteries", [])
	if front_barrage_capacity(state, data, unit_id) > 0:
		var label := "将该炮移出合射名单" if unit_id in draft else "将该炮加入合射名单"
		rows.append(_row(revision, rows.size(), label,
			[{"type": "toggle-front-barrage-battery", "unitId": unit_id}]))
	if not _enemy_combat_at(units, viewer, hex):
		return rows
	var selected := _batteries(state, {"unitIds": draft}, data, viewer, "", hex)
	if selected.size() > 1 and selected.size() == draft.size():
		_add_front_volley(rows, state, data, viewer, hex, revision, selected, "所选火炮合射")
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	for id: String in units:
		var unit: Dictionary = units[id]
		var unfired := front_barrage_capacity(state, data, id)
		if unfired <= 0:
			continue
		if _batteries(state, {"unitIds": [id]}, data, viewer, "", hex).is_empty():
			continue
		var name := str(definitions.get(str(unit.get("definition", "")), {}).get("name", id))
		var independent := int(unit.get("printedRe", 1)) > 1
		for re in range(1, unfired + 1):
			var label := "%s（%d RE）" % [name, re] if independent else name
			_add_front_volley(rows, state, data, viewer, hex, revision, [{"unitId": id, "re": re}], label)
	return rows


static func front_barrage_capacity(state: Dictionary, data: Dictionary, id: String) -> int:
	var unit: Dictionary = state.get("opening", {}).get("units", {}).get(id, {})
	if unit.get("side") != "soviet" or unit.get("combat") != true or unit.has("reserve") \
			or unit.get("disorganized") == true or str(unit.get("mode", "combat")) != "combat" \
			or unit.get("exploit") == true or str(unit.get("hex", "")) == "":
		return 0
	var face := _face_stats(unit, data.get("view", {}).get("catalog", {}).get("definitions", {}))
	var strength: Variant = face.get("barrage")
	if not (strength is int or strength is float) or float(strength) < 1 or int(face.get("range", -1)) < 0:
		return 0
	var capacity := Losses.remaining(unit) if int(unit.get("printedRe", 1)) > 1 else 1
	return capacity - DnieperCombat._used_re(state, id)


static func _add_front_volley(rows: Array, state: Dictionary, data: Dictionary, side: String,
		hex: String, revision: int, batteries: Array, label: String) -> void:
	var action := {"type": "declare-campaign-barrage", "target": hex, "batteries": batteries}
	if DnieperCombat._declare_barrage(state, side, action, data).ok:
		rows.append(_row(revision, rows.size(), "免费炮击 · %s" % label, [action]))


static func _setup_rows(state: Dictionary, data: Dictionary, viewer: String, hex: String,
		unit_id: String, revision: int) -> Array:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	if unit_id == "":
		for id: String in units:
			if str(units[id].get("hex", "")) != hex:
				continue
			var side := str(units[id].get("side", ""))
			if units[id].has("reserve") or bool(DnieperSetup.reserve_check(state, side, id, data).get("ok", false)):
				unit_id = id
				break
	if unit_id == "":
		return []
	var unit: Dictionary = units.get(unit_id, {})
	var side := str(unit.get("side", ""))
	if side == "":
		return []
	var done: Dictionary = state.get("setup", {}).get("done", {})
	if bool(done.get(side, false)):
		return []
	if unit.has("reserve"):
		return [_row(revision, 0, "取消预备", [{"type": "unmark-campaign-reserve",
			"unitId": unit_id, "side": side}])]
	if not bool(DnieperSetup.reserve_check(state, side, unit_id, data).get("ok", false)):
		return []
	return [_row(revision, 0, "标为预备", [{"type": "mark-campaign-reserve",
		"unitId": unit_id, "side": side}])]


static func _release_rows(state: Dictionary, viewer: String, hex: String, unit_id: String,
		revision: int) -> Array:
	var cursor: Dictionary = state.get("cursor", {})
	if DnieperMovement.acting_side(cursor) != viewer:
		return []
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var ids := [unit_id] if unit_id != "" else []
	if ids.is_empty():
		for id: String in units:
			if str(units[id].get("hex", "")) == hex:
				ids.append(id)
				break
	if ids.is_empty():
		return []
	var unit: Dictionary = units.get(ids[0], {})
	if str(unit.get("side", "")) != viewer or not unit.has("reserve"):
		return []
	return [_row(revision, 0, "释放预备", [{"type": "release-campaign-reserve",
		"unitId": str(ids[0])}])]


static func _barrage_rows(state: Dictionary, selection: Dictionary, data: Dictionary,
		viewer: String, hex: String, unit_id: String, revision: int) -> Array:
	var cursor: Dictionary = state.get("cursor", {})
	if DnieperMovement.acting_side(cursor) != viewer:
		return []
	var units: Dictionary = state.get("opening", {}).get("units", {})
	if not _enemy_combat_at(units, viewer, hex):
		return []
	var batteries := _batteries(state, selection, data, viewer, unit_id, hex)
	var dumps: Dictionary = state.get("supplyDumps", {}).get(viewer, {})
	var network := DnieperSupply.network_for(state, data, viewer)
	var rows := []
	if not batteries.is_empty():
		for dump_hex: String in dumps:
			if int(dumps[dump_hex]) <= 0:
				continue
			var traceable := true
			for battery: Dictionary in batteries:
				var unit: Dictionary = units[str(battery.unitId)]
				if not network.can_use_dump(str(unit.get("hex", "")), dump_hex,
						str(unit.get("mobility", "leg"))):
					traceable = false
					break
			if not traceable:
				continue
			rows.append(_row(revision, rows.size(), "炮击", [{"type": "declare-campaign-barrage",
				"batteries": batteries, "target": hex,
				"supply": {"source": {"kind": "dump", "hex": dump_hex}}}]))
	# OCS 10.2/14.7：现役飞机可对同格做空军炮击（无补给费，最多四架）；战斗阶段只有炮兵。
	var aircraft := _aircraft_for(state, data, viewer, hex)
	if not aircraft.is_empty() and str(cursor.get("phase", "")) != "combat" \
			and not DnieperCombat._phase_barraged(state, hex):
		rows.append(_row(revision, rows.size(), "空军炮击", [{"type": "declare-campaign-barrage",
			"aircraft": aircraft, "target": hex}]))
	return rows


## 按轰炸值从高到低挑最多四架现役飞机；只用同一基地出发的航程判定。
static func _aircraft_for(state: Dictionary, data: Dictionary, viewer: String, target: String) -> Array:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var candidates := []
	for raw: Variant in state.get("opening", {}).get("pieces", []):
		if not raw is Dictionary:
			continue
		var piece: Dictionary = raw
		if str(piece.get("kind", "")) != "aircraft" or str(piece.get("side", "")) != viewer \
				or piece.get("active") != true:
			continue
		var location: Variant = piece.get("location")
		if not location is Dictionary or str((location as Dictionary).get("kind", "")) != "hex":
			continue
		var base_hex := str((location as Dictionary).get("hex", ""))
		if base_hex == "":
			continue
		var definition: Dictionary = definitions.get(str(piece.get("definition", "")), {})
		var key := "moveStats" if piece.get("reduced") == true else "combatStats"
		var stats: Variant = definition.get(key)
		if not stats is Dictionary:
			stats = definition.get("combatStats")
		if not stats is Dictionary:
			continue
		var bombing: Variant = (stats as Dictionary).get("bombing")
		var range: Variant = (stats as Dictionary).get("range")
		if not (bombing is int or bombing is float) or float(bombing) < 1:
			continue
		if not (range is int or range is float):
			continue
		var distance := DnieperCombat._distance(neighbors, base_hex, target, int(range))
		if distance > int(range):
			continue
		candidates.append({"id": str(piece.get("id", "")), "bombing": float(bombing)})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.bombing) > float(b.bombing))
	var chosen := []
	for candidate: Dictionary in candidates:
		if chosen.size() >= 4:
			break
		chosen.append(str(candidate.id))
	return chosen


## OCS 8.0：移动段右键相邻敌格给出突袭；攻方补给按普通战斗 1T/攻击步。
static func _overrun_rows(state: Dictionary, selection: Dictionary, data: Dictionary,
		viewer: String, hex: String, unit_id: String, revision: int) -> Array:
	var cursor: Dictionary = state.get("cursor", {})
	if DnieperMovement.acting_side(cursor) != viewer:
		return []
	var units: Dictionary = state.get("opening", {}).get("units", {})
	if not _enemy_combat_at(units, viewer, hex):
		return []
	var neighbors: Array = data.get("view", {}).get("mapGraph", {}).get("neighbors", {}).get(hex, [])
	var ids := []
	for id: String in _selection_ids(selection, unit_id, viewer, units):
		var unit: Dictionary = units[id]
		if unit.get("attackCapable") == true and str(unit.get("hex", "")) in neighbors:
			ids.append(id)
	if ids.is_empty():
		return []
	var terrains: Array = data.get("view", {}).get("mapGraph", {}).get("terrains", {}).get(hex, [])
	var terrain := str(terrains[0]) if not terrains.is_empty() else ""
	var cost := 0
	for id: String in ids:
		cost += Losses.remaining(units[id])
	var dumps: Dictionary = state.get("supplyDumps", {}).get(viewer, {})
	var network := DnieperSupply.network_for(state, data, viewer)
	var reaction := str(cursor.get("phase", "")) == "reaction"
	var rows := []
	for dump_hex: String in dumps:
		if int(dumps[dump_hex]) < cost:
			continue
		var traceable := true
		for id: String in ids:
			var unit: Dictionary = units[id]
			if not network.can_use_dump(str(unit.get("hex", "")), dump_hex,
					str(unit.get("mobility", "leg"))):
				traceable = false
				break
		if not traceable:
			continue
		var action := {"type": "declare-campaign-overrun", "attackers": ids, "target": hex,
			"terrain": terrain, "supply": {"source": {"kind": "dump", "hex": dump_hex}}}
		if not bool(DnieperOverrun.check(state, viewer, action, data, reaction).get("ok", false)):
			continue
		rows.append(_row(revision, rows.size(), "突袭", [action]))
	return rows


static func _combat_rows(state: Dictionary, selection: Dictionary, data: Dictionary,
		viewer: String, hex: String, unit_id: String, revision: int) -> Array:
	var cursor: Dictionary = state.get("cursor", {})
	if DnieperMovement.acting_side(cursor) != viewer:
		return []
	var units: Dictionary = state.get("opening", {}).get("units", {})
	if not _enemy_combat_at(units, viewer, hex):
		return []
	var neighbors: Array = data.get("view", {}).get("mapGraph", {}).get("neighbors", {}).get(hex, [])
	var ids := []
	for id: String in _selection_ids(selection, unit_id, viewer, units):
		var unit: Dictionary = units[id]
		if unit.get("attackCapable") == true and str(unit.get("hex", "")) in neighbors:
			ids.append(id)
	if ids.is_empty():
		return []
	var terrains: Array = data.get("view", {}).get("mapGraph", {}).get("terrains", {}).get(hex, [])
	var terrain := str(terrains[0]) if not terrains.is_empty() else ""
	var cost := 0
	for id: String in ids:
		cost += Losses.remaining(units[id])
	var dumps: Dictionary = state.get("supplyDumps", {}).get(viewer, {})
	var network := DnieperSupply.network_for(state, data, viewer)
	for dump_hex: String in dumps:
		if int(dumps[dump_hex]) < cost:
			continue
		var traceable := true
		for id: String in ids:
			var unit: Dictionary = units[id]
			if not network.can_use_dump(str(unit.get("hex", "")), dump_hex,
					str(unit.get("mobility", "leg"))):
				traceable = false
				break
		if traceable:
			return [_row(revision, 0, "地面战斗", [{"type": "declare-campaign-combat",
				"attackers": ids, "target": hex, "terrain": terrain,
				"supply": {"source": {"kind": "dump", "hex": dump_hex}}}])]
	return []


static func _pending_rows(state: Dictionary, data: Dictionary, viewer: String, hex: String,
		revision: int) -> Array:
	var rows := []
	var barrage: Variant = state.get("barrage")
	if barrage is Dictionary:
		var current: Dictionary = barrage
		if str(current.get("defender", "")) == viewer and str(current.get("target", "")) == hex:
			if not current.has("roll"):
				var terrains: Array = data.get("view", {}).get("mapGraph", {}).get("terrains", {}).get(hex, [])
				for terrain: Variant in terrains:
					rows.append(_row(revision, 100 + rows.size(), "地形：%s" % str(terrain),
						[{"type": "choose-campaign-barrage-terrain", "terrain": str(terrain)}]))
			elif int(current.get("lossesDue", 0)) > 0:
				var units: Dictionary = state.get("opening", {}).get("units", {})
				var due := int(current.get("lossesDue", 0))
				var spread: Array = []
				var left := due
				for id: String in current.get("defenders", []):
					var unit: Dictionary = units.get(id, {})
					var capacity := Losses.remaining(unit)
					if capacity >= due:
						rows.append(_row(revision, 100 + rows.size(), "损失：%s" % str(unit.get("label", id)),
							[{"type": "assign-campaign-barrage-loss",
								"allocation": [{"unitId": id, "steps": due}]}]))
					if left > 0 and capacity > 0:
						var steps := mini(left, capacity)
						spread.append({"unitId": id, "steps": steps})
						left -= steps
				if left == 0 and spread.size() > 1:
					rows.append(_row(revision, 100 + rows.size(), "将 %d 步损失分摊到多枚单位" % due,
						[{"type": "assign-campaign-barrage-loss", "allocation": spread}]))
		return rows
	var combat: Variant = state.get("combat")
	if combat is Dictionary:
		var current: Dictionary = combat
		var step := str(current.get("step", ""))
		var target := str(current.get("target", ""))
		if step == "attacker-result" and str(current.get("attacker", "")) == viewer and target == hex:
			rows.append_array(_attacker_result_rows(current, state, revision))
		elif step == "defender-result" and str(current.get("defender", "")) == viewer and target == hex:
			rows.append_array(_defender_result_rows(current, state, revision))
		elif step == "advance" and str(current.get("attacker", "")) == viewer and target == hex:
			rows.append(_row(revision, 201, "推进战斗", [{"type": "advance-campaign-combat"}]))
	return rows


## 攻方结果：吃成步损或把选项换成撤退（9.10d：撤退则不给进击标记）。
static func _attacker_result_rows(combat: Dictionary, state: Dictionary, revision: int) -> Array:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var ids: Array = combat.get("attackers", [])
	var leader := str(combat.get("attackerLeader", ""))
	var result: Dictionary = (combat.get("roll", {}) as Dictionary).get("attacker", {})
	var remaining := {}
	var available := 0
	for id: String in ids:
		var left := Losses.remaining(units.get(id, {}))
		remaining[id] = left
		available += left
	var loss := int(result.get("loss", 0))
	var option := int(result.get("option", 0))
	var mandatory := mini(available, loss)
	var option_limit := mini(option, available - mandatory)
	var total := mandatory + option_limit
	var rows := []
	var order := DnieperCombat._default_loss_order(remaining, leader, total, ids)
	if total == 0 or order.size() == total:
		rows.append(_row(revision, 200, "结算战斗（损失 %d 步）" % total,
			[{"type": "resolve-campaign-combat", "lossOrder": order, "optionLosses": option_limit}]))
	if option > 0:
		var retreat_order := DnieperCombat._default_loss_order(remaining, leader, mandatory, ids)
		rows.append(_row(revision, 210, "选项：撤退 %d 格" % option,
			[{"type": "resolve-campaign-combat", "lossOrder": retreat_order, "optionLosses": 0}]))
	return rows


## 守方结果：逐枚选择谁挨打（9.11c），或把选项换成撤退/忽略（9.10c）。
static func _defender_result_rows(combat: Dictionary, state: Dictionary, revision: int) -> Array:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var ids: Array = combat.get("defenders", [])
	var leader := str(combat.get("defenderLeader", ""))
	var result: Dictionary = (combat.get("roll", {}) as Dictionary).get("defender", {})
	var remaining := {}
	var available := 0
	for id: String in ids:
		var left := Losses.remaining(units.get(id, {}))
		remaining[id] = left
		available += left
	var loss := int(result.get("loss", 0))
	var option := int(result.get("option", 0))
	var mandatory := mini(available, loss)
	var option_limit := mini(option, available - mandatory)
	var total := mandatory + option_limit
	var rows := []
	var candidates := DnieperCombat._candidate_allocations(remaining, leader, total, ids)
	for index in range(candidates.size()):
		var alloc: Dictionary = candidates[index]
		var order := DnieperCombat._order_from_counts(alloc, leader, ids)
		var label := "结算守方结果" if total == 0 else "损失：" + _allocation_label(alloc, units)
		rows.append(_row(revision, 300 + index, label,
			[{"type": "settle-campaign-combat-defender", "lossOrder": order,
				"optionLosses": option_limit}]))
	if option > 0:
		var base := DnieperCombat._default_loss_order(remaining, leader, mandatory, ids)
		rows.append(_row(revision, 350, "选项：撤退 %d 格" % option,
			[{"type": "settle-campaign-combat-defender", "lossOrder": base, "optionLosses": 0}]))
	if bool(combat.get("defenderMayIgnore", false)):
		var base2 := DnieperCombat._default_loss_order(remaining, leader, mandatory, ids)
		rows.append(_row(revision, 351, "忽略选项（损失 %d 步）" % mandatory,
			[{"type": "settle-campaign-combat-defender", "lossOrder": base2, "optionLosses": 0,
				"ignoreDefenderOption": true}]))
	return rows


static func _allocation_label(allocation: Dictionary, units: Dictionary) -> String:
	var parts := []
	for id: String in allocation:
		var steps := int(allocation[id])
		if steps <= 0:
			continue
		parts.append("%s×%d" % [str(units.get(id, {}).get("label", id)), steps])
	return " + ".join(parts) if not parts.is_empty() else "无"


static func _batteries(state: Dictionary, selection: Dictionary, data: Dictionary,
		viewer: String, unit_id: String, target: String) -> Array:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var batteries := []
	for id: String in _selection_ids(selection, unit_id, viewer, units):
		var unit: Dictionary = units[id]
		var face := _face_stats(unit, definitions)
		var raw: Variant = face.get("barrage")
		if not (raw is int or raw is float) or float(raw) < 1:
			continue
		var printed_range := int(face.get("range", -1))
		if printed_range < 0 or str(unit.get("mode", "combat")) == "strat":
			continue
		if DnieperCombat._distance(neighbors, str(unit.get("hex", "")), target, printed_range) > printed_range:
			continue
		batteries.append({"unitId": id})
	return batteries


static func _selection_ids(selection: Dictionary, unit_id: String, viewer: String,
		units: Dictionary) -> Array:
	var ids := []
	for raw: Variant in selection.get("unitIds", []):
		var id := str(raw)
		if units.has(id) and str(units[id].get("side", "")) == viewer:
			ids.append(id)
	if ids.is_empty() and unit_id != "" and units.has(unit_id) \
			and str(units[unit_id].get("side", "")) == viewer:
		ids.append(unit_id)
	if ids.is_empty():
		var selected := str(selection.get("unitId", ""))
		if selected != "" and units.has(selected) and str(units[selected].get("side", "")) == viewer:
			ids.append(selected)
	return ids


static func _enemy_combat_at(units: Dictionary, viewer: String, hex: String) -> bool:
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != viewer and str(unit.get("hex", "")) == hex \
				and unit.get("combat") == true:
			return true
	return false


static func _face_stats(unit: Dictionary, definitions: Dictionary) -> Dictionary:
	var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
	var key := "moveStats" if str(unit.get("mode", "combat")) != "combat" else "combatStats"
	var stats: Variant = definition.get(key)
	if not stats is Dictionary:
		stats = definition.get("combatStats")
	return stats if stats is Dictionary else {}


static func _row(revision: int, index: int, label: String, actions: Array) -> Dictionary:
	return {"key": "menu:%d:%d" % [revision, index], "label": label, "actions": actions}
