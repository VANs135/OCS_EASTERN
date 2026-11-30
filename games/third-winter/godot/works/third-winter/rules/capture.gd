extends RefCounted

## TTW Scorpion 进格夺取（src/match/scorpion-capture.ts）。
## 可夺取物：敌方补给堆、空军基地、停机飞机、非战斗运输队（含延补队）与敌方工事。
## 本轮范围：地面控制记录、补给堆掷骰、工事降级、机场易手/苏军拆跑道、运输队夺取窗口与夺取历史。
## 飞机位移、延补队崩溃位移与运输队结算按 TS 同序处理。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const ReinforcementBoard := preload("res://works/third-winter/rules/reinforcement_board.gd")
const Extender := preload("res://works/third-winter/rules/extender.gd")
const SeriesCapture := preload("res://scripts/rules/series/capture.gd")
const SpecialCombat := preload("res://scripts/rules/series/special_combat.gd")

## 运输队夺取表（packages/series/src/tables/capture.ts）；补给堆行在通规模块。
const CAPTURE_PERCENT := {
	"trucks": [0, 0, 25, 50, 50, 75],
	"wagons": [0, 0, 25, 50, 75, 100],
}


## capturedAmount：按类别与骰面取可夺取数量，沿用 TS 的 Math.round（正数半值进位）。
static func captured_amount(quantity: int, category: String, die: int) -> int:
	if category == "dump":
		return SeriesCapture.dump_taken(quantity, die)
	var percents: Array = CAPTURE_PERCENT.get(category, [])
	if die < 1 or die > percents.size():
		return 0
	return int(roundf(float(quantity) * float(percents[die - 1]) / 100.0))


## airBaseCaptureLoss：OCS 9.14f 的夺取表判定由通规模块给出。
static func air_base_capture_loss(die: int, active: bool, after_combat: bool) -> bool:
	return SpecialCombat.air_base_capture_loss(die, active, after_combat)


## scorpionCaptureAt：探测目标格内属于对方、可被夺取的对象。
static func capture_at(state: Dictionary, side: String, hex_id: String) -> Dictionary:
	var owner := _opponent(side)
	var dump: Variant = state.get("dumps", {}).get("%s:hex:%s" % [owner, hex_id])
	var hedgehog: Variant = state.get("hedgehogs", {}).get(hex_id)
	if not (hedgehog is Dictionary) or str(hedgehog.get("side", "")) != owner:
		hedgehog = null
	var transports: Array = []
	for id: String in state.get("units", {}):
		var unit: Dictionary = state.units[id]
		if unit.get("combat") == true or str(unit.get("side", "")) != owner:
			continue
		if str(unit.get("hex", "")) == hex_id:
			transports.append(id)
	var air_base := false
	var strip: Variant = null
	for base: Dictionary in state.get("airBases", []):
		if str(base.get("side", "")) == owner and str(base.get("hex", "")) == hex_id:
			air_base = true
			strip = base.get("strip")
			break
	var aircraft: Array = []
	for piece: Dictionary in state.get("pieces", []):
		var location: Dictionary = piece.get("location", {})
		if str(piece.get("kind", "")) != "aircraft" or str(piece.get("side", "")) != owner:
			continue
		if str(location.get("kind", "")) == "hex" and str(location.get("hex", "")) == hex_id:
			aircraft.append(piece)
	return {"owner": owner, "dump": dump, "transports": transports, "hedgehog": hedgehog,
		"airBase": air_base, "airBaseStrip": strip, "aircraft": aircraft}


