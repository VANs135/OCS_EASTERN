extends RefCounted

## 08 空投（src/match/scorpion-air-drop.ts，OCS 14.10b–d）。
## prepare 用阶段起点占位与地形给出 success table 的友方/开阔两档；settle 按运输机 Active/Aborted
## 运力、地面单位处置与逐 T 跳伞掷骰，最后把落地单位/补给交给 GroundAirlift 与补给堆。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const AirBases := preload("res://works/third-winter/rules/air_bases.gd")
const AirTransport := preload("res://works/third-winter/rules/air_transport.gd")
const Capture := preload("res://works/third-winter/rules/capture.gd")
const GroundAirlift := preload("res://works/third-winter/rules/ground_airlift.gd")
const SupplyDumps := preload("res://works/third-winter/rules/supply_dumps.gd")
const PhaseOccupancy := preload("res://works/third-winter/rules/phase_occupancy.gd")
const DropPlan := preload("res://works/third-winter/rules/drop_plan.gd")
const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")

const DISPOSITIONS := ["drop", "abort", "lose"]


## 空投成功表的友方/开阔前置；地面战斗单位还必须完全吻合本回合空投计划。
static func prepare(state: Dictionary, side: String, target: Dictionary, unit_ids: Array,
		data: Dictionary) -> Dictionary:
	var base := AirBases.normalize_base(target)
	if str(base.get("kind", "")) != "hex":
		return Result.failure("airdrop_target", "空投目标须为地图格")
	var hex := str(base.get("hex", ""))
	var terrains: Dictionary = data.get("view", {}).get("mapGraph", {}).get("terrains", {})
	var terrain: Variant = terrains.get(hex)
	var enemy_sources: Array = data.get("view", {}).get("supplySources", {}).get(
		"axis" if side == "soviet" else "soviet", [])
	if terrain == null or enemy_sources.has(hex):
		return Result.failure("airdrop_target", "选择合法的地图内空投格")
	if not unit_ids.is_empty():
		var plan_value: Variant = state.get("dropPlan")
		var plan: Dictionary = plan_value if plan_value is Dictionary else {}
		var unit: Dictionary = (state.get("units", {}) as Dictionary).get(str(plan.get("unitId", "")), {})
		var cursor: Dictionary = state.get("cursor", {})
		var activity: Dictionary = state.get("groundActivity", {}) if state.get("groundActivity") is Dictionary else {}
		if side != "soviet" or str(cursor.get("phase", "")) != "movement" or plan.is_empty() \
				or unit_ids.size() != 1 or str(unit_ids[0]) != str(plan.get("unitId", "")) \
				or int(plan.get("turn", 0)) != int(cursor.get("turn", 0)) \
				or str(plan.get("target", "")) != hex or unit.is_empty() \
				or (state.get("moved", []) as Array).has(str(plan.get("unitId", ""))) \
				or (activity.get("airlifted", []) as Array).has(str(plan.get("unitId", ""))) \
				or not DropPlan.eligible_unit(unit, data):
			return Result.failure("airdrop_unit", "地面空投须为未移动的合格空降旅，且在本回合计划格")
	var occupancy := PhaseOccupancy.known(state)
	if occupancy.is_empty():
		return Result.failure("airdrop_occupancy", "本存档缺少阶段起点占位，须等到下一个可用阶段")
	var occupied: Dictionary = occupancy.get("occupied", {})
	var friendly: bool = (occupied.get(side, []) as Array).has(hex)
	var clear := false
	if terrain is Array:
		for kind: Variant in terrain:
			if str(kind) == "Open" or str(kind) == "Village":
				clear = true
				break
	for airbase: Dictionary in (state.get("airBases", []) as Array):
		if str(airbase.get("hex", "")) == hex:
			clear = true
			break
	return Result.success({"friendly": friendly, "clear": clear})


