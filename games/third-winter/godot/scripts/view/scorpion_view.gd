extends RefCounted

## GDScript counterpart of desktop/local/actions.mjs and src/view/scorpion-map-counters.ts.
## Native projection for the printed 08 opening: roster, legal setup actions and the map stacks.
## Only the setup phase is projected here; later phases are added with their own mechanisms.

const HexLayout := preload("res://scripts/view/hex_layout.gd")
const Reinforcement := preload("res://works/third-winter/rules/reinforcement.gd")
const Combat := preload("res://works/third-winter/rules/combat.gd")
const CombatResult := preload("res://works/third-winter/rules/combat_result.gd")
const Barrage := preload("res://works/third-winter/rules/barrage.gd")
const LogisticsMenu := preload("res://scripts/view/scorpion_logistics_menu.gd")
const StockRecovery := preload("res://works/third-winter/rules/stock_recovery.gd")
const SpPayment := preload("res://works/third-winter/rules/sp_payment.gd")
const ReinforcementBoard := preload("res://works/third-winter/rules/reinforcement_board.gd")
const SupplyPhase := preload("res://works/third-winter/rules/supply_phase.gd")
const StepLoss := preload("res://scripts/rules/series/step_loss.gd")
const Remnants := preload("res://works/third-winter/rules/remnants.gd")
const Hedgehogs := preload("res://works/third-winter/rules/hedgehogs.gd")
const AirfieldWork := preload("res://works/third-winter/rules/airfield_work.gd")
const GroundMove := preload("res://works/third-winter/rules/ground_move.gd")
const Fuel := preload("res://works/third-winter/rules/fuel.gd")
const TransportPoints := preload("res://works/third-winter/rules/transport_points.gd")
const Capture := preload("res://works/third-winter/rules/capture.gd")
const Kessel := preload("res://works/third-winter/rules/kessel.gd")
const Overrun := preload("res://works/third-winter/rules/overrun.gd")
const AirRefit := preload("res://works/third-winter/rules/air_refit.gd")
const Breakdown := preload("res://works/third-winter/rules/breakdown.gd")
const Extender := preload("res://works/third-winter/rules/extender.gd")
const AirBases := preload("res://works/third-winter/rules/air_bases.gd")
const AirOperations := preload("res://works/third-winter/rules/air_operations.gd")
const DropPlan := preload("res://works/third-winter/rules/drop_plan.gd")
const AirTransport := preload("res://works/third-winter/rules/air_transport.gd")
const GroundModeActions := preload("res://works/third-winter/rules/ground_mode_actions.gd")
const GroundActivity := preload("res://works/third-winter/rules/ground_activity.gd")

const SIDE_NAMES := {"axis": "轴心", "soviet": "苏军"}
const PHASE_NAMES := {
	"aircraft-refit": "飞机整备", "reinforcement": "增援", "movement": "移动", "supply": "补给",
	"reaction": "反应", "combat": "战斗", "exploitation": "进击", "cleanup": "清理",
}


static func side_name(side: String) -> String:
	return SIDE_NAMES.get(side, side)


static func decision_side(state: Dictionary) -> String:
	if state.get("reroll") is Dictionary:
		return str(state.get("rerollHolder", ""))
	if state.kind == "setup":
		return state.opening.seat
	if state.kind == "playing":
		# 空军任务/机场超容期间由规则层指定当前应答方，不能沿用 phasing/reaction。
		if state.get("airMission") is Dictionary:
			var step_kind := str(state.airMission.get("step", {}).get("kind", ""))
			if step_kind == "barrage" and state.get("barrage") is Dictionary:
				var defender := str(state.barrage.get("defender", ""))
				if not defender.is_empty():
					return defender
			var pending := AirOperations.pending_actor(state)
			if not pending.is_empty():
				return pending
		if state.get("airfieldCapacityChoice") is Dictionary:
			var owner := str(state.airfieldCapacityChoice.get("side", ""))
			if not owner.is_empty():
				return owner
	if str(state.cursor.phase) == "reaction":
		return "soviet" if str(state.cursor.phasing) == "axis" else "axis"
	return state.cursor.phasing


## TTW S08 pp.53–56 — printing order of the setup roster: deployable counters, aircraft, placed counters.
static func roster(state: Dictionary, side: String, data: Dictionary) -> Array:
	var opening := _source(state)
	var units: Dictionary = opening.units
	var air: Array = []
	for piece: Dictionary in opening.pieces:
		if piece.side == side and piece.kind == "aircraft" and piece.location.kind != "dead-pile":
			air.append(piece)
	air = _stable_sort(air, func(left: Dictionary, right: Dictionary) -> bool:
		return int(left.location.kind != "air-setup") < int(right.location.kind != "air-setup"))
	var counters: Array = []
	if side == "axis":
		var drawn: Array = _stable_sort(opening.drawnAlerts,
			func(left: Dictionary, right: Dictionary) -> bool:
				return int(units.has(left.id)) < int(units.has(right.id)))
		for counter: Dictionary in drawn:
			counters.append(_counter_entry(counter.id, counter.definition, units.get(counter.id, {}).get("hex"), "警戒营", data))
	else:
		for choice: Dictionary in opening.lossChoices:
			for candidate: String in choice.candidates:
				counters.append(_counter_entry(candidate, units[candidate].definition, units[candidate].hex,
					"已选步损" if choice.get("selected") == candidate else "二选一步损", data))
	var entries: Array = []
	if side == "axis":
		for entry: Dictionary in counters:
			if not units.has(entry.id):
				entries.append(entry)
	for piece: Dictionary in air:
		var hex: Variant = piece.location.get("hex")
		var detail: Variant = "待部署" if piece.location.kind == "air-setup" else (hex if hex != null else "地图外空军盒")
		entries.append(_counter_entry(piece.id, piece.definition, hex, detail, data))
	for entry: Dictionary in counters:
		if side != "axis" or units.has(entry.id):
			entries.append(entry)
	return entries


static func _counter_entry(id: String, definition: String, hex: Variant, detail: Variant, data: Dictionary) -> Dictionary:
	var name: String = _definition(data, definition).get("name", id)
	var label := name if detail == null or str(detail).is_empty() else "%s · %s" % [name, detail]
	var entry := {"id": id, "label": label}
	if hex != null:
		entry.hex = hex
	return entry


## Legal setup commands, in the printed order the desktop menu shows them.
static func choices(state: Dictionary, side: String, selection: Dictionary, data: Dictionary) -> Array:
	if state.kind == "playing":
		if str(state.cursor.get("phase")) == "reinforcement" and state.get("window") != null:
			return reinforcement_choices(state, side, selection, data)
		if _closable_phase(str(state.cursor.get("phase"))):
			var commands := playing_choices(state, side, selection, data)
			var rated: Array = []
			for command: Dictionary in commands:
				rated.append({"label": command.label, "actions": [command]})
			return rated
		return []
	var choices: Array = []
	var opening := _source(state)
	var unit_id: Variant = selection.get("unitId")
	var hex: Variant = selection.get("hex")
	var waiting: Array = []
	for piece: Dictionary in opening.pieces:
		if piece.side == side and piece.location.kind == "air-setup":
			waiting.append(piece)
	var aircraft: Dictionary = {}
	for piece: Dictionary in opening.pieces:
		if piece.id == unit_id and piece.side == side and piece.kind == "aircraft" and piece.location.kind != "dead-pile":
			aircraft = piece
			break
	var base: Dictionary = {}
	for airbase: Dictionary in opening.get("airBases", data.deployment.get("airBases", [])):
		if airbase.side == side:
			base = airbase
			break
	if not aircraft.is_empty():
		var parked := 0
		for piece: Dictionary in opening.pieces:
			if piece.id != unit_id and piece.location.kind == "hex" and piece.location.hex == base.hex:
				parked += 1
		# TTW S08 p.53 — an aircraft placed on the map occupies an active slot at its base.
		if aircraft.location.get("hex") != base.hex and parked < int(base.level) + 4:
			_choice(choices, "部署到机场 %s" % base.hex,
				[{"type": "base-aircraft", "id": unit_id, "base": {"kind": "hex", "hex": base.hex}}])
		if aircraft.location.kind != "off-map-air":
			_choice(choices, "部署到地图外空军盒",
				[{"type": "base-aircraft", "id": unit_id, "base": {"kind": "off-map-air"}}])
	if waiting.size() > 1:
		var batch: Array = []
		for piece: Dictionary in waiting:
			batch.append({"type": "base-aircraft", "id": piece.id, "base": {"kind": "off-map-air"}})
		_choice(choices, "将剩余 %d 架飞机部署到空军盒" % waiting.size(), batch)
	var alerts: Array = []
	var losses: Array = []
	if side == "axis":
		for counter: Dictionary in opening.drawnAlerts:
			if not opening.units.has(counter.id):
				alerts.append(counter)
	else:
		for choice: Dictionary in opening.lossChoices:
			if not choice.get("selected") is String or choice.selected.is_empty():
				losses.append(choice)
	var alert: Dictionary = {}
	for counter: Dictionary in opening.drawnAlerts:
		if counter.id == unit_id:
			alert = counter
			break
	if side == "axis" and not alert.is_empty():
		# TTW S08 pp.54–55 — the Alert counter joins a printed Axis ground stack within 10 RE.
		var re: float = _definition(data, alert.definition).get("re", 0)
		var destinations: Array = []
		for id: String in opening.units:
			var unit: Dictionary = opening.units[id]
			if not id.begins_with("setup:") or unit.side != side:
				continue
			if not destinations.has(unit.hex):
				destinations.append(unit.hex)
		var legal: Array = []
		for at: String in destinations:
			var total: float = re
			for id: String in opening.units:
				var unit: Dictionary = opening.units[id]
				if id != unit_id and unit.hex == at:
					total += unit.printedRe - unit.stepsLost
			if total <= 10.0:
				legal.append(at)
		var shown: Array = [hex] if legal.has(hex) else legal.slice(0, 4)
		for at: String in shown:
			_choice(choices, "警戒营部署到 %s" % at, [{"type": "place-setup-alert", "id": unit_id, "hex": at}])
	var pairs: Array = []
	if unit_id != null:
		for choice: Dictionary in losses:
			if choice.candidates.has(unit_id):
				pairs.append(choice)
	if pairs.is_empty():
		pairs = losses.slice(0, 1)
	for choice: Dictionary in pairs:
		for candidate: String in choice.candidates:
			var unit: Dictionary = opening.units[candidate]
			_choice(choices, "%s 损失 %d 步" % [_definition(data, unit.definition).get("name", candidate), choice.stepsLost],
				[{"type": "choose-setup-loss", "id": candidate}])
	if waiting.is_empty() and alerts.is_empty() and losses.is_empty():
		_choice(choices, "确认本方部署", [{"type": "confirm-setup"}])
	return choices




## Projection consumed by the map and the sidebar. Frame boxes, auxiliary cards and the turn track
## are still served by the TypeScript bridge and are not produced here yet.
## Setup keeps its facts under `opening`; the in-play state moves them to the top level. Boxes, map
## stacks and cards read one shape through this adapter.
static func _source(state: Dictionary) -> Dictionary:
	if state.kind != "playing":
		return state.opening
	return {"units": state.get("units", {}), "pieces": state.get("pieces", []),
		"dumps": state.get("dumps", {}), "availableAlerts": state.get("availableAlerts", []),
		"airBases": state.get("airBases", [])}


## TTW S08 — the reinforcement phase projection, plus the bare projection of the phases that only
## offer their closing command so far. Yet unmigrated phases are still refused instead of drawn.
static func _choice(choices: Array, label: String, actions: Array) -> void:
	choices.append({"label": label, "actions": actions})


## Revisions 38–42 of the oracle: movement, supply and reaction with no selection. Only the closing
## command is exposed, because the move, reserve, fuel and trace choices are not native yet.
static func _project_phase(record: Dictionary, selection: Dictionary, data: Dictionary,
		viewer: String) -> Dictionary:
	var state: Dictionary = record.state
	var revision: int = record.revision
	var actor: String = decision_side(state)
	var entries := roster_playing(state, actor, data)
	var unit_id: Variant = selection.get("unitId")
	var unit_ids: Array = []
	if selection.has("unitIds"):
		for id: Variant in selection.unitIds:
			if _roster_has(entries, id):
				unit_ids.append(id)
	elif unit_id != null:
		unit_ids.append(unit_id)
	var actions: Array = _choice_actions(revision,
		playing_choices(state, actor, selection, data))
	var stacks := map_stacks(state, data)
	var frame := {
		"trackers": trackers(data), "inventories": inventories(state, data, viewer),
		"aidCounters": aid_counters(data), "auxiliaryCards": auxiliary_cards(state, data, viewer),
		"mapStacks": stacks, "selectedUnits": unit_ids, "targets": [], "route": [],
	}
	var picked_hex: Variant = selection.get("hex")
	if picked_hex != null:
		var layout := HexLayout.layout(str(picked_hex))
		if not layout.is_empty():
			frame.selectedHex = layout
	var phase: String = PHASE_NAMES.get(str(state.cursor.phase), str(state.cursor.phase))
	return {
		"protocolVersion": 1, "revision": revision, "actor": actor,
		"headline": "第 %d 回合 · %s · %s" % [int(state.turn.number), side_name(actor), phase],
		"phase": phase, "phaseId": str(state.cursor.phase),
		"roster": entries, "stack": _stack(selection, stacks, entries), "stacking": [],
		"unitId": unit_id, "unitIds": unit_ids, "hex": picked_hex, "route": [],
		"actions": actions, "menu": _menu_keys(menu_entries(state, viewer if state.get("reroll") is Dictionary else actor, selection, data), revision),
		"ended": state.get("victory") != null,
		"turnNumber": int(state.turn.number), "phasingSide": str(state.cursor.phasing),
		"transportStock": transport_stock(state.get("units", {}), viewer, data),
		"breakdownStock": breakdown_stock(state.get("units", {}), state.get("pieces", []), data),
		"frame": frame,
	}


static func _closable_phase(phase: String) -> bool:
	return phase == "movement" or phase == "supply" or phase == "reaction" or phase == "combat" \
		or phase == "exploitation" or phase == "cleanup"


## The segment commands the panel offers, as real actions rather than text: the map resolves a
## pressed key back through this same list, so the payloads have to live here.
## Mirrors desktop/local/actions.mjs `supplyChoices` and the segment closing commands.
static func playing_choices(state: Dictionary, side: String, selection: Dictionary,
		data: Dictionary) -> Array:
	if state.get("reroll") is Dictionary:
		return []
	# 空军任务与机场超容是阻塞窗口：只通过 menu 决策，不再暴露普通阶段命令。
	if state.get("airMission") is Dictionary or state.get("airfieldCapacityChoice") is Dictionary:
		return []
	var phase := str(state.cursor.get("phase"))
	if phase == "supply":
		return _supply_choices(state, side, selection, data)
	# OCS 2.2 — the closing command of each segment with no pending combat.
	return [{"label": "结束" + str(PHASE_NAMES.get(phase, phase)), "type": "complete-" + phase}]


static func _supply_choices(state: Dictionary, side: String, selection: Dictionary, data: Dictionary) -> Array:
	var decision := SupplyPhase.decision(state, side, data)
	var step := str(decision.get("step", ""))
	var window: Dictionary = state.get("supply", {})
	var names: Dictionary = data.view.get("catalog", {}).get("definitions", {})
	## OCS v4.3 §12.10：强制恢复是阶段义务，主清单不依赖当前选子，避免选中无关算子时无路可走。
	if step == "recover-internal-stocks":
		return LogisticsMenu.recovery_choices(state, side, decision.get("unitIds", []), data)
	if step == "choose-formation-trace":
		var formation := str(decision.get("formation", ""))
		var pending: Dictionary = {}
		for split: Dictionary in (window.get("splits", []) as Array):
			if str(split.get("formation", "")) == formation:
				pending = split
				break
		var choices: Array = []
		if not pending.is_empty():
			for anchor: Variant in (pending.get("anchors", []) as Array):
				var anchor_id := str(anchor)
				var unit_id := anchor_id.substr(anchor_id.find(":") + 1)
				var display := unit_id
				var unit: Dictionary = state.get("units", {}).get(unit_id, {})
				if not unit.is_empty():
					var name := str(names.get(str(unit.get("definition", "")), {}).get("name", "HQ"))
					display = "%s %s" % [str(unit.get("hex", "")), name]
				choices.append({"label": "%s 追溯 · %s" % [formation, display],
					"type": "choose-formation-trace", "formation": formation, "anchor": anchor_id})
		return choices
	if step == "assign-attrition":
		var stack_hex := str(decision.get("hex", ""))
		var stack: Dictionary = {}
		for entry: Dictionary in (window.get("attrition", []) as Array):
			if str(entry.get("hex", "")).to_lower() == stack_hex.to_lower() and entry.get("assigned") != true:
				stack = entry
				break
		var losses := []
		if not stack.is_empty():
			for unit_id: Variant in (stack.get("units", []) as Array):
				var order: Array = [unit_id]
				for other: Variant in (stack.get("units", []) as Array):
					if other != unit_id:
						order.append(other)
				var left := int(stack.get("losses", 0))
				var allocation: Array = []
				for candidate: Variant in order:
					var remaining := StepLoss.remaining(state.get("units", {}).get(str(candidate), {}))
					var steps: int = min(left, remaining)
					if steps < 1:
						break
					allocation.append({"unitId": str(candidate), "steps": steps})
					left -= steps
				var name := str(names.get(str(state.get("units", {}).get(str(unit_id), {}).get("definition", "")), {}).get("name", str(unit_id)))
				losses.append({"label": "%s 分配 %d 步损失 · 优先 %s" % [str(stack.get("hex", "")),
					int(stack.get("losses", 0)), name], "type": "assign-attrition",
					"hex": str(stack.get("hex", "")), "allocation": allocation})
		return losses
	if step == "settle-trace-and-feeding":
		var choices: Array = _feed_choices(state, side, selection, data)
		choices.append({"label": "确认追溯补给并检查断补损耗", "type": "check-attrition"})
		return choices
	if step == "complete-supply":
		return [{"label": "结束补给", "type": "complete-supply"}]
	return []