## resolveScorpionEntry：进入格后记录控制、结算即时夺取物，必要时挂起位移待决。
## ids 为进入格的单位；route 为后续路线（自动位移排序用，本轮只透传给等待实现的部分）。
static func resolve_entry(state: Dictionary, side: String, hex_id: String, ids: Array, data: Dictionary,
		after_combat := false, route: Array = [], policy := "player") -> Dictionary:
	var next := record_control(state, side, hex_id, data)
	var objects := capture_at(next, side, hex_id)
	var dump: Variant = objects.dump
	var hedgehog: Variant = objects.hedgehog
	var transports: Array = objects.transports
	var aircraft: Array = objects.aircraft
	var has_dump: bool = dump != null and int(dump.get("tokens", 0)) > 0
	if not has_dump and not bool(objects.airBase) and aircraft.is_empty() and transports.is_empty() \
			and hedgehog == null:
		return Result.success(next)
	if next.get("capture") != null:
		return Result.failure("capture_pending", "须先结算上一次进格夺取")
	var captor := _assert_captor(next, side, ids)
	if not captor.ok:
		return captor
	var extender_ids: Array = []
	for id: String in transports:
		if next.get("units", {}).get(id, {}).get("extender") is Dictionary:
			extender_ids.append(id)
	var extender_plans: Array = Extender.displacements(next, str(objects.owner), extender_ids, data)
	var pending_extenders: Array = []
	var displaced_extenders := {}
	for plan: Dictionary in extender_plans:
		var destinations: Array = plan.get("destinations", [])
		if destinations.is_empty():
			# TS 9.14d：射程内没有补给落点时，在原格翻回运输队，随后按普通运输队夺取。
			next = Extender.flip_in_place(next, str(plan.get("id", "")), hex_id)
		else:
			pending_extenders.append(plan)
			displaced_extenders[str(plan.get("id", ""))] = true
	if not displaced_extenders.is_empty():
		transports = transports.filter(func(id): return not displaced_extenders.has(str(id)))
	if bool(objects.airBase) and not aircraft.is_empty():
		var range_error := _assert_air_ranges(aircraft, data)
		if not range_error.ok:
			return range_error
	var cursor := {"rng": next.get("rng", {})}
	var rolled: Variant = _roll_transports(next, transports, data, cursor)
	if rolled is Dictionary:
		return rolled
	var groups: Array = rolled
	var dumps: Dictionary = (next.get("dumps", {}) as Dictionary).duplicate(true)
	var dump_result: Variant = null
	var air_base_captured := false
	var special_objects: Array = []
	if has_dump:
		special_objects.append({"kind": "dump", "id": "dump:%s" % hex_id, "hex": hex_id,
			"owner": str(objects.owner), "spT": int(dump.get("tokens", 0))})
	if bool(objects.airBase):
		special_objects.append({"kind": "airBase", "id": "airBase:%s" % hex_id, "hex": hex_id,
			"owner": str(objects.owner)})
	if not special_objects.is_empty():
		var dice: Dictionary = {}
		if has_dump:
			var die: Variant = _roll(cursor)
			if die is Dictionary:
				return die
			dice["dump"] = int(die)
		var special: Dictionary = SpecialCombat.resolve_special_combat({
			"hex": hex_id,
			"enteringSide": side,
			"attackCapableUnitEnters": true,
			"phase": str(next.get("cursor", {}).get("phase", "")),
			"objects": special_objects,
			"dice": dice,
		})
		if not special.ok:
			return special
		for outcome: Dictionary in special.value.get("objects", []):
			var kind := str(outcome.get("kind", ""))
			if kind == "dump":
				var taken := int(outcome.get("capturedT", 0))
				var owner_key := "%s:hex:%s" % [str(objects.owner), hex_id]
				dumps.erase(owner_key)
				var captor_key := "%s:hex:%s" % [side, hex_id]
				var existing: Dictionary = dumps.get(captor_key, {})
				if taken > 0:
					dumps[captor_key] = {"side": side, "location": "on-map",
						"tokens": int(existing.get("tokens", 0)) + taken}
				dump_result = {"die": int(dice.get("dump", 0)), "taken": taken,
					"destroyed": int(outcome.get("destroyedT", 0))}
			elif kind == "airBase" and str(outcome.get("result", "")) == "captured":
				air_base_captured = true
	var air_bases: Array = (next.get("airBases", []) as Array).duplicate(true)
	var airstrip_removed: Variant = null
	for index: int in air_bases.size():
		if not air_base_captured:
			break
		var base: Dictionary = air_bases[index]
		if str(base.get("side", "")) != str(objects.owner) or str(base.get("hex", "")) != hex_id:
			continue
		# TTW 2.2h — 苏军占领轴心机场时收走跑道算子，而不是把基地翻面归己。
		if side == "soviet" and base.get("strip") != null:
			airstrip_removed = base.get("strip")
			air_bases.remove_at(index)
		else:
			var flipped: Dictionary = base.duplicate(true)
			flipped["side"] = side
			air_bases[index] = flipped
		break
	# 停机飞机：每枚掷夺取损失骰；跑道易手后按印刷航程位移，无处可去进死人堆。
	var displaced_aircraft: Array = []
	var aircraft_report: Array = []
	var pieces: Array = (next.get("pieces", []) as Array).duplicate(true)
	if air_base_captured and not aircraft.is_empty():
		var at_risk: Dictionary = {}
		for piece: Dictionary in aircraft:
			at_risk[str(piece.get("id", ""))] = true
		for index: int in pieces.size():
			var piece: Dictionary = pieces[index]
			var piece_id := str(piece.get("id", ""))
			if not at_risk.has(piece_id):
				continue
			var air_die: Variant = _roll(cursor)
			if air_die is Dictionary:
				return air_die
			var loss := air_base_capture_loss(int(air_die), piece.get("active") == true, after_combat)
			# 9.14f：幸存飞机一律变非激活；掷出损失的再减编一点。
			var moved_piece: Dictionary = piece.duplicate(true)
			moved_piece["active"] = false
			moved_piece["reduced"] = piece.get("reduced", false) == true or loss
			var reduced: bool = moved_piece.reduced == true
			var destinations: Array = []
			if not (loss and piece.get("reduced") == true):
				destinations = air_destinations(piece, reduced, hex_id, air_bases, data)
			aircraft_report.append({"id": piece_id, "die": int(air_die), "loss": loss,
				"eliminated": destinations.is_empty()})
			if destinations.is_empty():
				moved_piece["location"] = {"kind": "dead-pile"}
			else:
				displaced_aircraft.append({"id": piece_id, "destinations": destinations})
			pieces[index] = moved_piece
	var hedgehogs: Dictionary = (next.get("hedgehogs", {}) as Dictionary).duplicate(true)
	var hedgehog_after: Variant = null
	if hedgehog is Dictionary:
		# OCS 9.14e 夺取工事；TTW 1.1b 再叠加夺取立减一级，不打夺取骰。
		var after_level := SpecialCombat.hedgehog_level_after_capture(
			int(hedgehog.get("level", 0)), hedgehog.get("permanent") == true)
		hedgehog_after = {"side": side, "level": after_level} if after_level > 0 else null
		hedgehogs[hex_id] = hedgehog_after
	var capture: Variant = null
	if not displaced_aircraft.is_empty() or not groups.is_empty() or not pending_extenders.is_empty():
		capture = {"hex": hex_id, "captor": side, "owner": str(objects.owner),
			"aircraft": displaced_aircraft, "transports": groups}
		if not pending_extenders.is_empty():
			capture["extenders"] = pending_extenders
	var history: Array = (next.get("captureHistory", []) as Array).duplicate(true)
	var report := {"hex": hex_id, "captor": side, "aircraft": aircraft_report, "transports": groups}
	if not extender_plans.is_empty():
		report["extenders"] = extender_plans
	if dump_result != null:
		report["dump"] = dump_result
	if hedgehog is Dictionary:
		report["hedgehog"] = {"before": hedgehog, "after": hedgehog_after}
	if airstrip_removed != null:
		report["airstripRemoved"] = airstrip_removed
	history.append(report)
	var settled: Dictionary = next.duplicate(true)
	settled["rng"] = cursor.rng
	settled["dumps"] = dumps
	settled["airBases"] = air_bases
	settled["pieces"] = pieces
	settled["hedgehogs"] = hedgehogs
	settled["capture"] = capture
	settled["captureHistory"] = history
	# 夺取本身是必然发生的：控制、补给堆、机场、工事在进格时就已改属，窗口只用来安排位移。
	# policy 三态：player（默认）只在真有位移选择时挂窗口；manual 一律挂窗口（TS 手动夹具口径）；
	# auto 一律按 automatic_order 结清（AI/夹具）。
	if capture != null:
		var mode := str(policy)
		var has_choice := needs_choice(capture)
		if mode == "auto" or (mode == "player" and not has_choice):
			var order := automatic_order(capture, settled, data, route)
			if order.has("error"):
				if mode == "auto":
					return Result.failure(str(order.get("error", "")), str(order.get("message", "")))
			else:
				var automatic: Dictionary = settle(settled, str(objects.owner), order, data)
				if not automatic.ok:
					return automatic
				return Result.success(automatic.value)
	return Result.success(settled)


