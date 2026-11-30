extends RefCounted

## 剧本 01 的增援日程胶水：把通用日程/到达判定接到 01 的 HQ、可卸载格、机场 trace 与算子目录。
## 对照 src/match/dnieper-reinforcement.ts、campaign-reinforcement-actions.ts。
## 本切片只接日程段的到达与补给点；补给表、补员、重建仍未迁移。

const Result := preload("res://scripts/core/result.gd")
const Schedule := preload("res://works/third-winter/rules/reinforcement_schedule.gd")
const Arrivals := preload("res://works/third-winter/rules/campaign_arrivals.gd")
const SupplyPhase := preload("res://works/third-winter/rules/dnieper_supply_phase.gd")
const ReplacementPhase := preload("res://works/third-winter/rules/dnieper_replacement_phase.gd")
const RebuildPhase := preload("res://works/third-winter/rules/dnieper_rebuild_phase.gd")
const DnieperSupply := preload("res://works/third-winter/rules/dnieper_supply.gd")

const HQ_CLASS := {
	"army": "army", "pz_army": "army", "ags": "army-group",
	"corps": "corps", "pz_corps": "corps", "ss_pz_corps": "corps", "kessel": "kessel",
	"front": "front", "tank_army": "tank-army", "guard_tank_army": "tank-army",
	"guard_army": "soviet-army", "shock_army": "soviet-army",
}


static func view(data: Dictionary) -> Dictionary:
	return data.get("view", {}).get("reinforcement", {})


static func hq_class(raw: String) -> String:
	return str(HQ_CLASS.get(raw, ""))


static func schedule(data: Dictionary) -> Dictionary:
	return view(data).get("schedule", {})


static func bindings(data: Dictionary) -> Dictionary:
	return view(data).get("bindings", {})


static func due(data: Dictionary, turn: int, side: String) -> Array:
	return Schedule.due(schedule(data), turn, side)


static func outstanding(progress_list: Array) -> Array:
	return Schedule.outstanding(progress_list)


## 供视图和关闭前检查共用；ready 条目带 candidates，补给点条目带 supply。
static func progress(state: Dictionary, data: Dictionary, side: String) -> Array:
	var window: Dictionary = state.get("reinforcement", {}).get("window", {})
	var orders := due(data, int(state.get("turn", 1)), side)
	var base := Schedule.progress(orders, window, bindings(data), state.get("opening", {}).get("units", {}))
	var supply := _supply_index(data)
	var sites := _sites(state, data)
	var enemy := _enemy_hexes(state, side)
	var active := _active_aircraft(state)
	var available := _available(data)
	var result := []
	for entry: Variant in base:
		if not entry is Dictionary:
			continue
		var item: Dictionary = entry
		var order := Schedule.find_order(orders, str(item.get("id", "")))
		var order_id := str(item.get("id", ""))
		if supply.has(order_id) and str(item.get("status", "")) != "settled":
			item["status"] = "ready"
			item["supply"] = int(supply[order_id].get("sp", 0))
			item["candidates"] = _supply_hexes(state, data, side)
			if (item.candidates as Dictionary).is_empty():
				item["status"] = "no-destination"
		elif str(item.get("status", "")) == "ready":
			if Arrivals.supports(order):
				item["candidates"] = Arrivals.candidates(order, side, sites, enemy, active, available)
				if (item.candidates as Dictionary).is_empty():
					item["status"] = "no-destination"
			else:
				item["status"] = "unsupported"
		result.append(item)
	return result


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var kind := str(action.get("type", ""))
	if kind == "complete-campaign-reinforcement-opening":
		return Result.failure("campaign_reinforcement_opening_closed", "增援开局已经关闭")
	if kind != "execute-scheduled-reinforcement" and kind != "complete-scheduled-reinforcements" \
			and kind != "roll-campaign-supply" and kind != "place-campaign-supply" \
			and kind != "roll-campaign-replacements" and kind != "roll-campaign-special-replacement" \
			and not RebuildPhase.ACTION_TYPES.has(kind):
		return Result.failure("campaign_action_unavailable", "这项增援操作尚未迁移")
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reinforcement":
		return Result.failure("campaign_reinforcement_not_due", "当前不是增援阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_reinforcement_wrong_side", "只有当前行动方可以执行增援日程")
	var reinforcement: Dictionary = state.get("reinforcement", {})
	if str(reinforcement.get("stage", "")) not in ["ordinary", "closing"]:
		return Result.failure("campaign_reinforcement_not_due", "当前不是常规增援")
	var window: Dictionary = reinforcement.get("window", {})
	var segment := str(window.get("segment", ""))
	if segment == "supply":
		return SupplyPhase.apply(state, actor, action, data)
	if segment == "variable-replacements":
		return ReplacementPhase.apply(state, actor, action, data)
	if segment == "rebuild-consolidate" or str(reinforcement.get("stage", "")) == "closing":
		return RebuildPhase.apply(state, actor, action, data)
	if segment != "scheduled":
		return Result.failure("campaign_reinforcement_wrong_segment", "当前不是增援日程段")
	if kind == "complete-scheduled-reinforcements":
		return _complete(state, actor, data)
	return _execute(state, actor, action, data, window)