## desktop/local/supply-draft.mjs `supplyDraft` — only the selected counters that lack an abstract
## trace can be fed, one shared payment per source, `ceil(RE/2)` tokens each.
static func _feed_choices(state: Dictionary, side: String, selection: Dictionary, data: Dictionary) -> Array:
	var window: Dictionary = state.get("supply", {})
	var ids: Array = []
	if selection.get("unitIds") is Array:
		ids = (selection.get("unitIds") as Array).duplicate()
	elif selection.get("unitId") != null:
		ids = [selection.get("unitId")]
	var selected: Array = []
	for id: Variant in ids:
		var unit: Dictionary = state.get("units", {}).get(str(id), {})
		if unit.is_empty() or unit.get("combat") != true or str(unit.get("side")) != side:
			continue
		if not selected.has(str(id)):
			selected.append(str(id))
	if selected.is_empty():
		return []
	var unresolved: Array = []
	for id: String in selected:
		if (window.get("fed", []) as Array).has(id) or SupplyPhase.has_trace(window, id):
			continue
		unresolved.append(id)
	if unresolved.is_empty() or window.get("attrition") != null:
		return []
	for split: Dictionary in (window.get("splits", []) as Array):
		if split.get("selected") == null:
			return []
	var total := 0
	var portions: Array = []
	for id: String in unresolved:
		var re: int = StepLoss.remaining(state.get("units", {}).get(id, {}))
		portions.append({"unitId": id, "re": re})
		total += re
	# OCS v4.3 §12.10: preview compulsory recovery/debit on an isolated snapshot.
	var recovery := StockRecovery.settle(state, data)
	if not recovery.ok:
		return []
	state = recovery.value
	var ledger: RefCounted = SpPayment.new(state, side, data)
	var cost := int(ceil(float(total) / 2.0))
	var choices: Array = []
	for row: Dictionary in ledger.available(unresolved.map(func(id: String) -> Dictionary:
			return state.get("units", {}).get(id, {}))):
		var tokens := int(row.get("tokens", 0))
		if tokens < cost:
			continue
		var from: Dictionary = ledger.source(str(row.get("dumpId", "")))
		if from.is_empty():
			continue
		var place := "%s 补给堆" % str(from.get("hex", ""))
		var truck: Dictionary = from.get("truck", {})
		if not truck.is_empty():
			place = "%s %s 车载补给" % [str(from.get("hex", "")),
				_unit_name(state, str(row.get("dumpId", "")), data)]
		choices.append({"label": "%s · 支付 %dT 供养 %d 枚（%d RE，余 %dT）"
			% [place, cost, portions.size(), total, tokens - cost], "type": "feed-units",
			"payments": [{"dumpId": str(row.get("dumpId", "")), "portions": portions}]})
	return choices


static func _unit_name(state: Dictionary, id: String, data: Dictionary) -> String:
	var unit: Dictionary = state.get("units", {}).get(id, {})
	var names: Dictionary = data.view.get("catalog", {}).get("definitions", {})
	return str(names.get(str(unit.get("definition", "")), {}).get("name", id))


## 菜单条目自带内联动作；补 menu:<revision>:<index> 键供 apply 寻址（对照 TS localMenu 键口径）。
static func _menu_keys(entries: Array, revision: int) -> Array:
	for index: int in entries.size():
		entries[index]["key"] = "menu:%d:%d" % [revision, index]
	return entries


static func _choice_actions(revision: int, choices: Array) -> Array:
	var actions: Array = []
	for choice: Dictionary in choices:
		actions.append({"key": "action:%d:%d" % [revision, actions.size()],
			"label": choice.label, "kind": "command",
			"actionTypes": [choice.type]})
	return actions


static func project_playing(record: Dictionary, selection: Dictionary, data: Dictionary, viewer: String) -> Dictionary:
	var state: Dictionary = record.state
	if str(state.turn.get("step", {}).get("kind")) != "player-turn":
		return {}
	var phase_id := str(state.cursor.get("phase"))
	if phase_id == "reinforcement" and state.get("window") != null:
		pass
	elif _closable_phase(phase_id):
		return _project_phase(record, selection, data, viewer)
	else:
		return {}
	var revision: int = record.revision
	var actor: String = decision_side(state)
	var entries := roster_playing(state, actor, data)
	var selected := {}
	for entry: Dictionary in entries:
		if entry.id == selection.get("unitId"):
			selected = entry
			break
	var placement: bool = str(state.window.get("stage")) == "scheduled"
	if selected.is_empty() and placement and not selection.has("unitIds") and not entries.is_empty():
		selected = entries[0]
	var unit_id: Variant = selected.get("id") if not selected.is_empty() else null
	var picked_hex: Variant = selection.get("hex") if selection.has("hex") else selected.get("hex")
	var unit_ids: Array = []
	if selection.has("unitIds"):
		for id: Variant in selection.unitIds:
			if _roster_has(entries, id):
				unit_ids.append(id)
	elif unit_id != null:
		unit_ids.append(unit_id)
	var picked := {"unitId": unit_id, "unitIds": unit_ids,
		"hex": selection.get("hex") if selection.get("hex") != null else selected.get("hex")}
	var legal := reinforcement_choices(state, actor, picked, data)
	var actions: Array = []
	for choice: Dictionary in legal:
		actions.append({"key": "action:%d:%d" % [revision, actions.size()], "label": choice.label,
			"kind": "command",
			"actionTypes": choice.actions.map(func(step: Dictionary) -> String: return step.type)})
	var stacks := map_stacks(state, data)
	var frame := {
		"trackers": trackers(data), "inventories": inventories(state, data, viewer),
		"aidCounters": aid_counters(data), "auxiliaryCards": auxiliary_cards(state, data, viewer),
		"mapStacks": stacks, "selectedUnits": unit_ids, "targets": [], "route": [],
	}
	if picked_hex != null:
		var layout := HexLayout.layout(str(picked_hex))
		if not layout.is_empty():
			frame.selectedHex = layout
	var phase: String = PHASE_NAMES.get(str(state.cursor.phase), str(state.cursor.phase))
	return {
		"protocolVersion": 1, "revision": revision, "actor": actor,
		"headline": "第 %d 回合 · %s · %s" % [int(state.turn.number), side_name(actor), phase],
		"phase": phase, "phaseId": str(state.cursor.phase),
		"roster": entries, "stack": _stack(selection, stacks, entries), "stacking": [],
		"unitId": unit_id, "unitIds": unit_ids, "hex": picked_hex, "route": [],
		"actions": actions, "menu": _menu_keys(menu_entries(state, viewer if state.get("reroll") is Dictionary else actor, picked, data), revision), "ended": false,
			"turnNumber": int(state.turn.number), "phasingSide": str(state.cursor.phasing),
			"transportStock": transport_stock(state.get("units", {}), viewer, data),
			"breakdownStock": breakdown_stock(state.get("units", {}), state.get("pieces", []), data),
		"frame": frame,
	}


## S08 scheduled arrivals list only the counters that still owe this phase; afterwards the panel falls
## back to the side's counters and aircraft, matching src/view/campaign-match-view.ts.
static func roster_playing(state: Dictionary, side: String, data: Dictionary) -> Array:
	if str(state.cursor.get("phase")) == "reinforcement" and str(state.window.get("stage")) == "scheduled":
		var entries: Array = []
		for entry: Dictionary in arrivals(state, side, data):
			entries.append(_counter_entry(str(entry.id), str(entry.definition), null,
				"可选增援" if entry.get("optionalForce") != null else "定期增援", data))
		return entries
	var entries: Array = []
	for id: String in state.get("units", {}):
		var unit: Dictionary = state.units[id]
		if unit.side != side:
			continue
		entries.append(_counter_entry(id, str(unit.definition), unit.get("hex"), unit.get("hex"), data))
	for piece: Dictionary in state.get("pieces", []):
		if piece.side != side or piece.kind != "aircraft" or piece.location.kind == "dead-pile":
			continue
		var hex: Variant = piece.location.get("hex")
		entries.append(_counter_entry(str(piece.id), str(piece.definition), hex,
			hex if hex != null else "地图外空军盒", data))
	return entries


## The catalog entries that still owe this turn: scheduled ones only in their own turn, optional
## formations from their printed turn onward.
static func arrivals(state: Dictionary, side: String, data: Dictionary) -> Array:
	var turn := int(state.cursor.turn)
	var placed: Array = state.get("arrival", {}).get("placed", [])
	var result: Array = []
	for entry: Dictionary in data.view.get("arrivals", []):
		if str(entry.side) != side or placed.has(entry.id):
			continue
		if entry.get("optionalForce") != null:
			if int(entry.turn) <= turn:
				result.append(entry)
		elif int(entry.turn) == turn:
			result.append(entry)
	return result


## The reinforcement-phase command list of desktop/local/actions.mjs, in its printed order.
static func reinforcement_choices(state: Dictionary, side: String, selection: Dictionary, data: Dictionary) -> Array:
	if state.get("reroll") is Dictionary:
		return []
	var choices: Array = []
	var window: Dictionary = state.window
	var graph: Dictionary = data.view.mapGraph
	if str(window.get("stage")) == "scheduled":
		var candidates := arrivals(state, side, data)
		var status: Dictionary = Reinforcement.scheduled(state, side, data)
		var placeable: Array = status.placeable
		var picked := {}
		for entry: Dictionary in candidates:
			if entry.id == selection.get("unitId"):
				picked = entry
				break
		if picked.is_empty() and not (selection.has("unitIds") and selection.get("unitIds", []).is_empty()):
			picked = placeable[0] if not placeable.is_empty() else {}
		if not picked.is_empty():
			var first_call: bool = picked.get("optionalForce") != null \
				and not state.get("arrival", {}).get("mobilized", []).has(picked.optionalForce)
			for at: String in ReinforcementBoard.arrival_destinations(graph, data, state, picked):
				var suffix := " · 首次调入扣 5 VP" if first_call else ""
				_choice(choices, "入场到 %s%s" % [at, suffix],
					[{"type": "place-arrival", "arrivalId": picked.id, "hex": at}])
		var fixed: Array = []
		for entry: Dictionary in placeable:
			var at: Array = ReinforcementBoard.arrival_destinations(graph, data, state, entry)
			if at.size() == 1:
				fixed.append({"type": "place-arrival", "arrivalId": entry.id, "hex": at[0]})
		if fixed.size() > 1:
			choices.append({"label": "放置 %d 枚只有一个入场格的定期增援" % fixed.size(), "actions": fixed})
		if int(window.get("fixedTokens", 0)) > 0:
			for id: String in window.get("fixedDestinations", []):
				_choice(choices, "放置固定补给 %dT · %s" % [int(window.fixedTokens), id],
					[{"type": "place-supply", "target": {"kind": "hex", "id": id}, "tokens": int(window.fixedTokens)}])
		if placeable.is_empty() and int(window.get("fixedTokens", 0)) == 0:
			for entry: Dictionary in status.blocked:
				_choice(choices, "无法入场：%s 印刷入场格全部被敌方占据，按 OCS 13.6 记录为未到场" % str(entry.id),
					[{"type": "finish-scheduled-arrivals"}])
			_choice(choices, "完成定期增援并处理可变补给", [{"type": "finish-scheduled-arrivals"}])
		return choices
	var tokens := int(window.get("variableTokens", 0))
	if tokens > 0:
		var enemy := "soviet" if side == "axis" else "axis"
		var open: Array = []
		for id: String in data.view.get("supplySources", {}).get(side, []):
			if Reinforcement.control_of(state, id, data) != enemy:
				open.append(id)
		var shown: Array = [selection.get("hex")] if open.has(selection.get("hex")) else open
		for id: String in shown:
			_choice(choices, "放置 %dT · %s" % [tokens, id],
				[{"type": "place-supply", "target": {"kind": "hex", "id": id}, "tokens": tokens}])
		_choice(choices, "放置 %dT · 地图外空军盒" % tokens,
			[{"type": "place-supply", "target": {"kind": "air-box"}, "tokens": tokens}])
	var pending: Variant = window.get("pendingAlert")
	if pending != null:
		for hex: String in ReinforcementBoard.alert_destinations(graph, data, state, pending, side,
				str(state.turn.weather.ground)):
			_choice(choices, "警戒营入场 · %s" % hex, [{"type": "place-alert", "hex": hex}])
		_choice(choices, "放弃本次警戒营", [{"type": "pass-alert"}])
	## TTW 2.4d and 1.7a — a remnant stacked with a supplied HQ can be exchanged for its parent at
	## one step, spending one Axis Pax.
	for id: String in state.get("units", {}):
		var unit: Dictionary = state.units[id]
		if str(unit.get("side")) != side or unit.get("remnantOf") == null:
			continue
		for face: String in ["combat", "move"]:
			var probe: Dictionary = state.duplicate(true)
			var rebuilt := Remnants.rebuild(probe, side,
				{"type": "rebuild-remnant", "remnantId": id, "face": face}, data)
			if not rebuilt.ok:
				continue
			_choice(choices, "重建 %s · %s · 1 人员补充点"
				% [_unit_name(state, id, data), "战斗面" if face == "combat" else "移动面"],
				[{"type": "rebuild-remnant", "remnantId": id, "face": face}])
	if tokens == 0 and pending == null:
		_choice(choices, "结束增援", [{"type": "complete-reinforcement"}])
	return choices




static func project(record: Dictionary, selection: Dictionary, data: Dictionary, viewer: String = "axis") -> Dictionary:
	var state: Dictionary = record.state
	if state.kind == "playing":
		return project_playing(record, selection, data, viewer)
	if state.kind != "setup":
		return {}
	var opening := _source(state)
	var actor: String = opening.seat
	var revision: int = record.revision
	var entries := roster(state, actor, data)
	var selected: Dictionary = {}
	for entry: Dictionary in entries:
		if entry.id == selection.get("unitId"):
			selected = entry
			break
	if selected.is_empty() and not selection.has("unitIds") and not entries.is_empty():
		selected = entries[0]
	var unit_id: Variant = selected.get("id") if not selected.is_empty() else null
	var picked_hex: Variant = selection.get("hex") if selection.has("hex") else selected.get("hex")
	var unit_ids: Array = []
	if selection.has("unitIds"):
		for id: Variant in selection.unitIds:
			if _roster_has(entries, id):
				unit_ids.append(id)
	elif unit_id != null:
		unit_ids.append(unit_id)
	var picked := {"unitId": unit_id, "unitIds": unit_ids,
		"hex": selection.get("hex") if selection.has("hex") and selection.get("hex") != null else selected.get("hex")}
	var legal := choices(state, actor, picked, data)
	var actions: Array = []
	for choice: Dictionary in legal:
		var action: Dictionary = choice.actions[0]
		if unit_ids.size() >= 2 and action.type == "ground-move":
			continue
		actions.append({
			"key": "action:%d:%d" % [revision, actions.size()],
			"label": choice.label,
			"kind": "command",
			"actionTypes": choice.actions.map(func(step: Dictionary) -> String: return step.type),
		})
	var stacks := map_stacks(state, data)
	var frame := {
		"trackers": trackers(data), "inventories": inventories(state, data, viewer),
		"aidCounters": aid_counters(data), "auxiliaryCards": auxiliary_cards(state, data, viewer),
		"mapStacks": stacks, "selectedUnits": unit_ids, "targets": [], "route": [],
	}
	# The placeable counter has no printed hex, so the marker is absent rather than null.
	if picked_hex != null:
		var layout := HexLayout.layout(str(picked_hex))
		if not layout.is_empty():
			frame.selectedHex = layout
	var view := {
		"protocolVersion": 1, "revision": revision, "actor": actor,
		"headline": "%s · 开局部署" % side_name(actor),
		"phase": "开局部署", "phaseId": "setup",
		"roster": entries, "stack": _stack(selection, stacks, entries), "stacking": [],
		"unitId": unit_id, "unitIds": unit_ids, "hex": picked_hex, "route": [],
		"actions": actions, "menu": [], "ended": false,
		"transportStock": transport_stock(opening.units, viewer, data),
		"breakdownStock": breakdown_stock(opening.units, state.get("pieces", []), data),
		"frame": frame,
	}
	return view


static func _roster_has(entries: Array, id: Variant) -> bool:
	for entry: Dictionary in entries:
		if entry.id == id:
			return true
	return false


## Counters under the clicked hex, limited to the observing side's roster like the desktop sidebar.
static func _stack(selection: Dictionary, stacks: Array, entries: Array) -> Array:
	if not selection.has("stackHex") or selection.stackHex == null:
		return []
	var stack: Dictionary = {}
	for candidate: Dictionary in stacks:
		if candidate.hex == selection.stackHex:
			stack = candidate
			break
	if stack.is_empty():
		return []
	var counters: Array = []
	for page: Array in stack.pages:
		counters.append_array(page)
	var result: Array = []
	for counter: Dictionary in counters:
		if _roster_has(entries, counter.id):
			result.append(counter)
	return result