## 窗口里是否真的有需要玩家拿主意的位移：多落点飞机、运输队分配、延补队崩塌。
static func needs_choice(capture: Dictionary) -> bool:
	if not (capture.get("transports", []) as Array).is_empty():
		return true
	if not (capture.get("extenders", []) as Array).is_empty():
		return true
	for entry: Dictionary in capture.get("aircraft", []):
		if (entry.get("destinations", []) as Array).size() > 1:
			return true
	return false


## automaticScorpionCaptureOrder：默认策略下由原属方自动排序位移——先避开危险，
## 再取距离近的，最后按 id 字典序。危险 = 2×（夺取方战斗算子所在格）+ 1×（还在路线上的格）。
static func automatic_order(capture: Dictionary, state: Dictionary, data: Dictionary,
		route: Array = []) -> Dictionary:
	var captor := str(capture.get("captor", ""))
	var blocked: Dictionary = {}
	for id: String in state.get("units", {}):
		var unit: Dictionary = state.units[id]
		if str(unit.get("side", "")) == captor and unit.get("combat") == true:
			blocked[str(unit.get("hex", ""))] = true
	var route_hexes: Dictionary = {}
	for at: Variant in route:
		route_hexes[str(at)] = true
	var from := str(capture.get("hex", ""))
	var aircraft: Array = []
	for entry: Dictionary in capture.get("aircraft", []):
		var bases: Array = []
		var off_map := false
		for target: Dictionary in entry.get("destinations", []):
			if str(target.get("kind", "")) == "hex":
				bases.append(str(target.get("hex", "")))
			else:
				off_map = true
		var pick := _nearest_base(bases, from, blocked, route_hexes)
		var destination: Variant = null
		if pick != "":
			destination = {"kind": "hex", "hex": pick}
		elif off_map:
			destination = {"kind": "off-map-air"}
		else:
			var first: Array = entry.get("destinations", [])
			destination = first[0] if not first.is_empty() else null
		if destination == null:
			return {"error": "capture_settle_aircraft", "message": "飞机没有可用的位移落点"}
		aircraft.append({"id": str(entry.get("id", "")), "destination": destination})
	var all_hexes: Array = (data.get("view", {}).get("mapGraph", {}).get("neighbors", {}) as Dictionary).keys()
	var transports: Array = []
	for group: Dictionary in capture.get("transports", []):
		var kind := str(group.get("kind", ""))
		var candidates: Array = []
		for at: Variant in all_hexes:
			if can_displace(data, kind, from, str(at)):
				candidates.append(str(at))
		var destination := _nearest_base(candidates, from, blocked, route_hexes)
		var points := int(group.get("points", 0))
		var tokens := int(group.get("tokens", 0))
		var members: Array = (group.get("members", []) as Array).duplicate(true)
		members.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return str(a.get("id", "")) < str(b.get("id", "")))
		for member: Dictionary in members:
			var member_points := int(member.get("points", 0))
			var member_tokens := int(member.get("tokens", 0))
			var taken_points := mini(points, member_points)
			var taken_tokens := mini(tokens, member_tokens)
			points -= taken_points
			tokens -= taken_tokens
			var choice := {"id": str(member.get("id", "")), "takenPoints": taken_points,
				"takenTokens": taken_tokens}
			if taken_points < member_points or taken_tokens < member_tokens:
				if destination == "":
					return {"error": "capture_settle_displacement",
						"message": "剩余运输队找不到射程内的位移格"}
				choice["displacedTo"] = destination
			transports.append(choice)
	var extenders: Array = []
	for entry: Dictionary in capture.get("extenders", []):
		var destinations: Array = entry.get("destinations", [])
		var destination := _nearest_base(destinations, from, blocked, route_hexes)
		if destination == "":
			return {"error": "capture_settle_extender", "message": "延补队没有可用的崩溃落点"}
		extenders.append({"id": str(entry.get("id", "")), "destination": destination})
	return {"aircraft": aircraft, "transports": transports, "extenders": extenders}


