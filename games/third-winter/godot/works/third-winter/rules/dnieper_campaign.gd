extends RefCounted

## 剧本 01 战役回合的原生状态机：预回合天气/事件、飞机整备关闭、增援开局与日程段。
## 对照 src/match/campaign-pre-turn.ts、src/ttw/campaign/random-events.ts 与 campaign-weather.ts。
## 日程段之后的补给表/补员/移动仍未迁移。

const CommandLog := preload("res://scripts/core/command_log.gd")
const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const CampaignWeather := preload("res://works/third-winter/rules/campaign_weather.gd")
const DnieperReinforcement := preload("res://works/third-winter/rules/dnieper_reinforcement.gd")
const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")
const DnieperVolga := preload("res://works/third-winter/rules/dnieper_volga.gd")
const DnieperFuel := preload("res://works/third-winter/rules/dnieper_fuel.gd")
const DnieperSupplyStage := preload("res://works/third-winter/rules/dnieper_supply_stage.gd")
const DnieperReaction := preload("res://works/third-winter/rules/dnieper_reaction.gd")
const DnieperCombat := preload("res://works/third-winter/rules/dnieper_combat.gd")
const DnieperSetup := preload("res://works/third-winter/rules/dnieper_setup.gd")
const DnieperOverrun := preload("res://works/third-winter/rules/dnieper_overrun.gd")
const DnieperKampfgruppe := preload("res://works/third-winter/rules/dnieper_kampfgruppe.gd")
const DnieperFortress := preload("res://works/third-winter/rules/dnieper_fortress.gd")
const DnieperEvents := preload("res://works/third-winter/rules/dnieper_events.gd")
const DnieperInitiative := preload("res://works/third-winter/rules/dnieper_initiative.gd")
const DnieperVictory := preload("res://works/third-winter/rules/dnieper_victory.gd")
const ReplacementBank := preload("res://works/third-winter/rules/dnieper_replacement_bank.gd")
const FrontBarrage := preload("res://works/third-winter/rules/dnieper_front_barrage.gd")

const DNEPER := "01-dnepr-battles"
const SEAT := "soviet"
const DATE := "1943-09-26"
const SKIP_SUPPLY := "skip-campaign-supply-tables"
const SKIP_REPLACEMENTS := "skip-campaign-replacement-tables"


static func create_record(facts: Dictionary, seed: float, campaign_data: Dictionary = {}) -> Dictionary:
	var scenario_id := str(facts.get("scenarioId", DNEPER))
	var date := str(facts.get("date", DATE))
	var opening := {
		"seat": SEAT,
		"rng": {},
		"units": facts.units,
		"pieces": facts.pieces,
		"lossChoices": facts.get("lossChoices", []),
		"drawnAlerts": [],
		"availableAlerts": [],
		"dumps": facts.dumps,
		"airBases": facts.get("airBases", []),
		"hedgehogs": facts.get("hedgehogs", []),
		"fortresses": facts.get("fortresses", []),
		"rvgkMarkers": facts.get("rvgkMarkers", []),
		"railheads": facts.get("railheads", []),
		"hexControl": facts.get("hexControl", {}),
		"weather": facts.get("weather", {"ground": "dry", "flight": "normal"}),
		"first": facts.get("first", SEAT),
	}
	var state := {
		"kind": "campaign",
		"turn": 1,
		"when": {"date": date, "scenarioId": scenario_id},
		"opening": opening,
		"cursor": {"phase": "setup"},
		"setup": {"done": {"axis": false, "soviet": false}},
		"rng": Rng.create_rng_state(seed),
		"weather": null,
		"weatherHistory": CampaignWeather.initial_history(),
		"preTurnRolls": [],
		"ferries": [],
		"supplyDumps": _opening_dumps(facts.get("dumps", {})),
		"campaign": {
			"replacementPools": ReplacementBank.initial(campaign_data.get("replacementPools", {})),
			"fronts": (campaign_data.get("fronts", []) as Array).duplicate(true),
			"barrageMarkers": (campaign_data.get("barrageMarkers", []) as Array).duplicate(true),
			"vp": DnieperVictory.initial(int(facts.get("vp", 0)), campaign_data.get("vp", {}))},
		"totalTurns": int(facts.get("turns", 63)),
	}
	return Result.success(CommandLog.create_record(state))