## 返回 choose-cargo 决策或 settled 结果；调用方负责把 choose-cargo 写回 airMission.step。
static func settle(state: Dictionary, side: String, target: Dictionary, drop: Dictionary,
		airlift: Dictionary, data: Dictionary, disposition := "") -> Dictionary:
	var temp := AirBases.normalize_base(target)
	if str(temp.get("kind", "")) != "hex":
		return Result.failure("airdrop_target", "空投目标须为地图格")
	var hex := str(temp.get("hex", ""))

	var active := 0.0
	var aborted := 0.0
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if str(piece.get("kind", "")) != "aircraft" \
				or not (airlift.get("carriers", []) as Array).has(str(piece.get("id", ""))) \
				or not AirBases.at_base(piece.get("location", {}), temp):
			continue
		var capacity := _capacity(airlift, piece, data)
		if piece.get("active") == true:
			active += capacity
		else:
			aborted += capacity
	var ground: Array = airlift.get("ground", []) if airlift.get("ground", []) is Array else []
	var ground_item: Dictionary = ground[0] if not ground.is_empty() else {}
	var total := int(ceil(active + aborted))
	var tokens := int(airlift.get("tokens", 0))
	var allocations: Array = []
	for choice: String in DISPOSITIONS:
		var cost := 0 if choice == "lose" else int(ground_item.get("tokens", 0))
		var drop_cost := cost if choice == "drop" else 0
		var abort_cost := cost if choice == "abort" else 0
		var drop_capacity := int(ceil(active)) - drop_cost
		var abort_capacity := int(ceil(aborted)) - abort_cost
		if drop_capacity < 0 or abort_capacity < 0 or cost > total or (ground.is_empty() and choice != "lose"):
			continue
		var attempts := mini(tokens, mini(int(floor(float(drop_capacity))),
			int(floor(float(total - cost)))))
		var saved := mini(tokens - attempts, mini(int(floor(float(abort_capacity))),
			int(floor(float(total - cost - attempts)))))
		allocations.append({"choice": choice, "attempts": attempts, "saved": saved})
	var keeping: Array = []
	for allocation: Dictionary in allocations:
		if str(allocation.get("choice", "")) != "lose":
			keeping.append(allocation)
	var options: Array = []
	for allocation: Dictionary in allocations:
		if str(allocation.get("choice", "")) != "lose":
			options.append(allocation)
			continue
		var dominated := false
		var amount := int(allocation.get("attempts", 0)) + int(allocation.get("saved", 0))
		for kept: Dictionary in keeping:
			if int(kept.get("attempts", 0)) + int(kept.get("saved", 0)) >= amount:
				dominated = true
				break
		if not dominated:
			options.append(allocation)
	if options.size() > 1 and disposition.is_empty():
		return Result.success({"kind": "choose-cargo", "options": options,
			"unitId": str(ground_item.get("id", ""))})
	var cargo: Dictionary = {}
	for option: Dictionary in options:
		if str(option.get("choice", "")) == disposition:
			cargo = option
			break
	if cargo.is_empty() and disposition.is_empty():
		cargo = options[0] if not options.is_empty() else {}
	if cargo.is_empty():
		return Result.failure("airdrop_disposition", "为空降单位与剩余补给选择一项可行处置")

	var enemy_combat := false
	for unit: Dictionary in (state.get("units", {}) as Dictionary).values():
		if str(unit.get("side", "")) != side and str(unit.get("hex", "")) == hex \
				and unit.get("combat") == true:
			enemy_combat = true
			break
	var enemy := Capture.capture_at(state, side, hex)
	var enemy_stores := _enemy_stores(enemy)
	var rng: Dictionary = state.get("rng", {})
	var rolls: Array = []
	var landed_id := ""
	if not ground_item.is_empty() and str(cargo.get("choice", "")) == "drop":
		var drawn := _roll(drop, side, rng)
		if not drawn.ok:
			return drawn
		rng = drawn.value.rng
		var result: Dictionary = drawn.value.roll
		var unit: Dictionary = (state.get("units", {}) as Dictionary).get(str(ground_item.get("id", "")), {})
		var landed: bool = result.get("success") == true and not enemy_combat \
			and (not enemy_stores or unit.get("attackCapable") == true)
		if landed:
			landed_id = str(ground_item.get("id", ""))
		result["unitId"] = str(ground_item.get("id", ""))
		result["landed"] = landed
		rolls.append(result)
	for index in int(cargo.get("attempts", 0)):
		var drawn := _roll(drop, side, rng)
		if not drawn.ok:
			return drawn
		rng = drawn.value.rng
		var result: Dictionary = drawn.value.roll
		result["landed"] = result.get("success") == true and not enemy_combat \
			and (not enemy_stores or not landed_id.is_empty())
		rolls.append(result)
	var landed_tokens := 0
	for result: Dictionary in rolls:
		if not result.has("unitId") and result.get("landed") == true:
			landed_tokens += 1
	var friendly_base := false
	for airbase: Dictionary in (state.get("airBases", []) as Array):
		if str(airbase.get("side", "")) == side and str(airbase.get("hex", "")) == hex:
			friendly_base = true
			break
	var abort_base: Dictionary = temp if friendly_base else airlift.get("source", {})
	var aborted_id := str(ground_item.get("id", "")) if str(cargo.get("choice", "")) == "abort" else ""
	var lost_ids: Array = []
	if not ground_item.is_empty() and landed_id.is_empty() and aborted_id.is_empty():
		lost_ids.append(str(ground_item.get("id", "")))
	var units_at_target: Array = []
	if not landed_id.is_empty():
		units_at_target.append(landed_id)
	if friendly_base and not aborted_id.is_empty():
		units_at_target.append(aborted_id)

	var next: Dictionary = state.duplicate(true)
	next["rng"] = rng
	var pieces: Array = []
	for piece: Dictionary in (state.get("pieces", []) as Array):
		var copy: Dictionary = piece.duplicate(true)
		if friendly_base and piece.get("active") == true \
				and AirBases.at_base(piece.get("location", {}), temp) \
				and _stay(airlift, str(piece.get("id", ""))):
			copy["active"] = false
		pieces.append(copy)
	next["pieces"] = pieces
	var unloaded := GroundAirlift.unload(next, side, hex, units_at_target, lost_ids, data)
	if not unloaded.ok:
		return unloaded
	var resolved: Dictionary = unloaded.value
	if not landed_id.is_empty():
		var moved: Array = (resolved.get("moved", []) as Array).duplicate()
		moved.append(landed_id)
		resolved["moved"] = moved
		resolved["dropTrace"] = {"unitId": landed_id, "turn": int(state.get("cursor", {}).get("turn", 0))}
		var units: Dictionary = (resolved.get("units", {}) as Dictionary).duplicate(true)
		var landed_unit: Dictionary = (units.get(landed_id, {}) as Dictionary).duplicate(true)
		landed_unit["outOfSupply"] = false
		units[landed_id] = landed_unit
		resolved["units"] = units
		if enemy_stores:
			var entered := Capture.resolve_entry(resolved, side, hex, [landed_id], data, false, [], "player")
			if not entered.ok:
				return entered
			resolved = entered.value
	var saved_tokens := int(cargo.get("saved", 0))
	var dumps: Dictionary = resolved.get("dumps", {})
	if saved_tokens > 0:
		dumps = _credit_dumps(resolved, side, abort_base, saved_tokens)
	if landed_tokens > 0:
		dumps = _credit_dumps(resolved, side, temp, landed_tokens)
	resolved["dumps"] = dumps
	if not ground_item.is_empty() and aborted_id.is_empty():
		resolved["dropPlan"] = null

	var report: Dictionary = drop.duplicate(true)
	var outcome := "lost"
	if not landed_id.is_empty():
		outcome = "landed"
	elif not aborted_id.is_empty():
		outcome = "aborted"
	var result_report := {"rolls": rolls, "landedTokens": landed_tokens,
		"abortedTokens": saved_tokens,
		"lostTokens": tokens - landed_tokens - saved_tokens}
	if not ground_item.is_empty():
		result_report["unit"] = {"id": str(ground_item.get("id", "")), "outcome": outcome}
	report["result"] = result_report
	return Result.success({"kind": "settled", "state": resolved, "drop": report})


