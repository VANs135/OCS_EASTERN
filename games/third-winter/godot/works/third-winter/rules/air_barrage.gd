extends RefCounted

## 08 空中炮击（src/match/scorpion-air-barrage.ts）：对地单位、机场与破路三条路径。
## 对地单位交给 `Barrage.apply` 结算；机场炮击与破路在 Flak/返航前直接落设施表，
## 与 `settleScorpionAirfieldBarrage` / `settleScorpionTrainbusting` 同序。
## 反坦克（tank-buster）按 TTW 2.2f(D) 过滤炮击点、掷骰修正与损失候选。

const Result := preload("res://scripts/core/result.gd")
const Barrage := preload("res://works/third-winter/rules/barrage.gd")
const Reroll := preload("res://works/third-winter/rules/reroll.gd")
const Hedgehogs := preload("res://works/third-winter/rules/hedgehogs.gd")
const Stacking := preload("res://works/third-winter/rules/stacking.gd")
const AirBases := preload("res://works/third-winter/rules/air_bases.gd")

const TARGET_KINDS := ["units", "air-base", "trainbusting"]


## `prepareScorpionAirBarrage`：目标资格、观察者守卫、齐射点与工事等级。
static func prepare(state: Dictionary, actor: String, defender: String, target: String, target_kind: String,
		hip_shoot: bool, profiles: Array, data: Dictionary) -> Dictionary:
	if not TARGET_KINDS.has(target_kind):
		return Result.failure("air_barrage_target", "空中炮击目标类型无效")
	if not Barrage.map_has_hex(data, target):
		return Result.failure("air_barrage_target", "选择地图内的空中炮击目标")
	var target_exists := false
	if target_kind == "units":
		target_exists = Barrage.target_units(state, defender, target).size() > 0
	elif target_kind == "air-base":
		for base: Dictionary in (state.get("airBases", []) as Array):
			if str(base.get("side", "")) == defender and str(base.get("hex", "")) == target:
				target_exists = true
				break
	else:
		target_exists = true
	if not target_exists:
		return Result.failure("air_barrage_target", "选择合法的空中炮击目标")
	var table: Dictionary = Barrage.table_for(data) if target_kind == "units" \
		else Barrage.facility_table_for(data)
	if table.is_empty():
		return Result.failure("air_barrage_table", "缺少 OCS v4.3 设施炮击表" if target_kind != "units" \
			else "缺少 OCS v4.3 炮击表")
	if hip_shoot and (profiles.size() != 1 or profiles[0].get("hipShoot") != true):
		return Result.failure("air_barrage_hip", "贴地射击须由单架轴心 Ju.87 或 Hs.129 执行")
	var tank_buster := false
	for profile: Dictionary in profiles:
		if profile.get("tankBuster") == true:
			tank_buster = true
	if tank_buster and target_kind != "units":
		return Result.failure("air_barrage_tank", "反坦克空袭只能炮击地面单位")
	var barrage_point := false
	for profile: Dictionary in profiles:
		var value := int(profile.get("bombing", 0))
		if value >= 1 and (not tank_buster or profile.get("tankBuster") == true):
			barrage_point = true
	if not barrage_point:
		return Result.failure("air_barrage_strength", "空中炮击至少要有一个轰炸点")
	if (hip_shoot or tank_buster) and not Barrage.has_spotter(state, actor, target, data):
		return Result.failure("air_barrage_spotter", "贴地射击需要邻格有本方战斗单位观察")
	if not hip_shoot:
		# OCS 5.11 / assertScorpionMovementEnd：收口前先核阶段堆叠。
		var stacked := Stacking.assert_phase_stacking(state, actor)
		if not stacked.ok:
			return stacked
	var hedgehog := Hedgehogs.level(state, target) if target_kind == "units" else 0
	if hedgehog < 0 or hedgehog > 4:
		return Result.failure("air_barrage_hedgehog", "工事等级无效")
	return Result.success({"targetKind": target_kind, "hipShoot": hip_shoot,
		"tankBuster": tank_buster, "hedgehog": hedgehog})


## `executeScorpionAirBarrage`：按存活飞机轰炸值合计强度，写待决炮击或直接落设施结果。
static func execute(state: Dictionary, plan: Dictionary, defender: String, target: String, flights: Array,
		data: Dictionary) -> Dictionary:
	var target_kind := str(plan.get("targetKind", "units"))
	var strength := 0
	for flight: Dictionary in flights:
		var profile: Dictionary = flight.get("profile", {})
		if plan.get("tankBuster") == true and profile.get("tankBuster") != true:
			continue
		strength += int(profile.get("bombing", 0))
	if strength < 1:
		return Result.success(state)
	if plan.get("tankBuster") == true:
		var eligible_target := false
		for entry: Array in Barrage.target_units(state, defender, target):
			if str((entry[1] as Dictionary).get("combatClass", "other")) != "other":
				eligible_target = true
				break
		if not eligible_target:
			return Result.success(state)
	var table: Dictionary = Barrage.table_for(data) if target_kind == "units" \
		else Barrage.facility_table_for(data)
	if table.is_empty():
		return Result.failure("air_barrage_table", "缺少 OCS v4.3 设施炮击表" if target_kind != "units" \
			else "缺少 OCS v4.3 炮击表")
	var column: Dictionary = Barrage.column_for(table, float(strength))
	if not column.ok:
		return column
	var short_range := target_kind == "units"
	if short_range:
		for flight: Dictionary in flights:
			var origin: Dictionary = flight.get("origin", {})
			if str(origin.get("kind", "")) != "hex" \
					or not Barrage.hex_distance(str(origin.get("hex", "")), target) <= 10:
				short_range = false
				break
	var barrage := {
		"target": target, "defender": defender, "batteries": [], "strength": strength,
		"initialColumn": int(column.value.get("initialColumn", 0)), "cost": 0,
		"hedgehog": int(plan.get("hedgehog", 0)),
		"air": {"hipShoot": plan.get("hipShoot") == true, "tankBuster": plan.get("tankBuster") == true,
			"shortRange": short_range},
	}
	if target_kind == "air-base":
		return _settle_airfield(state, barrage, table, defender, target, data)
	if target_kind == "trainbusting":
		return _settle_trainbusting(state, barrage, table, defender, target, data)
	var next: Dictionary = state.duplicate(true)
	next["barrage"] = barrage
	return Result.success(next)