## Map counters in the printed draw order: ground units, aircraft, airbase strengths, supply dumps.
## `layout` 缺省用 S08 的印刷网格；战役图传入 CampaignLayout 的实测格心。
static func map_stacks(state: Dictionary, data: Dictionary, layout: Callable = Callable()) -> Array:
	var opening := _source(state)
	var place: Callable = layout if layout.is_valid() else HexLayout.layout
	var stacks: Dictionary = {}
	var order: Array = []
	var push := func(counter: Dictionary, priority: bool = false) -> void:
		var hex: String = counter.hex
		if not stacks.has(hex):
			stacks[hex] = []
			order.append(hex)
		if priority:
			stacks[hex].push_front(counter)
		else:
			stacks[hex].append(counter)
	# OCS 16.0 — Hedgehog levels are printed on the map over the hex. The opening keeps
	# them as a printed list; play keeps them keyed by hex.
	var hedgehogs: Array = []
	if state.kind == "playing":
		for hex: String in state.get("hedgehogs", {}):
			var entry: Variant = state.hedgehogs[hex]
			if entry is Dictionary:
				hedgehogs.append({"hex": hex, "side": str(entry.get("side", "")),
					"level": int(entry.get("level", 0))})
	else:
		for entry: Variant in opening.get("hedgehogs", []):
			if entry is Dictionary:
				hedgehogs.append(entry)
	for entry: Dictionary in hedgehogs:
		var hex := str(entry.get("hex", ""))
		var hedgehog_side := str(entry.get("side", ""))
		var hedgehog_level := int(entry.get("level", 0))
		if hex.is_empty() or (hedgehog_side != "axis" and hedgehog_side != "soviet"):
			continue
		var hedgehog_asset := _marker_asset(data, "Hedgehog %d" % hedgehog_level)
		if hedgehog_asset.is_empty():
			continue
		push.call({"id": "hedgehog:%s" % hex, "hex": hex, "asset": hedgehog_asset,
			"label": "%s %d 级工事" % ["轴心" if hedgehog_side == "axis" else "苏军", hedgehog_level]})
	# OCS 14.8b — Trainbusting markers are map counters, drawn before the units in the hex.
	if state.kind == "playing":
		for marker: Variant in state.get("trainbusting", []):
			if not marker is Dictionary:
				continue
			var side := str((marker as Dictionary).get("side", ""))
			var hex := str((marker as Dictionary).get("hex", ""))
			if side != "axis" and side != "soviet":
				continue
			if hex.is_empty():
				continue
			var asset := _marker_asset(data, "Trainbusting - Axis" if side == "axis" else "Trainbusting - Allied")
			if asset.is_empty():
				continue
			push.call({"id": "trainbusting:%s:%s" % [side, hex], "hex": hex, "asset": asset,
				"label": "%s运输破坏" % ("轴心" if side == "axis" else "苏军")})
	var marked_reserves: Dictionary = {}
	for id: String in opening.units:
		var unit: Dictionary = opening.units[id]
		var definition := _definition(data, str(unit.get("definition", "")))
		var asset: Variant = definition.get("faces", {}).get("combat")
		var label: String = definition.get("name", id)
		var show_reserve: bool = unit.get("reserve") != null \
			and not marked_reserves.has("%s:%s" % [unit.side, unit.hex])
		if show_reserve:
			marked_reserves["%s:%s" % [unit.side, unit.hex]] = true
		var counter := {"id": id, "hex": unit.hex, "asset": asset, "label": label,
			"badges": _ground_badges(unit, data, show_reserve,
				state.kind == "playing" and Fuel.has_bulk_fuel(state, id))}
		push.call(counter)
	var mission: Variant = state.get("airMission")
	var flight_hex := ""
	var flying: Dictionary = {}
	var returning: Dictionary = {}
	if mission is Dictionary:
		var step: Dictionary = (mission as Dictionary).get("step", {})
		if str(step.get("kind", "")) != "return":
			var target: Variant = (mission as Dictionary).get("target", {})
			if target is Dictionary and str((target as Dictionary).get("kind", "")) == "hex":
				flight_hex = str((target as Dictionary).get("hex", ""))
		for flight: Variant in (mission as Dictionary).get("flights", []):
			if flight is Dictionary:
				flying[str((flight as Dictionary).get("id", ""))] = true
		var interceptor: Variant = (mission as Dictionary).get("interceptor")
		if interceptor is Dictionary:
			flying[str((interceptor as Dictionary).get("id", ""))] = true
		for id: Variant in (mission as Dictionary).get("returning", []):
			returning[str(id)] = true
	for piece: Dictionary in opening.pieces:
		if piece.kind != "aircraft" or piece.location.kind != "hex":
			continue
		var definition := _definition(data, piece.definition)
		var face: Variant = definition.get("faces", {}).get("move" if piece.get("reduced") else "combat")
		var badges: Array = []
		var is_returning: bool = returning.has(str(piece.id))
		var is_flying: bool = not flight_hex.is_empty() and str(piece.location.hex) == flight_hex \
			and flying.has(str(piece.id))
		if is_returning:
			badges.append({"text": "返", "label": "待返航"})
		elif piece.get("active") == false:
			badges.append({"text": "停", "label": "非激活"})
		elif is_flying:
			badges.append({"text": "飞", "label": "执行空军任务"})
		push.call({"id": piece.id, "hex": piece.location.hex, "asset": face,
			"label": definition.get("name", piece.id), "badges": badges}, is_flying or is_returning)
	for airbase: Dictionary in opening.get("airBases", data.deployment.get("airBases", [])):
		var marker := _marker_asset(data, "Airbase Strength %d" % airbase.level)
		if marker.is_empty():
			continue
		push.call({"id": "airfield:%s:%s" % [airbase.side, airbase.hex], "hex": airbase.hex, "asset": marker,
			"label": "%s %d 级机场" % [side_name(airbase.side), airbase.level]})
	for id: String in opening.dumps:
		var dump: Dictionary = opening.dumps[id]
		if dump.location != "on-map" or int(dump.tokens) <= 0:
			continue
		# 08 把格号编在 id 里（...:hex:...），战役包直接给 hex 字段。
		var hex := str(dump.get("hex", ""))
		if hex.is_empty():
			hex = id.substr(id.find(":hex:") + 5)
		for counter: Dictionary in supply_counters(id, int(dump.tokens), data):
			var placed: Dictionary = counter.duplicate()
			placed.hex = hex
			push.call(placed)
	var result: Array = []
	for hex: String in order:
		var placement: Dictionary = place.call(hex)
		if placement.is_empty():
			continue
		result.append({"hex": hex, "x": placement.x, "y": placement.y, "scale": placement.scale,
			"pages": HexLayout.pages(stacks[hex], placement.scale)})
	return result


## Printed record track and counter boxes, mirroring scorpion-boxes.ts for the opening.
static func trackers(data: Dictionary) -> Array:
	var first: Dictionary = data.view.firstTurn
	var freeze: bool = str(first.ground) == "freeze"
	var trackers := [
		{"cell": 10 + int(first.number), "id": "turn", "asset": _marker_asset(data, "Turn"),
			"label": "第 %d 回合　%s" % [int(first.number), str(first.date)]},
		{"cell": 21 if freeze else 22, "id": "ground", "asset": _marker_asset(data, "Ground"),
			"label": "冻结" if freeze else "解冻"},
	]
	var flights := {"none": [23, "禁飞"], "limited": [24, "飞行受限"], "normal": [25, "正常飞行"]}
	var flight: Array = flights.get(str(first.flight), [25, "正常飞行"])
	trackers.append({"cell": int(flight[0]), "id": "flight", "asset": _marker_asset(data, "Flight"),
		"label": str(flight[1])})
	var vp := int(first.vp)
	trackers.append({"cell": 33 + clampi(vp, -5, 20), "id": "vp",
		"asset": _marker_asset(data, "Soviet VPs Tracker"), "label": "苏军净胜利分 %d" % vp})
	return trackers


static func inventories(state: Dictionary, data: Dictionary, viewer: String) -> Array:
	var opening := _source(state)
	var cells := {"axis": {"dead": 19, "air": 20}, "soviet": {"dead": 27, "air": 26}}
	var names := {"axis": "轴心国", "soviet": "苏联"}
	var boxes: Array = []
	for side: String in ["axis", "soviet"]:
		for kind: String in ["dead-pile", "off-map-air"]:
			var hidden: bool = kind == "off-map-air" and viewer != side
			var counters: Array = []
			if not hidden:
				for piece: Dictionary in opening.pieces:
					if piece.side != side or piece.location.kind != kind:
						continue
					var definition := _definition(data, piece.definition)
					var faces: Dictionary = definition.get("faces", {})
					var asset: Variant = faces.get("move") if piece.get("reduced") else faces.get("combat")
					var counter := {"id": piece.id, "asset": asset, "label": definition.get("name", piece.id)}
					if kind == "off-map-air" and piece.get("active") == false:
						counter.badges = [{"text": "停", "label": "非激活"}]
					counters.append(counter)
			var cell: int = int(cells[side].dead) if kind == "dead-pile" else int(cells[side].air)
			var label: String = "%s死人堆" % names[side] if kind == "dead-pile" else "%s地图外空军" % names[side]
			boxes.append({"cell": cell, "label": label, "counters": counters, "hidden": hidden})
	return boxes


## Soviet aid card keeps the two army-group artillery markers on their ready slots.
static func aid_counters(data: Dictionary) -> Array:
	var refs := ["1st Ukr Arty Ready", "2nd Ukr Arty Ready"]
	var ids := ["first-ukrainian", "second-ukrainian"]
	var slots := [[907.0, 943.0], [947.0, 943.0]]
	var counters: Array = []
	for index in 2:
		counters.append({"id": "artillery:%s" % ids[index],
			"label": "第 %d 乌克兰方面军炮击标记 · 就绪" % (index + 1),
			"asset": _marker_asset(data, refs[index]),
			"x": slots[index][0], "y": slots[index][1], "size": 35.0})
	return counters


static func auxiliary_cards(state: Dictionary, data: Dictionary, viewer: String) -> Dictionary:
	var boxes: Array = inventories(state, data, viewer)
	var soviet := _reserve_card("soviet", state, data)
	var pax: Variant = _pax_marker(state, "soviet", data)
	if pax != null:
		soviet.counters.append(pax)
	return {
		"axis-off-map": _axis_card(state, data),
		"soviet-off-map": soviet,
		"turn-weather": _turn_card(state, data),
		"axis-dead": _dead_card(boxes, 19),
		"soviet-dead": _dead_card(boxes, 27),
		"rail-sea-cap": {"counters": [], "captions": [
			{"x": 28.0, "y": 276.0, "text": "瓶中蝎：双方铁路运力 0，海运运力 0"}]},
	}


static func _axis_card(state: Dictionary, data: Dictionary) -> Dictionary:
	var opening := _source(state)
	var card := _reserve_card("axis", state, data)
	var strips: Array = data.view.get("airstrips", [])
	for index in strips.size():
		var strip: Dictionary = strips[index]
		card.counters.append({"id": "airstrip:%s" % str(strip.definition), "asset": strip.get("asset", ""),
			"label": "可用简易跑道 %d" % (index + 1), "x": 183.0 + index * 75.0, "y": 438.0, "size": 54.0})
	# TTW S08 p.55 — the 1st Corps is in the setup snapshot, the 4th Corps starts available.
	var slots := ["hq:id:4150", "hq:id:4151"]
	for index in slots.size():
		var definition: String = slots[index]
		var source := _definition(data, definition)
		if not (source.get("abilities", []) as Array).has("kessel_supply"):
			continue
		var on_map := false
		for id: String in opening.units:
			if opening.units[id].definition == definition:
				on_map = true
		var dead := false
		for piece: Dictionary in opening.pieces:
			if piece.definition == definition and piece.location.kind == "dead-pile":
				dead = true
		if not on_map and not dead:
			card.counters.append({"id": "kessel-box:%s" % definition,
				"asset": source.get("faces", {}).get("combat"),
				"label": "%s · 可放置" % str(source.get("name", definition)),
				"x": 219.0 + 74.0 * index, "y": 729.0, "size": 54.0})
	for index in opening.get("availableAlerts", []).size():
		var alert: Dictionary = opening.availableAlerts[index]
		var source := _definition(data, alert.definition)
		card.counters.append({"id": "alert-pool:%s" % str(alert.id),
			"asset": source.get("faces", {}).get("combat"), "label": str(source.get("name", alert.definition)),
			"x": 418.0 + 75.0 * (index % 4), "y": 595.0 + floor(index / 4.0) * 75.0, "size": 55.0})
	var remnants := ["land:id:3999", "land:id:4499"]
	for index in remnants.size():
		var definition: String = remnants[index]
		var in_units := false
		for id: String in opening.units:
			if opening.units[id].definition == definition:
				in_units = true
		if in_units:
			continue
		var asset: Variant = _definition(data, definition).get("faces", {}).get("combat")
		if asset == null:
			continue
		card.counters.append({"id": "remnant-pool:%s" % definition, "asset": asset,
			"label": "可用德军残部营", "x": 183.0 + index * 75.0, "y": 317.0, "size": 54.0})
	var pax: Variant = _pax_marker(state, "axis", data)
	if pax != null:
		card.counters.append(pax)
	return card


static func _reserve_card(side: String, state: Dictionary, data: Dictionary) -> Dictionary:
	var opening := _source(state)
	var used: Dictionary = {}
	for id: String in opening.units:
		var unit: Dictionary = opening.units[id]
		if unit.side == side and unit.get("reserve") != null:
			used[unit.hex] = true
	var count: int = max(0, 6 - used.size())
	var axis: bool = side == "axis"
	var card := {"counters": [], "captions": []}
	for index in count:
		card.counters.append({"id": "reserve:%s:%d" % [side, index], "label": "可用预备标记",
			"asset": _marker_asset(data, "Axis Reserve" if axis else "Sov Reserve"),
			"x": (256.0 if axis else 196.0) + index * 93.0, "y": 852.0 if axis else 1176.0, "size": 50.0})
	var label := "剩余预备标记 %d" % count
	card.counters.append({"id": "reserve-count:%s" % side, "label": label,
		"asset": _marker_asset(data, "Axis Reserves Tracker" if axis else "Soviet Reserves Tracker"),
		"x": 915.0, "y": 852.0 if axis else 1176.0, "size": 57.0,
		"badges": [{"label": label, "text": str(count)}]})
	return card


static func _turn_card(state: Dictionary, data: Dictionary) -> Dictionary:
	var playing: bool = state.kind == "playing"
	var first: Dictionary = data.view.firstTurn
	var number := int(state.turn.number) if playing else int(first.number)
	var dates: Array = data.view.get("dates", [])
	var date: String = str(dates[number - 1]) if number >= 1 and number <= dates.size() else str(first.date)
	var ground := str(state.turn.weather.ground) if playing else str(first.ground)
	var freeze: bool = ground == "freeze"
	var card := {"counters": [], "captions": []}
	card.counters.append({"id": "track-year", "label": date.substr(0, 4),
		"asset": _marker_asset(data, "Year", "move"), "x": 107.0, "y": 120.0, "size": 50.0})
	card.counters.append({"id": "track-month", "label": date.substr(0, 7),
		"asset": _marker_asset(data, "Month"), "x": 606.0 if int(date.substr(5, 2)) == 1 else 696.0,
		"y": 113.0, "size": 42.0})
	card.counters.append({"id": "track-turn", "label": "第 %d 回合 · %s" % [number, date],
		"asset": _marker_asset(data, "Turn"), "x": _day_slot(date), "y": 324.0, "size": 36.0})
	if playing and str(state.turn.step.kind) == "player-turn":
		var player_turn := 1 if str(state.cursor.phasing) == str(state.cursor.first) else 2
		card.counters.append({"id": "track-player-turn", "label": "第 %d 个玩家回合" % player_turn,
			"asset": _marker_asset(data, "Player Turn", "move" if player_turn == 2 else "combat"),
			"x": 795.0, "y": 219.0, "size": 51.0})
	card.counters.append({"id": "track-ground", "asset": _marker_asset(data, "Ground"),
		"label": "冻结" if freeze else "解冻", "x": 547.0 if freeze else 631.0, "y": 504.0, "size": 43.0})
	var flight: Array = []
	if playing:
		var flights := {"normal": [742.0, "正常飞行"], "limited": [825.0, "飞行受限"], "none": [909.0, "禁飞"]}
		flight = flights.get(str(state.turn.weather.flight), [742.0, "正常飞行"])
	else:
		var flights := {"normal": [742.0, "正常飞行"], "limited": [825.0, "飞行受限"], "none": [909.0, "禁飞"]}
		flight = flights.get(str(first.flight), [742.0, "正常飞行"])
	card.counters.append({"id": "track-flight", "asset": _marker_asset(data, "Flight"),
		"label": str(flight[1]), "x": flight[0], "y": 659.0, "size": 41.0})
	return card


static func _day_slot(date: String) -> float:
	var days := [1, 5, 8, 12, 15, 19, 22, 26, 29]
	return 121.0 + days.find(int(date.substr(8, 2))) * 90.0


static func _dead_card(boxes: Array, cell: int) -> Dictionary:
	var contents: Array = []
	for box: Dictionary in boxes:
		if int(box.get("cell", 0)) == cell:
			contents = box.get("counters", [])
	var count := contents.size()
	var columns: int = max(1, int(ceil(sqrt(count * 1.4)))) if count else 1
	var rows: int = max(1, int(ceil(float(count) / columns)))
	var pitch: float = minf(76.0, minf(840.0 / columns, 480.0 / rows))
	var counters: Array = []
	for index in count:
		var counter: Dictionary = contents[index].duplicate()
		counter.x = 65.0 + pitch * (index % columns)
		counter.y = 130.0 + pitch * int(index / columns)
		counter.size = pitch - 6.0
		counters.append(counter)
	return {"counters": counters, "captions": []}


## OCS v4.3 §12 — printed supply counters: every four tons become one SP counter.
static func supply_counters(id: String, tokens: int, data: Dictionary) -> Array:
	var counters: Array = []
	var left := tokens
	while left > 0:
		var points: int = min(5, left / 4)
		var used: int = points * 4 if points else left
		var label: String = "%d SP" % points if points else "%dT" % used
		var ref: String = "Supply Point %d" % points if points else "Supply Ton %dT" % used
		var asset := _marker_asset(data, ref)
		if asset.is_empty():
			break
		counters.append({"id": "%s:%d" % [id, counters.size() + 1], "label": label, "asset": asset})
		left -= used
	return counters