static func _roll(drop: Dictionary, side: String, rng: Dictionary) -> Dictionary:
	var draw := Rng.roll_2d6(rng)
	if not draw.ok:
		return draw
	var faces: Array = draw.value.value.faces
	var threshold := 5 + (0 if drop.get("friendly") == true else 1) \
		+ (0 if drop.get("clear") == true else 1)
	var modifier := -1 if side == "soviet" else 0
	var total := int(faces[0]) + int(faces[1]) + modifier
	return Result.success({"rng": draw.value.rng,
		"roll": {"dice": [int(faces[0]), int(faces[1])], "threshold": threshold,
			"modifier": modifier, "total": total, "success": total >= threshold}})


static func _enemy_stores(enemy: Dictionary) -> bool:
	var dump: Variant = enemy.get("dump")
	if dump is Dictionary and int(dump.get("tokens", 0)) > 0:
		return true
	if enemy.get("airBase") == true:
		return true
	if not (enemy.get("aircraft", []) as Array).is_empty():
		return true
	if not (enemy.get("transports", []) as Array).is_empty():
		return true
	return enemy.get("hedgehog") != null


static func _mode(airlift: Dictionary, id: String) -> String:
	for entry: Dictionary in (airlift.get("flightModes", []) as Array):
		if str(entry.get("id", "")) == id:
			return str(entry.get("mode", ""))
	return "double-capacity" if (airlift.get("carriers", []) as Array).has(id) else "normal"


static func _capacity(airlift: Dictionary, piece: Dictionary, data: Dictionary) -> float:
	var limits := AirTransport.mode_limits(_mode(airlift, str(piece.get("id", ""))))
	if limits.is_empty():
		return 0.0
	return float(AirBases.profile_of(data, piece).get("transport", 0)) * float(limits.get("capacity", 0))


static func _stay(airlift: Dictionary, id: String) -> bool:
	var limits := AirTransport.mode_limits(_mode(airlift, id))
	return limits.get("stay") == true


static func _credit_dumps(state: Dictionary, side: String, base: Dictionary, tokens: int) -> Dictionary:
	if tokens <= 0:
		return state.get("dumps", {})
	if str(base.get("kind", "")) == "hex":
		return SupplyDumps.credit(state, side, str(base.get("hex", "")), tokens)
	var dumps: Dictionary = (state.get("dumps", {}) as Dictionary).duplicate(true)
	var id := "%s:air-box" % side
	var prior: Dictionary = dumps.get(id, {}) if dumps.get(id) is Dictionary else {}
	var restricted := SupplyDumps.unloaded_tokens(state, id, prior) + tokens
	var cursor: Dictionary = state.get("cursor", {})
	dumps[id] = {"side": side, "location": "off-map", "tokens": int(prior.get("tokens", 0)) + tokens,
		"unloaded": {"turn": int(cursor.get("turn", 0)), "phasing": str(cursor.get("phasing", "")),
			"phase": str(cursor.get("phase", "")), "tokens": restricted}}
	return dumps
