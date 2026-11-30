extends RefCounted

## 侧栏与右键菜单共用重建、特殊补员、整编及 HQ 回收的合法动作。

const POINT_LABELS := {"pax": "Pax", "ally": "盟军 Pax", "air": "Air", "eq": "Eq"}
const SPECIAL_LABELS := {"artillery": "炮兵", "assault": "突击单位", "flak": "高射炮",
	"aa": "防空", "hq": "HQ", "pontoon": "浮桥", "tiger": "虎式"}


static func roster(options: Dictionary, state: Dictionary, data: Dictionary) -> Array:
	var ids := {}
	for choice: Dictionary in options.rebuild.candidates:
		if not choice.payments.is_empty() and (not choice.inDeadPile or not choice.destinations.is_empty()):
			ids[choice.counterId] = true
	for result: Dictionary in options.special.results:
		for choice: Dictionary in result.candidates:
			ids[choice.counterId] = true
	for group: Array in options.consolidation.groups:
		for entry: Dictionary in group:
			ids[entry.counterId] = true
	for choice: Dictionary in options.hqRecovery:
		ids[choice.counterId] = true
	var rows: Array = []
	for id: String in ids:
		var counter := _counter(state, id)
		var location: Dictionary = counter.get("location", {})
		var dead: bool = bool(counter.get("deadPile", false)) or location.get("kind") == "dead-pile"
		var name := _name(data, counter, id)
		rows.append({"id": id, "unitId": id, "hex": counter.get("hex", location.get("hex", "")),
			"label": "%s（死堆）" % name if dead else name, "side": counter.get("side"),
			"kind": counter.get("kind")})
	return rows


static func actions(options: Dictionary, state: Dictionary, data: Dictionary,
		id: String, revision: int, hex := "") -> Array:
	var rows: Array = []
	if id == "":
		return rows
	for choice: Dictionary in options.rebuild.candidates:
		if choice.counterId != id:
			continue
		for payment: Dictionary in choice.payments:
			var point := str(payment.point)
			var action := {"type": "rebuild-campaign-unit", "counterId": id,
				"point": point, "stepsToRestore": payment.stepsToRestore}
			var cost := "%d %s" % [payment.amount, POINT_LABELS[point]]
			if point == "eq":
				action["eqAr"] = payment.eqAr
				cost += " AR%d" % payment.eqAr
				if int(payment.get("paxAmount", 0)) > 0:
					cost += " + %d Pax" % payment.paxAmount
			var label := "重建 %d 步 · %s" % [payment.stepsToRestore, cost]
			_append_sites(rows, revision, label, action, choice, hex)
		break
	for result: Dictionary in options.special.results:
		for choice: Dictionary in result.candidates:
			if choice.counterId == id:
				_append_sites(rows, revision, "特殊补员 · %s" % SPECIAL_LABELS[result.category],
					{"type": "apply-campaign-special-replacement", "index": result.index, "counterId": id}, choice, hex)
	var unit_hex := str(_counter(state, id).get("hex", ""))
	if hex == "" or unit_hex == hex:
		for group: Array in options.consolidation.groups:
			var ids: Array = []
			for entry: Dictionary in group:
				ids.append(entry.counterId)
			if not ids.has(id):
				continue
			for other: String in ids:
				if other != id:
					var name := _name(data, _counter(state, other), other)
					_append(rows, revision, "保留所选单位，整编 %s" % name,
						{"type": "consolidate-campaign-units", "keepId": id, "removeId": other})
	for choice: Dictionary in options.hqRecovery:
		if choice.counterId == id:
			for site: String in choice.destinations:
				if hex == "" or hex == site:
					_append(rows, revision, "HQ 免费回收 → %s" % site,
						{"type": "place-campaign-hq-recovery", "recoveryId": id, "hex": site})
	return rows


static func _append_sites(rows: Array, revision: int, label: String, action: Dictionary,
		choice: Dictionary, hex: String) -> void:
	if not choice.inDeadPile:
		if hex == "":
			_append(rows, revision, label, action)
		return
	for destination: Dictionary in choice.destinations:
		if hex != "" and (destination.kind == "rvgk" or destination.key != hex):
			continue
		var placed := action.duplicate()
		placed["destination"] = destination
		_append(rows, revision, "%s → %s" % [label, destination.key], placed)


static func _append(rows: Array, revision: int, label: String, action: Dictionary) -> void:
	rows.append({"key": "action:%d:rebuild:%s:%d" % [revision, action.get("counterId", action.get("keepId",
		action.get("recoveryId", ""))), rows.size()], "label": label, "actions": [action]})


static func _counter(state: Dictionary, id: String) -> Dictionary:
	var opening: Dictionary = state.get("opening", {})
	var units: Dictionary = opening.get("units", {})
	if units.has(id):
		return units[id]
	for piece: Dictionary in opening.get("pieces", []):
		if piece.get("id") == id:
			return piece
	return {}


static func _name(data: Dictionary, counter: Dictionary, id: String) -> String:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	return str(definitions.get(str(counter.get("definition", "")), {}).get("name", id))
