## TTW SR §1.7a/b 的重建与特殊补员，以及 OCS v4.3 §13.9-1 地面整编。
## 印刷步数、行动值、费用与资格取自双方手册 p.3 的重建表。
const Supply := preload("res://works/third-winter/rules/dnieper_supply.gd")
const Losses := preload("res://works/third-winter/rules/dnieper_combat_losses.gd")

const SPECIAL_CATEGORIES := ["artillery", "assault", "flak", "aa", "hq", "pontoon", "tiger"]


static func options(state: Dictionary, actor: String, data: Dictionary) -> Variant:
	if _gate_error(state, actor) != "":
		return null
	var window: Dictionary = _window(state)
	var units: Dictionary = _units(state)
	var counters := units.duplicate()
	for piece: Dictionary in state.get("opening", {}).get("pieces", []):
		if str(piece.get("kind", "")) == "aircraft":
			counters[str(piece.get("id", ""))] = piece
	var holdings := _holdings(state, actor)
	var award := _award(state)
	var spent := _spent(window)
	var candidates: Array = []
	var rejected: Array = []
	var special: Array = []
	var results := _special_list(state, actor, window)
	for index in range(results.size()):
		var category := str(results[index])
		special.append({"index": index, "category": category,
			"supported": SPECIAL_CATEGORIES.has(category), "candidates": []})
	var destination_cache := {}
	for raw_id: Variant in counters:
		var unit: Dictionary = counters[raw_id]
		if str(unit.get("side", "")) != actor or bool(unit.get("consolidated", false)):
			continue
		var profile := _profile(data, unit)
		if profile.is_empty():
			rejected.append({"counterId": str(raw_id), "reason": "missing-rebuild-profile"})
			continue
		var in_dead := _in_dead_pile(unit)
		var printed := int(profile.get("printedSteps", 1))
		var steps_before := 0 if in_dead else _steps_on_counter(unit, printed)
		if not in_dead and (steps_before >= printed or _counter_hex(unit) == ""):
			continue
		var payments := _payment_choices(profile, printed - steps_before, in_dead, holdings, award, spent)
		var destination_group := [profile.get("isAircraft", false), profile.get("nation", ""), profile.get("isAlert", false)]
		if in_dead and not destination_cache.has(destination_group):
			destination_cache[destination_group] = _destinations(state, actor, profile, data)
		var destinations: Array = destination_cache.get(destination_group, []) if in_dead else []
		for result: Dictionary in special:
			if bool(result.supported) and str(profile.get("special", "")) == str(result.category) \
					and (in_dead or result.category == "artillery") and (not in_dead or not destinations.is_empty()):
				result.candidates.append({"counterId": str(raw_id), "inDeadPile": in_dead,
					"destinations": destinations})
		if not bool(profile.get("rebuildable", false)) or bool(profile.get("isBreakdown", false)):
			rejected.append({"counterId": str(raw_id), "reason": str(profile.get("reason", "not-rebuildable"))})
			continue
		candidates.append({
			"counterId": str(raw_id),
			"inDeadPile": in_dead,
			"stepsBefore": steps_before,
			"printedSteps": printed,
			"points": _points(profile),
			"payments": payments,
			"destinations": destinations,
			"faceKey": str(profile.get("faceKey", "")),
		})
	return {
		"available": _available(state, actor, window),
		"rebuild": {"candidates": candidates, "rejected": rejected},
		"special": {"results": special},
		"consolidation": {"groups": _consolidation_groups(state, actor, data)},
		"hqRecovery": _hq_recovery_options(state, actor, data),
		"lastRebuild": state.get("lastRebuild", null),
		"lastSpecialRebuild": state.get("lastSpecialRebuild", null),
		"lastConsolidation": state.get("lastConsolidation", null),
	}


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var gate := _gate_error(state, actor)
	if gate != "":
		return _fail(gate, _message(gate))
	var kind := str(action.get("type", ""))
	match kind:
		"rebuild-campaign-unit":
			return _rebuild(state, actor, action, data)
		"apply-campaign-special-replacement":
			return _special(state, actor, action, data)
		"consolidate-campaign-units":
			return _consolidate(state, actor, action, data)
		"place-campaign-hq-recovery":
			return _place_hq_recovery(state, actor, action, data)
		_:
			return _fail("campaign_rebuild_unknown_action", "未知的重建/合并动作")