## 自动排序用的最近格：危险低优先、距离近次之、id 字典序兜底。
static func _nearest_base(candidates: Array, from: String, blocked: Dictionary,
		route_hexes: Dictionary) -> String:
	var best := ""
	var best_danger := 99
	var best_distance := 999999
	for at: String in candidates:
		var danger := (2 if blocked.has(at) else 0) + (1 if route_hexes.has(at) else 0)
		var distance := ReinforcementBoard.hex_distance(from, at)
		if danger > best_danger:
			continue
		if danger == best_danger and (distance > best_distance or (distance == best_distance and at >= best)):
			continue
		best = at
		best_danger = danger
		best_distance = distance
	return best


## recordScorpionGroundControl：进入有控制规则的格时记下控制方（只增不减，换手直接改写）。
static func record_control(state: Dictionary, side: String, hex_id: String, data: Dictionary) -> Dictionary:
	var sites: Array = data.get("deployment", {}).get("controlSites", [])
	if not sites.has(hex_id):
		return state
	var control: Dictionary = state.get("railControl", {})
	if str(control.get(hex_id, "")) == side:
		return state
	var next: Dictionary = state.duplicate(true)
	var next_control: Dictionary = control.duplicate(true)
	next_control[hex_id] = side
	next["railControl"] = next_control
	return next


