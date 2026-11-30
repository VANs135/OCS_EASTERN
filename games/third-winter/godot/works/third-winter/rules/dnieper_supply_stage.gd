extends RefCounted

## 剧本 01 的补给阶段（`playerPhases` 里的 supply），与增援阶段的补给表分开：
## `dnieper_supply_phase.gd` 管增援窗口的掷骰/落点，本模块管 12.6/12.8/12.10e 的
## 「恢复 → 喂食 → 损耗 → 收口」。
## 当前落地分段：内部补给恢复结算 + 打开喂食窗口（trace 覆盖与编队锚点）。
## 喂食付款、损耗掷骰与 assign 按 campaign-supply-phase.ts 结构排在下一段。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Supply := preload("res://works/third-winter/rules/dnieper_supply.gd")

const TYPE_COMPLETE_RECOVERY := "complete-campaign-stock-recovery"
const ERROR_SIDE := "campaign_supply_wrong_side"
const ERROR_UNAVAILABLE := "campaign_supply_unavailable"
const ERROR_RECOVERY_OPEN := "campaign_supply_recovery_open"
const ERROR_FEEDING_UNMIGRATED := "campaign_supply_feeding_unmigrated"


## OCS 12.6 内部补给：每级恢复成本 = max(1, RE) × 2；多步单位按当前 RE，单步按 1。
static func recovery_cost(unit: Dictionary) -> int:
	var basis := int(unit.get("re", 1)) if unit.get("multiStep", false) else 1
	return maxi(1, basis) * 2


## campaignSupplyPosition：只有战斗面地面单位、且仍保有 RE 的算子进入补给盘面。
static func position(state: Dictionary, data: Dictionary, side: String) -> Dictionary:
	var opening: Dictionary = state.get("opening", {})
	var units_in: Dictionary = opening.get("units", {})
	var net: RefCounted = Supply.network_for(state, data, side)
	var units := {}
	for id: String in units_in:
		var unit: Dictionary = units_in[id]
		if str(unit.get("side", "")) != side or unit.get("combat") != true:
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		var printed_steps := maxi(1, int(unit.get("printedSteps", 1)))
		var steps := printed_steps - int(unit.get("stepsLost", 0))
		if steps < 1:
			continue
		var re := Supply.current_re(unit)
		if re <= 0:
			continue
		units[id] = {
			"hex": hex,
			"re": re,
			"steps": steps,
			"rating": int(unit.get("actionRating", 0)),
			"multiStep": printed_steps > 1,
			"formation": unit.get("formation"),
			"mode": str(unit.get("mode", "combat")),
			"mobility": str(unit.get("traceDrawMobility", unit.get("mobility", "leg"))),
			"internalStocks": unit.get("internalStocks"),
		}
	var sources := {}
	var dumps: Dictionary = state.get("supplyDumps", {}).get(side, {})
	for hex: String in dumps:
		var tokens := int(dumps[hex])
		if tokens > 0:
			sources["dump:" + hex] = {"kind": "dump", "hex": hex, "tokens": tokens}
	# 地图边缘/书明补给源：无限且不记账（12.6 边缘源不消耗具象堆）。
	for hex: Variant in data.get("view", {}).get("supplySources", {}).get(side, []):
		var key := "edge:" + str(hex)
		if not sources.has(key):
			sources[key] = {"kind": "edge", "hex": str(hex), "tokens": 0}
	return {"units": units, "sources": sources, "network": net, "side": side}


static func can_use(pos: Dictionary, unit_id: String, key: String) -> bool:
	var unit: Variant = pos.units.get(unit_id)
	var source: Variant = pos.sources.get(key)
	if not unit is Dictionary or not source is Dictionary:
		return false
	var u: Dictionary = unit
	var s: Dictionary = source
	return (pos.network as RefCounted).can_use_dump(u.hex, s.hex, u.mobility)


## 内部补给仍有余额、且本轮付得起的单位必须先恢复（12.6）。
static func recovery_duties(pos: Dictionary) -> Dictionary:
	var unit_ids := []
	var remainder := {}
	for id: String in pos.units:
		var unit: Dictionary = pos.units[id]
		var stocks: Variant = unit.get("internalStocks")
		if not (stocks is int or stocks is float) or int(stocks) <= 0:
			continue
		var available := 0
		for key: String in pos.sources:
			var source: Dictionary = pos.sources[key]
			if source.kind != "dump" or not can_use(pos, id, key):
				continue
			available += int(source.tokens)
			remainder[key] = int(source.tokens)
		if available >= recovery_cost(unit):
			unit_ids.append(id)
	return {"unitIds": unit_ids, "remainder": remainder}