## TTW SR §2.3b E、§2.3c G、§2.3d 的 HQ 免费回收独立于补员点及特殊补员。
static func _hq_recovery_options(state: Dictionary, actor: String, data: Dictionary) -> Array:
	var options: Array = []
	if actor != "axis":
		return options
	var units := _units(state)
	for recovery: Dictionary in state.get("hqRecoveries", []):
		if recovery.get("result") != "free-rebuild" or int(state.get("turn", 1)) < int(recovery.availableTurn):
			continue
		var counter: Dictionary = units.get(str(recovery.id), {})
		if counter.get("side") != "axis" or counter.get("kind") != "hq" or not _in_dead_pile(counter):
			continue
		var destinations := {}
		var kind := str(recovery.kind)
		if kind in Losses.ARMY_GROUP_HQ_KINDS:
			var cities: Dictionary = data.get("view", {}).get("mapGraph", {}).get("cities", {})
			var control: Dictionary = state.get("opening", {}).get("hexControl", {})
			for hex: String in cities:
				if control.get(hex) == "axis" and cities[hex].get("level") in ["Minor City", "Major City"]:
					destinations[hex] = true
		elif kind in Losses.ARMY_HQ_KINDS or kind in Losses.CORPS_HQ_KINDS:
			for unit: Dictionary in units.values():
				var hex := str(unit.get("hex", ""))
				var hq_kind: Variant = unit.get("hqKind")
				if unit.get("side") != "axis" or hex == "" or _in_dead_pile(unit):
					continue
				if hq_kind in Losses.ARMY_HQ_KINDS or (kind in Losses.CORPS_HQ_KINDS and hq_kind in Losses.ARMY_GROUP_HQ_KINDS):
					destinations[hex] = true
		if not destinations.is_empty():
			options.append({"counterId": recovery.id, "destinations": destinations.keys()})
	return options


