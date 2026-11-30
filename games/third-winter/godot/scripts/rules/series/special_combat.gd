extends RefCounted

## OCS v4.3 §9.14b/d/e/f — 进格特殊战斗的中立判定。
##
## 结构与判定对照斯摩棱斯克 `src/engine/rules/special-combat.ts`、`hedgehog.ts`、
## `extender.ts` 与 `supply-phase.ts` 的 `resolveExtenderCollapse` /
## `extenderDisplacementCandidates`：对象视图 → 逐物件结果，dump 分 capturedT/destroyedT，
## 延补队给合法落点集，工事按 21.11c 降一级，空军基地逐机掷表并转移。
##
## 本模块只覆盖 9.14b/d/e/f。9.14c 运输点夺取仍由作品层按现有骰序结算；
## 格号、骰序、控制记录与作品例外（TTW 1.1b/2.2h）留在作品层。

const Result := preload("res://scripts/core/result.gd")
const SeriesCapture := preload("res://scripts/rules/series/capture.gd")
const SeriesHex := preload("res://scripts/rules/series/hex_grid.gd")

## 9.14f：空军基地夺取表按修正后 2d6 判定，≥7 无损失。
const AIR_BASE_CAPTURE_NO_LOSS_MIN := 7
## 9.14f：该机 Active 与「由战后推进夺取」各 +2。
const AIR_BASE_CAPTURE_ACTIVE_SHIFT := 2
const AIR_BASE_CAPTURE_AFTER_COMBAT_SHIFT := 2
## 9.14f：幸存飞机只能转移到 2 倍印刷航程内的友方空军基地。
const AIR_BASE_DISPLACEMENT_FACTOR := 2


## 4.4c/9.14：进入有敌方非战斗单位、停机飞机或舰船的格，需要一枚可攻击单位。
static func requires_attack_capable_entry(objects: Dictionary) -> bool:
	if objects.get("dump") != null:
		return true
	if not (objects.get("transports", []) as Array).is_empty():
		return true
	if objects.get("hedgehog") != null:
		return true
	if objects.get("airBase", false) == true:
		return true
	if not (objects.get("aircraft", []) as Array).is_empty():
		return true
	return false


## 9.14b：地面 dump 的 SP 夺取。夺取部分归进入方，其余补给被摧毁。
static func capture_ground_sp(item: Dictionary, die: int, entering_side: String) -> Dictionary:
	var sp_t := int(item.get("spT", 0))
	var settled: Dictionary = SeriesCapture.dump_settlement(sp_t, die)
	var captured_t := int(settled.get("taken", 0))
	var destroyed_t := int(settled.get("destroyed", 0))
	return {
		"kind": "dump",
		"id": str(item.get("id", "")),
		"result": "captured",
		"to": entering_side,
		"capturedT": captured_t,
		"destroyedT": destroyed_t,
		"detail": "掷 %d：夺取 %d T，其余 %d T 被摧毁（9.14b）" % [die, captured_t, destroyed_t],
	}


## 9.14f：空军基地夺取表（已含 DRM 的修正骰）。
static func resolve_air_base_capture(modified_roll: int) -> String:
	return "no_loss" if modified_roll >= AIR_BASE_CAPTURE_NO_LOSS_MIN else "step_loss"


## 9.14f：骰面 +（激活 2）+（战后 2）后查表；保留给只掷单骰的调用方。
static func air_base_capture_loss(die: int, active: bool, after_combat: bool) -> bool:
	var modified := die + (AIR_BASE_CAPTURE_ACTIVE_SHIFT if active else 0) \
		+ (AIR_BASE_CAPTURE_AFTER_COMBAT_SHIFT if after_combat else 0)
	return resolve_air_base_capture(modified) == "step_loss"


## 9.14f：2 倍印刷航程内的友方机场可接收；被夺取格本身不能留机。
static func aircraft_can_displace_to(input: Dictionary) -> bool:
	if input.get("sameHex", false) == true:
		return false
	if input.get("friendlyBase", false) != true:
		return false
	return float(input.get("distance", 0)) \
		<= float(input.get("printedRange", 0)) * float(AIR_BASE_DISPLACEMENT_FACTOR)


## 9.14e + 21.11c：环形工事被夺取后降一级；地图印刷的永久工事保持原级。
static func hedgehog_level_after_capture(level: int, permanent: bool) -> int:
	if permanent:
		return level
	return maxi(0, level - 1)