static func _anchor(option: Dictionary) -> String:
	if str(option.get("kind", "")) == "direct":
		return "direct:" + str(option.get("source", ""))
	return "hq:" + str(option.get("headquarters", option.get("from", "")))


## OCS 12.6f：按编队把「是否共享一个 trace 锚点」分成直取/经 HQ 两类。
static func open_feeding(pos: Dictionary) -> Dictionary:
	var trace := {}
	var exempt := []
	var by_formation := {}
	for id: String in pos.units:
		var unit: Dictionary = pos.units[id]
		trace[id] = (pos.network as RefCounted).trace(unit.hex, unit.mobility)
		if unit.get("traceExempt") == true:
			exempt.append(id)
			continue
		var formation: Variant = unit.get("formation")
		if formation is String and str(formation) != "":
			if not by_formation.has(formation):
				by_formation[formation] = []
			by_formation[formation].append(id)
	var formations := []
	for formation: String in by_formation:
		var members: Array = by_formation[formation]
		var choices_by_unit := []
		var anchors := {}
		for id: String in members:
			var choices := {}
			for option: Dictionary in trace[id]:
				var anchor := _anchor(option)
				choices[anchor] = true
				anchors[anchor] = true
			if choices.is_empty():
				continue
			choices_by_unit.append(choices)
		if anchors.is_empty():
			continue
		# 编队里每个成员都能走到同一个源，才算本来就有 trace；否则要玩家选锚点。
		var shared := false
		for candidate: String in anchors:
			var all := true
			for choices: Dictionary in choices_by_unit:
				if not choices.has(candidate):
					all = false
					break
			if all:
				shared = true
				break
		if not shared:
			formations.append({"formation": formation, "members": members, "anchors": anchors.keys()})
	return {"trace": trace, "exempt": exempt, "formations": formations, "fed": [], "reBySource": {}}


static func has_trace(feeding: Dictionary, id: String) -> bool:
	if (feeding.get("exempt", []) as Array).has(id):
		return true
	var selected := ""
	for entry: Dictionary in feeding.get("formations", []):
		if (entry.get("members", []) as Array).has(id):
			selected = str(entry.get("selected", ""))
			break
	var options: Array = feeding.get("trace", {}).get(id, [])
	for option: Dictionary in options:
		if selected == "" or _anchor(option) == selected:
			return true
	return false


## 侧栏只读：分段、待选编队锚点、无 trace 单位数与当前待分配的损耗堆。
static func view(state: Dictionary, data: Dictionary, side: String) -> Dictionary:
	var window: Variant = state.get("supplyPhase")
	var stage := _obligation(window)
	if str(stage.kind) == "attrition" or str(stage.kind) == "complete":
		var pending_hex := str(stage.get("hex", ""))
		return {"segment": "attrition", "segmentLabel": "补给·损耗", "hex": pending_hex,
			"complete": str(stage.kind) == "complete"}
	if str(stage.kind) == "feeding":
		var feeding: Dictionary = (window as Dictionary).feeding
		var pos := position(state, data, side)
		var untraced := 0
		for id: String in pos.units:
			if not has_trace(feeding, id):
				untraced += 1
		var pending := []
		for entry: Dictionary in feeding.get("formations", []):
			if str(entry.get("selected", "")) == "":
				pending.append({"formation": str(entry.formation), "anchor": str((entry.anchors as Array)[0])})
		return {"segment": "trace-and-feeding", "segmentLabel": "补给·trace 与喂食",
			"units": pos.units.size(), "untraced": untraced, "pending": pending,
			"checked": (window as Dictionary).has("attrition")}
	return {"segment": "stock-recovery", "segmentLabel": "补给·内部补给恢复"}


## OCS 12.8b 损耗表：行是 AR 0–5，列给出 0/1/2/4 点损失的上限；骰点超表即按剩余步数全灭。
const ATTRITION_THRESHOLDS := [[1, 3, 5, 7], [2, 4, 6, 8], [3, 5, 7, 9], [5, 7, 9, 11],
	[7, 9, 10, 11], [8, 10, 11, 12]]
const ATTRITION_LOSSES := [0, 1, 2, 4]


static func attrition_loss(steps: int, rating: int, first: int, second: int) -> int:
	if rating < 0 or rating >= ATTRITION_THRESHOLDS.size():
		return 0
	var total := first + second + (3 if steps >= 5 else 0)
	var row: Array = ATTRITION_THRESHOLDS[rating]
	for index in row.size():
		if total <= int(row[index]):
			return mini(steps, int(ATTRITION_LOSSES[index]))
	return steps