static func _settle_airfield(state: Dictionary, barrage: Dictionary, table: Dictionary,
		defender: String, target: String, data: Dictionary) -> Dictionary:
	var drawn: Dictionary = Barrage.roll_facility_barrage(table, int(barrage.get("initialColumn", 0)),
		state.get("rng", {}), {"kind": "airfield-barrage", "hex": target}, data.get("_reroll_probe"))
	if not drawn.ok:
		return drawn
	var result: Dictionary = drawn.value.roll
	var rng_next: Dictionary = drawn.value.rng
	var probe: Variant = data.get("_reroll_probe")
	var aircraft: Array = []
	var pieces: Array = []
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if str(piece.get("kind", "")) != "aircraft" or str(piece.get("side", "")) != defender \
				or str(piece.get("location", {}).get("kind", "")) != "hex" \
				or str(piece.get("location", {}).get("hex", "")) != target \
				or result.get("aircraftLossAt") == null:
			pieces.append(piece)
			continue
		var loss := Reroll.roll(probe, rng_next, {"kind": "airfield-loss", "hex": target,
			"unitId": str(piece.get("id", ""))}, 1)
		if not loss.ok:
			return loss
		var die := int(loss.value.value.faces[0])
		var hit: bool = die >= int(result.get("aircraftLossAt"))
		aircraft.append({"id": str(piece.get("id", "")), "die": die, "loss": hit})
		rng_next = loss.value.rng
		if not hit:
			pieces.append(piece)
			continue
		var damaged: Dictionary = piece.duplicate(true)
		if piece.get("reduced") == true:
			damaged["location"] = {"kind": "dead-pile"}
			damaged["active"] = false
		else:
			damaged["reduced"] = true
		pieces.append(damaged)
	var air_bases: Array = []
	for base: Dictionary in (state.get("airBases", []) as Array):
		var copy: Dictionary = base.duplicate(true)
		if str(base.get("hex", "")) == target and str(base.get("side", "")) == defender \
				and int(base.get("level", 0)) > 0:
			copy["level"] = maxi(1, int(base.get("level", 0)) - int(result.get("damage", 0)))
		air_bases.append(copy)
	var resolved: Dictionary = state.duplicate(true)
	resolved["rng"] = rng_next
	resolved["pieces"] = pieces
	resolved["airBases"] = air_bases
	resolved["barrage"] = null
	var excess: Dictionary = AirBases.active_excess(resolved, defender, {"kind": "hex", "hex": target})
	resolved["airfieldCapacityChoice"] = null if excess.is_empty() else excess
	var cursor: Dictionary = state.get("cursor", {})
	var record: Dictionary = barrage.duplicate(true)
	record["turn"] = int(cursor.get("turn", 0))
	record["phasing"] = str(cursor.get("phasing", ""))
	record["phase"] = str(cursor.get("phase", ""))
	var facility_roll: Dictionary = result.duplicate(true)
	facility_roll["aircraft"] = aircraft
	record["facilityRoll"] = facility_roll
	var history: Array = (state.get("barrageHistory", []) as Array).duplicate(true)
	history.append(record)
	resolved["barrageHistory"] = history
	return Result.success(resolved)


static func _settle_trainbusting(state: Dictionary, barrage: Dictionary, table: Dictionary,
		defender: String, target: String, data: Dictionary) -> Dictionary:
	var drawn: Dictionary = Barrage.roll_facility_barrage(table, int(barrage.get("initialColumn", 0)),
		state.get("rng", {}), {"kind": "trainbusting", "hex": target}, data.get("_reroll_probe"))
	if not drawn.ok:
		return drawn
	var result: Dictionary = drawn.value.roll
	var marker_side := "soviet" if defender == "axis" else "axis"
	var existing: Array = (state.get("trainbusting", []) as Array).duplicate(true)
	var placed: bool = result.get("trainbusting") == true
	if placed:
		for marker: Dictionary in existing:
			if str(marker.get("hex", "")) == target:
				placed = false
				break
	if placed:
		existing.append({"hex": target, "side": marker_side})
	var cursor: Dictionary = state.get("cursor", {})
	var record: Dictionary = barrage.duplicate(true)
	record["turn"] = int(cursor.get("turn", 0))
	record["phasing"] = str(cursor.get("phasing", ""))
	record["phase"] = str(cursor.get("phase", ""))
	var trainbusting_roll: Dictionary = result.duplicate(true)
	trainbusting_roll["placed"] = placed
	record["trainbustingRoll"] = trainbusting_roll
	var history: Array = (state.get("barrageHistory", []) as Array).duplicate(true)
	history.append(record)
	var resolved: Dictionary = state.duplicate(true)
	resolved["rng"] = drawn.value.rng
	resolved["trainbusting"] = existing
	resolved["barrage"] = null
	resolved["barrageHistory"] = history
	return Result.success(resolved)