## 初设补给堆与战役层 side→格→T 记账同源；空表会让后续补给规则看不到开局存量。
static func _opening_dumps(dumps: Dictionary) -> Dictionary:
	var result := {"axis": {}, "soviet": {}}
	for _id: String in dumps:
		var dump: Variant = dumps[_id]
		if not dump is Dictionary:
			continue
		var side := str((dump as Dictionary).get("side", ""))
		var hex := str((dump as Dictionary).get("hex", ""))
		if (side != "axis" and side != "soviet") or hex == "":
			continue
		result[side][hex] = int(result[side].get(hex, 0)) + int((dump as Dictionary).get("tokens", 0))
	return result


static func submit(record: Dictionary, seat: String, command: Dictionary, data: Dictionary = {}) -> Dictionary:
	return CommandLog.accept_command(record, seat, command,
		func(state: Dictionary, actor: String, action: Dictionary) -> Dictionary:
			var settled := apply(state, actor, action, data)
			if settled.ok and settled.value.get("cursor", {}).get("phase") != "ended":
				var winner := DnieperVictory.sudden_death(DnieperVictory.score(settled.value))
				if winner != "":
					settled.value = DnieperVictory.finish(settled.value, winner, "sudden-death")
			return settled)


## 只接预回合、飞机整备关闭、增援与移动；后续阶段仍未迁移。
static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	var kind := str(action.get("type", ""))
	var cursor: Dictionary = state.get("cursor", {})
	match kind:
		FrontBarrage.ASSIGN:
			return FrontBarrage.assign(state, actor, action, data)
		FrontBarrage.PLACE:
			return FrontBarrage.place(state, actor, action, data)
		FrontBarrage.CLOSE:
			return FrontBarrage.close(state, actor, data)
	if kind in [SKIP_SUPPLY, SKIP_REPLACEMENTS]:
		return _skip_first_turn_tables(state, actor, kind, data)
	# TTW 2.4a 要塞宣布可在敌方移动段立即执行，故在阶段路由之前接管。
	if kind == DnieperFortress.TYPE_DECLARE:
		return DnieperFortress.apply(state, actor, action, data)
	# OCS 8.0 突袭与 TTW 2.4e KG 反应跨阶段（移动/反应/进击），在阶段路由之前接管。
	if kind == DnieperOverrun.TYPE_OVERRUN:
		return DnieperOverrun.apply(state, actor, action, data,
			str(cursor.get("phase", "")) == "reaction")
	if kind in [DnieperKampfgruppe.TYPE_ROLL, DnieperKampfgruppe.TYPE_CLAIM,
			DnieperKampfgruppe.TYPE_SUPPLY]:
		return DnieperKampfgruppe.apply(state, actor, action, data)
	# TTW 1.5/1.5a：渡口操作由舟桥模块按移动阶段校验，不随阶段路由落到战斗。
	if kind in [DnieperVolga.TYPE_DEPLOY_FERRY, DnieperVolga.TYPE_REMOVE_FERRY]:
		return DnieperMovement.apply(state, actor, action, data)
	if str(cursor.get("phase", "")) == "setup":
		return DnieperSetup.apply(state, actor, action, data)
	if str(cursor.get("phase", "")) == "aircraft-refit":
		return _complete_refit(state, actor, kind, data)
	if str(cursor.get("phase", "")) == "reinforcement":
		if str(state.get("reinforcement", {}).get("stage", "")) in ["ordinary", "closing"]:
			return DnieperReinforcement.apply(state, actor, action, data)
		return _reinforcement(state, actor, kind)
	if str(cursor.get("phase", "")) == "movement":
		if state.get("movementSegment") == "barrage" and kind in [
				DnieperCombat.TYPE_BARRAGE, DnieperCombat.TYPE_BARRAGE_TERRAIN, DnieperCombat.TYPE_BARRAGE_LOSS]:
			return DnieperCombat.apply(state, actor, action, data)
		if kind == "fuel-campaign-unit":
			return DnieperFuel.apply(state, actor, action, data)
		return DnieperMovement.apply(state, actor, action, data)
	if str(cursor.get("phase", "")) == "supply":
		return DnieperSupplyStage.apply(state, actor, action, data)
	if str(cursor.get("phase", "")) == "reaction":
		return DnieperReaction.apply(state, actor, action, data)
	if str(cursor.get("phase", "")) in ["combat", "exploitation", "cleanup"]:
		return DnieperCombat.apply(state, actor, action, data)
	if str(cursor.get("phase", "")) != "pre-turn":
		return Result.failure("campaign_preturn_closed", "预回合已经结束")
	match kind:
		"determine-campaign-weather":
			return _weather(state, data)
		"roll-campaign-event":
			return _event(state)
		DnieperEvents.TYPE_RESOLVE:
			return DnieperEvents.apply(state, actor, action, data)
		DnieperInitiative.TYPE_ROLL, DnieperInitiative.TYPE_ELECT:
			return DnieperInitiative.apply(state, actor, action, data)
		_:
			return Result.failure("campaign_action_unavailable", "这项战役操作尚未迁移")