## TTW 13.2c — printed transport denominations on the board, counted per side like the sidebar.
static func transport_stock(units: Dictionary, side: String, data: Dictionary) -> Array:
	var rows: Array = []
	for row: Dictionary in data.view.transportRows:
		if row.side != side:
			continue
		rows.append({"side": row.side, "mobility": row.mobility, "allowance": row.allowance,
			"points": row.points, "inUse": 0, "limit": row.get("limit")})
	for id: Variant in units:
		var unit: Dictionary = units[id]
		# organicTruck carries the load label ('full'/'empty') rather than a boolean.
		if unit.get("side") != side or unit.get("combat") == true or unit.get("organicTruck") != null:
			continue
		var definition: Dictionary = data.view.catalog.definitions.get(unit.get("definition"), {})
		# TTW 13.2c — bucket by the printed counter, not by the deployed fields the board may have
		# changed (mode swaps, extenders). Track-mobility and organic-truck counters are not stock.
		if definition.get("kind") != "transport" or definition.get("abilities", []).has("organic_truck"):
			continue
		var profile: Variant = definition.get("moveProfile")
		if not profile is Dictionary or str(profile.get("mobility")) == "track":
			continue
		var points: Variant = definition.get("transport")
		if points == null:
			continue
		for row: Dictionary in rows:
			if row.mobility == profile.get("mobility") and row.allowance == profile.get("allowance") \
					and row.points == int(points):
				row.inUse += 1
				break
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.mobility != b.mobility:
			return a.mobility < b.mobility
		if a.allowance != b.allowance:
			return a.allowance < b.allowance
		return a.points < b.points)
	return rows


## TTW 1.6e — every breakdown definition owns physical copies; the opening board has none deployed.
static func breakdown_stock(units: Dictionary, pieces: Array, data: Dictionary) -> Array:
	var rows: Array = []
	if data.view.breakdownRows.is_empty():
		return rows
	var occupied := {}
	var in_use := {}
	for id: Variant in units:
		occupied[str(id)] = true
		var definition: Variant = units[id].get("definition")
		in_use[definition] = in_use.get(definition, 0) + 1
	for piece: Dictionary in pieces:
		occupied[str(piece.id)] = true
		in_use[piece.definition] = in_use.get(piece.definition, 0) + 1
	for row: Dictionary in data.view.breakdownRows:
		if row.get("side") == null:
			continue
		var used: int = in_use.get(row.definition, 0)
		var wanted: int = 1 if row.copies == null else max(0, int(row.copies) - used)
		var ids: Array = []
		var copy := 1
		while ids.size() < wanted:
			var id := "breakdown:%s:%d" % [row.definition, copy]
			if not occupied.has(id):
				ids.append(id)
			copy += 1
		rows.append({"definition": row.definition, "side": row.side, "pool": row.pool,
			"copies": row.copies, "inUse": used, "availableIds": ids})
	return rows


static func _ground_badges(unit: Dictionary, data: Dictionary, show_reserve: bool,
		bulk_fuel: bool = false) -> Array:
	var badges: Array = []
	if unit.get("disorganized"):
		badges.append(_badge(data, "DG (Disorganized)", "混乱", "DG"))
	if unit.get("reserve"):
		if show_reserve:
			badges.append(_badge(data, "Axis Reserve" if unit.side == "axis" else "Sov Reserve", "预备", "预"))
		else:
			badges.append({"label": "同格预备堆叠", "text": "预"})
	if unit.get("exploit"):
		badges.append(_badge(data, "Exploit %s" % str(unit.get("exploitRating", "")), "进击", "进"))
	if unit.get("outOfSupply"):
		badges.append(_badge(data, "Out of Supply", "断补", "断"))
	if unit.get("internalStocks") == "low":
		badges.append(_badge(data, "Low/Exhausted", "部队储备低下", "低"))
	if unit.get("internalStocks") == "exhausted":
		badges.append(_badge(data, "Exhausted", "部队储备耗尽", "耗"))
	if int(unit.get("stepsLost", 0)) > 0:
		var steps: int = int(unit.stepsLost)
		badges.append(_badge(data, "Step Loss %d" % steps, "已损失 %d 步" % steps, str(steps)))
	# OCS 12.5c — 批量油覆盖到己方清理阶段；单枚油只标记本阶段。
	if bulk_fuel:
		var fuel_asset := "misc_fueled-Sv.png" if str(unit.get("side", "")) == "soviet" else "misc_fueled.png"
		badges.append({"label": "已获燃料，有效至己方清理阶段", "asset": fuel_asset})
	elif unit.get("fueled") == true:
		badges.append({"label": "本阶段已加油", "text": "油"})
	if unit.has("transportCargoTokens") or unit.get("organicTruck"):
		var tokens: int = int(unit.get("transportCargoTokens", 4 if unit.get("organicTruck") == "full" else 0))
		var label: String = "装载 %dT" % tokens if tokens else "空载"
		var organic: String = ""
		if unit.get("organicTruck") and tokens >= 1 and tokens <= 4:
			organic = "F Organic c.png" if tokens == 4 else "%dT Organic c.png" % tokens
		badges.append({"label": label, "asset": organic} if not organic.is_empty()
			else {"label": label, "text": "%dT" % tokens if tokens else "空"})
	return badges


static func _badge(data: Dictionary, ref: String, label: String, text: String) -> Dictionary:
	var asset := _marker_asset(data, ref)
	return {"label": label, "asset": asset} if not asset.is_empty() else {"label": label, "text": text}


static func _marker_asset(data: Dictionary, ref: String, face: String = "combat") -> String:
	var marker: Dictionary = data.view.catalog.markers.get(ref, {})
	var asset: Variant = marker.get(face)
	return "" if asset == null else str(asset)


## src/view/scorpion-auxiliary-cards.ts only draws the Pax trackers once play starts.
static func _pax_marker(state: Dictionary, side: String, data: Dictionary) -> Variant:
	if state.kind != "playing":
		return null
	var value: int = int(state.get("pax", {}).get(side, 0))
	var asset := _marker_asset(data, "German Pax Tracker" if side == "axis" else "Soviet Pax Tracker")
	if asset == "":
		return null
	var label := "人员补充点 %d" % value
	var x := 54.0 if side == "axis" else 58.0
	if value > 0:
		x = (255.0 if side == "axis" else 265.0) + 82.0 * (min(9, value) - 1)
	return {"id": "pax:%s" % side, "label": label, "asset": asset, "x": x, "y": 174.0, "size": 32.0,
		"badges": [{"label": label, "text": str(value)}]}


static func _definition(data: Dictionary, id: String) -> Dictionary:
	return data.view.catalog.definitions.get(id, {})


## Godot's sort_custom is not stable; decorate so equal keys keep the printed order.
static func _stable_sort(items: Array, less: Callable) -> Array:
	var decorated: Array = []
	for index in items.size():
		decorated.append({"item": items[index], "index": index})
	decorated.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		if less.call(left.item, right.item):
			return true
		if less.call(right.item, left.item):
			return false
		return left.index < right.index)
	var result: Array = []
	for entry: Dictionary in decorated:
		result.append(entry.item)
	return result


## ── 右键/单位菜单（对照 desktop/local/actions.mjs、interaction.mjs、replies.mjs） ──
## menu 字段不参与 runner 视图对照；被比对的 actions 列表仍只由 playing_choices 等生成。
static func menu_entries(state: Dictionary, side: String, selection: Dictionary, data: Dictionary) -> Array:
	var menu: Array = []
	if state.get("kind") != "playing" or state.get("victory") != null:
		return menu
	if state.get("reroll") is Dictionary:
		if side == state.get("rerollHolder"):
			var faces: Array = state.reroll.current.draw.value.faces
			for decision: String in ["keep", "reroll"]:
				menu.append({"label": "%s · 骰面 %s" % ["保留" if decision == "keep" else "重掷", str(faces)],
					"actions": [{"type": "resolve-reroll", "decision": decision}]})
		return menu
	# 夺取窗口是阻塞状态：面板只给结算，其它命令等窗口结清（会话层同样会拒）。
	if state.get("capture") != null:
		_append_capture_menu(state, side, data, menu)
		return menu
	if state.get("breakdownAbsorb") is Dictionary:
		_append_breakdown_absorb_menu(state, side, data, menu)
		return menu
	# 空军任务待应答时也锁盘：只有当事方能出决策行（会话层同样会拒其它命令）。
	if state.get("airfieldCapacityChoice") is Dictionary:
		_append_air_capacity_menu(state, side, data, menu)
		if menu.is_empty():
			menu.append({"label": "等待机场超容结算", "group": "空军任务", "actions": []})
		return menu
	if state.get("airMission") is Dictionary:
		var step_kind := str(state.airMission.get("step", {}).get("kind", ""))
		if step_kind == "barrage":
			var barrage: Variant = state.get("barrage")
			if barrage is Dictionary:
				_append_barrage_reply_menu(state, side, barrage, data, menu)
			if menu.is_empty():
				menu.append({"label": "等待空中炮击结算", "group": "空军任务", "actions": []})
			return menu
		if side == AirOperations.pending_actor(state):
			_append_air_pending_menu(state, side, data, menu)
		if not menu.is_empty():
			return menu
	_append_unit_menu(state, side, selection, data, menu)
	_append_air_refit_menu(state, side, selection, data, menu)
	_append_move_menu(state, side, selection, data, menu)
	_append_breakdown_menu(state, side, selection, data, menu)
	_append_extender_menu(state, side, selection, data, menu)
	_append_overrun_rows(state, side, selection, data, menu)
	_append_overrun_continue_rows(state, side, selection, data, menu)
	_append_kessel_move_rows(state, side, selection, data, menu)
	_append_transport_fuel_menu(state, side, selection, data, menu)
	_append_repack_rows(state, side, selection, data, menu)
	menu.append_array(LogisticsMenu.entries(state, side, selection, data))
	_append_kessel_rows(state, side, selection, data, menu)
	_append_engage_menu(state, side, selection, data, menu)
	_append_hedgehog_menu(state, side, selection, data, menu)
	_append_airfield_menu(state, side, selection, data, menu)
	_append_combat_menu(state, side, data, menu)
	_append_barrage_menu(state, side, selection, data, menu)
	_append_air_launch_menu(state, side, selection, data, menu)
	return menu


## TTW 2.3a / Q05 — 轴心增援阶段可把 Kessel 司令部放回有本方战斗算子的格，或把盘上的移除。
static func _append_kessel_rows(state: Dictionary, side: String, selection: Dictionary,
		data: Dictionary, menu: Array) -> void:
	if not Kessel.window(state, side):
		return
	var unit_id := _selected_unit_id(selection)
	if not unit_id.is_empty():
		var unit: Dictionary = state.get("units", {}).get(unit_id, {})
		var headquarters: Variant = unit.get("headquarters")
		if headquarters is Dictionary and (headquarters as Dictionary).get("kessel") == true \
				and str(unit.get("side", "")) == side:
			menu.append({"label": "移除 Kessel 司令部 %s" % _tail(unit_id), "group": "Kessel",
				"actions": [{"type": "remove-kessel-hq", "unitId": unit_id}]})
			return
	var hex := str(selection.get("hex", ""))
	if hex.is_empty() and not unit_id.is_empty():
		hex = str(state.get("units", {}).get(unit_id, {}).get("hex", ""))
	if hex.is_empty():
		return
	for slot: Dictionary in Kessel.slots(state, data):
		if not slot.get("ready", false):
			continue
		menu.append({"label": "部署 Kessel 司令部 %s · 格 %s" % [_tail(str(slot.definition)), hex],
			"group": "Kessel", "actions": [{"type": "place-kessel-hq",
				"definition": str(slot.definition), "hex": hex}]})


static func _append_unit_menu(state: Dictionary, side: String, selection: Dictionary, data: Dictionary, menu: Array) -> void:
	var unit_id: Variant = selection.get("unitId")
	if unit_id == null:
		var ids: Array = selection.get("unitIds", [])
		if ids.size() == 1:
			unit_id = ids[0]
	if unit_id == null:
		return
	var uid := str(unit_id)
	var unit: Dictionary = state.get("units", {}).get(uid, {})
	if unit.is_empty() or str(unit.get("side", "")) != side:
		return
	var phase := str(state.get("cursor", {}).get("phase", ""))
	var moved: Array = state.get("moved", [])
	if phase == "movement" and not moved.has(uid):
		if unit.get("combat") == true and unit.get("reserve") == null:
			var to_face := "combat" if unit.get("moveMode") == true else "move"
			var face_label := "战斗面" if to_face == "combat" else "移动面"
			menu.append({"label": "切换到%s" % face_label, "group": "模式",
				"actions": [{"type": "set-ground-mode", "unitId": uid, "face": to_face}]})
			if unit.get("disorganized") != true and unit.get("exploit") != true:
				menu.append({"label": "进入预备队", "group": "预备队",
					"actions": [{"type": "mark-reserve", "unitId": uid}]})
		elif unit.get("reserve") != null:
			menu.append({"label": "取消预备队状态", "group": "预备队",
				"actions": [{"type": "leave-reserve", "unitId": uid}]})
	if unit.get("reserve") != null and phase != "movement":
		menu.append({"label": "释放预备队", "group": "预备队",
			"actions": [{"type": "release-reserve", "unitId": uid}]})


## OCS 20.0a — 选中多步战斗单位且本阶段尚未移动时，逐条列出可拆出的 1 RE 拆分单位。
static func _append_breakdown_menu(state: Dictionary, side: String, selection: Dictionary, data: Dictionary,
		menu: Array) -> void:
	var parent_id := _selected_unit_id(selection)
	if parent_id.is_empty():
		return
	for option: Dictionary in Breakdown.options(state, side, parent_id, data):
		menu.append({"label": "拆出 %s · 1 步" % str(option.name), "group": "拆分",
			"actions": [{"type": "detach-breakdown", "parentId": parent_id,
				"definitions": [str(option.definition)]}]})


## OCS 12.7e — 延补队崩溃：本方移动阶段、未行动，落点须在射程内且有补给 trace。
static func _append_extender_menu(state: Dictionary, side: String, selection: Dictionary,
		data: Dictionary, menu: Array) -> void:
	var unit_id := _selected_unit_id(selection)
	if unit_id.is_empty():
		return
	var unit: Dictionary = state.get("units", {}).get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != side or unit.get("extender") == null:
		return
	if str(state.get("cursor", {}).get("phase", "")) != "movement" \
			or (state.get("moved", []) as Array).has(unit_id):
		return
	var plans: Array = Extender.displacements(state, side, [unit_id], data)
	if plans.is_empty():
		return
	for destination: String in (plans[0].get("destinations", []) as Array):
		menu.append({"label": "延补队崩溃 → %s" % destination, "group": "延补队",
			"actions": [{"type": "collapse-extender", "unitId": unit_id, "destination": destination}]})


## OCS 20.0d — 段末吸收窗口：只列义务清单里的母单位与拆分单位，玩家逐条并回。
static func _append_breakdown_absorb_menu(state: Dictionary, side: String, data: Dictionary, menu: Array) -> void:
	var window: Dictionary = state.get("breakdownAbsorb", {})
	if str(window.get("side", "")) != side:
		return
	var units: Dictionary = state.get("units", {})
	var names: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	for obligation: Dictionary in (window.get("obligations", []) as Array):
		var parent_id := str(obligation.get("parentId", ""))
		var parent: Dictionary = units.get(parent_id, {})
		var parent_name := str((names.get(parent.get("definition", ""), {}) as Dictionary).get(
			"name", parent_id))
		for detached_id: Variant in (obligation.get("breakdownIds", []) as Array):
			var detached: Dictionary = units.get(str(detached_id), {})
			var detached_name := str((names.get(detached.get("definition", ""), {}) as Dictionary).get(
				"name", str(detached_id)))
			menu.append({"label": "吸收 %s 回 %s" % [detached_name, parent_name], "group": "拆分吸收",
				"actions": [{"type": "absorb-breakdown", "parentId": parent_id,
					"breakdownId": str(detached_id)}]})


## OCS v4.3 §2.2 / §14.2 — 飞机整备阶段逐架列出本方机场的 Inactive 飞机；首架带 1T 机场费，
## 同一机场再整备则免费。机场被敌方 ZOC 封锁或名额已满时不出行。
static func _append_air_refit_menu(state: Dictionary, side: String, selection: Dictionary,
		data: Dictionary, menu: Array) -> void:
	if str(state.get("cursor", {}).get("phase", "")) != "aircraft-refit":
		return
	for option: Dictionary in AirRefit.base_options(state, side, data):
		menu.append({"label": "整备 %s · %s%s" % [str(option.hex), _tail(str(option.id)),
			"" if option.paid else " · 1T"], "group": "飞机整备",
			"actions": [{"type": "refit-aircraft", "id": str(option.id), "hex": str(option.hex)}]})
	if side != "soviet":
		return
	var plan_value: Variant = state.get("dropPlan")
	var plan: Dictionary = plan_value if plan_value is Dictionary else {}
	if not plan.is_empty():
		var dates: Array = data.get("view", {}).get("dates", [])
		menu.append({"label": "取消空投计划 %s → %s" % [_unit_name(state, str(plan.get("unitId", "")), data),
			str(plan.get("target", ""))], "group": "空投计划",
			"actions": [{"type": "cancel-air-drop"}]})
		if int(plan.get("turn", 0)) < dates.size():
			menu.append({"label": "延后空投至 T%d" % (int(plan.get("turn", 0)) + 1), "group": "空投计划",
				"actions": [{"type": "delay-air-drop"}]})
		return
	var target_hex := str(selection.get("hex", ""))
	var terrains: Dictionary = data.get("view", {}).get("mapGraph", {}).get("terrains", {})
	var axis_sources: Array = data.get("view", {}).get("supplySources", {}).get("axis", [])
	var dates: Array = data.get("view", {}).get("dates", [])
	var earliest := int(state.get("cursor", {}).get("turn", 0)) + 2
	if target_hex.is_empty() or not terrains.has(target_hex) or axis_sources.has(target_hex) \
			or earliest > dates.size():
		return
	for unit_id: String in (state.get("units", {}) as Dictionary):
		var unit: Dictionary = state.get("units", {}).get(unit_id, {})
		if str(unit.get("side", "")) != side or not DropPlan.eligible_unit(unit, data):
			continue
		menu.append({"label": "计划空投 %s → %s · T%d" % [_unit_name(state, unit_id, data),
			target_hex, earliest], "group": "空投计划",
			"actions": [{"type": "plan-air-drop", "unitId": unit_id, "target": target_hex,
				"turn": earliest}]})
		return