## 9.14d：从一批格中筛出崩溃位移候选（格距 ≤ 该延补队特殊拖取距离），按列 → 行排序。
static func extender_displacement_candidates(from_hex: String, range_mp: int, hexes: Array) -> Array:
	var candidates: Array = []
	for hex: Variant in hexes:
		var text := str(hex)
		if SeriesHex.distance(from_hex, text) <= range_mp:
			candidates.append(text)
	_sort_hexes(candidates)
	return candidates


## 9.14d：崩溃落点判定。只查候选格是否此时拥有追溯补给；敌方单位/ZOC/禁入地形无影响。
static func resolve_extender_collapse(input: Dictionary) -> Dictionary:
	var extender: Dictionary = input.get("extender", {})
	var side := str(extender.get("side", ""))
	var has_trace: Variant = input.get("hasTraceSupplyAt")
	var legal: Array = []
	if has_trace is Callable:
		for hex: Variant in input.get("candidates", []):
			var text := str(hex)
			if has_trace.call(text, side) == true:
				legal.append(text)
	_sort_hexes(legal)
	var target: Variant = legal[0] if not legal.is_empty() else null
	return {
		"rule": "9.14d",
		"hex": target,
		"legalHexes": legal,
		"flipToTransportPoints": true,
		"captureCheckRequired": target == null,
		"detail": "不存在合法落点：留在原格、翻面到运输点数面，并按 9.14c 接受夺取判定" \
			if target == null else "位移到 %s（共 %d 个合法格）并翻面到运输点数面" % [str(target), legal.size()],
	}


## 9.14b/d/e/f：特殊战斗结算。骰面与回调由调用方注入，保持可复算。
static func resolve_special_combat(input: Dictionary) -> Dictionary:
	var hex := str(input.get("hex", ""))
	var entering_side := str(input.get("enteringSide", ""))
	var hex_objects: Array = []
	for item: Variant in input.get("objects", []):
		if item is Dictionary and same_hex(str(item.get("hex", "")), hex):
			hex_objects.append(item)
	var outcomes: Array = []
	var notes: Array = []
	var result := {
		"rule": "9.14",
		"enteringSide": entering_side,
		"hex": hex,
		"objects": outcomes,
		"transportGroups": [],
		"aircraft": [],
		"capturedTransportMayMoveNow": false,
		"notes": notes,
	}
	if input.get("attackCapableUnitEnters", false) != true:
		for item: Dictionary in hex_objects:
			outcomes.append({"kind": str(item.get("kind", "")), "id": str(item.get("id", "")),
				"result": "unchanged", "detail": "无可攻击单位进入，不触发 9.14"})
		notes.append("无可攻击单位进入，不触发 9.14")
		return Result.success(result)

	var dice: Dictionary = input.get("dice", {})
	var collapse_input: Dictionary = input.get("extenderCollapse", {})
	for item: Dictionary in hex_objects:
		if str(item.get("owner", "")) == entering_side:
			outcomes.append(_unchanged(item, "友军进入自家设施"))
			continue
		var kind := str(item.get("kind", ""))
		match kind:
			"dump":
				var die: Variant = dice.get("dump")
				if die == null:
					return Result.failure("9.14b", "missingDumpDie:%s" % str(item.get("id", "")))
				outcomes.append(capture_ground_sp(item, int(die), entering_side))
			"transport":
				# 9.14c 的运输点夺取在作品层按现有骰序处理，这里不重造。
				outcomes.append(_unchanged(item, "9.14c 运输点夺取由作品层结算"))
			"extender":
				if collapse_input.is_empty():
					return Result.failure("9.14d", "missingCollapseContext:%s" % str(item.get("id", "")))
				var candidates: Array = extender_displacement_candidates(
					str(item.get("hex", "")), int(item.get("rangeMp", 0)),
					collapse_input.get("candidates", []))
				var collapse := resolve_extender_collapse({
					"extender": {"id": str(item.get("id", "")), "hex": str(item.get("hex", "")),
						"side": str(item.get("owner", "")), "rangeMp": int(item.get("rangeMp", 0))},
					"candidates": candidates,
					"hasTraceSupplyAt": collapse_input.get("hasTraceSupplyAt"),
				})
				var chosen: Variant = collapse_input.get("chosenHex")
				var legal_hexes: Array = collapse.get("legalHexes", [])
				if chosen != null and not legal_hexes.has(str(chosen)):
					return Result.failure("9.14d", "chosenHexNotLegal:%s" % str(chosen))
				var target: Variant = chosen if chosen != null else collapse.get("hex")
				outcomes.append({
					"kind": "extender",
					"id": str(item.get("id", "")),
					"result": "collapsed",
					"hex": target,
					"legalHexes": legal_hexes,
					"capturesCheckRequired": target == null,
					"detail": str(collapse.get("detail", "")),
				})
			"airBase":
				outcomes.append({"kind": "airBase", "id": str(item.get("id", "")),
					"result": "captured", "to": entering_side,
					"detail": "空军基地被夺取，可立即使用（9.14f）"})
			"hedgehog":
				var level := int(item.get("hedgehogLevel", 0))
				var after := hedgehog_level_after_capture(level, item.get("permanent", false) == true)
				outcomes.append({
					"kind": "hedgehog",
					"id": str(item.get("id", "")),
					"result": "captured",
					"to": entering_side,
					"hedgehogLevelAfter": after,
					"detail": "环形工事被夺取：等级 %d → %d（21.11c 夺取降 1 级）" % [level, after],
				})
			_:
				outcomes.append(_unchanged(item, "未登记类别"))

	if _has_enemy_extender(hex_objects, entering_side):
		notes.append("9.14c：延补队不受夺取表损失、亦不计入卡车/马车总数，改按 9.14d 崩溃")

	var captured_base := false
	for outcome: Dictionary in outcomes:
		if str(outcome.get("kind", "")) == "airBase" and str(outcome.get("result", "")) == "captured":
			captured_base = true
			break
	var aircraft_input: Array = input.get("aircraft", [])
	var aircraft_outcomes: Array = []
	if not aircraft_input.is_empty():
		if not captured_base:
			notes.append("格内无被夺取的敌方空军基地：飞机不掷基地夺取表（9.14f 以基地被夺取为前提）")
		else:
			var escape: Dictionary = input.get("aircraftEscape", {})
			if escape.is_empty():
				return Result.failure("9.14f", "missingAircraftEscapeContext")
			var owner_side := enemy_of(entering_side)
			var drm := AIR_BASE_CAPTURE_AFTER_COMBAT_SHIFT \
				if input.get("capturedByAdvanceAfterCombat", false) == true else 0
			for plane: Dictionary in aircraft_input:
				var modified_roll := int(plane.get("roll2d6", 0)) \
					+ (AIR_BASE_CAPTURE_ACTIVE_SHIFT if plane.get("active", false) == true else 0) + drm
				var capture_result := resolve_air_base_capture(modified_roll)
				var destination: Variant = _first_friendly_base(escape, owner_side, str(plane.get("id", "")))
				var to_box: Variant = null
				if destination == null:
					var box: Variant = escape.get("offMapBox")
					if box is Callable:
						to_box = box.call(str(plane.get("id", "")))
					if to_box != null:
						destination = to_box
				var outcome := {
					"id": str(plane.get("id", "")),
					"baseCapture": capture_result,
					"stepLoss": capture_result == "step_loss",
					"modifiedRoll": modified_roll,
					"fate": "destroyed" if destination == null else "transferred",
					"hex": destination,
					"inactiveAfter": true,
				}
				if to_box != null:
					outcome["toOffMapBox"] = true
				aircraft_outcomes.append(outcome)
			notes.append("9.14f：幸存飞机必须转移并变为非激活；2 倍距离内无友方基地者先看能否飞回图外盒，连盒都够不着才被摧毁")
	result["aircraft"] = aircraft_outcomes
	return Result.success(result)