## 第 1 回合剧本固定先手，直接整备；第 2 回合起先进入先手判定（OCS 2.3）。
static func _after_event_cursor(state: Dictionary) -> Dictionary:
	var first := str(state.get("cursor", {}).get("first",
		state.get("opening", {}).get("first", SEAT)))
	if int(state.get("turn", 1)) <= 1:
		return {"first": first, "phasing": first, "phase": "aircraft-refit"}
	return {"first": first, "phasing": first, "phase": "pre-turn", "segment": "initiative"}


static func _complete_refit(state: Dictionary, actor: String, kind: String, data: Dictionary) -> Dictionary:
	if kind != "complete-campaign-refit":
		return Result.failure("campaign_action_unavailable", "这项战役操作尚未迁移")
	var cursor: Dictionary = state.cursor
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_refit_wrong_side", "只有当前行动方可以结束飞机整备")
	var next: Dictionary = state.duplicate(true)
	next.cursor = {"first": str(cursor.first), "phasing": str(cursor.phasing), "phase": "reinforcement"}
	next.reinforcement = {"stage": "opening"}
	FrontBarrage.recover(next, actor, data)
	next.erase("refittedBases")
	return Result.success(next)


## 01 的可选初设已由导出包按预设落盘，本版开局阶段没有待决义务。
## 只关闭开局窗口进入常规增援；日程段由 DnieperReinforcement 接管。
static func _reinforcement(state: Dictionary, actor: String, kind: String) -> Dictionary:
	if kind != "complete-campaign-reinforcement-opening":
		return Result.failure("campaign_action_unavailable", "这项战役操作尚未迁移")
	var cursor: Dictionary = state.cursor
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_reinforcement_wrong_side", "只有当前行动方可以关闭增援开局")
	if str(state.get("reinforcement", {}).get("stage", "")) != "opening":
		return Result.failure("campaign_reinforcement_opening_closed", "增援开局已经关闭")
	var next: Dictionary = state.duplicate(true)
	next.reinforcement = {"stage": "ordinary",
		"window": {"settledOrders": [], "segment": "scheduled", "rolls": []}}
	return Result.success(next)


static func _weather(state: Dictionary, data: Dictionary = {}) -> Dictionary:
	var cursor: Dictionary = state.cursor
	if str(cursor.get("segment", "")) != "weather":
		return Result.failure("campaign_weather_not_due", "当前不是天气判定步骤")
	var date_parts: PackedStringArray = str(state.when.date).split("-")
	var date := {"month": int(date_parts[1]), "day": int(date_parts[2])}
	var opening: Dictionary = state.get("opening", {})
	# 剧本规定的天气只用于第 1 回合；之后按 TTW 1.4b/1.8 表掷骰。
	var prescribed: Dictionary = opening.get("weather", {}) if int(state.get("turn", 1)) == 1 else {}
	var holder := {"rng": state.get("rng", {}), "rolls": (state.get("preTurnRolls", []) as Array).duplicate(true)}
	var turn := int(state.get("turn", 1))
	var throw := func(check: String) -> int:
		var drawn := _roll_check(holder.rng, holder.rolls, turn, check)
		if not drawn.get("ok", false):
			return 0
		holder.rng = drawn.value.rng
		return int(drawn.value.value)
	var resolved := CampaignWeather.resolve(date, state.get("weatherHistory", {}), throw, prescribed, "")
	if not resolved.get("ok", false):
		return Result.failure(str(resolved.get("reason", "weather-unavailable")), "天气判定失败")
	var next: Dictionary = state.duplicate(true)
	next["rng"] = holder.rng
	next["preTurnRolls"] = holder.rolls
	next.weather = resolved.weather
	next.weatherHistory = resolved.state
	if resolved.removeFerries:
		next.ferries = []
	# C-21 的“下回合自动先手”在回合初生效。
	if next.has("initiativeAutoNext"):
		next["initiativeAuto"] = str(next.initiativeAutoNext)
		next.erase("initiativeAutoNext")
	if resolved.endGame:
		# 1.8 只写立即结束；剧本 01 指定按 5.0 的 campaign VP 判定胜负。
		var winner := DnieperVictory.result_for(DnieperVictory.score(next))
		next = DnieperVictory.finish(next, winner, "april-mud")
	else:
		# 剧本 04 不用随机事件；数据层显式关闭时直接跳到事件后的正式步骤。
		if bool(data.get("view", {}).get("scenario", {}).get("randomEvents", true)):
			next.cursor.segment = "random-event"
		else:
			next.cursor = _after_event_cursor(next)
	return Result.success(next)