## OCS 6.1 — the move rows of desktop `moveChoices`: the clicked hex (or an explicit path) is offered
## only when the whole leg passes the same check the command runs. A mechanised combat face that still
## needs fuel gets one row per payable source, carrying `fuelDumpId`.
static func _append_move_menu(state: Dictionary, side: String, selection: Dictionary,
		data: Dictionary, menu: Array) -> void:
	if str(state.get("cursor", {}).get("phase", "")) not in ["movement", "reaction", "exploitation"]:
		return
	if str(state.get("turn", {}).get("weather", {}).get("ground", "")) != "freeze":
		return
	var unit_id := ""
	var ids: Array = selection.get("unitIds", [])
	if selection.get("unitId") != null:
		unit_id = str(selection.unitId)
	elif ids.size() == 1:
		unit_id = str(ids[0])
	if unit_id.is_empty():
		return
	var unit: Dictionary = state.get("units", {}).get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != side:
		return
	## 桌面 interaction.mjs `moveChoices`：已移动算子只有在本段暂停运输槽指向它时才保留移动行，
	## 与 GroundMove.check 的 continuing 同口径；其余已移动算子不出行。
	var activity: Dictionary = state.get("groundActivity", {}) if state.get("groundActivity") is Dictionary else {}
	var paused: Dictionary = activity.get("transport", {}) if activity.get("transport") is Dictionary else {}
	var continuing: bool = unit.get("combat") != true and paused.get("unitId") == unit_id
	if unit.get("extender") != null or (state.get("moved", []).has(unit_id) and not continuing):
		return
	if int(unit.get("allowance", 0)) <= 0:
		return
	var from := str(unit.get("hex", ""))
	var path: Array = []
	var requested: Variant = selection.get("path")
	if requested is Array and not (requested as Array).is_empty():
		for hex: Variant in requested:
			path.append(str(hex))
	elif selection.get("hex") != null:
		var target := str(selection.hex)
		if target != from and _neighbors(data).get(from, []).has(target):
			path = [target]
	## 与桌面一致：没点邻格（或点的是自己那格）就不出移动行，避免把整圈邻格摊在侧栏。
	if path.is_empty():
		return
	var needs_fuel := Fuel.needs_fuel(unit, side) and not Fuel.has_bulk_fuel(state, unit_id)
	if not needs_fuel and GroundMove.check(state, side, unit_id, path, data).ok:
		var destination := str(path[path.size() - 1])
		menu.append({"label": "移动到 %s" % destination, "group": "移动",
			"actions": [{"type": "ground-move", "unitId": unit_id, "path": path}]})
		return
	if not needs_fuel or not GroundMove.check(state, side, unit_id, path, data, true).ok:
		return
	## OCS 12.5c — 机械面逐枚付 1T：只列该算子真能抽到的油源，行里带 `fuelDumpId`。
	var ledger := SpPayment.new(state, side, data)
	for source: Dictionary in ledger.available([unit]):
		var dump_id := str(source.get("dumpId", ""))
		if int(source.get("tokens", 0)) < Fuel.SINGLE_UNIT_FUEL_COST or not ledger.can_use(unit, dump_id):
			continue
		var tail := dump_id.substr(dump_id.rfind(":") + 1)
		menu.append({"label": "移动到 %s · %s 支付 1T" % [str(path[path.size() - 1]), tail], "group": "移动",
			"actions": [{"type": "ground-move", "unitId": unit_id, "path": path, "fuelDumpId": dump_id}]})
	## OCS 12.5c(C) — 独立单位可以用已加油司令部投送：只列还在投程内、本阶段没换格投过的司令部。
	_append_headquarters_throw_rows(state, side, unit_id, unit, path, ledger, menu)


## 突袭（TTW 2.3a）：选中同格攻方后再点相邻敌格，给出「突袭 X · N 枚 · 3 MP · 堆 支付 T」。
static func _append_overrun_rows(state: Dictionary, side: String, selection: Dictionary,
		data: Dictionary, menu: Array) -> void:
	if not Overrun.window(state, side):
		return
	var ids: Array = []
	if selection.get("unitIds") is Array:
		for id: Variant in selection.unitIds:
			ids.append(str(id))
	elif selection.get("unitId") != null:
		ids = [str(selection.unitId)]
	if ids.is_empty() or selection.get("hex") == null:
		return
	var target := str(selection.hex)
	var checked := Overrun.check(state, side, {"attackers": ids, "target": target}, data)
	if not checked.ok:
		return
	var cost := 0
	for id: String in ids:
		cost += StepLoss.remaining(state.get("units", {}).get(id, {}))
	if cost <= 0:
		return
	var attackers: Array = []
	for id: String in ids:
		attackers.append(state.get("units", {}).get(id, {}))
	var ledger := SpPayment.new(state, side, data)
	for source: Dictionary in ledger.available(attackers):
		if int(source.get("tokens", 0)) < cost:
			continue
		var dump_id := str(source.get("dumpId", ""))
		var payments: Array = []
		for id: String in ids:
			payments.append({"unitId": id, "dumpId": dump_id,
				"tokens": StepLoss.remaining(state.get("units", {}).get(id, {}))})
		menu.append({"label": "突袭 %s · %d 枚 · 3 MP · %s 支付 %dT" % [target, ids.size(),
			_tail(dump_id), cost], "group": "突袭", "actions": [{"type": "declare-overrun",
				"target": target, "attackers": ids, "payments": payments}]})
		break


static func _append_overrun_continue_rows(state: Dictionary, side: String, selection: Dictionary,
		data: Dictionary, menu: Array) -> void:
	var march: Variant = state.get("overrunMarch")
	if not (march is Dictionary) or state.get("combat") != null or state.get("capture") != null:
		return
	var unit_id := _selected_unit_id(selection)
	if unit_id.is_empty() or not (march as Dictionary).get("remaining", {}).has(unit_id):
		return
	var from := str(state.get("units", {}).get(unit_id, {}).get("hex", ""))
	if selection.get("hex") == null:
		return
	var target := str(selection.hex)
	if target == from or not _neighbors(data).get(from, []).has(target):
		return
	var checked := Overrun.continue_check(state, side, {"path": [target]}, data)
	if not checked.ok:
		return
	menu.append({"label": "继续突袭行军到 %s" % target, "group": "突袭",
		"actions": [{"type": "continue-overrun-move", "path": [target]}]})


## TTW 2.3a(B) — 选中轴心步行战斗算子后再点邻格，若整段通过 Kessel 特规校验，额外给一条
## 「Kessel 行军到 X」；普通移动行与它并列，由玩家自己选。
static func _append_kessel_move_rows(state: Dictionary, side: String, selection: Dictionary,
		data: Dictionary, menu: Array) -> void:
	if side != "axis" or str(state.get("cursor", {}).get("phase", "")) != "movement":
		return
	var unit_id := ""
	var ids: Array = selection.get("unitIds", [])
	if selection.get("unitId") != null:
		unit_id = str(selection.unitId)
	elif ids.size() == 1:
		unit_id = str(ids[0])
	if unit_id.is_empty():
		return
	var unit: Dictionary = state.get("units", {}).get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != side or str(unit.get("mobility", "")) != "leg":
		return
	var headquarters_id := ""
	for slot: Dictionary in Kessel.slots(state, data):
		if not str(slot.get("id", "")).is_empty():
			headquarters_id = str(slot.id)
			break
	if headquarters_id.is_empty():
		return
	var from := str(unit.get("hex", ""))
	var path: Array = []
	var requested: Variant = selection.get("path")
	if requested is Array and not (requested as Array).is_empty():
		for hex: Variant in requested:
			path.append(str(hex))
	elif selection.get("hex") != null:
		var target := str(selection.hex)
		if target != from and _neighbors(data).get(from, []).has(target):
			path = [target]
	if path.is_empty():
		return
	var checked := Kessel.move_check(state, side, {"unitId": unit_id, "headquartersId": headquarters_id,
		"path": path}, data)
	if not checked.ok:
		return
	menu.append({"label": "Kessel 行军到 %s" % str(path[path.size() - 1]), "group": "Kessel",
		"actions": [{"type": "kessel-move", "unitId": unit_id, "headquartersId": headquarters_id,
			"path": path}]})


static func _append_headquarters_throw_rows(state: Dictionary, side: String, unit_id: String, unit: Dictionary,
		path: Array, ledger: RefCounted, menu: Array) -> void:
	if not Fuel.is_independent(unit):
		return
	var cursor: Dictionary = state.get("cursor", {})
	for marker: Variant in state.get("headquartersFuel", []):
		var row: Dictionary = marker
		if str(row.get("side", "")) != side:
			continue
		var hq_id := str(row.get("id", ""))
		var hq: Dictionary = state.get("units", {}).get(hq_id, {})
		if hq.is_empty() or not ledger.in_throw_range(hq_id, str(unit.get("hex", ""))):
			continue
		var used: Variant = row.get("used")
		if used != null and used is Dictionary:
			var same_phase := int((used as Dictionary).get("turn", -1)) == int(cursor.get("turn", -2)) \
				and str((used as Dictionary).get("phasing", "")) == str(cursor.get("phasing", "")) \
				and str((used as Dictionary).get("phase", "")) == str(cursor.get("phase", ""))
			if same_phase and str((used as Dictionary).get("hex", "")) != str(hq.get("hex", "")):
				continue
		menu.append({"label": "移动到 %s · 司令部 %s 投送" % [str(path[path.size() - 1]), _tail(hq_id)], "group": "移动",
			"actions": [{"type": "ground-move", "unitId": unit_id, "path": path, "fuelHeadquartersId": hq_id}]})


## OCS 12.5c — 暂驻运输队给选中算子付 1T（`fuel-from-paused-transport`），以及选中算子所在
## 编队/司令部的批量油（`fuel-formation` / `fuel-headquarters`，4T）。行只列规则层允许的来源，
## 真正扣账仍交给 fuel.gd 复核。
static func _append_transport_fuel_menu(state: Dictionary, side: String, selection: Dictionary,
		data: Dictionary, menu: Array) -> void:
	var phase := str(state.get("cursor", {}).get("phase", ""))
	if not ["movement", "reaction", "exploitation"].has(phase):
		return
	var unit_id := ""
	var ids: Array = selection.get("unitIds", [])
	if selection.get("unitId") != null:
		unit_id = str(selection.unitId)
	elif ids.size() == 1:
		unit_id = str(ids[0])
	if unit_id.is_empty():
		return
	var unit: Dictionary = state.get("units", {}).get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != side:
		return
	var ledger := SpPayment.new(state, side, data)
	_append_bulk_fuel_rows(state, side, unit_id, unit, ledger, menu)
	if phase != "movement":
		return
	var paused: Variant = state.get("groundActivity", {}).get("transport")
	if paused == null or not paused is Dictionary:
		return
	var transport_id := str((paused as Dictionary).get("unitId", ""))
	if transport_id.is_empty() or unit_id == transport_id:
		return
	if not Fuel.needs_fuel(unit, side) or Fuel.has_bulk_fuel(state, unit_id):
		return
	var transport: Dictionary = state.get("units", {}).get(transport_id, {})
	if transport.is_empty() or str(transport.get("side", "")) != side:
		return
	var source: Dictionary = ledger.source(transport_id)
	if (source.get("truck", {}) as Dictionary).is_empty() or int(source.get("tokens", 0)) < Fuel.SINGLE_UNIT_FUEL_COST:
		return
	var tail := transport_id.substr(transport_id.rfind(":") + 1)
	menu.append({"label": "由暂驻运输队 %s 加油（1T）" % tail, "group": "加油",
		"actions": [{"type": "fuel-from-paused-transport", "unitId": unit_id, "transportId": transport_id}]})


## OCS 13.2c — 普通运输算子可把同格同型的点数重新打包成印值分母。只列空载情形：
## 有货载时怎么分到各盒是玩家选择，规则层已支持带 tokens 的 `repack-transport`，界面不代选。
static func _append_repack_rows(state: Dictionary, side: String, selection: Dictionary, data: Dictionary,
		menu: Array) -> void:
	if not TransportPoints.window(state, side):
		return
	var unit_id := _selected_unit_id(selection)
	if unit_id.is_empty():
		return
	var unit: Dictionary = state.get("units", {}).get(unit_id, {})
	if unit.is_empty() or unit.get("combat") == true or unit.get("organicTruck") != null \
			or unit.get("extender") != null:
		return
	var total := TransportPoints.points(unit, data)
	if total <= 1:
		return
	var cargo := TransportPoints.tokens(unit)
	var catalog: Dictionary = data.get("view", {}).get("catalog", {})
	var denominations: Array = []
	for key: String in catalog.get("definitions", {}):
		var row: Dictionary = catalog.definitions[key]
		if str(row.get("kind", "")) != "transport" or str(row.get("side", "")) != side \
				or (row.get("abilities", []) as Array).has("organic_truck") \
				or int(row.get("transport", 0)) <= 0:
			continue
		var profile_value: Variant = row.get("moveProfile")
		if not profile_value is Dictionary:
			continue
		var profile: Dictionary = profile_value
		if str(profile.get("mobility", "")) != str(unit.get("mobility", "")) \
				or int(profile.get("allowance", 0)) != int(unit.get("allowance", 0)):
			continue
		var denom := int(row.get("transport"))
		if not denominations.has(denom):
			denominations.append(denom)
	if denominations.is_empty():
		return
	denominations.sort()
	denominations.reverse()
	var partitions: Array = []
	_transport_partitions(total, denominations, 0, [], partitions)
	var emitted := 0
	for parts: Array in partitions:
		if parts.size() < 2:
			continue
		var valid := true
		for count: int in parts:
			if TransportPoints.regular_definition(catalog, unit, count).is_empty():
				valid = false
				break
		if not valid:
			continue
		## 货载分到哪几个盒是玩家的选择，侧栏不代选：逐种装法都列成独立条目（上限 24 条）。
		var splits: Array = []
		_transport_token_splits(cargo, parts, 0, [], splits)
		var points_label_parts: Array = []
		for count: int in parts:
			points_label_parts.append(str(count))
		var points_label: String = "+".join(points_label_parts)
		for split: Array in splits:
			var divisions: Array = []
			var load_label: Array = []
			for index in parts.size():
				var load := int(split[index])
				divisions.append({"points": int(parts[index]), "tokens": load})
				load_label.append("%dT" % load)
			var label := "重新打包 %s：%d 点 → %s" % [_tail(unit_id), total, points_label]
			if cargo > 0:
				label += "（%dT 分载：%s）" % [cargo, "+".join(load_label)]
			menu.append({"label": label, "group": "运输",
				"actions": [{"type": "repack-transport", "unitIds": [unit_id], "divisions": divisions}]})
			emitted += 1
			if emitted >= 24:
				return


## 把 `total` 吨货载分到各盒，每盒上限为点数 × 4；生成会按盒序穷举，总数交给规则层复核。
static func _transport_token_splits(total: int, parts: Array, index: int, picked: Array, out: Array) -> void:
	var capacity := int(parts[index]) * 4
	if index == parts.size() - 1:
		if total <= capacity:
			var done: Array = picked.duplicate()
			done.append(total)
			out.append(done)
		return
	for take in range(0, mini(capacity, total) + 1):
		picked.append(take)
		_transport_token_splits(total - take, parts, index + 1, picked, out)
		picked.pop_back()


## 非递增的整数分拆，避免 2+1 与 1+2 重复；上限 8 套由调用方截断。
static func _transport_partitions(remaining: int, denominations: Array, start: int, picked: Array,
		out: Array) -> void:
	if remaining == 0:
		out.append(picked.duplicate())
		return
	for index in range(start, denominations.size()):
		var count: int = int(denominations[index])
		if count > remaining:
			continue
		picked.append(count)
		_transport_partitions(remaining - count, denominations, index, picked, out)
		picked.pop_back()


static func _selected_unit_id(selection: Dictionary) -> String:
	if selection.get("unitId") != null:
		return str(selection.unitId)
	var ids: Array = selection.get("unitIds", [])
	return str(ids[0]) if ids.size() == 1 else ""


static func _append_bulk_fuel_rows(state: Dictionary, side: String, unit_id: String, unit: Dictionary,
		ledger: RefCounted, menu: Array) -> void:
	if not Fuel.bulk_window(state, side):
		return
	var hq_flag: Variant = unit.get("headquarters")
	var hq_id := unit_id if hq_flag is Dictionary or (hq_flag is bool and hq_flag == true) else ""
	var formation := str(unit.get("formation", ""))
	if hq_id.is_empty() and formation.is_empty():
		return
	if not hq_id.is_empty():
		for marker: Variant in state.get("headquartersFuel", []):
			if str((marker as Dictionary).get("id", "")) == hq_id:
				return
		for source: Dictionary in ledger.available([unit]):
			var dump_id := str(source.get("dumpId", ""))
			if int(source.get("tokens", 0)) < Fuel.BULK_FUEL_COST:
				continue
			menu.append({"label": "为司令部 %s 买批量油（4T · %s）" % [ _tail(hq_id), _tail(dump_id) ], "group": "加油",
				"actions": [{"type": "fuel-headquarters", "headquartersId": hq_id,
					"payments": [{"dumpId": dump_id, "tokens": Fuel.BULK_FUEL_COST}]}]})
		return
	for fuel: Variant in state.get("formationFuel", []):
		if str((fuel as Dictionary).get("formation", "")) == formation \
				and str((fuel as Dictionary).get("side", "")) == side:
			return
	var members: Array = []
	for id: String in state.get("units", {}):
		var member: Dictionary = state.units[id]
		if member.get("combat") == true and str(member.get("side", "")) == side \
				and str(member.get("formation", "")) == formation:
			members.append(member)
	if members.is_empty():
		return
	for source: Dictionary in ledger.available(members):
		var dump_id := str(source.get("dumpId", ""))
		if int(source.get("tokens", 0)) < Fuel.BULK_FUEL_COST:
			continue
		menu.append({"label": "为编队 %s 买批量油（4T · %s）" % [formation, _tail(dump_id)], "group": "加油",
			"actions": [{"type": "fuel-formation", "formation": formation,
				"payments": [{"dumpId": dump_id, "tokens": Fuel.BULK_FUEL_COST}]}]})
	## 编队也能由一支司令部投送：不压掉直接抽源，两类都作为合法候选列出，靠文案区分。
	## 全体成员须能经这支司令部抽同一堆油（与规则层 `buy_formation_fuel` 同一判据）。
	for hq_route: String in state.get("units", {}):
		var hq: Dictionary = state.units[hq_route]
		var route_flag: Variant = hq.get("headquarters")
		if str(hq.get("side", "")) != side or not (route_flag is Dictionary or (route_flag is bool and route_flag == true)):
			continue
		for dump_id: String in state.get("dumps", {}):
			var dump: Dictionary = state.dumps[dump_id]
			if str(dump.get("side", "")) != side or int(dump.get("tokens", 0)) < Fuel.BULK_FUEL_COST:
				continue
			var usable := true
			for member: Dictionary in members:
				if not ledger.can_use(member, dump_id, {"headquartersId": hq_route}):
					usable = false
					break
			if usable:
				menu.append({"label": "为编队 %s 买批量油（4T · 司令部 %s 经 %s）" % [formation, _tail(hq_route), _tail(dump_id)],
					"group": "加油", "actions": [{"type": "fuel-formation", "formation": formation,
						"headquartersId": hq_route, "payments": [{"dumpId": dump_id, "tokens": Fuel.BULK_FUEL_COST}]}]})