## settleScorpionCapture：原属方为每个受影响运输队给出「夺取/留下」配属与剩余位移格。
## 本轮实现运输队配属与整队位移；飞机与 Extender 位移仍显式拒绝，不猜数值。
static func settle(state: Dictionary, side: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var capture: Variant = state.get("capture")
	if capture == null:
		return Result.failure("capture_missing", "当前没有待决的进格夺取")
	if str(capture.get("owner", "")) != side:
		return Result.failure("capture_settle_owner", "须由原属方选择位移与配属")
	var aircraft: Array = capture.get("aircraft", [])
	var chosen_aircraft: Array = action.get("aircraft", [])
	if chosen_aircraft.size() != aircraft.size():
		return Result.failure("capture_settle_aircraft", "须为每枚存活飞机各选一个合法落点")
	for entry: Dictionary in chosen_aircraft:
		var entry_id := str(entry.get("id", ""))
		var destination: Variant = entry.get("destination")
		if not (destination is Dictionary):
			return Result.failure("capture_settle_aircraft", "飞机落点须为 {kind, hex} 形状")
		var allowed: Array = []
		for pending_entry: Dictionary in aircraft:
			if str(pending_entry.get("id", "")) == entry_id:
				allowed = pending_entry.get("destinations", [])
				break
		if not _destination_allowed(allowed, destination):
			return Result.failure("capture_settle_aircraft", "飞机落点须在印刷航程内的本方基地")
	var extenders: Array = capture.get("extenders", [])
	var extender_choices: Array = action.get("extenders", [])
	var selected_extenders := {}
	for choice: Dictionary in extender_choices:
		var choice_id := str(choice.get("id", ""))
		if selected_extenders.has(choice_id):
			return Result.failure("capture_settle_extender", "同一延补队不能重复选择崩溃落点")
		var allowed: Array = []
		for pending_entry: Dictionary in extenders:
			if str(pending_entry.get("id", "")) == choice_id:
				allowed = pending_entry.get("destinations", [])
				break
		if not allowed.has(_hex_id(str(choice.get("destination", "")))):
			return Result.failure("capture_settle_extender", "延补队崩溃落点须在射程内且有补给")
		selected_extenders[choice_id] = _hex_id(str(choice.get("destination", "")))
	if extender_choices.size() != extenders.size() or selected_extenders.size() != extenders.size():
		return Result.failure("capture_settle_extender", "须为每枚溃散延补队各选一个合法落点")
	var groups: Array = capture.get("transports", [])
	var choices: Array = action.get("transports", [])
	var count := 0
	for group: Dictionary in groups:
		count += (group.get("members", []) as Array).size()
	var selected: Dictionary = {}
	for choice: Dictionary in choices:
		var id := str(choice.get("id", ""))
		if selected.has(id):
			return Result.failure("capture_settle_choice", "同一运输队不能重复分配")
		selected[id] = choice
	if choices.size() != count or selected.size() != count:
		return Result.failure("capture_settle_choice", "须为每个受影响运输队各给一份分配")
	var units: Dictionary = state.get("units", {}).duplicate(true)
	var dumps: Dictionary = state.get("dumps", {}).duplicate(true)
	var moved: Array = (state.get("moved", []) as Array).duplicate()
	var captor := str(capture.get("captor", ""))
	var owner := str(capture.get("owner", ""))
	var hex_id := str(capture.get("hex", ""))
	var history_length := (state.get("captureHistory", []) as Array).size()
	var phase := str(state.get("cursor", {}).get("phase", ""))
	var pending := {"units": units, "dumps": dumps, "moved": moved}
	for group: Dictionary in groups:
		var kind := str(group.get("kind", ""))
		var total_points := 0
		var total_tokens := 0
		for member: Dictionary in group.get("members", []):
			var member_id := str(member.get("id", ""))
			var choice: Variant = selected.get(member_id)
			if not (choice is Dictionary) or not _safe_amount(choice.get("takenPoints")) \
					or not _safe_amount(choice.get("takenTokens")):
				return Result.failure("capture_settle_choice", "夺取数量须为非负整数")
			var taken_points := int(choice.takenPoints)
			var taken_tokens := int(choice.takenTokens)
			if taken_points > int(member.get("points", 0)) or taken_tokens > int(member.get("tokens", 0)) \
					or taken_points < 0 or taken_tokens < 0:
				return Result.failure("capture_settle_choice", "夺取数量超出该运输队的点数或载货")
			total_points += taken_points
			total_tokens += taken_tokens
			var left := int(member.get("points", 0)) - taken_points
			var remaining_cargo := int(member.get("tokens", 0)) - taken_tokens
			var at := str(choice.get("displacedTo", ""))
			if (left > 0 or remaining_cargo > 0) \
					and (at == "" or not can_displace(data, kind, hex_id, at)):
				return Result.failure("capture_settle_displacement",
					"剩余运输队与载货须落在射程内的空位移格")
			var source: Dictionary = (units.get(member_id, {}) as Dictionary).duplicate(true)
			if source.is_empty():
				return Result.failure("capture_settle_choice", "受影响的运输队不在盘面上")
			units.erase(member_id)
			var placed := _place_capacity(pending, data, source, member, kind, captor, captor, owner, hex_id,
				taken_points, taken_tokens, history_length, phase)
			if not placed.ok:
				return placed
			if left > 0 or remaining_cargo > 0:
				placed = _place_capacity(pending, data, source, member, kind, owner, captor, owner, at,
					left, remaining_cargo, history_length, phase)
				if not placed.ok:
					return placed
		if total_points != int(group.get("points", 0)) or total_tokens != int(group.get("tokens", 0)):
			return Result.failure("capture_settle_choice", "须按夺取骰的总点数与总载货如数分配")
	var settled: Dictionary = state.duplicate(true)
	settled["units"] = pending.units
	settled["dumps"] = pending.dumps
	settled["moved"] = pending.moved
	settled["capture"] = null
	for choice_id: String in selected_extenders:
		settled = Extender.flip_in_place(settled, choice_id, str(selected_extenders[choice_id]))
	if not aircraft.is_empty():
		var pieces: Array = (settled.get("pieces", []) as Array).duplicate(true)
		var chosen: Dictionary = {}
		for entry: Dictionary in chosen_aircraft:
			chosen[str(entry.get("id", ""))] = entry.get("destination")
		for index: int in pieces.size():
			var piece: Dictionary = pieces[index]
			var location: Variant = chosen.get(str(piece.get("id", "")))
			if location == null:
				continue
			var displaced: Dictionary = piece.duplicate(true)
			displaced["location"] = location
			displaced["active"] = false
			pieces[index] = displaced
		settled["pieces"] = pieces
	var history: Array = settled.get("captureHistory", [])
	if history.size() > 0:
		var latest: Dictionary = (history[history.size() - 1] as Dictionary).duplicate(true)
		if not choices.is_empty():
			latest["transportAllocation"] = choices
		if not chosen_aircraft.is_empty():
			latest["displacedAircraft"] = chosen_aircraft
		if not extenders.is_empty():
			var displaced: Array = []
			for entry: Dictionary in extenders:
				var record: Dictionary = entry.duplicate(true)
				record["displacedTo"] = selected_extenders.get(str(entry.get("id", "")), "")
				displaced.append(record)
			latest["extenders"] = displaced
		history[history.size() - 1] = latest
		settled["captureHistory"] = history
	return Result.success(settled)


## canDisplaceScorpionTransport：卡车 10 格、车队 5 格以内，且不是本格。
static func can_displace(data: Dictionary, kind: String, from_hex: String, at: String) -> bool:
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	if not (graph.get("neighbors", {}) as Dictionary).has(at) or at == from_hex:
		return false
	var limit := 10 if kind == "trucks" else 5
	return ReinforcementBoard.hex_distance(from_hex, at) <= limit


# ── 内部实现 ──────────────────────────────────────────────────────────────


## placeCapacity：原属方整队留下时直接把算子 relocate；否则按 nation/kind 别名发一列新算子，
## 装不下的载货落成补给堆（settleScorpionTransports 口径）。
static func _place_capacity(pending: Dictionary, data: Dictionary, source: Dictionary, member: Dictionary,
		kind: String, side: String, captor: String, owner: String, at: String, points: int, tokens: int,
		history_length: int, phase: String) -> Dictionary:
	var cargo := tokens
	if points == int(member.get("points", 0)) and side == owner:
		var kept: Dictionary = source.duplicate(true)
		kept["hex"] = at
		kept.erase("reserve")
		kept["transportCargoTokens"] = mini(cargo, points * 4)
		cargo -= mini(cargo, points * 4)
		pending.units[str(member.get("id", ""))] = kept
	else:
		var alias := ("Ge " if side == "axis" else "Sov ") + ("Truck" if kind == "trucks" else "Wagon")
		var template: Variant = data.get("view", {}).get("catalog", {}).get("capturedTransports", {}).get(alias)
		if points > 0 and not (template is Dictionary):
			return Result.failure("capture_transport_counter",
				"缺少夺得的 %s 一点算子资料" % alias)
		for copy: int in range(1, points + 1):
			var id := "captured:%d:%s:%d:%s" % [history_length, side, copy, str(member.get("id", ""))]
			var unit: Dictionary = (template as Dictionary).duplicate(true)
			unit["hex"] = at
			unit["transportCargoTokens"] = mini(cargo, 4)
			cargo -= mini(cargo, 4)
			pending.units[id] = unit
			if side == captor and phase != "movement":
				pending.moved.append(id)
	if cargo > 0:
		var key := "%s:hex:%s" % [side, at]
		var dump: Dictionary = (pending.dumps.get(key, {}) as Dictionary).duplicate(true)
		dump["side"] = side
		dump["location"] = "on-map"
		dump["tokens"] = int(dump.get("tokens", 0)) + cargo
		pending.dumps[key] = dump
	return Result.success(true)


static func _safe_amount(value: Variant) -> bool:
	# TS 用 Number.isSafeInteger：缺键、null、负数与小数都算非法。
	if value == null:
		return false
	if value is int:
		return int(value) >= 0
	if value is float:
		return float(value) == floorf(float(value)) and float(value) >= 0.0
	return false


## printedAirRange：减编用 move 面，否则用 combat 面；缺数值就明确失败而不是编造航程。
static func _assert_air_ranges(aircraft: Array, data: Dictionary) -> Dictionary:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	for piece: Dictionary in aircraft:
		var definition := str(piece.get("definition", ""))
		var defn: Dictionary = definitions.get(definition, {})
		var printed: Variant = defn.get("rangeMove") if piece.get("reduced") == true else defn.get("range")
		if not (printed is int or printed is float) or float(printed) <= 0.0:
			return Result.failure("capture_aircraft_range", "缺少该机型的印刷航程：%s" % definition)
	return Result.success(true)


## airDestinations：跑道易手后本方基地中航程 2 倍以内（按六角距离）的格，外加场外机场盒。
static func air_destinations(piece: Dictionary, reduced: bool, from_hex: String, air_bases: Array,
		data: Dictionary) -> Array:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var defn: Dictionary = definitions.get(str(piece.get("definition", "")), {})
	var printed: float = float(defn.get("rangeMove") if reduced else defn.get("range"))
	var hexes: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var destinations: Array = []
	for base: Dictionary in air_bases:
		var base_hex := str(base.get("hex", ""))
		if str(base.get("side", "")) != str(piece.get("side", "")) or base_hex == from_hex:
			continue
		if not hexes.has(base_hex):
			continue
		var distance := float(ReinforcementBoard.hex_distance(from_hex, base_hex))
		if SpecialCombat.aircraft_can_displace_to({"distance": distance, "printedRange": printed,
				"friendlyBase": str(base.get("side", "")) == str(piece.get("side", "")),
				"sameHex": base_hex == from_hex}):
			destinations.append({"kind": "hex", "hex": base_hex})
	destinations.append({"kind": "off-map-air"})
	return destinations


static func _destination_allowed(allowed: Array, destination: Dictionary) -> bool:
	for entry: Dictionary in allowed:
		if str(entry.get("kind", "")) != str(destination.get("kind", "")):
			continue
		if str(entry.get("kind", "")) == "off-map-air" or str(entry.get("hex", "")) == str(destination.get("hex", "")):
			return true
	return false


## 与 scorpionHexId 同形：s1.1 → s1.01，其它文本原样返回。
static func _hex_id(source: String) -> String:
	var match := RegEx.create_from_string("^s(\\d+)\\.(\\d{1,2})$").search(source)
	if match == null:
		return source
	return "s%s.%s" % [match.get_string(1), match.get_string(2).pad_zeros(2)]


static func _opponent(side: String) -> String:
	return "soviet" if side == "axis" else "axis"


## assertScorpionCaptor：格内有敌方物资/机场/工事时，须有一枚可进攻且非预备的进入单位。
static func _assert_captor(state: Dictionary, side: String, ids: Array) -> Dictionary:
	for id: Variant in ids:
		var unit: Dictionary = state.get("units", {}).get(str(id), {})
		if unit.is_empty() or str(unit.get("side", "")) != side:
			continue
		if unit.get("attackCapable") == true and unit.get("reserve") == null:
			return Result.success(true)
	return Result.failure("capture_attack_capable",
		"进入有敌方物资、机场或工事的格需要一枚可进攻的单位")


## rollScorpionTransportCapture：按卡车/车队分类各掷一枚夺取骰，返回分组窗口。
static func _roll_transports(state: Dictionary, ids: Array, data: Dictionary, cursor: Dictionary) -> Variant:
	var groups: Array = []
	if ids.is_empty():
		return groups
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var members := {"trucks": [], "wagons": []}
	for id: String in ids:
		var unit: Dictionary = state.get("units", {}).get(id, {})
		var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
		var capacity := int(definition.get("transport", 0))
		if capacity <= 0:
			return Result.failure("capture_transport_capacity",
				"运输队缺少印刷运力：%s" % str(unit.get("definition", "")))
		var kind := "trucks" if int(unit.get("allowance", 0)) > 10 else "wagons"
		var cargo := int(unit.get("transportCargoTokens", 4 if str(unit.get("organicTruck", "")) == "full" else 0))
		members[kind].append({"id": id, "points": capacity, "tokens": cargo})
	for kind: String in ["trucks", "wagons"]:
		var rows: Array = members[kind]
		if rows.is_empty():
			continue
		var die: Variant = _roll(cursor)
		if die is Dictionary:
			return die
		var points := 0
		var tokens := 0
		for row: Dictionary in rows:
			points += int(row.points)
			tokens += int(row.tokens)
		groups.append({"kind": kind, "die": int(die), "members": rows,
			"points": captured_amount(points, kind, int(die)),
			"tokens": captured_amount(tokens, kind, int(die))})
	return groups


static func _roll(cursor: Dictionary) -> Variant:
	var draw: Dictionary = Rng.roll_die(cursor.get("rng", {}))
	if not draw.get("ok", false):
		return draw
	cursor["rng"] = draw.value.rng
	return int(draw.value.value)