static func _obligation(window: Variant) -> Dictionary:
	if not window is Dictionary:
		return {"kind": "recovery"}
	var feeding: Variant = (window as Dictionary).get("feeding")
	if not feeding is Dictionary:
		return {"kind": "recovery"}
	var stacks: Variant = (window as Dictionary).get("attrition")
	if not stacks is Array:
		return {"kind": "feeding"}
	for item: Dictionary in stacks:
		if item.get("assigned") != true:
			return {"kind": "attrition", "hex": str(item.get("hex", ""))}
	return {"kind": "complete"}


## 付款：dump 逐格扣具象 T，edge 源不记账。任一格不足即整单拒绝（先校验后扣）。
static func _pay(state: Dictionary, side: String, pos: Dictionary, spending: Dictionary) -> bool:
	for key: String in spending:
		var source: Dictionary = pos.sources.get(key, {})
		if source.is_empty():
			return false
		if str(source.kind) == "edge":
			continue
		if int(source.tokens) < int(spending[key]):
			return false
	for key: String in spending:
		var source: Dictionary = pos.sources.get(key, {})
		if str(source.kind) == "edge":
			continue
		if not Supply.debit_dump(state, side, str(source.hex), int(spending[key])):
			return false
	return true


static func _source_key(source: Dictionary) -> String:
	return str(source.get("kind", "")) + ":" + str(source.get("hex", ""))


static func _choose_trace(state: Dictionary, window: Dictionary, action: Dictionary) -> Dictionary:
	var feeding: Dictionary = window.feeding
	var formation := str(action.get("formation", ""))
	var anchor := str(action.get("anchor", ""))
	if not (feeding.get("fed", []) as Array).is_empty():
		return Result.failure(ERROR_FEEDING_UNMIGRATED, "喂食已经开始，不能再改编队锚点")
	for entry: Dictionary in feeding.get("formations", []):
		if str(entry.get("formation", "")) != formation:
			continue
		if not (entry.get("anchors", []) as Array).has(anchor):
			return Result.failure(ERROR_FEEDING_UNMIGRATED, "该锚点不在编队可选范围内")
		entry["selected"] = anchor
		return Result.success(state)
	return Result.failure(ERROR_FEEDING_UNMIGRATED, "没有这个编队")


static func _feed(state: Dictionary, side: String, window: Dictionary, action: Dictionary,
		pos: Dictionary) -> Dictionary:
	var feeding: Dictionary = window.feeding
	var payments: Variant = action.get("payments")
	if not payments is Array or (payments as Array).is_empty():
		return Result.failure(ERROR_FEEDING_UNMIGRATED, "必须给出喂食来源与受喂单位")
	var by_unit := {}
	var by_source := {}
	for raw: Variant in payments:
		if not raw is Dictionary:
			return Result.failure(ERROR_FEEDING_UNMIGRATED, "喂食付款格式不正确")
		var payment: Dictionary = raw
		var source: Dictionary = payment.get("source", {})
		var key := _source_key(source)
		if not pos.sources.has(key):
			return Result.failure(ERROR_FEEDING_UNMIGRATED, "补给源不属于本方盘面：%s" % key)
		var portions: Variant = payment.get("portions")
		if not portions is Array or (portions as Array).is_empty():
			return Result.failure(ERROR_FEEDING_UNMIGRATED, "每笔喂食都要列受喂单位")
		for item: Variant in portions:
			if not item is Dictionary:
				return Result.failure(ERROR_FEEDING_UNMIGRATED, "受喂单位格式不正确")
			var portion: Dictionary = item
			var unit_id := str(portion.get("unitId", ""))
			var re := int(portion.get("re", 0))
			var unit: Variant = pos.units.get(unit_id)
			if not unit is Dictionary:
				return Result.failure(ERROR_FEEDING_UNMIGRATED, "受喂单位不在补给盘面：%s" % unit_id)
			var facts: Dictionary = unit
			if re <= 0 or str(facts.mode) == "strat" or (feeding.get("fed", []) as Array).has(unit_id) \
					or has_trace(feeding, unit_id) or not can_use(pos, unit_id, key):
				return Result.failure(ERROR_FEEDING_UNMIGRATED, "该单位不能用这个源喂食：%s" % unit_id)
			by_unit[unit_id] = int(by_unit.get(unit_id, 0)) + re
			by_source[key] = int(by_source.get(key, 0)) + re
	for unit_id: String in by_unit:
		if int(by_unit[unit_id]) != int(pos.units[unit_id].re):
			return Result.failure(ERROR_FEEDING_UNMIGRATED, "必须覆盖该单位全部当前 RE：%s" % unit_id)
	var re_by_source: Dictionary = (feeding.get("reBySource", {}) as Dictionary).duplicate()
	var spending := {}
	for key: String in by_source:
		var already := int(re_by_source.get(key, 0))
		var amount := int(by_source[key])
		re_by_source[key] = already + amount
		spending[key] = ceili(float(already + amount) / 2.0) - ceili(float(already) / 2.0)
	if not _pay(state, side, pos, spending):
		return Result.failure(ERROR_FEEDING_UNMIGRATED, "补给堆不够支付这次喂食")
	feeding["reBySource"] = re_by_source
	var fed: Array = (feeding.get("fed", []) as Array).duplicate()
	for unit_id: String in by_unit:
		fed.append(unit_id)
	feeding["fed"] = fed
	return Result.success(state)


