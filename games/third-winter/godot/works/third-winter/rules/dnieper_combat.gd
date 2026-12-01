extends RefCounted

## 剧本 01 战斗阶段（OCS 2.2 F）：射击段的地面炮击 + 地面战斗 + 收口进进击段。
## 对照 campaign-barrage.ts、campaign-combat.ts、campaign-combat-losses.ts 与 08 的七步状态机。
## 本版口径：
## - 炮击只接地面火炮（定义 combatStats/moveStats.barrage），费用从单个具象堆直取；
## - 地面战斗沿用 08 的 CRT 掷骰（surprise→shift→combat），守方补给按有补给处理，
##   战斗选项（o）一律按额外步损结算，撤退窗口尚未迁移；
## - 损失经 dnieper_combat_losses 落账（4.6 折算、HQ VP/恢复掷骰）。

const Result := preload("res://scripts/core/result.gd")
const Crt := preload("res://scripts/rules/series/crt.gd")
const SeriesLossOrder := preload("res://scripts/rules/series/combat_loss_order.gd")
const CombatRolls := preload("res://works/third-winter/rules/combat_rolls.gd")
const CombatResult := preload("res://works/third-winter/rules/combat_result.gd")
const CombatTerrain := preload("res://works/third-winter/rules/combat_terrain.gd")
const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")
const DnieperVolga := preload("res://works/third-winter/rules/dnieper_volga.gd")
const DnieperFlak := preload("res://works/third-winter/rules/dnieper_flak.gd")
const DnieperFortress := preload("res://works/third-winter/rules/dnieper_fortress.gd")
const DnieperPosture := preload("res://works/third-winter/rules/dnieper_posture.gd")
const DnieperSupply := preload("res://works/third-winter/rules/dnieper_supply.gd")
const Losses := preload("res://works/third-winter/rules/dnieper_combat_losses.gd")
const DnieperVictory := preload("res://works/third-winter/rules/dnieper_victory.gd")
const FrontBarrage := preload("res://works/third-winter/rules/dnieper_front_barrage.gd")

const TYPE_SEGMENT := "complete-campaign-late-segment"
const TYPE_END := "complete-campaign-combat"
const TYPE_BARRAGE := "declare-campaign-barrage"
const TYPE_BARRAGE_TERRAIN := "choose-campaign-barrage-terrain"
const TYPE_BARRAGE_LOSS := "assign-campaign-barrage-loss"
const TYPE_DECLARE := "declare-campaign-combat"
const TYPE_RESOLVE := "resolve-campaign-combat"
const TYPE_ADVANCE := "advance-campaign-combat"
const TYPE_EXPLOIT_END := "complete-campaign-exploitation"
const TYPE_CLEANUP_END := "complete-campaign-cleanup"
const TYPE_MOVE := "move-campaign-ground"
const TYPE_RELEASE := "release-campaign-reserve"
const TYPE_DEFENDER_OPTION := "settle-campaign-combat-defender"

const SEGMENTS := {
	"reaction": ["movement", "shooting"],
	"combat": ["shooting", "ground-combat"],
	"exploitation": ["movement", "shooting", "ground-combat"],
}
const BARRAGE_PHASES := ["reaction", "combat", "exploitation"]


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	var kind := str(action.get("type", ""))
	match kind:
		TYPE_SEGMENT:
			return _complete_segment(state, actor, action)
		TYPE_END:
			return _complete_phase(state, actor)
		TYPE_BARRAGE:
			return _declare_barrage(state, actor, action, data)
		TYPE_BARRAGE_TERRAIN:
			return _barrage_terrain(state, actor, action, data)
		TYPE_BARRAGE_LOSS:
			return _barrage_loss(state, actor, action)
		TYPE_DECLARE:
			return _declare_combat(state, actor, action, data)
		TYPE_RESOLVE:
			return _resolve_combat_result(state, actor, action, data)
		TYPE_ADVANCE:
			return _advance_combat(state, actor, data)
		TYPE_EXPLOIT_END:
			return _complete_exploitation(state, actor)
		TYPE_CLEANUP_END:
			return _complete_cleanup(state, actor)
		TYPE_MOVE:
			return DnieperMovement.apply(state, actor, action, data, false)
		TYPE_RELEASE:
			return _release_exploit_reserve(state, actor, action)
		TYPE_DEFENDER_OPTION:
			return _resolve_combat_result(state, actor, action, data)
		_:
			return Result.failure("campaign_action_unavailable", "这项战斗阶段操作尚未迁移")