static func _execute(state: Dictionary, actor: String, action: Dictionary, data: Dictionary,
		window: Dictionary) -> Dictionary:
	var order_id := str(action.get("orderId", ""))
	var order := Schedule.find_order(due(data, int(state.get("turn", 1)), actor), order_id)
	if order.is_empty():
		return Result.failure("campaign_reinforcement_not_due", "这条增援令不属于本回合本方")
	var item := _status_of(state, data, order, actor)
	if str(item.get("status", "")) == "settled":
		return Result.failure("campaign_reinforcement_settled", "这条增援令已经结算")
	if str(item.get("status", "")) != "ready":
		return Result.failure("campaign_reinforcement_not_ready", "这条增援令尚不可执行：%s"
			% str(item.get("status", "")))
	var next: Dictionary = state.duplicate(true)
	if item.has("supply"):
		return _place_supply(next, actor, order, item, action)
	return _place_arrival(next, actor, order, item, action, data)


static func _place_arrival(state: Dictionary, actor: String, order: Dictionary, item: Dictionary,
		action: Dictionary, data: Dictionary) -> Dictionary:
	var counter_ids: Array = item.get("counterIds", [])
	var input: Variant = action.get("placements")
	if not input is Array or (input as Array).size() != counter_ids.size():
		return Result.failure("campaign_reinforcement_bad_placement", "必须为这条增援令的每枚算子指定到达格")
	var candidates: Dictionary = item.get("candidates", {})
	var used := {}
	var placed := {}
	for raw: Variant in input:
		if not raw is Dictionary:
			return Result.failure("campaign_reinforcement_bad_placement", "到达格格式不正确")
		var placement: Dictionary = raw
		var counter_id := str(placement.get("counterId", ""))
		var hex := str(placement.get("hex", ""))
		if not counter_ids.has(counter_id) or placed.has(counter_id):
			return Result.failure("campaign_reinforcement_bad_placement", "必须恰好放置这条增援令绑定的算子")
		if not candidates.has(hex):
			return Result.failure("campaign_reinforcement_bad_placement", "非法增援到达格：%s" % hex)
		var count := int(used.get(hex, 0)) + 1
		if count > int(candidates[hex]):
			return Result.failure("campaign_reinforcement_capacity", "增援到达超过机场活跃容量")
		used[hex] = count
		placed[counter_id] = hex
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	for counter_id: String in placed:
		var definition_id := str(order.get("definition", ""))
		var definition: Dictionary = definitions.get(definition_id, {})
		if definition.is_empty():
			return Result.failure("campaign_reinforcement_missing_definition", "增援令缺少算子定义：%s" % definition_id)
		state.opening.units[counter_id] = _counter(actor, definition_id, definition, str(placed[counter_id]))
	_settle(state, str(order.id))
	return Result.success(state)