static func _tail(id: String) -> String:
	return id.substr(id.rfind(":") + 1)


static func _neighbors(data: Dictionary) -> Dictionary:
	var graph: Variant = data.get("view", {}).get("mapGraph", {}).get("neighbors")
	if graph is Dictionary:
		return graph
	return {}


## OCS 9.1 — the attack rows of desktop `engagementChoices`: neighbouring enemy combat hex, one row per
## dump that can pay the unit's remaining steps, plus the internal-stocks row. Artillery and air-base
## barrage stay out until the native barrage table knows facility targets.
static func _append_engage_menu(state: Dictionary, side: String, selection: Dictionary,
		data: Dictionary, menu: Array) -> void:
	var phase := str(state.get("cursor", {}).get("phase", ""))
	if phase != "combat" and phase != "exploitation":
		return
	if str(state.get("turn", {}).get("weather", {}).get("ground", "")) == "thaw":
		return
	var unit_id := ""
	var ids: Array = selection.get("unitIds", [])
	if selection.get("unitId") != null:
		unit_id = str(selection.unitId)
	elif ids.size() == 1:
		unit_id = str(ids[0])
	if unit_id.is_empty() or selection.get("hex") == null:
		return
	var unit: Dictionary = state.get("units", {}).get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != side or unit.get("attackCapable") != true:
		return
	if (state.get("combatAttackers", []) as Array).has(unit_id):
		return
	var target := str(selection.hex)
	var from := str(unit.get("hex", ""))
	if target == from or not _neighbors(data).get(from, []).has(target):
		return
	var enemy := "soviet" if side == "axis" else "axis"
	var has_target := false
	for id: String in state.get("units", {}):
		var other: Dictionary = state.units[id]
		if str(other.get("side", "")) == enemy and other.get("combat") == true and str(other.get("hex", "")) == target:
			has_target = true
			break
	if not has_target:
		return
	var tokens := int(unit.get("printedRe", 0)) - int(unit.get("stepsLost", 0))
	if tokens <= 0:
		return
	var ledger := SpPayment.new(state, side, data)
	var usable: Array = ledger.available([unit])
	var total := 0
	for source: Dictionary in usable:
		total += int(source.get("tokens", 0))
		if int(source.get("tokens", 0)) < tokens:
			continue
		var dump_id := str(source.get("dumpId", ""))
		if not ledger.can_use(unit, dump_id):
			continue
		var tail := dump_id.substr(dump_id.rfind(":") + 1)
		menu.append({"label": "攻击 %s · %s 支付 %dT" % [target, tail, tokens], "group": "攻击",
			"actions": [{"type": "declare-combat", "target": target, "attackers": [unit_id],
				"payments": [{"unitId": unit_id, "dumpId": dump_id, "tokens": tokens}]}]})
	if str(unit.get("internalStocks", "")) != "exhausted" and total < tokens:
		menu.append({"label": "攻击 %s · 动用部队储备" % target, "group": "攻击",
			"actions": [{"type": "declare-combat", "target": target, "attackers": [unit_id],
				"payments": [], "internalUnitIds": [unit_id]}]})


## 夺取窗口（手动）：临时简化 UI——玩家点一下，按候选顺序把飞机落点与运输队分配填好再提交。
## 正式选点面板待设计；这里只保证窗口不被自动代选、也不卡死。
static func _append_capture_menu(state: Dictionary, side: String, data: Dictionary, menu: Array) -> void:
	var capture: Dictionary = state.capture
	var hex_id := str(capture.get("hex", ""))
	if str(capture.get("owner", "")) != side:
		var owner_label: String = SIDE_NAMES.get(str(capture.get("owner", "")), str(capture.get("owner", "")))
		menu.append({"label": "等待%s安排夺取位移 %s" % [owner_label, hex_id], "group": "位移",
			"actions": []})
		return
	var order := Capture.automatic_order(capture, state, data)
	if order.has("error"):
		menu.append({"label": "夺取位移 %s · 需人工分配（面板待设计）" % hex_id, "group": "位移",
			"actions": []})
		return
	var aircraft: Array = capture.get("aircraft", [])
	var groups: Array = capture.get("transports", [])
	var flexible: Array = []
	var complete := true
	for entry: Dictionary in aircraft:
		if (entry.get("destinations", []) as Array).is_empty():
			complete = false
		if (entry.get("destinations", []) as Array).size() > 1:
			flexible.append(entry)
	# 需要选落点的飞机组合不多时，把每种组合各列一行，玩家点哪行就按哪套落点安置。
	if complete and groups.is_empty() and (capture.get("extenders", []) as Array).is_empty() and not flexible.is_empty():
		var combos: Array = []
		_capture_combinations(aircraft, 0, [], combos, 8)
		if combos.size() <= 8:
			var flexible_ids: Array = []
			for entry: Dictionary in flexible:
				flexible_ids.append(str(entry.get("id", "")))
			for combo: Array in combos:
				var parts: Array = []
				for row: Dictionary in combo:
					if not flexible_ids.has(str(row.get("id", ""))):
						continue
					var tail := str(row.get("id", "")).substr(str(row.get("id", "")).rfind(":") + 1)
					parts.append("%s → %s" % [tail, _destination_name(row.get("destination", {}) as Dictionary)])
				menu.append({"label": "安置夺取飞机 %s" % " · ".join(parts), "group": "位移",
					"actions": [{"type": "settle-capture", "aircraft": combo, "transports": []}]})
			return
	var filled: Array = order.get("aircraft", [])
	var transports: Array = order.get("transports", [])
	var extenders: Array = order.get("extenders", [])
	var summary := "%d 枚飞机、%d 支运输队" % [filled.size(), transports.size()]
	if not extenders.is_empty():
		summary += "、%d 枚延补队" % extenders.size()
	menu.append({"label": "安排夺取位移 %s · 按候选顺序填好（%s）" % [hex_id, summary], "group": "位移",
		"actions": [{"type": "settle-capture", "aircraft": filled, "transports": transports,
			"extenders": extenders}]})


static func _capture_combinations(entries: Array, index: int, picked: Array, out: Array, limit: int) -> void:
	if out.size() > limit:
		return
	if index >= entries.size():
		out.append(picked.duplicate(true))
		return
	var entry: Dictionary = entries[index]
	for target: Variant in entry.get("destinations", []):
		picked.append({"id": str(entry.get("id", "")), "destination": target})
		_capture_combinations(entries, index + 1, picked, out, limit)
		picked.pop_back()


static func _destination_name(target: Dictionary) -> String:
	if str(target.get("kind", "")) == "hex":
		return str(target.get("hex", ""))
	return "地图外"


## OCS 13.3 — 工事作业（构筑 8T / 拆除 0T）：worker 由当前选中的静止战斗单位承担，
## 目标格取选中格，缺省取 worker 所在格；补给源只列能同时供所有 worker 追溯的那些。
static func _append_hedgehog_menu(state: Dictionary, side: String, selection: Dictionary,
		data: Dictionary, menu: Array) -> void:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != side:
		return
	var ids: Array = selection.get("unitIds", [])
	if ids.is_empty() and selection.get("unitId") != null:
		ids = [selection.get("unitId")]
	var units: Dictionary = state.get("units", {})
	var moved: Array = state.get("moved", [])
	var workers: Array = []
	var worker_ids: Array = []
	for entry: Variant in ids:
		var id := str(entry)
		var unit: Dictionary = units.get(id, {})
		if unit.is_empty() or str(unit.get("side", "")) != side:
			continue
		if unit.get("combat") != true or unit.get("moveMode") == true:
			continue
		if unit.get("reserve") != null or unit.get("exploit") != null or unit.get("disorganized") == true:
			continue
		if moved.has(id):
			continue
		workers.append(unit)
		worker_ids.append(id)
	if workers.is_empty():
		return
	var hex_id := str(selection.get("hex", workers[0].get("hex", "")))
	if hex_id.is_empty():
		return
	var entry: Variant = state.get("hedgehogs", {}).get(hex_id)
	var level_now := Hedgehogs.level(state, hex_id)
	if entry != null and str(entry.get("side", "")) != side:
		return
	if entry == null and level_now > 0:
		return
	if level_now < 2:
		var ledger := SpPayment.new(state, side, data)
		_append_hedgehog_build_rows(menu, hex_id, worker_ids, ledger.available(workers))
	if level_now > 0:
		menu.append({"label": "拆除工事 · 格 %s" % hex_id, "group": "工事",
			"actions": [{"type": "work-hedgehog", "operation": "reduce", "hex": hex_id,
				"unitIds": worker_ids, "payments": []}]})


## OCS 13.2c — 8T 可以从多个补给堆拼：先枚单一来源，再列至多三源的组合，
## 每条只带真实存在的 Token 份额；规则层仍按 `payments` 总额复核。
static func _append_hedgehog_build_rows(menu: Array, hex_id: String, worker_ids: Array, sources: Array) -> void:
	var usable: Array = []
	for source: Dictionary in sources:
		if int(source.get("tokens", 0)) > 0:
			usable.append(source)
	if usable.is_empty():
		return
	var subsets: Array = []
	_hedgehog_subsets(usable, 3, subsets)
	var seen := {}
	var emitted := 0
	for subset: Array in subsets:
		var plan := _hedgehog_plan(subset, 8)
		if plan.is_empty():
			continue
		var signature := ""
		var labels: Array = []
		for payment: Dictionary in plan:
			signature += "%s:%d|" % [str(payment.dumpId), int(payment.tokens)]
			labels.append("%s %dT" % [_tail(str(payment.dumpId)), int(payment.tokens)])
		if seen.has(signature):
			continue
		seen[signature] = true
		menu.append({"label": "构筑工事 · 格 %s（8T · %s）" % [hex_id, " + ".join(labels)], "group": "工事",
			"actions": [{"type": "work-hedgehog", "operation": "build", "hex": hex_id,
				"unitIds": worker_ids, "payments": plan}]})
		emitted += 1
		if emitted >= 8:
			return


## 按来源数分层列出组合：先单源，再多源；首行总是最省事的单堆支付。
static func _hedgehog_subsets(sources: Array, max_sources: int, out: Array) -> void:
	var count := sources.size()
	for first in range(count):
		out.append([sources[first]])
	if max_sources >= 2:
		for first in range(count):
			for second in range(first + 1, count):
				out.append([sources[first], sources[second]])
	if max_sources >= 3:
		for first in range(count):
			for second in range(first + 1, count):
				for third in range(second + 1, count):
					out.append([sources[first], sources[second], sources[third]])


## 从选中的来源里按顺序取到恰好 8T；单源够付时自然只留一笔。
static func _hedgehog_plan(subset: Array, total: int) -> Array:
	var plan: Array = []
	var left := total
	for source: Dictionary in subset:
		var take := mini(int(source.get("tokens", 0)), left)
		if take <= 0:
			continue
		plan.append({"dumpId": str(source.get("dumpId", "")), "tokens": take})
		left -= take
		if left == 0:
			return plan
	return []


## OCS 15.2–15.4 — 机场/跑道施工：worker 取当前选中的静止战斗单位，目标格取选中格。
## 菜单只列操作与花费，资格仍由 rules/series/airfield_work 判定。
static func _append_airfield_menu(state: Dictionary, side: String, selection: Dictionary,
		data: Dictionary, menu: Array) -> void:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != side:
		return
	var ids: Array = selection.get("unitIds", [])
	if ids.is_empty() and selection.get("unitId") != null:
		ids = [selection.get("unitId")]
	var worker_ids: Array = []
	var workers: Array = []
	for entry: Variant in ids:
		var worker := Hedgehogs.stationary_worker(state, side, str(entry))
		if worker.is_empty():
			continue
		workers.append(worker)
		worker_ids.append(str(entry))
	if workers.is_empty():
		return
	var hex_id := str(selection.get("hex", workers[0].get("hex", "")))
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	if hex_id.is_empty() or not graph.get("terrains", {}).has(hex_id):
		return
	var current: Variant = AirfieldWork.current_base(state, hex_id)
	if current is Dictionary and str((current as Dictionary).get("side", "")) != side:
		return
	var level := int((current as Dictionary).get("level", 0)) if current is Dictionary else 0
	var engineer := worker_ids.size() == 1 \
		and Hedgehogs.can_engineer_at(state, side, str(worker_ids[0]), hex_id, graph)
	var local_re := AirfieldWork.local_re(state, side, worker_ids, hex_id)
	var turn := int(cursor.get("turn", 0))
	var built := int((state.get("airfieldBuiltAt", {}) as Dictionary).get(hex_id, -1)) == turn
	var reduced := int((state.get("airfieldReducedAt", {}) as Dictionary).get(hex_id, -1)) == turn
	var ledger := SpPayment.new(state, side, data)
	if engineer and not built and level < AirfieldWork.max_level():
		var facts: Variant = null
		if current is Dictionary:
			facts = {"side": str(current.get("side", "")), "level": level, "strip": current.has("strip")}
		_append_airfield_payment_rows(menu, "新建机场" if current == null else "机场升级", "build",
			hex_id, [str(worker_ids[0])], ledger.available(workers), AirfieldWork.token_cost("build", facts))
	if current is Dictionary and level > 1 and not reduced and (engineer or local_re >= 1):
		menu.append({"label": "机场降级 · 格 %s（免费）" % hex_id, "group": "机场",
			"actions": [{"type": "work-airfield", "operation": "reduce", "hex": hex_id,
				"unitIds": worker_ids.duplicate(), "payments": []}]})
	if side == "axis" and engineer and current == null and not built \
			and not AirfieldWork.airstrip_pool(state, data).is_empty():
		_append_airfield_payment_rows(menu, "修建简易跑道", "build-strip", hex_id,
			[str(worker_ids[0])], ledger.available(workers), AirfieldWork.token_cost("build-strip"))


## 机场施工付款行：先列单源，再列至多三源组合；规则层仍按 payments 总额复核。
static func _append_airfield_payment_rows(menu: Array, title: String, operation: String,
		hex_id: String, worker_ids: Array, sources: Array, cost: int) -> void:
	var usable: Array = []
	for source: Dictionary in sources:
		if int(source.get("tokens", 0)) > 0:
			usable.append(source)
	if usable.is_empty():
		return
	var subsets: Array = []
	_hedgehog_subsets(usable, 3, subsets)
	var seen := {}
	var emitted := 0
	for subset: Array in subsets:
		var plan := _hedgehog_plan(subset, cost)
		if plan.is_empty():
			continue
		var signature := ""
		var labels: Array = []
		for payment: Dictionary in plan:
			signature += "%s:%d|" % [str(payment.dumpId), int(payment.tokens)]
			labels.append("%s %dT" % [_tail(str(payment.dumpId)), int(payment.tokens)])
		if seen.has(signature):
			continue
		seen[signature] = true
		menu.append({"label": "%s · 格 %s（%dT · %s）" % [title, hex_id, cost, " + ".join(labels)],
			"group": "机场", "actions": [{"type": "work-airfield", "operation": operation,
				"hex": hex_id, "unitIds": worker_ids.duplicate(), "payments": plan}]})
		emitted += 1
		if emitted >= 8:
			return