## OCS 5.7b：进击阶段也可释放本方预备，本阶段按全 MA 移动。
static func _release_exploit_reserve(state: Dictionary, actor: String, action: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "exploitation" \
			or str(state.get("lateTurnSegment", "")) != "movement":
		return Result.failure("campaign_release_phase", "当前不是进击移动段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_release_wrong_side", "只有行动方可以释放本方预备")
	var unit_id := str(action.get("unitId", ""))
	var unit: Dictionary = state.get("opening", {}).get("units", {}).get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != actor or not unit.has("reserve"):
		return Result.failure("campaign_release_reserve", "请选择本方的预备算子")
	if unit.get("disorganized", false) == true:
		return Result.failure("campaign_release_dg", "混乱算子不能释放预备")
	var next: Dictionary = state.duplicate(true)
	next.opening.units[unit_id].erase("reserve")
	next.opening.units[unit_id]["released"] = true
	return Result.success(next)


## 图表 p1：射击段结束进入地面战斗段；战斗阶段收口推进到进击。
static func _complete_segment(state: Dictionary, actor: String, action: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	if not SEGMENTS.has(phase):
		return Result.failure("campaign_segment_phase", "当前阶段没有战斗环节")
	if DnieperMovement.acting_side(cursor) != actor:
		return Result.failure("campaign_segment_wrong_side", "该方不能推进当前战斗环节")
	var segment := str(action.get("segment", ""))
	var sequence: Array = SEGMENTS[phase]
	var index := sequence.find(str(state.get("lateTurnSegment", ""))) + 1
	if index <= 0 or index >= sequence.size() or sequence[index] != segment:
		return Result.failure("campaign_segment_order", "战斗环节顺序不合法")
	if state.get("barrage") != null or state.get("combat") != null:
		return Result.failure("campaign_segment_pending", "先结算待决的炮击或战斗")
	var next: Dictionary = state.duplicate(true)
	next.lateTurnSegment = segment
	return Result.success(next)


static func _complete_phase(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "combat":
		return Result.failure("campaign_combat_closed", "当前不是战斗阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_combat_wrong_side", "只有行动方可以结束战斗阶段")
	if str(state.get("lateTurnSegment", "")) != "ground-combat":
		return Result.failure("campaign_combat_segment_open", "先结束射击段")
	if state.get("barrage") != null or state.get("combat") != null:
		return Result.failure("campaign_combat_pending", "先结算待决的炮击或战斗")
	var next: Dictionary = state.duplicate(true)
	next.erase("combatTargets")
	next.erase("combatAttackers")
	next.erase("barrageHistory")
	next["groundMovement"] = _origins_snapshot(next.get("opening", {}).get("units", {}))
	next.lateTurnSegment = "movement"
	next.cursor = {"first": str(cursor.get("first", actor)), "phasing": actor, "phase": "exploitation"}
	return Result.success(next)


## 进击段收口：进击没有可移动单位时也可直接结束（exploit 标记尚未由战斗结果产生）。
static func _complete_exploitation(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "exploitation":
		return Result.failure("campaign_exploitation_closed", "当前不是进击阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_exploitation_wrong_side", "只有行动方可以结束进击阶段")
	if str(state.get("lateTurnSegment", "")) != "ground-combat":
		return Result.failure("campaign_exploitation_segment_open", "先进击射击/地面战斗段")
	if state.get("combat") != null or state.get("barrage") != null:
		return Result.failure("campaign_exploitation_pending", "先结算待决的炮击或战斗")
	var next: Dictionary = state.duplicate(true)
	next.erase("combatTargets")
	next.erase("combatAttackers")
	next.erase("barrageHistory")
	next.erase("groundMovement")
	next.erase("lateTurnSegment")
	next.cursor = {"first": str(cursor.get("first", actor)), "phasing": actor, "phase": "cleanup"}
	return Result.success(next)


## 清整（OCS 13.8/12.5b）：解除 DG、清油料与阶段账本，然后换手或进下一回合。
static func _complete_cleanup(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "cleanup":
		return Result.failure("campaign_cleanup_closed", "当前不是清整阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_cleanup_wrong_side", "只有行动方可以结束清整阶段")
	var first := str(cursor.get("first", "soviet"))
	var phasing := str(cursor.get("phasing", first))
	var next: Dictionary = state.duplicate(true)
	# OCS 13.8/12.5b：只清理本方 DG、油料与进击标记；对方的标记留到其本方清理。
	for id: String in next.get("opening", {}).get("units", {}):
		var unit: Dictionary = next.opening.units[id]
		if str(unit.get("side", "")) != phasing:
			continue
		unit.erase("disorganized")
		unit.erase("fueled")
		unit.erase("exploit")
		unit.erase("exploitRating")
	next.erase("combatTargets")
	next.erase("combatAttackers")
	next.erase("barrageHistory")
	next.erase("groundMovement")
	next.erase("lateTurnSegment")
	next.erase("movementSegment")
	DnieperVictory.settle_cleanup(next, actor)
	var sudden := DnieperVictory.sudden_death(DnieperVictory.score(next))
	if sudden != "":
		return Result.success(DnieperVictory.finish(next, sudden, "sudden-death"))
	if phasing == first:
		# 第一玩家清理后交给第二玩家：从飞机整备开始，不跳增援与补给。
		next.cursor = {"first": first, "phasing": _opponent(first), "phase": "aircraft-refit"}
	else:
		# 第二玩家清理后进回合末，下一回合重新从天气判定开始。
		# TTW 5.0：第 63 回合（1944-04-26）打完即按 VP 判定胜负。
		if int(next.get("turn", 1)) >= int(next.get("totalTurns", 63)):
			var winner := DnieperVictory.result_for(DnieperVictory.score(next))
			return Result.success(DnieperVictory.finish(next, winner, "turn-63"))
		next["turn"] = int(next.get("turn", 1)) + 1
		# 事件给的 KG 修正只作用于本回合。
		next.erase("kgReactionModifier")
		var when_value: Variant = next.get("when")
		if when_value is Dictionary:
			var date := str((when_value as Dictionary).get("date", ""))
			if date != "":
				next.when.date = _next_date(date)
		next.erase("weather")
		next.cursor = {"first": first, "phasing": first, "phase": "pre-turn", "segment": "weather"}
	return Result.success(next)


# ── 地面炮击（OCS 10.0） ──────────────────────────────────────────

static func _declare_barrage(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	if action.get("aircraft") is Array and not (action.get("aircraft") as Array).is_empty():
		# 14.7a：空军不能与火炮/舰炮合并成一次炮击。
		if action.get("batteries") is Array and not (action.get("batteries") as Array).is_empty():
			return Result.failure("barrage_mix", "空军炮击不能与火炮合并")
		return _declare_air_barrage(state, actor, action, data)
	var cursor: Dictionary = state.get("cursor", {})
	var front_volley := FrontBarrage.window_open(state, actor)
	if not front_volley and (not BARRAGE_PHASES.has(str(cursor.get("phase", ""))) \
			or DnieperMovement.acting_side(cursor) != actor):
		return Result.failure("barrage_phase", "当前阶段不能炮击")
	if not front_volley and str(state.get("lateTurnSegment", "")) != "shooting":
		return Result.failure("barrage_segment", "炮击只在射击段进行")
	if front_volley and FrontBarrage.active(state).is_empty():
		return Result.failure("front_barrage_marker", "先在目标格放置就绪的方面军炮兵标记")
	if state.get("barrage") != null or state.get("combat") != null:
		return Result.failure("barrage_pending", "先结算当前炮击")
	var target := str(action.get("target", ""))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var defender := _opponent(actor)
	var defenders := []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) == defender and unit.get("combat") == true and str(unit.get("hex", "")) == target:
			defenders.append(id)
	if target == "" or defenders.is_empty():
		return Result.failure("barrage_target", "目标格没有敌方战斗单位")
	if _phase_barraged(state, target):
		return Result.failure("barrage_target_used", "该格本阶段已经炮击过")
	var raw_batteries: Variant = action.get("batteries")
	if not raw_batteries is Array or (raw_batteries as Array).is_empty():
		return Result.failure("barrage_battery", "至少选择一门火炮")
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	# OCS 10.0b：无合格观察员不是禁止，而是炮击表 -3 列。
	var spotter := _has_spotter(state, actor, target, neighbors)
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var batteries := []
	var origins := []
	var seen := {}
	var volley := 0.0
	for raw: Variant in raw_batteries:
		if not raw is Dictionary:
			return Result.failure("barrage_battery", "火炮格式不正确")
		var battery: Dictionary = raw
		var unit_id := str(battery.get("unitId", ""))
		if unit_id == "" or seen.has(unit_id):
			return Result.failure("barrage_battery", "火炮不能重复或为空")
		seen[unit_id] = true
		var unit: Dictionary = units.get(unit_id, {})
		if unit.is_empty() or str(unit.get("side", "")) != actor or unit.get("combat") != true:
			return Result.failure("barrage_battery", "火炮必须是本方地面单位：%s" % unit_id)
		# OCS 5.7：预备单位未释放前不能炮击；7.0a：反应阶段只有已释放预备中的炮兵。
		if unit.has("reserve"):
			return Result.failure("barrage_reserve", "预备单位不能炮击：%s" % unit_id)
		if front_volley and (str(unit.get("mode", "combat")) != "combat" or unit.get("disorganized") == true \
				or unit.get("exploit") == true):
			return Result.failure("front_barrage_mode", "免费炮击要求火炮处于战斗模式：%s" % unit_id)
		if str(cursor.get("phase", "")) == "reaction" and unit.get("released", false) != true:
			return Result.failure("barrage_reaction", "反应阶段只有已释放预备中的炮兵可以炮击：%s" % unit_id)
		var face := _face_stats(unit, definitions)
		var raw_strength: Variant = face.get("barrage")
		if not (raw_strength is int or raw_strength is float):
			return Result.failure("barrage_battery", "该单位没有炮击值：%s" % unit_id)
		var strength := float(raw_strength)
		var printed_range := int(face.get("range", -1))
		var hex := str(unit.get("hex", ""))
		if strength < 1 or printed_range < 0 or str(unit.get("mode", "combat")) == "strat":
			return Result.failure("barrage_battery", "该单位当前不能炮击：%s" % unit_id)
		if hex == "" or _distance(neighbors, hex, target, printed_range) > printed_range:
			return Result.failure("barrage_range", "目标超出射程：%s" % unit_id)
		var printed_re := maxi(1, int(unit.get("printedRe", 1)))
		var independent := str(unit.get("side", "")) == "soviet" and printed_re > 1
		var used := _used_re(state, unit_id)
		var available := (int(unit.get("printedSteps", 1)) - int(unit.get("stepsLost", 0))) if independent else 1
		available -= used
		var firing := int(battery.get("re", available))
		if firing < 1 or firing > available:
			return Result.failure("barrage_re", "可用发射 RE 不足：%s" % unit_id)
		volley += strength * float(firing) / float(printed_re if independent else 1)
		batteries.append({"unitId": unit_id, "re": firing})
		origins.append(hex)
	var positions: Array = []
	if front_volley:
		var area := FrontBarrage.check_volley(state, data, target, origins)
		if not area.ok:
			return area
		positions = area.value
	var table_res := _load_table("ocs-v43-barrage.json")
	if not table_res.get("ok", false):
		return table_res
	var table: Dictionary = table_res.value
	var column := _barrage_column(table, roundi(volley))
	if column < 0:
		return Result.failure("barrage_column", "炮击强度越界")
	var cost := 0 if front_volley else int((table.get("costs", []) as Array)[column])
	var next: Dictionary = state.duplicate(true)
	if front_volley:
		FrontBarrage.record_volley(next, target, positions)
	else:
		var paid := _pay_barrage(next, actor, action, data, batteries, cost)
		if not paid.ok:
			return paid
	var hedgehog := 0
	for marker: Dictionary in state.get("opening", {}).get("hedgehogs", []):
		if marker.get("hex") == target:
			hedgehog = int(marker.get("level", 0))
			break
	next["barrage"] = {"target": target, "defender": defender, "batteries": batteries,
		"strength": volley, "initialColumn": column, "cost": cost, "hedgehog": hedgehog}
	if front_volley:
		next.barrage["kind"] = "front"
	return Result.success(next)


static func _pay_barrage(state: Dictionary, actor: String, action: Dictionary,
		data: Dictionary, batteries: Array, cost: int) -> Dictionary:
	var supply: Variant = action.get("supply")
	if not supply is Dictionary:
		return Result.failure("barrage_supply", "炮击必须支付初始列费用")
	var source: Dictionary = (supply as Dictionary).get("source", {})
	var dump_hex := str(source.get("hex", ""))
	if str(source.get("kind", "")) != "dump" or dump_hex == "":
		return Result.failure("barrage_supply", "本版只支持从具象补给堆直取炮击费用")
	var network := DnieperSupply.network_for(state, data, actor)
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for battery: Dictionary in batteries:
		var unit: Dictionary = units[str(battery.unitId)]
		var mobility := str(unit.get("mobility", "leg"))
		if not network.can_use_dump(str(unit.get("hex", "")), dump_hex, mobility):
			return Result.failure("barrage_supply", "有火炮 trace 不到该补给堆")
	if not DnieperSupply.debit_dump(state, actor, dump_hex, cost):
		return Result.failure("barrage_supply", "补给堆不足以支付 %d T" % cost)
	return Result.success(state)


## OCS 10.2/14.7：空军炮击与地面火炮同表，无补给费用，最多四架；
## 结算后飞机立即转为 Inactive（本版不做 Flak/拦截与返航移动）。
static func _declare_air_barrage(state: Dictionary, actor: String, action: Dictionary,
		data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	# 10.0e-D：战斗阶段只有炮兵可以炮击。
	if str(cursor.get("phase", "")) == "combat":
		return Result.failure("barrage_air_phase", "战斗阶段只有炮兵可以炮击")
	if not BARRAGE_PHASES.has(str(cursor.get("phase", ""))) or DnieperMovement.acting_side(cursor) != actor:
		return Result.failure("barrage_phase", "当前阶段不能炮击")
	if str(state.get("lateTurnSegment", "")) != "shooting":
		return Result.failure("barrage_segment", "炮击只在射击段进行")
	if state.get("barrage") != null or state.get("combat") != null:
		return Result.failure("barrage_pending", "先结算当前炮击")
	var target := str(action.get("target", ""))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var defender := _opponent(actor)
	var defenders := []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) == defender and unit.get("combat") == true and str(unit.get("hex", "")) == target:
			defenders.append(id)
	if target == "" or defenders.is_empty():
		return Result.failure("barrage_target", "目标格没有敌方战斗单位")
	if _phase_barraged(state, target):
		return Result.failure("barrage_target_used", "该格本阶段已经炮击过")
	var raw_air: Array = action.get("aircraft")
	if raw_air.size() > 4:
		return Result.failure("barrage_aircraft", "单次空军炮击最多四架飞机")
	var pieces := _piece_index(state)
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var ids := []
	var strength := 0.0
	var short_range := true
	for raw: Variant in raw_air:
		var piece_id := _battery_id(raw)
		if piece_id == "" or ids.has(piece_id):
			return Result.failure("barrage_aircraft", "飞机名单重复或为空")
		var piece: Dictionary = pieces.get(piece_id, {})
		if piece.is_empty() or str(piece.get("kind", "")) != "aircraft" \
				or str(piece.get("side", "")) != actor or piece.get("active") != true:
			return Result.failure("barrage_aircraft", "只有本方现役飞机可以炮击：%s" % piece_id)
		# 10.0e-B：一架飞机每阶段只能轰炸一次。
		if _used_aircraft(state, piece_id):
			return Result.failure("barrage_aircraft", "该飞机本阶段已经炮击过：%s" % piece_id)
		var location: Variant = piece.get("location")
		if not location is Dictionary or str((location as Dictionary).get("kind", "")) != "hex":
			return Result.failure("barrage_aircraft", "该飞机不在机场：%s" % piece_id)
		var base_hex := str((location as Dictionary).get("hex", ""))
		var factor := _aircraft_bombing(piece, definitions)
		var range := _aircraft_range(piece, definitions)
		if factor <= 0:
			return Result.failure("barrage_aircraft", "该飞机没有轰炸值：%s" % piece_id)
		if base_hex == "" or _distance(neighbors, base_hex, target, range) > range:
			return Result.failure("barrage_range", "目标超出飞机航程：%s" % piece_id)
		if _distance(neighbors, base_hex, target, 10) > 10:
			short_range = false
		strength += factor
		ids.append(piece_id)
	var table_res := _load_table("ocs-v43-barrage.json")
	if not table_res.get("ok", false):
		return table_res
	var table: Dictionary = table_res.value
	var column := _barrage_column(table, roundi(strength))
	if column < 0:
		return Result.failure("barrage_column", "炮击强度越界")
	var next: Dictionary = state.duplicate(true)
	next["barrage"] = {"target": target, "defender": defender, "batteries": [],
		"aircraft": ids, "strength": strength, "initialColumn": column, "cost": 0,
		"hedgehog": 0, "kind": "air", "shortRange": short_range,
		# TTW 1.6a：目标格敌方战斗面高射炮每格只取一个最高印值（+1/+2）。
		"flakDrm": DnieperFlak.value_at(state, data, target, defender)}
	return Result.success(next)


static func _battery_id(raw: Variant) -> String:
	if raw is Dictionary:
		return str((raw as Dictionary).get("unitId", (raw as Dictionary).get("id", "")))
	return str(raw)


static func _piece_index(state: Dictionary) -> Dictionary:
	var index := {}
	for raw: Variant in state.get("opening", {}).get("pieces", []):
		if raw is Dictionary:
			index[str((raw as Dictionary).get("id", ""))] = raw
	return index


## 飞机受损后翻到减损面：取 moveStats 的轰炸值。
static func _aircraft_bombing(piece: Dictionary, definitions: Dictionary) -> float:
	var definition: Dictionary = definitions.get(str(piece.get("definition", "")), {})
	var key := "moveStats" if piece.get("reduced") == true else "combatStats"
	var stats: Variant = definition.get(key)
	if not stats is Dictionary:
		stats = definition.get("combatStats")
	if not stats is Dictionary:
		return 0.0
	var value: Variant = (stats as Dictionary).get("bombing")
	return float(value) if value is int or value is float else 0.0


static func _aircraft_range(piece: Dictionary, definitions: Dictionary) -> int:
	var definition: Dictionary = definitions.get(str(piece.get("definition", "")), {})
	var stats: Variant = definition.get("combatStats")
	if not stats is Dictionary:
		return 0
	var value: Variant = (stats as Dictionary).get("range")
	return int(value) if value is int or value is float else 0


static func _barrage_terrain(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var barrage: Variant = state.get("barrage")
	if not barrage is Dictionary:
		return Result.failure("barrage_missing", "当前没有待结算的炮击")
	var current: Dictionary = barrage
	if str(current.get("defender", "")) != actor or current.has("roll"):
		return Result.failure("barrage_terrain_order", "只有被炮击方选择地形")
	var target := str(current.get("target", ""))
	var terrains: Array = data.get("view", {}).get("mapGraph", {}).get("terrains", {}).get(target, [])
	var terrain := str(action.get("terrain", ""))
	if not terrains.has(terrain):
		return Result.failure("barrage_terrain", "该格没有此地形：%s" % terrain)
	var table_res := _load_table("ocs-v43-barrage.json")
	if not table_res.get("ok", false):
		return table_res
	var table: Dictionary = table_res.value
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var defender := str(current.get("defender", ""))
	var defenders := []
	var re_total := 0.0
	var formations := {}
	var strategic_target := false
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != defender or unit.get("combat") != true or str(unit.get("hex", "")) != target:
			continue
		defenders.append(id)
		if unit.get("mode") == "strat":
			strategic_target = true
		var re := float(unit.get("currentRe", unit.get("printedRe", 1)))
		var formation := str(unit.get("formation", ""))
		if formation == "":
			re_total += minf(re, 3.0)
		else:
			formations[formation] = float(formations.get(formation, 0.0)) + re
	for formation: String in formations:
		re_total += minf(float(formations[formation]), 3.0)
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var spotter := _has_spotter(state, _opponent(defender), target, neighbors)
	var shifts := _barrage_shifts(re_total, terrain, int(current.get("hedgehog", 0)), spotter)
	# OCS v4.3 炮击表：目标格任一单位处于战略模式即右移三列。
	if strategic_target:
		shifts += 3
	# 14.7c/10.2b：全部飞机都在起飞基地 10 格内时额外右移一列。
	if bool(current.get("shortRange", false)):
		shifts += 1
	var rolls := CombatRolls.new(state.get("rng", {}), {})
	var dice := rolls.two({"kind": "barrage"})
	if rolls.failed():
		return rolls.error
	if dice.size() != 2:
		return Result.failure("barrage_dice", "炮击须掷两骰")
	var adjusted := clampi(int(dice[0]) + int(dice[1]), 2, 12)
	var column := clampi(int(current.get("initialColumn", 0)) + shifts, 0,
		(table.get("columns", []) as Array).size() - 1)
	var code := _cell(table, adjusted - 2, column)
	var half_die := 0
	if code == "1/2" or code == "[1/2]":
		half_die = rolls.one({"kind": "barrage-half"})
		if rolls.failed():
			return rolls.error
	var loss := 0
	if code == "1/2" or code == "[1/2]":
		loss = 1 if half_die >= 4 else 0
	elif code in ["1", "2", "3"]:
		loss = int(code)
	var disorganize := code != "-"
	var next: Dictionary = state.duplicate(true)
	if disorganize:
		for id: String in defenders:
			_disorganize(next.opening.units[id])
	# 14.7b/10.2a：炮击结算后飞机立即转为 Inactive。
	if str(current.get("kind", "")) == "air":
		var pieces := _piece_index(next)
		for raw: Variant in current.get("aircraft", []):
			var piece_id := str(raw)
			if pieces.has(piece_id):
				(pieces[piece_id] as Dictionary)["active"] = false
	var steps_total := 0
	for id: String in defenders:
		steps_total += Losses.remaining(next.opening.units[id])
	var losses_due := mini(loss, steps_total)
	var settled_barrage: Dictionary = (current as Dictionary).duplicate(true)
	settled_barrage["roll"] = {"code": code, "column": column, "dice": dice, "shift": shifts,
		"halfDie": half_die, "loss": loss, "disorganize": disorganize}
	settled_barrage["lossesDue"] = losses_due
	settled_barrage["defenders"] = defenders
	next["rng"] = rolls.rng
	var history: Array = (next.get("barrageHistory", []) as Array).duplicate(true)
	history.append({"turn": int(next.get("turn", 1)),
		"phasing": str(next.get("cursor", {}).get("phasing", "")),
		"phase": str(next.get("cursor", {}).get("phase", "")),
		"target": target, "batteries": (current.get("batteries", []) as Array).duplicate(true),
		"aircraft": (current.get("aircraft", []) as Array).duplicate(true),
		"roll": settled_barrage.roll})
	next["barrageHistory"] = history
	if losses_due > 0:
		next["barrage"] = settled_barrage
	else:
		next.erase("barrage")
	return Result.success(next)


## OCS 9.11c：炮击损失由被炮击方自由分配到目标格内战斗单位，必须恰好分配。
static func _barrage_loss(state: Dictionary, actor: String, action: Dictionary) -> Dictionary:
	var barrage: Variant = state.get("barrage")
	if not barrage is Dictionary:
		return Result.failure("barrage_missing", "当前没有待分配的炮击损失")
	var current: Dictionary = barrage
	if str(current.get("defender", "")) != actor:
		return Result.failure("barrage_loss_side", "只有被炮击方分配损失")
	var allocation: Variant = action.get("allocation")
	if not allocation is Array or (allocation as Array).is_empty():
		return Result.failure("barrage_loss", "必须给出损失分配")
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var target := str(current.get("target", ""))
	var mapped := {}
	var total := 0
	for raw: Variant in allocation:
		if not raw is Dictionary:
			return Result.failure("barrage_loss", "损失分配格式不正确")
		var item: Dictionary = raw
		var unit_id := str(item.get("unitId", ""))
		var steps := int(item.get("steps", 0))
		var unit: Dictionary = units.get(unit_id, {})
		if unit.is_empty() or str(unit.get("side", "")) != actor or str(unit.get("hex", "")) != target:
			return Result.failure("barrage_loss", "只能分配目标格内本方单位：%s" % unit_id)
		if mapped.has(unit_id) or steps < 1 or steps > Losses.remaining(unit):
			return Result.failure("barrage_loss", "损失分配不合法：%s" % unit_id)
		mapped[unit_id] = steps
		total += steps
	if total != int(current.get("lossesDue", 0)):
		return Result.failure("barrage_loss", "必须恰好分配 %d 步损失" % int(current.get("lossesDue", 0)))
	var settled := Losses.apply(state, mapped)
	if not settled.ok:
		return settled
	var next: Dictionary = settled.value
	next.erase("barrage")
	return Result.success(next)


# ── 地面战斗（OCS 9.5–9.13；复用 08 的 CRT 掷骰） ─────────────────

static func _declare_combat(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	var overrun := bool(action.get("overrun", false))
	if overrun:
		# OCS 8.0：突袭在各类移动段宣告，按 9.2 序列结算。
		var phase_ok := false
		if phase == "movement":
			phase_ok = str(cursor.get("phasing", "")) == actor \
				and str(state.get("movementSegment", "")) == "movement"
		elif phase == "reaction":
			phase_ok = DnieperMovement.acting_side(cursor) == actor \
				and str(state.get("lateTurnSegment", "")) == "movement"
		elif phase == "exploitation":
			phase_ok = str(cursor.get("phasing", "")) == actor \
				and str(state.get("lateTurnSegment", "")) == "movement"
		if not phase_ok:
			return Result.failure("combat_phase", "当前移动段不能宣告突袭")
	else:
		if not (phase in ["combat", "exploitation"]) or DnieperMovement.acting_side(cursor) != actor:
			return Result.failure("combat_phase", "当前阶段不能宣告战斗")
		if str(state.get("lateTurnSegment", "")) != "ground-combat":
			return Result.failure("combat_segment", "地面战斗只在 ground-combat 段进行")
	if state.get("combat") != null or state.get("barrage") != null:
		return Result.failure("combat_pending", "先结算待决的炮击或战斗")
	var target := str(action.get("target", ""))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var defenders := []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != actor and unit.get("combat") == true and str(unit.get("hex", "")) == target:
			defenders.append(id)
	if target == "" or defenders.is_empty():
		return Result.failure("combat_defender_empty", "目标格没有敌方战斗单位")
	# 8.1d：同一格可在一阶段内被多次突袭，突袭不占用战斗阶段的攻击记录。
	if not overrun and (state.get("combatTargets", []) as Array).has(target):
		return Result.failure("combat_target_used", "该格本阶段已被攻击")
	var raw_attackers: Variant = action.get("attackers")
	if not raw_attackers is Array or (raw_attackers as Array).is_empty():
		return Result.failure("combat_attacker_empty", "战斗至少需要一枚攻方单位")
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var attackers := []
	var seen := {}
	for raw: Variant in raw_attackers:
		var unit_id := str(raw)
		if unit_id == "" or seen.has(unit_id):
			return Result.failure("combat_attacker", "攻方名单重复或为空")
		seen[unit_id] = true
		var unit: Dictionary = units.get(unit_id, {})
		if unit.is_empty() or str(unit.get("side", "")) != actor or unit.get("attackCapable") != true:
			return Result.failure("combat_attacker", "攻方单位资格不符：%s" % unit_id)
		# OCS 5.7：预备单位未释放前不能攻击。
		if unit.has("reserve"):
			return Result.failure("combat_reserve", "预备单位不能攻击：%s" % unit_id)
		if unit.get("mode") == "strat":
			return Result.failure("combat_strategic", "战略模式单位不能攻击：%s" % unit_id)
		if not overrun and (state.get("combatAttackers", []) as Array).has(unit_id):
			return Result.failure("combat_attacker", "该单位本阶段已经参战：%s" % unit_id)
		var hex := str(unit.get("hex", ""))
		if hex == "" or not (target in (neighbors.get(hex, []) as Array)):
			return Result.failure("combat_attacker", "攻方单位必须与目标格相邻：%s" % unit_id)
		# TTW 1.4c：跨伏尔加级河攻击的资格由桥况/渡口/冰面决定。
		if not DnieperVolga.attack_eligible(state, graph, actor, hex, target,
				str(unit.get("mobility", "leg"))):
			return Result.failure("combat_volga_crossing", "跨伏尔加级河攻击资格不符：%s" % unit_id)
		attackers.append(unit_id)
	# TTW 3.3d-B：战斗序列第 2 步后，对每个攻击堆免费打一次 12-16 栏守势炮击。
	# 缺 frontBoundaries/assignedArmyHqs 时 plan 为空，盘面与既有流程不变（D0）。
	var posture_barrages := DnieperPosture.plan_defensive_barrages(state, data, actor, attackers, defenders)
	var terrains: Array = data.get("view", {}).get("mapGraph", {}).get("terrains", {}).get(target, [])
	var terrain := str(action.get("terrain", ""))
	if terrain == "" and not terrains.is_empty():
		terrain = str(terrains[0])
	if not terrains.has(terrain):
		return Result.failure("combat_terrain", "该格没有此地形：%s" % terrain)
	var attacking_terrain: Variant = action.get("attackingTerrain")
	var weather: Dictionary = state.get("weather", {})
	var frozen := str(weather.get("ground", "dry")) == "freeze"
	var attack := 0.0
	for id: String in attackers:
		var unit: Dictionary = units[id]
		var origin := str(unit.get("hex", ""))
		var side_terrain := terrain
		if attacking_terrain is Dictionary and (attacking_terrain as Dictionary).has(origin):
			side_terrain = str(attacking_terrain[origin])
		# TTW 1.4c：跨伏尔加级河按 Major 河倍率减力；跨渡口再 ×¼。
		var volga := DnieperVolga.is_volga(graph, origin, target)
		if volga:
			side_terrain = "major-river"
		var strength := CombatTerrain.combat_strength(_facts(unit, definitions, true, side_terrain, frozen, true))
		if volga:
			strength *= DnieperVolga.ferry_attack_factor(state, graph, actor, origin, target)
		attack += strength
	var supply_res := _pay_combat_supply(state, actor, action, attackers, defenders, units, data)
	if not supply_res.ok:
		return supply_res
	var defender_withheld := bool(supply_res.value.get("defenderWithheld", false))
	var defend := 0.0
	for id: String in defenders:
		var unit: Dictionary = units[id]
		var strength := CombatTerrain.combat_strength(_facts(unit, definitions, false, terrain, frozen, true))
		# OCS 5.7：预备单位受攻击时以半战斗强度防御。
		if unit.has("reserve"):
			strength *= 0.5
		# OCS 9.5b/12.4：守方不付战斗补给时半强度防御。
		if defender_withheld:
			strength *= 0.5
		defend += strength
	var attacker_leader := _leader(attackers, units, data)
	var defender_leader := _leader(defenders, units, data)
	var modifier := CombatTerrain.combat_rating(units[attacker_leader], data) \
		- CombatTerrain.combat_rating(units[defender_leader], data)
	var table_res := Crt.load_table("")
	if not table_res.get("ok", false):
		return table_res
	var rolls := CombatRolls.new(state.get("rng", {}), {})
	var roll: Dictionary = CombatResult.roll_combat(table_res.value,
		CombatTerrain.combat_terrain_category(terrain), attack, defend, modifier, 0, rolls)
	if not roll.ok:
		return roll
	var next: Dictionary = state.duplicate(true)
	next["rng"] = rolls.rng
	var plan: Dictionary = supply_res.value
	DnieperSupply.debit_dump(next, actor, str(plan.get("attackerDump", "")),
		int(plan.get("attackerCost", 0)))
	if not bool(plan.get("defenderWithheld", true)):
		DnieperSupply.debit_dump(next, _opponent(actor), str(plan.get("defenderDump", "")),
			int(plan.get("defenderCost", 0)))
	# OCS 9.12a：DG 结果在掷骰后立即生效，必须先于任何撤退（9.12e 依赖此状态）。
	if bool(roll.value.get("disorganize", false)):
		for id: String in defenders:
			_disorganize(next.opening.units[id])
	next["combat"] = {"target": target, "attacker": actor, "defender": _opponent(actor),
		"attackers": attackers, "defenders": defenders, "step": "attacker-result", "roll": roll.value,
		"attackerLeader": attacker_leader, "defenderLeader": defender_leader, "terrain": terrain,
		"supply": supply_res.value, "heldAtStart": _held_at_start(units),
		"attackerOrigins": _origins(attackers, units), "overrun": overrun}
	if not posture_barrages.is_empty():
		next["combat"]["sequenceStep"] = 2
		next["combat"]["defensiveBarrages"] = posture_barrages
	if overrun:
		return Result.success(next)
	var targets: Array = (next.get("combatTargets", []) as Array).duplicate()
	targets.append(target)
	next["combatTargets"] = targets
	var attacked: Array = (next.get("combatAttackers", []) as Array).duplicate()
	attacked.append_array(attackers)
	next["combatAttackers"] = attacked
	return Result.success(next)


## OCS 12.4：攻方 1T/攻击步；守方 2T/场，≤1 RE 为 1T；守方可拒付而半强度防御。
static func _pay_combat_supply(state: Dictionary, actor: String, action: Dictionary,
		attackers: Array, defenders: Array, units: Dictionary, data: Dictionary) -> Dictionary:
	var raw: Variant = action.get("supply")
	if not raw is Dictionary:
		return Result.failure("combat_supply", "战斗必须先支付攻方战斗补给")
	var supply: Dictionary = raw
	var source: Dictionary = supply.get("source", {})
	var dump_hex := str(source.get("hex", ""))
	if str(source.get("kind", "")) != "dump" or dump_hex == "":
		return Result.failure("combat_supply", "本版只支持从具象补给堆直取战斗补给")
	var attacker_cost := 0
	for id: String in attackers:
		attacker_cost += Losses.remaining(units.get(id, {}))
	var network := DnieperSupply.network_for(state, data, actor)
	for id: String in attackers:
		var unit: Dictionary = units[id]
		if not network.can_use_dump(str(unit.get("hex", "")), dump_hex, str(unit.get("mobility", "leg"))):
			return Result.failure("combat_supply", "有攻方单位 trace 不到该补给堆")
	if int(state.get("supplyDumps", {}).get(actor, {}).get(dump_hex, 0)) < attacker_cost:
		return Result.failure("combat_supply", "补给堆不足以支付攻方 %d T" % attacker_cost)
	var defender := _opponent(actor)
	var withheld := bool(supply.get("defenderWithheld", false))
	if withheld:
		return Result.success({"attackerDump": dump_hex, "attackerCost": attacker_cost,
			"defenderWithheld": true})
	var re := 0.0
	for id: String in defenders:
		re += float(units[id].get("printedRe", 1))
	var defender_cost := 1 if re <= 1.0 else 2
	var defender_network := DnieperSupply.network_for(state, data, defender)
	var dumps: Dictionary = state.get("supplyDumps", {}).get(defender, {})
	for candidate: String in dumps:
		if int(dumps[candidate]) < defender_cost:
			continue
		var traceable := true
		for id: String in defenders:
			var unit: Dictionary = units[id]
			if not defender_network.can_use_dump(str(unit.get("hex", "")), candidate,
					str(unit.get("mobility", "leg"))):
				traceable = false
				break
		if not traceable:
			continue
		if int(dumps.get(candidate, 0)) >= defender_cost:
			return Result.success({"attackerDump": dump_hex, "attackerCost": attacker_cost,
				"defenderDump": candidate, "defenderCost": defender_cost, "defenderWithheld": false})
	return Result.success({"attackerDump": dump_hex, "attackerCost": attacker_cost,
		"defenderWithheld": true})


## OCS 9.10–9.12：攻方先结算（硬损失→选项），再结算守方；选项可拆成步损与撤退，
## 撤退逐格判定敌方 ZOC（9.12e）。损失按玩家给定的承受顺序（lossOrder）分配，
## 遵守 9.11c（AR 单位先吃第一步、未人人一步前不得吃第二步）。
static func _resolve_combat_result(state: Dictionary, actor: String, action: Dictionary,
		data: Dictionary) -> Dictionary:
	var combat_value: Variant = state.get("combat")
	if not combat_value is Dictionary:
		return Result.failure("combat_missing", "当前没有进行中的战斗")
	var current: Dictionary = combat_value
	var step := str(current.get("step", ""))
	var attacker_side := str(current.get("attacker", ""))
	var defender_side := str(current.get("defender", _opponent(attacker_side)))
	var as_attacker := step == "attacker-result" and attacker_side == actor
	var as_defender := step == "defender-result" and defender_side == actor
	if not as_attacker and not as_defender:
		return Result.failure("combat_resolve_order", "须按攻方先、守方后的顺序结算")
	var ids: Array = (current.get("attackers", []) if as_attacker else current.get("defenders", [])) as Array
	var leader := str(current.get("attackerLeader", "")) if as_attacker \
		else str(current.get("defenderLeader", ""))
	var result_value: Variant = (current.get("roll", {}) as Dictionary).get(
		"attacker" if as_attacker else "defender", {})
	var result: Dictionary = result_value if result_value is Dictionary else {}
	var ignore := bool(action.get("ignoreDefenderOption", false))
	if ignore and (as_attacker or not bool(current.get("defenderMayIgnore", false))):
		return Result.failure("combat_option_ignore", "当前不能忽略守方选项")
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var remaining := {}
	var available := 0
	for id: String in ids:
		var left := Losses.remaining(units.get(id, {}))
		remaining[id] = left
		available += left
	var obligations_res := _combat_result_obligations(result, available, ignore,
		int(action.get("optionLosses", 0)))
	if not obligations_res.get("ok", false):
		return obligations_res
	var obligations: Dictionary = obligations_res.value
	var order_res := _loss_order(action, int(obligations.get("totalLosses", 0)), leader,
		remaining, ids)
	if not order_res.get("ok", false):
		return order_res
	var allocation_res := _combat_loss_allocation(remaining, leader, order_res.value,
		int(obligations.get("totalLosses", 0)))
	if not allocation_res.get("ok", false):
		return allocation_res
	var settled := Losses.apply(state, allocation_res.value)
	if not settled.get("ok", false):
		return settled
	var next: Dictionary = settled.value
	DnieperVolga.drop_ferries(next)
	var distance := int(obligations.get("retreatDistance", 0))
	var raw_plans: Variant = action.get("retreats", [])
	if not raw_plans is Array:
		return Result.failure("combat_retreat", "撤退计划格式不正确")
	var plans: Array = raw_plans
	if distance > 0 or not plans.is_empty():
		var retreat_res := _execute_retreat(next, actor, ids, distance, plans, current, data)
		if not retreat_res.get("ok", false):
			return retreat_res
		next = retreat_res.value
	if as_attacker:
		return _finish_attacker_result(next, current, ids, result, obligations, distance, data)
	return _finish_defender_result(next, current, data)


## 攻方结算后：进击标记资格（9.10d 全吃选项才给）、转入守方结算。
static func _finish_attacker_result(next: Dictionary, current: Dictionary, ids: Array,
		result: Dictionary, obligations: Dictionary, distance: int, data: Dictionary) -> Dictionary:
	var unmet := int(obligations.get("unmetOptions", 0))
	var threshold: Variant = result.get("exploit")
	# 8.1e：突袭无论结果如何都不给进击标记。
	if (threshold is int or threshold is float) and unmet == 0 \
			and not bool(current.get("overrun", false)) \
			and str(next.get("cursor", {}).get("phase", "")) == "combat":
		var grantable := _exploit_eligible(threshold, current.get("attackerOrigins", []), ids,
			next.get("opening", {}).get("units", {}), data)
		for id: String in grantable:
			next.opening.units[id]["exploit"] = true
			next.opening.units[id]["exploitRating"] = threshold
	var pending: Dictionary = (current as Dictionary).duplicate(true)
	pending["step"] = "defender-result"
	pending["defenderMayIgnore"] = unmet > 0 or distance > 0
	pending["attackerRetreated"] = distance > 0
	next["combat"] = pending
	return Result.success(next)


## 守方结算后：目标格清空且攻方未以选项撤退才给进击窗口。
static func _finish_defender_result(next: Dictionary, current: Dictionary, data: Dictionary) -> Dictionary:
	var defender_side := str(current.get("defender", _opponent(str(current.get("attacker", "")))))
	var target := str(current.get("target", ""))
	# OCS 5.7d：守方吃到战斗结果即移除预备标记。
	for id: String in current.get("defenders", []):
		if next.opening.units.has(id) and str(next.opening.units[id].get("hex", "")) != "":
			next.opening.units[id].erase("reserve")
	var empty := not _occupied_by(next.get("opening", {}).get("units", {}), target, defender_side)
	var survivors := false
	for id: String in current.get("attackers", []):
		if next.opening.units.has(id) and str(next.opening.units[id].get("hex", "")) != "":
			survivors = true
			break
	# OCS 8.0：突袭时守方撤退或被消灭，全体攻击单位无额外成本进入该格；
	# 攻方以选项撤退（8.1f）则本阶段移动结束，不再推进。
	if bool(current.get("overrun", false)):
		if empty and not bool(current.get("attackerRetreated", false)) and survivors:
			_enter_target(next, current)
		next.erase("combat")
		return Result.success(next)
	if empty and not bool(current.get("attackerRetreated", false)) and survivors:
		var pending: Dictionary = (current as Dictionary).duplicate(true)
		pending["step"] = "advance"
		next["combat"] = pending
	else:
		next.erase("combat")
	return Result.success(next)


## ── 撤退（OCS 9.12） ───────────────────────────────────────────

## 执行撤退：distance 格；plans 为空时按 BFS 自动选路。逐格结算 ZOC 效果（9.12e）。
static func _execute_retreat(state: Dictionary, side: String, involved: Array, distance: int,
		plans: Array, combat: Dictionary, data: Dictionary) -> Dictionary:
	if distance == 0 and plans.is_empty():
		return Result.success(state)
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var expected := []
	for id: String in involved:
		if units.has(id) and str(units[id].get("hex", "")) != "":
			expected.append(id)
	if expected.is_empty():
		return Result.success(state)
	var routes: Array = plans.duplicate(true)
	if routes.is_empty():
		var auto := _auto_retreat_plans(state, side, expected, distance, combat, data)
		if not auto.get("ok", false):
			return auto
		routes = auto.value
	var covered := {}
	var resolved := []
	for raw: Variant in routes:
		if not raw is Dictionary:
			return Result.failure("combat_retreat", "撤退计划格式不正确")
		var plan: Dictionary = raw
		var plan_units: Array = (plan.get("units", []) as Array).duplicate()
		if plan_units.is_empty():
			return Result.failure("combat_retreat", "撤退计划缺少单位")
		var origin := ""
		for id: String in plan_units:
			if not expected.has(id) or covered.has(id):
				return Result.failure("combat_retreat", "撤退单位必须恰好覆盖幸存参战单位")
			covered[id] = true
			var hex := str(units[id].get("hex", ""))
			if origin == "":
				origin = hex
			elif hex != origin:
				return Result.failure("combat_retreat", "同一撤退计划须从同格出发")
		var path: Array = (plan.get("path", []) as Array).duplicate()
		if path.size() != distance:
			return Result.failure("combat_retreat", "撤退须恰好 %d 格" % distance)
		resolved.append({"origin": origin, "units": plan_units, "path": path,
			"zocLosses": plan.get("zocLosses", {})})
	for id: String in expected:
		if not covered.has(id):
			return Result.failure("combat_retreat", "撤退单位必须恰好覆盖幸存参战单位")
	# TTW 2.4a：要塞城内的轴心单位不得撤出城市（后续入城者同样受限）。
	if side == "axis":
		for route: Dictionary in resolved:
			for id: String in route.get("units", []):
				var at := str(units[id].get("hex", ""))
				for raw: Variant in route.get("path", []):
					var to := str(raw)
					if DnieperFortress.exit_refusal(state, id, at, to) != "":
						return Result.failure("fortress_city_no_exit", "要塞城内的轴心单位不得撤出城市")
					at = to
	var raw_zoc := _enemy_zoc(state, side, data)
	var settled := state
	for route: Dictionary in resolved:
		for index in range((route.path as Array).size()):
			var step_res := _retreat_step(settled, side, route, index, raw_zoc, data)
			if not step_res.get("ok", false):
				return step_res
			settled = step_res.value
	return Result.success(settled)


## 自动选路：按出发格分组，BFS 找到恰好 distance 步的路径（避开战斗开始时敌占格）。
static func _auto_retreat_plans(state: Dictionary, side: String, expected: Array, distance: int,
		combat: Dictionary, data: Dictionary) -> Dictionary:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var by_origin := {}
	for id: String in expected:
		var hex := str(units[id].get("hex", ""))
		if not by_origin.has(hex):
			by_origin[hex] = []
		by_origin[hex].append(id)
	var plans := []
	for origin: String in by_origin:
		var path_res := _retreat_path(state, side, origin, distance, combat, data)
		if not path_res.get("ok", false):
			return path_res
		plans.append({"units": by_origin[origin], "path": path_res.value})
	return Result.success(plans)


static func _retreat_path(state: Dictionary, side: String, origin: String, distance: int,
		combat: Dictionary, data: Dictionary) -> Dictionary:
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var held: Array = (combat.get("heldAtStart", {}) as Dictionary).get(_opponent(side), [])
	var blocked := {}
	for hex: String in held:
		blocked[hex] = true
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var fortress_city := DnieperFortress.city_hexes_at(state, origin) if side == "axis" else []
	var frontier := [[origin]]
	var guard := 0
	while not frontier.is_empty() and guard < 64:
		guard += 1
		var next_frontier := []
		for path: Array in frontier:
			var at := str(path[path.size() - 1])
			for raw: Variant in neighbors.get(at, []):
				var to := str(raw)
				if path.has(to) or blocked.has(to) or not _retreat_hex_ok(units, to, side):
					continue
				if not fortress_city.is_empty() and not fortress_city.has(to):
					continue
				var candidate: Array = path.duplicate()
				candidate.append(to)
				if candidate.size() - 1 == distance:
					return Result.success(candidate.slice(1))
				next_frontier.append(candidate)
		frontier = next_frontier
	return Result.failure("combat_retreat", "没有可撤退的格")


## 进入一格：先结算 ZOC 步损与 DG，再落位；恰好同格的友军战斗单位一并 DG（9.12e）。
static func _retreat_step(state: Dictionary, side: String, route: Dictionary, index: int,
		raw_zoc: Dictionary, data: Dictionary) -> Dictionary:
	var path: Array = route.get("path", [])
	if index < 0 or index >= path.size():
		return Result.failure("combat_retreat", "撤退步号越界")
	var to := str(path[index])
	var moving := []
	for id: String in route.get("units", []):
		if state.opening.units.has(id) and str(state.opening.units[id].get("hex", "")) != "":
			moving.append(id)
	if moving.is_empty():
		return Result.success(state)
	# TTW 1.4c：完好/修复桥任何单位可撤；冻结时仅 Leg 可撤；渡口与赫尔松渡口不可撤退。
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var from := str(state.opening.units[moving[0]].get("hex", ""))
	for id: String in moving:
		var mobility := str(state.opening.units[id].get("mobility", "leg"))
		if not DnieperVolga.retreat_eligible(state, graph, from, to, mobility):
			return Result.failure("combat_retreat", "该单位不能经此伏尔加级河岸撤退")
	if not _retreat_hex_ok(state.opening.units, to, side):
		return Result.failure("combat_retreat", "撤退穿过敌占格")
	# OCS v4.3 §5.8a：战斗力为零的战略单位被迫撤入原始敌方 ZOC 时整枚消灭。
	if raw_zoc.has(to):
		var eliminated := {}
		for id: String in moving:
			var unit: Dictionary = state.opening.units[id]
			if unit.get("mode") == "strat":
				eliminated[id] = Losses.remaining(unit)
		if not eliminated.is_empty():
			var destroyed := Losses.apply(state, eliminated)
			if not destroyed.ok:
				return destroyed
			state = destroyed.value
			for id: String in eliminated:
				moving.erase(id)
			if moving.is_empty():
				return Result.success(state)
	var facts := []
	for id: String in moving:
		var unit: Dictionary = state.opening.units[id]
		facts.append({"id": id, "combat": unit.get("combat") == true,
			"disorganized": unit.get("disorganized") == true})
	var effects := _retreat_step_effects(raw_zoc.has(to), index == 1, facts)
	var loss_id := str((route.get("zocLosses", {}) as Dictionary).get(index, ""))
	var candidates: Array = effects.get("lossCandidates", [])
	if candidates.is_empty():
		loss_id = ""
	elif not candidates.has(loss_id):
		loss_id = str(candidates[0])
	var next: Dictionary = state
	if loss_id != "":
		var applied := Losses.apply(next, {loss_id: 1})
		if not applied.get("ok", false):
			return applied
		next = applied.value
	for id: String in moving:
		if next.opening.units.has(id) and str(next.opening.units[id].get("hex", "")) != "":
			next.opening.units[id]["hex"] = to
	# TTW 1.5a：舟桥被逼撤退时其渡口立即移除。
	DnieperVolga.remove_ferries_of(next, moving)
	DnieperVolga.reconcile_repairs(next, data)
	if bool(effects.get("disorganize", false)):
		for id: String in next.opening.units:
			var unit: Dictionary = next.opening.units[id]
			if str(unit.get("side", "")) == side and str(unit.get("hex", "")) == to \
					and unit.get("combat") == true:
				_disorganize(unit)
	return Result.success(next)


static func _retreat_hex_ok(units: Dictionary, hex: String, side: String) -> bool:
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("hex", "")) == hex and str(unit.get("side", "")) != side \
				and unit.get("combat") == true:
			return false
	return true


## OCS 9.12e：进入敌方未抵消 ZOC 时整堆 DG；进入前已 DG 的战斗单位须再吃一步损失。
static func _retreat_step_effects(entered_raw_enemy_zoc: bool, second_retreat_hex: bool,
		units: Array) -> Dictionary:
	var combat_present := false
	for unit: Dictionary in units:
		if unit.get("combat") == true:
			combat_present = true
			break
	var entered_zoc := entered_raw_enemy_zoc and combat_present
	var candidates := []
	if entered_zoc:
		for unit: Dictionary in units:
			if unit.get("combat") == true and unit.get("disorganized") == true:
				candidates.append(str(unit.get("id", "")))
	return {"disorganize": entered_zoc or (second_retreat_hex and combat_present),
		"lossCandidates": candidates}


## 敌方未抵消 ZOC：与敌战斗单位相邻的格（4.5a，预备/DG/移动面不投射）。
static func _enemy_zoc(state: Dictionary, side: String, data: Dictionary) -> Dictionary:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var zoc := {}
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) == side or str(unit.get("hex", "")) == "":
			continue
		if not DnieperSupply.projects_zoc(unit):
			continue
		for raw: Variant in neighbors.get(str(unit.get("hex", "")), []):
			zoc[str(raw)] = true
	return zoc


## 8.0：突袭守方清空后，全体幸存攻击单位无额外成本进入目标格并夺取控制。
static func _enter_target(next: Dictionary, current: Dictionary) -> void:
	var target := str(current.get("target", ""))
	var actor := str(current.get("attacker", ""))
	for raw: Variant in current.get("attackers", []):
		var unit_id := str(raw)
		if not next.opening.units.has(unit_id):
			continue
		var unit: Dictionary = next.opening.units[unit_id]
		if str(unit.get("hex", "")) == "":
			continue
		unit["hex"] = target
	var controls: Dictionary = next.opening.get("hexControl", {})
	if controls.has(target):
		controls[target] = actor
		next.opening.hexControl = controls


## 进击：攻方幸存单位进入目标格，夺取控制键。
static func _advance_combat(state: Dictionary, actor: String, data: Dictionary) -> Dictionary:
	var combat: Variant = state.get("combat")
	if not combat is Dictionary:
		return Result.failure("combat_missing", "当前没有进行中的战斗")
	var current: Dictionary = combat
	if str(current.get("step", "")) != "advance" or str(current.get("attacker", "")) != actor:
		return Result.failure("combat_advance_order", "当前不是进击窗口")
	if bool(current.get("attackerRetreated", false)):
		return Result.failure("combat_advance_retreated", "攻方以选项撤退后不能推进")
	var next: Dictionary = state.duplicate(true)
	var target := str(current.get("target", ""))
	if _occupied_by(next.opening.units, target, str(current.get("defender", ""))):
		return Result.failure("combat_advance_occupied", "目标格仍有守方，不能推进")
	# TTW 1.4c：战后推进每条伏尔加级河岸每阶段 ≤3 RE（跨阶段重置）。
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var ledger := {}
	var stored: Variant = state.get("volgaAdvance")
	if stored is Dictionary and str((stored as Dictionary).get("phase", "")) == str(state.get("cursor", {}).get("phase", "")):
		ledger = (stored as Dictionary).get("re", {}).duplicate()
	for id: String in current.get("attackers", []):
		if not next.opening.units.has(id):
			continue
		var unit: Dictionary = next.opening.units[id]
		if str(unit.get("hex", "")) == "":
			continue
		if DnieperVolga.is_volga(graph, str(unit.get("hex", "")), target):
			var key := DnieperVolga.TerrainCost.edge_key(str(unit.get("hex", "")), target)
			var used := int(ledger.get(key, 0)) + int(unit.get("currentRe", unit.get("printedRe", 0)))
			if used > DnieperVolga.ADVANCE_RE_LIMIT:
				return Result.failure("combat_advance_volga", "跨伏尔加级河推进超过每阶段 3 RE")
			ledger[key] = used
	for id: String in current.get("attackers", []):
		if not next.opening.units.has(id):
			continue
		var unit: Dictionary = next.opening.units[id]
		if str(unit.get("hex", "")) == "":
			continue
		unit["hex"] = target
	if not ledger.is_empty():
		next["volgaAdvance"] = {"phase": str(state.get("cursor", {}).get("phase", "")), "re": ledger}
	elif stored != null:
		next.erase("volgaAdvance")
	var controls: Dictionary = next.opening.get("hexControl", {})
	if controls.has(target):
		controls[target] = actor
		next.opening.hexControl = controls
	# TTW 1.5b：可攻单位占桥端会清空对方修复进度。
	DnieperVolga.reconcile_repairs(next, data)
	next.erase("combat")
	return Result.success(next)


# ── 事实与工具 ───────────────────────────────────────────────────

static func _facts(unit: Dictionary, definitions: Dictionary, attacking: bool, terrain: String,
		frozen: bool, supplied: bool) -> Dictionary:
	var face := _face_stats(unit, definitions)
	var factor := 0.0 if unit.get("mode") == "strat" else 1.0
	return {"attacking": attacking, "terrain": terrain, "frozen": frozen, "supplied": supplied,
		"enemyAntiTank": 0, "combatClass": str(unit.get("combatClass", "other")),
		"strength": int(face.get("attack", unit.get("strength", 0))),
		"printedRe": int(unit.get("printedRe", 0)), "stepsLost": int(unit.get("stepsLost", 0)),
		"antiTank": int(unit.get("antiTank", 0)), "outOfSupply": unit.get("outOfSupply", false) == true,
		"artilleryDivision": false, "attackFactor": factor, "defenseFactor": factor}


## OCS v4.3 §5.4：DG 替代原有模式标记，保留放置时的朝向。
static func _disorganize(unit: Dictionary) -> void:
	unit["disorganized"] = true
	unit.erase("reserve")
	unit.erase("exploit")
	unit.erase("exploitRating")
	if unit.get("mode") == "strat":
		unit["mode"] = "move"


static func _face_stats(unit: Dictionary, definitions: Dictionary) -> Dictionary:
	var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
	var key := "moveStats" if str(unit.get("mode", "combat")) != "combat" else "combatStats"
	var stats: Variant = definition.get(key)
	if not stats is Dictionary:
		stats = definition.get("combatStats")
	return stats if stats is Dictionary else {}


static func _leader(ids: Array, units: Dictionary, data: Dictionary = {}) -> String:
	var best := ""
	var rating := -1
	for id: String in ids:
		var unit: Dictionary = units.get(id, {})
		var value := CombatTerrain.combat_rating(unit, data)
		if value > rating:
			rating = value
			best = id
	return best


## OCS 9.10/9.11b：强制损失先截断到剩余步数；选项损失须在剩余额度内；
## 未以损失满足的选项转为撤退格数（9.12）。
static func _combat_result_obligations(result: Dictionary, available: int, ignore: bool,
		option_losses: int) -> Dictionary:
	var loss := int(result.get("loss", 0))
	var option := int(result.get("option", 0))
	var mandatory := mini(available, loss)
	var options := 0 if ignore else option
	var limit := mini(options, available - mandatory)
	if option_losses < 0 or option_losses > limit:
		return Result.failure("combat_option", "可选损失不得超过 %d 步" % maxi(0, limit))
	var losses := mandatory + option_losses
	var unmet := options - option_losses
	return Result.success({"mandatoryLosses": mandatory, "availableOptions": options,
		"optionLosses": option_losses, "totalLosses": losses, "unmetOptions": unmet,
		"retreatDistance": (unmet if available > losses else 0)})


## 玩家给定的承受顺序；缺省为 allocation（{unitId, steps}）或按 9.11c 自动均摊。
static func _loss_order(action: Dictionary, required: int, leader: String, remaining: Dictionary,
		ids: Array) -> Dictionary:
	var raw: Variant = action.get("lossOrder")
	if raw is Array:
		var order := []
		for item: Variant in raw:
			order.append(str(item))
		if order.size() != required:
			return Result.failure("combat_loss", "须恰好承受 %d 步损失" % required)
		return Result.success(order)
	var allocation: Variant = action.get("allocation")
	if allocation is Array:
		var counts := {}
		for item: Variant in allocation:
			if not item is Dictionary:
				return Result.failure("combat_loss", "损失分配格式不正确")
			var id := str((item as Dictionary).get("unitId", ""))
			counts[id] = int(counts.get(id, 0)) + int((item as Dictionary).get("steps", 0))
		var order := _order_from_counts(counts, leader, ids)
		if order.size() != required:
			return Result.failure("combat_loss", "须恰好承受 %d 步损失" % required)
		return Result.success(order)
	return Result.success(_default_loss_order(remaining, leader, required, ids))


## OCS 9.11c：从 AR 单位吃第一步，逐轮均摊。
static func _default_loss_order(remaining: Dictionary, leader: String, required: int,
		ids: Array) -> Array:
	var order := []
	var counts := {}
	if required > 0 and int(remaining.get(leader, 0)) <= 0:
		return []
	while order.size() < required:
		var best := ""
		if order.is_empty() and int(remaining.get(leader, 0)) > 0:
			best = leader
		else:
			var least := 999999
			for id: String in ids:
				if int(remaining.get(id, 0)) <= int(counts.get(id, 0)):
					continue
				var have := int(counts.get(id, 0))
				if have < least:
					least = have
					best = id
		if best == "":
			break
		order.append(best)
		counts[best] = int(counts.get(best, 0)) + 1
	return order


## 把分配计数还原为逐轮均摊顺序（第一轮 AR 单位在首位）。
static func _order_from_counts(counts: Dictionary, leader: String, ids: Array) -> Array:
	var maximum := 0
	for id: String in counts:
		maximum = maxi(maximum, int(counts[id]))
	var order := []
	for round_index in range(1, maximum + 1):
		var round_ids := []
		for id: String in ids:
			if int(counts.get(id, 0)) >= round_index:
				round_ids.append(id)
		if round_index == 1 and round_ids.has(leader):
			round_ids.erase(leader)
			round_ids.push_front(leader)
		order.append_array(round_ids)
	return order


## 枚举符合 9.11c 的分配方案（供守方选择哪枚挨打）；最多 8 条。
static func _candidate_allocations(remaining: Dictionary, leader: String, required: int,
		ids: Array) -> Array:
	var out := []
	if required <= 0:
		out.append({})
		return out
	_enumerate_allocations(remaining, leader, required, ids, {}, out)
	if out.is_empty():
		var order := _default_loss_order(remaining, leader, required, ids)
		var counts := {}
		for id: String in order:
			counts[id] = int(counts.get(id, 0)) + 1
		if not counts.is_empty():
			out.append(counts)
	return out


static func _enumerate_allocations(remaining: Dictionary, leader: String, required: int,
		ids: Array, counts: Dictionary, out: Array) -> void:
	if out.size() >= 8:
		return
	var placed := 0
	for id: String in counts:
		placed += int(counts[id])
	if placed == required:
		out.append(counts.duplicate())
		return
	var least := 999999
	for id: String in ids:
		if int(counts.get(id, 0)) < int(remaining.get(id, 0)):
			least = mini(least, int(counts.get(id, 0)))
	if least == 999999:
		return
	var eligible := []
	for id: String in ids:
		if int(counts.get(id, 0)) < int(remaining.get(id, 0)) \
				and int(counts.get(id, 0)) == least:
			eligible.append(id)
	if placed == 0 and eligible.has(leader):
		eligible = [leader]
	for id: String in eligible:
		counts[id] = int(counts.get(id, 0)) + 1
		_enumerate_allocations(remaining, leader, required, ids, counts, out)
		counts[id] = int(counts.get(id, 0)) - 1
		if counts[id] <= 0:
			counts.erase(id)
		if out.size() >= 8:
			return


## OCS 9.11c：AR 单位必须吃第一点；未人人一步前不得有单位吃第二点。
## 逐轮均摊判定在通规 combat_loss_order.gd，本层只保留 01 的错误码与未知单位提示。
static func _combat_loss_allocation(remaining: Dictionary, leader: String, order: Array,
		required: int) -> Dictionary:
	for raw: Variant in order:
		if not remaining.has(str(raw)):
			return Result.failure("combat_loss", "只能分配参战单位：%s" % str(raw))
	var validated := SeriesLossOrder.validate(remaining, leader, order, required)
	if not validated.get("ok", false):
		if str(validated.get("errorCode", "")) == "loss_order_leader":
			return Result.failure("combat_loss_leader", "损失须从 AR 单位开始，并恰好分配 %d 步" % required)
		return Result.failure("combat_loss_even", "未人人一步前任何单位不能吃第二步")
	return Result.success(validated.value.allocation)


## OCS 9.13b：进击标记资格——非突袭、战斗阶段、选项全吃损失、至多两处相邻出发格、逐单位 AR 达标且非 DG。
static func _exploit_eligible(threshold: Variant, origins: Variant, ids: Array, units: Dictionary,
		data: Dictionary) -> Array:
	if not (threshold is int or threshold is float):
		return []
	var from: Array = origins if origins is Array else []
	if from.size() > 2:
		return []
	if from.size() == 2:
		var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
		if not (str(from[1]) in (neighbors.get(str(from[0]), []) as Array)):
			return []
	var granted := []
	for id: String in ids:
		var unit: Dictionary = units.get(id, {})
		if str(unit.get("hex", "")) == "" or unit.get("disorganized") == true:
			continue
		if int(unit.get("actionRating", 0)) >= int(threshold):
			granted.append(id)
	return granted


static func _held_at_start(units: Dictionary) -> Dictionary:
	var held := {"axis": [], "soviet": []}
	for id: String in units:
		var unit: Dictionary = units[id]
		if unit.get("combat") != true:
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		var side := str(unit.get("side", ""))
		if held.has(side):
			held[side].append(hex)
	return held


## 8.1：记录本移动段开始时各单位的格，供“本阶段开始时就同堆”判定。
static func _origins_snapshot(units: Dictionary) -> Dictionary:
	var origins := {}
	for id: String in units:
		var hex := str(units[id].get("hex", ""))
		if hex != "":
			origins[id] = hex
	return {"moved": [], "zocLocks": [], "origins": origins}


static func _origins(ids: Array, units: Dictionary) -> Array:
	var out := []
	for id: String in ids:
		var hex := str(units.get(id, {}).get("hex", ""))
		if hex != "" and not out.has(hex):
			out.append(hex)
	return out


static func _has_spotter(state: Dictionary, side: String, target: String, neighbors: Dictionary) -> bool:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != side or unit.get("combat") != true:
			continue
		if str(unit.get("hex", "")) in (neighbors.get(target, []) as Array):
			return true
	return false


static func _phase_barraged(state: Dictionary, target: String) -> bool:
	var cursor: Dictionary = state.get("cursor", {})
	for record: Dictionary in state.get("barrageHistory", []):
		if int(record.get("turn", 0)) == int(state.get("turn", 1)) \
				and str(record.get("phasing", "")) == str(cursor.get("phasing", "")) \
				and str(record.get("phase", "")) == str(cursor.get("phase", "")) \
				and str(record.get("target", "")) == target:
			return true
	return false


## 10.0e-B：飞机每阶段只能轰炸一次。
static func _used_aircraft(state: Dictionary, piece_id: String) -> bool:
	var cursor: Dictionary = state.get("cursor", {})
	for record: Dictionary in state.get("barrageHistory", []):
		if int(record.get("turn", 0)) != int(state.get("turn", 1)) \
				or str(record.get("phasing", "")) != str(cursor.get("phasing", "")) \
				or str(record.get("phase", "")) != str(cursor.get("phase", "")):
			continue
		for raw: Variant in record.get("aircraft", []):
			if str(raw) == piece_id:
				return true
	return false


static func _used_re(state: Dictionary, unit_id: String) -> int:
	var cursor: Dictionary = state.get("cursor", {})
	var total := 0
	for record: Dictionary in state.get("barrageHistory", []):
		if int(record.get("turn", 0)) != int(state.get("turn", 1)) \
				or str(record.get("phasing", "")) != str(cursor.get("phasing", "")) \
				or str(record.get("phase", "")) != str(cursor.get("phase", "")):
			continue
		for battery: Dictionary in record.get("batteries", []):
			if str(battery.get("unitId", "")) == unit_id:
				total += int(battery.get("re", 1))
	return total


static func _distance(neighbors: Dictionary, from: String, to: String, limit: int) -> int:
	if from == to:
		return 0
	var queue := [[from, 0]]
	var seen := {from: true}
	while not queue.is_empty():
		var head: Array = queue.pop_front()
		var hex := str(head[0])
		var depth := int(head[1])
		if depth >= limit:
			continue
		for raw: Variant in neighbors.get(hex, []):
			var next := str(raw)
			if next == to:
				return depth + 1
			if seen.has(next):
				continue
			seen[next] = true
			queue.append([next, depth + 1])
	return limit + 1


static func _barrage_column(table: Dictionary, strength: int) -> int:
	var columns: Array = table.get("columns", [])
	for index: int in columns.size():
		var range := _range(str(columns[index]))
		if not range.is_empty() and strength >= int(range.min) and strength <= int(range.max):
			return index
	return columns.size() - 1


static func _range(label: String) -> Dictionary:
	var plain := RegEx.create_from_string("^(\\d+)$").search(label)
	if plain:
		var value := int(plain.get_string(1))
		return {"min": value, "max": value}
	var span := RegEx.create_from_string("^(\\d+)-(\\d+)$").search(label)
	if span:
		return {"min": int(span.get_string(1)), "max": int(span.get_string(2))}
	var more := RegEx.create_from_string("^(\\d+)\\+$").search(label)
	if more:
		return {"min": int(more.get_string(1)), "max": 999999}
	var less := RegEx.create_from_string("^(\\d+) or less$").search(label)
	if less:
		return {"min": -1, "max": int(less.get_string(1))}
	return {}


static func _barrage_shifts(density: float, terrain: String, hedgehog: int, spotter: bool) -> int:
	var density_shift := -1 if density <= 1.0 else (0 if density <= 3.0 else mini(ceili(density) - 3, 4))
	var category := CombatTerrain.combat_terrain_category(terrain)
	var terrain_shift := 0 if category == "Open" else (-2 if category == "Extr Close" else -1)
	return density_shift + terrain_shift + (-1 if hedgehog > 0 else 0) + (0 if spotter else -3)


static func _cell(table: Dictionary, row: int, column: int) -> String:
	var matrix: Array = table.get("matrix", [])
	if row < 0 or row >= matrix.size():
		return "-"
	var line: Array = matrix[row]
	if column < 0 or column >= line.size():
		return "-"
	return str(line[column])


static func _load_table(file_name: String) -> Dictionary:
	var base := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var path := (base + "/../../../dist/" + file_name).simplify_path()
	return Crt.load_table(path)


static func _next_date(date: String) -> String:
	var parts := date.split("-")
	if parts.size() != 3:
		return date
	var stamp := Time.get_unix_time_from_datetime_dict({"year": int(parts[0]),
		"month": int(parts[1]), "day": int(parts[2]), "hour": 0, "minute": 0, "second": 0})
	var next := Time.get_datetime_dict_from_unix_time(stamp + 86400)
	return "%04d-%02d-%02d" % [int(next.year), int(next.month), int(next.day)]


static func _occupied_by(units: Dictionary, hex: String, side: String) -> bool:
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("hex", "")) == hex and str(unit.get("side", "")) == side \
				and unit.get("combat") == true:
			return true
	return false


static func _opponent(side: String) -> String:
	return "soviet" if side == "axis" else "axis"