static func _place_supply(state: Dictionary, actor: String, order: Dictionary, item: Dictionary,
		action: Dictionary) -> Dictionary:
	var hex := str(action.get("hex", ""))
	var candidates: Dictionary = item.get("candidates", {})
	if hex == "" or not candidates.has(hex):
		return Result.failure("campaign_reinforcement_bad_placement", "非法补给点到达格：%s" % hex)
	var tokens := int(item.get("supply", 0)) * 4
	if tokens <= 0:
		return Result.failure("campaign_reinforcement_bad_placement", "补给点数量不合法")
	DnieperSupply.credit_dump(state, actor, hex, tokens)
	_settle(state, str(order.id))
	return Result.success(state)


static func _complete(state: Dictionary, actor: String, data: Dictionary) -> Dictionary:
	var outstanding := Schedule.outstanding(progress(state, data, actor))
	if not outstanding.is_empty():
		return Result.failure("campaign_reinforcement_outstanding",
			"增援日程仍有 %d 条未结算" % outstanding.size())
	var next: Dictionary = state.duplicate(true)
	var scheduled := ReplacementPhase.credit_scheduled(next, actor, data)
	if not scheduled.ok:
		return scheduled
	next.reinforcement.window = {"settledOrders": [], "segment": "supply", "supplyAward": null,
		"replacementAward": null, "specialReplacements": [],
		"rolls": next.reinforcement.window.rolls}
	return Result.success(next)


static func _settle(state: Dictionary, order_id: String) -> void:
	var settled: Array = state.reinforcement.window.get("settledOrders", [])
	if not settled.has(order_id):
		settled.append(order_id)
	state.reinforcement.window.settledOrders = settled


static func _status_of(state: Dictionary, data: Dictionary, order: Dictionary, side: String) -> Dictionary:
	var window: Dictionary = state.get("reinforcement", {}).get("window", {})
	var order_id := str(order.get("id", ""))
	var settled := Schedule.is_settled(window, order_id)
	var supply := _supply_index(data)
	if not settled and supply.has(order_id):
		var ready := {"status": "ready", "counterIds": [],
			"supply": int(supply[order_id].get("sp", 0)),
			"candidates": _supply_hexes(state, data, side)}
		if (ready.candidates as Dictionary).is_empty():
			ready["status"] = "no-destination"
		return ready
	var base := Schedule.base_status(order, window, bindings(data), state.get("opening", {}).get("units", {}))
	if str(base.get("status", "")) != "ready":
		return base
	if not Arrivals.supports(order):
		base["status"] = "unsupported"
		return base
	base["candidates"] = Arrivals.candidates(order, side, _sites(state, data), _enemy_hexes(state, side),
		_active_aircraft(state), _available(data))
	if (base.candidates as Dictionary).is_empty():
		base["status"] = "no-destination"
	return base


static func _sites(state: Dictionary, data: Dictionary) -> Array:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var detrainable := DnieperSupply.detrainable_hexes(data)
	var networks := {}
	var sites := []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("kind", "")) != "hq":
			continue
		var side := str(unit.get("side", ""))
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		var klass := hq_class(str(unit.get("hqKind", "")))
		if side == "soviet" and klass == "front":
			sites.append({"kind": "front-hq", "side": side, "hex": hex})
		elif side == "axis" and (klass == "army" or klass == "army-group"):
			sites.append({"kind": "army-hq" if klass == "army" else "army-group-hq",
				"side": side, "hex": hex, "detrainable": detrainable.has(hex)})
	for base: Variant in state.get("opening", {}).get("airBases", []):
		if not base is Dictionary:
			continue
		var airbase: Dictionary = base
		var side := str(airbase.get("side", ""))
		var hex := str(airbase.get("hex", ""))
		if hex == "" or side == "":
			continue
		if not networks.has(side):
			networks[side] = DnieperSupply.network_for(state, data, side)
		sites.append({"kind": "airbase", "side": side, "hex": hex,
			"level": int(airbase.get("level", 0)),
			"inTrace": (networks[side] as RefCounted).has_trace(hex, "truck")})
	return sites