static func _append_combat_menu(state: Dictionary, side: String, data: Dictionary, menu: Array) -> void:
	var combat: Variant = state.get("combat")
	if combat == null or not combat is Dictionary:
		return
	var decision: Dictionary = Combat.decision(combat)
	if decision.is_empty() or str(decision.get("actor", "")) != side:
		return
	var waiting: Variant = state.get("pendingCombat")
	if waiting is Dictionary:
		if str(waiting.get("actor", "")) != side:
			return
		var request: Dictionary = waiting.get("pending", {})
		var division := str(request.get("divisionId", ""))
		for hex: String in request.get("candidates", []):
			var stored: Dictionary = waiting.get("action", {})
			var action: Dictionary = stored.duplicate(true)
			var remnants: Array = action.get("remnants", []).duplicate(true)
			remnants.append({"divisionId": division, "hex": hex})
			action["remnants"] = remnants
			menu.append({"label": "残部 %s → %s" % [_unit_name(state, division, data), hex],
				"group": "地面战斗", "actions": [action]})
		return
	var retreat_waiting: Variant = state.get("pendingRetreat")
	if retreat_waiting is Dictionary:
		if str(retreat_waiting.get("actor", "")) != side:
			return
		_append_retreat_pending(retreat_waiting, state, data, menu)
		return
	var action_type := str(decision.get("actionType", ""))
	var attacker := str(combat.get("attacker", ""))
	var involved: Array = combat.get("attackers", []) if side == attacker else combat.get("defenders", [])
	match action_type:
		"defend-combat":
			menu.append({"label": "守方免付战斗补给", "group": "地面战斗",
				"actions": [{"type": "defend-combat", "payments": [], "internalUnitIds": []}]})
		"select-combat-rating":
			for id: String in involved:
				menu.append({"label": "用 %s 的行动值" % _unit_name(state, id, data), "group": "地面战斗",
					"actions": [{"type": "select-combat-rating", "unitId": id}]})
		"choose-combat-terrain":
			var target := str(combat.get("target", ""))
			var terrains: Array = data.view.get("mapGraph", {}).get("terrains", {}).get(target, [])
			for terrain: String in terrains:
				var attacking := {}
				for id: String in combat.get("attackers", []):
					var origin: Variant = state.get("units", {}).get(id, {}).get("hex")
					if origin != null:
						attacking[str(origin)] = terrain
				menu.append({"label": "选择%s，结算奇袭与战斗" % _terrain_name(terrain), "group": "地面战斗",
					"actions": [{"type": "choose-combat-terrain", "terrain": terrain, "attackingTerrain": attacking}]})
		"resolve-combat":
			var options: Array = CombatResult.resolve_options(state, side, data)
			for option: Dictionary in options:
				menu.append({"label": _combat_result_label(state, option, data), "group": "地面战斗",
					"actions": [option.action]})
		"advance-after-combat":
			menu.append({"label": "放弃战后推进", "group": "地面战斗",
				"actions": [{"type": "advance-after-combat", "unitIds": []}]})
			for id: String in combat.get("attackers", []):
				if state.get("units", {}).has(id):
					menu.append({"label": "推进 1 枚 · %s" % _unit_name(state, id, data), "group": "地面战斗",
						"actions": [{"type": "advance-after-combat", "unitIds": [id]}]})
					# OCS 20.0a 第二窗口：该攻方可在推进前拆出，拆分单位随同进格。
					for option: Dictionary in Breakdown.advance_options(state, side, id, data,
							combat.get("attackers", [])):
						menu.append({"label": "推进并拆出 %s · %s" % [str(option.name),
							_unit_name(state, id, data)], "group": "地面战斗",
							"actions": [{"type": "advance-after-combat", "unitIds": [id],
								"breakdowns": [{"parentId": id, "definitions": [str(option.definition)]}]}]})
		"continue-combat-retreat":
			menu.append({"label": "继续撤退 · 原地续跑", "group": "地面战斗",
				"actions": [{"type": "continue-combat-retreat"}]})


## 待决撤退：先列完整路线；选定后若格内需要 ZOC 损步/残部落点，再列对应单位或落点。
static func _append_retreat_pending(waiting: Dictionary, state: Dictionary, data: Dictionary, menu: Array) -> void:
	var request: Dictionary = waiting.get("pending", {})
	var stored: Dictionary = waiting.get("action", {})
	var kind := str(request.get("kind", ""))
	if kind == "retreat-route":
		var units: Array = request.get("units", [])
		var side := str(request.get("side", ""))
		for path: Array in request.get("options", []):
			var action: Dictionary = stored.duplicate(true)
			action["retreats"] = [{"group": "group:0", "units": units.duplicate(),
				"path": path.duplicate()}]
			menu.append({"label": "撤退 %d 格 → %s" % [int(request.get("distance", path.size())),
				str(path[-1] if path.size() > 0 else "")],
				"group": "地面战斗", "actions": [action]})
			for parent_id: String in units:
				var choices: Array = Breakdown.retreat_options(state, side, parent_id, data, units)
				for option: Dictionary in choices:
					var split_action: Dictionary = stored.duplicate(true)
					var definition := str(option.get("definition", ""))
					split_action["retreats"] = [{"group": "group:0", "units": units.duplicate(),
						"path": path.duplicate(),
						"breakdowns": [{"parentId": parent_id, "definitions": [definition]}]}]
					menu.append({"label": "撤退 %d 格 + 拆出 %s · %s → %s" % [
						int(request.get("distance", path.size())), str(option.get("name", definition)),
						_unit_name(state, parent_id, data), str(path[-1] if path.size() > 0 else "")],
						"group": "地面战斗", "actions": [split_action]})
		return
	var step := int(request.get("step", 0))
	var group := str(request.get("group", ""))
	if kind == "retreat-zoc-loss":
		for id: String in request.get("candidates", []):
			var action := _with_retreat_choice(stored, group, step, "zocLosses", str(id))
			if action.is_empty():
				continue
			menu.append({"label": "ZOC 被迫损 %s · %s" % [_unit_name(state, id, data),
				str(request.get("hex", ""))], "group": "地面战斗", "actions": [action]})
		return
	if kind == "retreat-remnant":
		var division := str(request.get("divisionId", ""))
		for hex: String in request.get("candidates", []):
			var action := _with_retreat_choice(stored, group, step, "remnantHexes", hex)
			if action.is_empty():
				continue
			menu.append({"label": "撤退残部 %s → %s" % [_unit_name(state, division, data), hex],
				"group": "地面战斗", "actions": [action]})


## 复制原命令，只改指定撤退堆在该步的选择；组/步不存在时返回空字典。
static func _with_retreat_choice(stored: Dictionary, group: String, step: int,
		field: String, value: String) -> Dictionary:
	var action: Dictionary = stored.duplicate(true)
	var routes: Array = action.get("retreats", [])
	for index: int in routes.size():
		var route: Dictionary = routes[index]
		if str(route.get("group", "")) != group:
			continue
		var merged: Dictionary = route.duplicate(true)
		var choices: Dictionary = merged.get(field, {}).duplicate(true)
		choices[str(step)] = value
		merged[field] = choices
		routes[index] = merged
		action["retreats"] = routes
		return action
	return {}


## 战果行的可读摘要：损失步数、可选损失、后撤距离，以及会被消灭的师与其残部落点。
static func _combat_result_label(state: Dictionary, entry: Dictionary, data: Dictionary) -> String:
	var parts: Array = []
	var losses := int(entry.get("totalLosses", 0))
	if losses > 0:
		parts.append("结算 %d 步" % losses)
	else:
		parts.append("结算无损失")
	if int(entry.get("optionLosses", 0)) > 0:
		parts.append("含 %d 可选" % int(entry.get("optionLosses", 0)))
	if entry.get("ignore", false) == true:
		parts.append("忽略选项")
	if int(entry.get("retreatDistance", 0)) > 0:
		parts.append("后撤 %d 格" % int(entry.get("retreatDistance", 0)))
	var doomed: Array = entry.get("remnantsFor", [])
	if not doomed.is_empty():
		var remnants: Array = entry.get("remnants", [])
		var segments: Array = []
		for id: String in doomed:
			var hex := ""
			for remnant: Dictionary in remnants:
				if str(remnant.get("divisionId", "")) == id:
					hex = str(remnant.get("hex", ""))
					break
			var segment := _unit_name(state, id, data)
			if hex != "":
				segment += "→" + hex
			segments.append(segment)
		parts.append("残部 " + "、".join(segments))
	return " · ".join(parts)


static func _append_barrage_menu(state: Dictionary, side: String, selection: Dictionary, data: Dictionary, menu: Array) -> void:
	var barrage: Variant = state.get("barrage")
	if barrage != null and barrage is Dictionary:
		_append_barrage_reply_menu(state, side, barrage, data, menu)
	_append_barrage_declare_menu(state, side, selection, data, menu)


static func _append_barrage_reply_menu(state: Dictionary, side: String, barrage: Dictionary, data: Dictionary, menu: Array) -> void:
	if str(barrage.get("defender", "")) != side:
		return
	var target := str(barrage.get("target", ""))
	if barrage.get("roll") == null:
		var terrains: Array = data.view.get("mapGraph", {}).get("terrains", {}).get(target, [])
		for terrain: String in terrains:
			menu.append({"label": "以%s结算射击" % _terrain_name(terrain), "group": "射击",
				"actions": [{"type": "choose-barrage-terrain", "terrain": terrain}]})
		return
	var candidates: Array = []
	var loss_candidates: Variant = barrage.get("lossCandidates")
	for id: String in state.get("units", {}):
		var unit: Dictionary = state.get("units", {}).get(id, {})
		if unit.get("combat") == true and str(unit.get("side", "")) == side and str(unit.get("hex", "")) == target:
			if loss_candidates is Array and not (loss_candidates as Array).has(id):
				continue
			candidates.append(id)
	var losses_due := int(barrage.get("lossesDue", 0))
	for preferred: String in candidates:
		var order: Array = [preferred]
		for other: String in candidates:
			if other != preferred:
				order.append(other)
		var left := losses_due
		var allocation: Array = []
		for id: String in order:
			if left <= 0:
				break
			var remaining := StepLoss.remaining(state.get("units", {}).get(id, {}))
			var steps: int = mini(left, remaining)
			if steps > 0:
				allocation.append({"unitId": id, "steps": steps})
				left -= steps
		if left <= 0:
			menu.append({"label": "分配 %d 步射击损失 · 优先 %s" % [losses_due, _unit_name(state, preferred, data)],
				"group": "射击", "actions": [{"type": "assign-barrage-loss", "allocation": allocation}]})


static func _append_barrage_declare_menu(state: Dictionary, side: String, selection: Dictionary, data: Dictionary, menu: Array) -> void:
	var target := str(selection.get("hex", ""))
	if target.is_empty():
		return
	var batteries: Array = []
	for id: String in state.get("units", {}):
		var unit: Dictionary = state.get("units", {}).get(id, {})
		if str(unit.get("side", "")) != side:
			continue
		var art: Variant = unit.get("artillery")
		if not art is Dictionary:
			continue
		var preview := Barrage.volley_preview(state, side, {"target": target, "batteries": [{"unitId": id}]}, data)
		if preview.get("ok", false) == true:
			batteries.append({"unitId": id})
	if batteries.is_empty():
		return
	var battery_units: Array = []
	for battery: Dictionary in batteries:
		battery_units.append(state.get("units", {}).get(str(battery.get("unitId", "")), {}))
	## 费用按整轮齐射的强度列决定，单门预演可能落在更低的列；支付也必须由同一堆供应全部炮组。
	var volley := Barrage.volley_preview(state, side, {"target": target, "batteries": batteries}, data)
	if volley.get("ok", false) != true:
		return
	var resolved: Dictionary = volley.value
	var cost := int(resolved.get("cost", 0))
	var fired: Array = resolved.get("batteries", [])
	var payments: Array = []
	var ledger := SpPayment.new(state, side, data)
	var fired_batteries: Array = fired if not fired.is_empty() else batteries
	if cost > 0:
		var picked := ""
		for source: Dictionary in ledger.available(battery_units):
			if int(source.get("tokens", 0)) >= cost:
				picked = str(source.get("dumpId", ""))
				break
		if picked.is_empty():
			## 直接抽源不行时仍可由一支共同司令部投送：全体炮组须能经同一支司令部抽同一堆。
			var hq_rows := _barrage_headquarters_rows(state, side, target, fired_batteries, battery_units, ledger, cost)
			if hq_rows.is_empty():
				return
			for row: Dictionary in hq_rows:
				menu.append(row)
			return
		payments.append({"dumpId": str(picked), "tokens": cost})
	menu.append({"label": "炮击 %s · %d 门 · %dT" % [target, batteries.size(), cost], "group": "射击",
		"actions": [{"type": "declare-artillery-barrage", "target": target,
			"batteries": fired_batteries,
			"supply": {"kind": "direct", "payments": payments}}]})
	if cost > 0:
		for row: Dictionary in _barrage_headquarters_rows(state, side, target, fired_batteries, battery_units,
				ledger, cost):
			menu.append(row)


## OCS 12.6 / 5.11 — 多方炮组可经同一支司令部抽同一堆补给支付；逐 (HQ, 堆) 组合列一行，
## 规则层仍按 `kind:"hq"` + `hqId` 复核全体炮组的投送关系。最多 6 行，避免侧栏过长。
static func _barrage_headquarters_rows(state: Dictionary, side: String, target: String, batteries: Array,
		battery_units: Array, ledger: RefCounted, cost: int) -> Array:
	var rows: Array = []
	for hq_id: String in state.get("units", {}):
		var hq: Dictionary = state.units[hq_id]
		var flag: Variant = hq.get("headquarters")
		if str(hq.get("side", "")) != side or not (flag is Dictionary or (flag is bool and flag == true)):
			continue
		for dump_id: String in state.get("dumps", {}):
			var dump: Dictionary = state.dumps[dump_id]
			if str(dump.get("side", "")) != side or int(dump.get("tokens", 0)) < cost:
				continue
			var usable := true
			for battery: Dictionary in battery_units:
				if not ledger.can_use(battery, dump_id, {"headquartersId": hq_id}):
					usable = false
					break
			if not usable:
				continue
			rows.append({"label": "炮击 %s · 司令部 %s 经 %s（%dT）" % [target, _tail(hq_id), _tail(dump_id), cost],
				"group": "射击", "actions": [{"type": "declare-artillery-barrage", "target": target,
					"batteries": batteries, "supply": {"kind": "hq", "hqId": hq_id,
						"payments": [{"dumpId": dump_id, "tokens": cost}]}}]})
			if rows.size() >= 6:
				return rows
	return rows


static func _terrain_name(terrain: String) -> String:
	var names := {
		"Open": "开阔地", "Village": "村庄", "Minor City": "小城市", "Major City": "大城市",
		"Hills": "丘陵", "Woods": "疏林", "Forest": "密林", "Rough": "崎岖地",
		"Mountain": "山地", "Swamp": "沼泽",
	}
	return str(names.get(terrain, terrain))


## 机场超容：由机场所属玩家点名超额飞机，菜单给出多组可替换的子集。
static func _append_air_capacity_menu(state: Dictionary, side: String, data: Dictionary, menu: Array) -> void:
	var choice: Dictionary = state.get("airfieldCapacityChoice")
	if str(choice.get("side", "")) != side:
		return
	var hex := str(choice.get("hex", ""))
	var excess := int(choice.get("excess", 0))
	var parked: Array = AirBases.active_at(state, side, {"kind": "hex", "hex": hex})
	if excess <= 0 or parked.size() < excess:
		return
	var ids: Array = []
	for piece: Dictionary in parked:
		ids.append(str(piece.get("id", "")))
	for picked: Array in _capacity_subsets(ids, excess):
		var names: Array = []
		for id: String in picked:
			names.append(_aircraft_name(state, id, data))
		menu.append({"label": "超容停放 %s · 停用 %s" % [hex, "、".join(names)], "group": "空军任务",
			"actions": [{"type": "settle-airfield-capacity", "unitIds": picked}]})


## 小机群枚举全部 C(n, excess) 子集；大机群只给默认组和逐机替换组，避免菜单爆炸。
static func _capacity_subsets(ids: Array, excess: int) -> Array:
	var result: Array = []
	var seen := {}
	if ids.size() <= 8:
		for mask in range(1, 1 << ids.size()):
			if _bit_count(mask) != excess:
				continue
			var subset: Array = []
			for index: int in ids.size():
				if mask & (1 << index):
					subset.append(ids[index])
			var key := ",".join(subset)
			if seen.has(key):
				continue
			seen[key] = true
			result.append(subset)
			if result.size() >= 24:
				break
	else:
		var defaults: Array = ids.slice(0, excess)
		result.append(defaults)
		for id: String in ids:
			if defaults.has(id):
				continue
			var subset: Array = [id]
			for other: String in ids:
				if subset.size() >= excess:
					break
				if other != id and not subset.has(other):
					subset.append(other)
			var key := ",".join(subset)
			if seen.has(key):
				continue
			seen[key] = true
			result.append(subset)
	return result


static func _bit_count(value: int) -> int:
	var count := 0
	while value > 0:
		count += value & 1
		value >>= 1
	return count


# ---------- 空军任务菜单（TTW 3.2 / OCS 6.1g） ----------

## 待应答的空军决策只给当事方出行；返航步按机主各自选基地。
static func _append_air_pending_menu(state: Dictionary, side: String, data: Dictionary, menu: Array) -> void:
	var mission: Dictionary = state.get("airMission")
	var step: Dictionary = mission.get("step", {})
	var kind := str(step.get("kind", ""))
	var target: Dictionary = mission.get("target", {})
	if kind == "interception":
		for id: String in step.get("candidates", []):
			menu.append({"label": "%s 起飞拦截" % _aircraft_name(state, id, data), "group": "空军任务",
				"actions": [{"type": "respond-interception", "unitId": id}]})
		menu.append({"label": "放弃拦截", "group": "空军任务",
			"actions": [{"type": "respond-interception", "unitId": null}]})
		return
	if kind == "combat-aborts":
		menu.append({"label": "不弃机", "group": "空战", "actions": [{"type": "choose-air-aborts", "unitIds": []}]})
		for piece: Dictionary in AirBases.active_at(state, side, target):
			menu.append({"label": "弃机 %s" % _aircraft_name(state, str(piece.get("id", "")), data),
				"group": "空战", "actions": [{"type": "choose-air-aborts", "unitIds": [str(piece.get("id", ""))]}]})
		return
	if kind == "pick-attacker" or kind == "pick-defender":
		for piece: Dictionary in AirBases.active_at(state, side, target):
			if kind == "pick-attacker" and AirBases.profile_of(data, piece).get("fighter") != true:
				continue
			menu.append({"label": "%s 交战" % _aircraft_name(state, str(piece.get("id", "")), data),
				"group": "空战", "actions": [{"type": "choose-air-combat-unit", "unitId": str(piece.get("id", ""))}]})
		return
	if kind == "flak-loss":
		for id: String in step.get("candidates", []):
			menu.append({"label": "损失 %s" % _aircraft_name(state, id, data), "group": "高炮",
				"actions": [{"type": "choose-flak-loss", "unitId": id}]})
		return
	if kind == "airlift-cargo":
		var capacity := float(step.get("capacity", 0))
		var ground: Array = (mission.get("airlift", {}) as Dictionary).get("ground", [])
		var options: Array = AirTransport.cargo_options(ground, int(step.get("tokens", 0)), capacity)
		for option: Dictionary in options:
			var kept: Array = option.get("unitIds", [])
			menu.append({"label": "空运卸载 · 保留 %d 个单位 / %dT（占用 %dT）" % [
				kept.size(), int(option.get("tokens", 0)), int(option.get("cost", 0))],
				"group": "空运", "actions": [{"type": "choose-airlift-cargo",
					"cargo": {"unitIds": kept, "tokens": int(option.get("tokens", 0))}}]})
		return
	if kind == "airdrop-cargo":
		var unit_name := _unit_name(state, str(step.get("unitId", "")), data)
		for option: Dictionary in step.get("options", []):
			var choice := str(option.get("choice", ""))
			var label: String = {"drop": "投放", "abort": "带回", "lose": "损失"}.get(choice, choice)
			menu.append({"label": "空投处置 %s · %s（投 %dT / 留 %dT）" % [unit_name, label,
				int(option.get("attempts", 0)), int(option.get("saved", 0))], "group": "空投",
				"actions": [{"type": "choose-airdrop-cargo", "disposition": choice}]})
		return
	if kind == "airlift-landing":
		var candidates: Array = step.get("candidates", [])
		if candidates.size() <= 4:
			for mask in range(1 << candidates.size()):
				var stay: Array = []
				for index: int in candidates.size():
					if mask & (1 << index):
						stay.append(str(candidates[index]))
				var label := "全部返航" if stay.is_empty() else "留场 %d 架" % stay.size()
				menu.append({"label": "空运卸载 · %s" % label, "group": "空运",
					"actions": [{"type": "choose-airlift-landing", "unitIds": stay}]})
		else:
			menu.append({"label": "空运卸载 · 全部返航", "group": "空运",
				"actions": [{"type": "choose-airlift-landing", "unitIds": []}]})
			for id: String in candidates:
				menu.append({"label": "空运卸载 · 留场 %s" % _aircraft_name(state, id, data), "group": "空运",
					"actions": [{"type": "choose-airlift-landing", "unitIds": [id]}]})
		return
	if kind == "return":
		var rows := 0
		for id: String in mission.get("returning", []):
			for option: Dictionary in AirBases.return_options(state, side, id, data):
				if rows >= 12:
					return
				rows += 1
				menu.append({"label": "返航 %s → %s" % [_aircraft_name(state, id, data), _base_label(option)],
					"group": "空军任务", "actions": [{"type": "return-aircraft", "unitId": id, "base": option}]})