static func _check_attrition(state: Dictionary, window: Dictionary, pos: Dictionary) -> Dictionary:
	var feeding: Dictionary = window.feeding
	var units_in: Dictionary = state.get("opening", {}).get("units", {})
	var stacks := {}
	for id: String in pos.units:
		var unit: Dictionary = pos.units[id]
		var out := not has_trace(feeding, id) and not (feeding.get("fed", []) as Array).has(id)
		if units_in.has(id):
			units_in[id]["outOfSupply"] = out
		if out:
			var hex := str(unit.hex)
			if not stacks.has(hex):
				stacks[hex] = []
			stacks[hex].append(id)
	var hexes := stacks.keys()
	hexes.sort()
	var results := []
	for hex: String in hexes:
		var ids: Array = stacks[hex]
		var before := int(state.get("rng", {}).get("drawCount", 0))
		var draw: Dictionary = Rng.roll_dice(state.get("rng", {}), 2)
		if not draw.ok:
			return draw
		var faces: Array = draw.value.value.faces
		state["rng"] = draw.value.rng
		var rating := 0
		var steps := 0
		for id: String in ids:
			var unit: Dictionary = pos.units[id]
			steps += int(unit.steps)
			# OCS v4.3 §12.8c、§5.8：损耗忽略 DG 的 AR 修正，战略模式 AR 仍为 0。
			var unit_rating := 0 if str(unit.mode) == "strat" else int(unit.rating)
			rating = maxi(rating, unit_rating)
		var losses := attrition_loss(steps, rating, int(faces[0]), int(faces[1]))
		results.append({"hex": hex, "units": ids, "dice": [int(faces[0]), int(faces[1])],
			"before": before, "after": int(state.rng.drawCount), "losses": losses,
			"assigned": losses == 0})
	window["attrition"] = results
	return Result.success(state)


static func _assign(state: Dictionary, window: Dictionary, action: Dictionary, pos: Dictionary) -> Dictionary:
	var stacks: Array = window.attrition
	var hex := str(action.get("hex", ""))
	var target := {}
	for item: Dictionary in stacks:
		if item.get("assigned") != true:
			target = item
			break
	if target.is_empty() or str(target.get("hex", "")) != hex:
		return Result.failure(ERROR_FEEDING_UNMIGRATED, "该堆不是当前待结算的损耗")
	var allocation: Variant = action.get("allocation")
	if not allocation is Array:
		return Result.failure(ERROR_FEEDING_UNMIGRATED, "损耗分配格式不正确")
	var seen := {}
	var total := 0
	for raw: Variant in allocation:
		if not raw is Dictionary:
			return Result.failure(ERROR_FEEDING_UNMIGRATED, "损耗分配格式不正确")
		var item: Dictionary = raw
		var unit_id := str(item.get("unitId", ""))
		var steps := int(item.get("steps", 0))
		if seen.has(unit_id) or steps < 1:
			return Result.failure(ERROR_FEEDING_UNMIGRATED, "损耗分配重复或步数不合法：%s" % unit_id)
		seen[unit_id] = true
		# 只允许本堆内、且仍在缺补给状态的单位承担。
		if not (target.get("units", []) as Array).has(unit_id):
			return Result.failure(ERROR_FEEDING_UNMIGRATED, "该单位不在这一堆：%s" % unit_id)
		var unit: Variant = pos.units.get(unit_id)
		if not unit is Dictionary or steps > int((unit as Dictionary).steps):
			return Result.failure(ERROR_FEEDING_UNMIGRATED, "承担步数超过剩余步数：%s" % unit_id)
		total += steps
	if total != int(target.get("losses", 0)):
		return Result.failure(ERROR_FEEDING_UNMIGRATED, "必须恰好分配本堆的全部损耗 %d 步" % int(target.get("losses", 0)))
	var units_in: Dictionary = state.get("opening", {}).get("units", {})
	for raw: Variant in allocation:
		var item: Dictionary = raw
		var unit_id := str(item.get("unitId", ""))
		var steps := int(item.get("steps", 0))
		var unit: Dictionary = units_in[unit_id]
		var remaining := int((pos.units[unit_id] as Dictionary).steps)
		var destroyed := steps == remaining
		var current := 0 if destroyed else Supply.current_re(unit, steps)
		if not destroyed and (current <= 0 or current > int((pos.units[unit_id] as Dictionary).re)):
			return Result.failure(ERROR_FEEDING_UNMIGRATED, "损耗后的剩余 RE 不合法：%s" % unit_id)
		unit["stepsLost"] = int(unit.get("stepsLost", 0)) + steps
		unit["currentRe"] = current
		if destroyed:
			# TTW 2.4d：损耗造成的消灭不生成残部，直接离开地图。
			unit["hex"] = ""
			unit["deadPile"] = true
			unit["outOfSupply"] = false
	target["assigned"] = true
	return Result.success(state)


