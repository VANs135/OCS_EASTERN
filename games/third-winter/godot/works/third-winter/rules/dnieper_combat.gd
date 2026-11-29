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
const CombatRolls := preload("res://works/third-winter/rules/combat_rolls.gd")
const CombatResult := preload("res://works/third-winter/rules/combat_result.gd")
const CombatTerrain := preload("res://works/third-winter/rules/combat_terrain.gd")
const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")
const DnieperSupply := preload("res://works/third-winter/rules/dnieper_supply.gd")
const Losses := preload("res://works/third-winter/rules/dnieper_combat_losses.gd")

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
			return _resolve_combat(state, actor, action)
		TYPE_ADVANCE:
			return _advance_combat(state, actor)
		TYPE_EXPLOIT_END:
			return _complete_exploitation(state, actor)
		TYPE_CLEANUP_END:
			return _complete_cleanup(state, actor)
		TYPE_MOVE:
			return DnieperMovement.apply(state, actor, action, data, false)
		TYPE_RELEASE:
			return _release_exploit_reserve(state, actor, action)
		TYPE_DEFENDER_OPTION:
			return _settle_defender_option(state, actor, action, data)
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
	next.erase("groundMovement")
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
	if phasing == first:
		# 第一玩家清理后交给第二玩家：从飞机整备开始，不跳增援与补给。
		next.cursor = {"first": first, "phasing": _opponent(first), "phase": "aircraft-refit"}
	else:
		# 第二玩家清理后进回合末，下一回合重新从天气判定开始。
		next["turn"] = int(next.get("turn", 1)) + 1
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
	var cursor: Dictionary = state.get("cursor", {})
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
	var raw_batteries: Variant = action.get("batteries")
	if not raw_batteries is Array or (raw_batteries as Array).is_empty():
		return Result.failure("barrage_battery", "至少选择一门火炮")
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	# OCS 10.0b：无合格观察员不是禁止，而是炮击表 -3 列。
	var spotter := _has_spotter(state, actor, target, neighbors)
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var batteries := []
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
		# OCS 5.7：预备单位未释放前不能炮击。
		if unit.has("reserve"):
			return Result.failure("barrage_reserve", "预备单位不能炮击：%s" % unit_id)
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
	var table_res := _load_table("ocs-v43-barrage.json")
	if not table_res.get("ok", false):
		return table_res
	var table: Dictionary = table_res.value
	var column := _barrage_column(table, roundi(volley))
	if column < 0:
		return Result.failure("barrage_column", "炮击强度越界")
	var cost := int((table.get("costs", []) as Array)[column])
	var supply: Variant = action.get("supply")
	if not supply is Dictionary:
		return Result.failure("barrage_supply", "炮击必须支付初始列费用")
	var source: Dictionary = (supply as Dictionary).get("source", {})
	var dump_hex := str(source.get("hex", ""))
	if str(source.get("kind", "")) != "dump" or dump_hex == "":
		return Result.failure("barrage_supply", "本版只支持从具象补给堆直取炮击费用")
	var network := DnieperSupply.network_for(state, data, actor)
	for battery: Dictionary in batteries:
		var unit: Dictionary = units[str(battery.unitId)]
		var mobility := str(unit.get("mobility", "leg"))
		if not network.can_use_dump(str(unit.get("hex", "")), dump_hex, mobility):
			return Result.failure("barrage_supply", "有火炮 trace 不到该补给堆")
	if not DnieperSupply.debit_dump(state, actor, dump_hex, cost):
		return Result.failure("barrage_supply", "补给堆不足以支付 %d T" % cost)
	state["barrage"] = {"target": target, "defender": defender, "batteries": batteries,
		"strength": volley, "initialColumn": column, "cost": cost, "hedgehog": 0}
	return Result.success(state)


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
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != defender or unit.get("combat") != true or str(unit.get("hex", "")) != target:
			continue
		defenders.append(id)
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
			next.opening.units[id]["disorganized"] = true
	var steps_total := 0
	for id: String in defenders:
		steps_total += Losses.remaining(next.opening.units[id])
	var losses_due := mini(loss, steps_total)
	var settled_barrage: Dictionary = (current as Dictionary).duplicate(true)
	settled_barrage["roll"] = {"code": code, "column": column, "dice": dice, "shift": shifts,
		"halfDie": half_die, "loss": loss, "disorganize": disorganize}
	settled_barrage["lossesDue"] = losses_due
	next["rng"] = rolls.rng
	var history: Array = (next.get("barrageHistory", []) as Array).duplicate(true)
	history.append({"turn": int(next.get("turn", 1)),
		"phasing": str(next.get("cursor", {}).get("phasing", "")),
		"phase": str(next.get("cursor", {}).get("phase", "")),
		"target": target, "batteries": (current.get("batteries", []) as Array).duplicate(true),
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
	if (state.get("combatTargets", []) as Array).has(target):
		return Result.failure("combat_target_used", "该格本阶段已被攻击")
	var raw_attackers: Variant = action.get("attackers")
	if not raw_attackers is Array or (raw_attackers as Array).is_empty():
		return Result.failure("combat_attacker_empty", "战斗至少需要一枚攻方单位")
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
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
		if (state.get("combatAttackers", []) as Array).has(unit_id):
			return Result.failure("combat_attacker", "该单位本阶段已经参战：%s" % unit_id)
		var hex := str(unit.get("hex", ""))
		if hex == "" or not (target in (neighbors.get(hex, []) as Array)):
			return Result.failure("combat_attacker", "攻方单位必须与目标格相邻：%s" % unit_id)
		attackers.append(unit_id)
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
		attack += CombatTerrain.combat_strength(_facts(unit, definitions, true, side_terrain, frozen, true))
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
	var attacker_leader := _leader(attackers, units)
	var defender_leader := _leader(defenders, units)
	var modifier := CombatTerrain.combat_rating(units[attacker_leader]) \
		- CombatTerrain.combat_rating(units[defender_leader])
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
	next["combat"] = {"target": target, "attacker": actor, "attackers": attackers,
		"defenders": defenders, "step": "attacker-result", "roll": roll.value,
		"attackerLeader": attacker_leader, "defenderLeader": defender_leader, "terrain": terrain,
		"supply": supply_res.value}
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


## 攻方先结算：选项（o）按额外步损处理；守方损失由引擎按剩余步数均摊（撤退窗口尚未迁移）。
static func _resolve_combat(state: Dictionary, actor: String, action: Dictionary) -> Dictionary:
	var combat: Variant = state.get("combat")
	if not combat is Dictionary:
		return Result.failure("combat_missing", "当前没有进行中的战斗")
	var current: Dictionary = combat
	if str(current.get("step", "")) != "attacker-result" or str(current.get("attacker", "")) != actor:
		return Result.failure("combat_resolve_order", "须由攻方结算本次战斗")
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var roll: Dictionary = current.get("roll", {})
	var attacker_available := 0
	for id: String in current.get("attackers", []):
		attacker_available += Losses.remaining(units.get(id, {}))
	var defender_available := 0
	for id: String in current.get("defenders", []):
		defender_available += Losses.remaining(units.get(id, {}))
	# OCS 9.11：结果要求的步损以在场步数为上限，多出的部分不再追加。
	var required_attacker := mini(int(roll.get("attacker", {}).get("loss", 0)) \
		+ int(roll.get("attacker", {}).get("option", 0)), attacker_available)
	# OCS 9.12：基础损失立即落账；o 选项留给守方在下一步选择损失或撤退。
	var required_defender := mini(int(roll.get("defender", {}).get("loss", 0)), defender_available)
	var defender_option := int(roll.get("defender", {}).get("option", 0))
	var allocation := {}
	var raw: Variant = action.get("allocation")
	if raw is Array:
		for item: Variant in raw:
			if not item is Dictionary:
				return Result.failure("combat_loss", "损失分配格式不正确")
			allocation[str((item as Dictionary).get("unitId", ""))] = int((item as Dictionary).get("steps", 0))
	if _sum(allocation) != required_attacker:
		return Result.failure("combat_loss", "攻方须恰好承受 %d 步损失" % required_attacker)
	for id: String in allocation:
		if not (current.get("attackers", []) as Array).has(id):
			return Result.failure("combat_loss", "只能分配攻方参战单位：%s" % id)
		if int(allocation[id]) < 1 or int(allocation[id]) > Losses.remaining(units.get(id, {})):
			return Result.failure("combat_loss", "攻方损失步数不合法：%s" % id)
	# OCS 9.11c：AR 单位先吃第一步；未人人一步前任何单位不能吃第二步。
	var attacker_leader := str(current.get("attackerLeader", ""))
	if required_attacker > 0 and attacker_leader != "" and Losses.remaining(units.get(attacker_leader, {})) > 0 \
			and int(allocation.get(attacker_leader, 0)) < 1:
		return Result.failure("combat_loss_leader", "AR 单位必须承受第一步损失")
	var doubled := false
	for id: String in allocation:
		if int(allocation[id]) >= 2:
			doubled = true
	if doubled:
		for id: String in current.get("attackers", []):
			if Losses.remaining(units.get(id, {})) <= 0:
				continue
			if int(allocation.get(id, 0)) < 1:
				return Result.failure("combat_loss_even", "未人人一步前任何单位不能吃第二步")
	var defender_losses := _spread(required_defender, current.get("defenders", []), units,
		str(current.get("defenderLeader", "")))
	if defender_losses.ok:
		pass
	elif required_defender > 0:
		return defender_losses
	var combined: Dictionary = allocation.duplicate()
	if defender_losses.get("ok", false):
		for id: String in (defender_losses.value as Dictionary):
			combined[id] = int(combined.get(id, 0)) + int(defender_losses.value[id])
	var settled := Losses.apply(state, combined)
	if not settled.ok:
		return settled
	var next: Dictionary = settled.value
	# OCS 5.7d：守方只要吃到战斗结果（含被忽略的 Do1），即移除预备标记。
	for id: String in current.get("defenders", []):
		if next.opening.units.has(id):
			next.opening.units[id].erase("reserve")
	var survivors := []
	for id: String in current.get("attackers", []):
		if next.opening.units.has(id) and str(next.opening.units[id].get("hex", "")) != "":
			survivors.append(id)
	var empty := true
	for id: String in current.get("defenders", []):
		if next.opening.units.has(id) and str(next.opening.units[id].get("hex", "")) == str(current.get("target", "")):
			empty = false
			break
	if bool(roll.get("disorganize", false)):
		for id: String in current.get("defenders", []):
			if next.opening.units.has(id) and str(next.opening.units[id].get("hex", "")) == str(current.get("target", "")):
				next.opening.units[id]["disorganized"] = true
	# OCS 9.13a：战斗阶段取得的进击结果给幸存攻方进击标记（进击阶段不再产生）。
	if str(next.get("cursor", {}).get("phase", "")) == "combat" and roll.get("exploit") != null:
		for id: String in survivors:
			next.opening.units[id]["exploit"] = true
			next.opening.units[id]["exploitRating"] = roll.exploit
	var target_vacant := not _occupied_by(next.get("opening", {}).get("units", {}), str(current.get("target", "")),
		str(current.get("defender", "")))
	var defender_alive := not empty
	if target_vacant and not survivors.is_empty():
		var pending: Dictionary = (current as Dictionary).duplicate(true)
		pending["step"] = "advance"
		next["combat"] = pending
	elif defender_alive and defender_option > 0:
		var pending: Dictionary = (current as Dictionary).duplicate(true)
		pending["step"] = "defender-option"
		pending["defenderOption"] = defender_option
		pending["defenderBaseLoss"] = required_defender
		next["combat"] = pending
	else:
		next.erase("combat")
	return Result.success(next)


## OCS 9.12/9.12e：守方把 o 选项拆成额外步损与撤退格数；撤退经过敌方 ZOC 则 DG。
static func _settle_defender_option(state: Dictionary, actor: String, action: Dictionary,
		data: Dictionary) -> Dictionary:
	var combat: Variant = state.get("combat")
	if not combat is Dictionary:
		return Result.failure("combat_missing", "当前没有进行中的战斗")
	var current: Dictionary = combat
	if str(current.get("step", "")) != "defender-option" or str(current.get("defender", "")) != actor:
		return Result.failure("combat_option_order", "只有守方可以结算本轮选项")
	var option := int(current.get("defenderOption", 0))
	var losses := int(action.get("losses", 0))
	var retreat := int(action.get("retreat", 0))
	if losses < 0 or retreat < 0 or losses + retreat != option:
		return Result.failure("combat_option", "选项必须拆成 %d 步损失或撤退格" % option)
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var target := str(current.get("target", ""))
	var defenders := []
	for id: String in current.get("defenders", []):
		if units.has(id) and str(units[id].get("hex", "")) == target:
			defenders.append(id)
	if retreat > 0 and defenders.is_empty():
		return Result.failure("combat_option", "守方已不在目标格，无法撤退")
	var destination := ""
	if retreat > 0:
		var path_res := _retreat_destination(units, defenders, target, retreat, actor, data)
		if not path_res.ok:
			return path_res
		destination = str(path_res.value.get("hex", ""))
	var spread := _spread(losses, defenders, units, str(current.get("defenderLeader", "")))
	if losses > 0 and not spread.get("ok", false):
		return spread if spread.has("ok") else Result.failure("combat_option", "守方步数不足")
	var settled := Losses.apply(state, spread.value if losses > 0 else {})
	if not settled.ok:
		return settled
	var next: Dictionary = settled.value
	if destination != "":
		for id: String in defenders:
			if next.opening.units.has(id) and str(next.opening.units[id].get("hex", "")) == target:
				next.opening.units[id]["hex"] = destination
		if _enemy_adjacent(next.opening.units, destination, actor, data):
			for id: String in defenders:
				if next.opening.units.has(id) and str(next.opening.units[id].get("hex", "")) == destination:
					next.opening.units[id]["disorganized"] = true
	var alive := false
	for id: String in current.get("defenders", []):
		if next.opening.units.has(id) and str(next.opening.units[id].get("hex", "")) != "":
			alive = true
	var vacant := not _occupied_by(next.opening.units, target, str(current.get("defender", "")))
	if vacant and not (current.get("attackers", []) as Array).is_empty():
		var pending: Dictionary = (current as Dictionary).duplicate(true)
		pending["step"] = "advance"
		next["combat"] = pending
	else:
		next.erase("combat")
	return Result.success(next)


static func _retreat_destination(units: Dictionary, defenders: Array, target: String, steps: int,
		side: String, data: Dictionary) -> Dictionary:
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var frontier := [target]
	var seen := {target: true}
	for _step in range(steps):
		var next_frontier := []
		for hex: String in frontier:
			for raw: Variant in neighbors.get(hex, []):
				var to := str(raw)
				if seen.has(to) or not _retreat_hex_ok(units, to, side):
					continue
				seen[to] = true
				next_frontier.append(to)
		if next_frontier.is_empty():
			return Result.failure("combat_retreat", "没有可撤退的格")
		frontier = next_frontier
	return Result.success({"hex": str(frontier[0])})


static func _retreat_hex_ok(units: Dictionary, hex: String, side: String) -> bool:
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("hex", "")) == hex and str(unit.get("side", "")) != side \
				and unit.get("combat") == true:
			return false
	return true


static func _enemy_adjacent(units: Dictionary, hex: String, side: String, data: Dictionary) -> bool:
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	for raw: Variant in neighbors.get(hex, []):
		for id: String in units:
			var unit: Dictionary = units[id]
			if str(unit.get("hex", "")) == str(raw) and str(unit.get("side", "")) != side \
					and unit.get("combat") == true:
				return true
	return false


## 进击：攻方幸存单位进入目标格，夺取控制键。
static func _advance_combat(state: Dictionary, actor: String) -> Dictionary:
	var combat: Variant = state.get("combat")
	if not combat is Dictionary:
		return Result.failure("combat_missing", "当前没有进行中的战斗")
	var current: Dictionary = combat
	if str(current.get("step", "")) != "advance" or str(current.get("attacker", "")) != actor:
		return Result.failure("combat_advance_order", "当前不是进击窗口")
	var next: Dictionary = state.duplicate(true)
	var target := str(current.get("target", ""))
	if _occupied_by(next.opening.units, target, str(current.get("defender", ""))):
		return Result.failure("combat_advance_occupied", "目标格仍有守方，不能推进")
	for id: String in current.get("attackers", []):
		if not next.opening.units.has(id):
			continue
		var unit: Dictionary = next.opening.units[id]
		if str(unit.get("hex", "")) == "":
			continue
		unit["hex"] = target
	var controls: Dictionary = next.opening.get("hexControl", {})
	if controls.has(target):
		controls[target] = actor
		next.opening.hexControl = controls
	next.erase("combat")
	return Result.success(next)


# ── 事实与工具 ───────────────────────────────────────────────────

static func _facts(unit: Dictionary, definitions: Dictionary, attacking: bool, terrain: String,
		frozen: bool, supplied: bool) -> Dictionary:
	var face := _face_stats(unit, definitions)
	return {"attacking": attacking, "terrain": terrain, "frozen": frozen, "supplied": supplied,
		"enemyAntiTank": 0, "combatClass": str(unit.get("combatClass", "other")),
		"strength": int(face.get("attack", unit.get("strength", 0))),
		"printedRe": int(unit.get("printedRe", 0)), "stepsLost": int(unit.get("stepsLost", 0)),
		"antiTank": int(unit.get("antiTank", 0)), "outOfSupply": unit.get("outOfSupply", false) == true,
		"artilleryDivision": false, "attackFactor": 1.0, "defenseFactor": 1.0}


static func _face_stats(unit: Dictionary, definitions: Dictionary) -> Dictionary:
	var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
	var key := "moveStats" if str(unit.get("mode", "combat")) != "combat" else "combatStats"
	var stats: Variant = definition.get(key)
	if not stats is Dictionary:
		stats = definition.get("combatStats")
	return stats if stats is Dictionary else {}


static func _leader(ids: Array, units: Dictionary) -> String:
	var best := ""
	var rating := -1
	for id: String in ids:
		var unit: Dictionary = units.get(id, {})
		var value := int(unit.get("actionRating", 0))
		if value > rating:
			rating = value
			best = id
	return best


static func _spread(total: int, ids: Array, units: Dictionary, leader: String = "") -> Dictionary:
	var remaining := {}
	for id: String in ids:
		remaining[id] = Losses.remaining(units.get(id, {}))
	var order: Array = ids.duplicate()
	if leader != "" and order.has(leader):
		order.erase(leader)
		order.push_front(leader)
	var allocation := {}
	var left := total
	while left > 0:
		var placed := false
		for id: String in order:
			if int(allocation.get(id, 0)) >= int(remaining[id]):
				continue
			allocation[id] = int(allocation.get(id, 0)) + 1
			left -= 1
			placed = true
			if left == 0:
				break
		if not placed:
			return Result.failure("combat_loss", "守方剩余步数不足 %d 步" % total)
	return Result.success(allocation)


static func _sum(allocation: Dictionary) -> int:
	var total := 0
	for key: String in allocation:
		total += int(allocation[key])
	return total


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