static func same_hex(a: String, b: String) -> bool:
	return a == b


static func enemy_of(side: String) -> String:
	return "soviet" if side == "axis" else "axis"


static func _first_friendly_base(escape: Dictionary, side: String, aircraft_id: String) -> Variant:
	var bases_call: Variant = escape.get("friendlyBases")
	var can_call: Variant = escape.get("canTransferTo")
	if not (bases_call is Callable) or not (can_call is Callable):
		return null
	for hex: Variant in bases_call.call(side):
		if can_call.call(aircraft_id, hex) == true:
			return hex
	return null


static func _has_enemy_extender(objects: Array, entering_side: String) -> bool:
	for item: Dictionary in objects:
		if str(item.get("kind", "")) == "extender" and str(item.get("owner", "")) != entering_side:
			return true
	return false


static func _unchanged(item: Dictionary, detail: String) -> Dictionary:
	return {"kind": str(item.get("kind", "")), "id": str(item.get("id", "")),
		"result": "unchanged", "detail": detail}


static func _sort_hexes(hexes: Array) -> void:
	hexes.sort_custom(func(a: Variant, b: Variant) -> bool:
		var ac := SeriesHex.column(str(a))
		var bc := SeriesHex.column(str(b))
		if ac != bc:
			return ac < bc
		return _row_of(str(a)) < _row_of(str(b)))


static func _row_of(hex: String) -> int:
	var normalized := SeriesHex.hex_id(hex)
	if normalized == "":
		return 0
	var parts := normalized.substr(1).split(".")
	return int(parts[1])