## 起飞宣告：点目标格后列出可执行任务；规则层仍逐条复核（这里只做可行性筛选，最终以拒绝码为准）。
static func _append_air_launch_menu(state: Dictionary, side: String, selection: Dictionary,
		data: Dictionary, menu: Array) -> void:
	if state.get("airMission") is Dictionary or state.get("airfieldCapacityChoice") != null:
		return
	if state.get("combat") != null or state.get("barrage") != null:
		return
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	if not ["movement", "reaction", "exploitation"].has(phase):
		return
	var acting := _air_acting_side(state)
	if side != acting:
		return
	var flight := str(state.get("turn", {}).get("weather", {}).get("flight", ""))
	if flight == "none":
		return
	var target_hex := str(selection.get("hex", ""))
	if target_hex.is_empty():
		return
	var target := {"kind": "hex", "hex": target_hex}
	var enemy := "soviet" if side == "axis" else "axis"
	var limited := flight == "limited"
	var swept := _enemy_base_occupied(state, enemy, target_hex)
	var rows := 0
	for base: Dictionary in AirBases.friendly_bases(state, side):
		var planes: Array = AirBases.active_at(state, side, base)
		if planes.is_empty():
			continue
		var origin_hex := str(base.get("hex", ""))
		if origin_hex == target_hex:
			continue
		# 战斗机扫荡（单机，目标须是驻有 Active 敌机的敌方机场）
		if swept and not limited:
			for piece: Dictionary in planes:
				var profile := AirBases.profile_of(data, piece)
				if profile.get("fighter") != true:
					continue
				if not AirBases.in_range(base, target, int(profile.get("range", 0))):
					continue
				if rows >= 12:
					return
				rows += 1
				menu.append({"label": "扫荡 %s · %s" % [target_hex, _aircraft_name(state, str(piece.get("id", "")), data)],
					"group": "空军任务", "actions": [{"type": "launch-air-mission", "mission": "fighter-sweep",
						"unitIds": [str(piece.get("id", ""))], "target": target}]})
		# 对地空袭（1–4 架）与贴地射击（单机、需侦察）
		var bombers: Array = []
		var tank_busters: Array = []
		var ordinary_bombers: Array = []
		for piece: Dictionary in planes:
			var profile := AirBases.profile_of(data, piece)
			if int(profile.get("bombing", 0)) <= 0:
				continue
			if not AirBases.in_range(base, target, int(profile.get("range", 0))):
				continue
			bombers.append(str(piece.get("id", "")))
			if profile.get("tankBuster") == true:
				tank_busters.append(str(piece.get("id", "")))
			else:
				ordinary_bombers.append(str(piece.get("id", "")))
		if not bombers.is_empty() and _has_enemy_units(state, enemy, target_hex):
			var ground_bombers: Array = bombers
			if not tank_busters.is_empty() and not _has_tank_buster_target(state, enemy, target_hex):
				ground_bombers = ordinary_bombers
			if not ground_bombers.is_empty():
				var chosen: Array = ground_bombers.slice(0, 4)
				if rows < 12:
					rows += 1
					menu.append({"label": "轰炸 %s · %d 架" % [target_hex, chosen.size()], "group": "空军任务",
						"actions": [{"type": "launch-air-mission", "mission": "barrage", "unitIds": chosen,
							"target": target, "targetKind": "units"}]})
		if not bombers.is_empty() and _has_enemy_units(state, enemy, target_hex) \
				and side == "axis" and not limited:
			for bomber_id: String in bombers:
				var hip := AirBases.piece_of(state, bomber_id)
				var hip_profile := AirBases.profile_of(data, hip)
				if hip_profile.get("hipShoot") != true \
						or not Barrage.has_spotter(state, side, target_hex, data):
					continue
				# 反坦克机贴地射击同样要落到黄/红符号目标，否则任务会在结算时中止。
				if hip_profile.get("tankBuster") == true \
						and not _has_tank_buster_target(state, enemy, target_hex):
					continue
				if rows >= 12:
					return
				rows += 1
				menu.append({"label": "贴地射击 %s · %s" % [target_hex, _aircraft_name(state, bomber_id, data)],
					"group": "空军任务", "actions": [{"type": "launch-air-mission", "mission": "hip-shoot",
						"unitIds": [bomber_id], "target": target}]})
		# 机场炮击与破路都不能带反坦克机：专规只允许它们打地面单位。
		if not ordinary_bombers.is_empty() and _enemy_base(state, enemy, target_hex):
			if rows >= 12:
				return
			rows += 1
			menu.append({"label": "机场炮击 %s · %d 架" % [target_hex, ordinary_bombers.slice(0, 4).size()],
				"group": "空军任务", "actions": [{"type": "launch-air-mission", "mission": "barrage",
					"unitIds": ordinary_bombers.slice(0, 4), "target": target, "targetKind": "air-base"}]})
		# 破路：设施表直接落 trainbusting 标记；目标格不要求有敌方地面单位。
		if not ordinary_bombers.is_empty() and not target_hex.is_empty():
			if rows >= 12:
				return
			rows += 1
			menu.append({"label": "破路 %s · %d 架" % [target_hex, ordinary_bombers.slice(0, 4).size()],
				"group": "空军任务", "actions": [{"type": "launch-air-mission", "mission": "trainbusting",
					"unitIds": ordinary_bombers.slice(0, 4), "target": target}]})
		# 转场（到另一个本方机场，2 倍航程）
		var landing := ""
		for other: Dictionary in AirBases.friendly_bases(state, side):
			if AirBases.at_base(other, target):
				landing = str(other.get("kind", ""))
				break
		# 空运补给：从本机场装 T，飞到另一个本方机场卸载；当前先只开补给货载。
		if not landing.is_empty() and str(target.get("kind", "")) == "hex":
			var dump_id := "%s:hex:%s" % [side, origin_hex] if str(base.get("kind", "")) == "hex" else "%s:air-box" % side
			var dump: Variant = state.get("dumps", {}).get(dump_id)
			var available := int(dump.get("tokens", 0)) if dump is Dictionary else 0
			if available > 0:
				for piece: Dictionary in planes:
					var profile := AirBases.profile_of(data, piece)
					if int(profile.get("transport", 0)) <= 0:
						continue
					for tokens in range(1, mini(4, available) + 1):
						if rows >= 12:
							return
						rows += 1
						menu.append({"label": "空运补给 %dT %s → %s · %s" % [tokens, origin_hex if not origin_hex.is_empty() else "盒外", target_hex,
							_aircraft_name(state, str(piece.get("id", "")), data)], "group": "空军任务",
							"actions": [{"type": "launch-air-mission", "mission": "transport",
								"unitIds": [str(piece.get("id", ""))], "target": target,
								"supplyTokens": tokens, "supplySource": base}]})
			# 地面单位空运：只列出发机场内满足移动面/当量条件的单位；运输机取本机场全部可用运输机。
			if str(base.get("kind", "")) == "hex":
				var ground_planes: Array = []
				var ground_capacity := 0
				for piece: Dictionary in planes:
					var profile := AirBases.profile_of(data, piece)
					if int(profile.get("transport", 0)) <= 0 \
							or not AirBases.in_range(base, target, int(profile.get("range", 0))):
						continue
					ground_planes.append(str(piece.get("id", "")))
					ground_capacity += int(profile.get("transport", 0))
				for unit_id: String in (state.get("units", {}) as Dictionary):
					var unit: Dictionary = state.get("units", {}).get(unit_id, {})
					if str(unit.get("hex", "")) != origin_hex:
						continue
					var tokens_needed := _ground_cargo_tokens(state, side, unit_id, unit, data)
					if tokens_needed <= 0 or tokens_needed > ground_capacity:
						continue
					if rows >= 12:
						return
					rows += 1
					menu.append({"label": "空运单位 %s → %s · %d 架" % [_unit_name(state, unit_id, data), target_hex,
						ground_planes.size()], "group": "空军任务",
						"actions": [{"type": "launch-air-mission", "mission": "transport",
							"unitIds": ground_planes.slice(0, 4), "target": target,
							"supplyTokens": 0, "supplySource": base, "cargoUnitIds": [unit_id]}]})
		# 空投：地面单位只列本回合计划格；补给空投按出发机场现有 T 逐点列出。
		if str(target.get("kind", "")) == "hex":
			var drop_planes: Array = []
			var drop_capacity := 0
			for piece: Dictionary in planes:
				var profile := AirBases.profile_of(data, piece)
				if int(profile.get("transport", 0)) <= 0 \
						or not AirBases.in_range(base, target, int(profile.get("range", 0))):
					continue
				drop_planes.append(str(piece.get("id", "")))
				drop_capacity += int(profile.get("transport", 0))
			var plan_value: Variant = state.get("dropPlan")
			var plan: Dictionary = plan_value if plan_value is Dictionary else {}
			if side == "soviet" and phase == "movement" and not plan.is_empty() \
					and str(plan.get("target", "")) == target_hex \
					and int(plan.get("turn", -1)) == int(cursor.get("turn", -2)):
				var drop_unit: Dictionary = (state.get("units", {}) as Dictionary).get(
					str(plan.get("unitId", "")), {})
				var drop_id := str(plan.get("unitId", ""))
				if not drop_unit.is_empty() and str(drop_unit.get("hex", "")) == origin_hex \
						and DropPlan.eligible_unit(drop_unit, data):
					var needed := _ground_cargo_tokens(state, side, drop_id, drop_unit, data)
					if needed > 0 and needed <= drop_capacity and rows < 12:
						rows += 1
						menu.append({"label": "空投单位 %s → %s · %d 架" % [
							_unit_name(state, drop_id, data), target_hex, mini(4, drop_planes.size())],
							"group": "空军任务", "actions": [{"type": "launch-air-mission", "mission": "air-drop",
								"unitIds": drop_planes.slice(0, 4), "target": target, "supplyTokens": 0,
								"supplySource": base, "cargoUnitIds": [drop_id]}]})
			var dump_id := "%s:hex:%s" % [side, origin_hex] if str(base.get("kind", "")) == "hex" else "%s:air-box" % side
			var dump: Variant = state.get("dumps", {}).get(dump_id)
			var available := int(dump.get("tokens", 0)) if dump is Dictionary else 0
			if available > 0 and not drop_planes.is_empty():
				for tokens in range(1, mini(4, available) + 1):
					if rows >= 12:
						return
					rows += 1
					menu.append({"label": "空投补给 %dT → %s · %d 架" % [tokens, target_hex,
						mini(4, drop_planes.size())], "group": "空军任务",
						"actions": [{"type": "launch-air-mission", "mission": "air-drop",
							"unitIds": drop_planes.slice(0, 4), "target": target,
							"supplyTokens": tokens, "supplySource": base}]})
		if not landing.is_empty():
			for piece: Dictionary in planes:
				var profile := AirBases.profile_of(data, piece)
				if not AirBases.in_range(base, target, int(profile.get("range", 0)) * AirBases.BASE_TRANSFER_RANGE_MULTIPLIER):
					continue
				if rows >= 12:
					return
				rows += 1
				menu.append({"label": "转场 %s → %s" % [_aircraft_name(state, str(piece.get("id", "")), data), target_hex],
					"group": "空军任务", "actions": [{"type": "launch-air-mission", "mission": "base-transfer",
						"unitIds": [str(piece.get("id", ""))], "target": target}]})
			# 盒外空军盒也可作为转场目的地；从地图机场出发时由选中本方机场触发。
			for piece: Dictionary in planes:
				var off_map := {"kind": "off-map-air"}
				var off_range := int(AirBases.profile_of(data, piece).get("range", 0)) \
					* AirBases.BASE_TRANSFER_RANGE_MULTIPLIER
				if AirBases.at_base(base, off_map) \
						or not AirBases.in_range(base, off_map, off_range):
					continue
				if rows >= 12:
					return
				rows += 1
				menu.append({"label": "转场 %s → 地图外空军盒" % _aircraft_name(state, str(piece.get("id", "")), data),
					"group": "空军任务", "actions": [{"type": "launch-air-mission", "mission": "base-transfer",
						"unitIds": [str(piece.get("id", ""))], "target": off_map}]})


static func _air_acting_side(state: Dictionary) -> String:
	var phasing := str(state.get("cursor", {}).get("phasing", ""))
	if str(state.get("cursor", {}).get("phase", "")) == "reaction":
		return "soviet" if phasing == "axis" else "axis"
	return phasing


static func _enemy_base_occupied(state: Dictionary, enemy: String, hex: String) -> bool:
	for base: Dictionary in (state.get("airBases", []) as Array):
		if str(base.get("side", "")) != enemy or str(base.get("hex", "")) != hex:
			continue
		return not AirBases.active_at(state, enemy, {"kind": "hex", "hex": hex}).is_empty()
	return false


static func _enemy_base(state: Dictionary, enemy: String, hex: String) -> bool:
	for base: Dictionary in (state.get("airBases", []) as Array):
		if str(base.get("side", "")) == enemy and str(base.get("hex", "")) == hex:
			return true
	return false


static func _has_enemy_units(state: Dictionary, enemy: String, hex: String) -> bool:
	for id: String in state.get("units", {}):
		var unit: Dictionary = state.get("units", {}).get(id, {})
		if str(unit.get("side", "")) == enemy and str(unit.get("hex", "")) == hex:
			return true
	return false


## 专规 2.2f：反坦克机只能把黄/红符号（非 other）战斗单位作为炮击目标。
static func _has_tank_buster_target(state: Dictionary, enemy: String, hex: String) -> bool:
	for id: String in state.get("units", {}):
		var unit: Dictionary = state.get("units", {}).get(id, {})
		if str(unit.get("side", "")) == enemy and str(unit.get("hex", "")) == hex \
				and unit.get("combat") == true \
				and str(unit.get("combatClass", "other")) != "other":
			return true
	return false


static func _aircraft_name(state: Dictionary, id: String, data: Dictionary) -> String:
	var piece := AirBases.piece_of(state, id)
	var names: Dictionary = data.view.get("catalog", {}).get("definitions", {})
	return str(names.get(str(piece.get("definition", "")), {}).get("name", id))


## 侧栏用的地面货载当量；与 GroundAirlift.prepare 同口径，只读不改盘面。
static func _ground_cargo_tokens(state: Dictionary, side: String, unit_id: String, unit: Dictionary,
		data: Dictionary) -> int:
	if unit.get("combat") != true or str(unit.get("side", "")) != side or unit.get("reserve") != null:
		return 0
	var phase := str(state.get("cursor", {}).get("phase", ""))
	var activity := GroundActivity.activity(state)
	var moved: Array = state.get("moved", [])
	if unit.get("moveMode") != true and (phase != "movement" or moved.has(unit_id) \
			or (activity.get("airlifted", []) as Array).has(unit_id)):
		return 0
	var loaded: Variant = GroundModeActions.project_face(unit, str(unit.get("definition", "")), "move", data)
	if not loaded is Dictionary:
		return 0
	if str(loaded.get("mobility", "")) != "leg" or float(loaded.get("allowance", 0)) < 0 \
			or float(loaded.get("allowance", 0)) > 10:
		return 0
	var spent := float((activity.get("spent", {}) as Dictionary).get(unit_id, 0))
	var limit := 0.0
	if phase == "movement" or loaded.get("released") == true:
		limit = GroundActivity.allowance(loaded, phase) / 2.0
	if (moved.has(unit_id) and not (activity.get("spent", {}) as Dictionary).has(unit_id)) or spent > limit:
		return 0
	var re := int(loaded.get("printedRe", 0)) - int(loaded.get("stepsLost", 0))
	var allowance := float(loaded.get("allowance", 0))
	return re * (2 if allowance >= 1.0 and allowance <= 6.0 else 4)


static func _base_label(base: Dictionary) -> String:
	if str(base.get("kind", "")) == "off-map-air":
		return "盒外"
	return str(base.get("hex", ""))
