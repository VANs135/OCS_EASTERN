extends RefCounted

## 08 空军任务状态机（src/match/scorpion-air-operations.ts，OCS v4.3 §14.2f 七步）。
## 本切片覆盖：宣告机型（fighter-sweep / barrage / trainbusting / hip-shoot / base-transfer / transport / air-drop）、
## 飞向目标、拦截应答、空战（弃机 / 选攻方 / 选守方 / 空战掷骰）、Flak、对地轰炸、空运补给与地面单位卸载、
## 空投、转场与返航、机场超容选择。Flak 损失栈按 TTW 2.2f(D) 支持反坦克筛选。
## 回合顺序：空战 → 拦截 → Flak → 任务结算 → 返航；每一步都把 `step` 写回 `airMission`，
## 由会话层按 `step.actor` 决定由谁应答。

const Result := preload("res://scripts/core/result.gd")
const Reroll := preload("res://works/third-winter/rules/reroll.gd")
const Air := preload("res://scripts/rules/series/air.gd")
const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")
const AirBases := preload("res://works/third-winter/rules/air_bases.gd")
const AirTransport := preload("res://works/third-winter/rules/air_transport.gd")
const AirBarrage := preload("res://works/third-winter/rules/air_barrage.gd")
const Barrage := preload("res://works/third-winter/rules/barrage.gd")
const Airdrop := preload("res://works/third-winter/rules/airdrop.gd")
const DropPlan := preload("res://works/third-winter/rules/drop_plan.gd")

## 14.2a：单次任务最多四架。
const MAX_AIRCRAFT := 4
## 空中开火源：移动、反应、追击三个阶段（series/fire-timing.ts）。
const AIR_PHASES := ["movement", "reaction", "exploitation"]
## 14.2e：任务归属段。`barrage` 与 `trainbusting` 属炮击段，其余属移动段。
const MISSION_SEGMENTS := {"barrage": "barrage", "trainbusting": "barrage", "hip-shoot": "movement",
	"fighter-sweep": "movement", "base-transfer": "movement", "transport": "movement", "air-drop": "movement"}
const LAUNCHABLE := ["barrage", "trainbusting", "hip-shoot", "fighter-sweep", "base-transfer", "transport", "air-drop"]
const CARGO_MISSIONS := ["transport", "air-drop"]


# ---------- 公开入口 ----------

static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var action_type := str(action.get("type", ""))
	if action_type in ["plan-air-drop", "delay-air-drop", "cancel-air-drop"]:
		return DropPlan.apply(state.duplicate(true), actor, action, data)
	if state.get("kind") != "playing":
		return Result.failure("match_not_started", "请先开始 08 对局")
	if action_type == "launch-air-mission":
		return _launch(state.duplicate(true), actor, action, data)
	if action_type in ["respond-interception", "choose-air-aborts", "choose-air-combat-unit",
			"choose-flak-loss", "return-aircraft", "choose-airlift-landing", "choose-airlift-cargo",
			"choose-airdrop-cargo"]:
		return _respond(state.duplicate(true), actor, action, data)
	if action_type == "settle-airfield-capacity":
		return _settle_capacity(state.duplicate(true), actor, action, data)
	return Result.failure("air_action_unsupported", "该空军动作尚未接入本切片")


## `finishScorpionAirBarrage`：炮击结算完毕后把被挂起的任务交还航空层。
static func finish_air_barrage(state: Dictionary) -> Dictionary:
	var mission: Variant = state.get("airMission")
	if not mission is Dictionary:
		return Result.success(state)
	if str(mission.get("step", {}).get("kind", "")) != "barrage":
		return Result.success(state)
	if state.get("barrage") != null:
		return Result.success(state)
	return _return_survivors(state, mission)


## 只读：当前空军决策方（侧栏与菜单用）。
static func pending_actor(state: Dictionary) -> String:
	var mission: Variant = state.get("airMission")
	if not mission is Dictionary:
		return ""
	var step: Dictionary = mission.get("step", {})
	var kind := str(step.get("kind", ""))
	if kind == "return":
		var returning: Array = mission.get("returning", [])
		if not returning.is_empty():
			# 返航由机主决定；单方返航时即归该方。
			for piece_id: String in returning:
				var piece := AirBases.piece_of(state, piece_id)
				if not piece.is_empty():
					return str(piece.get("side", ""))
		return str(mission.get("side", ""))
	return str(step.get("actor", ""))


## 只读：可选拦截机（侧栏候选）。
static func interception_candidates(state: Dictionary) -> Array:
	var mission: Variant = state.get("airMission")
	if not mission is Dictionary:
		return []
	if str(mission.get("step", {}).get("kind", "")) != "interception":
		return []
	return mission.get("step", {}).get("candidates", [])


# ---------- 宣告与飞向目标 ----------