static func _place_hq_recovery(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var id := str(action.get("recoveryId", ""))
	var hex := str(action.get("hex", ""))
	for candidate: Dictionary in _hq_recovery_options(state, actor, data):
		if str(candidate.counterId) != id:
			continue
		if hex not in candidate.destinations:
			return _fail("campaign_hq_recovery_bad_destination", "该格不是此 HQ 的免费回收落点")
		# 01 的 HQ 均为一步，按满步战斗面回图。
		_restore_in_place(_units(state)[id], 1, 1, true, {"kind": "hex", "key": hex})
		var recoveries: Array = state.get("hqRecoveries", [])
		for index in range(recoveries.size()):
			if recoveries[index].id == id and recoveries[index].result == "free-rebuild":
				recoveries.remove_at(index)
				break
		return _ok(state)
	return _fail("campaign_hq_recovery_unavailable", "该 HQ 当前没有可执行的免费回收")


static func _rebuild(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var found := _find_counter(state, str(action.get("counterId", "")))
	if found.is_empty():
		return _fail("campaign_rebuild_counter_not_found", "找不到重建目标算子")
	var counter: Dictionary = found.value
	if str(counter.get("side", "")) != actor:
		return _fail("campaign_rebuild_not_your_unit", "不能重建对方算子")
	if bool(counter.get("consolidated", false)):
		return _fail("campaign_rebuild_unit_not_rebuildable", "合并掉的算子不能再重建")
	var profile := _profile(data, counter)
	if profile.is_empty():
		return _fail("campaign_rebuild_missing_profile", "该算子缺少重建成本档案")
	if bool(profile.get("isBreakdown", false)):
		return _fail("campaign_rebuild_breakdown_returns_to_pool", "拆分单位回池，不占重建点")
	if not bool(profile.get("rebuildable", false)):
		return _fail("campaign_rebuild_unit_not_rebuildable", "该单位按专规不可重建")
	var printed := int(profile.get("printedSteps", 1))
	var in_dead := _in_dead_pile(counter)
	var steps_before := 0 if in_dead else _steps_on_counter(counter, printed)
	var point := str(action.get("point", ""))
	if point == "sr":
		return _fail("campaign_rebuild_use_special_replacement", "特殊补员走 apply-campaign-special-replacement")
	var destination: Variant = action.get("destination")
	if not in_dead:
		if _counter_hex(counter) == "" or str(counter.get("rvgkBox", "")) != "":
			return _fail("campaign_rebuild_not_on_map", "只有死堆或图上缩编单位可以重建")
		if steps_before >= printed:
			return _fail("campaign_rebuild_not_reduced", "满编单位不需要重建")
		if destination is Dictionary and not (destination as Dictionary).is_empty():
			return _fail("campaign_rebuild_reduced_in_place", "图上缩编只在本格恢复，不能另选落点")
	var steps_to_restore := int(action.get("stepsToRestore", printed - steps_before))
	if in_dead:
		steps_to_restore = printed
	if steps_to_restore <= 0 or steps_before + steps_to_restore > printed:
		return _fail("campaign_rebuild_invalid_steps", "恢复步数不合法")
	var cost: Variant = profile.get("cost")
	if not (cost is Dictionary):
		return _fail("campaign_rebuild_cost_unavailable", "该单位没有可用的重建成本行")
	var costs: Dictionary = cost
	var spent := _spent(window_of(state))
	var holdings: Dictionary = _holdings(state, actor)
	var award: Dictionary = _award(state)
	var payment := _payment(point, costs, profile, steps_to_restore, action, holdings, award, spent, in_dead)
	if not payment.ok:
		return payment
	var after_steps := steps_before + steps_to_restore
	if in_dead:
		var dest_check := _check_destination(state, actor, profile, destination, data)
		if not dest_check.ok:
			return dest_check
		_restore_in_place(counter, after_steps, printed, true, dest_check.value)
	else:
		_restore_in_place(counter, after_steps, printed, false, {})
	_charge(spent, payment.value)
	window_of(state)["replacementSpent"] = spent
	state["lastRebuild"] = {"side": actor, "counterId": str(action.get("counterId", "")),
		"inDeadPile": in_dead, "stepsRestored": steps_to_restore, "point": point,
		"destination": (destination if destination is Dictionary else null)}
	return _ok(state)


static func _special(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var window := window_of(state)
	var results := _special_list(state, actor, window)
	var index := int(action.get("index", -1))
	if index < 0 or index >= results.size():
		return _fail("campaign_special_no_result", "没有这个特殊补员结果")
	var category := str(results[index])
	if not SPECIAL_CATEGORIES.has(category):
		return _fail("campaign_special_unsupported", "该特殊补员类别尚未支持")
	var found := _find_counter(state, str(action.get("counterId", "")))
	if found.is_empty():
		return _fail("campaign_rebuild_counter_not_found", "找不到特殊补员目标算子")
	var counter: Dictionary = found.value
	if str(counter.get("side", "")) != actor:
		return _fail("campaign_rebuild_not_your_unit", "不能重建对方算子")
	if bool(counter.get("consolidated", false)):
		return _fail("campaign_rebuild_unit_not_rebuildable", "整编移除的算子不能再重建")
	var profile := _profile(data, counter)
	if profile.is_empty():
		return _fail("campaign_rebuild_missing_profile", "该算子缺少重建成本档案")
	if str(profile.get("special", "")) != category:
		return _fail("campaign_special_wrong_category", "该单位不属于这个特殊补员类别")
	var printed := int(profile.get("printedSteps", 1))
	var in_dead := _in_dead_pile(counter)
	var steps_before := 0 if in_dead else _steps_on_counter(counter, printed)
	if not in_dead and (_counter_hex(counter) == "" or category != "artillery"):
		return _fail("campaign_rebuild_not_on_map", "只有炮兵特殊补员可恢复图上缩编单位")
	var destination: Variant = action.get("destination")
	var steps_after := printed
	if category == "artillery":
		steps_after = mini(printed, steps_before + 1)
		if not in_dead and steps_before >= printed:
			return _fail("campaign_rebuild_not_reduced", "该炮兵已满编")
	var dest_value: Variant = {}
	if in_dead:
		var dest_check := _check_destination(state, actor, profile, destination, data)
		if not dest_check.ok:
			return dest_check
		dest_value = dest_check.value
	elif destination is Dictionary and not (destination as Dictionary).is_empty():
		return _fail("campaign_rebuild_reduced_in_place", "图上缩编只在本格恢复，不能另选落点")
	_restore_in_place(counter, steps_after, printed, in_dead, dest_value)
	var current: Array = window.get("specialReplacements", [])
	if index < current.size():
		current.remove_at(index)
		window["specialReplacements"] = current
	else:
		state.replacementHoldings[actor].tiger = int(_holdings(state, actor).get("tiger", 0)) - 1
	state["lastSpecialRebuild"] = {"side": actor, "counterId": str(action.get("counterId", "")),
		"category": category, "inDeadPile": in_dead, "stepsRestored": steps_after - steps_before}
	return _ok(state)


static func _consolidate(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var keep_found := _find_counter(state, str(action.get("keepId", "")))
	var remove_found := _find_counter(state, str(action.get("removeId", "")))
	if keep_found.is_empty() or remove_found.is_empty():
		return _fail("campaign_consolidation_counter_not_found", "找不到合并单位")
	if str(action.get("keepId", "")) == str(action.get("removeId", "")):
		return _fail("campaign_consolidation_same_counter", "不能用自己合并")
	var keep: Dictionary = keep_found.value
	var discard: Dictionary = remove_found.value
	for counter: Dictionary in [keep, discard]:
		if str(counter.get("side", "")) != actor:
			return _fail("campaign_consolidation_not_your_unit", "不能合并对方算子")
		if str(counter.get("kind", "")) != "land":
			return _fail("campaign_consolidation_not_ground", "只有地面单位可以合并")
		if str(counter.get("rvgkBox", "")) != "":
			return _fail("campaign_consolidation_rvgk", "RVGK 盒内单位不能合并")
		if bool(counter.get("consolidated", false)) or _in_dead_pile(counter) \
				or _counter_hex(counter) == "":
			return _fail("campaign_consolidation_not_on_map", "只有图上单位可以合并")
		if bool(counter.get("disorganized", false)):
			return _fail("campaign_consolidation_disorganized", "DG 单位不能合并")
		var stocks := str(counter.get("internalStocks", ""))
		if stocks == "low" or stocks == "exhausted":
			return _fail("campaign_consolidation_internal_stocks", "部队储备低下或耗尽的单位不能合并")
	var keep_profile := _profile(data, keep)
	var remove_profile := _profile(data, discard)
	if keep_profile.is_empty() or remove_profile.is_empty():
		return _fail("campaign_consolidation_missing_profile", "合并单位缺少印刷面档案")
	var printed := int(keep_profile.get("printedSteps", 1))
	if printed < 2 or int(remove_profile.get("printedSteps", 1)) != printed:
		return _fail("campaign_consolidation_not_multi_step", "只有相同步数的多步单位可以合并")
	if str(keep.get("hex", "")) != str(discard.get("hex", "")):
		return _fail("campaign_consolidation_different_location", "必须同格才能合并")
	if str(keep_profile.get("faceKey", "")) == "" \
			or str(keep_profile.get("faceKey", "")) != str(remove_profile.get("faceKey", "")):
		return _fail("campaign_consolidation_face_mismatch", "两面印刷值不同的单位不能合并")
	var keep_steps := _steps_on_counter(keep, printed)
	var remove_steps := _steps_on_counter(discard, printed)
	if keep_steps <= 0 or remove_steps <= 0:
		return _fail("campaign_consolidation_invalid_steps", "合并单位步数不合法")
	var after := mini(printed, keep_steps + remove_steps)
	var overflow := keep_steps + remove_steps - after
	keep["currentRe"] = after
	keep["stepsLost"] = printed - after
	discard["consolidated"] = true
	discard["deadPile"] = false
	discard["hex"] = ""
	discard["currentRe"] = 0
	discard["stepsLost"] = printed
	state["lastConsolidation"] = {"side": actor, "keepId": str(action.get("keepId", "")),
		"removeId": str(action.get("removeId", "")), "stepsAfter": after, "overflowLost": overflow}
	return _ok(state)


static func _payment(point: String, costs: Dictionary, profile: Dictionary, steps: int, action: Dictionary,
		holdings: Dictionary, award: Dictionary, spent: Dictionary, in_dead_pile: bool) -> Dictionary:
	var per_step := bool(costs.get("perStep", false))
	var multiplier := steps if per_step else 1
	match point:
		"pax":
			var need := int(costs.get("pax", 0)) * multiplier
			if need <= 0:
				return _fail("campaign_rebuild_wrong_point", "该单位不能用 Pax 重建")
			if _available_pax(holdings, award, spent) < need:
				return _fail("campaign_rebuild_insufficient_points", "Pax 不足")
			return _ok({"point": "pax", "amount": need})
		"ally":
			var ally_need := int(costs.get("pax", 0)) * multiplier
			if ally_need <= 0:
				return _fail("campaign_rebuild_wrong_point", "该单位不能用盟军 Pax 重建")
			if not bool(profile.get("allyEligible", false)):
				return _fail("campaign_rebuild_ally_not_allowed", "只有罗/匈单位可用盟军补员")
			if _available_ally(holdings, award, spent) < ally_need:
				return _fail("campaign_rebuild_insufficient_points", "盟军 Pax 不足")
			return _ok({"point": "ally", "amount": ally_need})
		"air":
			if not bool(profile.get("isAircraft", false)) or int(costs.get("air", 0)) <= 0:
				return _fail("campaign_rebuild_wrong_point", "该单位不能用 Air 重建")
			var air_need := int(costs.get("air", 0)) * multiplier
			if _available_air(award, spent) < air_need:
				return _fail("campaign_rebuild_insufficient_points", "Air 不足")
			return _ok({"point": "air", "amount": air_need})
		"eq":
			if bool(profile.get("isGermanTiger", false)):
				return _fail("campaign_rebuild_eq_tiger", "Eq 不能重建德军虎式单位")
			if bool(profile.get("isAircraft", false)) or int(costs.get("eq", 0)) <= 0:
				return _fail("campaign_rebuild_wrong_point", "该单位不能用 Eq 重建")
			if not in_dead_pile:
				return _fail("campaign_rebuild_eq_dead_pile_only", "TTW 1.7a：Eq 只能从死堆重建")
			var eq_need := int(costs.get("eq", 0)) * multiplier
			var eq_ar := int(action.get("eqAr", -1))
			if eq_ar < int(profile.get("ar", 0)):
				return _fail("campaign_rebuild_eq_ar", "Eq 的 AR 低于该单位印刷 AR")
			var pool := _available_eq(award, spent)
			for index in range(eq_need):
				if not pool.has(eq_ar):
					return _fail("campaign_rebuild_insufficient_points", "Eq 点数不足")
				pool.erase(eq_ar)
			return _ok({"point": "eq", "amount": eq_need, "eqAr": eq_ar})
		_:
			return _fail("campaign_rebuild_unknown_point", "未知的重建点数类型")


static func _payment_choices(profile: Dictionary, missing_steps: int, in_dead: bool, holdings: Dictionary,
		award: Dictionary, spent: Dictionary) -> Array:
	var cost: Variant = profile.get("cost")
	if not cost is Dictionary:
		return []
	var choices: Array = []
	var first_steps := missing_steps if in_dead or bool(profile.get("isAircraft", false)) else 1
	for steps in range(first_steps, missing_steps + 1):
		for point: String in _points(profile):
			var ratings := [0] if point != "eq" else _available_eq(award, spent)
			for rating: int in ratings:
				var payment := _payment(point, cost, profile, steps, {"eqAr": rating}, holdings, award, spent, in_dead)
				if payment.ok:
					var choice: Dictionary = payment.value
					choice["stepsToRestore"] = steps
					if not choices.has(choice):
						choices.append(choice)
	return choices


static func _charge(spent: Dictionary, payment: Dictionary) -> void:
	match str(payment.get("point", "")):
		"pax":
			spent["pax"] = int(spent.get("pax", 0)) + int(payment.get("amount", 0))
		"ally":
			spent["ally"] = int(spent.get("ally", 0)) + int(payment.get("amount", 0))
		"air":
			spent["air"] = int(spent.get("air", 0)) + int(payment.get("amount", 0))
		"eq":
			var used: Array = spent.get("eq", [])
			for _index in range(int(payment.get("amount", 0))):
				used.append(int(payment.get("eqAr", 0)))
			spent["eq"] = used


static func _check_destination(state: Dictionary, actor: String, profile: Dictionary,
		destination: Variant, data: Dictionary) -> Dictionary:
	if not (destination is Dictionary) or str((destination as Dictionary).get("key", "")) == "":
		return _fail("campaign_rebuild_destination_required", "从死堆重建必须选择落点")
	var dest: Dictionary = destination
	var allowed := _destinations(state, actor, profile, data)
	for entry: Dictionary in allowed:
		if str(entry.get("kind", "")) == str(dest.get("kind", "")) \
				and str(entry.get("key", "")) == str(dest.get("key", "")):
			return _ok(dest)
	return _fail("campaign_rebuild_invalid_destination", "落点不在该单位的合法重建地点")


static func _destinations(state: Dictionary, actor: String, profile: Dictionary, data: Dictionary) -> Array:
	if bool(profile.get("isAircraft", false)):
		var bases: Array = []
		var opening: Dictionary = state.get("opening", {})
		var seen := {}
		for base: Dictionary in opening.get("airBases", []):
			var hex := str(base.get("hex", ""))
			if str(base.get("side", "")) == actor and hex != "" \
					and not bool(base.get("deadPile", false)) and not seen.has(hex):
				bases.append({"kind": "airbase", "key": hex})
				seen[hex] = true
		return bases
	if actor == "soviet":
		return [{"kind": "rvgk", "key": "RVGK-1"}, {"kind": "rvgk", "key": "RVGK-2"}]
	var result: Array = []
	var network: Variant = Supply.network_for(state, data, "axis")
	var units: Dictionary = _units(state)
	for raw_id: Variant in units:
		var hq: Dictionary = units[raw_id]
		if str(hq.get("side", "")) != "axis" or str(hq.get("kind", "")) != "hq":
			continue
		var hex := str(hq.get("hex", ""))
		if hex == "" or _in_dead_pile(hq):
			continue
		var kessel := bool((hq.get("headquarters", {}) as Dictionary).get("kessel", false)) \
			or str(hq.get("hqKind", "")) == "kessel"
		if kessel and not bool(profile.get("isAlert", false)):
			continue
		var hq_profile := _profile(data, hq)
		var hq_nation := str(hq_profile.get("nation", ""))
		var unit_nation := str(profile.get("nation", ""))
		# TTW 1.7a: any HQ "of the appropriate nationality" in trace supply.
		if hq_nation != "" and unit_nation != "" and hq_nation != unit_nation:
			continue
		if network is Object and network.has_method("has_trace"):
			var mobility := str(hq.get("traceDrawMobility", "leg"))
			if not bool(network.has_trace(hex, mobility)):
				continue
		var site := {"kind": ("kessel-hq" if kessel else "axis-hq"), "key": hex}
		if not result.has(site):
			result.append(site)
	return result


static func _consolidation_groups(state: Dictionary, actor: String, data: Dictionary) -> Array:
	var grouped: Dictionary = {}
	var units: Dictionary = _units(state)
	for raw_id: Variant in units:
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) != actor or str(unit.get("kind", "")) != "land" \
				or str(unit.get("rvgkBox", "")) != "":
			continue
		if bool(unit.get("consolidated", false)) or bool(unit.get("disorganized", false)) \
				or _in_dead_pile(unit) or str(unit.get("hex", "")) == "":
			continue
		var stocks := str(unit.get("internalStocks", ""))
		if stocks == "low" or stocks == "exhausted":
			continue
		var profile := _profile(data, unit)
		var printed := int(profile.get("printedSteps", 1))
		var steps := _steps_on_counter(unit, printed)
		var face_key := str(profile.get("faceKey", ""))
		if printed < 2 or steps <= 0 or steps > printed or face_key == "":
			continue
		var key := "%s|%s" % [face_key, str(unit.get("hex", ""))]
		if not grouped.has(key):
			grouped[key] = []
		grouped[key].append({"counterId": str(raw_id), "steps": steps, "printedSteps": printed})
	var groups: Array = []
	for key: Variant in grouped:
		var group: Array = grouped[key]
		if group.size() >= 2:
			groups.append(group)
	return groups


static func _restore_in_place(counter: Dictionary, steps_after: int, printed: int, from_dead: bool,
		destination: Dictionary) -> void:
	counter["stepsLost"] = printed - steps_after
	if counter.has("location"):
		counter["reduced"] = steps_after < printed
		if from_dead:
			counter["location"] = {"kind": "hex", "hex": str(destination.get("key", ""))}
			counter["active"] = true
		return
	counter["currentRe"] = steps_after
	if not from_dead:
		return
	counter.erase("deadPile")
	counter["mode"] = "combat"
	counter["disorganized"] = false
	counter["outOfSupply"] = false
	counter["fueled"] = false
	counter.erase("internalStocks")
	counter.erase("reserve")
	if str(destination.get("kind", "")) == "rvgk":
		counter["hex"] = ""
		counter["rvgkBox"] = str(destination.get("key", ""))
	else:
		counter["hex"] = str(destination.get("key", ""))
		counter.erase("rvgkBox")


static func _counter_hex(counter: Dictionary) -> String:
	if counter.has("location") and counter.get("location") is Dictionary:
		return str((counter.get("location") as Dictionary).get("hex", ""))
	return str(counter.get("hex", ""))


static func _find_counter(state: Dictionary, counter_id: String) -> Dictionary:
	var units: Dictionary = _units(state)
	if units.has(counter_id):
		return {"kind": "unit", "value": units[counter_id]}
	var opening: Dictionary = state.get("opening", {})
	for piece: Variant in opening.get("pieces", []):
		if piece is Dictionary and str((piece as Dictionary).get("id", "")) == counter_id:
			return {"kind": "piece", "value": piece}
	return {}


static func _in_dead_pile(counter: Dictionary) -> bool:
	if counter.has("location") and counter.get("location") is Dictionary:
		return str((counter.get("location") as Dictionary).get("kind", "")) == "dead-pile"
	if bool(counter.get("deadPile", false)):
		return true
	return str(counter.get("hex", "")) == "" and str(counter.get("rvgkBox", "")) == "" \
		and not bool(counter.get("consolidated", false))


static func _steps_on_counter(counter: Dictionary, printed: int) -> int:
	if counter.has("location"):
		return printed - int(counter.get("stepsLost", 0))
	return int(counter.get("currentRe", printed - int(counter.get("stepsLost", 0))))


static func _profile(data: Dictionary, counter: Dictionary) -> Dictionary:
	var view: Dictionary = data.get("view", {})
	var catalog: Dictionary = view.get("catalog", {})
	var definitions: Dictionary = catalog.get("rebuild", {})
	var definition := str(counter.get("definition", ""))
	var profile: Variant = definitions.get(definition)
	return profile if profile is Dictionary else {}


static func _points(profile: Dictionary) -> Array:
	var cost: Variant = profile.get("cost")
	if not (cost is Dictionary):
		return ["pax", "eq", "air", "ally"]
	var points: Array = []
	if int((cost as Dictionary).get("pax", 0)) > 0:
		points.append("pax")
		if bool(profile.get("allyEligible", false)):
			points.append("ally")
	if int((cost as Dictionary).get("eq", 0)) > 0 and not bool(profile.get("isGermanTiger", false)):
		points.append("eq")
	if int((cost as Dictionary).get("air", 0)) > 0:
		points.append("air")
	return points


static func _gate_error(state: Dictionary, actor: String) -> String:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phasing", "")) != actor:
		return "campaign_rebuild_not_your_phase"
	if str(cursor.get("phase", "")) != "reinforcement":
		return "campaign_rebuild_not_reinforcement"
	var reinforcement: Dictionary = state.get("reinforcement", {})
	if str(reinforcement.get("stage", "")) != "ordinary":
		return "campaign_rebuild_not_ordinary"
	var window: Variant = reinforcement.get("window", {})
	if not (window is Dictionary) \
			or str((window as Dictionary).get("segment", "")) != "rebuild-consolidate":
		return "campaign_rebuild_not_in_window"
	return ""


static func _window(state: Dictionary) -> Dictionary:
	var reinforcement: Dictionary = state.get("reinforcement", {})
	var window: Variant = reinforcement.get("window", {})
	if window is Dictionary:
		var value: Dictionary = window
		if str(value.get("segment", "")) != "rebuild-consolidate":
			return {}
		return value
	return {}


static func window_of(state: Dictionary) -> Dictionary:
	return _window(state)


static func remaining_points(state: Dictionary, actor: String) -> Dictionary:
	return _available(state, actor, _window(state))


static func _units(state: Dictionary) -> Dictionary:
	var opening: Dictionary = state.get("opening", {})
	var units: Variant = opening.get("units", {})
	return units if units is Dictionary else {}


static func _award(state: Dictionary) -> Dictionary:
	var award: Variant = _window(state).get("replacementAward", {})
	return award if award is Dictionary else {}


static func _special_list(state: Dictionary, actor: String, window: Dictionary) -> Array:
	var results: Variant = window.get("specialReplacements", [])
	var combined: Array = results.duplicate() if results is Array else []
	for _index in range(int(_holdings(state, actor).get("tiger", 0))):
		combined.append("tiger")
	return combined


## TTW SR §1.7b：只有死堆中没有虎式时，才能保留未用的虎式特殊补员。
static func remaining_tiger(state: Dictionary, actor: String, data: Dictionary) -> int:
	var amount := _special_list(state, actor, _window(state)).count("tiger")
	if amount <= 0:
		return 0
	for unit: Dictionary in _units(state).values():
		if str(unit.get("side", "")) == actor and _in_dead_pile(unit) \
				and str(_profile(data, unit).get("special", "")) == "tiger":
			return 0
	return amount


static func _holdings(state: Dictionary, actor: String) -> Dictionary:
	var holdings: Variant = state.get("replacementHoldings", {})
	if holdings is Dictionary:
		var side: Variant = (holdings as Dictionary).get(actor, {})
		if side is Dictionary:
			return side
	return {}


static func _spent(window: Dictionary) -> Dictionary:
	var spent: Variant = window.get("replacementSpent")
	if not (spent is Dictionary):
		return {"pax": 0, "air": 0, "eq": [], "ally": 0}
	return spent


static func _available(state: Dictionary, actor: String, window: Dictionary) -> Dictionary:
	var holdings := _holdings(state, actor)
	var award := _award(state)
	var spent: Variant = window.get("replacementSpent", {})
	var spent_value: Dictionary = spent if spent is Dictionary else {}
	return {
		"pax": _available_pax(holdings, award, spent_value),
		"ally": _available_ally(holdings, award, spent_value),
		"air": _available_air(award, spent_value),
		"eq": _available_eq(award, spent_value),
	}


static func _available_pax(holdings: Dictionary, award: Dictionary, spent: Dictionary) -> int:
	return int(holdings.get("pax", 0)) + int(award.get("pax", 0)) - int(spent.get("pax", 0))


static func _available_ally(holdings: Dictionary, award: Dictionary, spent: Dictionary) -> int:
	return int(holdings.get("ally", 0)) + int(award.get("ally", 0)) - int(spent.get("ally", 0))


static func _available_air(award: Dictionary, spent: Dictionary) -> int:
	return int(award.get("air", 0)) - int(spent.get("air", 0))


static func _available_eq(award: Dictionary, spent: Dictionary) -> Array:
	var pool: Array = []
	for value: Variant in award.get("eq", []):
		pool.append(int(value))
	for value: Variant in spent.get("eq", []):
		pool.erase(int(value))
	return pool


static func _ok(value: Variant) -> Dictionary:
	return {"ok": true, "value": value, "errorCode": "", "errorMessage": ""}


static func _fail(code: String, message: String) -> Dictionary:
	return {"ok": false, "value": {}, "errorCode": code, "errorMessage": message}


static func _message(code: String) -> String:
	match code:
		"campaign_rebuild_not_your_phase":
			return "不是该方的行动阶段"
		"campaign_rebuild_not_reinforcement":
			return "当前不在补员阶段"
		"campaign_rebuild_not_ordinary":
			return "当前不是普通补员环节"
		_:
			return "重建/合并窗口未打开"