static func _event(state: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.cursor
	if str(cursor.get("segment", "")) != "random-event" or cursor.has("event"):
		return Result.failure("campaign_event_not_due", "当前不是随机事件判定步骤")
	var next: Dictionary = state.duplicate(true)
	var rng: Dictionary = next.rng
	var rolls: Array = next.preTurnRolls
	var category := _roll_check(rng, rolls, int(next.turn), "event-category")
	if not category.ok:
		return category
	rng = category.value.rng

	if int(category.value.value) == 6:
		next.rng = rng
		next.preTurnRolls = rolls
		next.cursor = _after_event_cursor(next)
		return Result.success(next)

	var first_code := _roll_check(rng, rolls, int(next.turn), "event-code")
	if not first_code.ok:
		return first_code
	rng = first_code.value.rng
	var second_code := _roll_check(rng, rolls, int(next.turn), "event-code")
	if not second_code.ok:
		return second_code
	rng = second_code.value.rng
	next.rng = rng
	next.preTurnRolls = rolls
	next.cursor["event"] = {"table": "rare" if int(category.value.value) == 5 else "common",
		"code": 10 * int(first_code.value.value) + int(second_code.value.value)}
	return Result.success(next)


## 连续同 check 的掷骰合并成一条 preTurnRolls，格式对齐 TS preTurnDice。
static func _roll_check(rng: Dictionary, rolls: Array, turn: int, check: String) -> Dictionary:
	var before := int(rng.drawCount)
	var draw := Rng.roll_die(rng)
	if not draw.ok:
		return draw
	var next_rng: Dictionary = draw.value.rng
	var face := int(draw.value.value)
	if not rolls.is_empty() and str(rolls.back().check) == check:
		var previous: Dictionary = rolls.back()
		previous.dice.faces.append(face)
		previous.dice.count += 1
		previous.dice.total += face
		previous.after = int(next_rng.drawCount)
	else:
		rolls.append({
			"turn": turn, "phase": "pre-turn", "segment": "random-event",
			"check": check, "before": before, "after": int(next_rng.drawCount),
			"dice": {"faces": [face], "count": 1, "total": face},
		})
	return Result.success({"rng": next_rng, "value": face})


## TTW S02 p.11：26 Jan 双方不掷普通补给表与补员表；盘面 SP 已就位。
## 数据缺口不补，只把“本回合跳过”做成可执行动作；其他剧本无 firstTurnSkips 即不出现。
static func first_turn_skip(data: Dictionary, state: Dictionary, which: String) -> bool:
	if int(state.get("turn", 1)) != 1:
		return false
	var scenario: Variant = data.get("view", {}).get("scenario", {})
	if not scenario is Dictionary:
		return false
	var skips: Variant = (scenario as Dictionary).get("firstTurnSkips", {})
	return skips is Dictionary and bool((skips as Dictionary).get(which, false))


static func _skip_first_turn_tables(state: Dictionary, actor: String, kind: String, data: Dictionary) -> Dictionary:
	var which := "supply" if kind == SKIP_SUPPLY else "replacements"
	if not first_turn_skip(data, state, which):
		return Result.failure("campaign_skip_not_due", "本回合不适用剧本跳表")
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reinforcement" or str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_skip_not_due", "只有当前行动方在增援阶段可以跳表")
	var window: Dictionary = state.get("reinforcement", {}).get("window", {})
	var segment := str(window.get("segment", ""))
	if kind == SKIP_SUPPLY:
		if segment != "supply" or window.get("supplyAward") != null:
			return Result.failure("campaign_skip_not_due", "当前不是尚未掷骰的补给段")
	else:
		if segment != "variable-replacements" or window.get("replacementAward") != null:
			return Result.failure("campaign_skip_not_due", "当前不是尚未掷骰的补员段")
	var next: Dictionary = state.duplicate(true)
	if kind == SKIP_SUPPLY:
		next.reinforcement.window.supplyAward = {"status": "skipped", "pools": [],
			"grossTokens": 0, "tokensToPlace": 0, "skippedBy": "TTW S02 p.11"}
		next.reinforcement.window.segment = "variable-replacements"
	else:
		next.reinforcement.window.replacementAward = {"skipped": true, "skippedBy": "TTW S02 p.11"}
		next.reinforcement.window.specialReplacements = []
		next.reinforcement.window.segment = "rebuild-consolidate"
	return Result.success(next)