static func _enemy_hexes(state: Dictionary, side: String) -> Dictionary:
	var result := {}
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) == side:
			continue
		var hex := str(unit.get("hex", ""))
		if hex != "":
			result[hex] = true
	return result


static func _active_aircraft(state: Dictionary) -> Dictionary:
	var result := {}
	for piece: Variant in state.get("opening", {}).get("pieces", []):
		if not piece is Dictionary:
			continue
		var plane: Dictionary = piece
		if str(plane.get("kind", "")) != "aircraft" or plane.get("active") != true:
			continue
		var location: Dictionary = plane.get("location", {})
		if str(location.get("kind", "")) != "hex":
			continue
		var hex := str(location.get("hex", ""))
		result[hex] = int(result.get(hex, 0)) + 1
	return result


static func _supply_index(data: Dictionary) -> Dictionary:
	var result := {}
	for entry: Variant in view(data).get("supplyOrders", []):
		if entry is Dictionary:
			result[str((entry as Dictionary).get("orderId", ""))] = entry
	return result


static func _supply_hexes(state: Dictionary, data: Dictionary, side: String) -> Dictionary:
	var result := {}
	var detrainable := DnieperSupply.detrainable_hexes(data)
	var enemy := _enemy_hexes(state, side)
	for hex: String in detrainable:
		if not enemy.has(hex):
			result[hex] = 1
	return result


static func _available(data: Dictionary) -> Dictionary:
	var result := {}
	for hex: Variant in data.get("hexIds", []):
		result[str(hex)] = true
	return result


static func _counter(side: String, definition_id: String, definition: Dictionary, hex: String) -> Dictionary:
	var move_value: Variant = definition.get("moveProfile")
	var move: Dictionary = move_value if move_value is Dictionary else {}
	var stats_value: Variant = definition.get("combatStats")
	var combat_stats: Dictionary = stats_value if stats_value is Dictionary else {}
	var abilities_value: Variant = definition.get("abilities")
	var abilities: Array = abilities_value if abilities_value is Array else []
	var kind := str(definition.get("kind", ""))
	var hq_kind := str(definition.get("hqKind", ""))
	var kessel := hq_kind == "kessel"
	var headquarters := kind == "hq"
	var artillery := kind == "land" and typeof(combat_stats.get("barrage")) in [TYPE_INT, TYPE_FLOAT]
	var throw_range: Variant = combat_stats.get("dropRange")
	var re_value: Variant = definition.get("re")
	var attack := int(combat_stats.get("attack", 0)) if typeof(combat_stats.get("attack")) in [TYPE_INT, TYPE_FLOAT] else 0
	var strength := 0
	if headquarters:
		strength = 2 if kessel else 5
	elif artillery:
		strength = 1
	elif attack > 0:
		strength = attack
	var counter := {
		"side": side, "definition": definition_id, "hex": hex, "kind": kind,
		"printedRe": 0.0 if re_value == null else float(re_value),
		"stepsLost": 0, "combat": kind == "land" or kind == "hq",
		"mobility": str(move.get("mobility", "leg")), "allowance": int(move.get("allowance", 0)),
		"actionRating": int(combat_stats.get("artRange", 0) if combat_stats.get("artRange") != null else 0),
		"strength": strength,
		"attackCapable": kind == "land" and attack > 0 and combat_stats.get("defensiveOnly") != true and not artillery,
		"fueled": false, "abilities": abilities, "category": definition.get("category"),
		"combatClass": str(definition.get("combatClass", "other")),
		"antiTank": int(definition.get("antiTank", 0)),
	}
	if kind == "hq":
		counter["hqKind"] = hq_kind
		counter["traceDrawMobility"] = "leg" if kessel else "truck"
		if typeof(throw_range) == TYPE_INT or typeof(throw_range) == TYPE_FLOAT:
			counter["headquarters"] = {"throwRange": int(throw_range),
				"mobility": "leg" if kessel else "truck", "kessel": kessel}
	return counter
