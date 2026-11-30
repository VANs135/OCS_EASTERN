extends RefCounted

## OCS v4.3 §12.2 / §13.2a,f,g; TS src/match/scorpion-transport-load.ts.
const Result := preload("res://scripts/core/result.gd")
const Logistics := preload("res://scripts/rules/series/ground_logistics.gd")
const Activity := preload("res://works/third-winter/rules/ground_activity.gd")
const TransportPoints := preload("res://works/third-winter/rules/transport_points.gd")
const SpPayment := preload("res://works/third-winter/rules/sp_payment.gd")
const Dumps := preload("res://works/third-winter/rules/supply_dumps.gd")
const SeriesTransport := preload("res://scripts/rules/series/supply_transport.gd")


## Pure preview and formal execution share this validation. Nothing is written on a rejection.
static func check(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	var acting := str(cursor.get("phasing", ""))
	if phase == "reaction":
		acting = "axis" if acting == "soviet" else "soviet"
	var id := str(action.get("unitId", ""))
	var unit: Dictionary = state.get("units", {}).get(id, {})
	var activity := Activity.activity(state)
	var current: Dictionary = activity.get("transport", {}) if activity.get("transport") is Dictionary else {}
	var points := TransportPoints.points(unit, data)
	if state.get("kind") != "playing" or state.get("victory") != null \
			or state.get("turn", {}).get("step", {}).get("kind") != "player-turn" or state.get("combat") != null \
			or actor != acting or state.get("turn", {}).get("weather", {}).get("ground") == "thaw" \
			or Activity.movement_segment_closed(state) or state.get("barrage") != null \
			or (phase == "exploitation" and not (state.get("combatTargets", []) as Array).is_empty()) \
			or unit.is_empty() or unit.get("combat") == true or unit.get("side") != actor \
			or not Activity.can_move(unit, phase) or ((state.get("moved", []) as Array).has(id) and current.get("unitId") != id) \
			or points <= 0:
		return Result.failure("transport_window", "请选择当前移动段内尚未结束移动的本方运输算子")
	var spent: Variant = activity.get("spent", {}).get(id, 0) + Logistics.transport_handling_cost(float(unit.get("allowance", 0)))
	if spent > Activity.allowance(unit, phase):
		return Result.failure("transport_mp", "装卸所需移动力不足")
	var value: Variant = action.get("tokens")
	if not Logistics.whole_tokens(value):
		return Result.failure("transport_tokens", "请选择正整数补给 T 数")
	var tokens := int(value)
	var carried := SpPayment.carried_tokens(unit)
	var key := "%s:hex:%s" % [actor, unit.get("hex", "")]
	var dump: Dictionary = state.get("dumps", {}).get(key, {})
	if action.get("type") == "load-transport":
		if dump.get("side") != actor or dump.get("location") != "on-map" or int(dump.get("tokens", 0)) <= 0:
			return Result.failure("transport_supply", "请选择同格有补给的本方补给堆")
		var restricted := Dumps.unloaded_tokens(state, key, dump)
		if SeriesTransport.stock_refusal(tokens, int(dump.tokens), restricted) \
				or SeriesTransport.capacity_refusal(tokens, carried, points * 4):
			return Result.failure("transport_capacity", "可装补给或运输容量不足")
	elif action.get("type") == "unload-transport":
		if unit.get("organicTruck") != null:
			return Result.failure("transport_organic", "编内卡车不能把补给卸到地图")
		if tokens > carried:
			return Result.failure("transport_cargo", "运输算子没有这么多补给")
		var location_ok := int(dump.get("tokens", 0)) > 0
		for base: Dictionary in state.get("airBases", []):
			location_ok = location_ok or (base.get("side") == actor and base.get("hex") == unit.get("hex"))
		for other: Dictionary in state.get("units", {}).values():
			location_ok = location_ok or (other.get("combat") == true and other.get("side") == actor and other.get("hex") == unit.get("hex"))
		if not location_ok:
			return Result.failure("transport_destination", "请在本方战斗单位、机场或已有补给堆所在格卸货")
	else:
		return Result.failure("transport_action", "无法识别装卸操作")
	return Result.success({"spent": spent, "cargo": carried, "key": key, "activity": activity, "current": current})


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var checked := check(state, actor, action, data)
	if not checked.ok:
		return checked
	var id := str(action.unitId)
	var tokens := int(action.tokens)
	var load: bool = action.type == "load-transport"
	var next: Dictionary = state.duplicate(true)
	if load:
		next.dumps[checked.value.key].tokens -= tokens
	else:
		next.dumps = Dumps.credit(state, actor, str(state.units[id].hex), tokens)
	next.units[id].transportCargoTokens = int(checked.value.cargo) + (tokens if load else -tokens)
	var activity: Dictionary = checked.value.activity.duplicate(true)
	activity.spent[id] = checked.value.spent
	activity.transport = checked.value.current if checked.value.current.get("unitId") == id else {"unitId": id, "enteredHex": false}
	next.groundActivity = activity
	if not next.get("moved", []).has(id):
		next.moved.append(id)
	next.overrunMarch = null
	next.groundCaptureMove = null
	return Result.success(next)