static func _launch(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	var kind := str(action.get("mission", ""))
	var unit_ids: Array = action.get("unitIds", [])
	if not (action.get("cargoUnitIds", []) as Array).is_empty() and kind not in CARGO_MISSIONS:
		return Result.failure("air_cargo_units", "地面单位只能用于空运或空投任务")
	if not LAUNCHABLE.has(kind):
		return Result.failure("air_mission_kind", "选择合法的任务类型")
	var barrage_segment: bool = str(MISSION_SEGMENTS.get(kind, "")) == "barrage"
	var fired: Dictionary = _regular_targets(state)
	if str(state.get("turn", {}).get("step", {}).get("kind", "")) != "player-turn" \
			or state.get("combat") != null or actor != _acting_side(cursor) \
			or not AIR_PHASES.has(phase) \
			or (not barrage_segment and fired.size() > 0) \
			or (phase == "exploitation" and (state.get("combatTargets", []) as Array).size() > 0):
		return Result.failure("air_mission_phase", "当前阶段不能起飞空军任务")
	var flight_weather := str(state.get("turn", {}).get("weather", {}).get("flight", ""))
	if flight_weather == "none":
		return Result.failure("air_weather", "天气禁止飞行")
	if flight_weather == "limited" and (phase != "movement" or kind == "hip-shoot"):
		return Result.failure("air_weather", "有限飞行只能在本方移动阶段执行普通任务")
	var is_strike: bool = barrage_segment or kind == "hip-shoot"
	var is_cargo: bool = kind == "transport" or kind == "air-drop"
	var is_airdrop: bool = kind == "air-drop"
	var ids := {}
	for id: Variant in unit_ids:
		ids[str(id)] = true
	if ids.size() != unit_ids.size() or unit_ids.is_empty() or unit_ids.size() > MAX_AIRCRAFT \
			or ((kind == "fighter-sweep" or kind == "hip-shoot") and unit_ids.size() != 1):
		return Result.failure("air_mission_stack", "选择一至四架不同飞机；扫荡与贴地射击只许单机")
	var target_kind := "units"
	if action.has("targetKind"):
		if kind == "trainbusting":
			return Result.failure("air_barrage_target", "破路任务不接受目标类型")
		target_kind = str(action.get("targetKind", ""))
		if target_kind != "units" and target_kind != "air-base":
			return Result.failure("air_barrage_target", "空中炮击目标类型无效")
	var target := AirBases.normalize_base(action.get("target"))
	if target.is_empty():
		return Result.failure("air_target", "选择合法的任务目标")
	if is_strike and (str(target.get("kind", "")) != "hex" \
			or (barrage_segment and fired.has(str(target.get("hex", ""))))):
		return Result.failure("air_barrage_target", "选择本阶段尚未炮击过的地图目标")
	var enemy := _opponent(actor)
	if kind == "fighter-sweep":
		# TTW 2.2c：整张蝎式地图归轴心空军指挥，扫荡只认可敌方机场上的 Active 敌机。
		if str(target.get("kind", "")) != "hex" or not _enemy_base(state, enemy, str(target.get("hex", ""))) \
				or AirBases.active_at(state, enemy, target).is_empty():
			return Result.failure("air_sweep_target", "扫荡目标须为有 Active 敌机的敌方机场")
	elif kind == "base-transfer":
		var landing_ok := false
		for base: Dictionary in AirBases.friendly_bases(state, actor):
			if AirBases.at_base(base, target):
				landing_ok = true
				break
		if not landing_ok:
			return Result.failure("air_transfer_target", "转场目的地须为本方机场")
	elif kind == "air-drop":
		if str(target.get("kind", "")) != "hex":
			return Result.failure("airdrop_target", "空投目标须为地图格")
	elif is_cargo:
		var destination_ok := false
		for base: Dictionary in AirBases.friendly_bases(state, actor):
			if AirBases.at_base(base, target):
				destination_ok = true
				break
		if not destination_ok or str(target.get("kind", "")) != "hex":
			return Result.failure("air_cargo_target", "空运目的地须为本方地图机场")
	var drop: Variant = null
	if is_airdrop:
		var prepared := Airdrop.prepare(state, actor, target, action.get("cargoUnitIds", []), data)
		if not prepared.ok:
			return prepared
		drop = prepared.value
		if (action.get("flightModes", []) as Array).any(func(entry: Variant) -> bool:
				return entry is Dictionary and str(entry.get("mode", "")) == "extended") \
				and not _friendly_base_at(state, actor, target):
			return Result.failure("airdrop_extended", "双倍航程的空投机必须落在本方目标机场")
	var modes := AirTransport.modes_from_action(action)
	if not (action.get("flightModes", []) as Array).is_empty() and modes.is_empty():
		return Result.failure("air_cargo_mode", "空运运力模式无效")
	var used: Dictionary = _flown_ids(state)
	var flights: Array = []
	var profiles: Array = []
	var normal_flags: Array = []
	for id: Variant in unit_ids:
		var piece := AirBases.piece_of(state, str(id))
		if piece.is_empty() or str(piece.get("kind", "")) != "aircraft" \
				or str(piece.get("side", "")) != actor or piece.get("active") != true:
			return Result.failure("air_aircraft", "选择本方 Active 飞机")
		var origin := AirBases.based_at(state, piece)
		if origin.is_empty() or used.has(str(id)) or AirBases.at_base(origin, target):
			return Result.failure("air_aircraft", "飞机须停在本方基地、本阶段未飞过、且目标不同于驻地")
		var profile := AirBases.profile_of(data, piece)
		if profile.is_empty():
			return Result.failure("air_profile", "缺少飞机印刷数值：%s" % str(piece.get("definition", "")))
		var normal_range := AirBases.in_range(origin, target, int(profile.get("range", 0)))
		if not normal_range and kind != "base-transfer" and not is_cargo:
			return Result.failure("air_range", "飞机超出印刷航程")
		if kind == "base-transfer" \
				and not AirBases.in_range(origin, target, int(profile.get("range", 0)) * AirBases.BASE_TRANSFER_RANGE_MULTIPLIER):
			return Result.failure("air_range", "转场超出两倍印刷航程")
		if kind == "fighter-sweep" and profile.get("fighter") != true:
			return Result.failure("air_aircraft", "扫荡只能由战斗机执行")
		if profile.get("tankBuster") == true and (not is_strike or kind == "trainbusting"):
			return Result.failure("air_aircraft", "该机不适合本次任务")
		if kind != "hip-shoot":
			var restricted: Variant = AirBases.soviet_restriction(kind, [profile], target)
			if restricted != null:
				return Result.failure(str(restricted), "任务格超出该机所属空军集团军分区")
		profiles.append(profile)
		normal_flags.append(normal_range)
		flights.append({"id": str(id), "origin": origin, "normalRange": normal_range})
	if actor == "soviet":
		var armies := {}
		for profile: Dictionary in profiles:
			var army: Variant = profile.get("airArmy")
			if army != null:
				armies[str(army)] = true
		if armies.size() > 1:
			return Result.failure("ttw:3.2d", "不同空军集团军不能混编同一次任务")

	var airlift: Variant = null
	var cargo_dumps: Dictionary = {}
	var cargo_units: Dictionary = {}
	if is_cargo:
		var loaded := AirTransport.load(state, actor, target, action, flights, profiles, data)
		if not loaded.ok:
			return loaded
		airlift = loaded.value.airlift
		cargo_dumps = loaded.value.dumps
		cargo_units = loaded.value.units
	var strike: Variant = null
	if is_strike and str(target.get("kind", "")) == "hex":
		var strike_kind := "trainbusting" if kind == "trainbusting" else target_kind
		var prepared := AirBarrage.prepare(state, actor, enemy, str(target.get("hex", "")),
			strike_kind, kind == "hip-shoot", profiles, data)
		if not prepared.ok:
			return prepared
		strike = prepared.value
	var mission := {"kind": kind, "side": actor, "target": target, "flights": flights,
		"patrol": false, "returning": [], "rounds": []}
	if strike != null:
		mission["strike"] = strike
	if airlift != null:
		mission["airlift"] = airlift
	if drop != null:
		mission["drop"] = drop
	# OCS 6.1g：起飞空军任务会结束被打断的地面移动。
	var launched: Dictionary = state.duplicate(true)
	launched["overrunMarch"] = null
	launched["groundCaptureMove"] = null
	if airlift != null:
		launched["dumps"] = cargo_dumps
		launched["units"] = cargo_units
	for flight: Dictionary in flights:
		launched = _move_piece(launched, str(flight.get("id", "")), target)
	var opposing: Array = AirBases.active_at(launched, enemy, target) if is_strike or drop != null else []
	var any_fighter := false
	for profile: Dictionary in profiles:
		if profile.get("fighter") == true:
			any_fighter = true
			break
	if not any_fighter:
		for piece: Dictionary in opposing:
			if AirBases.profile_of(data, piece).get("fighter") == true:
				any_fighter = true
				break
	if kind == "fighter-sweep" or (not opposing.is_empty() and any_fighter):
		return _open_air_combat(launched, mission, actor)
	return _offer_interception(launched, mission, data)


static func _offer_interception(state: Dictionary, mission: Dictionary, data: Dictionary) -> Dictionary:
	var target: Dictionary = mission.get("target", {})
	var enemy := _opponent(str(mission.get("side", "")))
	var patrol: Array = []
	if str(target.get("kind", "")) == "hex" and not _active_mission_aircraft(state, mission).is_empty():
		patrol = AirBases.patrol_fighters(state, enemy, target, data)
	var candidates: Array = []
	for piece: Dictionary in patrol:
		var profile := AirBases.profile_of(data, piece)
		var restricted: Variant = AirBases.soviet_restriction("intercept", [profile], target)
		if restricted == null:
			candidates.append(str(piece.get("id", "")))
	var next: Dictionary = mission.duplicate(true)
	next["patrol"] = not patrol.is_empty()
	if not candidates.is_empty():
		next["step"] = {"kind": "interception", "actor": enemy, "candidates": candidates}
		var waiting: Dictionary = state.duplicate(true)
		waiting["airMission"] = next
		return Result.success(waiting)
	return _resolve_air_mission(state, next, data)


static func _open_air_combat(state: Dictionary, mission: Dictionary, initiator: String) -> Dictionary:
	var next: Dictionary = mission.duplicate(true)
	next["step"] = {"kind": "combat-aborts", "actor": initiator, "initiator": initiator,
		"lastSide": false, "afterCombat": false}
	var waiting: Dictionary = state.duplicate(true)
	waiting["airMission"] = next
	return Result.success(waiting)


# ---------- 应答 ----------

static func _respond(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var mission: Variant = state.get("airMission")
	if not mission is Dictionary:
		return Result.failure("air_mission_none", "当前没有待应答的空军任务")
	var step: Dictionary = mission.get("step", {})
	var step_kind := str(step.get("kind", ""))
	var action_type := str(action.get("type", ""))
	if step_kind == "barrage" or (step_kind != "return" and str(step.get("actor", "")) != actor):
		return Result.failure("air_mission_actor", "当前空军决策不属于该方")
	if action_type == "choose-airlift-landing" and step_kind == "airlift-landing":
		return _unload_airlift(state, mission, data, {"stay": action.get("unitIds", [])})
	if action_type == "choose-airlift-cargo" and step_kind == "airlift-cargo":
		return _unload_airlift(state, mission, data, {"cargo": action.get("cargo", {})})
	if action_type == "choose-airdrop-cargo" and step_kind == "airdrop-cargo":
		return _unload_airdrop(state, mission, data, str(action.get("disposition", "")))
	if action_type == "respond-interception" and step_kind == "interception":
		var offered: Array = step.get("candidates", [])
		if action.get("unitId") == null:
			return _resolve_air_mission(state, mission, data)
		var chosen := str(action.get("unitId", ""))
		if not offered.has(chosen):
			return Result.failure("air_interception", "选择巡逻区内的合格战斗机")
		var piece := AirBases.piece_of(state, chosen)
		var origin := AirBases.based_at(state, piece)
		if origin.is_empty():
			return Result.failure("air_interception", "拦截机不在本方基地")
		var interceptor := {"id": chosen, "origin": origin, "normalRange": true}
		var moved := _move_piece(state, chosen, mission.get("target", {}))
		var next: Dictionary = mission.duplicate(true)
		next["interceptor"] = interceptor
		return _open_air_combat(moved, next, actor)
	if action_type == "choose-air-aborts" and step_kind == "combat-aborts":
		var offered: Array = AirBases.active_at(state, actor, mission.get("target", {}))
		var ids: Array = action.get("unitIds", [])
		var chosen := {}
		for id: Variant in ids:
			chosen[str(id)] = true
		if chosen.size() != ids.size():
			return Result.failure("air_aborts", "同一架飞机不得重复弃机")
		for id: String in chosen:
			var found := false
			for piece: Dictionary in offered:
				if str(piece.get("id", "")) == id:
					found = true
					break
			if not found:
				return Result.failure("air_aborts", "只能放弃目标格内的 Active 飞机")
		var after_combat: bool = step.get("afterCombat") == true
		if not after_combat and chosen.size() >= offered.size():
			return Result.failure("air_aborts", "空战前至少要留一架飞机")
		var changed := _abort_aircraft(state, mission, chosen.keys(), false,
			"after-combat" if after_combat else "combat")
		if step.get("lastSide") != true:
			var next: Dictionary = changed.mission.duplicate(true)
			var next_step: Dictionary = next.get("step", {}).duplicate(true)
			next_step["actor"] = _opponent(actor)
			next_step["lastSide"] = true
			next["step"] = next_step
			var waiting: Dictionary = changed.state
			waiting["airMission"] = next
			return Result.success(waiting)
		if after_combat:
			return _after_air_combat(changed.state, changed.mission, data)
		return _next_air_round(changed.state, changed.mission, str(step.get("initiator", "")), data)
	if action_type == "choose-air-combat-unit" and step_kind in ["pick-attacker", "pick-defender"]:
		var chosen := str(action.get("unitId", ""))
		var piece := AirBases.piece_of(state, chosen)
		if piece.is_empty() or str(piece.get("side", "")) != actor \
				or not AirBases.at_base(piece.get("location", {}), mission.get("target", {})) \
				or piece.get("active") != true:
			return Result.failure("air_combat_unit", "选择空战目标格内的 Active 飞机")
		var profile := AirBases.profile_of(data, piece)
		if step_kind == "pick-attacker":
			if profile.get("fighter") != true:
				return Result.failure("air_combat_unit", "只有战斗机可以在空战中发起攻击")
			var next: Dictionary = mission.duplicate(true)
			next["step"] = {"kind": "pick-defender", "actor": _opponent(actor),
				"initiator": str(step.get("initiator", "")), "attackerId": chosen}
			var waiting: Dictionary = state.duplicate(true)
			waiting["airMission"] = next
			return Result.success(waiting)
		var attacker := AirBases.piece_of(state, str(step.get("attackerId", "")))
		if attacker.is_empty():
			return Result.failure("air_combat_unit", "找不到发起攻击的飞机")
		var target: Dictionary = mission.get("target", {})
		var hex := str(target.get("hex", "")) if str(target.get("kind", "")) == "hex" else ""
		var probe: Variant = data.get("_reroll_probe")
		var draws := Reroll.roll(probe, state.get("rng", {}),
			{"kind": "air-combat", "hex": hex, "unitId": chosen}, 2)
		if not draws.ok:
			return draws
		var dice: Array = draws.value.value.faces
		var loss := Reroll.roll(probe, draws.value.rng,
			{"kind": "air-combat-loss", "hex": hex, "unitId": chosen}, 1)
		if not loss.ok:
			return loss
		var attacker_profile := AirBases.profile_of(data, attacker)
		var roll := Air.air_combat_result(dice, int(loss.value.value.faces[0]),
			int(attacker_profile.get("airCombat", 0)), int(profile.get("airCombat", 0)))
		var aborts: Array = []
		if roll.get("attackerAborts") == true:
			aborts.append(str(attacker.get("id", "")))
		if roll.get("defenderAborts") == true:
			aborts.append(chosen)
		var rolled: Dictionary = state.duplicate(true)
		rolled["rng"] = loss.value.rng
		var rounds: Array = mission.get("rounds", []).duplicate()
		var round: Dictionary = roll.duplicate()
		round["attackerId"] = str(attacker.get("id", ""))
		round["defenderId"] = chosen
		rounds.append(round)
		var recorded: Dictionary = mission.duplicate(true)
		recorded["rounds"] = rounds
		var changed := _abort_aircraft(rolled, recorded, aborts, roll.get("stepLoss") == true, "combat")
		return _next_air_round(changed.state, changed.mission, str(step.get("initiator", "")), data)
	if action_type == "choose-flak-loss" and step_kind == "flak-loss":
		var chosen := str(action.get("unitId", ""))
		var offered: Array = step.get("candidates", [])
		if not offered.has(chosen):
			return Result.failure("air_flak", "选择合格的任务损失候选")
		return _apply_flak_loss(state, mission, chosen, data)
	if action_type == "return-aircraft" and step_kind == "return":
		var chosen := str(action.get("unitId", ""))
		var base := AirBases.normalize_base(action.get("base"))
		if base.is_empty():
			return Result.failure("air_return", "选择合法的返航基地")
		var allowed: Array = AirBases.return_options(state, actor, chosen, data)
		var legal := false
		for option: Dictionary in allowed:
			if AirBases.at_base(base, option) or AirBases.at_base(option, base):
				legal = true
				break
		if not legal:
			return Result.failure("air_return", "返航基地须在本方、且在该机返航航程内")
		var moved := _move_piece(state, chosen, base)
		moved = _patch_piece(moved, chosen, {"active": false})
		var next: Dictionary = mission.duplicate(true)
		var remaining: Array = []
		for id: Variant in next.get("returning", []):
			if str(id) != chosen:
				remaining.append(id)
		next["returning"] = remaining
		return _close_air_mission(moved, next)
	return Result.failure("air_action_unexpected", "该动作不能应答当前空军决策")


# ---------- 空战轮转 ----------

static func _next_air_round(state: Dictionary, mission: Dictionary, initiator: String, data: Dictionary) -> Dictionary:
	var first: Array = AirBases.active_at(state, initiator, mission.get("target", {}))
	var second: Array = AirBases.active_at(state, _opponent(initiator), mission.get("target", {}))
	var attack := false
	for piece: Dictionary in first:
		if AirBases.profile_of(data, piece).get("fighter") == true:
			attack = true
			break
	var counter := false
	for piece: Dictionary in second:
		if AirBases.profile_of(data, piece).get("fighter") == true:
			counter = true
			break
	if not first.is_empty() and not second.is_empty() and (attack or counter):
		var next: Dictionary = mission.duplicate(true)
		next["step"] = {"kind": "pick-attacker", "actor": initiator if attack else _opponent(initiator),
			"initiator": initiator}
		var waiting: Dictionary = state.duplicate(true)
		waiting["airMission"] = next
		return Result.success(waiting)
	var sweep := str(mission.get("kind", "")) == "fighter-sweep"
	var offer_first: bool = not first.is_empty() and not (sweep and initiator == str(mission.get("side", "")))
	var offer_second: bool = not second.is_empty() \
		and not (sweep and _opponent(initiator) == str(mission.get("side", "")))
	if (mission.get("rounds", []) as Array).is_empty() or (not offer_first and not offer_second):
		return _after_air_combat(state, mission, data)
	var next: Dictionary = mission.duplicate(true)
	next["step"] = {"kind": "combat-aborts", "actor": initiator if offer_first else _opponent(initiator),
		"initiator": initiator, "lastSide": not (offer_first and offer_second), "afterCombat": true}
	var waiting: Dictionary = state.duplicate(true)
	waiting["airMission"] = next
	return Result.success(waiting)


static func _after_air_combat(state: Dictionary, mission: Dictionary, data: Dictionary) -> Dictionary:
	var striking: bool = mission.get("strike") != null or mission.get("drop") != null
	if striking and mission.get("interceptor") == null:
		return _offer_interception(state, mission, data)
	return _resolve_air_mission(state, mission, data)


# ---------- 任务结算 ----------

static func _resolve_air_mission(state: Dictionary, mission: Dictionary, data: Dictionary) -> Dictionary:
	if str(mission.get("kind", "")) == "fighter-sweep":
		return _return_survivors(state, mission)
	var interceptor: Variant = mission.get("interceptor")
	var resolved: Dictionary = state.duplicate(true)
	if interceptor is Dictionary:
		var interceptor_id := str(interceptor.get("id", ""))
		for piece: Dictionary in (state.get("pieces", []) as Array):
			if str(piece.get("id", "")) == interceptor_id and piece.get("active") == true:
				resolved = _move_piece(resolved, interceptor_id, interceptor.get("origin", {}))
				break
	var target: Dictionary = mission.get("target", {})
	var planes: Array = _active_mission_aircraft(resolved, mission)
	if str(target.get("kind", "")) != "hex" or planes.is_empty() \
			or (mission.get("strike") == null and mission.get("patrol") != true):
		return _settle_air_action(resolved, mission, data)
	var hex := str(target.get("hex", ""))
	var hq := _has_headquarters(state, hex)
	var level := 0
	for base: Dictionary in (state.get("airBases", []) as Array):
		if str(base.get("hex", "")) == hex:
			level = int(base.get("level", 0))
			break
	var modifier := (1 if planes.size() >= 3 else 0) + (1 if hq else 0) + level
	if mission.get("patrol") == true:
		var patrol_fighter := false
		for piece: Dictionary in planes:
			if AirBases.profile_of(data, piece).get("fighter") == true:
				patrol_fighter = true
				break
		modifier += 1 if patrol_fighter else 2
		if str(mission.get("kind", "")) == "trainbusting":
			modifier += 1
	var probe: Variant = data.get("_reroll_probe")
	var draws := Reroll.roll(probe, resolved.get("rng", {}), {"kind": "flak", "hex": hex}, 2)
	if not draws.ok:
		return draws
	var dice: Array = draws.value.value.faces
	var rolled: Dictionary = resolved.duplicate(true)
	rolled["rng"] = draws.value.rng
	var flak := {"dice": [int(dice[0]), int(dice[1])], "modifier": modifier}
	var pending: Dictionary = mission.duplicate(true)
	pending["flak"] = flak
	if int(dice[0]) + int(dice[1]) + modifier < 11:
		return _settle_air_action(rolled, pending, data)
	var stack: Array = planes
	var strike_plan: Variant = pending.get("strike")
	var tank_buster: bool = strike_plan is Dictionary and strike_plan.get("tankBuster") == true
	if tank_buster:
		# TTW 2.2f(D): the mission loss table only samples surviving tank-buster aircraft.
		stack = []
		for piece: Dictionary in planes:
			if AirBases.profile_of(data, piece).get("tankBuster") == true:
				stack.append(piece)
	if stack.is_empty():
		return _return_survivors(rolled, pending)
	if stack.size() == 1:
		return _apply_flak_loss(rolled, pending, str(stack[0].get("id", "")), data)
	var loss := Reroll.roll(probe, draws.value.rng, {"kind": "flak-loss", "hex": hex}, 1)
	if not loss.ok:
		return loss
	var ratings: Array = []
	for piece: Dictionary in stack:
		ratings.append(float(AirBases.profile_of(data, piece).get("bombing", 0)))
	var candidates: Array = []
	for index: int in Air.flak_loss_candidates(ratings, int(loss.value.value.faces[0])):
		candidates.append(str(stack[index].get("id", "")))
	var next: Dictionary = rolled.duplicate(true)
	next["rng"] = loss.value.rng
	var with_loss: Dictionary = pending.duplicate(true)
	with_loss["flak"]["lossDie"] = int(loss.value.value.faces[0])
	if candidates.size() == 1:
		return _apply_flak_loss(next, with_loss, str(candidates[0]), data)
	with_loss["step"] = {"kind": "flak-loss", "actor": str(mission.get("side", "")), "candidates": candidates}
	return Result.success(next)


static func _apply_flak_loss(state: Dictionary, mission: Dictionary, id: String, data: Dictionary) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	var pieces: Array = []
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if str(piece.get("id", "")) != id:
			pieces.append(piece)
			continue
		if piece.get("reduced") == true:
			var dead: Dictionary = piece.duplicate(true)
			dead["location"] = {"kind": "dead-pile"}
			dead["active"] = false
			pieces.append(dead)
		else:
			var hit: Dictionary = piece.duplicate(true)
			hit["reduced"] = true
			pieces.append(hit)
	next["pieces"] = pieces
	var with_loss: Dictionary = mission.duplicate(true)
	var flak: Dictionary = with_loss.get("flak", {}).duplicate(true)
	flak["lossId"] = id
	with_loss["flak"] = flak
	return _settle_air_action(next, with_loss, data)


static func _settle_air_action(state: Dictionary, mission: Dictionary, data: Dictionary) -> Dictionary:
	if mission.get("drop") != null:
		return _unload_airdrop(state, mission, data, "")
	var airlift: Variant = mission.get("airlift")
	if airlift is Dictionary:
		return _unload_airlift(state, mission, data, {})
	var strike: Variant = mission.get("strike")
	var target: Dictionary = mission.get("target", {})
	if strike == null or str(target.get("kind", "")) != "hex":
		return _land_transfer(state, mission, data)
	var flights: Array = []
	for piece: Dictionary in _active_mission_aircraft(state, mission):
		var origin: Dictionary = {}
		for flight: Dictionary in mission.get("flights", []):
			if str(flight.get("id", "")) == str(piece.get("id", "")):
				origin = flight.get("origin", {})
				break
		flights.append({"piece": piece, "origin": origin,
			"profile": AirBases.profile_of(data, piece)})
	var resolved := AirBarrage.execute(state, strike, _opponent(str(mission.get("side", ""))),
		str(target.get("hex", "")), flights, data)
	if not resolved.ok:
		return resolved
	var next: Dictionary = resolved.value
	if next.get("barrage") != null:
		var waiting: Dictionary = mission.duplicate(true)
		waiting["step"] = {"kind": "barrage"}
		next["airMission"] = waiting
		return Result.success(next)
	return _return_survivors(next, mission)


static func _unload_airdrop(state: Dictionary, mission: Dictionary, data: Dictionary,
		disposition: String) -> Dictionary:
	var target: Dictionary = mission.get("target", {})
	if mission.get("airlift") == null or mission.get("drop") == null:
		return Result.failure("airdrop_mission", "空投任务缺少货载或空投前置")
	var settled := Airdrop.settle(state, str(mission.get("side", "")), target,
		mission.get("drop", {}), mission.get("airlift", {}), data, disposition)
	if not settled.ok:
		return settled
	var value: Dictionary = settled.value
	if str(value.get("kind", "")) == "choose-cargo":
		var waiting: Dictionary = mission.duplicate(true)
		waiting["step"] = {"kind": "airdrop-cargo", "actor": str(mission.get("side", "")),
			"unitId": str(value.get("unitId", "")), "options": value.get("options", [])}
		var pending: Dictionary = state.duplicate(true)
		pending["airMission"] = waiting
		return Result.success(pending)
	var next: Dictionary = value.get("state", state)
	var carried: Dictionary = mission.duplicate(true)
	carried["drop"] = value.get("drop", mission.get("drop", {}))
	if next.get("victory") != null:
		return _close_air_mission(next, carried)
	return _return_survivors(next, carried)


static func _unload_airlift(state: Dictionary, mission: Dictionary, data: Dictionary, decision: Dictionary) -> Dictionary:
	var target: Dictionary = mission.get("target", {})
	var settled := AirTransport.settle(state, str(mission.get("side", "")), target,
		mission.get("airlift", {}), data, decision)
	if not settled.ok:
		return settled
	var value: Dictionary = settled.value
	if str(value.get("kind", "")) == "choose-cargo":
		var waiting: Dictionary = mission.duplicate(true)
		waiting["step"] = {"kind": "airlift-cargo", "actor": str(mission.get("side", "")),
			"capacity": value.get("capacity", 0), "unitIds": value.get("unitIds", []),
			"tokens": int(value.get("tokens", 0))}
		var pending: Dictionary = state.duplicate(true)
		pending["airMission"] = waiting
		return Result.success(pending)
	if str(value.get("kind", "")) == "choose-landing":
		var waiting: Dictionary = mission.duplicate(true)
		waiting["step"] = {"kind": "airlift-landing", "actor": str(mission.get("side", "")),
			"candidates": value.get("candidates", []), "delivered": int(value.get("delivered", 0)),
			"remaining": int(value.get("remaining", 0)), "cargo": value.get("cargo", {})}
		var pending: Dictionary = state.duplicate(true)
		pending["airMission"] = waiting
		return Result.success(pending)
	var next: Dictionary = value.get("state", state)
	var carried: Dictionary = mission.duplicate(true)
	carried["airlift"] = value.get("airlift", mission.get("airlift", {}))
	return _return_survivors(next, carried)


static func _land_transfer(state: Dictionary, mission: Dictionary, data: Dictionary) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	var pieces: Array = []
	for piece: Dictionary in (state.get("pieces", []) as Array):
		var flight: Variant = null
		for entry: Dictionary in mission.get("flights", []):
			if str(entry.get("id", "")) == str(piece.get("id", "")):
				flight = entry
				break
		if flight == null or piece.get("active") != true:
			pieces.append(piece)
			continue
		var landed: Dictionary = piece.duplicate(true)
		landed["active"] = flight.get("normalRange") == true \
			and AirBases.profile_of(data, piece).get("fighter") == true
		pieces.append(landed)
	next["pieces"] = pieces
	var excess := AirBases.active_excess(next, str(mission.get("side", "")), mission.get("target", {}))
	if not excess.is_empty():
		next["airfieldCapacityChoice"] = excess
	return _close_air_mission(next, mission)


static func _return_survivors(state: Dictionary, mission: Dictionary) -> Dictionary:
	var ids: Array = []
	for piece: Dictionary in _active_mission_aircraft(state, mission):
		ids.append(str(piece.get("id", "")))
	var changed := _abort_aircraft(state, mission, ids, false, "mission-return")
	return _close_air_mission(changed.state, changed.mission)


static func _close_air_mission(state: Dictionary, mission: Dictionary) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	var returning: Array = mission.get("returning", [])
	if not returning.is_empty():
		var waiting: Dictionary = mission.duplicate(true)
		waiting["returning"] = returning
		waiting["step"] = {"kind": "return"}
		next["airMission"] = waiting
		return Result.success(next)
	var cursor: Dictionary = state.get("cursor", {})
	var report := {"turn": int(cursor.get("turn", 0)), "phasing": str(cursor.get("phasing", "")),
		"phase": str(cursor.get("phase", "")), "kind": str(mission.get("kind", "")),
		"side": str(mission.get("side", "")), "target": mission.get("target", {}),
		"flights": mission.get("flights", []),
		"patrol": mission.get("patrol") == true, "rounds": mission.get("rounds", [])}
	# TS 的报告用可选字段；缺省时 JSON 里没有该键，原生侧同样只在有值时才写入。
	if mission.get("interceptor") != null:
		report["interceptor"] = mission.get("interceptor")
	if mission.get("flak") != null:
		report["flak"] = mission.get("flak")
	if mission.get("strike") != null:
		report["strike"] = mission.get("strike")
	if mission.get("airlift") != null:
		report["airlift"] = mission.get("airlift")
	if mission.get("drop") != null:
		report["drop"] = mission.get("drop")
	next["airMission"] = null
	var history: Array = (state.get("airHistory", []) as Array).duplicate(true)
	history.append(report)
	next["airHistory"] = history
	return Result.success(next)


# ---------- 机场超容 ----------

static func _settle_capacity(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var choice: Variant = state.get("airfieldCapacityChoice")
	if not choice is Dictionary:
		return Result.failure("airfield_capacity", "当前没有机场超容选择")
	if str(choice.get("side", "")) != actor:
		return Result.failure("airfield_capacity", "由机场所属玩家选择超额飞机")
	var unit_ids: Array = action.get("unitIds", [])
	var ids := {}
	for id: Variant in unit_ids:
		ids[str(id)] = true
	var excess := int(choice.get("excess", 0))
	if ids.size() != unit_ids.size() or unit_ids.size() != excess:
		return Result.failure("airfield_capacity", "须恰好选择 %d 架超额飞机" % excess)
	var eligible := {}
	for piece: Dictionary in AirBases.active_at(state, actor, {"kind": "hex", "hex": str(choice.get("hex", ""))}):
		eligible[str(piece.get("id", ""))] = true
	for id: String in ids:
		if not eligible.has(id):
			return Result.failure("airfield_capacity", "只能选择该机场的 Active 本方飞机")
	var next: Dictionary = state.duplicate(true)
	var pieces: Array = []
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if ids.has(str(piece.get("id", ""))):
			var parked: Dictionary = piece.duplicate(true)
			parked["active"] = false
			pieces.append(parked)
		else:
			pieces.append(piece)
	next["pieces"] = pieces
	next["airfieldCapacityChoice"] = null
	return Result.success(next)


# ---------- 内部辅助 ----------

static func _abort_aircraft(state: Dictionary, mission: Dictionary, ids: Array, loss: bool,
		timing: String) -> Dictionary:
	var returning: Array = (mission.get("returning", []) as Array).duplicate()
	var pieces: Array = []
	var interceptor: Variant = mission.get("interceptor")
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if not ids.has(str(piece.get("id", ""))):
			pieces.append(piece)
			continue
		if loss and piece.get("reduced") == true:
			var dead: Dictionary = piece.duplicate(true)
			dead["location"] = {"kind": "dead-pile"}
			dead["active"] = false
			pieces.append(dead)
			continue
		var forced: Variant = null
		if interceptor is Dictionary and str(interceptor.get("id", "")) == str(piece.get("id", "")):
			forced = interceptor.get("origin", {})
		elif timing == "combat" or (timing == "after-combat" and mission.get("airlift") != null):
			var here := AirBases.based_at(state, piece)
			if not here.is_empty():
				forced = here
		var aborted: Dictionary = piece.duplicate(true)
		if forced != null:
			aborted["location"] = forced
		aborted["reduced"] = loss or piece.get("reduced") == true
		aborted["active"] = false
		pieces.append(aborted)
		if forced == null:
			returning.append(str(piece.get("id", "")))
	var next: Dictionary = state.duplicate(true)
	next["pieces"] = pieces
	var next_mission: Dictionary = mission.duplicate(true)
	next_mission["returning"] = returning
	return {"state": next, "mission": next_mission}


static func _active_mission_aircraft(state: Dictionary, mission: Dictionary) -> Array:
	var aircraft: Array = AirBases.active_at(state, str(mission.get("side", "")), mission.get("target", {}))
	var result: Array = []
	for flight: Dictionary in mission.get("flights", []):
		for piece: Dictionary in aircraft:
			if str(piece.get("id", "")) == str(flight.get("id", "")):
				result.append(piece)
				break
	return result


static func _flown_ids(state: Dictionary) -> Dictionary:
	var used := {}
	var cursor: Dictionary = state.get("cursor", {})
	for record: Dictionary in (state.get("airHistory", []) as Array):
		if int(record.get("turn", -1)) != int(cursor.get("turn", -1)) \
				or str(record.get("phasing", "")) != str(cursor.get("phasing", "")) \
				or str(record.get("phase", "")) != str(cursor.get("phase", "")):
			continue
		for flight: Dictionary in record.get("flights", []):
			used[str(flight.get("id", ""))] = true
	return used


## OCS 10.0e / scorpionRegularBarrageTargets：本阶段已被常规炮击占用的格。
static func _regular_targets(state: Dictionary) -> Dictionary:
	var targets := {}
	var cursor: Dictionary = state.get("cursor", {})
	for entry: Dictionary in (state.get("barrageHistory", []) as Array):
		if int(entry.get("turn", -1)) != int(cursor.get("turn", -1)) \
				or str(entry.get("phasing", "")) != str(cursor.get("phasing", "")) \
				or str(entry.get("phase", "")) != str(cursor.get("phase", "")):
			continue
		var air: Variant = entry.get("air")
		if air is Dictionary and air.get("hipShoot") == true:
			continue
		targets[str(entry.get("target", ""))] = true
	for record: Dictionary in (state.get("airHistory", []) as Array):
		if int(record.get("turn", -1)) != int(cursor.get("turn", -1)) \
				or str(record.get("phasing", "")) != str(cursor.get("phasing", "")) \
				or str(record.get("phase", "")) != str(cursor.get("phase", "")):
			continue
		if str(MISSION_SEGMENTS.get(str(record.get("kind", "")), "")) != "barrage":
			continue
		var target: Variant = record.get("target")
		if target is Dictionary and str(target.get("kind", "")) == "hex":
			targets[str(target.get("hex", ""))] = true
	return targets


static func _enemy_base(state: Dictionary, side: String, hex: String) -> bool:
	for base: Dictionary in (state.get("airBases", []) as Array):
		if str(base.get("side", "")) == side and str(base.get("hex", "")) == hex:
			return true
	return false


static func _friendly_base_at(state: Dictionary, side: String, target: Dictionary) -> bool:
	for base: Dictionary in AirBases.friendly_bases(state, side):
		if AirBases.at_base(base, target):
			return true
	return false


static func _has_headquarters(state: Dictionary, hex: String) -> bool:
	for unit_id: String in (state.get("units", {}) as Dictionary):
		var unit: Dictionary = state.get("units", {})[unit_id]
		if str(unit.get("hex", "")) == hex and unit.get("headquarters") != null:
			return true
	return false


static func _move_piece(state: Dictionary, id: String, location: Variant) -> Dictionary:
	var pieces: Array = []
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if str(piece.get("id", "")) == id:
			var moved: Dictionary = piece.duplicate(true)
			moved["location"] = (location as Dictionary).duplicate(true)
			pieces.append(moved)
		else:
			pieces.append(piece)
	var next: Dictionary = state.duplicate(true)
	next["pieces"] = pieces
	return next


static func _patch_piece(state: Dictionary, id: String, patch: Dictionary) -> Dictionary:
	var pieces: Array = []
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if str(piece.get("id", "")) == id:
			var patched: Dictionary = piece.duplicate(true)
			for key: Variant in patch:
				patched[key] = patch[key]
			pieces.append(patched)
		else:
			pieces.append(piece)
	var next: Dictionary = state.duplicate(true)
	next["pieces"] = pieces
	return next


static func _opponent(side: String) -> String:
	return "soviet" if side == "axis" else "axis"


static func _acting_side(cursor: Dictionary) -> String:
	var phasing := str(cursor.get("phasing", ""))
	if str(cursor.get("phase", "")) != "reaction":
		return phasing
	return _opponent(phasing)

