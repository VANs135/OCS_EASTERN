extends RefCounted

## Native queries expose executable choices; command validation remains in the mechanism.
const TransportLoad := preload("res://works/third-winter/rules/transport_load.gd")
const TransportPoints := preload("res://works/third-winter/rules/transport_points.gd")
const StockRecovery := preload("res://works/third-winter/rules/stock_recovery.gd")
const SpPayment := preload("res://works/third-winter/rules/sp_payment.gd")


static func entries(state: Dictionary, side: String, selection: Dictionary, data: Dictionary) -> Array:
	var result: Array = []
	var id := str(selection.get("unitId", "")) if selection.get("unitId") != null else ""
	if id.is_empty() and selection.get("unitIds", []).size() == 1:
		id = str(selection.unitIds[0])
	var unit: Dictionary = state.get("units", {}).get(id, {})
	if not unit.is_empty() and unit.get("side") == side:
		_transport(state, side, id, unit, data, result)
	if state.get("cursor", {}).get("phase") == "supply" and state.cursor.get("phasing") == side \
			and state.get("supply") is Dictionary:
		_recovery(state, side, id, data, result)
	return result


## OCS v4.3 §12.2 / §13.2: enumerate whole cargo quantities; preview uses the formal check.
static func _transport(state: Dictionary, side: String, id: String, unit: Dictionary,
		data: Dictionary, result: Array) -> void:
	var capacity := TransportPoints.points(unit, data) * 4
	if capacity <= 0:
		return
	var cargo := SpPayment.carried_tokens(unit)
	for type_name: String in ["load-transport", "unload-transport"]:
		for amount in range(1, (capacity - cargo if type_name == "load-transport" else cargo) + 1):
			var action := {"type": type_name, "unitId": id, "tokens": amount}
			if TransportLoad.check(state, side, action, data).ok:
				result.append({"label": "%s %dT · %s %s" % [
					"装载" if type_name == "load-transport" else "卸下", amount, unit.get("hex"), _name(unit, data)],
					"actions": [action]})


## OCS v4.3 §12.10: each row presents an explicit one/two-level payment plan for player selection.
static func _recovery(state: Dictionary, side: String, selected: String, data: Dictionary, result: Array) -> void:
	var ids: Array = []
	for id: String in state.get("units", {}):
		var unit: Dictionary = state.units[id]
		if unit.get("side") != side or unit.get("internalStocks") not in ["low", "exhausted"] \
				or (not selected.is_empty() and selected != id):
			continue
		ids.append(id)
	for row: Dictionary in recovery_choices(state, side, ids, data):
		result.append({"label": str(row.label), "actions": [{"type": "recover-internal-stocks",
			"unitId": str(row.unitId), "payments": row.payments}]})


## 主行动清单用的强制恢复行：只按阶段义务的单位集合枚举，不受当前选子限制。
static func recovery_choices(state: Dictionary, side: String, unit_ids: Array, data: Dictionary) -> Array:
	var window: Variant = state.get("supply")
	if not window is Dictionary or not window.get("fed", []).is_empty() or window.get("attrition") != null:
		return []
	var out: Array = []
	for id: String in unit_ids:
		var unit: Dictionary = state.get("units", {}).get(id, {})
		if unit.is_empty() or unit.get("side") != side or unit.get("internalStocks") not in ["low", "exhausted"]:
			continue
		var ledger := SpPayment.new(state, side, data)
		var sources: Array = ledger.available([unit])
		var base := int(StockRecovery.cost(unit))
		for levels in range(1, 3 if unit.internalStocks == "exhausted" else 2):
			var plans: Array = []
			_payment_plans(sources, 0, base * levels, [], plans)
			for payments: Array in plans:
				var action := {"type": "recover-internal-stocks", "unitId": id, "payments": payments}
				if not StockRecovery.recover(state, side, action, data).ok:
					continue
				var labels: Array = []
				for row: Dictionary in payments:
					var from: Dictionary = ledger.source(str(row.dumpId))
					labels.append("%s %dT" % [from.get("hex", ""), int(row.tokens)])
				out.append({"label": "恢复部队储备 · %s · %d 档（%s）" % [
					_name(unit, data), levels, " + ".join(labels)], "type": "recover-internal-stocks",
					"unitId": id, "payments": payments})
	return out


## Bound the displayed alternatives; every submitted plan is rechecked against the current revision.
static func _payment_plans(sources: Array, index: int, left: int, picked: Array, out: Array) -> void:
	if out.size() >= 32:
		return
	if left == 0:
		out.append(picked.duplicate(true))
		return
	if index >= sources.size():
		return
	var available := 0
	for remaining: int in range(index, sources.size()):
		available += int(sources[remaining].tokens)
	if available < left:
		return
	var source: Dictionary = sources[index]
	for amount in range(mini(left, int(source.tokens)), -1, -1):
		var next := picked.duplicate(true)
		if amount > 0:
			next.append({"dumpId": str(source.dumpId), "tokens": amount})
		_payment_plans(sources, index + 1, left - amount, next, out)
		if out.size() >= 32:
			return


static func _name(unit: Dictionary, data: Dictionary) -> String:
	return str(data.get("view", {}).get("catalog", {}).get("definitions", {}).get(
		str(unit.get("definition", "")), {}).get("name", unit.get("definition", "单位")))