static func _complete(state: Dictionary, window: Dictionary) -> Dictionary:
	var stacks: Variant = window.get("attrition")
	if not stacks is Array:
		return Result.failure(ERROR_FEEDING_UNMIGRATED, "先检查损耗")
	for item: Dictionary in stacks:
		if item.get("assigned") != true:
			return Result.failure(ERROR_FEEDING_UNMIGRATED, "还有损耗未分配")
	state.erase("supplyPhase")
	state["lateTurnSegment"] = "movement"
	# 反应阶段换人行动，移动记录另起一本账；同时记下反应移动段开始时的堆叠。
	var origins := {}
	for id: String in state.get("opening", {}).get("units", {}):
		var hex := str(state.opening.units[id].get("hex", ""))
		if hex != "":
			origins[id] = hex
	state["groundMovement"] = {"moved": [], "zocLocks": [], "origins": origins}
	var cursor: Dictionary = state.get("cursor", {})
	cursor["phase"] = "reaction"
	state["cursor"] = cursor
	return Result.success(state)


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure(ERROR_SIDE, "补给阶段只能由当前行动方结算")
	var pos := position(state, data, actor)
	if pos.units.is_empty() and pos.sources.is_empty():
		return Result.failure(ERROR_UNAVAILABLE, "01 补给盘面不可用")
	var window: Variant = state.get("supplyPhase")
	var kind := str(action.get("type", ""))
	var stage := _obligation(window)
	var obligation := str(stage.kind)
	if obligation == "recovery":
		if kind != TYPE_COMPLETE_RECOVERY:
			return Result.failure(ERROR_RECOVERY_OPEN, "先结算内部补给恢复")
		var duties: Dictionary = recovery_duties(pos)
		if not (duties.unitIds as Array).is_empty():
			return Result.failure(ERROR_RECOVERY_OPEN, "还有付得起的内部补给未恢复")
		state["supplyPhase"] = {"feeding": open_feeding(pos)}
		return Result.success(state)
	var current: Dictionary = window
	if obligation == "feeding":
		var feeding: Dictionary = current.feeding
		if kind == "choose-campaign-formation-trace":
			return _choose_trace(state, current, action)
		for entry: Dictionary in feeding.get("formations", []):
			if str(entry.get("selected", "")) == "":
				return Result.failure(ERROR_FEEDING_UNMIGRATED, "先给每个编队选定 trace 锚点")
		if kind == "feed-campaign-units":
			return _feed(state, actor, current, action, pos)
		if kind == "check-campaign-attrition":
			return _check_attrition(state, current, pos)
		return Result.failure(ERROR_FEEDING_UNMIGRATED, "喂食段只接选锚点、喂食与检查损耗")
	if obligation == "attrition":
		if kind == "assign-campaign-attrition":
			return _assign(state, current, action, pos)
		return Result.failure(ERROR_FEEDING_UNMIGRATED, "先分配当前损耗")
	if kind == "complete-campaign-supply":
		return _complete(state, current)
	return Result.failure(ERROR_FEEDING_UNMIGRATED, "补给收口前还有事项未结算")

